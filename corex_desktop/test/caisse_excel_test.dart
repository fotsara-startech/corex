import 'package:corex_desktop/utils/caisse_excel.dart';
import 'package:corex_shared/models/transaction_model.dart';
import 'package:corex_shared/utils/caisse_export.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

TransactionModel tx(String id, DateTime date, String type, double montant, {String? cr, String? cd, String user = 'u1'}) {
  return TransactionModel(
    id: id,
    agenceId: 'A1',
    type: type,
    montant: montant,
    date: date,
    categorieRecette: cr,
    categorieDepense: cd,
    description: 'Op $id',
    reference: 'REF-$id',
    userId: user,
  );
}

/// Le fichier est généré, ré-encodé en octets, puis RELU comme le ferait
/// Excel : ce qu'on vérifie ici est ce que le PDG ouvrira vraiment.
Excel relire(CaisseExport export) {
  final octets = construireClasseurCaisse(
    export: export,
    infos: InfosExportCaisse(
      agence: 'Douala',
      periode: 'du 01/12/2026 au 04/12/2026',
      filtres: 'Aucun filtre',
      genereLe: DateTime(2026, 12, 4, 16, 30),
      genereePar: 'Raoul F.',
    ),
  );
  expect(octets, isNotNull);
  return Excel.decodeBytes(octets!);
}

String? texte(Sheet f, int col, int ligne) {
  final v = f.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: ligne)).value;
  return v is TextCellValue ? v.value.toString() : v?.toString();
}

CellValue? valeur(Sheet f, int col, int ligne) => f.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: ligne)).value;

double nombre(Sheet f, int col, int ligne) {
  final v = valeur(f, col, ligne);
  if (v is DoubleCellValue) return v.value;
  if (v is IntCellValue) return v.value.toDouble();
  fail('Cellule ($col,$ligne) attendue numérique, trouvée : ${v.runtimeType}');
}

void main() {
  final export = CaisseExport.depuis(
    transactions: [
      tx('t1', DateTime(2026, 12, 1, 9, 30), 'recette', 10000, cr: 'livraison'),
      tx('t2', DateTime(2026, 12, 1, 18, 5), 'depense', 2500, cd: 'carburant', user: 'u2'),
      tx('t3', DateTime(2026, 12, 4, 14, 0), 'recette', 7000, cr: 'stockage'),
    ],
    auteurs: {'u1': 'Marie Ngo', 'u2': 'Paul Eto'},
  );

  group('Structure du classeur', () {
    test('trois feuilles, et la feuille vide par défaut a disparu', () {
      final xl = relire(export);
      expect(xl.tables.keys.toSet(), {'Résumé', 'Opérations', 'Par jour'});
      expect(xl.tables.containsKey('Sheet1'), isFalse);
    });

    test('les en-têtes de la feuille Opérations sont ceux annoncés', () {
      final f = relire(export)['Opérations'];
      final entetes = List.generate(11, (c) => texte(f, c, 0));

      expect(entetes, [
        'Date',
        'Heure',
        'Type',
        'Catégorie',
        'Description',
        'Référence',
        'Recette (FCFA)',
        'Dépense (FCFA)',
        'Solde cumulé (FCFA)',
        'Saisi par',
        'Identifiant',
      ]);
    });
  });

  group('Feuille Opérations', () {
    test('une ligne par opération, plus une ligne de total', () {
      final f = relire(export)['Opérations'];
      // en-tête + 3 opérations + total
      expect(f.maxRows, 5);
      expect(texte(f, 0, 4), 'TOTAL');
    });

    test('dates et heures sont de vraies cellules typées, pas du texte', () {
      // C'est ce qui permet de trier et filtrer par date dans Excel.
      final f = relire(export)['Opérations'];

      final date = valeur(f, 0, 1);
      expect(date, isA<DateCellValue>());
      expect((date as DateCellValue).year, 2026);
      expect(date.month, 12);
      expect(date.day, 1);

      final heure = valeur(f, 1, 1);
      expect(heure, isA<TimeCellValue>());
      expect((heure as TimeCellValue).hour, 9);
      expect(heure.minute, 30);
    });

    test('les montants sont numériques, et une recette laisse la colonne Dépense vide', () {
      final f = relire(export)['Opérations'];

      // ligne 1 : recette de 10 000
      expect(nombre(f, 6, 1), 10000);
      expect(valeur(f, 7, 1), isNull);

      // ligne 2 : dépense de 2 500
      expect(valeur(f, 6, 2), isNull);
      expect(nombre(f, 7, 2), 2500);
    });

    test('type, catégorie, référence, auteur et identifiant sont repris', () {
      final f = relire(export)['Opérations'];

      expect(texte(f, 2, 1), 'Recette');
      expect(texte(f, 3, 1), 'livraison');
      expect(texte(f, 5, 1), 'REF-t1');
      expect(texte(f, 9, 1), 'Marie Ngo');
      expect(texte(f, 10, 1), 't1');

      expect(texte(f, 2, 2), 'Dépense');
      expect(texte(f, 9, 2), 'Paul Eto');
    });

    test('le solde cumulé de la dernière opération égale la ligne de total', () {
      final f = relire(export)['Opérations'];

      expect(nombre(f, 8, 3), 14500, reason: 'après 10000 − 2500 + 7000');
      expect(nombre(f, 6, 4), 17000, reason: 'total recettes');
      expect(nombre(f, 7, 4), 2500, reason: 'total dépenses');
      expect(nombre(f, 8, 4), 14500, reason: 'solde');
    });

    test('la somme des cellules de la colonne Recette égale le total affiché', () {
      // Ce que ferait un comptable avec =SOMME() : le total écrit doit
      // correspondre à la somme réelle des lignes.
      final f = relire(export)['Opérations'];
      var somme = 0.0;
      for (var l = 1; l <= 3; l++) {
        final v = valeur(f, 6, l);
        if (v != null) somme += nombre(f, 6, l);
      }
      expect(somme, nombre(f, 6, 4));
    });
  });

  group('Feuille Par jour', () {
    test('une ligne par jour avec recettes, dépenses et solde', () {
      final f = relire(export)['Par jour'];

      // 1er et 4 décembre : le 2 et le 3 n'ont aucune opération, ils n'apparaissent pas.
      expect(f.maxRows, 4, reason: 'en-tête + 2 jours + total');

      expect(nombre(f, 1, 1), 10000);
      expect(nombre(f, 2, 1), 2500);
      expect(nombre(f, 3, 1), 7500);
      expect(nombre(f, 4, 1), 2);

      expect(nombre(f, 1, 2), 7000);
      expect(nombre(f, 2, 2), 0);
      expect(nombre(f, 3, 2), 7000);

      expect(texte(f, 0, 3), 'TOTAL');
      expect(nombre(f, 3, 3), 14500);
    });
  });

  group('Feuille Résumé', () {
    test('reprend l\'en-tête : agence, période, auteur de l\'export', () {
      final f = relire(export)['Résumé'];
      final contenu = List.generate(20, (l) => '${texte(f, 0, l)} | ${texte(f, 1, l)}').join('\n');

      expect(contenu, contains('Agence | Douala'));
      expect(contenu, contains('Période | du 01/12/2026 au 04/12/2026'));
      expect(contenu, contains('Filtres appliqués | Aucun filtre'));
      expect(contenu, contains('Généré par | Raoul F.'));
      expect(contenu, contains('Généré le | 04/12/2026 16:30'));
    });

    test('totaux et détail par catégorie', () {
      final f = relire(export)['Résumé'];
      final lignes = List.generate(30, (l) => (texte(f, 0, l) ?? '', valeur(f, 1, l)));

      double montantDe(String libelle) {
        final v = lignes.firstWhere((e) => e.$1 == libelle, orElse: () => fail('Ligne « $libelle » introuvable')).$2;
        // Un .xlsx ne distingue pas 10000.0 de 10000 : à la relecture un
        // montant entier revient en IntCellValue. Ce qui compte est que la
        // cellule soit numérique.
        if (v is DoubleCellValue) return v.value;
        if (v is IntCellValue) return v.value.toDouble();
        fail('Ligne « $libelle » : cellule non numérique (${v.runtimeType})');
      }

      expect(montantDe('Total des recettes'), 17000);
      expect(montantDe('Total des dépenses'), 2500);
      expect(montantDe('Solde (recettes − dépenses)'), 14500);
      expect(montantDe('livraison'), 10000);
      expect(montantDe('stockage'), 7000);
      expect(montantDe('carburant'), 2500);
    });

    test('une anomalie de type est signalée dans le résumé', () {
      final avecAnomalie = CaisseExport.depuis(transactions: [
        tx('a', DateTime(2026, 12, 1), 'recette', 100, cr: 'x'),
        tx('b', DateTime(2026, 12, 1), 'virement', 50),
      ]);
      final f = relire(avecAnomalie)['Résumé'];
      final contenu = List.generate(25, (l) => texte(f, 0, l) ?? '').join('\n');

      expect(contenu, contains('type inconnu'));
    });
  });

  test('un export sans aucune opération produit quand même un fichier valide', () {
    final vide = CaisseExport.depuis(transactions: const []);
    final xl = relire(vide);

    expect(xl.tables.keys.toSet(), {'Résumé', 'Opérations', 'Par jour'});
    expect(nombre(xl['Opérations'], 6, 1), 0, reason: 'la ligne de total est à zéro');
  });
}
