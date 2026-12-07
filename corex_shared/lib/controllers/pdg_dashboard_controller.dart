import 'package:get/get.dart';
import 'dart:async';
import '../models/transaction_model.dart';
import '../models/course_model.dart';
import '../models/colis_model.dart';
import '../models/agence_model.dart';
import '../models/livraison_model.dart';
import '../models/user_model.dart';
import '../models/stats_periode_model.dart';
import '../services/stats_service.dart';
import '../services/colis_service.dart';
import '../services/transaction_service.dart';
import '../services/livraison_service.dart';
import '../services/user_service.dart';
import '../services/agence_service.dart';
import '../services/course_service.dart';
import '../utils/marge_calculator.dart';

class PdgDashboardController extends GetxController {
  // Services - Initialisation sécurisée
  ColisService? _colisService;
  TransactionService? _transactionService;
  LivraisonService? _livraisonService;
  UserService? _userService;
  AgenceService? _agenceService;
  CourseService? _courseService;

  final RxBool isLoading = false.obs;
  final RxString selectedPeriod = 'today'.obs; // today, week, month, year
  final RxString selectedAgence = 'toutes'.obs;

  // KPIs Financiers
  final RxDouble caTotal = 0.0.obs;
  final RxDouble caAujourdhui = 0.0.obs;
  final RxDouble caMois = 0.0.obs;
  final RxDouble caAnnee = 0.0.obs;
  final RxDouble margeNette = 0.0.obs;
  final RxDouble margeBrute = 0.0.obs;
  final RxDouble creances = 0.0.obs;
  final RxDouble commissionsTotales = 0.0.obs;
  final RxDouble croissanceCA = 0.0.obs;

  // KPIs Opérationnels
  final RxInt colisTotal = 0.obs;
  final RxInt colisAujourdhui = 0.obs;
  final RxInt colisMois = 0.obs;
  final RxInt livraisonsTotal = 0.obs;
  final RxInt livraisonsReussies = 0.obs;
  final RxDouble tauxLivraison = 0.0.obs;
  final RxDouble delaiMoyen = 0.0.obs;
  final RxInt retours = 0.obs;
  final RxDouble tauxRetours = 0.0.obs;

  // KPIs Croissance
  final RxInt nouveauxClients = 0.obs;
  final RxInt clientsActifs = 0.obs;
  final RxDouble croissanceVolume = 0.0.obs;
  final RxInt agencesActives = 0.obs;
  final RxInt zonesDesservies = 0.obs;
  // KPIs RH
  final RxInt utilisateursActifs = 0.obs;
  final RxInt coursiersActifs = 0.obs;
  final RxDouble productiviteMoyenne = 0.0.obs;

  // Données pour graphiques
  final RxList<Map<String, dynamic>> evolutionCA = <Map<String, dynamic>>[].obs;
  final RxList<Map<String, dynamic>> evolutionVolume = <Map<String, dynamic>>[].obs;
  final RxList<Map<String, dynamic>> repartitionStatuts = <Map<String, dynamic>>[].obs;
  final RxList<Map<String, dynamic>> performanceAgences = <Map<String, dynamic>>[].obs;
  final RxList<Map<String, dynamic>> topCoursiers = <Map<String, dynamic>>[].obs;
  final RxList<Map<String, dynamic>> motifsEchec = <Map<String, dynamic>>[].obs;

  // Alertes critiques
  final RxList<Map<String, dynamic>> alertesCritiques = <Map<String, dynamic>>[].obs;

  Timer? _autoRefreshTimer;

  /// Donnees brutes du rafraichissement en cours.
  ///
  /// Tout le tableau de bord lit desormais ICI plutot que dans Firestore :
  /// une seule serie de requetes par rafraichissement, puis uniquement du
  /// filtrage en memoire. Voir [_chargerSnapshot].
  _DashboardSnapshot _snap = _DashboardSnapshot.vide();

  final StatsService _statsService = StatsService.instance;

  @override
  void onInit() {
    super.onInit();

    // Attendre que les services soient disponibles avant d'initialiser
    _waitForServicesAndInitialize();

    // Recharger les données quand la période change
    ever(selectedPeriod, (_) => loadDashboardData());
    ever(selectedAgence, (_) => loadDashboardData());

    // Actualisation automatique : desactivee, voir _startAutoRefresh().
    _startAutoRefresh();
  }

  /// Attend que les services soient disponibles avant d'initialiser
  Future<void> _waitForServicesAndInitialize() async {
    int attempts = 0;
    const maxAttempts = 15;
    const delayBetweenAttempts = Duration(milliseconds: 800);

    while (attempts < maxAttempts) {
      attempts++;
      print('🔄 [PDG_DASHBOARD] Tentative $attempts/$maxAttempts d\'initialisation des services...');

      // Vérifier d'abord si les services sont enregistrés dans GetX
      print('   Vérification GetX:');
      print('   - ColisService: ${Get.isRegistered<ColisService>()}');
      print('   - TransactionService: ${Get.isRegistered<TransactionService>()}');
      print('   - LivraisonService: ${Get.isRegistered<LivraisonService>()}');
      print('   - UserService: ${Get.isRegistered<UserService>()}');
      print('   - AgenceService: ${Get.isRegistered<AgenceService>()}');

      _initializeServices();

      // Vérifier si tous les services essentiels sont disponibles
      if (_colisService != null && _transactionService != null && _livraisonService != null && _userService != null && _agenceService != null) {
        print('✅ [PDG_DASHBOARD] Tous les services sont disponibles, chargement des données...');

        // Délai supplémentaire pour s'assurer que tout est prêt
        await Future.delayed(const Duration(milliseconds: 500));

        // Charger les données
        loadDashboardData();
        return;
      }

      if (attempts < maxAttempts) {
        print('⚠️ [PDG_DASHBOARD] Services manquants, nouvelle tentative dans ${delayBetweenAttempts.inMilliseconds}ms...');
        await Future.delayed(delayBetweenAttempts);
      }
    }

    print('❌ [PDG_DASHBOARD] Impossible d\'initialiser tous les services après $maxAttempts tentatives');
    print('   - ColisService: ${_colisService != null ? "✅" : "❌"}');
    print('   - TransactionService: ${_transactionService != null ? "✅" : "❌"}');
    print('   - LivraisonService: ${_livraisonService != null ? "✅" : "❌"}');
    print('   - UserService: ${_userService != null ? "✅" : "❌"}');
    print('   - AgenceService: ${_agenceService != null ? "✅" : "❌"}');
  }

  @override
  void onClose() {
    _autoRefreshTimer?.cancel();
    super.onClose();
  }

  /// Initialise les services de manière sécurisée
  void _initializeServices() {
    try {
      if (Get.isRegistered<ColisService>()) {
        _colisService = Get.find<ColisService>();
      }
      if (Get.isRegistered<TransactionService>()) {
        _transactionService = Get.find<TransactionService>();
      }
      if (Get.isRegistered<LivraisonService>()) {
        _livraisonService = Get.find<LivraisonService>();
      }
      if (Get.isRegistered<UserService>()) {
        _userService = Get.find<UserService>();
      }
      if (Get.isRegistered<AgenceService>()) {
        _agenceService = Get.find<AgenceService>();
      }
      if (Get.isRegistered<CourseService>()) {
        _courseService = Get.find<CourseService>();
      }

      // Log détaillé du statut
      if (_colisService != null && _transactionService != null && _livraisonService != null && _userService != null && _agenceService != null) {
        print('✅ [PDG_DASHBOARD] Tous les services sont disponibles');
      } else {
        print('⚠️ [PDG_DASHBOARD] Services manquants:');
        if (_colisService == null) print('   - ColisService: ❌');
        if (_transactionService == null) print('   - TransactionService: ❌');
        if (_livraisonService == null) print('   - LivraisonService: ❌');
        if (_userService == null) print('   - UserService: ❌');
        if (_agenceService == null) print('   - AgenceService: ❌');
      }
    } catch (e) {
      print('⚠️ [PDG_DASHBOARD] Erreur initialisation services: $e');
    }
  }

  /// Actualisation automatique — DESACTIVEE.
  ///
  /// Un chargement complet de ce tableau de bord represente plusieurs
  /// milliers de lectures Firestore (voir loadDashboardData et les methodes
  /// _loadReal*). Avec un timer de 15 minutes, un poste laisse ouvert la
  /// nuit sur cet ecran consommait a lui seul la totalite du quota gratuit
  /// quotidien, sans que personne ne regarde.
  ///
  /// L'ecran dispose d'un bouton d'actualisation manuelle (refreshData).
  /// Ne reactiver ce timer qu'une fois les agregats pre-calcules en place.
  void _startAutoRefresh() {
    // Intentionnellement vide.
  }

  Future<void> loadDashboardData() async {
    isLoading.value = true;
    try {
      print('🔄 [PDG_DASHBOARD] Chargement des données...');

      // Charger les données de base avec des valeurs par défaut
      await _loadBasicData();

      print('✅ [PDG_DASHBOARD] Données chargées avec succès');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] Erreur: $e');
      _setDefaultValues();
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _loadBasicData() async {
    final period = _getPeriodDates();

    // UNE seule serie de requetes Firestore pour tout le tableau de bord.
    await _chargerSnapshot(period['debut']!, period['fin']!);

    // Charger les données de manière sécurisée
    await Future.wait([
      _loadKPIsFinanciers(period['debut']!, period['fin']!),
      _loadKPIsOperationnels(period['debut']!, period['fin']!),
      _loadKPIsCroissance(period['debut']!, period['fin']!),
      _loadKPIsRH(),
      _loadGraphiquesData(period['debut']!, period['fin']!),
      _loadAlertesCritiques(),
    ]);
  }

  void _setDefaultValues() {
    // Valeurs à 0 en cas d'erreur (pas de données de démo)
    caTotal.value = 0.0;
    caAujourdhui.value = 0.0;
    caMois.value = 0.0;
    margeNette.value = 0.0;
    colisTotal.value = 0;
    colisAujourdhui.value = 0;
    tauxLivraison.value = 0.0;
    clientsActifs.value = 0;

    // Vider les graphiques
    evolutionCA.clear();
    evolutionVolume.clear();
    repartitionStatuts.clear();
    performanceAgences.clear();
    topCoursiers.clear();
  }

  List<Map<String, dynamic>> _generateDemoEvolutionData(String type) {
    final now = DateTime.now();
    return List.generate(7, (index) {
      final date = now.subtract(Duration(days: 6 - index));
      return {
        'date': date,
        'label': '${date.day}/${date.month}',
        type == 'CA' ? 'ca' : 'volume': type == 'CA' ? (50000 + (index * 10000)).toDouble() : (20 + (index * 5)),
      };
    });
  }

  List<Map<String, dynamic>> _generateDemoStatusData() {
    return [
      {'statut': 'livre', 'count': 45, 'pourcentage': 60.0},
      {'statut': 'enCours', 'count': 20, 'pourcentage': 26.7},
      {'statut': 'collecte', 'count': 10, 'pourcentage': 13.3},
    ];
  }

  List<Map<String, dynamic>> _generateDemoAgenceData() {
    return [
      {'agence': 'Agence Centre', 'ca': 150000.0, 'volume': 45},
      {'agence': 'Agence Nord', 'ca': 120000.0, 'volume': 38},
      {'agence': 'Agence Sud', 'ca': 95000.0, 'volume': 32},
    ];
  }

  List<Map<String, dynamic>> _generateDemoCoursierData() {
    return [
      {'nom': 'Coursier A', 'livraisons': 25, 'tauxReussite': 95.0},
      {'nom': 'Coursier B', 'livraisons': 22, 'tauxReussite': 92.0},
      {'nom': 'Coursier C', 'livraisons': 18, 'tauxReussite': 88.0},
    ];
  }

  Map<String, DateTime> _getPeriodDates() {
    final now = DateTime.now();
    DateTime debut, fin;

    switch (selectedPeriod.value) {
      case 'today':
        debut = DateTime(now.year, now.month, now.day);
        fin = DateTime(now.year, now.month, now.day, 23, 59, 59);
        break;
      case 'week':
        final weekStart = now.subtract(Duration(days: now.weekday - 1));
        debut = DateTime(weekStart.year, weekStart.month, weekStart.day);
        fin = DateTime(now.year, now.month, now.day, 23, 59, 59);
        break;
      case 'month':
        debut = DateTime(now.year, now.month, 1);
        fin = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
        break;
      case 'year':
        debut = DateTime(now.year, 1, 1);
        fin = DateTime(now.year, 12, 31, 23, 59, 59);
        break;
      default:
        debut = DateTime(now.year, now.month, now.day);
        fin = DateTime(now.year, now.month, now.day, 23, 59, 59);
    }

    return {'debut': debut, 'fin': fin};
  }

  Future<void> _loadKPIsFinanciers(DateTime debut, DateTime fin) async {
    try {
      if (_transactionService == null || _agenceService == null) {
        throw Exception('Services TransactionService ou AgenceService non initialisés');
      }

      print('🔄 [PDG_DASHBOARD] Chargement KPIs financiers...');

      // Récupérer les vraies données
      caTotal.value = _caRecettes(debut, fin);
      final totalDepenses = _caDepenses(debut, fin);

      // Marge brute (ce que COREX gagne concrètement sur les opérations) :
      // même calcul que le dashboard Caisse (voir marge_calculator.dart),
      // pour que les deux écrans affichent toujours le même chiffre.
      margeBrute.value = _margeBrutePeriode(debut, fin);
      margeNette.value = margeBrute.value - totalDepenses;

      // CA aujourd'hui
      final aujourdhui = DateTime.now();
      final debutJour = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);
      final finJour = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day, 23, 59, 59);
      caAujourdhui.value = _caRecettes(debutJour, finJour);

      // CA mois
      final debutMois = DateTime(aujourdhui.year, aujourdhui.month, 1);
      final finMois = DateTime(aujourdhui.year, aujourdhui.month + 1, 0, 23, 59, 59);
      caMois.value = _caRecettes(debutMois, finMois);

      // CA année
      final debutAnnee = DateTime(aujourdhui.year, 1, 1);
      final finAnnee = DateTime(aujourdhui.year, 12, 31, 23, 59, 59);
      caAnnee.value = _caRecettes(debutAnnee, finAnnee);

      // Commissions COREX
      commissionsTotales.value = _caCommissions(debut, fin);

      // Créances (colis non payés)
      // resteAPayer, et non montantTarif : ce dernier ignore les paiements
      // partiels déjà encaissés et gonfle donc les créances.
      creances.value = _snap.colisNonPayes.fold(0.0, (sum, c) => sum + c.resteAPayer);

      // Croissance CA (comparaison avec période précédente)
      _calculateCroissanceCA(debut, fin);

      print('✅ [PDG_DASHBOARD] KPIs financiers chargés: CA Aujourd\'hui=${caAujourdhui.value}, CA Mois=${caMois.value}, CA Année=${caAnnee.value}');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] ERREUR CRITIQUE KPIs financiers: $e');
      // Mettre à 0 au lieu de charger des données de démo
      caTotal.value = 0.0;
      caAujourdhui.value = 0.0;
      caMois.value = 0.0;
      caAnnee.value = 0.0;
      margeNette.value = 0.0;
      margeBrute.value = 0.0;
      creances.value = 0.0;
      commissionsTotales.value = 0.0;
      croissanceCA.value = 0.0;
      rethrow;
    }
  }

  void _loadDemoKPIsFinanciers() {
    // Valeurs de démonstration
    caAujourdhui.value = 75000.0;
    caMois.value = 850000.0;
    caAnnee.value = 5200000.0;
    margeNette.value = 125000.0;
    creances.value = 45000.0;
    commissionsTotales.value = 85000.0;
    croissanceCA.value = 12.5;
  }

  Future<void> _loadKPIsOperationnels(DateTime debut, DateTime fin) async {
    try {
      if (_colisService == null || _livraisonService == null) {
        throw Exception('Services ColisService ou LivraisonService non initialisés');
      }

      print('🔄 [PDG_DASHBOARD] Chargement KPIs opérationnels...');

      // Récupérer les vraies données
      // Détail des colis : nécessaire pour le délai moyen (dates de
      // livraison). Les simples comptages passent par les agrégats.
      final colis = _colisPeriode(debut, fin);
      colisTotal.value = _nbColis(debut, fin);

      // Colis aujourd'hui
      final aujourdhui = DateTime.now();
      final debutJour = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);
      final finJour = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day, 23, 59, 59);
      colisAujourdhui.value = _nbColis(debutJour, finJour);

      // Colis mois
      final debutMois = DateTime(aujourdhui.year, aujourdhui.month, 1);
      final finMois = DateTime(aujourdhui.year, aujourdhui.month + 1, 0, 23, 59, 59);
      colisMois.value = _nbColis(debutMois, finMois);

      // Livraisons
      final livraisons = _livraisonsPeriode(debut, fin);
      livraisonsTotal.value = livraisons.length;
      livraisonsReussies.value = livraisons.where((l) => l.statut == 'livree').length;

      if (livraisonsTotal.value > 0) {
        tauxLivraison.value = (livraisonsReussies.value / livraisonsTotal.value) * 100;
      } else {
        tauxLivraison.value = 0.0;
      }

      // Délai moyen de livraison
      final colisLivres = colis.where((c) => c.dateLivraison != null).toList();
      if (colisLivres.isNotEmpty) {
        final delais = colisLivres.map((c) => c.dateLivraison!.difference(c.dateCollecte).inHours).toList();
        delaiMoyen.value = delais.reduce((a, b) => a + b) / delais.length;
      } else {
        delaiMoyen.value = 0.0;
      }

      // Retours
      retours.value = _nbRetours(debut, fin);
      if (colisTotal.value > 0) {
        tauxRetours.value = (retours.value / colisTotal.value) * 100;
      } else {
        tauxRetours.value = 0.0;
      }

      print('✅ [PDG_DASHBOARD] KPIs opérationnels chargés: Colis Aujourd\'hui=${colisAujourdhui.value}, Taux Livraison=${tauxLivraison.value.toStringAsFixed(1)}%');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] ERREUR CRITIQUE KPIs opérationnels: $e');
      // Mettre à 0 au lieu de charger des données de démo
      colisAujourdhui.value = 0;
      colisMois.value = 0;
      colisTotal.value = 0;
      livraisonsTotal.value = 0;
      livraisonsReussies.value = 0;
      tauxLivraison.value = 0.0;
      delaiMoyen.value = 0.0;
      retours.value = 0;
      tauxRetours.value = 0.0;
      rethrow;
    }
  }

  void _loadDemoKPIsOperationnels() {
    // Valeurs de démonstration
    colisAujourdhui.value = 45;
    colisMois.value = 1250;
    colisTotal.value = 1250;
    livraisonsTotal.value = 1180;
    livraisonsReussies.value = 1062;
    tauxLivraison.value = 90.0;
    delaiMoyen.value = 18.5;
    retours.value = 25;
    tauxRetours.value = 2.0;
  }

  Future<void> _loadKPIsCroissance(DateTime debut, DateTime fin) async {
    try {
      if (_colisService == null || _agenceService == null) {
        throw Exception('Services ColisService ou AgenceService non initialisés');
      }

      print('🔄 [PDG_DASHBOARD] Chargement KPIs croissance...');

      // Nouveaux clients (basé sur première commande)
      final colis = _colisPeriode(debut, fin);
      final clientsIds = colis.map((c) => c.expediteurTelephone).toSet();

      // Clients actifs (ayant envoyé au moins un colis)
      clientsActifs.value = clientsIds.length;

      // Croissance volume (comparaison avec période précédente)
      _calculateCroissanceVolume(debut, fin);

      // Agences actives
      agencesActives.value = _snap.agences.where((a) => a.isActive).length;

      // Zones desservies (approximation basée sur les livraisons)
      // « Hors zone » (expéditions, retraits au bureau) n'est pas une zone
      // desservie : ne pas la compter.
      final zones = _livraisonsPeriode(debut, fin).map((l) => l.zone).where((z) => z.isNotEmpty && z != LivraisonModel.zoneHorsZone).toSet();
      zonesDesservies.value = zones.length;

      print('✅ [PDG_DASHBOARD] KPIs croissance chargés: Clients Actifs=${clientsActifs.value}, Agences=${agencesActives.value}');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] ERREUR CRITIQUE KPIs croissance: $e');
      // Mettre à 0 au lieu de charger des données de démo
      clientsActifs.value = 0;
      nouveauxClients.value = 0;
      croissanceVolume.value = 0.0;
      agencesActives.value = 0;
      zonesDesservies.value = 0;
      rethrow;
    }
  }

  void _loadDemoKPIsCroissance() {
    // Valeurs de démonstration
    clientsActifs.value = 245;
    nouveauxClients.value = 18;
    croissanceVolume.value = 8.3;
    agencesActives.value = 5;
    zonesDesservies.value = 12;
  }

  Future<void> _loadKPIsRH() async {
    try {
      if (_userService == null) {
        throw Exception('Service UserService non initialisé');
      }

      print('🔄 [PDG_DASHBOARD] Chargement KPIs RH...');

      final users = _snap.users;

      // Utilisateurs actifs (connectés dans les 7 derniers jours)
      final seuilActivite = DateTime.now().subtract(const Duration(days: 7));
      utilisateursActifs.value = users.where((u) => u.isActive && (u.lastLogin?.isAfter(seuilActivite) ?? false)).length;

      // Coursiers actifs
      coursiersActifs.value = users.where((u) => (u.role == 'coursier' || u.role == 'chef_coursier') && u.isActive).length;

      // Productivité moyenne (livraisons par coursier par jour)
      if (coursiersActifs.value > 0) {
        final aujourdhui = DateTime.now();
        final debutJour = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);
        final finJour = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day, 23, 59, 59);
        final livraisonsJour = _livraisonsPeriode(debutJour, finJour);
        productiviteMoyenne.value = livraisonsJour.length / coursiersActifs.value;
      } else {
        productiviteMoyenne.value = 0.0;
      }

      print('✅ [PDG_DASHBOARD] KPIs RH chargés: Utilisateurs Actifs=${utilisateursActifs.value}, Coursiers=${coursiersActifs.value}');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] ERREUR CRITIQUE KPIs RH: $e');
      // Mettre à 0 au lieu de charger des données de démo
      utilisateursActifs.value = 0;
      coursiersActifs.value = 0;
      productiviteMoyenne.value = 0.0;
      rethrow;
    }
  }

  void _loadDemoKPIsRH() {
    // Valeurs de démonstration
    utilisateursActifs.value = 28;
    coursiersActifs.value = 12;
    productiviteMoyenne.value = 3.8;
  }

  Future<void> _loadGraphiquesData(DateTime debut, DateTime fin) async {
    try {
      if (_colisService == null || _livraisonService == null || _agenceService == null) {
        throw Exception('Services non initialisés pour les graphiques');
      }

      print('🔄 [PDG_DASHBOARD] Chargement graphiques...');

      // Évolution CA (7 derniers jours) - Données réelles
      await _loadRealEvolutionCA();

      // Évolution volume (7 derniers jours) - Données réelles
      await _loadRealEvolutionVolume();

      // Répartition statuts colis - Données réelles
      await _loadRealRepartitionStatuts(debut, fin);

      // Performance agences - Données réelles
      await _loadRealPerformanceAgences(debut, fin);

      // Top coursiers - Données réelles
      await _loadRealTopCoursiers(debut, fin);

      // Motifs d'échec - Données réelles
      await _loadRealMotifsEchec(debut, fin);

      print('✅ [PDG_DASHBOARD] Graphiques chargés depuis Firebase');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] ERREUR CRITIQUE graphiques: $e');
      // Vider les listes au lieu de charger des données de démo
      evolutionCA.clear();
      evolutionVolume.clear();
      repartitionStatuts.clear();
      performanceAgences.clear();
      topCoursiers.clear();
      motifsEchec.clear();
      rethrow;
    }
  }

  void _loadDemoGraphiquesData() {
    // Données de démonstration
    evolutionCA.value = _generateDemoEvolutionData('CA');
    evolutionVolume.value = _generateDemoEvolutionData('Volume');
    repartitionStatuts.value = _generateDemoStatusData();
    performanceAgences.value = _generateDemoAgenceData();
    topCoursiers.value = _generateDemoCoursierData();
    motifsEchec.value = [
      {'motif': 'Destinataire absent', 'count': 15},
      {'motif': 'Adresse incorrecte', 'count': 8},
      {'motif': 'Refus du colis', 'count': 5},
    ];
  }

  Future<void> _loadAlertesCritiques() async {
    try {
      alertesCritiques.clear();

      // Exemple d'alertes basées sur les KPIs
      if (tauxLivraison.value < 85) {
        alertesCritiques.add({'type': 'warning', 'titre': 'Taux de livraison faible', 'message': 'Taux actuel: ${tauxLivraison.value.toStringAsFixed(1)}%', 'action': 'Analyser les motifs d\'échec'});
      }

      if (creances.value > caAujourdhui.value * 2) {
        alertesCritiques.add({'type': 'error', 'titre': 'Créances élevées', 'message': '${creances.value.toStringAsFixed(0)} FCFA en impayés', 'action': 'Relancer les paiements'});
      }
    } catch (e) {
      print('⚠️ [PDG_DASHBOARD] Erreur alertes: $e');
    }
  }

  void changePeriod(String period) {
    selectedPeriod.value = period;
  }

  void changeAgence(String agenceId) {
    selectedAgence.value = agenceId;
  }

  /// Actualisation demandée par l'utilisateur : repart d'un cache vide pour
  /// que le bouton relise réellement agences et utilisateurs, au lieu de
  /// resservir des données mises en cache il y a quelques minutes.
  void refreshData() {
    _agenceService?.invaliderCache();
    _userService?.invaliderCache();
    loadDashboardData();
  }

  /// Vrai si le tableau de bord s'appuie sur les agrégats pré-calculés.
  /// Faux tant qu'aucun recalcul n'a été lancé : l'affichage est alors
  /// correct mais coûteux (requêtes directes).
  bool get utiliseAgregats => _snap.agregatsUtilisables;

  /// (Re)construit les agrégats du tableau de bord depuis les collections
  /// sources, sur [depuisAnnees] années en arrière.
  ///
  /// À lancer une fois après la mise en service, pour reprendre
  /// l'historique : les compteurs ne s'alimentent tout seuls que pour les
  /// opérations postérieures au déploiement. Opération lourde et ponctuelle.
  Future<RapportRecalcul> recalculerAgregats({int depuisAnnees = 2}) async {
    isLoading.value = true;
    try {
      final now = DateTime.now();
      final rapport = await _statsService.recalculer(
        debut: DateTime(now.year - depuisAnnees, 1, 1),
        fin: DateTime(now.year, now.month, now.day, 23, 59, 59),
      );
      if (rapport.succes) {
        await loadDashboardData();
      }
      return rapport;
    } finally {
      isLoading.value = false;
    }
  }

  // ====================================================================
  // CHARGEMENT UNIQUE DES DONNEES
  //
  // Avant : chaque KPI refaisait ses propres requetes. Un rafraichissement
  // declenchait ~17 lectures completes de la collection agences, 12 series
  // de requetes transactions agence par agence, 13 requetes colis (dont 7
  // jour par jour pour le graphe d'evolution), la collection colis entiere
  // pour la marge, et une requete courses par agence. Soit plusieurs
  // milliers de documents factures, les memes relus jusqu'a 12 fois.
  //
  // Maintenant : 8 requetes bornees, une seule fois, puis tout le reste se
  // calcule en memoire via _transactionsPeriode / _colisPeriode /
  // _livraisonsPeriode.
  // ====================================================================

  /// Plus petite fenetre englobant toutes les bornes demandees.
  ({DateTime debut, DateTime fin}) _fenetre(List<DateTime> basses, List<DateTime> hautes) {
    final b = [...basses]..sort();
    final h = [...hautes]..sort();
    return (debut: b.first, fin: h.last);
  }

  /// Charge en une passe toutes les donnees brutes du rafraichissement.
  ///
  /// Chaque collection a sa PROPRE fenetre, calculee au plus juste a partir
  /// des seuls KPI qui la consomment. Une fenetre commune a tout aurait
  /// impose un an de colis et de livraisons simplement parce que le CA
  /// annuel, lui, a besoin d'un an de transactions.
  Future<void> _chargerSnapshot(DateTime debut, DateTime fin) async {
    final now = DateTime.now();
    final dureePeriode = fin.difference(debut);

    final debutPrecedent = debut.subtract(dureePeriode); // taux de croissance
    final debutJour = DateTime(now.year, now.month, now.day);
    final debutMois = DateTime(now.year, now.month, 1);
    final debutAnnee = DateTime(now.year, 1, 1);
    final debutEvolution = debutJour.subtract(const Duration(days: 6)); // graphes 7 jours

    // Transactions : CA periode + jour + mois + annee + periode precedente
    // + graphe d'evolution sur 7 jours.
    final fTransactions = _fenetre(
      [debut, debutPrecedent, debutJour, debutMois, debutAnnee, debutEvolution],
      [fin, now],
    );

    // Colis (axe dateCollecte) : volumes periode + jour + mois, croissance
    // et graphe d'evolution. Pas besoin de l'annee entiere.
    final fColis = _fenetre(
      [debut, debutPrecedent, debutJour, debutMois, debutEvolution],
      [fin, now],
    );

    // Livraisons : taux de livraison sur la periode + productivite du jour.
    final fLivraisons = _fenetre([debut, debutJour], [fin, now]);

    // Marge brute : calculee sur la seule periode selectionnee.
    final fMarge = _fenetre([debut], [fin]);

    // Les agregats pre-calcules couvrent-ils tout ce qu'on va leur demander ?
    // Sans repere de couverture, une periode sans activite et une periode
    // jamais calculee rendent toutes deux zero : on ne peut pas s'y fier.
    final couverture = await _statsService.couvertureDepuis();
    final besoinAgregats = fTransactions.debut;
    final agregatsUtilisables = couverture != null && !besoinAgregats.isBefore(couverture);

    if (!agregatsUtilisables) {
      print('ℹ️ [PDG_DASHBOARD] Agrégats non disponibles depuis '
          '${besoinAgregats.toIso8601String().substring(0, 10)} '
          '(couverture: ${couverture?.toIso8601String().substring(0, 10) ?? 'aucune'}) '
          '— repli sur les requêtes directes');
    }

    // Avec agregats, les colis ne sont plus lus que sur la periode affichee
    // (pour le delai moyen, la repartition par statut, les clients actifs et
    // la performance par agence, qui ont besoin du detail des documents).
    // Les simples comptages viennent des agregats.
    final fColisEffective = agregatsUtilisables ? _fenetre([debut], [fin, now]) : fColis;

    print('🔄 [PDG_DASHBOARD] Chargement — colis depuis '
        '${fColisEffective.debut.toIso8601String().substring(0, 10)}, '
        'agrégats: ${agregatsUtilisables ? "oui" : "non"}');

    try {
      final resultats = await Future.wait([
        _agenceService?.getAllAgencesCached() ?? Future.value(<AgenceModel>[]),
        _userService?.getAllUsersCached() ?? Future.value(<UserModel>[]),
        // Transactions : inutiles des que les agregats sont exploitables.
        agregatsUtilisables
            ? Future.value(<TransactionModel>[])
            : (_transactionService?.getAllTransactions(fTransactions.debut, fTransactions.fin) ?? Future.value(<TransactionModel>[])),
        _colisService?.getColisByPeriod(fColisEffective.debut, fColisEffective.fin) ?? Future.value(<ColisModel>[]),
        // Marge : agregee, donc pas besoin du detail des colis/courses payes.
        agregatsUtilisables
            ? Future.value(<ColisModel>[])
            : (_colisService?.getColisPayesByPeriode(fMarge.debut, fMarge.fin) ?? Future.value(<ColisModel>[])),
        agregatsUtilisables
            ? Future.value(<CourseModel>[])
            : (_courseService?.getCoursesPayeesByPeriode(fMarge.debut, fMarge.fin) ?? Future.value(<CourseModel>[])),
        _livraisonService?.getLivraisonsByPeriod(fLivraisons.debut, fLivraisons.fin) ?? Future.value(<LivraisonModel>[]),
        _colisService?.getColisNonPayes() ?? Future.value(<ColisModel>[]),
        // Agregats : journaliers pour les fenetres courtes, mensuels pour
        // l'annee et les mois entiers.
        agregatsUtilisables
            ? _statsService.statsJournalieres(debutJour.subtract(const Duration(days: 45)), now)
            : Future.value(<StatsPeriodeModel>[]),
        agregatsUtilisables
            ? _statsService.statsMensuelles(
                [debutAnnee, StatsService.debutDuMois(debutPrecedent)].reduce((a, b) => a.isBefore(b) ? a : b),
                now,
              )
            : Future.value(<StatsPeriodeModel>[]),
      ]);

      _snap = _DashboardSnapshot(
        agences: resultats[0] as List<AgenceModel>,
        users: resultats[1] as List<UserModel>,
        transactions: resultats[2] as List<TransactionModel>,
        colisParCollecte: resultats[3] as List<ColisModel>,
        colisParPaiement: resultats[4] as List<ColisModel>,
        coursesParPaiement: resultats[5] as List<CourseModel>,
        livraisons: resultats[6] as List<LivraisonModel>,
        colisNonPayes: resultats[7] as List<ColisModel>,
        statsJour: resultats[8] as List<StatsPeriodeModel>,
        statsMois: resultats[9] as List<StatsPeriodeModel>,
        agregatsUtilisables: agregatsUtilisables,
      );

      print('✅ [PDG_DASHBOARD] Snapshot: ${_snap.colisParCollecte.length} colis, '
          '${_snap.livraisons.length} livraisons, ${_snap.transactions.length} transactions, '
          '${_snap.statsJour.length} agrégats jour + ${_snap.statsMois.length} mois');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] Erreur chargement snapshot: $e');
      _snap = _DashboardSnapshot.vide();
    }
  }

  // --- Accesseurs en memoire (aucune lecture Firestore) ---

  /// Transactions sur une sous-periode. Remplace l'ancien
  /// `_getTransactionsByPeriod`, qui relisait la collection agences puis
  /// interrogeait Firestore une fois par agence, a chaque appel.
  List<TransactionModel> _transactionsPeriode(DateTime debut, DateTime fin) {
    return _snap.transactions.where((t) => !t.date.isBefore(debut) && !t.date.isAfter(fin)).toList();
  }

  /// Colis sur une sous-periode, bornes par `dateCollecte` (axe operationnel).
  List<ColisModel> _colisPeriode(DateTime debut, DateTime fin) {
    return _snap.colisParCollecte.where((c) => !c.dateCollecte.isBefore(debut) && !c.dateCollecte.isAfter(fin)).toList();
  }

  /// Livraisons sur une sous-periode, bornees par `dateCreation`.
  List<LivraisonModel> _livraisonsPeriode(DateTime debut, DateTime fin) {
    return _snap.livraisons.where((l) => !l.dateCreation.isBefore(debut) && !l.dateCreation.isAfter(fin)).toList();
  }

  // --- Metriques : agregats pre-calcules, ou repli sur les documents ---
  //
  // Chaque metrique expose UN accesseur qui choisit sa source. Le code des
  // KPI n'a donc pas a savoir si les agregats sont disponibles.

  /// Vrai si [debut]..[fin] couvre des mois civils entiers, auquel cas les
  /// agregats mensuels suffisent (annee, mois en cours). Sinon il faut la
  /// granularite journaliere. Logique partagee avec StatsService pour que
  /// l'ecriture et la lecture ne puissent pas diverger.
  bool _couvreMoisEntiers(DateTime debut, DateTime fin) => StatsService.couvreMoisEntiers(debut, fin);

  /// Somme un champ d'agrégat sur une période, à la bonne granularité.
  double _sommeAgregat(
    num Function(StatsPeriodeModel) champ,
    DateTime debut,
    DateTime fin, {
    String? agenceId,
  }) {
    final source = _couvreMoisEntiers(debut, fin) ? _snap.statsMois : _snap.statsJour;

    return source
        .where((s) => !s.date.isBefore(debut) && !s.date.isAfter(fin))
        .where((s) => agenceId == null || s.agenceId == agenceId)
        .fold(0.0, (total, s) => total + champ(s).toDouble());
  }

  /// Chiffre d'affaires (recettes) d'une période.
  double _caRecettes(DateTime debut, DateTime fin, {String? agenceId}) {
    if (_snap.agregatsUtilisables) {
      return _sommeAgregat((s) => s.caRecettes, debut, fin, agenceId: agenceId);
    }
    return _transactionsPeriode(debut, fin)
        .where((t) => t.type == 'recette' && (agenceId == null || t.agenceId == agenceId))
        .fold(0.0, (sum, t) => sum + t.montant);
  }

  /// Dépenses d'une période.
  double _caDepenses(DateTime debut, DateTime fin) {
    if (_snap.agregatsUtilisables) {
      return _sommeAgregat((s) => s.caDepenses, debut, fin);
    }
    return _transactionsPeriode(debut, fin).where((t) => t.type == 'depense').fold(0.0, (sum, t) => sum + t.montant);
  }

  /// Commissions COREX d'une période.
  double _caCommissions(DateTime debut, DateTime fin) {
    if (_snap.agregatsUtilisables) {
      return _sommeAgregat((s) => s.caCommissions, debut, fin);
    }
    return _transactionsPeriode(debut, fin)
        .where((t) => t.type == 'recette' && StatsService.estCommission(t.categorieRecette))
        .fold(0.0, (sum, t) => sum + t.montant);
  }

  /// Marge brute d'exploitation d'une période.
  double _margeBrutePeriode(DateTime debut, DateTime fin) {
    if (_snap.agregatsUtilisables) {
      return _sommeAgregat((s) => s.margeBrute, debut, fin);
    }
    return calculerMargeBrute(
      colis: _snap.colisParPaiement,
      courses: _snap.coursesParPaiement,
      transactions: _snap.transactions,
      debut: debut,
      fin: fin,
    );
  }

  /// Nombre de colis collectés sur une période.
  int _nbColis(DateTime debut, DateTime fin) {
    if (_snap.agregatsUtilisables) {
      return _sommeAgregat((s) => s.nbColis, debut, fin).round();
    }
    return _colisPeriode(debut, fin).length;
  }

  /// Période de comparaison précédant [debut]..[fin].
  ///
  /// Quand la période couvre des mois civils entiers (mois, année), le recul
  /// se fait en mois civils et non en nombre de jours : « vs le mois
  /// dernier » plutôt que « vs il y a 30 jours ». Cela garde aussi la
  /// fenêtre alignée sur les agrégats mensuels, qui sinon seraient
  /// inutilisables pour un décalage d'un jour.
  ({DateTime debut, DateTime fin}) _periodePrecedente(DateTime debut, DateTime fin) {
    if (_couvreMoisEntiers(debut, fin)) {
      final nbMois = (fin.year * 12 + fin.month) - (debut.year * 12 + debut.month) + 1;
      final debutPrec = DateTime(debut.year, debut.month - nbMois, 1);
      final finPrec = DateTime(debut.year, debut.month, 0, 23, 59, 59);
      return (debut: debutPrec, fin: finPrec);
    }

    final duree = fin.difference(debut);
    return (debut: debut.subtract(duree), fin: debut.subtract(const Duration(seconds: 1)));
  }

  /// Nombre de colis de retour créés sur une période.
  int _nbRetours(DateTime debut, DateTime fin) {
    if (_snap.agregatsUtilisables) {
      return _sommeAgregat((s) => s.nbRetours, debut, fin).round();
    }
    return _colisPeriode(debut, fin).where((c) => c.isRetour).length;
  }

  void _calculateCroissanceCA(DateTime debut, DateTime fin) {
    try {
      final precedente = _periodePrecedente(debut, fin);
      final caPrecedent = _caRecettes(precedente.debut, precedente.fin);

      if (caPrecedent > 0) {
        croissanceCA.value = ((caTotal.value - caPrecedent) / caPrecedent) * 100;
      }
    } catch (e) {
      print('⚠️ Erreur calcul croissance CA: $e');
      croissanceCA.value = 0.0;
    }
  }

  void _calculateCroissanceVolume(DateTime debut, DateTime fin) {
    try {
      final precedente = _periodePrecedente(debut, fin);
      final volumePrecedent = _nbColis(precedente.debut, precedente.fin);

      if (volumePrecedent > 0) {
        croissanceVolume.value = ((colisTotal.value - volumePrecedent) / volumePrecedent) * 100;
      }
    } catch (e) {
      print('⚠️ Erreur calcul croissance volume: $e');
      croissanceVolume.value = 0.0;
    }
  }

  Future<void> _loadRealEvolutionCA() async {
    try {
      if (_transactionService == null) {
        throw Exception('TransactionService non initialisé');
      }

      evolutionCA.clear();
      final maintenant = DateTime.now();

      for (int i = 6; i >= 0; i--) {
        final jour = maintenant.subtract(Duration(days: i));
        final debut = DateTime(jour.year, jour.month, jour.day);
        final fin = DateTime(jour.year, jour.month, jour.day, 23, 59, 59);

        final ca = _caRecettes(debut, fin);

        evolutionCA.add({'date': jour, 'ca': ca, 'label': '${jour.day}/${jour.month}'});
      }

      print('✅ [PDG_DASHBOARD] Évolution CA chargée: ${evolutionCA.length} jours');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] ERREUR évolution CA: $e');
      evolutionCA.clear();
      rethrow;
    }
  }

  Future<void> _loadRealEvolutionVolume() async {
    try {
      if (_colisService == null) {
        throw Exception('ColisService non initialisé');
      }

      evolutionVolume.clear();
      final maintenant = DateTime.now();

      for (int i = 6; i >= 0; i--) {
        final jour = maintenant.subtract(Duration(days: i));
        final debut = DateTime(jour.year, jour.month, jour.day);
        final fin = DateTime(jour.year, jour.month, jour.day, 23, 59, 59);

        evolutionVolume.add({'date': jour, 'volume': _nbColis(debut, fin), 'label': '${jour.day}/${jour.month}'});
      }

      print('✅ [PDG_DASHBOARD] Évolution volume chargée: ${evolutionVolume.length} jours');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] ERREUR évolution volume: $e');
      evolutionVolume.clear();
      rethrow;
    }
  }

  Future<void> _loadRealRepartitionStatuts(DateTime debut, DateTime fin) async {
    try {
      if (_colisService == null) {
        throw Exception('ColisService non initialisé');
      }

      final colis = _colisPeriode(debut, fin);
      final Map<String, int> statuts = {};

      for (final c in colis) {
        statuts[c.statut] = (statuts[c.statut] ?? 0) + 1;
      }

      repartitionStatuts.value = statuts.entries.map((e) => {'statut': e.key, 'count': e.value, 'pourcentage': colis.isNotEmpty ? (e.value / colis.length) * 100 : 0}).toList();

      print('✅ [PDG_DASHBOARD] Répartition statuts chargée: ${statuts.length} statuts');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] ERREUR répartition statuts: $e');
      repartitionStatuts.clear();
      rethrow;
    }
  }

  Future<void> _loadRealPerformanceAgences(DateTime debut, DateTime fin) async {
    try {
      if (_agenceService == null || _transactionService == null || _colisService == null) {
        throw Exception('Services non initialisés pour performance agences');
      }

      performanceAgences.clear();

      // Colis de la période, groupés une seule fois.
      final colisPeriode = _colisPeriode(debut, fin);

      for (final agence in _snap.agences) {
        try {
          final ca = _caRecettes(debut, fin, agenceId: agence.id);

          // NOTE : le volume est désormais celui de la PÉRIODE affichée.
          // Auparavant cette ligne lisait tous les colis de l'agence depuis
          // la création, ce qui donnait un volume et un taux de livraison
          // historiques à côté d'un CA, lui, borné à la période.
          final colis = colisPeriode.where((c) => c.agenceCorexId == agence.id).toList();
          final colisLivres = colis.where((c) => c.statut == 'livre').length;
          final tauxLivraison = colis.isNotEmpty ? (colisLivres / colis.length) * 100 : 0;

          performanceAgences.add({'agence': agence.nom, 'ca': ca, 'volume': colis.length, 'tauxLivraison': tauxLivraison});
        } catch (e) {
          print('⚠️ Erreur agence ${agence.nom}: $e');
        }
      }

      // Trier par CA décroissant
      performanceAgences.sort((a, b) => (b['ca'] as double).compareTo(a['ca'] as double));

      print('✅ [PDG_DASHBOARD] Performance agences chargée: ${performanceAgences.length} agences');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] ERREUR performance agences: $e');
      performanceAgences.clear();
      rethrow;
    }
  }

  Future<void> _loadRealTopCoursiers(DateTime debut, DateTime fin) async {
    try {
      if (_livraisonService == null) {
        throw Exception('LivraisonService non initialisé');
      }

      final livraisons = _livraisonsPeriode(debut, fin);
      final Map<String, Map<String, dynamic>> coursiersStats = {};

      for (final livraison in livraisons) {
        if (livraison.coursierId.isNotEmpty) {
          if (!coursiersStats.containsKey(livraison.coursierId)) {
            coursiersStats[livraison.coursierId] = {'id': livraison.coursierId, 'total': 0, 'reussies': 0, 'nom': 'Coursier ${livraison.coursierId.substring(0, 8)}'};
          }

          coursiersStats[livraison.coursierId]!['total']++;
          if (livraison.statut == 'livree') {
            coursiersStats[livraison.coursierId]!['reussies']++;
          }
        }
      }

      topCoursiers.value = coursiersStats.values.map((stats) {
        final total = stats['total'] as int;
        final reussies = stats['reussies'] as int;
        final tauxReussite = total > 0 ? (reussies / total) * 100 : 0;

        return {'nom': stats['nom'], 'livraisons': total, 'tauxReussite': tauxReussite};
      }).toList();

      // Trier par nombre de livraisons décroissant
      topCoursiers.sort((a, b) => (b['livraisons'] as int).compareTo(a['livraisons'] as int));

      // Garder seulement le top 10
      if (topCoursiers.length > 10) {
        topCoursiers.value = topCoursiers.take(10).toList();
      }

      print('✅ [PDG_DASHBOARD] Top coursiers chargé: ${topCoursiers.length} coursiers');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] ERREUR top coursiers: $e');
      topCoursiers.clear();
      rethrow;
    }
  }

  Future<void> _loadRealMotifsEchec(DateTime debut, DateTime fin) async {
    try {
      if (_livraisonService == null) {
        throw Exception('LivraisonService non initialisé');
      }

      final livraisons = _livraisonsPeriode(debut, fin);
      final Map<String, int> motifs = {};

      for (final livraison in livraisons) {
        if (livraison.statut == 'echec' && livraison.motifEchec != null) {
          motifs[livraison.motifEchec!] = (motifs[livraison.motifEchec!] ?? 0) + 1;
        }
      }

      motifsEchec.value = motifs.entries.map((e) => {'motif': e.key, 'count': e.value}).toList();

      // Trier par count décroissant
      motifsEchec.sort((a, b) => (b['count'] as int).compareTo(a['count'] as int));

      print('✅ [PDG_DASHBOARD] Motifs échec chargés: ${motifs.length} motifs');
    } catch (e) {
      print('❌ [PDG_DASHBOARD] ERREUR motifs échec: $e');
      motifsEchec.clear();
      rethrow;
    }
  }
}

/// Photo des donnees brutes prise au debut d'un rafraichissement du
/// tableau de bord PDG. Tous les KPI se calculent a partir d'elle, sans
/// repasser par Firestore.
///
/// Deux listes de colis, parce que les deux axes de date ne sont pas
/// interchangeables :
/// - [colisParCollecte] borne par `dateCollecte` : volumes, delais, retours,
///   repartition par statut — tout ce qui releve de l'activite operationnelle.
/// - [colisParPaiement] borne par `datePaiement` : la marge brute, qui
///   compte un colis au moment ou il est encaisse (voir marge_calculator).
class _DashboardSnapshot {
  final List<AgenceModel> agences;
  final List<UserModel> users;
  final List<TransactionModel> transactions;
  final List<ColisModel> colisParCollecte;
  final List<ColisModel> colisParPaiement;
  final List<CourseModel> coursesParPaiement;
  final List<LivraisonModel> livraisons;

  /// Creances : les impayes peuvent dater d'avant la fenetre de chargement,
  /// cette liste n'est donc pas bornee dans le temps.
  final List<ColisModel> colisNonPayes;

  /// Agregats pre-calcules (StatsService), vides si inexploitables.
  final List<StatsPeriodeModel> statsJour;
  final List<StatsPeriodeModel> statsMois;

  /// Vrai si les agregats couvrent toute la fenetre demandee. Quand c'est
  /// faux, [transactions], [colisParPaiement] et [coursesParPaiement] sont
  /// renseignes et servent de repli.
  final bool agregatsUtilisables;

  const _DashboardSnapshot({
    required this.agences,
    required this.users,
    required this.transactions,
    required this.colisParCollecte,
    required this.colisParPaiement,
    required this.coursesParPaiement,
    required this.livraisons,
    required this.colisNonPayes,
    this.statsJour = const [],
    this.statsMois = const [],
    this.agregatsUtilisables = false,
  });

  const _DashboardSnapshot.vide()
      : agences = const [],
        users = const [],
        transactions = const [],
        colisParCollecte = const [],
        colisParPaiement = const [],
        coursesParPaiement = const [],
        livraisons = const [],
        colisNonPayes = const [],
        statsJour = const [],
        statsMois = const [],
        agregatsUtilisables = false;
}
