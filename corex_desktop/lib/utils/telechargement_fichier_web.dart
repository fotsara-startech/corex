import 'dart:html' as html;

/// Web : déclenche le téléchargement du fichier par le navigateur.
///
/// Reprend exactement ce que faisaient les écrans d'export avant d'être
/// regroupés ici : un Blob, une URL d'objet, un lien cliqué puis révoqué.
void telechargerFichier(List<int> bytes, String nomFichier, String typeMime) {
  final blob = html.Blob([bytes], typeMime);
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..setAttribute('download', nomFichier)
    ..click();
  html.Url.revokeObjectUrl(url);
}
