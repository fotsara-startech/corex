import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:corex_shared/corex_shared.dart';
import '../users/users_list_screen.dart';
import '../agences/agences_list_screen.dart';
import '../zones/zones_list_screen.dart';
import '../agences_transport/agences_transport_list_screen.dart';
import '../agent/nouvelle_collecte_screen.dart';
import '../clients/clients_list_screen.dart';
import '../agent/enregistrement_colis_screen.dart';
import '../suivi/suivi_colis_screen.dart';
import '../livraisons/attribution_livraison_screen.dart';
import '../livraisons/suivi_livraisons_screen.dart';
import '../coursier/mes_livraisons_screen.dart';
import '../coursier/mes_courses_screen.dart';
import '../coursier/coursier_dashboard_screen.dart';
import '../stockage/clients_stockeurs_screen.dart';
import '../stockage/factures_stockage_screen.dart';
import '../courses/courses_list_screen.dart';
import '../courses/suivi_courses_screen.dart';
import '../pdg/pdg_dashboard_screen.dart';
import '../commercial/commercial_dashboard_screen.dart';
import '../../widgets/connection_indicator.dart';
import '../../widgets/corex_logo.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  // Helper pour navigation avec délai après fermeture du drawer
  void _navigateAfterDrawerClose(BuildContext context, Function navigation) {
    Navigator.of(context).pop(); // ferme le drawer sans toucher aux snackbars GetX
    Future.delayed(const Duration(milliseconds: 100), () {
      navigation();
    });
  }

  @override
  Widget build(BuildContext context) {
    final authController = Get.find<AuthController>();

    return Scaffold(
      appBar: AppBar(
        title: const CorexLogo(
          height: 36,
          showText: true,
          textColor: Colors.white,
        ),
        actions: [
          const ConnectionIndicator(),
          // Nom utilisateur — masqué sur petit écran
          LayoutBuilder(builder: (context, constraints) {
            // On utilise MediaQuery pour détecter la largeur
            final screenWidth = MediaQuery.of(context).size.width;
            if (screenWidth < 500) return const SizedBox.shrink();
            return Obx(() {
              final user = authController.currentUser.value;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                child: Center(
                  child: Text(
                    user != null ? user.nomComplet : '',
                    style: const TextStyle(fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              );
            });
          }),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await authController.signOut();
              Get.offAllNamed('/login');
            },
            tooltip: 'Déconnexion',
          ),
        ],
      ),
      drawer: Builder(
        builder: (drawerContext) => _buildDrawer(authController, drawerContext),
      ),
      body: Obx(() {
        final user = authController.currentUser.value;

        if (user == null) {
          return const Center(child: CircularProgressIndicator());
        }

        // Interface spéciale pour les clients
        if (user.role == 'client') {
          return _buildClientInterface(user);
        }

        // Si l'utilisateur est PDG ou admin, afficher le dashboard PDG
        if (user.role == 'pdg' || user.role == 'admin') {
          return const PdgDashboardScreen(isEmbedded: true);
        }

        // Dashboard dédié pour les coursiers et chefs coursiers
        if (user.role == 'coursier' || user.role == 'chef_coursier') {
          return const CoursierDashboardScreen();
        }

        // Dashboard dédié pour les commerciaux
        if (user.role == 'commercial') {
          return const CommercialDashboardScreen();
        }

        // Sinon, afficher l'interface standard pour les employés
        return _buildStandardHomeContent(authController);
      }),
    );
  }

  Widget _buildDrawer(AuthController authController, BuildContext drawerContext) {
    return Drawer(
      child: Column(
        children: [
          // Header
          Obx(() {
            final user = authController.currentUser.value;
            // En-tete : avatar, nom, adresse mail puis role de l'utilisateur.
            // Container plutot que UserAccountsDrawerHeader : ce dernier a une
            // hauteur fixe qui deborde des qu'on ajoute une troisieme ligne.
            return Container(
              width: double.infinity,
              color: const Color(0xFF2E7D32),
              padding: EdgeInsets.fromLTRB(
                16,
                MediaQuery.of(drawerContext).padding.top + 20,
                16,
                16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: Colors.white,
                    child: Text(
                      user != null && user.prenom.isNotEmpty ? user.prenom[0].toUpperCase() : '?',
                      style: const TextStyle(
                        fontSize: 32,
                        color: Color(0xFF2E7D32),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    user?.nomComplet ?? '',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    user?.email ?? '',
                    style: const TextStyle(fontSize: 13, color: Colors.white),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  // Role de l'utilisateur connecte
                  Text(
                    AppConstants.roleLabel(user?.role),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            );
          }),

          // Menu items
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                ListTile(
                  leading: const Icon(Icons.dashboard),
                  title: const Text('Tableau de bord'),
                  onTap: () {
                    Navigator.of(drawerContext).pop();
                  },
                ),
                const Divider(),

                // ===== SECTION ADMINISTRATION =====
                Obx(() {
                  final role = authController.currentUser.value?.role;
                  if (!AppPermissions.canAccessAdministration(role)) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(16.0),
                        child: Text(
                          'ADMINISTRATION',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                      if (AppPermissions.canViewDemandesClients(role))
                        ListTile(
                          leading: const Icon(Icons.approval, color: Color(0xFF2E7D32)),
                          title: const Text(
                            'Demandes Clients',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF2E7D32),
                            ),
                          ),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.toNamed('/demandes');
                          }),
                        ),
                      if (AppPermissions.canManageUsers(role))
                        ListTile(
                          leading: const Icon(Icons.people),
                          title: const Text('Gestion des utilisateurs'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.to(() => const UsersListScreen());
                          }),
                        ),
                      if (AppPermissions.canManageAgences(role))
                        ListTile(
                          leading: const Icon(Icons.business),
                          title: const Text('Gestion des agences'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.to(() => const AgencesListScreen());
                          }),
                        ),
                      if (AppPermissions.canManageZones(role))
                        ListTile(
                          leading: const Icon(Icons.map),
                          title: const Text('Zones de livraison'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.to(() => const ZonesListScreen());
                          }),
                        ),
                      if (AppPermissions.canManageAgencesTransport(role))
                        ListTile(
                          leading: const Icon(Icons.local_shipping),
                          title: const Text('Agences de transport'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.to(() => const AgencesTransportListScreen());
                          }),
                        ),
                      if (AppPermissions.canViewClients(role))
                        ListTile(
                          leading: const Icon(Icons.contacts),
                          title: const Text('Clients'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.to(() => const ClientsListScreen());
                          }),
                        ),
                      const Divider(),
                    ],
                  );
                }),

                // ===== SECTION OPÉRATIONS =====
                Obx(() {
                  final role = authController.currentUser.value?.role;

                  final canCollecter = AppPermissions.canCollecterColis(role);
                  final canEnregistrer = AppPermissions.canEnregistrerColis(role);
                  final canSuiviColis = AppPermissions.canSuiviColis(role);
                  final canAttribuerLivraisons = AppPermissions.canAttribuerLivraisons(role);
                  final canSuiviLivraisons = AppPermissions.canSuiviLivraisons(role);
                  final canMesLivraisons = AppPermissions.canViewMesLivraisons(role);
                  final canCaisse = AppPermissions.canAccessCaisse(role);
                  final canRetours = AppPermissions.canAccessRetours(role);
                  final canStockage = AppPermissions.canAccessStockage(role);
                  final canDevis = AppPermissions.canAccessDevis(role);
                  final canRapports = AppPermissions.canAccessRapports(role);
                  final canCreerCourse = AppPermissions.canCreerCourse(role);
                  final canSuiviCourses = AppPermissions.canSuiviCourses(role);
                  final canMesCourses = AppPermissions.canViewMesCourses(role);

                  final hasOperations = canCollecter ||
                      canEnregistrer ||
                      canSuiviColis ||
                      canAttribuerLivraisons ||
                      canSuiviLivraisons ||
                      canMesLivraisons ||
                      canCaisse ||
                      canRetours ||
                      canStockage ||
                      canDevis ||
                      canRapports ||
                      canCreerCourse ||
                      canSuiviCourses ||
                      canMesCourses;

                  if (!hasOperations) return const SizedBox.shrink();

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(16.0),
                        child: Text(
                          'OPÉRATIONS',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                      ),

                      if (canCollecter)
                        ListTile(
                          leading: const Icon(Icons.add_box),
                          title: const Text('Collecter un colis'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.to(() => const NouvelleCollecteScreen());
                          }),
                        ),

                      if (canEnregistrer)
                        ListTile(
                          leading: const Icon(Icons.app_registration),
                          title: const Text('Enregistrer des colis'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.to(() => const EnregistrementColisScreen());
                          }),
                        ),

                      if (canSuiviColis)
                        ListTile(
                          leading: const Icon(Icons.search),
                          title: const Text('Suivi des colis'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.to(() => const SuiviColisScreen());
                          }),
                        ),

                      // Livraisons (supervision)
                      if (canAttribuerLivraisons || canSuiviLivraisons)
                        ExpansionTile(
                          leading: const Icon(Icons.local_shipping),
                          title: const Text('Livraisons'),
                          children: [
                            if (canAttribuerLivraisons)
                              ListTile(
                                leading: const Icon(Icons.person_add),
                                title: const Text('Attribution des livraisons'),
                                onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                                  Get.to(() => const AttributionLivraisonScreen());
                                }),
                              ),
                            if (canSuiviLivraisons)
                              ListTile(
                                leading: const Icon(Icons.list_alt),
                                title: const Text('Suivi des livraisons'),
                                onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                                  Get.to(() => const SuiviLivraisonsScreen());
                                }),
                              ),
                          ],
                        ),

                      // Livraisons personnelles du coursier
                      if (canMesLivraisons)
                        ListTile(
                          leading: const Icon(Icons.delivery_dining),
                          title: const Text('Mes Livraisons'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.to(() => const MesLivraisonsScreen());
                          }),
                        ),

                      if (canCaisse)
                        ListTile(
                          leading: const Icon(Icons.attach_money),
                          title: const Text('Caisse'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.toNamed('/caisse');
                          }),
                        ),

                      if (canRetours)
                        ListTile(
                          leading: const Icon(Icons.keyboard_return),
                          title: const Text('Retours de Colis'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.toNamed('/retours');
                          }),
                        ),

                      if (canStockage)
                        ExpansionTile(
                          leading: const Icon(Icons.inventory_2),
                          title: const Text('Stockage'),
                          children: [
                            ListTile(
                              leading: const Icon(Icons.people),
                              title: const Text('Clients stockeurs'),
                              onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                                Get.to(() => const ClientsStockeursScreen());
                              }),
                            ),
                            ListTile(
                              leading: const Icon(Icons.receipt_long),
                              title: const Text('Factures de stockage'),
                              onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                                Get.to(() => const FacturesStockageScreen());
                              }),
                            ),
                          ],
                        ),

                      if (canDevis)
                        ListTile(
                          leading: const Icon(Icons.request_quote),
                          title: const Text('Devis'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.toNamed('/devis');
                          }),
                        ),

                      if (canRapports)
                        ListTile(
                          leading: const Icon(Icons.bar_chart, color: Color(0xFF2E7D32)),
                          title: const Text('Résumé d\'activité'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.toNamed('/rapports');
                          }),
                        ),

                      // Service de courses (supervision)
                      if (canCreerCourse || canSuiviCourses)
                        ExpansionTile(
                          leading: const Icon(Icons.directions_run),
                          title: const Text('Service de Courses'),
                          children: [
                            if (canCreerCourse)
                              ListTile(
                                leading: const Icon(Icons.add),
                                title: const Text('Créer une course'),
                                onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                                  Get.to(() => const CoursesListScreen());
                                }),
                              ),
                            if (canSuiviCourses)
                              ListTile(
                                leading: const Icon(Icons.list_alt),
                                title: const Text('Suivi des courses'),
                                onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                                  Get.to(() => const SuiviCoursesScreen());
                                }),
                              ),
                          ],
                        ),

                      // Courses personnelles du coursier
                      if (canMesCourses)
                        ListTile(
                          leading: const Icon(Icons.directions_run),
                          title: const Text('Mes Courses'),
                          onTap: () => _navigateAfterDrawerClose(drawerContext, () {
                            Get.to(() => const MesCoursesScreen());
                          }),
                        ),
                    ],
                  );
                }),
              ],
            ),
          ),

          // Footer
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Déconnexion', style: TextStyle(color: Colors.red)),
            onTap: () async {
              await authController.signOut();
              Get.offAllNamed('/login');
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildStandardHomeContent(AuthController authController) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.dashboard,
            color: Color(0xFF2E7D32),
            size: 100,
          ),
          const SizedBox(height: 24),
          const Text(
            'Tableau de Bord COREX',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Obx(() {
            final user = authController.currentUser.value;
            return Text(
              'Connecté en tant que: ${_getRoleLabel(user?.role ?? "")}',
              style: const TextStyle(fontSize: 16, color: Colors.grey),
            );
          }),
          const SizedBox(height: 48),
          const Text(
            'Phase 1 - Gestion des Utilisateurs ✅',
            style: TextStyle(fontSize: 14, color: Colors.green),
          ),
        ],
      ),
    );
  }

  Widget _buildClientInterface(UserModel user) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Déterminer le nombre de colonnes selon la largeur d'écran
        int crossAxisCount;
        double cardPadding;
        double mainPadding;

        if (constraints.maxWidth < 600) {
          // Mobile
          crossAxisCount = 1;
          cardPadding = 16.0;
          mainPadding = 16.0;
        } else if (constraints.maxWidth < 900) {
          // Tablette
          crossAxisCount = 2;
          cardPadding = 20.0;
          mainPadding = 24.0;
        } else {
          // Desktop
          crossAxisCount = 3;
          cardPadding = 24.0;
          mainPadding = 32.0;
        }

        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF2E7D32),
                Color(0xFF4CAF50),
              ],
            ),
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(mainPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Bienvenue - Responsive
                _buildWelcomeCard(user, constraints.maxWidth),
                const SizedBox(height: 24),

                // Titre Services
                Text(
                  'Services disponibles',
                  style: TextStyle(
                    fontSize: constraints.maxWidth < 600 ? 20 : 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 16),

                // Grid responsive des services
                _buildResponsiveServicesGrid(crossAxisCount, cardPadding),

                // Espacement en bas pour éviter le débordement
                const SizedBox(height: 32),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildWelcomeCard(UserModel user, double screenWidth) {
    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: EdgeInsets.all(screenWidth < 600 ? 16.0 : 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Titre responsive
            Text(
              'Bienvenue, ${user.prenom} ${user.nom}',
              style: TextStyle(
                fontSize: screenWidth < 600 ? 20 : 28,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF2E7D32),
              ),
            ),
            const SizedBox(height: 4),

            // Role de l'utilisateur connecte
            Text(
              AppConstants.roleLabel(user.role),
              style: TextStyle(
                fontSize: screenWidth < 600 ? 13 : 15,
                fontWeight: FontWeight.w600,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 12),

            // Informations utilisateur - Layout responsive
            if (screenWidth < 600) ...[
              // Mobile : Layout vertical
              _buildUserInfo('Email', user.email, Icons.email),
              const SizedBox(height: 8),
              _buildUserInfo('Téléphone', user.telephone, Icons.phone),
            ] else ...[
              // Desktop/Tablette : Layout horizontal
              Row(
                children: [
                  Expanded(
                    child: _buildUserInfo('Email', user.email, Icons.email),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: _buildUserInfo('Téléphone', user.telephone, Icons.phone),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUserInfo(String label, String value, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 20, color: const Color(0xFF2E7D32)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildResponsiveServicesGrid(int crossAxisCount, double cardPadding) {
    final services = [
      {
        'title': 'Demande de Course',
        'description': 'Demander une course pour vos déplacements',
        'icon': Icons.directions_car,
        'color': const Color(0xFF2E7D32),
      },
      {
        'title': 'Demande de Colis',
        'description': 'Demander l\'envoi d\'un colis',
        'icon': Icons.local_shipping,
        'color': const Color(0xFF1976D2),
      },
      {
        'title': 'Mes Demandes',
        'description': 'Suivre l\'état de vos demandes',
        'icon': Icons.track_changes,
        'color': const Color(0xFFFF9800),
      },
      {
        'title': 'Historique',
        'description': 'Consulter l\'historique de vos services',
        'icon': Icons.history,
        'color': const Color(0xFF9C27B0),
      },
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: crossAxisCount == 1 ? 3.5 : 1.1, // Ratio adaptatif
      ),
      itemCount: services.length,
      itemBuilder: (context, index) {
        final service = services[index];
        return _buildResponsiveServiceCard(
          service['title'] as String,
          service['description'] as String,
          service['icon'] as IconData,
          service['color'] as Color,
          cardPadding,
          crossAxisCount == 1, // isMobile
          () {
            // Navigation selon le service
            switch (service['title']) {
              case 'Demande de Course':
                Get.toNamed('/client/demande-course');
                break;
              case 'Demande de Colis':
                Get.toNamed('/client/demande-colis');
                break;
              case 'Mes Demandes':
                Get.toNamed('/client/mes-demandes');
                break;
              case 'Historique':
                Get.toNamed('/client/historique');
                break;
              default:
                safeSnackbar(
                  'Bientôt disponible',
                  'Le service "${service['title']}" sera bientôt disponible',
                  snackPosition: SnackPosition.BOTTOM,
                  backgroundColor: const Color(0xFF4CAF50),
                  colorText: Colors.white,
                  margin: const EdgeInsets.all(16),
                );
            }
          },
        );
      },
    );
  }

  Widget _buildResponsiveServiceCard(
    String title,
    String description,
    IconData icon,
    Color color,
    double padding,
    bool isMobile,
    VoidCallback onTap,
  ) {
    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: isMobile ? _buildMobileServiceCardContent(title, description, icon, color) : _buildDesktopServiceCardContent(title, description, icon, color),
        ),
      ),
    );
  }

  Widget _buildMobileServiceCardContent(String title, String description, IconData icon, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            size: 32,
            color: color,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const Icon(
          Icons.arrow_forward_ios,
          size: 16,
          color: Colors.grey,
        ),
      ],
    );
  }

  Widget _buildDesktopServiceCardContent(String title, String description, IconData icon, Color color) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            size: 48,
            color: color,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 8),
        Text(
          description,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.grey,
          ),
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  String _getRoleLabel(String role) {
    switch (role) {
      case 'admin':
        return 'Administrateur';
      case 'gestionnaire':
        return 'Gestionnaire';
      case 'commercial':
        return 'Commercial';
      case 'coursier':
        return 'Coursier';
      case 'agent':
        return 'Agent';
      case 'client':
        return 'Client';
      default:
        return role;
    }
  }
}
