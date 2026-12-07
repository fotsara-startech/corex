import 'package:corex_shared/utils/caisse_export.dart';
import 'package:excel/excel.dart';

/// Informations d'en-tête de l'export (qui, quoi, quand).
class InfosExportCaisse {
  final String agence;

  /// Ex. « du 01/12/2026 au 04/12/2026 » ou « Toutes les dates ».
  final String periode;

  /// Ex. « Recettes uniquement, catégorie livraison » ou « Aucun filtre ».
  final String filtres;

  final DateTime genereLe;
  final String genereePar;

  const InfosExportCaisse({
    required this.agence,
    required this.periode,
    required this.filtres,
    required this.genereLe,
    required this.genereePar,
  });
}

/// Écrit l'export de la caisse dans un classeur Excel à trois feuilles :
///
/// - **Résumé** : totaux, nombre d'opérations, détail par catégorie ;
/// - **Opérations** : une ligne par opération, avec solde cumulé ;
/// - **Par jour** : recettes, dépenses et solde de chaque journée, pour
///   rapprocher la caisse jour par jour d'un cahier ou d'un relevé.
///
/// Les dates, heures et montants sont de **vraies** cellules typées (pas du
/// texte) : le fichier se trie, se filtre et se somme directement.
///
/// Renvoie les octets du fichier `.xlsx`, ou `null` si l'encodage échoue.
List<int>? construireClasseurCaisse({
  required CaisseExport export,
  required InfosExportCaisse infos,
}) {
  final excel = Excel.createExcel();

  _feuilleResume(excel['Résumé'], export.resume, infos);
  _feuilleOperations(excel['Opérations'], export);
  _feuilleJours(excel['Par jour'], export);

  // La feuille créée par défaut n'est plus utile.
  excel.delete('Sheet1');
  excel.setDefaultSheet('Résumé');

  return excel.encode();
}

// ---------------------------------------------------------------------------
// Styles
// ---------------------------------------------------------------------------

final _vertCorex = ExcelColor.fromHexString('#2E7D32');
final _grisClair = ExcelColor.fromHexString('#EEEEEE');

const _formatMontant = NumFormat.standard_3; // #,##0
final _formatDate = NumFormat.custom(formatCode: 'dd/mm/yyyy');
final _formatHeure = NumFormat.custom(formatCode: 'hh:mm');

CellStyle get _styleEntete => CellStyle(
      bold: true,
      fontColorHex: ExcelColor.white,
      backgroundColorHex: _vertCorex,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

CellStyle get _styleTitre => CellStyle(bold: true, fontSize: 14, fontColorHex: _vertCorex);

CellStyle get _styleSection => CellStyle(bold: true, backgroundColorHex: _grisClair);

CellStyle get _styleTotal => CellStyle(
      bold: true,
      backgroundColorHex: _grisClair,
      numberFormat: _formatMontant,
    );

CellStyle get _styleTotalTexte => CellStyle(bold: true, backgroundColorHex: _grisClair);

CellStyle get _styleMontant => CellStyle(numberFormat: _formatMontant);

CellStyle get _styleDate => CellStyle(numberFormat: _formatDate, horizontalAlign: HorizontalAlign.Left);

CellStyle get _styleHeure => CellStyle(numberFormat: _formatHeure, horizontalAlign: HorizontalAlign.Left);

void _ecrire(Sheet feuille, int colonne, int ligne, CellValue? valeur, {CellStyle? style}) {
  feuille.updateCell(
    CellIndex.indexByColumnRow(columnIndex: colonne, rowIndex: ligne),
    valeur,
    cellStyle: style,
  );
}

void _entete(Sheet feuille, List<String> colonnes) {
  for (var c = 0; c < colonnes.length; c++) {
    _ecrire(feuille, c, 0, TextCellValue(colonnes[c]), style: _styleEntete);
  }
}

String _dateFr(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

// ---------------------------------------------------------------------------
// Feuille « Résumé »
// ---------------------------------------------------------------------------

void _feuilleResume(Sheet f, ResumeCaisse r, InfosExportCaisse infos) {
  f.setColumnWidth(0, 34);
  f.setColumnWidth(1, 20);
  f.setColumnWidth(2, 20);

  var l = 0;
  _ecrire(f, 0, l++, TextCellValue('COREX — Export de la caisse'), style: _styleTitre);
  l++;

  void info(String libelle, String valeur) {
    _ecrire(f, 0, l, TextCellValue(libelle), style: CellStyle(bold: true));
    _ecrire(f, 1, l, TextCellValue(valeur));
    l++;
  }

  info('Agence', infos.agence);
  info('Période', infos.periode);
  info('Filtres appliqués', infos.filtres);
  info('Généré le', _dateFr(infos.genereLe));
  info('Généré par', infos.genereePar);
  l++;

  _ecrire(f, 0, l, TextCellValue('Totaux de la sélection'), style: _styleSection);
  _ecrire(f, 1, l, TextCellValue('FCFA'), style: _styleSection);
  _ecrire(f, 2, l++, TextCellValue('Opérations'), style: _styleSection);

  void total(String libelle, double montant, int? nombre) {
    _ecrire(f, 0, l, TextCellValue(libelle));
    _ecrire(f, 1, l, DoubleCellValue(montant), style: _styleMontant);
    if (nombre != null) _ecrire(f, 2, l, IntCellValue(nombre));
    l++;
  }

  total('Total des recettes', r.totalRecettes, r.nombreRecettes);
  total('Total des dépenses', r.totalDepenses, r.nombreDepenses);
  _ecrire(f, 0, l, TextCellValue('Solde (recettes − dépenses)'), style: _styleTotalTexte);
  _ecrire(f, 1, l, DoubleCellValue(r.solde), style: _styleTotal);
  _ecrire(f, 2, l++, IntCellValue(r.nombreOperations), style: _styleTotalTexte);

  if (r.nombreAutres > 0) {
    // Anomalie de données : on l'affiche plutôt que de la masquer, sans quoi
    // le nombre d'opérations ne correspondrait plus à recettes + dépenses.
    _ecrire(f, 0, l, TextCellValue('⚠ Opérations de type inconnu (montant non compté)'));
    _ecrire(f, 2, l++, IntCellValue(r.nombreAutres));
  }
  l++;

  void tableauCategories(String titre, List<LigneCategorie> lignes) {
    _ecrire(f, 0, l, TextCellValue(titre), style: _styleSection);
    _ecrire(f, 1, l, TextCellValue('FCFA'), style: _styleSection);
    _ecrire(f, 2, l++, TextCellValue('Opérations'), style: _styleSection);

    if (lignes.isEmpty) {
      _ecrire(f, 0, l++, TextCellValue('(aucune)'));
    }
    for (final c in lignes) {
      _ecrire(f, 0, l, TextCellValue(c.categorie));
      _ecrire(f, 1, l, DoubleCellValue(c.total), style: _styleMontant);
      _ecrire(f, 2, l++, IntCellValue(c.nombre));
    }
    l++;
  }

  tableauCategories('Recettes par catégorie', r.categoriesRecettes);
  tableauCategories('Dépenses par catégorie', r.categoriesDepenses);
}

// ---------------------------------------------------------------------------
// Feuille « Opérations »
// ---------------------------------------------------------------------------

void _feuilleOperations(Sheet f, CaisseExport e) {
  const colonnes = [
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
  ];
  _entete(f, colonnes);

  const largeurs = [12.0, 8.0, 10.0, 22.0, 46.0, 20.0, 16.0, 16.0, 20.0, 24.0, 28.0];
  for (var c = 0; c < largeurs.length; c++) {
    f.setColumnWidth(c, largeurs[c]);
  }

  var ligne = 1;
  for (final o in e.operations) {
    final t = o.transaction;
    _ecrire(f, 0, ligne, DateCellValue(year: t.date.year, month: t.date.month, day: t.date.day), style: _styleDate);
    _ecrire(f, 1, ligne, TimeCellValue(hour: t.date.hour, minute: t.date.minute, second: t.date.second), style: _styleHeure);
    _ecrire(f, 2, ligne, TextCellValue(o.typeLibelle));
    _ecrire(f, 3, ligne, TextCellValue(o.categorie));
    _ecrire(f, 4, ligne, TextCellValue(t.description));
    _ecrire(f, 5, ligne, TextCellValue(t.reference ?? ''));
    // Cellule vide plutôt que 0 : une colonne « Dépense » pleine de zéros pour
    // les recettes gênerait le filtrage et la lecture.
    if (o.estRecette) _ecrire(f, 6, ligne, DoubleCellValue(o.recette), style: _styleMontant);
    if (o.estDepense) _ecrire(f, 7, ligne, DoubleCellValue(o.depense), style: _styleMontant);
    _ecrire(f, 8, ligne, DoubleCellValue(o.soldeCumule), style: _styleMontant);
    _ecrire(f, 9, ligne, TextCellValue(o.auteur));
    _ecrire(f, 10, ligne, TextCellValue(t.id));
    ligne++;
  }

  // Ligne de total
  _ecrire(f, 0, ligne, TextCellValue('TOTAL'), style: _styleTotalTexte);
  for (var c = 1; c <= 10; c++) {
    _ecrire(f, c, ligne, null, style: _styleTotalTexte);
  }
  _ecrire(f, 6, ligne, DoubleCellValue(e.resume.totalRecettes), style: _styleTotal);
  _ecrire(f, 7, ligne, DoubleCellValue(e.resume.totalDepenses), style: _styleTotal);
  _ecrire(f, 8, ligne, DoubleCellValue(e.resume.solde), style: _styleTotal);
}

// ---------------------------------------------------------------------------
// Feuille « Par jour »
// ---------------------------------------------------------------------------

void _feuilleJours(Sheet f, CaisseExport e) {
  _entete(f, const ['Date', 'Recettes (FCFA)', 'Dépenses (FCFA)', 'Solde du jour (FCFA)', 'Opérations']);
  const largeurs = [14.0, 18.0, 18.0, 22.0, 12.0];
  for (var c = 0; c < largeurs.length; c++) {
    f.setColumnWidth(c, largeurs[c]);
  }

  var ligne = 1;
  for (final j in e.jours) {
    _ecrire(f, 0, ligne, DateCellValue(year: j.jour.year, month: j.jour.month, day: j.jour.day), style: _styleDate);
    _ecrire(f, 1, ligne, DoubleCellValue(j.recettes), style: _styleMontant);
    _ecrire(f, 2, ligne, DoubleCellValue(j.depenses), style: _styleMontant);
    _ecrire(f, 3, ligne, DoubleCellValue(j.solde), style: _styleMontant);
    _ecrire(f, 4, ligne, IntCellValue(j.nombre));
    ligne++;
  }

  _ecrire(f, 0, ligne, TextCellValue('TOTAL'), style: _styleTotalTexte);
  _ecrire(f, 1, ligne, DoubleCellValue(e.resume.totalRecettes), style: _styleTotal);
  _ecrire(f, 2, ligne, DoubleCellValue(e.resume.totalDepenses), style: _styleTotal);
  _ecrire(f, 3, ligne, DoubleCellValue(e.resume.solde), style: _styleTotal);
  _ecrire(f, 4, ligne, IntCellValue(e.resume.nombreOperations), style: _styleTotalTexte);
}
