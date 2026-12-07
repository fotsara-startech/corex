import 'package:corex_shared/models/transaction_model.dart';
import 'package:corex_shared/utils/caisse_export.dart';
import 'package:flutter_test/flutter_test.dart';

TransactionModel tx(
  String id,
  DateTime date,
  String type,
  double montant, {
  String? categorieRecette,
  String? categorieDepense,
  String userId = 'u1',
  String description = 'Test',
  String? reference,
}) {
  return TransactionModel(
    id: id,
    agenceId: 'A1',
    type: type,
    montant: montant,
    date: date,
    categorieRecette: categorieRecette,
    categorieDepense: categorieDepense,
    description: description,
    reference: reference,
    userId: userId,
  );
}

void main() {
  final lundi = DateTime(2026, 12, 1, 9, 30);
  final lundiSoir = DateTime(2026, 12, 1, 18, 0);
  final mardi = DateTime(2026, 12, 2, 8, 15);
  final jeudi = DateTime(2026, 12, 4, 14, 0);

  final jeu = [
    tx('t3', jeudi, 'recette', 7000, categorieRecette: 'stockage'),
    tx('t1', lundi, 'recette', 10000, categorieRecette: 'livraison'),
    tx('t2', lundiSoir, 'depense', 2500, categorieDepense: 'carburant'),
    tx('t4', mardi, 'recette', 3000, categorieRecette: 'livraison'),
    tx('t5', mardi, 'depense', 1000, categorieDepense: 'carburant'),
  ];

  group('Totaux', () {
    test('recettes, dépenses et solde correspondent à la somme des opérations', () {
      final e = CaisseExport.depuis(transactions: jeu);

      expect(e.resume.totalRecettes, 20000);
      expect(e.resume.totalDepenses, 3500);
      expect(e.resume.solde, 16500);
      expect(e.resume.nombreOperations, 5);
      expect(e.resume.nombreRecettes, 3);
      expect(e.resume.nombreDepenses, 2);
      expect(e.resume.nombreAutres, 0);
    });

    test('mêmes chiffres que l\'écran Historique (filtrage par type)', () {
      // L'écran calcule : recettes = type 'recette', dépenses = type 'depense'.
      final e = CaisseExport.depuis(transactions: jeu);
      final recettesEcran = jeu.where((t) => t.type == 'recette').fold(0.0, (s, t) => s + t.montant);
      final depensesEcran = jeu.where((t) => t.type == 'depense').fold(0.0, (s, t) => s + t.montant);

      expect(e.resume.totalRecettes, recettesEcran);
      expect(e.resume.totalDepenses, depensesEcran);
    });

    test('liste vide : tout à zéro, sans erreur', () {
      final e = CaisseExport.depuis(transactions: const []);

      expect(e.operations, isEmpty);
      expect(e.jours, isEmpty);
      expect(e.resume.solde, 0);
      expect(e.resume.categoriesRecettes, isEmpty);
    });
  });

  group('Ordre et solde cumulé', () {
    test('opérations en ordre chronologique, quel que soit l\'ordre d\'entrée', () {
      final e = CaisseExport.depuis(transactions: jeu);
      expect(e.operations.map((o) => o.transaction.id), ['t1', 't2', 't4', 't5', 't3']);
    });

    test('le solde cumulé évolue ligne à ligne et finit au solde total', () {
      final e = CaisseExport.depuis(transactions: jeu);

      expect(e.operations.map((o) => o.soldeCumule), [10000, 7500, 10500, 9500, 16500]);
      expect(e.operations.last.soldeCumule, e.resume.solde);
    });

    test('deux opérations au même instant sont départagées par identifiant', () {
      // Sans règle de départage l'ordre — donc le solde cumulé — dépendrait de
      // l'ordre dans lequel Firestore renvoie les documents.
      final instant = DateTime(2026, 12, 1, 10);
      final a = CaisseExport.depuis(transactions: [
        tx('b', instant, 'depense', 500),
        tx('a', instant, 'recette', 1000),
      ]);
      final b = CaisseExport.depuis(transactions: [
        tx('a', instant, 'recette', 1000),
        tx('b', instant, 'depense', 500),
      ]);

      expect(a.operations.map((o) => o.transaction.id), ['a', 'b']);
      expect(b.operations.map((o) => o.transaction.id), ['a', 'b']);
      expect(a.operations.map((o) => o.soldeCumule), b.operations.map((o) => o.soldeCumule));
    });

    test('la liste d\'entrée n\'est pas modifiée', () {
      final avant = jeu.map((t) => t.id).toList();
      CaisseExport.depuis(transactions: jeu);
      expect(jeu.map((t) => t.id).toList(), avant);
    });
  });

  group('Totaux par jour', () {
    test('une ligne par jour, en ordre croissant, avec le bon décompte', () {
      final e = CaisseExport.depuis(transactions: jeu);

      expect(e.jours.map((j) => j.jour), [DateTime(2026, 12, 1), DateTime(2026, 12, 2), DateTime(2026, 12, 4)]);
      expect(e.jours.map((j) => j.recettes), [10000, 3000, 7000]);
      expect(e.jours.map((j) => j.depenses), [2500, 1000, 0]);
      expect(e.jours.map((j) => j.solde), [7500, 2000, 7000]);
      expect(e.jours.map((j) => j.nombre), [2, 2, 1]);
    });

    test('la somme des jours égale les totaux (rien perdu, rien compté deux fois)', () {
      final e = CaisseExport.depuis(transactions: jeu);

      expect(e.jours.fold(0.0, (s, j) => s + j.recettes), e.resume.totalRecettes);
      expect(e.jours.fold(0.0, (s, j) => s + j.depenses), e.resume.totalDepenses);
      expect(e.jours.fold(0, (s, j) => s + j.nombre), e.resume.nombreOperations);
    });

    test('23h59 et 00h00 tombent dans deux jours différents', () {
      final e = CaisseExport.depuis(transactions: [
        tx('a', DateTime(2026, 12, 1, 23, 59, 59), 'recette', 100),
        tx('b', DateTime(2026, 12, 2, 0, 0, 0), 'recette', 200),
      ]);

      expect(e.jours.length, 2);
      expect(e.jours[0].recettes, 100);
      expect(e.jours[1].recettes, 200);
    });
  });

  group('Catégories', () {
    test('regroupées par type, triées du plus gros total au plus petit', () {
      final e = CaisseExport.depuis(transactions: jeu);

      final rec = e.resume.categoriesRecettes;
      expect(rec.map((c) => c.categorie), ['livraison', 'stockage']);
      expect(rec.map((c) => c.total), [13000, 7000]);
      expect(rec.map((c) => c.nombre), [2, 1]);

      final dep = e.resume.categoriesDepenses;
      expect(dep.single.categorie, 'carburant');
      expect(dep.single.total, 3500);
    });

    test('les totaux par catégorie somment au total général', () {
      final e = CaisseExport.depuis(transactions: jeu);

      expect(e.resume.categoriesRecettes.fold(0.0, (s, c) => s + c.total), e.resume.totalRecettes);
      expect(e.resume.categoriesDepenses.fold(0.0, (s, c) => s + c.total), e.resume.totalDepenses);
    });

    test('une catégorie absente ou vide devient « Non catégorisé »', () {
      final e = CaisseExport.depuis(transactions: [
        tx('a', lundi, 'recette', 100),
        tx('b', lundi, 'recette', 50, categorieRecette: '   '),
        tx('c', lundi, 'depense', 30),
      ]);

      expect(e.resume.categoriesRecettes.single.categorie, categorieNonRenseignee);
      expect(e.resume.categoriesRecettes.single.total, 150);
      expect(e.resume.categoriesDepenses.single.categorie, categorieNonRenseignee);
    });

    test('une recette ne lit jamais la catégorie de dépense, et inversement', () {
      final e = CaisseExport.depuis(transactions: [
        tx('a', lundi, 'recette', 100, categorieRecette: 'livraison', categorieDepense: 'loyer'),
        tx('b', lundi, 'depense', 40, categorieRecette: 'livraison', categorieDepense: 'loyer'),
      ]);

      expect(e.resume.categoriesRecettes.single.categorie, 'livraison');
      expect(e.resume.categoriesDepenses.single.categorie, 'loyer');
    });
  });

  group('Anomalies et auteurs', () {
    test('un type inconnu est listé mais ne fausse aucun montant, et reste visible', () {
      final e = CaisseExport.depuis(transactions: [
        tx('a', lundi, 'recette', 1000, categorieRecette: 'x'),
        tx('b', lundi, 'virement', 999),
      ]);

      expect(e.operations.length, 2, reason: 'la ligne n\'est pas silencieusement perdue');
      expect(e.resume.totalRecettes, 1000);
      expect(e.resume.totalDepenses, 0);
      expect(e.resume.nombreAutres, 1);
      expect(e.resume.nombreOperations, e.resume.nombreRecettes + e.resume.nombreDepenses + e.resume.nombreAutres);
    });

    test('le nom de l\'auteur est repris, sinon l\'identifiant, sinon vide', () {
      final e = CaisseExport.depuis(
        transactions: [
          tx('a', lundi, 'recette', 1, userId: 'u1'),
          tx('b', lundiSoir, 'recette', 1, userId: 'u-inconnu'),
          tx('c', mardi, 'recette', 1, userId: ''),
        ],
        auteurs: {'u1': 'Marie Ngo'},
      );

      expect(e.operations.map((o) => o.auteur), ['Marie Ngo', 'u-inconnu', '']);
    });

    test('libellés de type', () {
      final e = CaisseExport.depuis(transactions: [
        tx('a', lundi, 'recette', 1),
        tx('b', lundiSoir, 'depense', 1),
      ]);
      expect(e.operations.map((o) => o.typeLibelle), ['Recette', 'Dépense']);
    });
  });
}
