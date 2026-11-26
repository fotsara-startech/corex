import 'package:corex_shared/constants/app_constants.dart';
import 'package:corex_shared/models/colis_model.dart';
import 'package:corex_shared/models/course_model.dart';
import 'package:corex_shared/models/stats_periode_model.dart';
import 'package:corex_shared/models/transaction_model.dart';
import 'package:corex_shared/services/stats_service.dart';
import 'package:corex_shared/utils/marge_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

// ---------------------------------------------------------------------------
// Fabriques de données de test
// ---------------------------------------------------------------------------

ColisModel colis({
  required String id,
  required DateTime dateCollecte,
  String agence = 'A1',
  double fraisLivraison = 0,
  double fraisCollecte = 0,
  double commissionVente = 0,
  double montantTarif = 0,
  bool isPaye = false,
  DateTime? datePaiement,
  String modeLivraison = AppConstants.modeDomicile,
  bool isRetour = false,
}) {
  return ColisModel(
    id: id,
    numeroSuivi: 'COL-$id',
    expediteurNom: 'Exp',
    expediteurTelephone: '690000000',
    expediteurAdresse: 'Douala',
    destinataireNom: 'Dest',
    destinataireTelephone: '690000001',
    destinataireAdresse: 'Yaoundé',
    destinataireVille: 'Yaoundé',
    contenu: 'Test',
    montantTarif: montantTarif,
    fraisLivraison: fraisLivraison,
    fraisCollecte: fraisCollecte,
    commissionVente: commissionVente,
    isPaye: isPaye,
    datePaiement: datePaiement,
    modeLivraison: modeLivraison,
    statut: 'collecte',
    agenceCorexId: agence,
    commercialId: 'C1',
    dateCollecte: dateCollecte,
    historique: const [],
    isRetour: isRetour,
  );
}

CourseModel course({
  required String id,
  String agence = 'A1',
  double montantEstime = 10000,
  double? commissionMontant,
  bool paye = false,
  DateTime? datePaiement,
  DateTime? dateCreation,
}) {
  return CourseModel(
    id: id,
    clientId: 'CL1',
    clientNom: 'Client',
    clientTelephone: '690000002',
    instructions: 'Aller chercher',
    lieu: 'Akwa',
    tache: 'Course',
    montantEstime: montantEstime,
    commissionMontant: commissionMontant,
    agenceId: agence,
    createdBy: 'U1',
    paye: paye,
    datePaiement: datePaiement,
    dateCreation: dateCreation ?? DateTime(2026, 1, 1),
  );
}

TransactionModel transaction({
  required String id,
  required DateTime date,
  required String type,
  required double montant,
  String agence = 'A1',
  String? categorieRecette,
}) {
  return TransactionModel(
    id: id,
    agenceId: agence,
    type: type,
    montant: montant,
    date: date,
    categorieRecette: categorieRecette,
    description: 'Test',
    userId: 'U1',
  );
}

/// Rejoue ce que fait le tableau de bord : agrège les sources, puis relit les
/// compteurs comme s'ils venaient de Firestore.
List<StatsPeriodeModel> agregerPuisRelire({
  List<TransactionModel> transactions = const [],
  List<ColisModel> colisCollectes = const [],
  List<ColisModel> colisPayes = const [],
  List<CourseModel> coursesPayees = const [],
}) {
  final parJour = StatsService.agregerSources(
    transactions: transactions,
    colisCollectes: colisCollectes,
    colisPayes: colisPayes,
    coursesPayees: coursesPayees,
  );

  return parJour.entries.map((e) {
    final morceaux = e.key.split('|');
    double d(String champ) => (e.value[champ] ?? 0).toDouble();
    int i(String champ) => (e.value[champ] ?? 0).toInt();

    return StatsPeriodeModel(
      id: e.key,
      date: DateTime.parse(morceaux[0]),
      agenceId: morceaux[1],
      caRecettes: d('caRecettes'),
      caDepenses: d('caDepenses'),
      caCommissions: d('caCommissions'),
      margeColis: d('margeColis'),
      margeCourses: d('margeCourses'),
      margeStockage: d('margeStockage'),
      nbColis: i('nbColis'),
      nbRetours: i('nbRetours'),
    );
  }).toList();
}

/// Somme les agrégats dont le jour tombe dans [debut]..[fin].
StatsPeriodeModel totalSur(List<StatsPeriodeModel> stats, DateTime debut, DateTime fin) {
  return StatsPeriodeModel.totaliser(
    stats.where((s) => !s.date.isBefore(StatsService.debutDuJour(debut)) && !s.date.isAfter(fin)),
  );
}

void main() {
  // Trois jours de données, deux agences, tous les cas de marge.
  final j1 = DateTime(2026, 3, 10, 9);
  final j2 = DateTime(2026, 3, 11, 14);
  final j3 = DateTime(2026, 4, 2, 11);

  group('Les agrégats redonnent exactement le calcul direct', () {
    test('marge brute : agrégats == calculerMargeBrute', () {
      // Un colis par mode de livraison, dont un non payé et un payé hors
      // période — les cas où les deux calculs pourraient diverger.
      final colisPayes = [
        // Mode domicile : marge = fraisLivraison + commissionVente = 2500
        colis(
          id: 'c1',
          dateCollecte: j1,
          fraisLivraison: 2000,
          fraisCollecte: 15000,
          commissionVente: 500,
          montantTarif: 17500,
          isPaye: true,
          datePaiement: j1,
        ),
        // Mode agence de transport : marge = montantTarif = 1200
        colis(
          id: 'c2',
          dateCollecte: j1,
          fraisLivraison: 3000,
          fraisCollecte: 2000,
          commissionVente: 200,
          montantTarif: 1200,
          isPaye: true,
          datePaiement: j2,
          modeLivraison: AppConstants.modeAgenceTransport,
        ),
        // Payé mais HORS période : ne doit compter nulle part dans [j1, j2]
        colis(
          id: 'c3',
          dateCollecte: j1,
          fraisLivraison: 9999,
          commissionVente: 1,
          montantTarif: 10000,
          isPaye: true,
          datePaiement: j3,
        ),
        // Daté mais non payé : exclu des deux côtés
        colis(
          id: 'c4',
          dateCollecte: j1,
          fraisLivraison: 5000,
          montantTarif: 5000,
          isPaye: false,
          datePaiement: j1,
        ),
      ];

      final coursesPayees = [
        course(id: 'co1', commissionMontant: 1500, paye: true, datePaiement: j1),
        course(id: 'co2', commissionMontant: 700, paye: true, datePaiement: j3), // hors période
        course(id: 'co3', commissionMontant: 999, paye: false, datePaiement: j2), // non payée
      ];

      final transactions = [
        transaction(id: 't1', date: j1, type: 'recette', montant: 4000, categorieRecette: 'stockage'),
        transaction(id: 't2', date: j2, type: 'recette', montant: 1000, categorieRecette: 'livraison'),
        transaction(id: 't3', date: j3, type: 'recette', montant: 8000, categorieRecette: 'stockage'),
      ];

      final debut = DateTime(2026, 3, 10);
      final fin = DateTime(2026, 3, 11, 23, 59, 59);

      // Calcul direct, celui que le tableau de bord faisait avant
      final attendu = calculerMargeBrute(
        colis: colisPayes,
        courses: coursesPayees,
        transactions: transactions,
        debut: debut,
        fin: fin,
      );

      // Calcul par agrégats
      final stats = agregerPuisRelire(
        transactions: transactions,
        colisPayes: colisPayes,
        coursesPayees: coursesPayees,
      );
      final obtenu = totalSur(stats, debut, fin).margeBrute;

      expect(attendu, 2500 + 1200 + 1500 + 4000);
      expect(obtenu, closeTo(attendu, 0.001));
    });

    test('chiffre d\'affaires, dépenses et commissions == filtrage direct', () {
      final transactions = [
        transaction(id: 't1', date: j1, type: 'recette', montant: 5000, categorieRecette: 'livraison'),
        transaction(id: 't2', date: j1, type: 'recette', montant: 1500, categorieRecette: 'commission_courses'),
        transaction(id: 't3', date: j1, type: 'depense', montant: 2000),
        transaction(id: 't4', date: j2, type: 'recette', montant: 3000, categorieRecette: 'expedition'),
        transaction(id: 't5', date: j3, type: 'recette', montant: 9999, categorieRecette: 'livraison'),
      ];

      final debut = DateTime(2026, 3, 10);
      final fin = DateTime(2026, 3, 11, 23, 59, 59);

      bool dansPeriode(TransactionModel t) => !t.date.isBefore(debut) && !t.date.isAfter(fin);

      final caDirect = transactions.where((t) => t.type == 'recette' && dansPeriode(t)).fold(0.0, (s, t) => s + t.montant);
      final depensesDirect = transactions.where((t) => t.type == 'depense' && dansPeriode(t)).fold(0.0, (s, t) => s + t.montant);
      final commissionsDirect = transactions
          .where((t) => t.type == 'recette' && dansPeriode(t) && StatsService.estCommission(t.categorieRecette))
          .fold(0.0, (s, t) => s + t.montant);

      final total = totalSur(agregerPuisRelire(transactions: transactions), debut, fin);

      expect(total.caRecettes, closeTo(caDirect, 0.001));
      expect(total.caDepenses, closeTo(depensesDirect, 0.001));
      expect(total.caCommissions, closeTo(commissionsDirect, 0.001));
      expect(total.caRecettes, 9500);
      expect(total.caCommissions, 1500);
    });

    test('volumes de colis et retours == comptage direct', () {
      final colisCollectes = [
        colis(id: 'c1', dateCollecte: j1),
        colis(id: 'c2', dateCollecte: j1, isRetour: true),
        colis(id: 'c3', dateCollecte: j2, agence: 'A2'),
        colis(id: 'c4', dateCollecte: j3), // hors période
      ];

      final debut = DateTime(2026, 3, 10);
      final fin = DateTime(2026, 3, 11, 23, 59, 59);

      final dansPeriode = colisCollectes.where((c) => !c.dateCollecte.isBefore(debut) && !c.dateCollecte.isAfter(fin));

      final total = totalSur(agregerPuisRelire(colisCollectes: colisCollectes), debut, fin);

      expect(total.nbColis, dansPeriode.length);
      expect(total.nbRetours, dansPeriode.where((c) => c.isRetour).length);
      expect(total.nbColis, 3);
      expect(total.nbRetours, 1);
    });

    test('la ventilation par agence somme au total toutes agences', () {
      final transactions = [
        transaction(id: 't1', date: j1, type: 'recette', montant: 5000, agence: 'A1'),
        transaction(id: 't2', date: j1, type: 'recette', montant: 3000, agence: 'A2'),
        transaction(id: 't3', date: j2, type: 'recette', montant: 2000, agence: 'A2'),
      ];

      final stats = agregerPuisRelire(transactions: transactions);
      final debut = DateTime(2026, 3, 10);
      final fin = DateTime(2026, 3, 11, 23, 59, 59);

      double pourAgence(String a) =>
          StatsPeriodeModel.totaliser(stats.where((s) => s.agenceId == a)).caRecettes;

      expect(pourAgence('A1'), 5000);
      expect(pourAgence('A2'), 5000);
      expect(pourAgence('A1') + pourAgence('A2'), totalSur(stats, debut, fin).caRecettes);
    });
  });

  group('Cohérence des compteurs', () {
    test('un colis payé un autre jour que sa collecte compte sur chaque axe', () {
      // Collecté en mars, payé en avril : le volume appartient à mars, la
      // marge à avril. C'est tout l'intérêt des deux axes de date.
      final c = colis(
        id: 'c1',
        dateCollecte: j1,
        fraisLivraison: 2000,
        commissionVente: 500,
        montantTarif: 2500,
        isPaye: true,
        datePaiement: j3,
      );

      final stats = agregerPuisRelire(colisCollectes: [c], colisPayes: [c]);

      final mars = totalSur(stats, DateTime(2026, 3, 1), DateTime(2026, 3, 31, 23, 59, 59));
      final avril = totalSur(stats, DateTime(2026, 4, 1), DateTime(2026, 4, 30, 23, 59, 59));

      expect(mars.nbColis, 1, reason: 'le volume suit la date de collecte');
      expect(mars.margeColis, 0, reason: 'rien n\'est encaissé en mars');
      expect(avril.nbColis, 0);
      expect(avril.margeColis, 2500, reason: 'la marge suit la date de paiement');
    });

    test('le total mensuel égale la somme des totaux journaliers', () {
      final transactions = [
        transaction(id: 't1', date: DateTime(2026, 3, 1, 8), type: 'recette', montant: 1000),
        transaction(id: 't2', date: DateTime(2026, 3, 15, 12), type: 'recette', montant: 2000),
        transaction(id: 't3', date: DateTime(2026, 3, 31, 23), type: 'recette', montant: 3000),
        transaction(id: 't4', date: DateTime(2026, 4, 1, 1), type: 'recette', montant: 4000),
      ];

      final stats = agregerPuisRelire(transactions: transactions);

      final mars = totalSur(stats, DateTime(2026, 3, 1), DateTime(2026, 3, 31, 23, 59, 59));
      expect(mars.caRecettes, 6000, reason: 'le 31 à 23h doit rester dans mars');

      final avril = totalSur(stats, DateTime(2026, 4, 1), DateTime(2026, 4, 30, 23, 59, 59));
      expect(avril.caRecettes, 4000);
    });

    test('agréger deux fois les mêmes sources donne le même résultat', () {
      // Le recalcul écrit en écrasement : le relancer ne doit jamais doubler.
      final transactions = [
        transaction(id: 't1', date: j1, type: 'recette', montant: 5000),
      ];

      final premier = StatsService.agregerSources(transactions: transactions, colisCollectes: const [], colisPayes: const [], coursesPayees: const []);
      final second = StatsService.agregerSources(transactions: transactions, colisCollectes: const [], colisPayes: const [], coursesPayees: const []);

      expect(second, premier);
      expect(premier['2026-03-10|A1']!['caRecettes'], 5000);
    });

    test('une agence absente ne perd pas les montants', () {
      final stats = agregerPuisRelire(
        transactions: [transaction(id: 't1', date: j1, type: 'recette', montant: 700, agence: '')],
      );

      expect(stats.single.agenceId, 'inconnue');
      expect(stats.single.caRecettes, 700);
    });
  });

  group('Choix de la granularité', () {
    test('une année civile et un mois entier passent par les agrégats mensuels', () {
      expect(StatsService.couvreMoisEntiers(DateTime(2026, 1, 1), DateTime(2026, 12, 31, 23, 59, 59)), isTrue);
      expect(StatsService.couvreMoisEntiers(DateTime(2026, 3, 1), DateTime(2026, 3, 31, 23, 59, 59)), isTrue);
    });

    test('une fenêtre partielle exige le détail journalier', () {
      // Aujourd'hui, cette semaine, un mois tronqué : un agrégat mensuel
      // compterait le mois entier.
      expect(StatsService.couvreMoisEntiers(DateTime(2026, 3, 10), DateTime(2026, 3, 10, 23, 59, 59)), isFalse);
      expect(StatsService.couvreMoisEntiers(DateTime(2026, 3, 1), DateTime(2026, 3, 15, 23, 59, 59)), isFalse);
      expect(StatsService.couvreMoisEntiers(DateTime(2026, 3, 1, 9), DateTime(2026, 3, 31, 23, 59, 59)), isFalse);
    });

    test('les clés de document sont stables et triables', () {
      expect(StatsService.cleJour(DateTime(2026, 3, 7, 23, 59)), '2026-03-07');
      expect(StatsService.cleMois(DateTime(2026, 12, 31)), '2026-12');
      expect(StatsService.debutDuJour(DateTime(2026, 3, 7, 23, 59)), DateTime(2026, 3, 7));
      expect(StatsService.debutDuMois(DateTime(2026, 3, 7)), DateTime(2026, 3, 1));
    });
  });
}
