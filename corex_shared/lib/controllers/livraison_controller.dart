import 'package:get/get.dart';
import '../models/livraison_model.dart';
import '../models/colis_model.dart';
import '../models/user_model.dart';
import '../constants/types_livraison.dart';
import '../services/livraison_service.dart';
import '../services/colis_service.dart';
import 'auth_controller.dart';
import '../utils/safe_snackbar.dart';

class LivraisonController extends GetxController {
  final LivraisonService _livraisonService = Get.find<LivraisonService>();
  final ColisService _colisService = Get.find<ColisService>();

  final RxList<LivraisonModel> livraisonsList = <LivraisonModel>[].obs;
  final RxBool isLoading = false.obs;
  final RxString filterStatut = 'tous'.obs;
  final RxString filterCoursier = 'tous'.obs;
  final RxString selectedStatutFilter = 'tous'.obs;

  @override
  void onInit() {
    super.onInit();
    loadLivraisons();
  }

  Future<void> loadLivraisons() async {
    isLoading.value = true;
    try {
      final authController = Get.find<AuthController>();
      final user = authController.currentUser.value;

      if (user == null) {
        print('⚠️ [LIVRAISON_CONTROLLER] Utilisateur non connecté');
        return;
      }

      print('📋 [LIVRAISON_CONTROLLER] Chargement livraisons pour ${user.role} (ID: ${user.id})');

      if (user.role == 'coursier' || user.role == 'chef_coursier') {
        livraisonsList.value = await _livraisonService.getLivraisonsByCoursier(user.id);
        print('✅ [LIVRAISON_CONTROLLER] ${livraisonsList.length} livraisons chargées pour coursier ${user.id}');
      } else if (user.agenceId != null) {
        livraisonsList.value = await _livraisonService.getLivraisonsByAgence(user.agenceId!);
        print('✅ [LIVRAISON_CONTROLLER] ${livraisonsList.length} livraisons chargées pour agence ${user.agenceId}');
      }
    } catch (e) {
      print('❌ [LIVRAISON_CONTROLLER] Erreur: $e');
      safeSnackbar('Erreur', 'Impossible de charger les livraisons: $e');
    } finally {
      isLoading.value = false;
    }
  }

  /// Crée une livraison et met à jour le statut du colis
  Future<void> attribuerLivraison({
    required ColisModel colis,
    required UserModel coursier,
    required String typeLivraison, // expedition, recuperation, livraison_finale
    bool paiementALaLivraison = false,
    double? montantACollecte,
  }) async {
    try {
      final authController = Get.find<AuthController>();
      final user = authController.currentUser.value;

      if (user == null || user.agenceId == null) {
        throw Exception('Utilisateur non connecté ou sans agence');
      }

      // Validation: coursier actif
      if (!coursier.isActive) {
        throw Exception('Le coursier sélectionné n\'est pas actif');
      }

      // Zone : obligatoire pour une livraison finale à domicile uniquement. Un
      // colis expédié par agence de transport n'a pas de zone (elle n'est
      // demandée qu'en mode domicile), et une expédition ou une récupération
      // ne livre pas le destinataire : le refuser empêchait toute expédition.
      final zone = LivraisonModel.zonePourAttribution(
        zoneId: colis.zoneId,
        modeLivraison: colis.modeLivraison,
        typeLivraison: typeLivraison,
      );

      // Créer la livraison
      final livraison = LivraisonModel(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        colisId: colis.id,
        coursierId: coursier.id,
        agenceId: user.agenceId!,
        zone: zone,
        dateCreation: DateTime.now(),
        statut: 'enAttente',
        typeLivraison: typeLivraison,
        paiementALaLivraison: paiementALaLivraison,
        montantACollecte: montantACollecte,
      );

      await _livraisonService.createLivraison(livraison);

      // Déterminer le message selon le type de livraison
      String messageType = '';
      switch (typeLivraison) {
        case 'expedition':
          messageType = 'Expédition vers agence de transport';
          break;
        case 'recuperation':
          messageType = 'Récupération depuis agence de transport';
          break;
        case 'livraison_finale':
          messageType = 'Livraison finale au destinataire';
          break;
        default:
          messageType = 'Livraison';
      }

      // Mettre à jour le statut du colis en "enCoursLivraison"
      await _colisService.updateStatut(
        colis.id,
        'enCoursLivraison',
        user.id,
        '$messageType attribuée à ${coursier.nomComplet}${paiementALaLivraison ? " (Paiement à la livraison)" : ""}',
      );

      // Ajouter le coursier au colis
      await _colisService.updateColis(colis.id, {
        'coursierId': coursier.id,
      });

      safeSnackbar(
        'Succès',
        '$messageType attribuée à ${coursier.nomComplet}${paiementALaLivraison ? "\nPaiement à collecter: ${montantACollecte?.toStringAsFixed(0)} FCFA" : ""}',
      );

      await loadLivraisons();
    } catch (e) {
      safeSnackbar(
        'Erreur',
        'Impossible d\'attribuer la livraison: $e',
      );
      rethrow;
    }
  }

  Future<void> createLivraison(LivraisonModel livraison) async {
    try {
      await _livraisonService.createLivraison(livraison);
      safeSnackbar('Succès', 'Livraison créée et attribuée');
      await loadLivraisons();
    } catch (e) {
      safeSnackbar('Erreur', 'Impossible de créer la livraison');
    }
  }

  Future<void> updateLivraison(String livraisonId, Map<String, dynamic> data) async {
    try {
      await _livraisonService.updateLivraison(livraisonId, data);
      safeSnackbar('Succès', 'Livraison mise à jour');
      await loadLivraisons();
    } catch (e) {
      safeSnackbar('Erreur', 'Impossible de mettre à jour la livraison');
    }
  }

  List<LivraisonModel> get filteredLivraisons {
    var filtered = livraisonsList.toList();

    if (filterStatut.value != 'tous') {
      filtered = filtered.where((l) => l.statut == filterStatut.value).toList();
    }

    if (filterCoursier.value != 'tous') {
      filtered = filtered.where((l) => l.coursierId == filterCoursier.value).toList();
    }

    if (selectedStatutFilter.value != 'tous') {
      filtered = filtered.where((l) => l.statut == selectedStatutFilter.value).toList();
    }

    return filtered;
  }

  /// Démarre la tournée de livraison
  Future<void> demarrerTournee(String livraisonId) async {
    try {
      isLoading.value = true;

      await _livraisonService.updateLivraison(livraisonId, {
        'statut': 'enCours',
        'heureDepart': DateTime.now(),
      });

      safeSnackbar(
        'Succès',
        'Tournée démarrée',
        snackPosition: SnackPosition.BOTTOM,
      );

      await loadLivraisons();
    } catch (e) {
      safeSnackbar(
        'Erreur',
        'Impossible de démarrer la tournée: $e',
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      isLoading.value = false;
    }
  }

  /// Confirme la livraison réussie
  Future<void> confirmerLivraison({
    required String livraisonId,
    required String colisId,
    String? preuveUrl,
    bool paiementCollecte = false,
    double? montantCollecte,
  }) async {
    try {
      isLoading.value = true;
      final authController = Get.find<AuthController>();
      final user = authController.currentUser.value;

      if (user == null) {
        throw Exception('Utilisateur non connecté');
      }

      // Préparer les données de mise à jour
      final updateData = {
        'statut': 'livree',
        'heureRetour': DateTime.now(),
        'preuveUrl': preuveUrl,
      };

      // Ajouter les informations de paiement si collecté
      if (paiementCollecte && montantCollecte != null) {
        updateData['paiementCollecte'] = true;
        updateData['montantACollecte'] = montantCollecte;
        updateData['datePaiementCollecte'] = DateTime.now();
      }

      // Type de la livraison confirmée : la liste déjà chargée suffit presque
      // toujours (aucune lecture), la base n'est interrogée qu'en secours.
      var typeLivraison = livraisonsList.firstWhereOrNull((l) => l.id == livraisonId)?.typeLivraison;
      typeLivraison ??= (await _livraisonService.getLivraisonById(livraisonId))?.typeLivraison;
      typeLivraison ??= TypesLivraison.livraisonFinale;

      // Mettre à jour la livraison
      await _livraisonService.updateLivraison(livraisonId, updateData);

      // Statut du colis selon le type de livraison. Auparavant il passait
      // toujours à « livré » : confirmer une EXPÉDITION (colis simplement remis
      // à l'agence de transport) le déclarait livré, envoyait au client un
      // message « colis livré », et le sortait de l'écran d'attribution, donc
      // l'étape suivante ne pouvait plus être attribuée.
      await _colisService.updateStatut(
        colisId,
        TypesLivraison.statutColisApresConfirmation(typeLivraison),
        user.id,
        TypesLivraison.commentaireConfirmation(typeLivraison),
      );

      // Créer une transaction si paiement collecté
      // (le fraisLivraison du colis est déjà la rémunération COREX pour cette
      // livraison : il ne faut pas créer une commission supplémentaire en plus,
      // sinon elle est comptée deux fois — une fois dans le montant encaissé
      // ici, une fois via ce champ dans le calcul de la marge)
      if (paiementCollecte && montantCollecte != null) {
        final livraison = await _livraisonService.getLivraisonById(livraisonId);
        if (livraison != null) {
          final colis = await _colisService.getColisById(colisId);
          if (colis != null) {
            await _livraisonService.createTransactionForLivraison(
              livraison,
              colis.numeroSuivi,
              user.id,
            );
            print('💰 [LIVRAISON_CONTROLLER] Transaction créée pour paiement à la livraison');
          }
        }
      }

      safeSnackbar(
        'Succès',
        paiementCollecte ? 'Livraison confirmée et paiement collecté (${montantCollecte?.toStringAsFixed(0)} FCFA)' : 'Livraison confirmée',
        snackPosition: SnackPosition.BOTTOM,
      );

      await loadLivraisons();
    } catch (e) {
      safeSnackbar(
        'Erreur',
        'Impossible de confirmer la livraison: $e',
        snackPosition: SnackPosition.BOTTOM,
      );
      rethrow;
    } finally {
      isLoading.value = false;
    }
  }

  /// Déclare un échec de livraison
  Future<void> declarerEchec({
    required String livraisonId,
    required String colisId,
    required String motifEchec,
    String? commentaire,
    String? photoUrl,
  }) async {
    try {
      isLoading.value = true;
      final authController = Get.find<AuthController>();
      final user = authController.currentUser.value;

      if (user == null) {
        throw Exception('Utilisateur non connecté');
      }

      // Mettre à jour la livraison
      await _livraisonService.updateLivraison(livraisonId, {
        'statut': 'echec',
        'heureRetour': DateTime.now(),
        'motifEchec': motifEchec,
        'commentaire': commentaire,
        'photoUrl': photoUrl,
      });

      // Mettre à jour le statut du colis en "echecLivraison"
      await _colisService.updateStatut(
        colisId,
        'echecLivraison',
        user.id,
        'Échec de livraison: $motifEchec${commentaire != null ? " - $commentaire" : ""}',
      );

      safeSnackbar(
        'Succès',
        'Échec de livraison enregistré',
        snackPosition: SnackPosition.BOTTOM,
      );

      await loadLivraisons();
    } catch (e) {
      safeSnackbar(
        'Erreur',
        'Impossible d\'enregistrer l\'échec: $e',
        snackPosition: SnackPosition.BOTTOM,
      );
      rethrow;
    } finally {
      isLoading.value = false;
    }
  }

  /// Termine la tournée (retour)
  Future<void> terminerTournee(String livraisonId) async {
    try {
      isLoading.value = true;

      await _livraisonService.updateLivraison(livraisonId, {
        'heureRetour': DateTime.now(),
      });

      safeSnackbar(
        'Succès',
        'Tournée terminée',
        snackPosition: SnackPosition.BOTTOM,
      );

      await loadLivraisons();
    } catch (e) {
      safeSnackbar(
        'Erreur',
        'Impossible de terminer la tournée: $e',
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      isLoading.value = false;
    }
  }
}
