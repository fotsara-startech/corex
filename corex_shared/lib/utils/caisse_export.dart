import '../models/transaction_model.dart';

/// Libellé utilisé quand une opération n'a pas de catégorie.
const String categorieNonRenseignee = 'Non catégorisé';

/// Une opération de caisse prête à être exportée, avec son solde cumulé.
class OperationCaisse {
  final TransactionModel transaction;

  /// Nom de la personne qui a saisi l'opération.
  final String auteur;

  /// Montant encaissé (0 pour une dépense).
  final double recette;

  /// Montant dépensé (0 pour une recette).
  final double depense;

  /// Solde de la sélection exportée après cette opération (recettes moins
  /// dépenses depuis la première ligne). Ce n'est PAS le solde de la caisse :
  /// la sélection peut ne commencer qu'à une certaine date.
  final double soldeCumule;

  const OperationCaisse({
    required this.transaction,
    required this.auteur,
    required this.recette,
    required this.depense,
    required this.soldeCumule,
  });

  bool get estRecette => transaction.type == 'recette';
  bool get estDepense => transaction.type == 'depense';

  String get typeLibelle {
    if (estRecette) return 'Recette';
    if (estDepense) return 'Dépense';
    return transaction.type;
  }

  String get categorie {
    final brute = estRecette ? transaction.categorieRecette : transaction.categorieDepense;
    return (brute == null || brute.trim().isEmpty) ? categorieNonRenseignee : brute;
  }
}

/// Totaux d'une journée.
class JourCaisse {
  /// Minuit du jour concerné.
  final DateTime jour;
  final double recettes;
  final double depenses;
  final int nombre;

  const JourCaisse({
    required this.jour,
    required this.recettes,
    required this.depenses,
    required this.nombre,
  });

  double get solde => recettes - depenses;
}

/// Total d'une catégorie.
class LigneCategorie {
  final String categorie;
  final int nombre;
  final double total;

  const LigneCategorie({required this.categorie, required this.nombre, required this.total});
}

/// Synthèse de la sélection exportée.
class ResumeCaisse {
  final double totalRecettes;
  final double totalDepenses;
  final int nombreOperations;
  final int nombreRecettes;
  final int nombreDepenses;

  /// Opérations dont le type n'est ni « recette » ni « depense ». Normalement
  /// zéro ; non nul, c'est une anomalie de données que le fichier doit rendre
  /// visible plutôt que de la cacher.
  final int nombreAutres;

  final List<LigneCategorie> categoriesRecettes;
  final List<LigneCategorie> categoriesDepenses;

  const ResumeCaisse({
    required this.totalRecettes,
    required this.totalDepenses,
    required this.nombreOperations,
    required this.nombreRecettes,
    required this.nombreDepenses,
    required this.nombreAutres,
    required this.categoriesRecettes,
    required this.categoriesDepenses,
  });

  double get solde => totalRecettes - totalDepenses;
}

/// Données d'un export de la caisse : opérations, totaux par jour, synthèse.
///
/// Logique pure, sans lecture Firestore ni écriture de fichier : elle ne fait
/// que mettre en forme une liste de transactions déjà chargée. Les totaux
/// suivent exactement les définitions de l'écran Historique (recette =
/// type « recette », dépense = type « depense »), pour que le fichier et
/// l'écran affichent les mêmes chiffres.
class CaisseExport {
  final List<OperationCaisse> operations;
  final List<JourCaisse> jours;
  final ResumeCaisse resume;

  const CaisseExport._({required this.operations, required this.jours, required this.resume});

  /// Construit l'export à partir des transactions **déjà filtrées**.
  ///
  /// [auteurs] associe un identifiant d'utilisateur à son nom ; un
  /// identifiant inconnu est affiché tel quel plutôt que perdu.
  factory CaisseExport.depuis({
    required List<TransactionModel> transactions,
    Map<String, String> auteurs = const {},
  }) {
    // Ordre chronologique, avec l'identifiant pour départager deux opérations
    // au même instant : sans cela l'ordre (donc le solde cumulé) pourrait
    // changer d'un export à l'autre.
    final triees = [...transactions]..sort((a, b) {
        final parDate = a.date.compareTo(b.date);
        return parDate != 0 ? parDate : a.id.compareTo(b.id);
      });

    final operations = <OperationCaisse>[];
    var cumul = 0.0;
    var totalRecettes = 0.0;
    var totalDepenses = 0.0;
    var nbRecettes = 0, nbDepenses = 0, nbAutres = 0;

    final parJour = <DateTime, _CumulJour>{};
    final catRecettes = <String, _CumulCategorie>{};
    final catDepenses = <String, _CumulCategorie>{};

    for (final t in triees) {
      final estRecette = t.type == 'recette';
      final estDepense = t.type == 'depense';
      final recette = estRecette ? t.montant : 0.0;
      final depense = estDepense ? t.montant : 0.0;

      cumul += recette - depense;
      totalRecettes += recette;
      totalDepenses += depense;

      final operation = OperationCaisse(
        transaction: t,
        auteur: auteurs[t.userId] ?? (t.userId.isEmpty ? '' : t.userId),
        recette: recette,
        depense: depense,
        soldeCumule: cumul,
      );
      operations.add(operation);

      if (estRecette) {
        nbRecettes++;
        catRecettes.putIfAbsent(operation.categorie, _CumulCategorie.new).ajouter(t.montant);
      } else if (estDepense) {
        nbDepenses++;
        catDepenses.putIfAbsent(operation.categorie, _CumulCategorie.new).ajouter(t.montant);
      } else {
        nbAutres++;
      }

      final jour = DateTime(t.date.year, t.date.month, t.date.day);
      parJour.putIfAbsent(jour, _CumulJour.new).ajouter(recette, depense);
    }

    final jours = parJour.entries
        .map((e) => JourCaisse(
              jour: e.key,
              recettes: e.value.recettes,
              depenses: e.value.depenses,
              nombre: e.value.nombre,
            ))
        .toList()
      ..sort((a, b) => a.jour.compareTo(b.jour));

    return CaisseExport._(
      operations: operations,
      jours: jours,
      resume: ResumeCaisse(
        totalRecettes: totalRecettes,
        totalDepenses: totalDepenses,
        nombreOperations: operations.length,
        nombreRecettes: nbRecettes,
        nombreDepenses: nbDepenses,
        nombreAutres: nbAutres,
        categoriesRecettes: _lignes(catRecettes),
        categoriesDepenses: _lignes(catDepenses),
      ),
    );
  }

  /// Catégories triées du plus gros total au plus petit, puis par nom.
  static List<LigneCategorie> _lignes(Map<String, _CumulCategorie> cumuls) {
    final lignes = cumuls.entries
        .map((e) => LigneCategorie(categorie: e.key, nombre: e.value.nombre, total: e.value.total))
        .toList()
      ..sort((a, b) {
        final parTotal = b.total.compareTo(a.total);
        return parTotal != 0 ? parTotal : a.categorie.compareTo(b.categorie);
      });
    return lignes;
  }
}

class _CumulJour {
  double recettes = 0;
  double depenses = 0;
  int nombre = 0;

  void ajouter(double recette, double depense) {
    recettes += recette;
    depenses += depense;
    nombre++;
  }
}

class _CumulCategorie {
  double total = 0;
  int nombre = 0;

  void ajouter(double montant) {
    total += montant;
    nombre++;
  }
}
