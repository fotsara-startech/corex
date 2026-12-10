import 'package:cloud_firestore/cloud_firestore.dart';
import '../constants/types_livraison.dart';

class LivraisonModel {
  final String id;
  final String colisId;
  final String coursierId;
  final String agenceId;
  final String zone;
  final DateTime dateCreation;
  final DateTime? heureDepart;
  final DateTime? heureRetour;
  final String statut; // enAttente, enCours, livree, echec
  final String? motifEchec;
  final String? commentaire;
  final String? preuveUrl; // URL de la signature ou photo de preuve
  final String? photoUrl; // URL de la photo justificative en cas d'échec
  final bool paiementALaLivraison; // Si le paiement doit être collecté à la livraison
  final double? montantACollecte; // Montant à collecter à la livraison
  final bool paiementCollecte; // Si le paiement a été collecté
  final DateTime? datePaiementCollecte; // Date de collecte du paiement
  final String typeLivraison; // expedition, recuperation, livraison_finale

  /// Valeur stockée dans [zone] quand le colis n'appartient à aucune zone de
  /// livraison. C'est un libellé lisible et non une chaîne vide : les écrans
  /// affichent `zone` tel quel quand ils ne retrouvent pas de nom de zone.
  static const String zoneHorsZone = 'Hors zone';

  /// Zone à enregistrer pour la livraison d'un colis.
  ///
  /// À la collecte, la zone n'est demandée QUE pour le mode « domicile » (c'est
  /// elle qui fixe le tarif). Un colis expédié par agence de transport, ou
  /// retiré au bureau, n'en a donc jamais. Exiger une zone pour tous les colis
  /// rendait impossible l'attribution d'une expédition.
  ///
  /// - zone renseignée : on la reprend, quel que soit le mode ou le type ;
  /// - pas de zone et zone requise ([zoneRequise]) : erreur, la donnée est
  ///   incomplète ;
  /// - pas de zone et zone non requise : [zoneHorsZone].
  ///
  /// [typeLivraison] est le type choisi à l'attribution. Par défaut, livraison
  /// finale : le comportement historique, le plus strict.
  static String zonePourAttribution({
    required String? zoneId,
    required String modeLivraison,
    String typeLivraison = TypesLivraison.livraisonFinale,
  }) {
    if (zoneId != null && zoneId.isNotEmpty) return zoneId;
    if (zoneRequise(modeLivraison: modeLivraison, typeLivraison: typeLivraison)) {
      throw Exception('Le colis n\'a pas de zone définie');
    }
    return zoneHorsZone;
  }

  /// Une zone est-elle exigée pour ce colis et ce type d'attribution ?
  ///
  /// Seulement pour une **livraison finale à domicile** : la zone fixe le tarif
  /// de la remise chez le destinataire. Une expédition vers une agence de
  /// transport, ou une récupération, ne livre pas le destinataire : le colis
  /// va à l'agence ou en revient, la zone n'y change rien. Un colis à domicile
  /// dont la zone n'a pas été saisie reste donc expédiable.
  static bool zoneRequise({required String modeLivraison, required String typeLivraison}) {
    return modeLivraison == 'domicile' && typeLivraison == TypesLivraison.livraisonFinale;
  }

  LivraisonModel({
    required this.id,
    required this.colisId,
    required this.coursierId,
    required this.agenceId,
    required this.zone,
    required this.dateCreation,
    this.heureDepart,
    this.heureRetour,
    required this.statut,
    this.motifEchec,
    this.commentaire,
    this.preuveUrl,
    this.photoUrl,
    this.paiementALaLivraison = false,
    this.montantACollecte,
    this.paiementCollecte = false,
    this.datePaiementCollecte,
    this.typeLivraison = 'livraison_finale', // Par défaut: livraison finale
  });

  factory LivraisonModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return LivraisonModel(
      id: doc.id,
      colisId: data['colisId'] ?? '',
      coursierId: data['coursierId'] ?? '',
      agenceId: data['agenceId'] ?? '',
      zone: data['zone'] ?? '',
      dateCreation: (data['dateCreation'] as Timestamp).toDate(),
      heureDepart: data['heureDepart'] != null ? (data['heureDepart'] as Timestamp).toDate() : null,
      heureRetour: data['heureRetour'] != null ? (data['heureRetour'] as Timestamp).toDate() : null,
      statut: data['statut'] ?? 'enAttente',
      motifEchec: data['motifEchec'],
      commentaire: data['commentaire'],
      preuveUrl: data['preuveUrl'],
      photoUrl: data['photoUrl'],
      paiementALaLivraison: data['paiementALaLivraison'] ?? false,
      montantACollecte: data['montantACollecte'] != null ? (data['montantACollecte'] as num).toDouble() : null,
      paiementCollecte: data['paiementCollecte'] ?? false,
      datePaiementCollecte: data['datePaiementCollecte'] != null ? (data['datePaiementCollecte'] as Timestamp).toDate() : null,
      typeLivraison: data['typeLivraison'] ?? 'livraison_finale',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'colisId': colisId,
      'coursierId': coursierId,
      'agenceId': agenceId,
      'zone': zone,
      'dateCreation': Timestamp.fromDate(dateCreation),
      'heureDepart': heureDepart != null ? Timestamp.fromDate(heureDepart!) : null,
      'heureRetour': heureRetour != null ? Timestamp.fromDate(heureRetour!) : null,
      'statut': statut,
      'motifEchec': motifEchec,
      'commentaire': commentaire,
      'preuveUrl': preuveUrl,
      'photoUrl': photoUrl,
      'paiementALaLivraison': paiementALaLivraison,
      'montantACollecte': montantACollecte,
      'paiementCollecte': paiementCollecte,
      'datePaiementCollecte': datePaiementCollecte != null ? Timestamp.fromDate(datePaiementCollecte!) : null,
      'typeLivraison': typeLivraison,
    };
  }
}
