import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:corex_shared/corex_shared.dart';
import 'package:intl/intl.dart';
import '../../theme/corex_theme.dart';
import 'create_course_screen.dart';
import 'course_details_screen.dart';
import 'attribuer_course_screen.dart';
import 'suivi_courses_screen.dart';

class CoursesListScreen extends StatefulWidget {
  const CoursesListScreen({super.key});

  @override
  State<CoursesListScreen> createState() => _CoursesListScreenState();
}

class _CoursesListScreenState extends State<CoursesListScreen> {
  CourseController? _courseController;
  AuthController? _authController;

  @override
  void initState() {
    super.initState();
    _initializeControllers();
  }

  void _initializeControllers() {
    try {
      // Initialiser les contrôleurs de manière sécurisée
      if (Get.isRegistered<CourseController>()) {
        _courseController = Get.find<CourseController>();
      } else {
        _courseController = Get.put(CourseController());
      }

      if (Get.isRegistered<AuthController>()) {
        _authController = Get.find<AuthController>();
      } else {
        _authController = Get.put(AuthController());
      }

      // Charger les données après l'initialisation
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _courseController?.loadCourses();
      });
    } catch (e) {
      print('⚠️ [COURSES_LIST] Erreur initialisation contrôleurs: $e');
      // Fallback: créer les contrôleurs directement
      _courseController = CourseController();
      _authController = AuthController();
      Get.put(_courseController!, permanent: true);
      Get.put(_authController!, permanent: true);
    }
  }

  Color _getStatutColor(String statut) {
    switch (statut) {
      case 'enAttente':
        return Colors.orange;
      case 'enCours':
        return Colors.blue;
      case 'terminee':
        return Colors.green;
      case 'annulee':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _getStatutLabel(String statut) {
    switch (statut) {
      case 'enAttente':
        return 'En Attente';
      case 'enCours':
        return 'En Cours';
      case 'terminee':
        return 'Terminée';
      case 'annulee':
        return 'Annulée';
      default:
        return statut;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Vérifier que les contrôleurs sont initialisés
    if (_courseController == null || _authController == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Service de Commissionnement'),
          backgroundColor: CorexTheme.primaryGreen,
        ),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Initialisation en cours...'),
            ],
          ),
        ),
      );
    }

    final user = _authController?.currentUser.value;
    final canCreate = AppPermissions.canCreerCourse(user?.role);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Service de Commissionnement'),
        backgroundColor: CorexTheme.primaryGreen,
        actions: [
          IconButton(
            icon: const Icon(Icons.list_alt),
            onPressed: () => Get.to(() => const SuiviCoursesScreen()),
            tooltip: 'Suivi des tâches',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _courseController?.loadCourses(),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isMobile = constraints.maxWidth < 600;
          final isTablet = constraints.maxWidth >= 600 && constraints.maxWidth < 900;

          return Column(
            children: [
              // Statistiques - Responsive
              Container(
                padding: const EdgeInsets.all(16),
                color: Colors.grey[100],
                child: isMobile
                    ? _buildMobileStats()
                    : isTablet
                        ? _buildTabletStats()
                        : _buildDesktopStats(),
              ),

              // Filtres
              Padding(
                padding: const EdgeInsets.all(16),
                child: Obx(() {
                  final statut = _courseController?.filterStatut.value ?? 'tous';
                  return DropdownButtonFormField<String>(
                    initialValue: statut,
                    decoration: const InputDecoration(
                      labelText: 'Filtrer par statut',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.filter_list),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'tous', child: Text('Tous')),
                      DropdownMenuItem(value: 'enAttente', child: Text('En Attente')),
                      DropdownMenuItem(value: 'enCours', child: Text('En Cours')),
                      DropdownMenuItem(value: 'terminee', child: Text('Terminées')),
                      DropdownMenuItem(value: 'annulee', child: Text('Annulées')),
                    ],
                    onChanged: (value) {
                      if (value != null && _courseController != null) {
                        _courseController!.filterStatut.value = value;
                      }
                    },
                  );
                }),
              ),

              // Liste des courses
              Expanded(
                child: Obx(() {
                  if (_courseController?.isLoading.value == true) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final courses = _courseController?.filteredCourses ?? [];

                  if (courses.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.assignment, size: 64, color: Colors.grey[400]),
                          const SizedBox(height: 16),
                          Text(
                            'Aucune tâche',
                            style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: courses.length,
                    itemBuilder: (context, index) {
                      final course = courses[index];
                      return _buildCourseCard(course);
                    },
                  );
                }),
              ),
            ],
          );
        },
      ),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: () => Get.to(() => const CreateCourseScreen()),
              backgroundColor: CorexTheme.primaryGreen,
              icon: const Icon(Icons.add),
              label: const Text('Nouvelle Tâche'),
            )
          : null,
    );
  }

  Widget _buildStatCard(String label, String value, Color color, IconData icon, {bool isExpanded = true}) {
    final card = Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 10, color: Colors.grey[600]),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );

    return isExpanded ? Expanded(child: card) : card;
  }

  Widget _buildMobileStats() {
    return Column(
      children: [
        Row(
          children: [
            _buildStatCard(
              'Total',
              (_courseController?.totalCourses ?? 0).toString(),
              Colors.blue,
              Icons.list,
            ),
            const SizedBox(width: 8),
            _buildStatCard(
              'En Attente',
              (_courseController?.coursesEnAttente ?? 0).toString(),
              Colors.orange,
              Icons.pending,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _buildStatCard(
              'En Cours',
              (_courseController?.coursesEnCours ?? 0).toString(),
              Colors.blue,
              Icons.assignment_ind,
            ),
            const SizedBox(width: 8),
            _buildStatCard(
              'Terminées',
              (_courseController?.coursesTerminees ?? 0).toString(),
              Colors.green,
              Icons.check_circle,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _buildStatCard(
              'Commission',
              '${(_courseController?.totalCommissions ?? 0).toStringAsFixed(0)} FCFA',
              CorexTheme.primaryGreen,
              Icons.attach_money,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTabletStats() {
    return Column(
      children: [
        Row(
          children: [
            _buildStatCard(
              'Total',
              (_courseController?.totalCourses ?? 0).toString(),
              Colors.blue,
              Icons.list,
            ),
            const SizedBox(width: 12),
            _buildStatCard(
              'En Attente',
              (_courseController?.coursesEnAttente ?? 0).toString(),
              Colors.orange,
              Icons.pending,
            ),
            const SizedBox(width: 12),
            _buildStatCard(
              'En Cours',
              (_courseController?.coursesEnCours ?? 0).toString(),
              Colors.blue,
              Icons.assignment_ind,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _buildStatCard(
              'Terminées',
              (_courseController?.coursesTerminees ?? 0).toString(),
              Colors.green,
              Icons.check_circle,
            ),
            const SizedBox(width: 12),
            _buildStatCard(
              'Commission',
              '${(_courseController?.totalCommissions ?? 0).toStringAsFixed(0)} FCFA',
              CorexTheme.primaryGreen,
              Icons.attach_money,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDesktopStats() {
    return Row(
      children: [
        _buildStatCard(
          'Total',
          (_courseController?.totalCourses ?? 0).toString(),
          Colors.blue,
          Icons.list,
        ),
        const SizedBox(width: 16),
        _buildStatCard(
          'En Attente',
          (_courseController?.coursesEnAttente ?? 0).toString(),
          Colors.orange,
          Icons.pending,
        ),
        const SizedBox(width: 16),
        _buildStatCard(
          'En Cours',
          (_courseController?.coursesEnCours ?? 0).toString(),
          Colors.blue,
          Icons.assignment_ind,
        ),
        const SizedBox(width: 16),
        _buildStatCard(
          'Terminées',
          (_courseController?.coursesTerminees ?? 0).toString(),
          Colors.green,
          Icons.check_circle,
        ),
        const SizedBox(width: 16),
        _buildStatCard(
          'Commission',
          '${(_courseController?.totalCommissions ?? 0).toStringAsFixed(0)} FCFA',
          CorexTheme.primaryGreen,
          Icons.attach_money,
        ),
      ],
    );
  }

  Widget _buildCourseCard(CourseModel course) {
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => Get.to(() => CourseDetailsScreen(courseId: course.id!)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          course.tache,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          course.lieu,
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _getStatutColor(course.statut).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _getStatutLabel(course.statut),
                      style: TextStyle(
                        color: _getStatutColor(course.statut),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(
                    child: _buildInfoRow(Icons.person, 'Client', course.clientNom),
                  ),
                  Expanded(
                    child: _buildInfoRow(Icons.phone, 'Téléphone', course.clientTelephone),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildInfoRow(
                      Icons.attach_money,
                      'Montant',
                      '${course.montantEstime.toStringAsFixed(0)} FCFA',
                    ),
                  ),
                  Expanded(
                    child: _buildInfoRow(
                      Icons.percent,
                      'Commission',
                      '${course.commissionMontant.toStringAsFixed(0)} FCFA',
                    ),
                  ),
                ],
              ),
              if (course.coursierNom != null) ...[
                const SizedBox(height: 8),
                _buildInfoRow(Icons.person_pin, 'Commissionnaire', course.coursierNom!),
              ],
              const SizedBox(height: 8),
              _buildInfoRow(Icons.calendar_today, 'Créée le', dateFormat.format(course.dateCreation)),
              if (course.paye) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.green, size: 16),
                    const SizedBox(width: 8),
                    Text(
                      'Paiement enregistré',
                      style: TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
              if (course.statut == 'enAttente') ...[
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => Get.to(() => AttribuerCourseScreen(course: course)),
                  icon: const Icon(Icons.person_add),
                  label: const Text('Attribuer'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CorexTheme.primaryGreen,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.grey[600]),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(color: Colors.grey[600], fontSize: 12),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
