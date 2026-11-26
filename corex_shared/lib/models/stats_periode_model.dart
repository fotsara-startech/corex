import 'package:cloud_firestore/cloud_firestore.dart';

/// Agrégat pré-calculé d'une période (un jour ou un mois) pour une agence.
///
/// Ces documents sont incrémentés au fil de l'eau à chaque opération
/// (paiement, collecte, livraison) plutôt que recalculés en relisant les
/// collections sources. Le tableau de bord PDG lit ainsi quelques dizaines
/// de documents là où il en lisait des milliers.
///
/// Tous les champs sont **additifs et définitifs** : ils correspondent à des
/// faits qui, une fois survenus, ne changent plus (un encaissement, une
/// collecte). C'est ce qui permet de les mettre à jour avec
/// `FieldValue.increment` sans jamais relire le document, et de les sommer
/// entre agences ou entre jours sans risque de double comptage.
///
/// Les indicateurs **mutables** en sont volontairement absents : répartition
/// par statut, taux de livraison, créances en cours. Le statut d'un colis ou
/// d'une livraison change après coup, un compteur journalier dériverait sans
/// qu'on s'en aperçoive. Ces indicateurs continuent d'être calculés par
/// requête directe, sur des fenêtres courtes (voir le snapshot du tableau de
/// bord PDG).
class StatsPeriodeModel {
  /// Identifiant du document : `YYYY-MM-DD_agenceId` ou `YYYY-MM_agenceId`.
  final String id;

  /// Début de la période couverte (minuit du jour, ou 1er du mois).
  final DateTime date;

  final String agenceId;

  /// Recettes encaissées (chiffre d'affaires, argent de passage inclus).
  final double caRecettes;

  /// Dépenses enregistrées en caisse.
  final double caDepenses;

  /// Part des recettes correspondant à une commission COREX.
  /// Sous-ensemble de [caRecettes], pas un montant qui s'y ajoute.
  final double caCommissions;

  /// Marge COREX portée par les colis payés sur la période.
  final double margeColis;

  /// Commissions COREX sur les courses payées sur la période.
  final double margeCourses;

  /// Factures de stockage encaissées sur la période.
  final double margeStockage;

  /// Colis collectés sur la période.
  final int nbColis;

  /// Colis de retour créés sur la période (sous-ensemble de [nbColis]).
  final int nbRetours;

  const StatsPeriodeModel({
    required this.id,
    required this.date,
    required this.agenceId,
    this.caRecettes = 0,
    this.caDepenses = 0,
    this.caCommissions = 0,
    this.margeColis = 0,
    this.margeCourses = 0,
    this.margeStockage = 0,
    this.nbColis = 0,
    this.nbRetours = 0,
  });

  /// Marge brute = ce que COREX gagne réellement, toutes activités
  /// confondues. Même définition que `calculerMargeBrute`.
  double get margeBrute => margeColis + margeCourses + margeStockage;

  factory StatsPeriodeModel.fromFirestore(DocumentSnapshot doc) {
    final data = (doc.data() as Map<String, dynamic>?) ?? <String, dynamic>{};

    double nombre(String cle) => (data[cle] as num?)?.toDouble() ?? 0.0;
    int entier(String cle) => (data[cle] as num?)?.toInt() ?? 0;

    return StatsPeriodeModel(
      id: doc.id,
      date: (data['date'] as Timestamp?)?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0),
      agenceId: data['agenceId'] as String? ?? '',
      caRecettes: nombre('caRecettes'),
      caDepenses: nombre('caDepenses'),
      caCommissions: nombre('caCommissions'),
      margeColis: nombre('margeColis'),
      margeCourses: nombre('margeCourses'),
      margeStockage: nombre('margeStockage'),
      nbColis: entier('nbColis'),
      nbRetours: entier('nbRetours'),
    );
  }

  /// Somme d'une liste d'agrégats (plusieurs agences et/ou plusieurs jours).
  static StatsPeriodeModel totaliser(Iterable<StatsPeriodeModel> stats) {
    var r = 0.0, d = 0.0, com = 0.0, mCol = 0.0, mCou = 0.0, mSto = 0.0;
    var nC = 0, nR = 0;

    for (final s in stats) {
      r += s.caRecettes;
      d += s.caDepenses;
      com += s.caCommissions;
      mCol += s.margeColis;
      mCou += s.margeCourses;
      mSto += s.margeStockage;
      nC += s.nbColis;
      nR += s.nbRetours;
    }

    return StatsPeriodeModel(
      id: '_total',
      date: DateTime.fromMillisecondsSinceEpoch(0),
      agenceId: '',
      caRecettes: r,
      caDepenses: d,
      caCommissions: com,
      margeColis: mCol,
      margeCourses: mCou,
      margeStockage: mSto,
      nbColis: nC,
      nbRetours: nR,
    );
  }
}
