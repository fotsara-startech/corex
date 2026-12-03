import 'package:corex_shared/utils/cache_ttl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime horloge;
  late CacheTtl<String?> cache;
  late int lectures;

  Future<String?> chargeur(String valeur) async {
    lectures++;
    return valeur;
  }

  setUp(() {
    horloge = DateTime(2026, 12, 3, 10);
    lectures = 0;
    cache = CacheTtl<String?>(ttl: const Duration(minutes: 10), maintenant: () => horloge);
  });

  group('Durée de vie', () {
    test('une valeur fraîche est servie sans nouvelle lecture', () async {
      expect(await cache.obtenir('u1', () => chargeur('Alice')), 'Alice');
      expect(await cache.obtenir('u1', () => chargeur('Autre')), 'Alice');
      expect(lectures, 1);
    });

    test('une valeur périmée est relue', () async {
      await cache.obtenir('u1', () => chargeur('Alice'));

      horloge = horloge.add(const Duration(minutes: 10, seconds: 1));
      expect(await cache.obtenir('u1', () => chargeur('Alice v2')), 'Alice v2');
      expect(lectures, 2);
    });

    test('juste avant l\'échéance, la valeur est encore servie', () async {
      await cache.obtenir('u1', () => chargeur('Alice'));

      horloge = horloge.add(const Duration(minutes: 9, seconds: 59));
      await cache.obtenir('u1', () => chargeur('Alice v2'));
      expect(lectures, 1);
    });

    test('chaque clé a son propre cycle', () async {
      await cache.obtenir('u1', () => chargeur('Alice'));
      await cache.obtenir('u2', () => chargeur('Bob'));
      expect(lectures, 2);
      expect(cache.taille, 2);
    });
  });

  group('Partage des lectures en cours', () {
    test('50 demandes simultanées de la même clé = une seule lecture', () async {
      // Le scénario d'une liste de 50 lignes qui demandent toutes le même
      // commercial au moment de se construire.
      final resultats = await Future.wait(
        List.generate(50, (_) => cache.obtenir('u1', () => chargeur('Alice'))),
      );

      expect(lectures, 1);
      expect(resultats.every((r) => r == 'Alice'), isTrue);
    });

    test('des clés différentes ne se partagent pas la lecture', () async {
      await Future.wait([
        cache.obtenir('u1', () => chargeur('Alice')),
        cache.obtenir('u2', () => chargeur('Bob')),
      ]);
      expect(lectures, 2);
    });
  });

  group('Erreurs', () {
    test('un échec n\'est pas mis en cache : la lecture suivante réessaie', () async {
      var tentative = 0;
      Future<String?> capricieux() async {
        tentative++;
        if (tentative == 1) throw Exception('réseau coupé');
        return 'Alice';
      }

      await expectLater(cache.obtenir('u1', capricieux), throwsException);
      expect(cache.contient('u1'), isFalse);

      expect(await cache.obtenir('u1', capricieux), 'Alice');
      expect(tentative, 2);
    });

    test('tous les appelants d\'une lecture en cours reçoivent l\'erreur', () async {
      Future<String?> echec() async => throw Exception('refusé');

      final a = cache.obtenir('u1', echec);
      final b = cache.obtenir('u1', echec);

      await expectLater(a, throwsException);
      await expectLater(b, throwsException);
    });
  });

  group('Invalidation', () {
    test('invalider une clé force la relecture de celle-là seulement', () async {
      await cache.obtenir('u1', () => chargeur('Alice'));
      await cache.obtenir('u2', () => chargeur('Bob'));

      cache.invalider('u1');

      await cache.obtenir('u1', () => chargeur('Alice v2'));
      await cache.obtenir('u2', () => chargeur('Bob v2'));
      expect(lectures, 3, reason: 'u1 relue, u2 toujours servie du cache');
    });

    test('invalider sans clé vide tout le cache', () async {
      await cache.obtenir('u1', () => chargeur('Alice'));
      await cache.obtenir('u2', () => chargeur('Bob'));

      cache.invalider();

      expect(cache.taille, 0);
      expect(cache.contient('u1'), isFalse);
    });

    test('force=true ignore une valeur pourtant fraîche', () async {
      await cache.obtenir('u1', () => chargeur('Alice'));
      expect(await cache.obtenir('u1', () => chargeur('Alice v2'), force: true), 'Alice v2');
      expect(lectures, 2);
    });
  });

  group('Lecture sans requête (initialData)', () {
    test('lire() renvoie la valeur fraîche, null sinon', () async {
      expect(cache.lire('u1'), isNull);

      await cache.obtenir('u1', () => chargeur('Alice'));
      expect(cache.lire('u1'), 'Alice');

      horloge = horloge.add(const Duration(minutes: 11));
      expect(cache.lire('u1'), isNull, reason: 'périmée : on ne la ressert pas');
    });

    test('contient() distingue « absent » d\'une valeur null légitime', () async {
      // Un compte supprimé : la lecture a bien eu lieu, elle a répondu « rien ».
      // Sans cette distinction on relirait indéfiniment un compte inexistant.
      expect(cache.contient('fantome'), isFalse);

      await cache.obtenir('fantome', () async => null);

      expect(cache.contient('fantome'), isTrue);
      expect(cache.lire('fantome'), isNull);

      await cache.obtenir('fantome', () => chargeur('ne doit pas être appelé'));
      expect(lectures, 0);
    });

    test('lire() ne déclenche jamais de lecture', () {
      cache.lire('u1');
      cache.lire('u2');
      expect(lectures, 0);
    });
  });
}
