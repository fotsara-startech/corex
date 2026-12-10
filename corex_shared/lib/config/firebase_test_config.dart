import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'app_environment.dart';

/// Configuration Firebase du projet de TEST.
///
/// À REMPLIR une fois le projet de test créé (voir GUIDE_BASE_DE_TEST.md) :
/// remplacer chaque `A_REMPLIR` par la valeur affichée dans la console
/// Firebase, section « Paramètres du projet » > « Vos applications ».
///
/// Ces valeurs identifient l'application auprès de Firebase, elles ne sont pas
/// des secrets : celles de la production sont déjà dans le dépôt. La
/// protection des données repose sur les règles Firestore, pas sur ces clés.
class FirebaseOptionsTest {
  FirebaseOptionsTest._();

  /// Valeur à remplacer. Tant qu'elle est présente, l'environnement de test
  /// refuse de démarrer.
  static const String marqueur = 'A_REMPLIR';

  /// Application « Web » du projet de test. Sert au web ET à Windows (la
  /// production procède de même : Windows réutilise la configuration web).
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: marqueur,
    appId: marqueur,
    messagingSenderId: marqueur,
    projectId: marqueur,
    authDomain: marqueur,
    storageBucket: marqueur,
  );

  /// Application « Android » du projet de test.
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: marqueur,
    appId: marqueur,
    messagingSenderId: marqueur,
    projectId: marqueur,
    storageBucket: marqueur,
  );

  /// Configuration correspondant à la plateforme courante.
  static FirebaseOptions courantes() {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.windows:
        return web;
      default:
        throw UnsupportedError(
          'Environnement de test non configuré pour ${defaultTargetPlatform.name}.',
        );
    }
  }

  /// Vrai si aucune valeur n'est restée à `A_REMPLIR`.
  static bool estConfigure(FirebaseOptions o) {
    final valeurs = [o.apiKey, o.appId, o.messagingSenderId, o.projectId, o.storageBucket ?? ''];
    return !valeurs.any((v) => v.contains(marqueur));
  }
}

/// Choisit les options Firebase selon l'environnement, avec deux garde-fous.
class FirebaseEnvironment {
  FirebaseEnvironment._();

  /// Options Firebase de l'environnement courant.
  ///
  /// [production] est un constructeur et non une valeur : en test, les options
  /// de production ne sont jamais évaluées.
  static FirebaseOptions options({required FirebaseOptions Function() production}) {
    return resoudre(
      env: AppEnvironment.courant,
      production: production,
      test: FirebaseOptionsTest.courantes,
    );
  }

  /// Cœur de la décision, séparé de l'environnement réel pour pouvoir être
  /// testé.
  ///
  /// En test, deux cas lèvent une [StateError] plutôt que de se connecter :
  /// - la configuration n'a pas été remplie ;
  /// - elle désigne le projet de PRODUCTION (valeurs de production collées
  ///   par erreur dans le fichier de test) : le seul accident vraiment grave.
  static FirebaseOptions resoudre({
    required CorexEnv env,
    required FirebaseOptions Function() production,
    required FirebaseOptions Function() test,
  }) {
    if (env == CorexEnv.production) return production();

    final options = test();

    if (!FirebaseOptionsTest.estConfigure(options)) {
      throw StateError(
        'L\'environnement de TEST n\'est pas configuré. Remplacez les valeurs '
        '"${FirebaseOptionsTest.marqueur}" dans '
        'corex_shared/lib/config/firebase_test_config.dart '
        '(voir GUIDE_BASE_DE_TEST.md).',
      );
    }

    if (options.projectId == AppEnvironment.projetProduction) {
      throw StateError(
        'REFUS : la configuration de TEST désigne le projet de PRODUCTION '
        '(${AppEnvironment.projetProduction}). Un build de test ne doit jamais '
        'se connecter aux vraies données. Vérifiez firebase_test_config.dart.',
      );
    }

    return options;
  }
}
