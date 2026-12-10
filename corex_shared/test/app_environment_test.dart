import 'package:corex_shared/config/app_environment.dart';
import 'package:corex_shared/config/firebase_test_config.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';

FirebaseOptions options(String projet, {String cle = 'AIzaFakeKey123'}) {
  return FirebaseOptions(
    apiKey: cle,
    appId: '1:123:web:abc',
    messagingSenderId: '123',
    projectId: projet,
    storageBucket: '$projet.firebasestorage.app',
  );
}

void main() {
  group('Lecture de COREX_ENV', () {
    test('production et prod désignent la production', () {
      expect(AppEnvironment.depuisTexte('production'), CorexEnv.production);
      expect(AppEnvironment.depuisTexte('prod'), CorexEnv.production);
    });

    test('test désigne le test, sans tenir compte de la casse ni des espaces', () {
      expect(AppEnvironment.depuisTexte('test'), CorexEnv.test);
      expect(AppEnvironment.depuisTexte('TEST'), CorexEnv.test);
      expect(AppEnvironment.depuisTexte('  Test '), CorexEnv.test);
    });

    test('une valeur inconnue est REFUSÉE, jamais ramenée à la production', () {
      // Un build de test dont la valeur contient une faute de frappe ne doit
      // pas se connecter en silence aux vraies données.
      for (final faute in ['tset', 'staging', 'dev', '', 'testt', 'prodution']) {
        expect(() => AppEnvironment.depuisTexte(faute), throwsArgumentError, reason: '« $faute »');
      }
    });

    test('sans option de compilation, l\'environnement est la production', () {
      // Les commandes de build actuelles ne passent pas COREX_ENV : elles
      // doivent continuer à viser la production.
      expect(AppEnvironment.courant, CorexEnv.production);
      expect(AppEnvironment.estProduction, isTrue);
      expect(AppEnvironment.estTest, isFalse);
    });

    test('libellés', () {
      expect(AppEnvironment.libellePour(CorexEnv.test), 'TEST');
      expect(AppEnvironment.libellePour(CorexEnv.production), 'PRODUCTION');
    });
  });

  group('Isolation du stockage local', () {
    test('production : valeurs INCHANGÉES, pour garder sessions et données locales', () {
      // Si l'une de ces valeurs changeait, les sessions et les colis en
      // attente de synchronisation déjà présents sur les postes deviendraient
      // illisibles.
      expect(AppEnvironment.conteneurStockagePour(CorexEnv.production), 'GetStorage');
      expect(AppEnvironment.sousDossierHivePour(CorexEnv.production, web: false), isNull);
      expect(AppEnvironment.sousDossierHivePour(CorexEnv.production, web: true), 'corex_web');
    });

    test('test : tout est séparé de la production', () {
      expect(AppEnvironment.conteneurStockagePour(CorexEnv.test), isNot('GetStorage'));
      expect(AppEnvironment.sousDossierHivePour(CorexEnv.test, web: false), isNotNull);
      expect(AppEnvironment.sousDossierHivePour(CorexEnv.test, web: true), isNot('corex_web'));
    });

    test('aucune valeur de test ne coïncide avec une valeur de production', () {
      // Une seule coïncidence suffirait à mélanger les données des deux bases.
      final prod = {
        AppEnvironment.conteneurStockagePour(CorexEnv.production),
        AppEnvironment.sousDossierHivePour(CorexEnv.production, web: false),
        AppEnvironment.sousDossierHivePour(CorexEnv.production, web: true),
      };
      final test = {
        AppEnvironment.conteneurStockagePour(CorexEnv.test),
        AppEnvironment.sousDossierHivePour(CorexEnv.test, web: false),
        AppEnvironment.sousDossierHivePour(CorexEnv.test, web: true),
      };

      expect(prod.intersection(test), isEmpty);
    });
  });

  group('Choix des options Firebase', () {
    test('production : renvoie les options de production, sans toucher à celles de test', () {
      var testEvalue = false;
      final resultat = FirebaseEnvironment.resoudre(
        env: CorexEnv.production,
        production: () => options(AppEnvironment.projetProduction),
        test: () {
          testEvalue = true;
          return options('corex-test');
        },
      );

      expect(resultat.projectId, AppEnvironment.projetProduction);
      expect(testEvalue, isFalse);
    });

    test('test : renvoie les options de test, sans évaluer celles de production', () {
      var productionEvaluee = false;
      final resultat = FirebaseEnvironment.resoudre(
        env: CorexEnv.test,
        production: () {
          productionEvaluee = true;
          return options(AppEnvironment.projetProduction);
        },
        test: () => options('corex-test'),
      );

      expect(resultat.projectId, 'corex-test');
      expect(productionEvaluee, isFalse);
    });

    test('test non configuré : refus avec un message qui dit quoi faire', () {
      expect(
        () => FirebaseEnvironment.resoudre(
          env: CorexEnv.test,
          production: () => options(AppEnvironment.projetProduction),
          test: () => FirebaseOptionsTest.web,
        ),
        throwsA(predicate((e) => e is StateError && e.message.contains('firebase_test_config.dart') && e.message.contains('A_REMPLIR'))),
      );
    });

    test('test pointant sur le projet de PRODUCTION : refus catégorique', () {
      // Le scénario grave : coller par erreur les valeurs de production dans
      // le fichier de test. Le build de test écrirait alors dans la vraie base.
      expect(
        () => FirebaseEnvironment.resoudre(
          env: CorexEnv.test,
          production: () => options(AppEnvironment.projetProduction),
          test: () => options(AppEnvironment.projetProduction),
        ),
        throwsA(predicate((e) => e is StateError && e.message.contains('REFUS') && e.message.contains(AppEnvironment.projetProduction))),
      );
    });

    test('le fichier fourni est livré NON configuré, donc le test refuse de démarrer', () {
      // État attendu du dépôt avant que le projet de test soit créé : mieux
      // vaut un refus explicite qu'une connexion à un projet inexistant.
      expect(FirebaseOptionsTest.estConfigure(FirebaseOptionsTest.web), isFalse);
      expect(FirebaseOptionsTest.estConfigure(FirebaseOptionsTest.android), isFalse);
    });

    test('estConfigure détecte une valeur restée à A_REMPLIR, même isolée', () {
      expect(FirebaseOptionsTest.estConfigure(options('corex-test')), isTrue);
      expect(FirebaseOptionsTest.estConfigure(options('corex-test', cle: 'A_REMPLIR')), isFalse);
      expect(FirebaseOptionsTest.estConfigure(options('A_REMPLIR')), isFalse);
    });
  });
}
