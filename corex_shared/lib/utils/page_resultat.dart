import 'package:cloud_firestore/cloud_firestore.dart';

/// Taille d'une page dans les listes paginees (colis, clients...).
///
/// 50 lignes : assez pour remplir un ecran et defiler un moment, assez peu pour
/// qu'ouvrir une liste ne coute que ~50 lectures Firestore au lieu du total.
const int taillePageListe = 50;

/// Une page de resultats Firestore, avec de quoi demander la suivante.
class PageResultat<T> {
  /// Elements de la page, dans l'ordre de la requete.
  final List<T> elements;

  /// Dernier document lu : a repasser tel quel pour obtenir la page suivante
  /// (`startAfterDocument`). Evite les doublons ou trous quand plusieurs
  /// documents ont la meme valeur de tri. `null` si la page est vide.
  final DocumentSnapshot? curseur;

  /// Vrai s'il existe au moins un element apres cette page.
  final bool aPlus;

  const PageResultat({
    required this.elements,
    required this.curseur,
    required this.aPlus,
  });

  static PageResultat<T> vide<T>() => PageResultat<T>(elements: const [], curseur: null, aPlus: false);
}

/// Execute [requete] pour une page de [taille] elements.
///
/// Lit `taille + 1` documents : le document en trop sert uniquement a savoir
/// s'il y a une page suivante, sans requete supplementaire (qui couterait une
/// lecture, meme sans resultat). Il n'est pas renvoye.
Future<PageResultat<T>> lirePage<T>({
  required Query requete,
  required T Function(DocumentSnapshot doc) depuisDoc,
  DocumentSnapshot? apres,
  int taille = taillePageListe,
}) async {
  var q = requete;
  if (apres != null) q = q.startAfterDocument(apres);

  final snapshot = await q.limit(taille + 1).get();
  final docs = snapshot.docs;
  final aPlus = docs.length > taille;
  final page = aPlus ? docs.sublist(0, taille) : docs;

  return PageResultat<T>(
    elements: page.map(depuisDoc).toList(),
    curseur: page.isEmpty ? null : page.last,
    aPlus: aPlus,
  );
}
