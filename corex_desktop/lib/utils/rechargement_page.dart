/// Rechargement de la page, côté navigateur.
///
/// Même principe que `telechargement_fichier.dart` : `dart:html` ne compile
/// pas sur Android ou Windows, l'implémentation est donc choisie par import
/// conditionnel.
export 'rechargement_page_io.dart'
    if (dart.library.html) 'rechargement_page_web.dart';
