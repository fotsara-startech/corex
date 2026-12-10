import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:get/get.dart';
import '../models/client_model.dart';
import '../services/client_service.dart';
import '../utils/page_resultat.dart';
import '../utils/safe_snackbar.dart';
import 'auth_controller.dart';

class ClientController extends GetxController {
  late final ClientService _clientService;

  /// Liste COMPLETE des clients de l'agence, remplie par [loadClients].
  /// Pour les ecrans qui ont besoin de tous les clients (liste deroulante,
  /// statistiques). L'ecran de liste, lui, utilise [clientsPage].
  final RxList<ClientModel> clientsList = <ClientModel>[].obs;
  final RxBool isLoading = false.obs;

  // --- Liste paginee (ecran « Clients ») ------------------------------------
  final RxList<ClientModel> clientsPage = <ClientModel>[].obs;
  final RxBool aPlusDeClients = false.obs;
  final RxBool isLoadingMoreClients = false.obs;
  DocumentSnapshot? _curseurClients;

  /// Vrai si Firestore a refuse la requete paginee (index manquant) : la liste
  /// se charge alors en entier, comme avant la pagination.
  bool _paginationIndisponible = false;

  /// Vrai une fois [loadClients] execute : [clientsList] est alors a rafraichir
  /// apres chaque ecriture.
  bool _listeCompleteChargee = false;

  /// Numero du chargement de page en cours (ignore les reponses perimees).
  int _chargementPageId = 0;

  @override
  void onInit() {
    super.onInit();

    // Initialiser le service de manière sécurisée
    if (!Get.isRegistered<ClientService>()) {
      print('⚠️ [CLIENT_CONTROLLER] ClientService non trouvé, initialisation...');
      Get.put(ClientService(), permanent: true);
    }
    _clientService = Get.find<ClientService>();

    // Aucun chargement ici : le controleur est cree au demarrage de l'app, et
    // lire tous les clients a chaque lancement coutait autant de lectures
    // Firestore. Chaque ecran charge ce dont il a besoin (loadClients pour la
    // liste complete, loadClientsPage pour l'ecran de liste).
  }

  /// Charge la PREMIERE page de clients (remise a zero de la pagination).
  Future<void> loadClientsPage() async {
    final id = ++_chargementPageId;
    isLoading.value = true;
    try {
      final user = Get.find<AuthController>().currentUser.value;
      if (user == null || user.agenceId == null) return;

      _curseurClients = null;

      if (_paginationIndisponible) {
        await _chargerPageSansPagination(user.agenceId!);
        return;
      }

      try {
        final page = await _clientService.getClientsPage(user.agenceId!);
        if (id != _chargementPageId) return;

        clientsPage.value = page.elements;
        _curseurClients = page.curseur;
        aPlusDeClients.value = page.aPlus;
      } on FirebaseException catch (e) {
        if (e.code != 'failed-precondition') rethrow;
        print('⚠️ [CLIENT_CONTROLLER] Index Firestore indisponible, chargement complet: ${e.message}');
        _paginationIndisponible = true;
        await _chargerPageSansPagination(user.agenceId!);
      }
    } catch (e) {
      print('❌ [CLIENT_CONTROLLER] Erreur chargement page clients: $e');
      safeSnackbar('Erreur', 'Impossible de charger les clients');
    } finally {
      if (id == _chargementPageId) isLoading.value = false;
    }
  }

  Future<void> _chargerPageSansPagination(String agenceId) async {
    clientsPage.value = await _clientService.getClientsByAgence(agenceId);
    aPlusDeClients.value = false;
  }

  /// Ajoute la page suivante a [clientsPage]. Renvoie faux si rien n'a change
  /// (liste rechargee entre-temps).
  Future<bool> _ajouterPageSuivante(String agenceId, int chargementId) async {
    final page = await _clientService.getClientsPage(agenceId, apres: _curseurClients);
    if (chargementId != _chargementPageId) return false;

    final dejaLa = clientsPage.map((c) => c.id).toSet();
    clientsPage.addAll(page.elements.where((c) => !dejaLa.contains(c.id)));
    _curseurClients = page.curseur ?? _curseurClients;
    aPlusDeClients.value = page.aPlus;
    return true;
  }

  /// Charge la page suivante de clients.
  Future<void> loadMoreClients() async {
    if (_paginationIndisponible || !aPlusDeClients.value || isLoadingMoreClients.value || _curseurClients == null) return;

    final user = Get.find<AuthController>().currentUser.value;
    if (user == null || user.agenceId == null) return;

    isLoadingMoreClients.value = true;
    try {
      await _ajouterPageSuivante(user.agenceId!, _chargementPageId);
    } catch (e) {
      print('❌ [CLIENT_CONTROLLER] Erreur page suivante clients: $e');
      safeSnackbar('Erreur', 'Impossible de charger la suite des clients');
    } finally {
      isLoadingMoreClients.value = false;
    }
  }

  /// Charge toutes les pages restantes (ne lit que les clients pas encore
  /// charges). Pour la recherche et l'export, qui doivent couvrir tous les
  /// clients et non les seules pages affichees.
  Future<void> chargerTousLesClients() async {
    while (isLoadingMoreClients.value) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (_paginationIndisponible || !aPlusDeClients.value) return;

    final user = Get.find<AuthController>().currentUser.value;
    if (user == null || user.agenceId == null) return;

    final id = _chargementPageId;
    isLoadingMoreClients.value = true;
    try {
      while (aPlusDeClients.value && _curseurClients != null) {
        if (!await _ajouterPageSuivante(user.agenceId!, id)) break;
      }
    } catch (e) {
      print('❌ [CLIENT_CONTROLLER] Erreur chargement complet clients: $e');
      safeSnackbar('Erreur', 'Impossible de charger tous les clients');
    } finally {
      isLoadingMoreClients.value = false;
    }
  }

  /// Apres une ecriture : relit la premiere page, et la liste complete si un
  /// ecran l'avait chargee.
  Future<void> _apresEcriture() async {
    await loadClientsPage();
    if (_listeCompleteChargee) await loadClients();
  }

  Future<void> loadClients() async {
    isLoading.value = true;
    try {
      final authController = Get.find<AuthController>();
      final user = authController.currentUser.value;

      if (user == null || user.agenceId == null) return;

      final clients = await _clientService.getClientsByAgence(user.agenceId!);
      clientsList.value = clients;
      _listeCompleteChargee = true;
    } catch (e) {
      print('❌ [CLIENT_CONTROLLER] Erreur chargement clients: $e');
      safeSnackbar('Erreur', 'Impossible de charger les clients');
    } finally {
      isLoading.value = false;
    }
  }

  Future<ClientModel?> searchByPhone(String telephone) async {
    try {
      final authController = Get.find<AuthController>();
      final user = authController.currentUser.value;

      if (user == null || user.agenceId == null) return null;

      return await _clientService.searchClientByPhone(telephone, user.agenceId!);
    } catch (e) {
      print('❌ [CLIENT_CONTROLLER] Erreur recherche: $e');
      return null;
    }
  }

  Future<ClientModel?> searchByEmail(String email) async {
    try {
      final authController = Get.find<AuthController>();
      final user = authController.currentUser.value;

      if (user == null || user.agenceId == null) return null;

      return await _clientService.searchClientByEmail(email, user.agenceId!);
    } catch (e) {
      print('❌ [CLIENT_CONTROLLER] Erreur recherche par email: $e');
      return null;
    }
  }

  Future<List<ClientModel>> searchMultiCriteria(String query) async {
    try {
      final authController = Get.find<AuthController>();
      final user = authController.currentUser.value;

      if (user == null || user.agenceId == null) return [];

      return await _clientService.searchClientsMultiCriteria(query, user.agenceId!);
    } catch (e) {
      print('❌ [CLIENT_CONTROLLER] Erreur recherche multi-critères: $e');
      return [];
    }
  }

  Future<bool> createClient(ClientModel client) async {
    try {
      await _clientService.createClient(client);
      await _apresEcriture();
      safeSnackbar('Succès', 'Client enregistré');
      return true;
    } catch (e) {
      print('❌ [CLIENT_CONTROLLER] Erreur création: $e');
      safeSnackbar('Erreur', 'Impossible de créer le client');
      return false;
    }
  }

  Future<bool> updateClient(String clientId, Map<String, dynamic> data) async {
    try {
      await _clientService.updateClient(clientId, data);
      await _apresEcriture();
      safeSnackbar('Succès', 'Client mis à jour');
      return true;
    } catch (e) {
      print('❌ [CLIENT_CONTROLLER] Erreur mise à jour: $e');
      safeSnackbar('Erreur', 'Impossible de mettre à jour le client');
      return false;
    }
  }

  Future<void> deleteClient(String clientId) async {
    try {
      await _clientService.deleteClient(clientId);
      await _apresEcriture();
      safeSnackbar('Succès', 'Client supprimé');
    } catch (e) {
      print('❌ [CLIENT_CONTROLLER] Erreur suppression: $e');
      safeSnackbar('Erreur', 'Impossible de supprimer le client');
    }
  }
}
