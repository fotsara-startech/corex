import 'package:flutter/material.dart';

/// Environnement dans lequel l'application a été compilée.
enum CorexEnv { production, test }

/// Choix de l'environnement : base de production ou base de test.
///
/// Il se fixe **à la compilation** :
///
///     flutter run -d windows --dart-define=COREX_ENV=test
///     flutter build web --release --dart-define=COREX_ENV=test
///
/// Sans cette option, l'application est en **production**, comme avant : les
/// commandes de build existantes ne changent pas.
///
/// Toute valeur autre que `production` ou `test` (une faute de frappe comme
/// `tset`) est REFUSÉE au démarrage plutôt que ramenée à la production : un
/// build destiné aux tests qui se connecterait en silence aux vraies données
/// est exactement l'accident que ce mécanisme doit empêcher.
class AppEnvironment {
  AppEnvironment._();

  /// Identifiant du projet Firebase de production.
  static const String projetProduction = 'corex-a1c1e';

  static const String _brut = String.fromEnvironment('COREX_ENV', defaultValue: 'production');

  /// Autorise l'envoi de vrais e-mails depuis un build de test.
  /// Par défaut, il est bloqué : une base de test peut contenir de vraies
  /// adresses, et le compte d'envoi est celui de la production.
  static const bool emailsReelsEnTest = bool.fromEnvironment('COREX_EMAILS_REELS', defaultValue: false);

  /// Interprète la valeur de `COREX_ENV`. Lève une [ArgumentError] si elle est
  /// inconnue.
  static CorexEnv depuisTexte(String brut) {
    switch (brut.trim().toLowerCase()) {
      case 'production':
      case 'prod':
        return CorexEnv.production;
      case 'test':
        return CorexEnv.test;
      default:
        throw ArgumentError.value(
          brut,
          'COREX_ENV',
          'Environnement inconnu. Valeurs acceptées : production, test.',
        );
    }
  }

  static CorexEnv get courant => depuisTexte(_brut);

  static bool get estTest => courant == CorexEnv.test;
  static bool get estProduction => courant == CorexEnv.production;

  static String get libelle => libellePour(courant);

  static String libellePour(CorexEnv env) => env == CorexEnv.test ? 'TEST' : 'PRODUCTION';

  /// À appeler tout au début de `main()`. Fait échouer le démarrage, avec un
  /// message clair, si `COREX_ENV` est invalide, et journalise l'environnement
  /// actif pour qu'on ne puisse pas s'y tromper dans la console.
  static void verifier() {
    final env = courant;
    // ignore: avoid_print
    print('🌍 [COREX] Environnement : ${libellePour(env)}'
        '${env == CorexEnv.test ? ' (base de test, séparée de la production)' : ''}');
  }

  // ---------------------------------------------------------------------
  // Isolation du stockage local
  //
  // Un test et la production peuvent tourner sur le même poste. Sans
  // séparation ils partageraient les mêmes boîtes Hive et le même conteneur
  // GetStorage : un colis créé hors ligne dans un environnement serait
  // synchronisé vers la base de l'AUTRE, et une session de l'un serait lue
  // par l'autre.
  //
  // Pour la production, les valeurs sont IDENTIQUES à celles d'avant : les
  // données locales et les sessions déjà présentes restent lisibles.
  // ---------------------------------------------------------------------

  /// Nom du conteneur GetStorage. Pour la production, c'est le conteneur par
  /// défaut de GetStorage.
  static String conteneurStockagePour(CorexEnv env) => env == CorexEnv.test ? 'GetStorage_test' : 'GetStorage';

  static String get conteneurStockage => conteneurStockagePour(courant);

  /// Sous-dossier Hive. `null` en production sur poste et mobile (dossier par
  /// défaut, comme avant) ; `corex_web` en production sur le web.
  static String? sousDossierHivePour(CorexEnv env, {required bool web}) {
    if (env == CorexEnv.test) return web ? 'corex_web_test' : 'corex_test';
    return web ? 'corex_web' : null;
  }

  static String? sousDossierHive({required bool web}) => sousDossierHivePour(courant, web: web);

  // ---------------------------------------------------------------------
  // Signalisation visuelle
  // ---------------------------------------------------------------------

  /// Bandeau « TEST » dans le coin de l'écran, uniquement en environnement de
  /// test. À passer au paramètre `builder` de `MaterialApp`. Rend [child]
  /// inchangé en production.
  static Widget avecBandeau(Widget? child) {
    final contenu = child ?? const SizedBox.shrink();
    if (!estTest) return contenu;

    return Banner(
      message: 'TEST',
      location: BannerLocation.topEnd,
      color: Colors.deepOrange,
      textDirection: TextDirection.ltr,
      layoutDirection: TextDirection.ltr,
      child: contenu,
    );
  }
}
