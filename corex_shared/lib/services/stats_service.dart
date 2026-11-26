import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/colis_model.dart';
import '../models/course_model.dart';
import '../models/stats_periode_model.dart';
import '../models/transaction_model.dart';
import 'firebase_service.dart';

/// Résultat d'un recalcul complet des agrégats.
class RapportRecalcul {
  final DateTime debut;
  final DateTime fin;
  final int documentsLus;
  final int agregatsEcrits;
  final String? erreur;

  const RapportRecalcul({
    required this.debut,
    required this.fin,
    required this.documentsLus,
    required this.agregatsEcrits,
    this.erreur,
  });

  bool get succes => erreur == null;

  @override
  String toString() => succes
      ? 'Recalcul OK : $documentsLus documents lus, $agregatsEcrits agrégats écrits '
          '(${debut.toIso8601String().substring(0, 10)} → ${fin.toIso8601String().substring(0, 10)})'
      : 'Recalcul ÉCHOUÉ : $erreur';
}

/// Maintient des compteurs pré-calculés par jour et par mois, pour éviter au
/// tableau de bord de relire les collections sources.
///
/// **Principe** : chaque opération métier (encaissement, collecte) incrémente
/// deux documents — celui de sa journée et celui de son mois — via
/// `FieldValue.increment`. Le tableau de bord lit ensuite quelques dizaines
/// d'agrégats au lieu de milliers de documents.
///
/// **Coût** : 2 écritures supplémentaires par opération. Le quota gratuit est
/// de 20 000 écritures par jour, pour une activité actuelle d'environ 120 :
/// la marge est confortable, et c'est un échange délibéré d'écritures (peu
/// nombreuses) contre des lectures (le vrai goulot).
///
/// **Règle d'or** : une panne des statistiques ne doit JAMAIS faire échouer
/// l'opération métier. Toutes les méthodes d'enregistrement avalent leurs
/// erreurs et se contentent de les journaliser — un agrégat faux se répare
/// avec [recalculer], un colis perdu ne se répare pas.
class StatsService {
  /// Instance partagée. Le service est sans état : pas de passage par GetX,
  /// pour qu'un point d'écriture puisse l'appeler sans dépendre de l'ordre
  /// d'enregistrement des services au démarrage.
  static final StatsService instance = StatsService();

  static const String collectionJournaliere = 'stats_journalieres';
  static const String collectionMensuelle = 'stats_mensuelles';
  static const String collectionMeta = 'stats_meta';
  static const String docCouverture = 'couverture';

  FirebaseFirestore get _db => FirebaseService.firestore;

  // ------------------------------------------------------------------
  // Clés de document
  // ------------------------------------------------------------------

  static String _deuxChiffres(int n) => n.toString().padLeft(2, '0');

  static String cleJour(DateTime d) => '${d.year}-${_deuxChiffres(d.month)}-${_deuxChiffres(d.day)}';

  static String cleMois(DateTime d) => '${d.year}-${_deuxChiffres(d.month)}';

  static DateTime debutDuJour(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime debutDuMois(DateTime d) => DateTime(d.year, d.month, 1);

  /// Vrai si [debut]..[fin] couvre des mois civils entiers.
  ///
  /// Détermine la granularité d'agrégat utilisable : les agrégats mensuels
  /// suffisent pour une année ou un mois entier ; toute fenêtre qui démarre
  /// en cours de mois ou s'arrête avant sa fin exige le détail journalier,
  /// sous peine de compter un mois entier pour quelques jours.
  static bool couvreMoisEntiers(DateTime debut, DateTime fin) {
    if (debut.day != 1 || debut.hour != 0 || debut.minute != 0 || debut.second != 0) {
      return false;
    }
    final dernierInstantDuMois = DateTime(fin.year, fin.month + 1, 0, 23, 59, 59);
    return !fin.isBefore(dernierInstantDuMois);
  }

  // ------------------------------------------------------------------
  // Écriture
  // ------------------------------------------------------------------

  /// Applique [deltas] au jour ET au mois de [date], pour [agenceId].
  ///
  /// `set(..., merge: true)` crée le document s'il n'existe pas encore, sans
  /// écraser les compteurs déjà présents : un `increment` sur un champ absent
  /// part de zéro.
  Future<void> _incrementer({
    required String agenceId,
    required DateTime date,
    required Map<String, num> deltas,
  }) async {
    if (deltas.isEmpty) return;

    try {
      final agence = agenceId.isEmpty ? 'inconnue' : agenceId;
      final batch = _db.batch();

      final increments = <String, dynamic>{
        for (final e in deltas.entries) e.key: FieldValue.increment(e.value),
      };

      batch.set(
        _db.collection(collectionJournaliere).doc('${cleJour(date)}_$agence'),
        {
          ...increments,
          'date': Timestamp.fromDate(debutDuJour(date)),
          'agenceId': agence,
          'granularite': 'jour',
        },
        SetOptions(merge: true),
      );

      batch.set(
        _db.collection(collectionMensuelle).doc('${cleMois(date)}_$agence'),
        {
          ...increments,
          'date': Timestamp.fromDate(debutDuMois(date)),
          'agenceId': agence,
          'granularite': 'mois',
        },
        SetOptions(merge: true),
      );

      await batch.commit();
    } catch (e) {
      // Volontairement silencieux : voir la règle d'or dans la doc de classe.
      print('⚠️ [STATS] Agrégat non mis à jour ($e) — réparable avec recalculer()');
    }
  }

  /// Une recette encaissée. [categorieRecette] sert à isoler le stockage,
  /// dont la facture entière est de la marge (voir marge_calculator).
  Future<void> enregistrerRecette({
    required String agenceId,
    required DateTime date,
    required double montant,
    String? categorieRecette,
  }) {
    return _incrementer(
      agenceId: agenceId,
      date: date,
      deltas: {
        'caRecettes': montant,
        if (categorieRecette == 'stockage') 'margeStockage': montant,
        if (estCommission(categorieRecette)) 'caCommissions': montant,
      },
    );
  }

  /// Même critère que l'ancien calcul du tableau de bord
  /// (`categorieRecette.contains('commission')`), isolé ici pour que
  /// l'incrément au fil de l'eau et le recalcul ne puissent pas diverger.
  static bool estCommission(String? categorieRecette) {
    return categorieRecette != null && categorieRecette.toLowerCase().contains('commission');
  }

  Future<void> enregistrerDepense({
    required String agenceId,
    required DateTime date,
    required double montant,
  }) {
    return _incrementer(agenceId: agenceId, date: date, deltas: {'caDepenses': montant});
  }

  /// Marge COREX d'un colis, au moment où il est encaissé.
  Future<void> enregistrerMargeColis({
    required String agenceId,
    required DateTime date,
    required double marge,
  }) {
    return _incrementer(agenceId: agenceId, date: date, deltas: {'margeColis': marge});
  }

  /// Commission COREX d'une course, au moment où elle est encaissée.
  Future<void> enregistrerMargeCourse({
    required String agenceId,
    required DateTime date,
    required double commission,
  }) {
    return _incrementer(agenceId: agenceId, date: date, deltas: {'margeCourses': commission});
  }

  /// Un colis collecté.
  Future<void> enregistrerColisCollecte({
    required String agenceId,
    required DateTime date,
    required bool isRetour,
  }) {
    return _incrementer(
      agenceId: agenceId,
      date: date,
      deltas: {
        'nbColis': 1,
        if (isRetour) 'nbRetours': 1,
      },
    );
  }

  // ------------------------------------------------------------------
  // Lecture
  // ------------------------------------------------------------------

  Future<List<StatsPeriodeModel>> _lire(String collection, DateTime debut, DateTime fin) async {
    try {
      final snapshot = await _db
          .collection(collection)
          .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(debut))
          .where('date', isLessThanOrEqualTo: Timestamp.fromDate(fin))
          .get();
      return snapshot.docs.map(StatsPeriodeModel.fromFirestore).toList();
    } catch (e) {
      print('⚠️ [STATS] Lecture $collection impossible: $e');
      return [];
    }
  }

  /// Agrégats journaliers dont le jour est compris dans [debut]..[fin].
  Future<List<StatsPeriodeModel>> statsJournalieres(DateTime debut, DateTime fin) {
    return _lire(collectionJournaliere, debutDuJour(debut), fin);
  }

  /// Agrégats mensuels dont le mois COMMENCE dans [debut]..[fin].
  ///
  /// À n'utiliser que sur des bornes alignées sur des mois entiers (année
  /// civile, mois en cours) : un mois partiellement couvert serait compté en
  /// entier.
  Future<List<StatsPeriodeModel>> statsMensuelles(DateTime debut, DateTime fin) {
    return _lire(collectionMensuelle, debutDuMois(debut), fin);
  }

  /// Date à partir de laquelle les agrégats sont fiables, ou `null` si aucun
  /// recalcul n'a jamais été fait.
  ///
  /// Le tableau de bord s'en sert pour décider s'il peut utiliser les
  /// agrégats ou s'il doit retomber sur les requêtes directes : sans ce
  /// repère, une période sans activité et une période jamais calculée se
  /// ressemblent — toutes deux rendent zéro.
  Future<DateTime?> couvertureDepuis() async {
    try {
      final doc = await _db.collection(collectionMeta).doc(docCouverture).get();
      if (!doc.exists) return null;
      return (doc.data()?['depuis'] as Timestamp?)?.toDate();
    } catch (e) {
      print('⚠️ [STATS] Couverture illisible: $e');
      return null;
    }
  }

  // ------------------------------------------------------------------
  // Recalcul (reprise de l'historique / réparation)
  // ------------------------------------------------------------------

  /// Transforme des documents sources en compteurs journaliers.
  ///
  /// Clé : `YYYY-MM-DD|agenceId`. Valeur : les champs d'agrégat non nuls.
  ///
  /// Fonction **pure** : aucune entrée/sortie, aucune horloge. C'est ce qui
  /// permet de la confronter en test au calcul direct dont elle doit être
  /// l'exact équivalent — un agrégat qui ne redonne pas le même total que la
  /// requête qu'il remplace est pire qu'une requête lente.
  ///
  /// Les axes de date ne sont pas interchangeables et reproduisent ceux du
  /// calcul de référence : `dateCollecte` pour les volumes, `datePaiement`
  /// pour les marges (voir marge_calculator).
  static Map<String, Map<String, num>> agregerSources({
    required List<TransactionModel> transactions,
    required List<ColisModel> colisCollectes,
    required List<ColisModel> colisPayes,
    required List<CourseModel> coursesPayees,
  }) {
    final parJour = <String, Map<String, num>>{};

    void ajouter(DateTime date, String agenceId, String champ, num valeur) {
      final agence = agenceId.isEmpty ? 'inconnue' : agenceId;
      final cle = '${cleJour(date)}|$agence';
      final compteurs = parJour.putIfAbsent(cle, () => <String, num>{});
      compteurs[champ] = (compteurs[champ] ?? 0) + valeur;
    }

    // 1. Transactions : recettes, dépenses, commissions, marge stockage
    for (final t in transactions) {
      if (t.type == 'recette') {
        ajouter(t.date, t.agenceId, 'caRecettes', t.montant);
        if (t.categorieRecette == 'stockage') {
          ajouter(t.date, t.agenceId, 'margeStockage', t.montant);
        }
        if (estCommission(t.categorieRecette)) {
          ajouter(t.date, t.agenceId, 'caCommissions', t.montant);
        }
      } else if (t.type == 'depense') {
        ajouter(t.date, t.agenceId, 'caDepenses', t.montant);
      }
    }

    // 2. Colis collectés
    for (final c in colisCollectes) {
      ajouter(c.dateCollecte, c.agenceCorexId, 'nbColis', 1);
      if (c.isRetour) {
        ajouter(c.dateCollecte, c.agenceCorexId, 'nbRetours', 1);
      }
    }

    // 3. Colis payés : marge COREX, datée du PAIEMENT.
    // Mêmes conditions que calculerMargeBrute : payé ET daté.
    for (final c in colisPayes) {
      if (c.isPaye && c.datePaiement != null) {
        ajouter(c.datePaiement!, c.agenceCorexId, 'margeColis', c.margeCorex);
      }
    }

    // 4. Courses payées : commission COREX, datée du PAIEMENT
    for (final c in coursesPayees) {
      if (c.paye && c.datePaiement != null) {
        ajouter(c.datePaiement!, c.agenceId, 'margeCourses', c.commissionMontant);
      }
    }

    return parJour;
  }

  /// Recalcule intégralement les agrégats de [debut] à [fin] en relisant les
  /// collections sources.
  ///
  /// À lancer UNE FOIS après le déploiement pour reprendre l'historique
  /// (sinon le tableau de bord n'aurait d'agrégats que pour les opérations
  /// postérieures à la mise en service), puis ponctuellement si un écart est
  /// constaté.
  ///
  /// L'opération écrit les agrégats en **écrasement** et non en incrément :
  /// la relancer deux fois donne le même résultat. En contrepartie, évitez de
  /// la lancer sur la journée en cours pendant que des opérations arrivent —
  /// une opération enregistrée entre la lecture et l'écriture serait perdue
  /// pour l'agrégat (il suffira de relancer le recalcul).
  ///
  /// Coûteux par nature (c'est exactement ce que le tableau de bord ne fait
  /// plus) : c'est le prix d'une seule reprise, pas d'un affichage.
  Future<RapportRecalcul> recalculer({required DateTime debut, required DateTime fin}) async {
    var lus = 0;

    try {
      print('🔄 [STATS] Recalcul ${cleJour(debut)} → ${cleJour(fin)}...');

      Future<List<T>> lire<T>(
        String collection,
        String champDate,
        T Function(DocumentSnapshot) depuisDoc,
      ) async {
        final snapshot = await _db
            .collection(collection)
            .where(champDate, isGreaterThanOrEqualTo: Timestamp.fromDate(debut))
            .where(champDate, isLessThanOrEqualTo: Timestamp.fromDate(fin))
            .get();
        lus += snapshot.docs.length;
        return snapshot.docs.map(depuisDoc).toList();
      }

      final transactions = await lire('transactions', 'date', TransactionModel.fromFirestore);
      final colisCollectes = await lire('colis', 'dateCollecte', ColisModel.fromFirestore);
      final colisPayes = await lire('colis', 'datePaiement', ColisModel.fromFirestore);
      final coursesPayees = await lire('courses', 'datePaiement', CourseModel.fromFirestore);

      final parJour = agregerSources(
        transactions: transactions,
        colisCollectes: colisCollectes,
        colisPayes: colisPayes,
        coursesPayees: coursesPayees,
      );

      // Écriture : jours d'abord, puis mois reconstruits depuis les jours
      final ecrits = await _ecrireAgregats(parJour);

      // 6. Repère de couverture
      await _enregistrerCouverture(debut);

      final rapport = RapportRecalcul(debut: debut, fin: fin, documentsLus: lus, agregatsEcrits: ecrits);
      print('✅ [STATS] $rapport');
      return rapport;
    } catch (e) {
      final rapport = RapportRecalcul(
        debut: debut,
        fin: fin,
        documentsLus: lus,
        agregatsEcrits: 0,
        erreur: e.toString(),
      );
      print('❌ [STATS] $rapport');
      return rapport;
    }
  }

  /// Écrit les agrégats journaliers puis les totaux mensuels correspondants.
  Future<int> _ecrireAgregats(Map<String, Map<String, num>> parJour) async {
    const champs = [
      'caRecettes',
      'caDepenses',
      'caCommissions',
      'margeColis',
      'margeCourses',
      'margeStockage',
      'nbColis',
      'nbRetours',
    ];

    // Totaux mensuels reconstruits depuis les totaux journaliers, pour que
    // les deux granularités ne puissent pas diverger.
    final parMois = <String, Map<String, num>>{};

    final docs = <({String collection, String id, Map<String, dynamic> donnees})>[];

    for (final entree in parJour.entries) {
      final morceaux = entree.key.split('|');
      final jour = DateTime.parse(morceaux[0]);
      final agence = morceaux[1];

      final cleM = '${cleMois(jour)}|$agence';
      final moisCompteurs = parMois.putIfAbsent(cleM, () => <String, num>{});
      for (final champ in champs) {
        final v = entree.value[champ] ?? 0;
        if (v != 0) moisCompteurs[champ] = (moisCompteurs[champ] ?? 0) + v;
      }

      docs.add((
        collection: collectionJournaliere,
        id: '${morceaux[0]}_$agence',
        donnees: {
          for (final champ in champs) champ: entree.value[champ] ?? 0,
          'date': Timestamp.fromDate(jour),
          'agenceId': agence,
          'granularite': 'jour',
        },
      ));
    }

    for (final entree in parMois.entries) {
      final morceaux = entree.key.split('|');
      final mois = DateTime.parse('${morceaux[0]}-01');
      final agence = morceaux[1];

      docs.add((
        collection: collectionMensuelle,
        id: '${morceaux[0]}_$agence',
        donnees: {
          for (final champ in champs) champ: entree.value[champ] ?? 0,
          'date': Timestamp.fromDate(mois),
          'agenceId': agence,
          'granularite': 'mois',
        },
      ));
    }

    // Firestore limite un batch à 500 opérations.
    const tailleLot = 400;
    for (var i = 0; i < docs.length; i += tailleLot) {
      final lot = docs.skip(i).take(tailleLot);
      final batch = _db.batch();
      for (final d in lot) {
        batch.set(_db.collection(d.collection).doc(d.id), d.donnees);
      }
      await batch.commit();
    }

    return docs.length;
  }

  /// Recule le repère de couverture si [debut] est antérieur à ce qui est
  /// déjà couvert. Il ne doit jamais avancer : un recalcul portant sur le
  /// mois dernier ne rend pas l'année précédente moins fiable.
  Future<void> _enregistrerCouverture(DateTime debut) async {
    try {
      final actuelle = await couvertureDepuis();
      if (actuelle != null && !debut.isBefore(actuelle)) return;

      await _db.collection(collectionMeta).doc(docCouverture).set({
        'depuis': Timestamp.fromDate(debutDuJour(debut)),
        'misAJourLe': Timestamp.fromDate(DateTime.now()),
      }, SetOptions(merge: true));
    } catch (e) {
      print('⚠️ [STATS] Couverture non enregistrée: $e');
    }
  }
}
