import '../constants/app_constants.dart';

/// Source unique de vérité pour les droits d'accès par rôle.
///
/// Toutes les vérifications d'accès (menus, écrans, boutons) doivent passer
/// par cette classe plutôt que par des comparaisons `user.role == '...'`
/// dispersées dans les écrans.
///
/// Matrice validée avec la direction (septembre 2026) :
///  - pdg            : super administrateur, accès à tout
///  - admin          : accès à tout
///  - gestionnaire   : inchangé (opérations + caisse + rapports)
///  - commercial     : tout sauf la gestion des utilisateurs
///  - chef_coursier  : clients, suivi colis, livraisons (attribution + suivi),
///                     retours, stockage, service de courses, + ses propres
///                     livraisons et courses
///  - coursier       : uniquement ses livraisons et ses courses
///  - agent          : collecte, enregistrement, suivi colis
class AppPermissions {
  AppPermissions._();

  static const String _admin = AppConstants.roleAdmin;
  static const String _pdg = AppConstants.rolePdg;
  static const String _gestionnaire = AppConstants.roleGestionnaire;
  static const String _commercial = AppConstants.roleCommercial;
  static const String _chefCoursier = AppConstants.roleChefCoursier;
  static const String _coursier = AppConstants.roleCoursier;
  static const String _agent = AppConstants.roleAgent;

  /// PDG et administrateur : accès total à l'application.
  static bool isSuperAdmin(String? role) => role == _pdg || role == _admin;

  /// Vrai si [role] est super admin OU fait partie des rôles autorisés.
  static bool _allow(String? role, List<String> roles) =>
      isSuperAdmin(role) || (role != null && roles.contains(role));

  // ---------------------------------------------------------------------
  // ADMINISTRATION
  // ---------------------------------------------------------------------

  /// Affiche la section ADMINISTRATION du menu.
  static bool canAccessAdministration(String? role) =>
      canManageUsers(role) ||
      canManageAgences(role) ||
      canManageZones(role) ||
      canManageAgencesTransport(role) ||
      canViewClients(role) ||
      canViewDemandesClients(role);

  /// Gestion des utilisateurs : PDG et administrateur uniquement.
  /// C'est le seul module dont le commercial est exclu.
  static bool canManageUsers(String? role) => isSuperAdmin(role);

  static bool canManageAgences(String? role) => _allow(role, [_commercial]);

  static bool canManageZones(String? role) => _allow(role, [_commercial]);

  static bool canManageAgencesTransport(String? role) =>
      _allow(role, [_commercial]);

  /// Consultation du fichier client.
  static bool canViewClients(String? role) =>
      _allow(role, [_commercial, _chefCoursier]);

  /// Export du fichier client avec les contacts (nom, téléphone, email...).
  static bool canExportClients(String? role) => _allow(role, [_commercial]);

  static bool canViewDemandesClients(String? role) =>
      _allow(role, [_commercial]);

  // ---------------------------------------------------------------------
  // OPÉRATIONS - COLIS
  // ---------------------------------------------------------------------

  static bool canCollecterColis(String? role) =>
      _allow(role, [_gestionnaire, _commercial, _agent]);

  static bool canEnregistrerColis(String? role) =>
      _allow(role, [_gestionnaire, _commercial, _agent]);

  static bool canSuiviColis(String? role) =>
      _allow(role, [_gestionnaire, _commercial, _chefCoursier, _agent]);

  // ---------------------------------------------------------------------
  // OPÉRATIONS - LIVRAISONS
  // ---------------------------------------------------------------------

  static bool canAttribuerLivraisons(String? role) =>
      _allow(role, [_gestionnaire, _commercial, _chefCoursier]);

  static bool canSuiviLivraisons(String? role) =>
      _allow(role, [_gestionnaire, _commercial, _chefCoursier]);

  /// Vue personnelle du coursier sur les livraisons qui lui sont attribuées.
  /// Réservée aux rôles terrain : elle n'a pas de sens pour un super admin.
  static bool canViewMesLivraisons(String? role) =>
      role == _coursier || role == _chefCoursier;

  // ---------------------------------------------------------------------
  // OPÉRATIONS - AUTRES MODULES
  // ---------------------------------------------------------------------

  static bool canAccessCaisse(String? role) =>
      _allow(role, [_gestionnaire, _commercial]);

  static bool canAccessRetours(String? role) =>
      _allow(role, [_gestionnaire, _commercial, _chefCoursier]);

  static bool canAccessStockage(String? role) =>
      _allow(role, [_gestionnaire, _commercial, _chefCoursier]);

  static bool canAccessDevis(String? role) =>
      _allow(role, [_gestionnaire, _commercial]);

  static bool canAccessRapports(String? role) =>
      _allow(role, [_gestionnaire, _commercial]);

  // ---------------------------------------------------------------------
  // OPÉRATIONS - SERVICE DE COURSES
  // ---------------------------------------------------------------------

  static bool canCreerCourse(String? role) =>
      _allow(role, [_gestionnaire, _commercial, _chefCoursier]);

  static bool canSuiviCourses(String? role) =>
      _allow(role, [_gestionnaire, _commercial, _chefCoursier]);

  /// Vue personnelle du coursier sur les courses qui lui sont attribuées.
  /// Réservée aux rôles terrain : elle n'a pas de sens pour un super admin.
  static bool canViewMesCourses(String? role) =>
      role == _coursier || role == _chefCoursier;
}
