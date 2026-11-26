import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:corex_shared/controllers/livraison_controller.dart';
import 'package:corex_shared/controllers/auth_controller.dart';
import 'package:corex_shared/models/livraison_model.dart';
import 'package:corex_shared/models/colis_model.dart';
import 'package:corex_shared/services/colis_service.dart';
import 'package:intl/intl.dart';

class MesLivraisonsScreen extends StatefulWidget {
  const MesLivraisonsScreen({super.key});

  @override
  State<MesLivraisonsScreen> createState() => _MesLivraisonsScreenState();
}

class _MesLivraisonsScreenState extends State<MesLivraisonsScreen> {
  final _searchController = TextEditingController();

  /// Période sélectionnée : toutes, aujourdhui, hier, 7jours, mois, perso
  String _periode = 'toutes';
  DateTimeRange? _periodePerso;

  /// Colis associés aux livraisons, indexés par colisId.
  final Map<String, ColisModel> _colisMap = {};
  bool _chargementColis = false;

  @override
  void initState() {
    super.initState();

    if (!Get.isRegistered<LivraisonController>()) {
      print('🔧 [MES_LIVRAISONS] Initialisation du LivraisonController');
      Get.put(LivraisonController());
    }
    if (!Get.isRegistered<ColisService>()) {
      Get.put(ColisService(), permanent: true);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => _recharger());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _recharger() async {
    final controller = Get.find<LivraisonController>();
    final authController = Get.find<AuthController>();

    print('🚚 [MES_LIVRAISONS] Coursier ID: ${authController.currentUser.value?.id}');
    print('🔄 [MES_LIVRAISONS] Rechargement des livraisons...');
    await controller.loadLivraisons();
    await _chargerColis();
  }

  /// Charge les colis des livraisons du coursier : le nom du client et la
  /// destination sont portés par le colis, pas par la livraison.
  Future<void> _chargerColis() async {
    final controller = Get.find<LivraisonController>();
    final authController = Get.find<AuthController>();
    final colisService = Get.find<ColisService>();

    final coursierId = authController.currentUser.value?.id;
    final ids = controller.livraisonsList
        .where((l) => l.coursierId == coursierId)
        .map((l) => l.colisId)
        .where((id) => id.isNotEmpty && !_colisMap.containsKey(id))
        .toSet();

    if (ids.isEmpty) return;

    if (mounted) setState(() => _chargementColis = true);

    for (final id in ids) {
      try {
        final colis = await colisService.getColisById(id);
        if (colis != null) _colisMap[id] = colis;
      } catch (e) {
        print('⚠️ [MES_LIVRAISONS] Colis $id introuvable: $e');
      }
    }

    if (mounted) setState(() => _chargementColis = false);
  }

  // ---------------------------------------------------------------------
  // Filtres
  // ---------------------------------------------------------------------

  bool _dansPeriode(DateTime date) {
    final maintenant = DateTime.now();
    final jour = DateTime(date.year, date.month, date.day);

    switch (_periode) {
      case 'aujourdhui':
        return jour == DateTime(maintenant.year, maintenant.month, maintenant.day);
      case 'hier':
        final hier = maintenant.subtract(const Duration(days: 1));
        return jour == DateTime(hier.year, hier.month, hier.day);
      case '7jours':
        return date.isAfter(maintenant.subtract(const Duration(days: 7)));
      case 'mois':
        return date.year == maintenant.year && date.month == maintenant.month;
      case 'perso':
        final plage = _periodePerso;
        if (plage == null) return true;
        final debut = DateTime(plage.start.year, plage.start.month, plage.start.day);
        final fin = DateTime(plage.end.year, plage.end.month, plage.end.day, 23, 59, 59);
        return !date.isBefore(debut) && !date.isAfter(fin);
      default:
        return true;
    }
  }

  bool _correspondRecherche(LivraisonModel livraison, ColisModel? colis) {
    final recherche = _searchController.text.trim().toLowerCase();
    if (recherche.isEmpty) return true;

    final champs = <String>[
      livraison.id,
      colis?.numeroSuivi ?? '',
      colis?.destinataireNom ?? '',
      colis?.destinataireTelephone ?? '',
      colis?.destinataireVille ?? '',
      colis?.destinataireQuartier ?? '',
      colis?.destinataireAdresse ?? '',
    ];

    return champs.any((v) => v.toLowerCase().contains(recherche));
  }

  String _labelPeriode() {
    switch (_periode) {
      case 'aujourdhui':
        return "Aujourd'hui";
      case 'hier':
        return 'Hier';
      case '7jours':
        return '7 derniers jours';
      case 'mois':
        return 'Ce mois';
      case 'perso':
        final plage = _periodePerso;
        if (plage == null) return 'Personnalisée';
        final f = DateFormat('dd/MM/yy');
        return '${f.format(plage.start)} - ${f.format(plage.end)}';
      default:
        return 'Toutes';
    }
  }

  Future<void> _choisirPeriodePerso() async {
    final maintenant = DateTime.now();
    final plage = await showDateRangePicker(
      context: context,
      firstDate: DateTime(maintenant.year - 2),
      lastDate: DateTime(maintenant.year + 1),
      initialDateRange: _periodePerso ??
          DateTimeRange(start: maintenant.subtract(const Duration(days: 7)), end: maintenant),
      helpText: 'Choisir une période',
      saveText: 'Valider',
    );

    if (plage != null) {
      setState(() {
        _periodePerso = plage;
        _periode = 'perso';
      });
    }
  }

  // ---------------------------------------------------------------------
  // Construction
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<LivraisonController>();
    final authController = Get.find<AuthController>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes Livraisons'),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            tooltip: 'Filtrer par statut',
            onPressed: () => _showFilterDialog(context, controller),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildBarreFiltres(),
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return const Center(child: CircularProgressIndicator());
              }

              // Livraisons du coursier connecté
              var livraisons = controller.livraisonsList
                  .where((l) => l.coursierId == authController.currentUser.value?.id)
                  .toList();

              final total = livraisons.length;

              // Statut (filtre existant de la barre d'action)
              if (controller.selectedStatutFilter.value != 'tous') {
                livraisons = livraisons
                    .where((l) => l.statut == controller.selectedStatutFilter.value)
                    .toList();
              }

              // Période
              livraisons = livraisons.where((l) => _dansPeriode(l.dateCreation)).toList();

              // Recherche
              livraisons = livraisons
                  .where((l) => _correspondRecherche(l, _colisMap[l.colisId]))
                  .toList();

              // Les plus récentes en premier
              livraisons.sort((a, b) => b.dateCreation.compareTo(a.dateCreation));

              if (livraisons.isEmpty) {
                return _buildEmptyState(aucuneLivraison: total == 0);
              }

              return RefreshIndicator(
                onRefresh: _recharger,
                child: Column(
                  children: [
                    _buildCompteur(livraisons.length, total),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        itemCount: livraisons.length,
                        itemBuilder: (context, index) {
                          final livraison = livraisons[index];
                          return _buildLivraisonCard(
                            livraison,
                            _colisMap[livraison.colisId],
                            controller,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildBarreFiltres() {
    const periodes = {
      'toutes': 'Toutes',
      'aujourdhui': "Aujourd'hui",
      'hier': 'Hier',
      '7jours': '7 derniers jours',
      'mois': 'Ce mois',
    };

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Recherche
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Rechercher un client, une ville, un n° de suivi...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),

          // Périodes
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ...periodes.entries.map((e) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: _periode == e.key,
                        selectedColor: const Color(0xFF2E7D32).withOpacity(0.15),
                        labelStyle: TextStyle(
                          color: _periode == e.key ? const Color(0xFF2E7D32) : Colors.black87,
                          fontWeight: _periode == e.key ? FontWeight.bold : FontWeight.normal,
                          fontSize: 13,
                        ),
                        onSelected: (_) => setState(() => _periode = e.key),
                      ),
                    )),
                // Période personnalisée
                ChoiceChip(
                  avatar: const Icon(Icons.date_range, size: 16),
                  label: Text(_periode == 'perso' ? _labelPeriode() : 'Personnalisée'),
                  selected: _periode == 'perso',
                  selectedColor: const Color(0xFF2E7D32).withOpacity(0.15),
                  labelStyle: TextStyle(
                    color: _periode == 'perso' ? const Color(0xFF2E7D32) : Colors.black87,
                    fontWeight: _periode == 'perso' ? FontWeight.bold : FontWeight.normal,
                    fontSize: 13,
                  ),
                  onSelected: (_) => _choisirPeriodePerso(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompteur(int affichees, int total) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Text(
            affichees == total
                ? '$total livraison${total > 1 ? 's' : ''}'
                : '$affichees sur $total livraisons',
            style: TextStyle(color: Colors.grey[600], fontSize: 13),
          ),
          const Spacer(),
          if (_chargementColis)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({required bool aucuneLivraison}) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            aucuneLivraison ? Icons.local_shipping_outlined : Icons.search_off,
            size: 100,
            color: Colors.grey[300],
          ),
          const SizedBox(height: 16),
          Text(
            aucuneLivraison
                ? 'Aucune livraison assignée'
                : 'Aucune livraison pour ces filtres',
            style: TextStyle(fontSize: 18, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  Widget _buildLivraisonCard(
    LivraisonModel livraison,
    ColisModel? colis,
    LivraisonController controller,
  ) {
    final statutColor = _getStatutColor(livraison.statut);
    final statutIcon = _getStatutIcon(livraison.statut);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => Get.toNamed('/livraison/details', arguments: livraison),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: statutColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(statutIcon, color: statutColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          colis?.numeroSuivi ?? 'Livraison #${livraison.id.substring(0, 8)}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _getStatutLabel(livraison.statut),
                          style: TextStyle(color: statutColor, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  _buildActionButton(livraison, controller),
                ],
              ),
              const Divider(height: 24),

              // Client et destination (portés par le colis)
              if (colis != null) ...[
                _buildInfoRow(
                  Icons.person,
                  'Client',
                  colis.destinataireTelephone.isEmpty
                      ? colis.destinataireNom
                      : '${colis.destinataireNom} · ${colis.destinataireTelephone}',
                ),
                const SizedBox(height: 8),
                _buildInfoRow(Icons.place, 'Destination', _destination(colis)),
                const SizedBox(height: 8),
              ] else if (_chargementColis) ...[
                _buildInfoRow(Icons.person, 'Client', 'Chargement...'),
                const SizedBox(height: 8),
              ],

              _buildInfoRow(
                Icons.calendar_today,
                'Créée le',
                DateFormat('dd/MM/yyyy à HH:mm').format(livraison.dateCreation),
              ),
              if (livraison.heureDepart != null) ...[
                const SizedBox(height: 8),
                _buildInfoRow(
                  Icons.access_time,
                  'Départ',
                  DateFormat('HH:mm').format(livraison.heureDepart!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Adresse de livraison lisible : quartier, adresse puis ville.
  String _destination(ColisModel colis) {
    final parties = <String>[
      if (colis.destinataireQuartier != null && colis.destinataireQuartier!.isNotEmpty)
        colis.destinataireQuartier!,
      if (colis.destinataireAdresse.isNotEmpty) colis.destinataireAdresse,
      if (colis.destinataireVille.isNotEmpty) colis.destinataireVille,
    ];
    return parties.isEmpty ? 'Non renseignée' : parties.join(', ');
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: Colors.grey[600]),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(color: Colors.grey[600], fontSize: 13),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton(LivraisonModel livraison, LivraisonController controller) {
    if (livraison.statut == 'enAttente') {
      return ElevatedButton.icon(
        onPressed: () => _demarrerTournee(livraison, controller),
        icon: const Icon(Icons.play_arrow, size: 18),
        label: const Text('Démarrer'),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF2E7D32),
          foregroundColor: Colors.white,
        ),
      );
    } else if (livraison.statut == 'enCours') {
      return ElevatedButton.icon(
        onPressed: () => Get.toNamed('/livraison/details', arguments: livraison),
        icon: const Icon(Icons.check, size: 18),
        label: const Text('Terminer'),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF2E7D32),
          foregroundColor: Colors.white,
        ),
      );
    }
    return const SizedBox.shrink();
  }

  void _demarrerTournee(LivraisonModel livraison, LivraisonController controller) {
    Get.dialog(
      AlertDialog(
        title: const Text('Démarrer la tournée'),
        content: const Text('Confirmez-vous le départ pour cette livraison ?'),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              Get.back();
              await controller.demarrerTournee(livraison.id);
            },
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
  }

  void _showFilterDialog(BuildContext context, LivraisonController controller) {
    const statuts = {
      'tous': 'Toutes',
      'enAttente': 'En attente',
      'enCours': 'En cours',
      'livree': 'Livrées',
      'echec': 'Échec',
    };

    Get.dialog(
      AlertDialog(
        title: const Text('Filtrer par statut'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: statuts.entries
              .map((e) => ListTile(
                    title: Text(e.value),
                    leading: Radio<String>(
                      value: e.key,
                      groupValue: controller.selectedStatutFilter.value,
                      onChanged: (value) {
                        controller.selectedStatutFilter.value = value!;
                        Get.back();
                      },
                    ),
                  ))
              .toList(),
        ),
      ),
    );
  }

  Color _getStatutColor(String statut) {
    switch (statut) {
      case 'enAttente':
        return Colors.orange;
      case 'enCours':
        return Colors.blue;
      case 'livree':
        return Colors.green;
      case 'echec':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatutIcon(String statut) {
    switch (statut) {
      case 'enAttente':
        return Icons.schedule;
      case 'enCours':
        return Icons.local_shipping;
      case 'livree':
        return Icons.check_circle;
      case 'echec':
        return Icons.error;
      default:
        return Icons.help;
    }
  }

  String _getStatutLabel(String statut) {
    switch (statut) {
      case 'enAttente':
        return 'En attente';
      case 'enCours':
        return 'En cours';
      case 'livree':
        return 'Livrée';
      case 'echec':
        return 'Échec';
      default:
        return statut;
    }
  }
}
