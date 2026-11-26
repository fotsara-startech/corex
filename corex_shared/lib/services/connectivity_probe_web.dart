import 'dart:html' as html;

/// Web : le navigateur expose deja l'etat de la connexion. Inutile de
/// payer une requete Firestore pour le savoir.
Future<bool> probeNetwork() async => html.window.navigator.onLine ?? true;
