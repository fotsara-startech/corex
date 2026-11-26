import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:corex_shared/controllers/transaction_controller.dart';
import 'package:corex_shared/controllers/auth_controller.dart';
import 'package:corex_shared/services/transaction_service.dart';
import 'package:corex_shared/services/agence_service.dart';
import 'package:corex_shared/services/colis_service.dart';
import 'package:corex_shared/services/course_service.dart';
import 'package:corex_shared/models/colis_model.dart';
import 'package:corex_shared/models/course_model.dart';
import 'package:corex_shared/utils/marge_calculator.dart';
import 'package:corex_shared/utils/app_permissions.dart';
import 'package:intl/intl.dart';
import 'recette_form_screen.dart';
import 'depense_form_screen.dart';
import 'historique_transactions_screen.dart';

class CaisseDashboardScreen extends StatefulWidget {
  const CaisseDashboardScreen({Key? key}) : super(key: key);

  @override
  State<CaisseDashboardScreen> createState() => _CaisseDashboardScreenState();
}

class _CaisseDashboardScreenState extends State<CaisseDashboardScreen> {
  late final TransactionController transactionController;
  late final AuthController authController;
  late final AgenceService agenceService;
  late final ColisService colisService;
  late final CourseService courseService;
  final currencyFormat = NumberFormat.currency(locale: 'fr_FR', symbol: 'FCFA', decimalDigits: 0);
  final RxString nomAgence = 'Chargement...'.obs;

  // Colis et courses de l'agence, utilisés pour calculer la marge
  // (ce que COREX gagne réellement, par opposition aux recettes qui
  // représentent tout l'argent encaissé, y compris les montants de
  // passage comme le fraisCollecte reversé aux vendeurs)
  final RxList<ColisModel> colisAgence = <ColisModel>[].obs;
  final RxList<CourseModel> coursesAgence = <CourseModel>[].obs;

  // Période affichée pour Recettes / Dépenses / Marge : 'today', 'week', 'month', 'year', 'custom'
  final RxString selectedPeriode = 'today'.obs;
  final Rx<DateTime?> customDebut = Rx<DateTime?>(null);
  final Rx<DateTime?> customFin = Rx<DateTime?>(null);
  static const Map<String, String> _periodeLabels = {
    'today': 'Aujourd\'hui',
    'week': 'Cette semaine',
    'month': 'Ce mois',
    'year': 'Cette année',
  };

  @override
  void initState() {
    super.initState();

    // Initialiser les services et controllers nécessaires
    _initializeServices();

    // Recharger les transactions à chaque fois qu'on arrive sur cet écran
    WidgetsBinding.instance.addPostFrameCallback((_) {
      transactionController.loadTransactions();
      _loadAgenceName();
      _loadMargeData();
    });
  }

  void _initializeServices() {
    // Vérifier et initialiser TransactionService
    if (!Get.isRegistered<TransactionService>()) {
      print('⚠️ [CAISSE] TransactionService non trouvé, initialisation...');
      Get.put(TransactionService(), permanent: true);
    }

    // Vérifier et initialiser TransactionController
    if (!Get.isRegistered<TransactionController>()) {
      print('⚠️ [CAISSE] TransactionController non trouvé, initialisation...');
      Get.put(TransactionController(), permanent: true);
    }

    // Vérifier et initialiser AuthController
    if (!Get.isRegistered<AuthController>()) {
      print('⚠️ [CAISSE] AuthController non trouvé, initialisation...');
      Get.put(AuthController(), permanent: true);
    }

    // Vérifier et initialiser AgenceService
    if (!Get.isRegistered<AgenceService>()) {
      print('⚠️ [CAISSE] AgenceService non trouvé, initialisation...');
      Get.put(AgenceService(), permanent: true);
    }

    // Vérifier et initialiser ColisService
    if (!Get.isRegistered<ColisService>()) {
      print('⚠️ [CAISSE] ColisService non trouvé, initialisation...');
      Get.put(ColisService(), permanent: true);
    }

    // Vérifier et initialiser CourseService
    if (!Get.isRegistered<CourseService>()) {
      print('⚠️ [CAISSE] CourseService non trouvé, initialisation...');
      Get.put(CourseService(), permanent: true);
    }

    // Récupérer les instances
    transactionController = Get.find<TransactionController>();
    authController = Get.find<AuthController>();
    agenceService = Get.find<AgenceService>();
    colisService = Get.find<ColisService>();
    courseService = Get.find<CourseService>();
  }

  Future<void> _loadMargeData() async {
    try {
      final agenceId = authController.currentUser.value?.agenceId;
      if (agenceId == null) return;

      final results = await Future.wait([
        colisService.getColisByAgence(agenceId),
        courseService.getCoursesByAgence(agenceId),
      ]);
      colisAgence.value = results[0] as List<ColisModel>;
      coursesAgence.value = results[1] as List<CourseModel>;
    } catch (e) {
      print('⚠️ [CAISSE] Erreur chargement données de marge: $e');
    }
  }

  /// Marge COREX (ce que COREX gagne concrètement) sur une période, en
  /// utilisant le même calcul que le dashboard PDG (voir marge_calculator.dart)
  /// pour que les deux écrans affichent toujours le même chiffre.
  double _margeSurPeriode(DateTime debut, DateTime fin) {
    return calculerMargeBrute(
      colis: colisAgence,
      courses: coursesAgence,
      transactions: transactionController.transactionsList,
      debut: debut,
      fin: fin,
    );
  }

  /// Bornes de la période sélectionnée, y compris la période personnalisée.
  PeriodeDates _resolvePeriode() {
    if (selectedPeriode.value == 'custom') {
      final debutBrut = customDebut.value ?? DateTime.now();
      final finBrut = customFin.value ?? DateTime.now();
      return PeriodeDates(
        DateTime(debutBrut.year, debutBrut.month, debutBrut.day),
        DateTime(finBrut.year, finBrut.month, finBrut.day, 23, 59, 59),
      );
    }
    return periodeDateRange(selectedPeriode.value);
  }

  String _resolvePeriodeLabel() {
    if (selectedPeriode.value == 'custom') {
      if (customDebut.value != null && customFin.value != null) {
        final fmt = DateFormat('dd/MM/yyyy');
        return '${fmt.format(customDebut.value!)} - ${fmt.format(customFin.value!)}';
      }
      return 'Période personnalisée';
    }
    return _periodeLabels[selectedPeriode.value]!;
  }

  Future<void> _pickCustomDate({required bool isDebut}) async {
    final initial = (isDebut ? customDebut.value : customFin.value) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      if (isDebut) {
        customDebut.value = picked;
      } else {
        customFin.value = picked;
      }
    }
  }

  Future<void> _loadAgenceName() async {
    try {
      final user = authController.currentUser.value;
      if (user?.agenceId != null) {
        final agence = await agenceService.getAgenceById(user!.agenceId!);
        if (agence != null) {
          nomAgence.value = agence.nom;
        } else {
          nomAgence.value = 'Agence non trouvée';
        }
      } else {
        nomAgence.value = 'N/A';
      }
    } catch (e) {
      nomAgence.value = 'Erreur de chargement';
      print('⚠️ Erreur: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final user = authController.currentUser.value;

      // Vérifier que l'utilisateur a le rôle autorisé
      if (user == null || !AppPermissions.canAccessCaisse(user.role)) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Accès Refusé'),
            backgroundColor: const Color(0xFF2E7D32),
          ),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.lock,
                  size: 64,
                  color: Colors.red[300],
                ),
                const SizedBox(height: 16),
                Text(
                  'Accès Non Autorisé',
                  style: TextStyle(fontSize: 18, color: Colors.red[700], fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Vous n\'avez pas les permissions pour accéder à la caisse.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => Get.back(),
                  child: const Text('Retour'),
                ),
              ],
            ),
          ),
        );
      }

      return Scaffold(
        appBar: AppBar(
          title: const Text('Gestion de Caisse'),
          backgroundColor: const Color(0xFF2E7D32),
        ),
        body: Obx(() {
          if (transactionController.isLoading.value) {
            return const Center(child: CircularProgressIndicator());
          }

          // Calculer les statistiques sur la période sélectionnée
          final periode = _resolvePeriode();
          final periodeLabel = _resolvePeriodeLabel();

          final transactionsPeriode = transactionController.transactionsList.where((t) => !t.date.isBefore(periode.debut) && !t.date.isAfter(periode.fin)).toList();

          final recettesPeriode = transactionsPeriode.where((t) => t.type == 'recette').fold(0.0, (sum, t) => sum + t.montant);

          final depensesPeriode = transactionsPeriode.where((t) => t.type == 'depense').fold(0.0, (sum, t) => sum + t.montant);

          final margeBrutePeriode = _margeSurPeriode(periode.debut, periode.fin);
          final margeNettePeriode = margeBrutePeriode - depensesPeriode;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isMobile = constraints.maxWidth < 600;
                final isTablet = constraints.maxWidth >= 600 && constraints.maxWidth < 900;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // En-tête avec nom de l'agence
                    Obx(() {
                      return Text(
                        'Agence: ${nomAgence.value}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
                      );
                    }),
                    const SizedBox(height: 16),

                    // Sélecteur de période
                    _buildPeriodeSelector(),
                    const SizedBox(height: 24),

                    // Cartes de statistiques - Responsive
                    if (isMobile)
                      _buildMobileStatCards(recettesPeriode, depensesPeriode, margeBrutePeriode, margeNettePeriode, periodeLabel)
                    else if (isTablet)
                      _buildTabletStatCards(recettesPeriode, depensesPeriode, margeBrutePeriode, margeNettePeriode, periodeLabel)
                    else
                      _buildDesktopStatCards(recettesPeriode, depensesPeriode, margeBrutePeriode, margeNettePeriode, periodeLabel),
                    const SizedBox(height: 32),

                    // Boutons d'action - Responsive
                    if (isMobile) _buildMobileActionButtons() else _buildDesktopActionButtons(),
                    const SizedBox(height: 32),

                    // Dernières transactions
                    const Text(
                      'Dernières Transactions',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    _buildRecentTransactions(transactionController, currencyFormat),
                  ],
                );
              },
            ),
          );
        }),
      );
    });
  }

  Widget _buildPeriodeSelector() {
    return Obx(() {
      final isCustom = selectedPeriode.value == 'custom';

      Widget buildChip(String key, String label) {
        final isActive = selectedPeriode.value == key;
        return ChoiceChip(
          label: Text(label),
          selected: isActive,
          onSelected: (_) => selectedPeriode.value = key,
          selectedColor: const Color(0xFF2E7D32),
          labelStyle: TextStyle(
            color: isActive ? Colors.white : Colors.black87,
            fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              ..._periodeLabels.entries.map((entry) => buildChip(entry.key, entry.value)),
              buildChip('custom', 'Personnalisée'),
            ],
          ),
          if (isCustom) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _pickCustomDate(isDebut: true),
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(customDebut.value != null ? DateFormat('dd/MM/yyyy').format(customDebut.value!) : 'Date début'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickCustomDate(isDebut: false),
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(customFin.value != null ? DateFormat('dd/MM/yyyy').format(customFin.value!) : 'Date fin'),
                ),
              ],
            ),
          ],
        ],
      );
    });
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color color) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 200;

        return Card(
          elevation: 4,
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 12 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(icon, color: color, size: isMobile ? 24 : 32),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: isMobile ? 12 : 16,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: isMobile ? 18 : 24,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRecentTransactions(TransactionController controller, NumberFormat currencyFormat) {
    final recentTransactions = controller.transactionsList.take(5).toList();

    if (recentTransactions.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(
            child: Text('Aucune transaction enregistrée'),
          ),
        ),
      );
    }

    return Card(
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: recentTransactions.length,
        separatorBuilder: (context, index) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final transaction = recentTransactions[index];
          final isRecette = transaction.type == 'recette';

          return ListTile(
            leading: Icon(
              isRecette ? Icons.arrow_upward : Icons.arrow_downward,
              color: isRecette ? Colors.green : Colors.red,
            ),
            title: Text(transaction.description),
            subtitle: Text(
              '${DateFormat('dd/MM/yyyy HH:mm').format(transaction.date)} - ${isRecette ? transaction.categorieRecette : transaction.categorieDepense}',
            ),
            trailing: Text(
              currencyFormat.format(transaction.montant),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isRecette ? Colors.green : Colors.red,
                fontSize: 16,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMobileStatCards(double recettesPeriode, double depensesPeriode, double margeBrutePeriode, double margeNettePeriode, String periodeLabel) {
    return Column(
      children: [
        _buildStatCard(
          'Solde Actuel',
          currencyFormat.format(transactionController.soldeActuel.value),
          Icons.account_balance_wallet,
          transactionController.soldeActuel.value >= 0 ? Colors.green : Colors.red,
        ),
        const SizedBox(height: 16),
        _buildStatCard(
          'Recettes ($periodeLabel)',
          currencyFormat.format(recettesPeriode),
          Icons.arrow_upward,
          Colors.green,
        ),
        const SizedBox(height: 16),
        _buildStatCard(
          'Dépenses ($periodeLabel)',
          currencyFormat.format(depensesPeriode),
          Icons.arrow_downward,
          Colors.red,
        ),
        const SizedBox(height: 16),
        _buildStatCard(
          'Marge Brute ($periodeLabel)',
          currencyFormat.format(margeBrutePeriode),
          Icons.trending_up,
          Colors.blue,
        ),
        const SizedBox(height: 16),
        _buildStatCard(
          'Marge Nette ($periodeLabel)',
          currencyFormat.format(margeNettePeriode),
          Icons.savings,
          margeNettePeriode >= 0 ? Colors.teal : Colors.red,
        ),
      ],
    );
  }

  Widget _buildTabletStatCards(double recettesPeriode, double depensesPeriode, double margeBrutePeriode, double margeNettePeriode, String periodeLabel) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                'Solde Actuel',
                currencyFormat.format(transactionController.soldeActuel.value),
                Icons.account_balance_wallet,
                transactionController.soldeActuel.value >= 0 ? Colors.green : Colors.red,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildStatCard(
                'Recettes ($periodeLabel)',
                currencyFormat.format(recettesPeriode),
                Icons.arrow_upward,
                Colors.green,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                'Dépenses ($periodeLabel)',
                currencyFormat.format(depensesPeriode),
                Icons.arrow_downward,
                Colors.red,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildStatCard(
                'Marge Brute ($periodeLabel)',
                currencyFormat.format(margeBrutePeriode),
                Icons.trending_up,
                Colors.blue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                'Marge Nette ($periodeLabel)',
                currencyFormat.format(margeNettePeriode),
                Icons.savings,
                margeNettePeriode >= 0 ? Colors.teal : Colors.red,
              ),
            ),
            const SizedBox(width: 16),
            const Expanded(child: SizedBox()),
          ],
        ),
      ],
    );
  }

  Widget _buildDesktopStatCards(double recettesPeriode, double depensesPeriode, double margeBrutePeriode, double margeNettePeriode, String periodeLabel) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                'Solde Actuel',
                currencyFormat.format(transactionController.soldeActuel.value),
                Icons.account_balance_wallet,
                transactionController.soldeActuel.value >= 0 ? Colors.green : Colors.red,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildStatCard(
                'Recettes ($periodeLabel)',
                currencyFormat.format(recettesPeriode),
                Icons.arrow_upward,
                Colors.green,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildStatCard(
                'Dépenses ($periodeLabel)',
                currencyFormat.format(depensesPeriode),
                Icons.arrow_downward,
                Colors.red,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                'Marge Brute ($periodeLabel)',
                currencyFormat.format(margeBrutePeriode),
                Icons.trending_up,
                Colors.blue,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildStatCard(
                'Marge Nette ($periodeLabel)',
                currencyFormat.format(margeNettePeriode),
                Icons.savings,
                margeNettePeriode >= 0 ? Colors.teal : Colors.red,
              ),
            ),
            const SizedBox(width: 16),
            const Expanded(child: SizedBox()),
          ],
        ),
      ],
    );
  }

  Widget _buildMobileActionButtons() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => Get.to(() => const RecetteFormScreen()),
            icon: const Icon(Icons.add_circle),
            label: const Text('Enregistrer une Recette'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.all(20),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => Get.to(() => const DepenseFormScreen()),
            icon: const Icon(Icons.remove_circle),
            label: const Text('Enregistrer une Dépense'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.all(20),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => Get.to(() => const HistoriqueTransactionsScreen()),
            icon: const Icon(Icons.history),
            label: const Text('Voir l\'Historique et Rapprochement'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D32),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.all(20),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopActionButtons() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => Get.to(() => const RecetteFormScreen()),
                icon: const Icon(Icons.add_circle),
                label: const Text('Enregistrer une Recette'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.all(20),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => Get.to(() => const DepenseFormScreen()),
                icon: const Icon(Icons.remove_circle),
                label: const Text('Enregistrer une Dépense'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.all(20),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => Get.to(() => const HistoriqueTransactionsScreen()),
            icon: const Icon(Icons.history),
            label: const Text('Voir l\'Historique et Rapprochement'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D32),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.all(20),
            ),
          ),
        ),
      ],
    );
  }
}
