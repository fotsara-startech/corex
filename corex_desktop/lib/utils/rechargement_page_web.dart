import 'dart:html' as html;

/// Web : recharge la page pour récupérer la dernière version de l'application.
///
/// Les fichiers sont servis avec `no-cache` : le navigateur les revalide et
/// ne retélécharge que ceux qui ont changé.
void rechargerLaPage() {
  html.window.location.reload();
}
