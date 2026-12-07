import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:corex_shared/controllers/transaction_controller.dart';
import 'package:corex_shared/controllers/auth_controller.dart';
import 'package:corex_shared/models/transaction_model.dart';
import 'package:corex_shared/services/user_service.dart';
import 'package:corex_shared/services/agence_service.dart';
import 'package:corex_shared/utils/caisse_export.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../utils/caisse_excel.dart';
import '../../utils/telechargement_fichier.dart';

class HistoriqueTransactionsScreen extends StatefulWidget {
  const HistoriqueTransactionsScreen({Key? key}) : super(key: key);

  @override
  State<HistoriqueTransactionsScreen> createState() => _HistoriqueTransactionsScreenState();
}

class _HistoriqueTransactionsScreenState extends State<HistoriqueTransactionsScreen> {
  final transactionController = Get.find<TransactionController>();
  final currencyFormat = NumberFormat.currency(locale: 'fr_FR', symbol: 'FCFA', decimalDigits: 0);

  DateTime? _dateDebut;
  DateTime? _dateFin;
  String? _typeFiltre; // 'recette', 'depense', ou null pour tous
  String? _categorieFiltre;

  // Map userId -> nom complet
  final Map<String, String> _usersMap = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      transactionController.loadTransactions();
      _loadUsers();
    });
  }

  Future<void> _loadUsers() async {
    try {
      final authController = Get.find<AuthController>();
      final agenceId = authController.currentUser.value?.agenceId;
      if (agenceId == null) return;

      final userService = Get.find<UserService>();
      final users = await userService.getUsersByAgence(agenceId);
      if (mounted) {
        setState(() {
          for (final u in users) {
            _usersMap[u.id] = '${u.prenom} ${u.nom}';
          }
        });
      }
    } catch (_) {}
  }

  List<TransactionModel> get _filteredTransactions {
    var transactions = transactionController.transactionsList.toList();

    // Filtre par date
    if (_dateDebut != null) {
      transactions = transactions.where((t) => t.date.isAfter(_dateDebut!)).toList();
    }
    if (_dateFin != null) {
      final finJournee = DateTime(_dateFin!.year, _dateFin!.month, _dateFin!.day, 23, 59, 59);
      transactions = transactions.where((t) => t.date.isBefore(finJournee)).toList();
    }

    // Filtre par type
    if (_typeFiltre != null) {
      transactions = transactions.where((t) => t.type == _typeFiltre).toList();
    }

    // Filtre par catégorie
    if (_categorieFiltre != null) {
      transactions = transactions.where((t) {
        if (t.type == 'recette') {
          return t.categorieRecette == _categorieFiltre;
        } else {
          return t.categorieDepense == _categorieFiltre;
        }
      }).toList();
    }

    return transactions;
  }

  double get _totalRecettes {
    return _filteredTransactions.where((t) => t.type == 'recette').fold(0.0, (sum, t) => sum + t.montant);
  }

  double get _totalDepenses {
    return _filteredTransactions.where((t) => t.type == 'depense').fold(0.0, (sum, t) => sum + t.montant);
  }

  double get _soldeFiltre {
    return _totalRecettes - _totalDepenses;
  }

  Future<void> _selectDateDebut() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _dateDebut ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date != null) {
      setState(() => _dateDebut = date);
    }
  }

  Future<void> _selectDateFin() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _dateFin ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date != null) {
      setState(() => _dateFin = date);
    }
  }

  void _appliquerPeriode(DateTime debut, DateTime fin) {
    setState(() {
      _dateDebut = debut;
      _dateFin = fin;
    });
  }

  void _resetFilters() {
    setState(() {
      _dateDebut = null;
      _dateFin = null;
      _typeFiltre = null;
      _categorieFiltre = null;
    });
  }

  // -------------------------------------------------------------------------
  // Export Excel
  // -------------------------------------------------------------------------

  String get _libellePeriode {
    final fmt = DateFormat('dd/MM/yyyy');
    if (_dateDebut != null && _dateFin != null) {
      return 'du ${fmt.format(_dateDebut!)} au ${fmt.format(_dateFin!)}';
    }
    if (_dateDebut != null) return 'à partir du ${fmt.format(_dateDebut!)}';
    if (_dateFin != null) return 'jusqu\'au ${fmt.format(_dateFin!)}';
    return 'Toutes les dates';
  }

  String get _libelleFiltres {
    final parties = <String>[];
    if (_typeFiltre == 'recette') parties.add('Recettes uniquement');
    if (_typeFiltre == 'depense') parties.add('Dépenses uniquement');
    if (_categorieFiltre != null) parties.add('Catégorie : $_categorieFiltre');
    return parties.isEmpty ? 'Aucun filtre' : parties.join(', ');
  }

  void _message(String texte, {bool erreur = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(texte), backgroundColor: erreur ? Colors.red : Colors.green),
    );
  }

  /// Exporte au format Excel EXACTEMENT ce qui est affiché : mêmes filtres de
  /// date, de type et de catégorie, donc mêmes totaux que l'écran.
  Future<void> _exporterExcel() async {
    final transactions = _filteredTransactions;
    if (transactions.isEmpty) {
      _message('Aucune opération à exporter avec ces filtres.', erreur: true);
      return;
    }

    try {
      final user = Get.find<AuthController>().currentUser.value;

      // Nom de l'agence : un libellé plutôt qu'un identifiant dans l'en-tête.
      var nomAgence = user?.agenceId ?? '—';
      try {
        if (user?.agenceId != null) {
          final agence = await Get.find<AgenceService>().getAgenceById(user!.agenceId!);
          if (agence != null) nomAgence = agence.nom;
        }
      } catch (_) {}

      final export = CaisseExport.depuis(transactions: transactions, auteurs: _usersMap);
      final octets = construireClasseurCaisse(
        export: export,
        infos: InfosExportCaisse(
          agence: nomAgence,
          periode: _libellePeriode,
          filtres: _libelleFiltres,
          genereLe: DateTime.now(),
          genereePar: user?.nomComplet ?? '',
        ),
      );
      if (octets == null) {
        _message('Impossible de générer le fichier Excel.', erreur: true);
        return;
      }

      final horodatage = DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now());
      final nomFichier = 'Caisse_$horodatage.xlsx';

      if (kIsWeb) {
        telechargerFichier(
          octets,
          nomFichier,
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
      } else {
        final dossier = await getTemporaryDirectory();
        final fichier = File('${dossier.path}/$nomFichier');
        await fichier.writeAsBytes(octets);
        await Share.shareXFiles([XFile(fichier.path)], subject: nomFichier);
      }

      _message('Export Excel prêt (${transactions.length} opérations).');
    } catch (e) {
      _message('Impossible d\'exporter : $e', erreur: true);
    }
  }

  List<Widget> _buildPeriodeChips() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59);

    final periodes = [
      (
        "Aujourd'hui",
        today,
        endOfToday,
      ),
      (
        'Hier',
        today.subtract(const Duration(days: 1)),
        DateTime(now.year, now.month, now.day - 1, 23, 59, 59),
      ),
      (
        'Cette semaine',
        today.subtract(Duration(days: now.weekday - 1)),
        endOfToday,
      ),
      (
        'Semaine dernière',
        today.subtract(Duration(days: now.weekday + 6)),
        today.subtract(Duration(days: now.weekday)).copyWith(hour: 23, minute: 59, second: 59),
      ),
      (
        'Ce mois',
        DateTime(now.year, now.month, 1),
        endOfToday,
      ),
      (
        'Mois dernier',
        DateTime(now.year, now.month - 1, 1),
        DateTime(now.year, now.month, 1).subtract(const Duration(seconds: 1)),
      ),
      (
        'Cette année',
        DateTime(now.year, 1, 1),
        endOfToday,
      ),
      (
        'Année dernière',
        DateTime(now.year - 1, 1, 1),
        DateTime(now.year, 1, 1).subtract(const Duration(seconds: 1)),
      ),
    ];

    return periodes.map((p) {
      final label = p.$1;
      final debut = p.$2;
      final fin = p.$3;
      final isActive = _dateDebut != null &&
          _dateFin != null &&
          _dateDebut!.year == debut.year &&
          _dateDebut!.month == debut.month &&
          _dateDebut!.day == debut.day &&
          _dateFin!.year == fin.year &&
          _dateFin!.month == fin.month &&
          _dateFin!.day == fin.day;

      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: () => _appliquerPeriode(debut, fin),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isActive ? const Color(0xFF2E7D32) : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isActive ? const Color(0xFF2E7D32) : Colors.grey.shade300,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                color: isActive ? Colors.white : Colors.grey.shade700,
              ),
            ),
          ),
        ),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historique des Transactions'),
        backgroundColor: const Color(0xFF2E7D32),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: _exporterExcel,
              icon: const Icon(Icons.file_download, color: Colors.white),
              label: const Text('Exporter Excel', style: TextStyle(color: Colors.white)),
            ),
          ),
        ],
      ),
      body: Obx(() {
        if (transactionController.isLoading.value) {
          return const Center(child: CircularProgressIndicator());
        }

        return Column(
          children: [
            // Filtres
            Container(
              padding: const EdgeInsets.all(16),
              color: Colors.grey.shade100,
              child: Column(
                children: [
                  // Périodes prédéfinies
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _buildPeriodeChips(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _selectDateDebut,
                          icon: const Icon(Icons.calendar_today),
                          label: Text(
                            _dateDebut == null ? 'Date début' : DateFormat('dd/MM/yyyy').format(_dateDebut!),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _selectDateFin,
                          icon: const Icon(Icons.calendar_today),
                          label: Text(
                            _dateFin == null ? 'Date fin' : DateFormat('dd/MM/yyyy').format(_dateFin!),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _typeFiltre,
                          decoration: const InputDecoration(
                            labelText: 'Type',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          items: const [
                            DropdownMenuItem(value: null, child: Text('Tous')),
                            DropdownMenuItem(value: 'recette', child: Text('Recettes')),
                            DropdownMenuItem(value: 'depense', child: Text('Dépenses')),
                          ],
                          onChanged: (value) {
                            setState(() {
                              _typeFiltre = value;
                              _categorieFiltre = null; // Reset catégorie
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: _resetFilters,
                          icon: const Icon(Icons.clear),
                          label: const Text('Réinitialiser'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Statistiques filtrées
            Container(
              padding: const EdgeInsets.all(16),
              color: Colors.white,
              child: Row(
                children: [
                  Expanded(
                    child: _buildStatChip('Recettes', _totalRecettes, Colors.green),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStatChip('Dépenses', _totalDepenses, Colors.red),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStatChip(
                      'Solde',
                      _soldeFiltre,
                      _soldeFiltre >= 0 ? Colors.green : Colors.red,
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            // Liste des transactions
            Expanded(
              child: _filteredTransactions.isEmpty
                  ? const Center(
                      child: Text('Aucune transaction trouvée'),
                    )
                  : ListView.separated(
                      itemCount: _filteredTransactions.length,
                      separatorBuilder: (context, index) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final transaction = _filteredTransactions[index];
                        return _buildTransactionTile(transaction);
                      },
                    ),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildStatChip(String label, double value, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            currencyFormat.format(value),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionTile(TransactionModel transaction) {
    final isRecette = transaction.type == 'recette';
    final categorie = isRecette ? transaction.categorieRecette : transaction.categorieDepense;
    final auteur = _usersMap[transaction.userId] ?? transaction.userId;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: isRecette ? Colors.green.shade100 : Colors.red.shade100,
        child: Icon(
          isRecette ? Icons.arrow_upward : Icons.arrow_downward,
          color: isRecette ? Colors.green : Colors.red,
        ),
      ),
      title: Text(
        transaction.description,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(DateFormat('dd/MM/yyyy à HH:mm').format(transaction.date)),
          if (categorie != null)
            Text(
              _getCategorieLabel(categorie),
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 12,
              ),
            ),
          Row(
            children: [
              Icon(Icons.person_outline, size: 12, color: Colors.grey.shade500),
              const SizedBox(width: 4),
              Text(
                auteur,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade500,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ],
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            currencyFormat.format(transaction.montant),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isRecette ? Colors.green : Colors.red,
              fontSize: 16,
            ),
          ),
          if (transaction.reference != null)
            Text(
              transaction.reference!,
              style: TextStyle(
                fontSize: 10,
                color: Colors.grey.shade600,
              ),
            ),
        ],
      ),
    );
  }

  String _getCategorieLabel(String categorie) {
    const labels = {
      // Recettes
      'expedition': 'Expédition',
      'livraison': 'Livraison',
      'retour': 'Retour',
      'courses': 'Courses',
      'stockage': 'Stockage',
      // Dépenses
      'transport': 'Transport',
      'salaires': 'Salaires',
      'loyer': 'Loyer',
      'carburant': 'Carburant',
      'internet': 'Internet',
      'electricite': 'Électricité',
      'autre': 'Autre',
    };
    return labels[categorie] ?? categorie;
  }
}
