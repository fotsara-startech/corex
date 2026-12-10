library corex_shared;

// Models
export 'models/user_model.dart';
export 'models/agence_model.dart';
export 'models/colis_model.dart';
export 'models/colis_hive_adapter.dart';
export 'models/livraison_model.dart';
export 'models/transaction_model.dart';
export 'models/zone_model.dart';
export 'models/agence_transport_model.dart';
export 'models/client_model.dart';
export 'models/depot_model.dart';
export 'models/mouvement_stock_model.dart';
export 'models/facture_stockage_model.dart';
export 'models/devis_model.dart';
export 'models/course_model.dart';
export 'models/demande_course_model.dart';
export 'models/demande_colis_model.dart';
export 'models/stats_periode_model.dart';

// Repositories
export 'repositories/local_colis_repository.dart';

// Services
export 'services/firebase_service.dart';
export 'services/auth_service.dart';
export 'services/user_service.dart';
export 'services/agence_service.dart';
export 'services/zone_service.dart';
export 'services/agence_transport_service.dart';
export 'services/colis_service.dart';
export 'services/livraison_service.dart';
export 'services/transaction_service.dart';
export 'services/client_service.dart';
export 'services/stockage_service.dart';
export 'services/devis_service.dart';
export 'services/connectivity_service.dart';
export 'services/sync_service.dart';
export 'services/export_service.dart';
export 'services/course_service.dart';
export 'services/email_service.dart';
export 'services/notification_service.dart';
export 'services/alert_service.dart';
// ticket_service, _fixed, _simple et _optimized ont ete supprimes :
// quatre variantes d'un meme service, aucune appelee nulle part, toutes
// construites sur dart:html — ce qui empechait toute compilation Android.
// Seul TicketPrintService (base sur le paquet printing) est utilise.
export 'services/ticket_print_service.dart';
export 'services/demande_service.dart';
export 'services/stats_service.dart';

// Controllers
export 'controllers/auth_controller.dart';
export 'controllers/user_controller.dart';
export 'controllers/agence_controller.dart';
export 'controllers/zone_controller.dart';
export 'controllers/agence_transport_controller.dart';
export 'controllers/colis_controller.dart';
export 'controllers/livraison_controller.dart';
export 'controllers/transaction_controller.dart';
export 'controllers/client_controller.dart';
export 'controllers/stockage_controller.dart';
export 'controllers/devis_controller.dart';
export 'controllers/suivi_controller.dart';
export 'controllers/dashboard_controller.dart';
export 'controllers/course_controller.dart';
export 'controllers/retour_controller.dart';
export 'controllers/notification_controller.dart';
export 'controllers/pdg_dashboard_controller.dart';
export 'controllers/demande_controller.dart';

// Constants
export 'constants/app_constants.dart';
export 'constants/statuts_colis.dart';

// Utils
export 'utils/date_formatter.dart';
export 'utils/validators.dart';
export 'utils/marge_calculator.dart';
export 'utils/app_permissions.dart';
export 'utils/safe_snackbar.dart';
export 'utils/cache_ttl.dart';
export 'utils/page_resultat.dart';

// Widgets
export 'widgets/pied_liste_pagine.dart';
export 'utils/caisse_export.dart';

// Config
export 'config/app_environment.dart';
export 'config/firebase_test_config.dart';
