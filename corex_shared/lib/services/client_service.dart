import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:get/get.dart';
import '../models/client_model.dart';
import '../utils/cache_ttl.dart';
import '../utils/page_resultat.dart';
import 'firebase_service.dart';

class ClientService extends GetxService {
  // Les recherches par nom / telephone / email (autocompletion) sont filtrees
  // cote application, car Firestore ne sait pas faire de recherche partielle.
  // Elles relisaient donc TOUS les clients de l'agence a chaque lettre tapee.
  // La liste de l'agence est maintenant lue une fois puis reutilisee 2 minutes ;
  // toute ecriture faite depuis ce poste l'invalide. Un client cree sur un
  // autre poste peut apparaitre dans l'autocompletion avec au plus 2 minutes
  // de retard.
  final CacheTtl<List<ClientModel>> _cacheClientsAgence = CacheTtl(ttl: const Duration(minutes: 2));

  Future<List<ClientModel>> _clientsDeLAgence(String agenceId) {
    return _cacheClientsAgence.obtenir(agenceId, () async {
      final snapshot = await FirebaseService.clients.where('agenceId', isEqualTo: agenceId).get();
      return snapshot.docs.map((doc) => ClientModel.fromFirestore(doc)).toList();
    });
  }

  Future<String> createClient(ClientModel client) async {
    print('📝 [CLIENT_SERVICE] Création client: ${client.nom}');
    // Utiliser add() pour générer automatiquement l'ID
    final docRef = await FirebaseService.clients.add(client.toFirestore());
    _cacheClientsAgence.invalider();
    print('✅ [CLIENT_SERVICE] Client créé avec ID: ${docRef.id}');
    return docRef.id;
  }

  Future<void> updateClient(String clientId, Map<String, dynamic> data) async {
    data['updatedAt'] = Timestamp.now();
    await FirebaseService.clients.doc(clientId).update(data);
    _cacheClientsAgence.invalider();
  }

  Future<ClientModel?> getClientById(String clientId) async {
    print('🔍 [CLIENT_SERVICE] Recherche client: $clientId');
    final doc = await FirebaseService.clients.doc(clientId).get();
    if (!doc.exists) {
      print('❌ [CLIENT_SERVICE] Client $clientId n\'existe pas');
      return null;
    }
    final client = ClientModel.fromFirestore(doc);
    print('✅ [CLIENT_SERVICE] Client trouvé: ${client.nom}');
    return client;
  }

  /// Une page de clients de l'agence, du plus recemment modifie au plus ancien.
  ///
  /// S'appuie sur l'index composite `agenceId + updatedAt` (declare dans
  /// `firestore.indexes.json`) ; s'il manque, Firestore leve `failed-precondition`,
  /// laisse remonter pour que l'appelant se rabatte sur [getClientsByAgence].
  Future<PageResultat<ClientModel>> getClientsPage(
    String agenceId, {
    DocumentSnapshot? apres,
    int taille = taillePageListe,
  }) {
    final requete = FirebaseService.clients.where('agenceId', isEqualTo: agenceId).orderBy('updatedAt', descending: true);
    return lirePage<ClientModel>(
      requete: requete,
      depuisDoc: ClientModel.fromFirestore,
      apres: apres,
      taille: taille,
    );
  }

  Future<List<ClientModel>> getClientsByAgence(String agenceId) async {
    try {
      // Essayer avec orderBy
      final snapshot = await FirebaseService.clients.where('agenceId', isEqualTo: agenceId).orderBy('updatedAt', descending: true).get();
      return snapshot.docs.map((doc) => ClientModel.fromFirestore(doc)).toList();
    } catch (e) {
      print('⚠️ [CLIENT_SERVICE] Erreur avec orderBy, essai sans tri: $e');
      // Si l'index n'existe pas, récupérer sans tri
      final snapshot = await FirebaseService.clients.where('agenceId', isEqualTo: agenceId).get();
      final clients = snapshot.docs.map((doc) => ClientModel.fromFirestore(doc)).toList();
      // Trier côté client
      clients.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return clients;
    }
  }

  Future<ClientModel?> searchClientByPhone(String telephone, String agenceId) async {
    print('🔍 [CLIENT_SERVICE] Recherche client par téléphone: $telephone');

    // Normaliser le numéro de téléphone (supprimer espaces, tirets, etc.)
    final normalizedPhone = telephone.replaceAll(RegExp(r'[\s\-\(\)]'), '');

    final snapshot = await FirebaseService.clients.where('agenceId', isEqualTo: agenceId).where('telephone', isEqualTo: normalizedPhone).limit(1).get();

    if (snapshot.docs.isEmpty) {
      print('❌ [CLIENT_SERVICE] Aucun client trouvé pour: $normalizedPhone');
      return null;
    }

    final client = ClientModel.fromFirestore(snapshot.docs.first);
    print('✅ [CLIENT_SERVICE] Client trouvé: ${client.nom}');
    return client;
  }

  Future<List<ClientModel>> searchClientsByName(String query, String agenceId) async {
    final clients = await _clientsDeLAgence(agenceId);

    // Filtrage et tri côté client car Firestore ne supporte pas les recherches partielles
    final results = clients.where((client) => client.nom.toLowerCase().contains(query.toLowerCase())).toList();

    // Trier par nom
    results.sort((a, b) => a.nom.compareTo(b.nom));

    return results;
  }

  Future<ClientModel?> searchClientByEmail(String email, String agenceId) async {
    print('🔍 [CLIENT_SERVICE] Recherche client par email: $email');

    // Normaliser l'email (supprimer espaces et convertir en minuscules)
    final normalizedEmail = email.trim().toLowerCase();

    final snapshot = await FirebaseService.clients
        .where('agenceId', isEqualTo: agenceId)
        .where('email', isEqualTo: normalizedEmail)
        .limit(1)
        .get();

    if (snapshot.docs.isEmpty) {
      print('❌ [CLIENT_SERVICE] Aucun client trouvé pour: $normalizedEmail');
      return null;
    }

    final client = ClientModel.fromFirestore(snapshot.docs.first);
    print('✅ [CLIENT_SERVICE] Client trouvé par email: ${client.nom}');
    return client;
  }

  Future<List<ClientModel>> searchClientsMultiCriteria(String query, String agenceId) async {
    print('🔍 [CLIENT_SERVICE] Recherche multi-critères: $query');
    
    final clients = await _clientsDeLAgence(agenceId);
    final queryLower = query.toLowerCase().trim();

    // Filtrage par nom, téléphone ou email
    final results = clients
        .where((client) {
          final nomMatch = client.nom.toLowerCase().contains(queryLower);
          final phoneMatch = client.telephone.contains(query.replaceAll(RegExp(r'[\s\-\(\)]'), ''));
          final emailMatch = client.email?.toLowerCase().contains(queryLower) ?? false;
          
          return nomMatch || phoneMatch || emailMatch;
        })
        .toList();

    // Trier par pertinence (nom exact > nom partiel > téléphone > email)
    results.sort((a, b) {
      final aNameExact = a.nom.toLowerCase() == queryLower;
      final bNameExact = b.nom.toLowerCase() == queryLower;
      
      if (aNameExact && !bNameExact) return -1;
      if (!aNameExact && bNameExact) return 1;
      
      return a.nom.compareTo(b.nom);
    });

    print('✅ [CLIENT_SERVICE] ${results.length} clients trouvés');
    return results;
  }

  Future<void> deleteClient(String clientId) async {
    await FirebaseService.clients.doc(clientId).delete();
    _cacheClientsAgence.invalider();
  }

  Stream<List<ClientModel>> watchClientsByAgence(String agenceId) {
    return FirebaseService.clients.where('agenceId', isEqualTo: agenceId).snapshots().map((snapshot) {
      final clients = snapshot.docs.map((doc) => ClientModel.fromFirestore(doc)).toList();
      // Trier côté client
      clients.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return clients;
    });
  }
}
