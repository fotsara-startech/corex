/// Téléchargement d'un fichier généré, côté navigateur.
///
/// `dart:html` ne peut pas être importé sur Android ou Windows : l'échec est
/// à la **compilation**, un garde `if (kIsWeb)` au moment de l'exécution ne
/// suffit donc pas. L'implémentation réelle est choisie par import
/// conditionnel, comme le fait déjà `desktop_init.dart`.
///
/// Sur les plateformes non web, l'appel lève : les écrans conservent leur
/// branche `else` (écriture dans un fichier puis partage), qui est la bonne
/// façon de faire hors navigateur.
export 'telechargement_fichier_io.dart'
    if (dart.library.html) 'telechargement_fichier_web.dart';
