import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:get/get.dart';
import 'package:uuid/uuid.dart';
import '../models/colis_model.dart';
import '../models/transaction_model.dart';
import '../repositories/local_colis_repository.dart';
import '../utils/page_resultat.dart';
import 'firebase_service.dart';
import 'stats_service.dart';
import 'transaction_service.dart';
import 'notification_service.dart';

class ColisService extends GetxService {
  LocalColisRepository? _localRepo;

  @override
  void onInit() {
    super.onInit();
    // Récupérer le repository local s'il est disponible
    if (Get.isRegistered<LocalColisRepository>()) {
      _localRepo = Get.find<LocalColisRepository>();
    }
  }

  Future<String> generateNumeroSuivi() async {
    try {
      final year = DateTime.now().year;
      final counterDoc = FirebaseService.counters.doc('colis_$year');

      // Lire le compteur actuel
      final snapshot = await counterDoc.get();

      int counter = 0;
      if (snapshot.exists) {
        final data = snapshot.data() as Map<String, dynamic>?;
        counter = data?['count'] ?? 0;
      }

      // Incrémenter
      counter++;

      // Mettre à jour (sans transaction pour éviter les problèmes sur Windows)
      await counterDoc.set({'count': counter});

      final numeroSuivi = 'COL-$year-${counter.toString().padLeft(6, '0')}';
      print('📦 [COLIS_SERVICE] Numéro généré: $numeroSuivi');
      return numeroSuivi;
    } catch (e) {
      print('⚠️ [COLIS_SERVICE] Mode offline détecté, génération numéro temporaire: $e');
      // En mode offline, générer un numéro temporaire avec timestamp
      // Il sera remplacé par un numéro définitif lors de la synchronisation
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      return 'COL-${DateTime.now().year}-TEMP$timestamp';
    }
  }

  /// Génère un numéro de suivi temporaire pour le mode offline
  String generateNumeroSuiviTemporaire() {
    final year = DateTime.now().year;
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final numeroSuivi = 'COL-$year-TEMP$timestamp';
    print('📦 [COLIS_SERVICE] Numéro temporaire généré (offline): $numeroSuivi');
    return numeroSuivi;
  }

  /// Crée un colis avec approche hybride (local + cloud)
  Future<void> createColis(ColisModel colis) async {
    print('📦 [COLIS_SERVICE] Enregistrement du colis ${colis.numeroSuivi} (ID: ${colis.id})');

    // 1. TOUJOURS sauvegarder localement en premier (garantie)
    if (_localRepo != null) {
      await _localRepo!.saveColis(colis);
      print('✅ [COLIS_SERVICE] Colis sauvegardé localement');
    }

    // 2. Tenter de sauvegarder dans Firebase avec timeout de 5 secondes
    try {
      final data = colis.toFirestore();
      await FirebaseService.colis.doc(colis.id).set(data).timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          throw Exception('Timeout: Pas de connexion réseau');
        },
      );
      print('✅ [COLIS_SERVICE] Colis enregistré dans Firestore');

      // Agrégats du tableau de bord. Uniquement sur le chemin en ligne :
      // un colis créé hors ligne sera compté lors de sa synchronisation,
      // sans quoi il le serait deux fois.
      await StatsService.instance.enregistrerColisCollecte(
        agenceId: colis.agenceCorexId,
        date: colis.dateCollecte,
        isRetour: colis.isRetour,
      );
    } catch (e) {
      print('⚠️ [COLIS_SERVICE] Échec Firestore (mode offline): $e');

      // Marquer pour synchronisation ultérieure
      if (_localRepo != null) {
        await _localRepo!.markPendingSync(colis.id);
        print('🔄 [COLIS_SERVICE] Colis marqué pour synchronisation');
      }

      // Ne pas lancer d'erreur car le colis est sauvegardé localement
    }
  }

  Future<void> updateColis(String colisId, Map<String, dynamic> data) async {
    await FirebaseService.colis.doc(colisId).update(data);
  }

  Future<ColisModel?> getColisById(String colisId) async {
    final doc = await FirebaseService.colis.doc(colisId).get();
    if (!doc.exists) return null;
    return ColisModel.fromFirestore(doc);
  }

  /// Récupère tous les colis (local + cloud fusionnés)
  Future<List<ColisModel>> getAllColis() async {
    try {
      final snapshot = await FirebaseService.colis.get();
      final cloudColis = snapshot.docs.map((doc) => ColisModel.fromFirestore(doc)).toList();

      // Fusionner avec les colis locaux non synchronisés
      if (_localRepo != null) {
        final localColis = _localRepo!.getAllColis();
        final mergedColis = _mergeColis(cloudColis, localColis);
        return mergedColis;
      }

      return cloudColis;
    } catch (e) {
      print('⚠️ [COLIS_SERVICE] Erreur cloud, utilisation cache local: $e');
      // En cas d'erreur, retourner uniquement les colis locaux
      return _localRepo?.getAllColis() ?? [];
    }
  }

  Future<List<ColisModel>> getColisByAgence(String agenceId) async {
    try {
      final snapshot = await FirebaseService.colis.where('agenceCorexId', isEqualTo: agenceId).get();
      final cloudColis = snapshot.docs.map((doc) => ColisModel.fromFirestore(doc)).toList();

      if (_localRepo != null) {
        final localColis = _localRepo!.getColisByAgence(agenceId);
        return _mergeColis(cloudColis, localColis);
      }

      return cloudColis;
    } catch (e) {
      print('⚠️ [COLIS_SERVICE] Erreur cloud, utilisation cache local: $e');
      return _localRepo?.getColisByAgence(agenceId) ?? [];
    }
  }

  Future<List<ColisModel>> getColisByCommercial(String commercialId) async {
    try {
      final snapshot = await FirebaseService.colis.where('commercialId', isEqualTo: commercialId).get();
      final cloudColis = snapshot.docs.map((doc) => ColisModel.fromFirestore(doc)).toList();

      if (_localRepo != null) {
        final localColis = _localRepo!.getColisByCommercial(commercialId);
        return _mergeColis(cloudColis, localColis);
      }

      return cloudColis;
    } catch (e) {
      print('⚠️ [COLIS_SERVICE] Erreur cloud, utilisation cache local: $e');
      return _localRepo?.getColisByCommercial(commercialId) ?? [];
    }
  }

  /// Une page de colis, du plus recent au plus ancien (`dateCollecte` decroissant).
  ///
  /// Au plus UN des filtres [agenceId], [commercialId], [coursierId] (aucun =
  /// tous les colis, reserve au PDG). [debut] / [fin] bornent `dateCollecte`.
  /// Passer le `curseur` de la page precedente dans [apres] pour la suivante.
  ///
  /// Chaque combinaison filtre + tri demande un index composite Firestore
  /// (declares dans `firestore.indexes.json`). S'il manque, Firestore leve
  /// `failed-precondition` : l'erreur est propagee pour que l'appelant puisse
  /// se rabattre sur le chargement complet.
  ///
  /// Premiere page : les colis crees hors ligne et pas encore synchronises sont
  /// ajoutes, et en cas de panne reseau le cache local est servi, comme le
  /// faisaient `getColisByAgence` et consorts.
  Future<PageResultat<ColisModel>> getColisPage({
    String? agenceId,
    String? commercialId,
    String? coursierId,
    DateTime? debut,
    DateTime? fin,
    DocumentSnapshot? apres,
    int taille = taillePageListe,
  }) async {
    bool correspond(ColisModel c) {
      if (agenceId != null && c.agenceCorexId != agenceId) return false;
      if (commercialId != null && c.commercialId != commercialId) return false;
      if (coursierId != null && c.coursierId != coursierId) return false;
      if (debut != null && c.dateCollecte.isBefore(debut)) return false;
      if (fin != null && c.dateCollecte.isAfter(fin)) return false;
      return true;
    }

    List<ColisModel> locauxCorrespondants({required bool seulementEnAttente}) {
      final repo = _localRepo;
      if (repo == null) return [];
      return repo.getAllColis().where((c) => correspond(c) && (!seulementEnAttente || repo.isPendingSync(c.id))).toList();
    }

    try {
      Query requete = FirebaseService.colis;
      if (agenceId != null) requete = requete.where('agenceCorexId', isEqualTo: agenceId);
      if (commercialId != null) requete = requete.where('commercialId', isEqualTo: commercialId);
      if (coursierId != null) requete = requete.where('coursierId', isEqualTo: coursierId);
      if (debut != null) requete = requete.where('dateCollecte', isGreaterThanOrEqualTo: Timestamp.fromDate(debut));
      if (fin != null) requete = requete.where('dateCollecte', isLessThanOrEqualTo: Timestamp.fromDate(fin));
      requete = requete.orderBy('dateCollecte', descending: true);

      final page = await lirePage<ColisModel>(
        requete: requete,
        depuisDoc: ColisModel.fromFirestore,
        apres: apres,
        taille: taille,
      );

      if (apres != null) return page;

      final enAttente = locauxCorrespondants(seulementEnAttente: true);
      if (enAttente.isEmpty) return page;

      return PageResultat<ColisModel>(
        elements: _mergeColis(page.elements, enAttente),
        curseur: page.curseur,
        aPlus: page.aPlus,
      );
    } catch (e) {
      // Index manquant : a l'appelant de decider (chargement complet).
      if (e is FirebaseException && e.code == 'failed-precondition') rethrow;

      // Hors ligne sur la premiere page : on sert le cache local.
      if (apres == null && _localRepo != null) {
        print('⚠️ [COLIS_SERVICE] Erreur cloud (page), utilisation cache local: $e');
        final locaux = locauxCorrespondants(seulementEnAttente: false)..sort((a, b) => b.dateCollecte.compareTo(a.dateCollecte));
        return PageResultat<ColisModel>(elements: locaux, curseur: null, aPlus: false);
      }
      rethrow;
    }
  }

  /// Colis attribues a un coursier (requete filtree, sans lire toute la collection).
  ///
  /// Remplace `getAllColis()` suivi d'un filtre en memoire sur `coursierId`, qui
  /// coutait en lectures Firestore le nombre total de colis de l'entreprise.
  Future<List<ColisModel>> getColisByCoursier(String coursierId) async {
    try {
      final snapshot = await FirebaseService.colis.where('coursierId', isEqualTo: coursierId).get();
      final cloudColis = snapshot.docs.map((doc) => ColisModel.fromFirestore(doc)).toList();

      if (_localRepo != null) {
        final localColis = _localRepo!.getAllColis().where((c) => c.coursierId == coursierId).toList();
        return _mergeColis(cloudColis, localColis);
      }

      return cloudColis;
    } catch (e) {
      print('⚠️ [COLIS_SERVICE] Erreur cloud, utilisation cache local: $e');
      return _localRepo?.getAllColis().where((c) => c.coursierId == coursierId).toList() ?? [];
    }
  }

  Future<List<ColisModel>> getColisByStatut(String statut) async {
    try {
      final snapshot = await FirebaseService.colis.where('statut', isEqualTo: statut).get();
      final cloudColis = snapshot.docs.map((doc) => ColisModel.fromFirestore(doc)).toList();

      if (_localRepo != null) {
        final localColis = _localRepo!.getColisByStatut(statut);
        return _mergeColis(cloudColis, localColis);
      }

      return cloudColis;
    } catch (e) {
      print('⚠️ [COLIS_SERVICE] Erreur cloud, utilisation cache local: $e');
      return _localRepo?.getColisByStatut(statut) ?? [];
    }
  }

  /// Fusionne les colis cloud et locaux, en privilégiant les locaux non synchronisés
  List<ColisModel> _mergeColis(List<ColisModel> cloudColis, List<ColisModel> localColis) {
    final Map<String, ColisModel> merged = {};

    // Ajouter tous les colis cloud
    for (final colis in cloudColis) {
      merged[colis.id] = colis;
    }

    // Ajouter/remplacer avec les colis locaux en attente de sync
    for (final colis in localColis) {
      if (_localRepo?.isPendingSync(colis.id) ?? false) {
        merged[colis.id] = colis; // Privilégier la version locale
      }
    }

    return merged.values.toList();
  }

  Future<ColisModel?> searchColisByNumero(String numeroSuivi) async {
    final snapshot = await FirebaseService.colis.where('numeroSuivi', isEqualTo: numeroSuivi).limit(1).get();

    if (snapshot.docs.isEmpty) return null;
    return ColisModel.fromFirestore(snapshot.docs.first);
  }

  Future<void> updateStatut(
    String colisId,
    String newStatut,
    String userId,
    String? commentaire,
  ) async {
    final colisDoc = await FirebaseService.colis.doc(colisId).get();
    if (!colisDoc.exists) {
      throw Exception('Colis non trouvé');
    }

    final colis = ColisModel.fromFirestore(colisDoc);
    final oldStatut = colis.statut;

    // Ajouter à l'historique
    final historique = List<HistoriqueStatut>.from(colis.historique);
    historique.add(HistoriqueStatut(
      statut: newStatut,
      date: DateTime.now(),
      userId: userId,
      commentaire: commentaire,
    ));

    // Préparer les données à mettre à jour
    final updateData = {
      'statut': newStatut,
      'historique': historique.map((h) => h.toMap()).toList(),
    };

    // Ajouter les dates selon le statut
    if (newStatut == 'enregistre') {
      updateData['dateEnregistrement'] = Timestamp.now();
    } else if (newStatut == 'livre' || newStatut == 'retire') {
      updateData['dateLivraison'] = Timestamp.now();
    }

    await FirebaseService.colis.doc(colisId).update(updateData);

    // Envoyer les notifications automatiques
    try {
      if (Get.isRegistered<NotificationService>()) {
        final notificationService = Get.find<NotificationService>();
        final updatedColis = colis.copyWith(statut: newStatut, historique: historique);

        // Notification de changement de statut
        await notificationService.notifyColisStatusChange(
          colis: updatedColis,
          newStatus: newStatut,
          changedBy: userId,
        );

        // Notification spéciale d'arrivée à destination
        if (newStatut == 'arriveDestination') {
          await notificationService.notifyColisArrival(colis: updatedColis);
        }

        print('✅ [COLIS_SERVICE] Notifications envoyées pour changement de statut: $oldStatut → $newStatut');
      }
    } catch (e) {
      print('⚠️ [COLIS_SERVICE] Erreur lors de l\'envoi des notifications: $e');
      // Ne pas bloquer la mise à jour du statut si les notifications échouent
    }
  }

  Stream<List<ColisModel>> watchColisByAgence(String agenceId) {
    return FirebaseService.colis.where('agenceCorexId', isEqualTo: agenceId).snapshots().map((snapshot) => snapshot.docs.map((doc) => ColisModel.fromFirestore(doc)).toList());
  }

  Stream<List<ColisModel>> watchColisByCommercial(String commercialId) {
    return FirebaseService.colis.where('commercialId', isEqualTo: commercialId).snapshots().map((snapshot) => snapshot.docs.map((doc) => ColisModel.fromFirestore(doc)).toList());
  }

  /// Récupère les colis par période pour le dashboard PDG
  Future<List<ColisModel>> getColisByPeriod(DateTime debut, DateTime fin) async {
    try {
      final snapshot = await FirebaseService.colis
          .where('dateCollecte', isGreaterThanOrEqualTo: Timestamp.fromDate(debut))
          .where('dateCollecte', isLessThanOrEqualTo: Timestamp.fromDate(fin))
          .orderBy('dateCollecte', descending: true)
          .get();
      return snapshot.docs.map((doc) => ColisModel.fromFirestore(doc)).toList();
    } catch (e) {
      print('⚠️ [COLIS_SERVICE] Erreur récupération colis par période: $e');
      return [];
    }
  }

  /// Récupère les colis non payés pour le calcul des créances
  Future<List<ColisModel>> getColisNonPayes() async {
    try {
      final snapshot = await FirebaseService.colis.where('isPaye', isEqualTo: false).orderBy('dateCollecte', descending: true).get();
      return snapshot.docs.map((doc) => ColisModel.fromFirestore(doc)).toList();
    } catch (e) {
      print('⚠️ [COLIS_SERVICE] Erreur récupération colis non payés: $e');
      return [];
    }
  }

  /// Récupère les colis PAYÉS sur une période, bornés par [datePaiement].
  ///
  /// C'est l'axe de date qu'utilise `calculerMargeBrute` : un colis collecté
  /// en janvier mais payé en mars compte dans la marge de mars. Interroger
  /// sur `dateCollecte` donnerait donc un chiffre faux.
  ///
  /// Les colis non payés portent `datePaiement: null` et sont naturellement
  /// exclus d'un filtre d'inégalité Firestore, ce qui est le comportement
  /// voulu : ils ne contribuent pas à la marge.
  Future<List<ColisModel>> getColisPayesByPeriode(DateTime debut, DateTime fin) async {
    try {
      final snapshot = await FirebaseService.colis
          .where('datePaiement', isGreaterThanOrEqualTo: Timestamp.fromDate(debut))
          .where('datePaiement', isLessThanOrEqualTo: Timestamp.fromDate(fin))
          .orderBy('datePaiement', descending: true)
          .get();
      return snapshot.docs.map((doc) => ColisModel.fromFirestore(doc)).toList();
    } catch (e) {
      print('⚠️ [COLIS_SERVICE] Erreur récupération colis payés par période: $e');
      return [];
    }
  }

  /// Paye un colis et crée automatiquement une transaction dans la caisse
  Future<void> payerColis({
    required String colisId,
    required double montant,
    required String userId,
    required String agenceId,
    required String numeroSuivi,
    double fraisCollecte = 0,
    bool estPaiementPartiel = false,
    String modeLivraison = '',
    /// Marge COREX portée par le colis (`ColisModel.margeCorex`), pour
    /// l'agrégat du tableau de bord. Passez-la depuis l'appelant, qui
    /// dispose du modèle : la recalculer ici à partir des seuls montants
    /// reçus la ferait diverger du calcul de référence.
    double? margeCorex,
  }) async {
    try {
      print('💰 [COLIS_SERVICE] Paiement du colis $numeroSuivi');

      final now = DateTime.now();

      // 1. Mettre à jour le colis
      await FirebaseService.colis.doc(colisId).update({
        'isPaye': true,
        'datePaiement': Timestamp.fromDate(now),
      });
      print('✅ [COLIS_SERVICE] Colis marqué comme payé');

      // 2. Calculer le montant COREX
      // - agenceTransport : montant = montantTarif déjà correct (livraison - expédition + commission)
      // - Autres modes : déduire fraisCollecte (à reverser au vendeur)
      // - Paiement partiel : tout va à COREX
      final double montantCorex;
      if (estPaiementPartiel) {
        montantCorex = montant;
      } else if (modeLivraison == 'agenceTransport') {
        montantCorex = montant; // montantTarif est déjà net pour COREX
      } else {
        montantCorex = montant - fraisCollecte < 0 ? 0 : montant - fraisCollecte;
      }

      if (!Get.isRegistered<TransactionService>()) {
        Get.put(TransactionService(), permanent: true);
      }
      final transactionService = Get.find<TransactionService>();

      final transaction = TransactionModel(
        id: const Uuid().v4(),
        agenceId: agenceId,
        type: 'recette',
        montant: montantCorex,
        date: now,
        categorieRecette: 'Paiement colis',
        description: estPaiementPartiel ? 'Complément paiement colis $numeroSuivi' : 'Paiement du colis $numeroSuivi (frais livraison + commission)',
        reference: numeroSuivi,
        userId: userId,
      );

      await transactionService.createTransaction(transaction);
      print('✅ [COLIS_SERVICE] Transaction créée dans la caisse (montant COREX: $montantCorex FCFA)');

      // Agrégat de marge, daté du paiement (même axe que marge_calculator).
      // La recette, elle, a déjà été comptée par createTransaction.
      if (margeCorex != null && !estPaiementPartiel) {
        await StatsService.instance.enregistrerMargeColis(
          agenceId: agenceId,
          date: now,
          marge: margeCorex,
        );
      }
    } catch (e) {
      print('❌ [COLIS_SERVICE] Erreur lors du paiement du colis: $e');
      rethrow;
    }
  }
}
