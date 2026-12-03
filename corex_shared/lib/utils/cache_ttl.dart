/// Cache mémoire à durée de vie limitée, avec partage des lectures en cours.
///
/// Sert à ne pas relire dans Firestore une donnée qui vient de l'être : le nom
/// d'un utilisateur affiché sur chaque ligne d'une liste, la liste des agences
/// relue à chaque ouverture du tableau de bord...
///
/// Pourquoi un cache applicatif plutôt que `Source.cache` de Firestore :
/// - sur le web, le cache Firestore est en mémoire et se vide dès qu'aucun
///   écouteur n'est actif : `Source.cache` y renverrait presque toujours vide ;
/// - `Source.cache` ne permet aucun contrôle de fraîcheur : une donnée lue il y
///   a une semaine serait servie comme neuve.
/// Ici la durée de vie est explicite et on peut invalider à l'écriture.
///
/// **Partage des lectures en cours** : si 50 lignes demandent en même temps le
/// même identifiant, une seule requête part, les 49 autres attendent son
/// résultat. C'est ce qui évite la tempête de lectures quand une liste se
/// reconstruit.
///
/// Les erreurs ne sont jamais mises en cache : un échec réseau ne doit pas
/// empoisonner la donnée pour toute la durée de vie.
class CacheTtl<V> {
  final Duration ttl;

  /// Horloge, remplaçable en test.
  final DateTime Function() _maintenant;

  final Map<String, _Entree<V>> _entrees = {};
  final Map<String, Future<V>> _enCours = {};

  CacheTtl({required this.ttl, DateTime Function()? maintenant}) : _maintenant = maintenant ?? DateTime.now;

  bool _fraiche(_Entree<V> e) => _maintenant().difference(e.chargeeLe) < ttl;

  /// Vrai si [cle] est en cache et encore fraîche.
  bool contient(String cle) {
    final e = _entrees[cle];
    return e != null && _fraiche(e);
  }

  /// Valeur en cache **sans aucune lecture**, ou `null` si absente ou périmée.
  ///
  /// Utile pour `FutureBuilder.initialData` : la ligne affiche tout de suite
  /// ce qu'on sait déjà au lieu de clignoter. Pour une valeur `null` légitime
  /// (utilisateur supprimé), distinguer avec [contient].
  V? lire(String cle) {
    final e = _entrees[cle];
    if (e == null || !_fraiche(e)) return null;
    return e.valeur;
  }

  /// Renvoie la valeur en cache si elle est fraîche, sinon appelle [charger].
  ///
  /// [force] ignore le cache et recharge (l'ancienne valeur reste servie aux
  /// autres appelants tant que la nouvelle n'est pas arrivée).
  Future<V> obtenir(String cle, Future<V> Function() charger, {bool force = false}) {
    if (!force) {
      final e = _entrees[cle];
      if (e != null && _fraiche(e)) return Future.value(e.valeur);

      final enCours = _enCours[cle];
      if (enCours != null) return enCours;
    }

    final futur = charger().then((valeur) {
      _entrees[cle] = _Entree(valeur, _maintenant());
      return valeur;
    }).whenComplete(() {
      // Corps en bloc et non `=> _enCours.remove(cle)` : remove() renvoie la
      // valeur retirée, ici ce Future lui-même. whenComplete attend tout
      // Future renvoyé par son callback : il s'attendrait donc indéfiniment.
      _enCours.remove(cle);
    });

    _enCours[cle] = futur;
    return futur;
  }

  /// Oublie une entrée (ou tout le cache). À appeler après une écriture qui
  /// rend la valeur en cache fausse.
  void invalider([String? cle]) {
    if (cle == null) {
      _entrees.clear();
    } else {
      _entrees.remove(cle);
    }
  }

  /// Nombre d'entrées conservées (périmées comprises). Pour les tests.
  int get taille => _entrees.length;
}

class _Entree<V> {
  final V valeur;
  final DateTime chargeeLe;
  const _Entree(this.valeur, this.chargeeLe);
}
