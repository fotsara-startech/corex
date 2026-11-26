/// Test de connexion reseau, sans aucune lecture Firestore.
///
/// L'implementation reelle depend de la plateforme : resolution DNS sur
/// desktop/mobile (dart:io), etat du navigateur sur le web.
export 'connectivity_probe_io.dart'
    if (dart.library.html) 'connectivity_probe_web.dart';
