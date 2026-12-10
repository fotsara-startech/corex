import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:corex_shared/corex_shared.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:get_storage/get_storage.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'firebase_options.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/client_register_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/coursier/details_livraison_screen.dart';
import 'screens/caisse/caisse_dashboard_screen.dart';
import 'screens/retours/creer_retour_screen.dart';
import 'screens/retours/liste_retours_screen.dart';
import 'screens/notifications/notifications_screen.dart';
import 'screens/pdg/pdg_dashboard_screen.dart';
import 'screens/demandes/demandes_dashboard_screen.dart';
import 'screens/devis/devis_list_screen.dart';
import 'screens/rapports/rapport_activite_screen.dart';
import 'screens/client/demande_course_form.dart';
import 'screens/client/demande_colis_form.dart';
import 'screens/client/mes_demandes_screen.dart';
import 'screens/client/historique_client_screen.dart';
import 'utils/cache_cleaner.dart';
import 'widgets/bandeau_mise_a_jour.dart';

// Import conditionnel pour l'initialisation desktop/web
import 'desktop_init.dart' if (dart.library.html) 'web_init.dart';

/// Vrai sur Windows, macOS et Linux uniquement.
bool get _estDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux);

/// Titre de l'application.
///
/// Sur téléphone il s'affiche dans la liste des applications récentes : il
/// doit y être « COREX », comme sous l'icône. Windows et le web conservent
/// « COREX Desktop », inchangé.
String get _titreApp {
  final base = (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ? 'COREX' : 'COREX Desktop';
  return AppEnvironment.estTest ? '$base (TEST)' : base;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  print('🚀 [COREX] Demarrage de l\'application...');

  // Environnement (production par defaut, test avec
  // --dart-define=COREX_ENV=test). Une valeur invalide fait echouer le
  // demarrage ICI, avant toute connexion.
  AppEnvironment.verifier();
  if (AppEnvironment.estTest) {
    // Echec franc, avec un message clair, si le projet de test n'est pas
    // configure ou designe par erreur la production. Sans cette ligne,
    // l'erreur serait avalee par _initializeFirebase et l'application
    // demarrerait sans base, en silence.
    FirebaseEnvironment.options(production: () => DefaultFirebaseOptions.currentPlatform);
  }

  // Configuration de la fenetre (desktop uniquement).
  //
  // window_manager n'a pas d'implementation Android/iOS : sur mobile l'appel
  // leve une MissingPluginException. Le test porte donc sur la plateforme
  // reelle, et non sur le seul `!kIsWeb` qui englobait aussi Android.
  if (_estDesktop) {
    try {
      await initializeDesktopWindow();
    } catch (e) {
      print('⚠️ [DESKTOP] Erreur initialisation fenetre: $e');
    }
  }

  // Initialisation Firebase
  await _initializeFirebase();

  // Initialisation GetStorage pour la persistance. Conteneur propre a
  // l'environnement : en production c'est le conteneur par defaut, inchange.
  await GetStorage.init(AppEnvironment.conteneurStockage);
  print('✅ [COREX] GetStorage initialisé');

  // Initialisation Hive
  await _initializeHive();

  // Initialisation des services GetX
  await _initializeServices();

  runApp(const CorexDesktopApp());
}

/// Initialise Firebase avec gestion d'erreurs améliorée
Future<void> _initializeFirebase() async {
  try {
    print('🔥 [COREX] Initialisation Firebase...');

    // Vérifier si Firebase est déjà initialisé
    if (Firebase.apps.isNotEmpty) {
      print('✅ [COREX] Firebase déjà initialisé');
      return;
    }

    // Initialiser Firebase avec gestion d'erreur spécifique pour Windows
    try {
      await Firebase.initializeApp(
        options: FirebaseEnvironment.options(production: () => DefaultFirebaseOptions.currentPlatform),
      );
      print('✅ [COREX] Firebase initialisé avec succès');
    } catch (e) {
      print('⚠️ [COREX] Erreur Firebase spécifique: $e');
      // Essayer une initialisation alternative pour Windows.
      // Jamais en test : cette initialisation sans options pourrait se
      // rabattre sur une configuration native, c'est-a-dire la production.
      if (!kIsWeb && !AppEnvironment.estTest) {
        try {
          await Firebase.initializeApp();
          print('✅ [COREX] Firebase initialisé avec configuration par défaut');
        } catch (e2) {
          print('❌ [COREX] Échec total Firebase: $e2');
          throw e2;
        }
      } else {
        throw e;
      }
    }

    // Cache local Firestore : indispensable pour le quota de lectures.
    // Sans ce reglage, chaque .get() repart systematiquement au serveur et
    // est facture, meme pour des donnees qui n'ont pas bouge.
    try {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: !kIsWeb,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
      print('✅ [COREX] Cache Firestore active');
    } catch (e) {
      print('⚠️ [COREX] Cache Firestore non configurable: $e');
    }

    // Attendre un peu pour que Firebase Auth soit prêt
    await Future.delayed(const Duration(milliseconds: 500));
  } catch (e) {
    print('⚠️ [COREX] Erreur Firebase finale: $e');
    // Ne pas bloquer l'application si Firebase échoue
    // L'application fonctionnera en mode offline/démo
  }
}

/// Initialise Hive pour le stockage local
Future<void> _initializeHive() async {
  try {
    print('📦 [COREX] Initialisation Hive...');

    // Initialiser Hive. Dossier propre a l'environnement : sans cela un test
    // et la production partageraient les memes colis en attente de
    // synchronisation, et un colis cree dans l'un partirait dans la base de
    // l'autre. En production le dossier est inchange (null, ou corex_web).
    await Hive.initFlutter(AppEnvironment.sousDossierHive(web: kIsWeb));

    // Enregistrer les adaptateurs avec vérification
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(ColisModelAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(HistoriqueStatutAdapter());
    }

    print('✅ [COREX] Hive initialisé avec succès');
  } catch (e) {
    print('⚠️ [COREX] Erreur Hive: $e');
    // Ne pas bloquer l'application si Hive échoue
  }
}

/// Initialise tous les services nécessaires pour l'application
Future<void> _initializeServices() async {
  print('🔧 [COREX] Initialisation des services...');

  try {
    // Repository local (doit être initialisé en premier)
    try {
      final localRepo = LocalColisRepository();
      await localRepo.initialize();
      Get.put(localRepo, permanent: true);
      print('✅ [COREX] Repository local initialisé');

      // Nettoyer le cache si nécessaire
      await CacheCleaner.cleanCacheIfNeeded();
    } catch (e) {
      print('⚠️ [COREX] Repository local non disponible: $e');
    }

    // Services de base avec gestion d'erreurs individuelle
    await _safeInitialize('AuthService', () async => Get.put(AuthService(), permanent: true));
    await _safeInitialize('EmailService', () async => Get.put(EmailService(), permanent: true));
    await _safeInitialize('DemandeService', () async => Get.put(DemandeService(), permanent: true));
    await _safeInitialize('ColisService', () async {
      final service = ColisService();
      Get.put(service, permanent: true);
      print('   📦 ColisService instance créée et enregistrée');
    });
    await _safeInitialize('UserService', () async {
      final service = UserService();
      Get.put(service, permanent: true);
      print('   👤 UserService instance créée et enregistrée');
    });
    await _safeInitialize('ClientService', () async => Get.put(ClientService(), permanent: true));
    await _safeInitialize('TransactionService', () async {
      final service = TransactionService();
      Get.put(service, permanent: true);
      print('   💰 TransactionService instance créée et enregistrée');
    });
    await _safeInitialize('LivraisonService', () async {
      final service = LivraisonService();
      Get.put(service, permanent: true);
      print('   🚚 LivraisonService instance créée et enregistrée');
    });
    await _safeInitialize('AgenceService', () async {
      final service = AgenceService();
      Get.put(service, permanent: true);
      print('   🏢 AgenceService instance créée et enregistrée');
    });
    await _safeInitialize('ZoneService', () async => Get.put(ZoneService(), permanent: true));
    await _safeInitialize('CourseService', () async => Get.put(CourseService(), permanent: true));
    await _safeInitialize('AgenceTransportService', () async => Get.put(AgenceTransportService(), permanent: true));
    // Services avec dépendances — lazyPut pour résoudre au premier usage
    Get.lazyPut<NotificationService>(() => NotificationService(), fenix: true);
    Get.lazyPut<AlertService>(() => AlertService(), fenix: true);
    await _safeInitialize('StockageService', () async => Get.put(StockageService(), permanent: true));
    await _safeInitialize('DevisService', () async => Get.put(DevisService(), permanent: true));
    await _safeInitialize('SyncService', () async => Get.put(SyncService(), permanent: true));

    // ------------------------------------------------------------------
    // Controllers : TOUS en lazyPut.
    //
    // Chaque controller lit une collection entiere dans son onInit().
    // Les instancier au demarrage revenait donc a lire colis + clients +
    // users + livraisons + zones + agences + courses + transactions +
    // devis + retours + demandes A CHAQUE LANCEMENT, avant meme le login.
    //
    // Avec lazyPut, un controller n'est construit (et ne lit) qu'au moment
    // ou un ecran fait Get.find() dessus. Les ecrans qui font deja un
    // Get.put() defensif continuent de fonctionner a l'identique.
    //
    // Seul AuthController reste eager : il restaure la session au demarrage
    // et ne lit qu'un document (celui de l'utilisateur connecte).
    // ------------------------------------------------------------------
    await _safeInitialize('AuthController', () async => Get.put(AuthController(), permanent: true));

    Get.lazyPut<DemandeController>(() => DemandeController(), fenix: true);
    Get.lazyPut<TransactionController>(() => TransactionController(), fenix: true);
    Get.lazyPut<ColisController>(() => ColisController(), fenix: true);
    Get.lazyPut<ClientController>(() => ClientController(), fenix: true);
    Get.lazyPut<UserController>(() => UserController(), fenix: true);
    Get.lazyPut<LivraisonController>(() => LivraisonController(), fenix: true);
    Get.lazyPut<ZoneController>(() => ZoneController(), fenix: true);
    Get.lazyPut<AgenceController>(() => AgenceController(), fenix: true);
    Get.lazyPut<CourseController>(() => CourseController(), fenix: true);
    Get.lazyPut<AgenceTransportController>(() => AgenceTransportController(), fenix: true);
    Get.lazyPut<DashboardController>(() => DashboardController(), fenix: true);
    Get.lazyPut<NotificationController>(() => NotificationController(), fenix: true);
    Get.lazyPut<PdgDashboardController>(() => PdgDashboardController(), fenix: true);
    Get.lazyPut<RetourController>(() => RetourController(), fenix: true);
    Get.lazyPut<StockageController>(() => StockageController(), fenix: true);
    Get.lazyPut<DevisController>(() => DevisController(), fenix: true);
    Get.lazyPut<SuiviController>(() => SuiviController(), fenix: true);

    print('✅ [COREX] Services initialisés, controllers en chargement différé');

    // Vérifier que les services essentiels sont bien enregistrés
    print('🔍 [COREX] Vérification des services essentiels...');
    print('   - ColisService: ${Get.isRegistered<ColisService>() ? "✅" : "❌"}');
    print('   - TransactionService: ${Get.isRegistered<TransactionService>() ? "✅" : "❌"}');
    print('   - LivraisonService: ${Get.isRegistered<LivraisonService>() ? "✅" : "❌"}');
    print('   - UserService: ${Get.isRegistered<UserService>() ? "✅" : "❌"}');
    print('   - AgenceService: ${Get.isRegistered<AgenceService>() ? "✅" : "❌"}');
  } catch (e) {
    print('❌ [COREX] Erreur initialisation services: $e');
    // Ne pas bloquer l'application, certains services peuvent être indisponibles
  }
}

/// Initialise un service/controller de manière sécurisée
Future<void> _safeInitialize(String name, Future<void> Function() initFunction) async {
  try {
    print('🔄 [COREX] Initialisation de $name...');
    await initFunction();
    print('✅ [COREX] $name initialisé avec succès');
  } catch (e, stackTrace) {
    print('❌ [COREX] ERREUR lors de l\'initialisation de $name:');
    print('   Message: $e');
    print('   Stack: ${stackTrace.toString().split('\n').take(3).join('\n   ')}');
  }
}

/// S'assure que les services essentiels sont disponibles
Future<void> _ensureEssentialServices() async {
  try {
    print('🔍 [COREX] Vérification des services essentiels...');

    // Attendre un délai pour s'assurer que GetX est prêt
    await Future.delayed(const Duration(milliseconds: 100));

    // Vérifier et initialiser les services essentiels
    final essentialServices = [
      () => !Get.isRegistered<AuthService>() ? Get.put(AuthService(), permanent: true) : null,
      () => !Get.isRegistered<UserService>() ? Get.put(UserService(), permanent: true) : null,
      () => !Get.isRegistered<ClientService>() ? Get.put(ClientService(), permanent: true) : null,
      () => !Get.isRegistered<CourseService>() ? Get.put(CourseService(), permanent: true) : null,
    ];

    for (var serviceInit in essentialServices) {
      try {
        await serviceInit();
      } catch (e) {
        print('⚠️ [COREX] Erreur service essentiel: $e');
      }
    }

    // Seul AuthController est requis avant le login. Les autres controllers
    // sont volontairement laisses en lazyPut (voir _initializeServices) :
    // les instancier ici relancerait une lecture complete de chaque
    // collection a chaque demarrage.
    try {
      if (!Get.isRegistered<AuthController>()) {
        Get.put(AuthController(), permanent: true);
      }
    } catch (e) {
      print('⚠️ [COREX] Erreur controller essentiel: $e');
    }

    print('✅ [COREX] Services essentiels vérifiés');
  } catch (e) {
    print('❌ [COREX] Erreur vérification services essentiels: $e');
  }
}

class CorexDesktopApp extends StatelessWidget {
  const CorexDesktopApp({super.key});

  // Theme COREX simple
  static ThemeData get corexTheme => ThemeData(
        useMaterial3: true,
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF2E7D32),
          secondary: Color(0xFF212121),
          surface: Color(0xFFFFFFFF),
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F5F5),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF2E7D32),
          foregroundColor: Color(0xFFFFFFFF),
          elevation: 0,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2E7D32),
            foregroundColor: const Color(0xFFFFFFFF),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            elevation: 0,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
        future: _ensureEssentialServices(),
        builder: (context, snapshot) {
          // Afficher un écran de chargement pendant l'initialisation
          if (snapshot.connectionState == ConnectionState.waiting) {
            return MaterialApp(
              title: _titreApp,
              theme: corexTheme,
              debugShowCheckedModeBanner: false,
              builder: (context, child) => BandeauMiseAJour(child: AppEnvironment.avecBandeau(child)),
              home: const Scaffold(
                body: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2E7D32)),
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Initialisation de COREX...',
                        style: TextStyle(
                          fontSize: 16,
                          color: Color(0xFF2E7D32),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          // Une fois l'initialisation terminée, afficher l'app GetX
          return GetMaterialApp(
            title: _titreApp,
            theme: corexTheme,
            debugShowCheckedModeBanner: false,
            builder: (context, child) => BandeauMiseAJour(child: AppEnvironment.avecBandeau(child)),
            locale: const Locale('fr', 'FR'),
            supportedLocales: const [
              Locale('fr', 'FR'),
              Locale('en', 'US'),
            ],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            initialRoute: '/login',
            getPages: [
              GetPage(
                name: '/login',
                page: () => const LoginScreen(),
              ),
              GetPage(
                name: '/register',
                page: () => const ClientRegisterScreen(),
              ),
              GetPage(
                name: '/home',
                page: () => const HomeScreen(),
              ),
              GetPage(
                name: '/pdg/dashboard',
                page: () => const PdgDashboardScreen(),
              ),
              GetPage(
                name: '/livraison/details',
                page: () => const DetailsLivraisonScreen(),
              ),
              GetPage(
                name: '/caisse',
                page: () => const CaisseDashboardScreen(),
              ),
              GetPage(
                name: '/retours',
                page: () => const ListeRetoursScreen(),
              ),
              GetPage(
                name: '/retours/creer',
                page: () => const CreerRetourScreen(),
              ),
              GetPage(
                name: '/notifications',
                page: () => const NotificationsScreen(),
              ),
              GetPage(
                name: '/demandes',
                page: () => const DemandesDashboardScreen(),
              ),
              GetPage(
                name: '/devis',
                page: () => const DevisListScreen(),
              ),
              GetPage(
                name: '/rapports',
                page: () => const RapportActiviteScreen(),
              ),
              // Routes client
              GetPage(
                name: '/client/demande-course',
                page: () => const DemandeCourseForm(),
              ),
              GetPage(
                name: '/client/demande-colis',
                page: () => const DemandeColisForm(),
              ),
              GetPage(
                name: '/client/mes-demandes',
                page: () => const MesDemandesScreen(),
              ),
              GetPage(
                name: '/client/historique',
                page: () => const HistoriqueClientScreen(),
              ),
            ],
          );
        });
  }
}
