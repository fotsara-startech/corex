import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:get/get.dart';
import '../models/colis_model.dart';
import '../models/user_model.dart';
import '../services/colis_service.dart';
import '../utils/page_resultat.dart';
import 'auth_controller.dart';
import '../utils/safe_snackbar.dart';

class SuiviController extends GetxController {
  ColisService? _colisService;
  AuthController? _authController;

  ColisService get colisService {
    _colisService ??= Get.find<ColisService>();
    return _colisService!;
  }

  AuthController get authController {
    _authController ??= Get.find<AuthController>();
    return _authController!;
  }

  // Observables
  final RxList<ColisModel> colisList = <ColisModel>[].obs;
  final RxList<ColisModel> filteredColisList = <ColisModel>[].obs;
  final Rx<ColisModel?> selectedColis = Rx<ColisModel?>(null);
  final RxBool isLoading = false.obs;
  final RxString searchQuery = ''.obs;
  final RxString selectedStatutFilter = 'tous'.obs;
  final RxString selectedPaiementFilter = 'tous'.obs; // Nouveau filtre paiement
  final RxString selectedAgenceFilter = 'tous'.obs;
  final RxString selectedCommercialFilter = 'tous'.obs;
  final RxString selectedCoursierFilter = 'tous'.obs;
  final Rx<DateTime?> dateDebutFilter = Rx<DateTime?>(null);
  final Rx<DateTime?> dateFinFilter = Rx<DateTime?>(null);
  final RxBool afficherRetours = false.obs; // Nouveau filtre pour les retours

  // --- Pagination -----------------------------------------------------------
  //
  // La liste se charge par pages de [taillePageListe] colis (les plus recents
  // d'abord) au lieu de lire toute la collection a chaque ouverture. Les
  // filtres (recherche, statut, paiement, agence...) s'appliquent aux colis
  // DEJA charges ; seule la plage de dates est transmise au serveur.
  final RxBool aPlusDeColis = false.obs;
  final RxBool isLoadingMore = false.obs;
  DocumentSnapshot? _curseur;

  /// Passe a vrai si Firestore refuse la requete paginee (index composite
  /// absent ou pas encore construit) : on revient alors au chargement complet.
  bool _paginationIndisponible = false;

  /// Numero du chargement en cours, pour ignorer la reponse d'un chargement
  /// qu'un autre a rendu obsolete (changement de dates, actualisation).
  int _chargementId = 0;
  Timer? _timerDates;

  // Statuts disponibles
  final List<String> statutsDisponibles = [
    'tous',
    'collecte',
    'enregistre',
    'enTransit',
    'arriveDestination',
    'enCoursLivraison',
    'livre',
    'retire',
    'echec',
    'retour',
  ];

  @override
  void onInit() {
    super.onInit();
    loadColis();

    // Écouter les changements de recherche et filtres
    ever(searchQuery, (_) => applyFilters());
    ever(selectedStatutFilter, (_) => applyFilters());
    ever(selectedPaiementFilter, (_) => applyFilters());
    ever(selectedAgenceFilter, (_) => applyFilters());
    ever(selectedCommercialFilter, (_) => applyFilters());
    ever(selectedCoursierFilter, (_) => applyFilters());
    // La plage de dates est appliquee par le serveur (sinon on ne filtrerait
    // que les colis deja charges) : un changement relance la premiere page.
    ever(dateDebutFilter, (_) => _rechargerApresChangementDates());
    ever(dateFinFilter, (_) => _rechargerApresChangementDates());
    ever(afficherRetours, (_) => applyFilters());
  }

  @override
  void onClose() {
    _timerDates?.cancel();
    super.onClose();
  }

  void _rechargerApresChangementDates() {
    // Les deux dates changent souvent ensemble (reinitialisation des filtres) :
    // on attend un instant pour ne lancer qu'un seul chargement.
    _timerDates?.cancel();
    _timerDates = Timer(const Duration(milliseconds: 300), () {
      if (_paginationIndisponible) {
        applyFilters(); // liste complete deja en memoire
      } else {
        loadColis();
      }
    });
  }

  /// Charge la premiere page de colis selon le rôle de l'utilisateur.
  ///
  /// Remet la pagination a zero : a utiliser pour ouvrir ou actualiser l'ecran.
  /// Pour la suite de la liste, voir [chargerPlus].
  Future<void> loadColis() async {
    final id = ++_chargementId;
    try {
      isLoading.value = true;
      final user = authController.currentUser.value;

      if (user == null) {
        safeSnackbar('Erreur', 'Utilisateur non connecté');
        return;
      }

      _curseur = null;

      if (_paginationIndisponible) {
        await _chargerToutSansPagination(user);
        return;
      }

      try {
        final page = await _pageSelonRole(user);
        if (id != _chargementId) return; // un chargement plus recent a pris le relais

        colisList.value = page.elements;
        _curseur = page.curseur;
        aPlusDeColis.value = page.aPlus;
      } on FirebaseException catch (e) {
        if (e.code != 'failed-precondition') rethrow;
        // Index composite manquant ou en cours de construction : la liste reste
        // utilisable, mais sans pagination (lecture complete, comme avant).
        print('⚠️ [SUIVI_CONTROLLER] Index Firestore indisponible, chargement complet: ${e.message}');
        _paginationIndisponible = true;
        await _chargerToutSansPagination(user);
        return;
      }

      applyFilters();
    } catch (e) {
      safeSnackbar('Erreur', 'Impossible de charger les colis: $e');
    } finally {
      if (id == _chargementId) isLoading.value = false;
    }
  }

  /// Charge la page suivante et l'ajoute a la liste. Sans effet s'il n'y en a
  /// plus ou si un chargement est deja en cours.
  Future<void> chargerPlus() async {
    if (_paginationIndisponible || !aPlusDeColis.value || isLoadingMore.value || _curseur == null) return;

    final user = authController.currentUser.value;
    if (user == null) return;

    final id = _chargementId;
    isLoadingMore.value = true;
    try {
      final page = await _pageSelonRole(user, apres: _curseur);
      if (id != _chargementId) return; // la liste a ete rechargee entre-temps

      final dejaLa = colisList.map((c) => c.id).toSet();
      colisList.addAll(page.elements.where((c) => !dejaLa.contains(c.id)));
      _curseur = page.curseur ?? _curseur;
      aPlusDeColis.value = page.aPlus;
      applyFilters();
    } catch (e) {
      safeSnackbar('Erreur', 'Impossible de charger la suite des colis: $e');
    } finally {
      isLoadingMore.value = false;
    }
  }

  /// Charge toutes les pages restantes.
  ///
  /// Pour les actions qui portent sur l'ensemble de la liste (export Excel) :
  /// c'est volontairement une lecture complete, declenchee par l'utilisateur.
  Future<void> chargerTout() async {
    while (isLoadingMore.value) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    while (aPlusDeColis.value && !_paginationIndisponible) {
      final avant = colisList.length;
      await chargerPlus();
      // Aucun progres (erreur reseau) : on s'arrete plutot que de boucler.
      if (colisList.length == avant) break;
    }
  }

  /// Une page de colis, avec le filtre que le rôle impose.
  Future<PageResultat<ColisModel>> _pageSelonRole(UserModel user, {DocumentSnapshot? apres}) {
    final debut = dateDebutFilter.value;
    final fin = dateFinFilter.value;

    switch (user.role) {
      case 'pdg':
        return colisService.getColisPage(debut: debut, fin: fin, apres: apres);
      case 'admin':
      case 'gestionnaire':
      case 'agent':
      case 'caisse':
        if (user.agenceId == null) return Future.value(PageResultat.vide<ColisModel>());
        return colisService.getColisPage(agenceId: user.agenceId, debut: debut, fin: fin, apres: apres);
      case 'commercial':
        return colisService.getColisPage(commercialId: user.id, debut: debut, fin: fin, apres: apres);
      case 'coursier':
        return colisService.getColisPage(coursierId: user.id, debut: debut, fin: fin, apres: apres);
      default:
        return Future.value(PageResultat.vide<ColisModel>());
    }
  }

  /// Chargement complet, sans pagination (repli si l'index Firestore manque).
  Future<void> _chargerToutSansPagination(UserModel user) async {
    List<ColisModel> colis = [];

    switch (user.role) {
      case 'pdg':
        colis = await colisService.getAllColis();
        break;
      case 'admin':
      case 'gestionnaire':
      case 'agent':
      case 'caisse':
        if (user.agenceId != null) {
          colis = await colisService.getColisByAgence(user.agenceId!);
        }
        break;
      case 'commercial':
        colis = await colisService.getColisByCommercial(user.id);
        break;
      case 'coursier':
        colis = await colisService.getColisByCoursier(user.id);
        break;
    }

    colisList.value = colis;
    aPlusDeColis.value = false;
    applyFilters();
  }

  /// Relit UN colis et le remplace dans la liste (et dans [selectedColis]).
  ///
  /// A utiliser apres une modification a la place de [loadColis] : une seule
  /// lecture, et la liste garde ses pages deja chargees. Un rechargement
  /// ramenerait a la premiere page et le colis modifie pourrait en sortir.
  Future<void> rafraichirColis(String colisId) async {
    try {
      final frais = await colisService.getColisById(colisId);
      if (frais == null) return;

      final i = colisList.indexWhere((c) => c.id == colisId);
      if (i >= 0) {
        colisList[i] = frais;
        applyFilters();
      }
      if (selectedColis.value?.id == colisId) selectedColis.value = frais;
    } catch (e) {
      print('⚠️ [SUIVI_CONTROLLER] Rafraichissement du colis $colisId impossible, rechargement: $e');
      await loadColis();
      final updated = colisList.firstWhereOrNull((c) => c.id == colisId);
      if (updated != null) selectedColis.value = updated;
    }
  }

  /// Recherche un colis par numéro de suivi
  Future<void> searchByNumeroSuivi(String numeroSuivi) async {
    try {
      isLoading.value = true;
      final colis = await colisService.searchColisByNumero(numeroSuivi);

      if (colis != null) {
        selectedColis.value = colis;
        safeSnackbar('Succès', 'Colis trouvé: ${colis.numeroSuivi}');
      } else {
        safeSnackbar('Non trouvé', 'Aucun colis avec ce numéro de suivi');
      }
    } catch (e) {
      safeSnackbar('Erreur', 'Erreur lors de la recherche: $e');
    } finally {
      isLoading.value = false;
    }
  }

  /// Applique les filtres sur la liste des colis
  void applyFilters() {
    List<ColisModel> filtered = List.from(colisList);

    // Filtre par recherche (numéro, nom expéditeur, nom destinataire, téléphone)
    if (searchQuery.value.isNotEmpty) {
      final query = searchQuery.value.toLowerCase();
      filtered = filtered.where((colis) {
        return colis.numeroSuivi.toLowerCase().contains(query) ||
            colis.expediteurNom.toLowerCase().contains(query) ||
            colis.destinataireNom.toLowerCase().contains(query) ||
            colis.expediteurTelephone.contains(query) ||
            colis.destinataireTelephone.contains(query);
      }).toList();
    }

    // Filtre par statut
    if (selectedStatutFilter.value != 'tous') {
      filtered = filtered.where((colis) => colis.statut == selectedStatutFilter.value).toList();
    }

    // Filtre par statut de paiement
    if (selectedPaiementFilter.value == 'paye') {
      filtered = filtered.where((colis) => colis.isPaye).toList();
    } else if (selectedPaiementFilter.value == 'non_paye') {
      filtered = filtered.where((colis) => !colis.isPaye).toList();
    }

    // Filtre par agence
    if (selectedAgenceFilter.value != 'tous') {
      filtered = filtered.where((colis) => colis.agenceCorexId == selectedAgenceFilter.value).toList();
    }

    // Filtre par commercial
    if (selectedCommercialFilter.value != 'tous') {
      filtered = filtered.where((colis) => colis.commercialId == selectedCommercialFilter.value).toList();
    }

    // Filtre par coursier
    if (selectedCoursierFilter.value != 'tous') {
      filtered = filtered.where((colis) => colis.coursierId == selectedCoursierFilter.value).toList();
    }

    // Filtre par date
    if (dateDebutFilter.value != null) {
      filtered = filtered.where((colis) => colis.dateCollecte.isAfter(dateDebutFilter.value!) || colis.dateCollecte.isAtSameMomentAs(dateDebutFilter.value!)).toList();
    }

    if (dateFinFilter.value != null) {
      filtered = filtered.where((colis) => colis.dateCollecte.isBefore(dateFinFilter.value!) || colis.dateCollecte.isAtSameMomentAs(dateFinFilter.value!)).toList();
    }

    // Filtre pour afficher/masquer les retours
    if (!afficherRetours.value) {
      filtered = filtered.where((colis) => !colis.isRetour).toList();
    }

    filteredColisList.value = filtered..sort((a, b) => b.dateCollecte.compareTo(a.dateCollecte));
  }

  /// Sélectionne un colis pour afficher les détails
  void selectColis(ColisModel colis) {
    selectedColis.value = colis;
  }

  /// Met à jour le statut d'un colis
  Future<void> updateStatut(String colisId, String newStatut, String? commentaire) async {
    try {
      isLoading.value = true;
      final user = authController.currentUser.value;

      if (user == null) {
        safeSnackbar('Erreur', 'Utilisateur non connecté');
        return;
      }

      // Valider le workflow des statuts
      final colis = colisList.firstWhereOrNull((c) => c.id == colisId) ?? selectedColis.value;
      if (colis == null) {
        safeSnackbar('Erreur', 'Colis non trouvé');
        return;
      }

      if (!_isValidStatutTransition(colis.statut, newStatut)) {
        safeSnackbar('Erreur', 'Transition de statut invalide');
        return;
      }

      await colisService.updateStatut(colisId, newStatut, user.id, commentaire);

      safeSnackbar('Succès', 'Statut mis à jour avec succès');

      // Relit uniquement ce colis (et met a jour le colis selectionne)
      await rafraichirColis(colisId);
    } catch (e) {
      safeSnackbar('Erreur', 'Impossible de mettre à jour le statut: $e');
    } finally {
      isLoading.value = false;
    }
  }

  /// Valide la transition de statut
  bool _isValidStatutTransition(String currentStatut, String newStatut) {
    // Définir les transitions valides
    final Map<String, List<String>> validTransitions = {
      'collecte': ['enregistre', 'annule'],
      'enregistre': ['enTransit', 'annule'],
      'enTransit': ['arriveDestination', 'retour'],
      'arriveDestination': ['enCoursLivraison', 'retire', 'retour'],
      'enCoursLivraison': ['livre', 'echec', 'retour'],
      'echec': ['enCoursLivraison', 'retour'],
      'livre': [],
      'retire': [],
      'retour': ['enTransit'],
      'annule': [],
    };

    return validTransitions[currentStatut]?.contains(newStatut) ?? false;
  }

  /// Réinitialise les filtres
  void resetFilters() {
    searchQuery.value = '';
    selectedStatutFilter.value = 'tous';
    selectedPaiementFilter.value = 'tous';
    selectedAgenceFilter.value = 'tous';
    selectedCommercialFilter.value = 'tous';
    selectedCoursierFilter.value = 'tous';
    dateDebutFilter.value = null;
    dateFinFilter.value = null;
  }

  /// Obtient le libellé d'un statut
  String getStatutLabel(String statut) {
    final Map<String, String> labels = {
      'collecte': 'Collecté',
      'enregistre': 'Enregistré',
      'enTransit': 'En Transit',
      'arriveDestination': 'Arrivé à Destination',
      'enCoursLivraison': 'En Cours de Livraison',
      'livre': 'Livré',
      'retire': 'Retiré',
      'echec': 'Échec de Livraison',
      'retour': 'En Retour',
      'annule': 'Annulé',
    };
    return labels[statut] ?? statut;
  }

  /// Obtient la couleur d'un statut
  String getStatutColor(String statut) {
    final Map<String, String> colors = {
      'collecte': '#FFA500',
      'enregistre': '#4CAF50',
      'enTransit': '#2196F3',
      'arriveDestination': '#9C27B0',
      'enCoursLivraison': '#FF9800',
      'livre': '#4CAF50',
      'retire': '#4CAF50',
      'echec': '#F44336',
      'retour': '#FF5722',
      'annule': '#9E9E9E',
    };
    return colors[statut] ?? '#000000';
  }

  /// Paye un colis et crée une transaction dans la caisse
  Future<void> payerColis(ColisModel colis, {double? montantOverride}) async {
    try {
      isLoading.value = true;
      final user = authController.currentUser.value;

      if (user == null) {
        safeSnackbar('Erreur', 'Utilisateur non connecté');
        return;
      }

      if (colis.isPaye) {
        safeSnackbar('Information', 'Ce colis est déjà payé');
        return;
      }

      final montantAPayer = montantOverride ?? colis.montantTarif;

      await colisService.payerColis(
        colisId: colis.id,
        montant: montantAPayer,
        userId: user.id,
        agenceId: user.agenceId ?? colis.agenceCorexId,
        numeroSuivi: colis.numeroSuivi,
        fraisCollecte: colis.fraisCollecte,
        estPaiementPartiel: montantOverride != null,
        modeLivraison: colis.modeLivraison,
        margeCorex: colis.margeCorex,
      );

      // Remettre montantDejaPaye à 0 après paiement complet
      if (colis.montantDejaPaye > 0) {
        await colisService.updateColis(colis.id, {'montantDejaPaye': 0});
      }

      safeSnackbar(
        'Succès',
        'Paiement enregistré!\nMontant: ${montantAPayer.toStringAsFixed(0)} FCFA',
        duration: const Duration(seconds: 3),
      );

      await rafraichirColis(colis.id);
    } catch (e) {
      print('❌ [SUIVI_CONTROLLER] Erreur paiement colis: $e');
      safeSnackbar('Erreur', 'Impossible d\'enregistrer le paiement: $e');
    } finally {
      isLoading.value = false;
    }
  }
}
