import 'package:get/get.dart';
import '../models/user_model.dart';
import '../utils/cache_ttl.dart';
import 'firebase_service.dart';

class UserService extends GetxService {
  // --- Caches d'affichage -------------------------------------------------
  //
  // Un nom d'utilisateur affiché sur chaque ligne d'une liste déclenchait une
  // lecture Firestore par ligne ET par reconstruction (donc à chaque lettre
  // tapée dans la recherche). Les variantes `...Cached` ci-dessous ne lisent
  // qu'une fois par durée de vie, et partagent la lecture entre les lignes.
  //
  // À n'utiliser que pour de l'AFFICHAGE. Pour une décision (droits, session,
  // compte actif), garder getUserById, qui relit toujours le serveur.
  final CacheTtl<UserModel?> _cacheParId = CacheTtl(ttl: const Duration(minutes: 10));
  final CacheTtl<List<UserModel>> _cacheListe = CacheTtl(ttl: const Duration(minutes: 5));

  static const String _cleListe = 'tous';

  /// Utilisateur par identifiant, depuis le cache s'il est frais.
  Future<UserModel?> getUserByIdCached(String userId) {
    return _cacheParId.obtenir(userId, () => getUserById(userId));
  }

  /// Nom complet déjà connu, sans aucune lecture. `null` si pas encore chargé.
  /// Pour `FutureBuilder.initialData`, afin que la ligne n'affiche pas un vide
  /// le temps d'une résolution déjà faite.
  String? nomEnCache(String userId) => _cacheParId.lire(userId)?.nomComplet;

  /// Tous les utilisateurs, depuis le cache s'il est frais (5 min).
  Future<List<UserModel>> getAllUsersCached() {
    return _cacheListe.obtenir(_cleListe, getAllUsers);
  }

  /// Oublie les données en cache (après une création de compte par exemple).
  void invaliderCache() {
    _cacheParId.invalider();
    _cacheListe.invalider();
  }

  void _invaliderUtilisateur(String userId) {
    _cacheParId.invalider(userId);
    _cacheListe.invalider();
  }

  Future<List<UserModel>> getAllUsers() async {
    print('📥 [USER_SERVICE] Récupération de tous les utilisateurs...');
    final snapshot = await FirebaseService.users.get();
    final users = snapshot.docs.map((doc) => UserModel.fromFirestore(doc)).toList();
    print('✅ [USER_SERVICE] ${users.length} utilisateurs récupérés');
    return users;
  }

  Future<UserModel?> getUserById(String userId) async {
    print('📥 [USER_SERVICE] Récupération utilisateur: $userId');
    final doc = await FirebaseService.users.doc(userId).get();
    if (!doc.exists) {
      print('❌ [USER_SERVICE] Utilisateur non trouvé');
      return null;
    }
    return UserModel.fromFirestore(doc);
  }

  Future<List<UserModel>> getUsersByAgence(String agenceId) async {
    print('📥 [USER_SERVICE] Récupération utilisateurs de l\'agence: $agenceId');
    final snapshot = await FirebaseService.users.where('agenceId', isEqualTo: agenceId).get();
    return snapshot.docs.map((doc) => UserModel.fromFirestore(doc)).toList();
  }

  Future<List<UserModel>> getUsersByRole(String role) async {
    print('📥 [USER_SERVICE] Récupération utilisateurs avec rôle: $role');
    final snapshot = await FirebaseService.users.where('role', isEqualTo: role).get();
    return snapshot.docs.map((doc) => UserModel.fromFirestore(doc)).toList();
  }

  Future<void> updateUser(String userId, Map<String, dynamic> data) async {
    print('📝 [USER_SERVICE] Mise à jour utilisateur: $userId');
    await FirebaseService.users.doc(userId).update(data);
    _invaliderUtilisateur(userId);
    print('✅ [USER_SERVICE] Utilisateur mis à jour');
  }

  Future<void> toggleUserStatus(String userId, bool isActive) async {
    print('🔄 [USER_SERVICE] Changement statut utilisateur: $userId -> $isActive');
    await FirebaseService.users.doc(userId).update({
      'isActive': isActive,
    });
    _invaliderUtilisateur(userId);
    print('✅ [USER_SERVICE] Statut utilisateur modifié');
  }

  Future<void> deleteUser(String userId) async {
    print('🗑️ [USER_SERVICE] Suppression utilisateur: $userId');
    await FirebaseService.users.doc(userId).delete();
    _invaliderUtilisateur(userId);
    print('✅ [USER_SERVICE] Utilisateur supprimé');
  }

  Stream<List<UserModel>> watchAllUsers() {
    return FirebaseService.users.snapshots().map(
          (snapshot) => snapshot.docs.map((doc) => UserModel.fromFirestore(doc)).toList(),
        );
  }

  Stream<List<UserModel>> watchUsersByAgence(String agenceId) {
    return FirebaseService.users.where('agenceId', isEqualTo: agenceId).snapshots().map(
          (snapshot) => snapshot.docs.map((doc) => UserModel.fromFirestore(doc)).toList(),
        );
  }
}
