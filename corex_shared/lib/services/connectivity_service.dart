import 'dart:async';

import 'package:get/get.dart';

import 'connectivity_probe.dart';

/// Surveille la connexion reseau.
///
/// ATTENTION — quota Firestore : cette classe faisait auparavant un
/// `collection('_test').limit(1).get(Source.server)` toutes les 30 secondes.
/// Une requete qui ne renvoie aucun document est quand meme facturee une
/// lecture : cela representait ~2 880 lectures par jour et par poste, en
/// pure perte, meme application inactive.
///
/// Le test se fait desormais par une resolution DNS (gratuite, hors
/// Firestore) et a un rythme bien plus lent. Firestore gere de toute facon
/// lui-meme sa file d'attente hors ligne : connaitre l'etat du reseau sert
/// seulement a afficher l'indicateur et a declencher la synchronisation.
class ConnectivityService extends GetxService {
  final RxBool isConnected = true.obs;
  bool _wasOffline = false;
  Timer? _timer;

  /// Intervalle entre deux verifications. Volontairement long : l'objectif
  /// est d'afficher un indicateur, pas de detecter la coupure a la seconde.
  static const Duration checkInterval = Duration(minutes: 2);

  @override
  void onInit() {
    super.onInit();
    _checkConnection();
    _timer = Timer.periodic(checkInterval, (_) => _checkConnection());
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }

  Future<void> _checkConnection() async {
    final online = await _probe();

    if (online && !isConnected.value) {
      print('🌐 [CONNECTIVITY] Connexion rétablie');
      isConnected.value = true;

      if (_wasOffline) {
        _wasOffline = false;
        _triggerAutoSync();
      }
    } else if (!online && isConnected.value) {
      print('📡 [CONNECTIVITY] Connexion perdue - Mode offline activé');
      isConnected.value = false;
      _wasOffline = true;
    }
  }

  /// Test de connexion sans aucune lecture Firestore
  /// (voir connectivity_probe.dart pour l'implementation par plateforme).
  Future<bool> _probe() => probeNetwork();

  void _triggerAutoSync() {
    print('🔄 [CONNECTIVITY] Déclenchement de la synchronisation automatique...');

    // Attendre un peu pour laisser la connexion se stabiliser
    Future.delayed(const Duration(seconds: 2), () {
      try {
        // Utiliser Get.find de manière dynamique pour éviter l'import circulaire
        final syncService = Get.find(tag: 'SyncService');
        if (syncService != null) {
          // Appeler la méthode via réflexion dynamique
          (syncService as dynamic).syncOfflineColis();
        }
      } catch (e) {
        print('⚠️ [CONNECTIVITY] Erreur lors de la synchronisation auto: $e');
      }
    });
  }

  Future<bool> checkConnectionNow() async {
    await _checkConnection();
    return isConnected.value;
  }
}
