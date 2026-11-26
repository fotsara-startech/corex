import '../models/colis_model.dart';
import '../models/course_model.dart';
import '../models/transaction_model.dart';

/// Bornes de dates pour une période nommée, utilisées de façon identique
/// partout où une période est sélectionnée (caisse, dashboard PDG, ...)
/// pour garantir que "cette semaine" ou "ce mois" désigne toujours le
/// même intervalle d'un écran à l'autre.
class PeriodeDates {
  final DateTime debut;
  final DateTime fin;
  const PeriodeDates(this.debut, this.fin);
}

/// periode: 'today', 'week', 'month', 'year'
PeriodeDates periodeDateRange(String periode) {
  final now = DateTime.now();
  DateTime debut, fin;

  switch (periode) {
    case 'week':
      final weekStart = now.subtract(Duration(days: now.weekday - 1));
      debut = DateTime(weekStart.year, weekStart.month, weekStart.day);
      fin = DateTime(now.year, now.month, now.day, 23, 59, 59);
      break;
    case 'month':
      debut = DateTime(now.year, now.month, 1);
      fin = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
      break;
    case 'year':
      debut = DateTime(now.year, 1, 1);
      fin = DateTime(now.year, 12, 31, 23, 59, 59);
      break;
    case 'today':
    default:
      debut = DateTime(now.year, now.month, now.day);
      fin = DateTime(now.year, now.month, now.day, 23, 59, 59);
  }

  return PeriodeDates(debut, fin);
}

/// Calcule la marge brute d'exploitation COREX sur une période, c'est-à-dire
/// ce que COREX gagne concrètement (par opposition au chiffre d'affaires /
/// recettes, qui inclut de l'argent de passage n'appartenant pas à COREX).
/// Calculée à partir des données sources (colis, courses, factures de
/// stockage) plutôt que du grand livre des transactions, pour ne jamais
/// dépendre de la façon dont chaque opération a été encaissée :
/// - Colis : la marge portée par le colis lui-même ([ColisModel.margeCorex]),
///   qui exclut le fraisCollecte des modes COD (argent du vendeur, simplement
///   de passage dans la caisse COREX) et déduit au contraire les frais
///   d'expédition en mode agence de transport (dépense réelle de COREX)
/// - Courses : la commission COREX déjà isolée sur chaque course
/// - Stockage : les factures de stockage payées (pas de coût variable tracé
///   pour ce service, donc la facture entière est de la marge)
double calculerMargeBrute({
  required List<ColisModel> colis,
  required List<CourseModel> courses,
  required List<TransactionModel> transactions,
  required DateTime debut,
  required DateTime fin,
}) {
  final margeColis = colis.where((c) {
    final d = c.datePaiement;
    return c.isPaye && d != null && !d.isBefore(debut) && !d.isAfter(fin);
  }).fold(0.0, (sum, c) => sum + c.margeCorex);

  final margeCourses = courses.where((c) {
    final d = c.datePaiement;
    return c.paye && d != null && !d.isBefore(debut) && !d.isAfter(fin);
  }).fold(0.0, (sum, c) => sum + c.commissionMontant);

  final margeStockage = transactions.where((t) {
    return t.type == 'recette' && t.categorieRecette == 'stockage' && !t.date.isBefore(debut) && !t.date.isAfter(fin);
  }).fold(0.0, (sum, t) => sum + t.montant);

  return margeColis + margeCourses + margeStockage;
}
