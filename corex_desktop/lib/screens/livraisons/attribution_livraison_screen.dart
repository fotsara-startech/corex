import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:corex_shared/controllers/auth_controller.dart';
import 'package:corex_shared/controllers/livraison_controller.dart';
import 'package:corex_shared/models/colis_model.dart';
import 'package:corex_shared/models/livraison_model.dart';
import 'package:corex_shared/constants/app_constants.dart';
import 'package:corex_shared/models/user_model.dart';
import 'package:corex_shared/services/colis_service.dart';
import 'package:corex_shared/services/user_service.dart';
import 'package:corex_shared/services/livraison_service.dart';
import 'package:corex_shared/services/zone_service.dart';
import 'package:corex_shared/constants/types_livraison.dart';
import 'package:corex_shared/constants/statuts_colis.dart';
import 'package:corex_shared/utils/safe_snackbar.dart';

class AttributionLivraisonScreen extends StatefulWidget {
  const AttributionLivraisonScreen({super.key});

  @override
  State<AttributionLivraisonScreen> createState() => _AttributionLivraisonScreenState();
}

class _AttributionLivraisonScreenState extends State<AttributionLivraisonScreen> {
  // Services et controllers - récupérés de manière lazy
  ColisService get _colisService => Get.find<ColisService>();
  UserService get _userService => Get.find<UserService>();
  AuthController get _authController => Get.find<AuthController>();
  LivraisonController get _livraisonController => Get.find<LivraisonController>();
  ZoneService get _zoneService => Get.find<ZoneService>();

  List<ColisModel> _colisALivrer = [];
  List<UserModel> _coursiers = [];
  List<ColisModel> _filteredColis = [];
  bool _isLoading = true;
  String _selectedZone = 'tous';
  final Set<String> _zones = {'tous'};
  // zoneId -> nom de la zone, pour ne jamais afficher l'UUID brut à l'écran.
  final Map<String, String> _zoneNoms = {};
  // colisId des colis ayant une livraison ACTIVE (enAttente/enCours) en ce
  // moment. Un colis peut avoir plusieurs livraisons sur sa durée de vie
  // (expédition, récupération, livraison finale) : seule une livraison
  // encore active signifie qu'une attribution est en cours pour ce colis.
  Set<String> _colisIdsAvecLivraison = {};

  // Nouveaux filtres
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedPeriode = 'tous';
  DateTime? _dateDebut;
  DateTime? _dateFin;
  // Par défaut on ne montre que les colis pas encore attribués à un
  // coursier : c'est ce qui intéresse un agent sur cet écran.
  String _selectedAttribution = 'non_attribue';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Vérifier que les services sont disponibles avant de charger les données
    _ensureServicesAndLoadData();
  }

  Future<void> _ensureServicesAndLoadData() async {
    try {
      // Vérifier que les services essentiels sont disponibles
      if (!Get.isRegistered<ColisService>()) {
        Get.put(ColisService(), permanent: true);
      }
      if (!Get.isRegistered<UserService>()) {
        Get.put(UserService(), permanent: true);
      }
      if (!Get.isRegistered<LivraisonService>()) {
        Get.put(LivraisonService(), permanent: true);
      }
      if (!Get.isRegistered<LivraisonController>()) {
        Get.put(LivraisonController(), permanent: true);
      }
      if (!Get.isRegistered<ZoneService>()) {
        Get.put(ZoneService(), permanent: true);
      }

      // Attendre un peu pour s'assurer que tout est prêt
      await Future.delayed(const Duration(milliseconds: 100));

      await _loadData();
    } catch (e) {
      print('❌ [ATTRIBUTION] Erreur initialisation: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        safeSnackbar(
          'Erreur',
          'Impossible d\'initialiser les services: $e',
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 3),
        );
      }
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;

    setState(() => _isLoading = true);
    try {
      final user = _authController.currentUser.value;
      if (user == null || user.agenceId == null) {
        if (mounted) {
          safeSnackbar(
            'Erreur',
            'Utilisateur non connecté ou sans agence',
            snackPosition: SnackPosition.BOTTOM,
            duration: const Duration(seconds: 3),
          );
        }
        return;
      }

      // Charger tous les colis de l'agence, sauf ceux dans un statut qui ne
      // peut pas (ou plus) être attribué à un coursier :
      // - collecte : le colis n'est pas encore enregistré (pas de numéro de
      //   suivi ni de tarif définitif), il n'est pas prêt pour l'attribution ;
      // - enCoursLivraison, livre, retire, retourne : statuts terminaux (ou
      //   gérés par un autre écran, ex. les retours), déjà traités.
      const statutsExclus = {
        StatutsColis.collecte,
        StatutsColis.enCoursLivraison,
        StatutsColis.livre,
        StatutsColis.retire,
        StatutsColis.retourne,
      };
      final allColis = await _colisService.getColisByAgence(user.agenceId!);
      _colisALivrer = allColis.where((c) => !statutsExclus.contains(c.statut)).toList();

      // Extraire les zones
      for (var colis in _colisALivrer) {
        if (colis.zoneId != null && colis.zoneId!.isNotEmpty) {
          _zones.add(colis.zoneId!);
        }
      }

      // Charger les noms de zone de l'agence pour ne jamais afficher l'UUID
      // brut à l'écran.
      final zones = await _zoneService.getZonesByAgence(user.agenceId!);
      _zoneNoms
        ..clear()
        ..addEntries(zones.map((z) => MapEntry(z.id, z.nom)));

      // Charger les coursiers actifs de l'agence
      final allUsers = await _userService.getUsersByAgence(user.agenceId!);
      _coursiers = allUsers.where((u) => (u.role == 'coursier' || u.role == 'chef_coursier') && u.isActive).toList();

      // Recharger les livraisons de l'agence pour savoir quels colis sont
      // actuellement pris en charge par un coursier. On ne retient que les
      // livraisons encore actives (enAttente/enCours) : un colis peut avoir
      // plusieurs livraisons sur sa durée de vie (expédition, récupération,
      // livraison finale), donc une ancienne livraison déjà terminée
      // (livree/echec) ne doit pas empêcher une nouvelle attribution pour
      // l'étape suivante.
      await _livraisonController.loadLivraisons();
      _colisIdsAvecLivraison = _livraisonController.livraisonsList
          .where((l) => l.statut == 'enAttente' || l.statut == 'enCours')
          .map((l) => l.colisId)
          .toSet();

      _applyFilters();
    } catch (e) {
      print('❌ [ATTRIBUTION] Erreur chargement: $e');
      if (mounted) {
        safeSnackbar(
          'Erreur',
          'Impossible de charger les données: $e',
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 3),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  bool _estAttribue(ColisModel colis) {
    // colis.coursierId n'est volontairement pas utilisé ici : il garde la
    // trace du dernier coursier assigné sur N'IMPORTE QUELLE étape passée
    // (expédition, récupération, livraison finale) et reste donc renseigné
    // même une fois cette étape terminée. Seule une livraison encore active
    // (_colisIdsAvecLivraison) signifie qu'une attribution est vraiment en
    // cours pour ce colis.
    return _colisIdsAvecLivraison.contains(colis.id);
  }

  void _applyFilters() {
    setState(() {
      var filtered = _colisALivrer;

      // Filtre par zone
      if (_selectedZone != 'tous') {
        filtered = filtered.where((c) => c.zoneId == _selectedZone).toList();
      }

      // Filtre par statut d'attribution
      if (_selectedAttribution == 'non_attribue') {
        filtered = filtered.where((c) => !_estAttribue(c)).toList();
      } else if (_selectedAttribution == 'attribue') {
        filtered = filtered.where((c) => _estAttribue(c)).toList();
      }

      // Filtre par recherche (numéro de suivi, destinataire, téléphone)
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        filtered = filtered.where((c) {
          return c.numeroSuivi.toLowerCase().contains(query) ||
              c.destinataireNom.toLowerCase().contains(query) ||
              c.destinataireTelephone.contains(query) ||
              (c.destinataireAdresse.toLowerCase().contains(query));
        }).toList();
      }

      // Filtre par période
      if (_selectedPeriode != 'tous') {
        final now = DateTime.now();
        DateTime? debut;
        DateTime? fin = DateTime(now.year, now.month, now.day, 23, 59, 59);

        switch (_selectedPeriode) {
          case 'aujourd_hui':
            debut = DateTime(now.year, now.month, now.day);
            break;
          case 'hier':
            final hier = now.subtract(const Duration(days: 1));
            debut = DateTime(hier.year, hier.month, hier.day);
            fin = DateTime(hier.year, hier.month, hier.day, 23, 59, 59);
            break;
          case 'cette_semaine':
            debut = now.subtract(Duration(days: now.weekday - 1));
            debut = DateTime(debut.year, debut.month, debut.day);
            break;
          case 'ce_mois':
            debut = DateTime(now.year, now.month, 1);
            break;
          case 'personnalise':
            debut = _dateDebut;
            fin = _dateFin;
            break;
        }

        if (debut != null) {
          filtered = filtered.where((c) {
            // Utiliser dateEnregistrement en priorité, sinon dateCollecte
            final dateReference = c.dateEnregistrement ?? c.dateCollecte;
            if (fin != null) {
              return dateReference.isAfter(debut!) && dateReference.isBefore(fin);
            }
            return dateReference.isAfter(debut!);
          }).toList();
        }
      }

      // Tri par date (plus récent en premier)
      // Utiliser dateEnregistrement en priorité, sinon dateCollecte
      filtered.sort((a, b) {
        final dateA = a.dateEnregistrement ?? a.dateCollecte;
        final dateB = b.dateEnregistrement ?? b.dateCollecte;
        return dateB.compareTo(dateA);
      });

      _filteredColis = filtered;
    });
  }

  /// Vrai si le colis ne peut pas etre attribue AVEC CE TYPE faute de zone.
  ///
  /// Seule une livraison finale a domicile exige une zone (elle fixe le tarif
  /// de la remise chez le destinataire). Une expedition vers une agence de
  /// transport, ou une recuperation, n'en a pas besoin : un colis sans zone
  /// reste donc expediable. Regle partagee avec le controleur
  /// (`LivraisonModel.zoneRequise`), qui la verifie a l'attribution.
  bool _zoneManquante(ColisModel colis, String typeLivraison) {
    final sansZone = colis.zoneId == null || colis.zoneId!.isEmpty;
    return sansZone &&
        LivraisonModel.zoneRequise(modeLivraison: colis.modeLivraison, typeLivraison: typeLivraison);
  }

  static const String _messageZoneManquante =
      'Zone non définie : seule une expédition ou une récupération peut être attribuée. '
      'Une livraison finale à domicile exige une zone.';

  /// Libelle de zone affiche sur la carte du colis.
  String _libelleZone(ColisModel colis) {
    final zoneId = colis.zoneId;
    if (zoneId == null || zoneId.isEmpty) {
      return colis.modeLivraison == AppConstants.modeDomicile ? 'Zone non définie' : LivraisonModel.zoneHorsZone;
    }
    return _zoneNoms[zoneId] ?? zoneId;
  }

  void _showAttributionDialog(ColisModel colis) {
    UserModel? selectedCoursier;
    String selectedTypeLivraison = TypesLivraison.livraisonFinale;
    bool paiementALaLivraison = false;
    final montantController = TextEditingController(text: colis.montantTarif.toStringAsFixed(0));

    // Le controleur est libere une seule fois, quand la boite de dialogue est
    // reellement fermee. Le liberer dans onPressed le detruit alors que le
    // TextField est encore affiche pendant l'animation de fermeture, d'ou
    // "A TextEditingController was used after being disposed".
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Attribuer une livraison'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Colis: ${colis.numeroSuivi}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.blue[100],
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Statut actuel: ${colis.statut}',
                      style: TextStyle(fontSize: 12, color: Colors.blue[900]),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Destinataire: ${colis.destinataireNom}'),
                  Text('Téléphone: ${colis.destinataireTelephone}'),
                  Text('Adresse: ${colis.destinataireAdresse}'),
                  if (colis.destinataireQuartier != null) Text('Quartier: ${colis.destinataireQuartier}'),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 8),
                  const Text('Type de livraison:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: selectedTypeLivraison,
                    decoration: const InputDecoration(
                      labelText: 'Type',
                      border: OutlineInputBorder(),
                    ),
                    isExpanded: true,
                    // Le champ ferme n'a qu'une ligne de haut : on n'y affiche
                    // que l'icone et le libelle. La description sur 2 lignes
                    // reste visible dans la liste deroulante ouverte (items).
                    selectedItemBuilder: (context) => TypesLivraison.all.map((type) {
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(TypesLivraison.getIcon(type), style: const TextStyle(fontSize: 18)),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              TypesLivraison.getLibelle(type),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                    items: TypesLivraison.all.map((type) {
                      return DropdownMenuItem(
                        value: type,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(TypesLivraison.getIcon(type), style: const TextStyle(fontSize: 20)),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    TypesLivraison.getLibelle(type),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    TypesLivraison.getDescription(type),
                                    style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 2,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setDialogState(() {
                        selectedTypeLivraison = value ?? TypesLivraison.livraisonFinale;
                      });
                    },
                  ),
                  if (_zoneManquante(colis, selectedTypeLivraison)) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Ce colis n\'a pas de zone : une livraison finale à domicile est impossible. '
                      'Choisissez « ${TypesLivraison.getLibelle(TypesLivraison.expedition)} » '
                      'ou définissez d\'abord la zone.',
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Text('Sélectionner un coursier:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<UserModel>(
                    value: selectedCoursier,
                    decoration: const InputDecoration(
                      labelText: 'Coursier',
                      border: OutlineInputBorder(),
                    ),
                    items: _coursiers.map((coursier) {
                      return DropdownMenuItem(
                        value: coursier,
                        child: Text(coursier.nomComplet),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setDialogState(() {
                        selectedCoursier = value;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    title: const Text('Paiement à la livraison (COD)'),
                    subtitle: const Text('Le coursier collectera le paiement lors de la livraison'),
                    value: paiementALaLivraison,
                    onChanged: (value) {
                      setDialogState(() {
                        paiementALaLivraison = value ?? false;
                      });
                    },
                    contentPadding: EdgeInsets.zero,
                  ),
                  if (paiementALaLivraison) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: montantController,
                      decoration: const InputDecoration(
                        labelText: 'Montant à collecter (FCFA)',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.attach_money),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: (selectedCoursier == null || _zoneManquante(colis, selectedTypeLivraison))
                  ? null
                  : () async {
                      final montant = paiementALaLivraison ? double.tryParse(montantController.text) : null;
                      if (paiementALaLivraison && (montant == null || montant <= 0)) {
                        safeSnackbar(
                          'Erreur',
                          'Veuillez saisir un montant valide',
                          snackPosition: SnackPosition.BOTTOM,
                          duration: const Duration(seconds: 3),
                        );
                        return;
                      }
                      // Navigator.pop et non Get.back() : Get.back() ferme
                      // d'abord le snackbar courant et n'enleve pas la boite de
                      // dialogue si GetX croit qu'un snackbar est encore ouvert.
                      Navigator.pop(context);
                      await _attribuerLivraison(
                        colis,
                        selectedCoursier!,
                        typeLivraison: selectedTypeLivraison,
                        paiementALaLivraison: paiementALaLivraison,
                        montantACollecte: montant,
                      );
                    },
              child: const Text('Attribuer'),
            ),
          ],
        ),
      ),
    ).then((_) => montantController.dispose());
  }

  Future<void> _attribuerLivraison(
    ColisModel colis,
    UserModel coursier, {
    required String typeLivraison,
    bool paiementALaLivraison = false,
    double? montantACollecte,
  }) async {
    try {
      await _livraisonController.attribuerLivraison(
        colis: colis,
        coursier: coursier,
        typeLivraison: typeLivraison,
        paiementALaLivraison: paiementALaLivraison,
        montantACollecte: montantACollecte,
      );
      await _loadData();
    } catch (e) {
      // Le controller a déjà tenté un safeSnackbar, mais celui-ci ne fait
      // rien si l'Overlay GetX n'est pas prêt (cas fréquent juste après la
      // fermeture de la boîte de dialogue d'attribution) : sans ce relais,
      // l'échec est totalement silencieux pour l'utilisateur. On affiche
      // donc aussi l'erreur via le ScaffoldMessenger de cet écran, qui reste
      // toujours monté.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Impossible d\'attribuer la livraison: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Attribution des Livraisons'),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualiser',
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildFilters(),
                Expanded(child: _buildColisList()),
              ],
            ),
    );
  }

  Widget _buildFilters() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 600;
        final isTablet = constraints.maxWidth >= 600 && constraints.maxWidth < 900;

        return Container(
          padding: const EdgeInsets.all(16),
          color: Colors.grey[100],
          child: Column(
            children: [
              // Barre de recherche
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Rechercher par numéro, destinataire, téléphone...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                              _applyFilters();
                            });
                          },
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value;
                    _applyFilters();
                  });
                },
              ),
              const SizedBox(height: 12),
              // Filtres - Responsive
              if (isMobile) _buildMobileFilters() else if (isTablet) _buildTabletFilters() else _buildDesktopFilters(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMobileFilters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filtre par zone
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: Row(
            children: [
              const Icon(Icons.location_on, size: 16),
              const SizedBox(width: 8),
              const Text('Zone:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButton<String>(
                  value: _selectedZone,
                  isExpanded: true,
                  underline: const SizedBox(),
                  items: _zones.map((zone) {
                    return DropdownMenuItem(
                      value: zone,
                      child: Text(zone == 'tous' ? 'Toutes' : (_zoneNoms[zone] ?? zone)),
                    );
                  }).toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedZone = value ?? 'tous';
                      _applyFilters();
                    });
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Filtre par statut d'attribution
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: Row(
            children: [
              const Icon(Icons.assignment_ind, size: 16),
              const SizedBox(width: 8),
              const Text('Attribution:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButton<String>(
                  value: _selectedAttribution,
                  isExpanded: true,
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 'non_attribue', child: Text('Non attribués')),
                    DropdownMenuItem(value: 'attribue', child: Text('Attribués')),
                    DropdownMenuItem(value: 'tous', child: Text('Tous')),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedAttribution = value ?? 'non_attribue';
                      _applyFilters();
                    });
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Filtre par période
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: Row(
            children: [
              const Icon(Icons.calendar_today, size: 16),
              const SizedBox(width: 8),
              const Text('Période:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButton<String>(
                  value: _selectedPeriode,
                  isExpanded: true,
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 'tous', child: Text('Toutes')),
                    DropdownMenuItem(value: 'aujourd_hui', child: Text('Aujourd\'hui')),
                    DropdownMenuItem(value: 'hier', child: Text('Hier')),
                    DropdownMenuItem(value: 'cette_semaine', child: Text('Cette semaine')),
                    DropdownMenuItem(value: 'ce_mois', child: Text('Ce mois')),
                    DropdownMenuItem(value: 'personnalise', child: Text('Personnalisé')),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _selectedPeriode = value ?? 'tous';
                      if (_selectedPeriode == 'personnalise') {
                        _showDateRangePicker();
                      } else {
                        _dateDebut = null;
                        _dateFin = null;
                        _applyFilters();
                      }
                    });
                  },
                ),
              ),
            ],
          ),
        ),
        if (_selectedPeriode == 'personnalise' && _dateDebut != null && _dateFin != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.blue[50],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue[200]!),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_dateDebut!.day}/${_dateDebut!.month}/${_dateDebut!.year} - ${_dateFin!.day}/${_dateFin!.month}/${_dateFin!.year}',
                    style: TextStyle(color: Colors.blue[900], fontSize: 12),
                  ),
                ),
                InkWell(
                  onTap: () {
                    setState(() {
                      _dateDebut = null;
                      _dateFin = null;
                      _selectedPeriode = 'tous';
                      _applyFilters();
                    });
                  },
                  child: Icon(Icons.close, size: 16, color: Colors.blue[900]),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        // Compteur
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.green[50],
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.green[200]!),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.inventory_2, size: 20, color: Colors.green[700]),
              const SizedBox(width: 8),
              Text(
                '${_filteredColis.length} colis',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.green[900],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTabletFilters() {
    return Column(
      children: [
        Row(
          children: [
            // Filtre par zone
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: Row(
                  children: [
                    const Text('Zone:', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButton<String>(
                        value: _selectedZone,
                        isExpanded: true,
                        underline: const SizedBox(),
                        items: _zones.map((zone) {
                          return DropdownMenuItem(
                            value: zone,
                            child: Text(zone == 'tous' ? 'Toutes' : (_zoneNoms[zone] ?? zone)),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() {
                            _selectedZone = value ?? 'tous';
                            _applyFilters();
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Filtre par statut d'attribution
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: Row(
                  children: [
                    const Text('Attribution:', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButton<String>(
                        value: _selectedAttribution,
                        isExpanded: true,
                        underline: const SizedBox(),
                        items: const [
                          DropdownMenuItem(value: 'non_attribue', child: Text('Non attribués')),
                          DropdownMenuItem(value: 'attribue', child: Text('Attribués')),
                          DropdownMenuItem(value: 'tous', child: Text('Tous')),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _selectedAttribution = value ?? 'non_attribue';
                            _applyFilters();
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            // Filtre par période
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: Row(
                  children: [
                    const Text('Période:', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButton<String>(
                        value: _selectedPeriode,
                        isExpanded: true,
                        underline: const SizedBox(),
                        items: const [
                          DropdownMenuItem(value: 'tous', child: Text('Toutes')),
                          DropdownMenuItem(value: 'aujourd_hui', child: Text('Aujourd\'hui')),
                          DropdownMenuItem(value: 'hier', child: Text('Hier')),
                          DropdownMenuItem(value: 'cette_semaine', child: Text('Cette semaine')),
                          DropdownMenuItem(value: 'ce_mois', child: Text('Ce mois')),
                          DropdownMenuItem(value: 'personnalise', child: Text('Personnalisé')),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _selectedPeriode = value ?? 'tous';
                            if (_selectedPeriode == 'personnalise') {
                              _showDateRangePicker();
                            } else {
                              _dateDebut = null;
                              _dateFin = null;
                              _applyFilters();
                            }
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (_selectedPeriode == 'personnalise' && _dateDebut != null && _dateFin != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.blue[50],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue[200]!),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${_dateDebut!.day}/${_dateDebut!.month}/${_dateDebut!.year} - ${_dateFin!.day}/${_dateFin!.month}/${_dateFin!.year}',
                  style: TextStyle(color: Colors.blue[900], fontSize: 12),
                ),
                InkWell(
                  onTap: () {
                    setState(() {
                      _dateDebut = null;
                      _dateFin = null;
                      _selectedPeriode = 'tous';
                      _applyFilters();
                    });
                  },
                  child: Icon(Icons.close, size: 16, color: Colors.blue[900]),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        // Compteur
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.green[50],
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.green[200]!),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.inventory_2, size: 20, color: Colors.green[700]),
              const SizedBox(width: 8),
              Text(
                '${_filteredColis.length} colis',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.green[900],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopFilters() {
    return Row(
      children: [
        // Filtre par zone
        const Text('Zone:', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: DropdownButton<String>(
            value: _selectedZone,
            underline: const SizedBox(),
            items: _zones.map((zone) {
              return DropdownMenuItem(
                value: zone,
                child: Text(zone == 'tous' ? 'Toutes' : (_zoneNoms[zone] ?? zone)),
              );
            }).toList(),
            onChanged: (value) {
              setState(() {
                _selectedZone = value ?? 'tous';
                _applyFilters();
              });
            },
          ),
        ),
        const SizedBox(width: 24),
        // Filtre par statut d'attribution
        const Text('Attribution:', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: DropdownButton<String>(
            value: _selectedAttribution,
            underline: const SizedBox(),
            items: const [
              DropdownMenuItem(value: 'non_attribue', child: Text('Non attribués')),
              DropdownMenuItem(value: 'attribue', child: Text('Attribués')),
              DropdownMenuItem(value: 'tous', child: Text('Tous')),
            ],
            onChanged: (value) {
              setState(() {
                _selectedAttribution = value ?? 'non_attribue';
                _applyFilters();
              });
            },
          ),
        ),
        const SizedBox(width: 24),
        // Filtre par période
        const Text('Période:', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: DropdownButton<String>(
            value: _selectedPeriode,
            underline: const SizedBox(),
            items: const [
              DropdownMenuItem(value: 'tous', child: Text('Toutes')),
              DropdownMenuItem(value: 'aujourd_hui', child: Text('Aujourd\'hui')),
              DropdownMenuItem(value: 'hier', child: Text('Hier')),
              DropdownMenuItem(value: 'cette_semaine', child: Text('Cette semaine')),
              DropdownMenuItem(value: 'ce_mois', child: Text('Ce mois')),
              DropdownMenuItem(value: 'personnalise', child: Text('Personnalisé')),
            ],
            onChanged: (value) {
              setState(() {
                _selectedPeriode = value ?? 'tous';
                if (_selectedPeriode == 'personnalise') {
                  _showDateRangePicker();
                } else {
                  _dateDebut = null;
                  _dateFin = null;
                  _applyFilters();
                }
              });
            },
          ),
        ),
        if (_selectedPeriode == 'personnalise' && _dateDebut != null && _dateFin != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.blue[50],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue[200]!),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${_dateDebut!.day}/${_dateDebut!.month}/${_dateDebut!.year} - ${_dateFin!.day}/${_dateFin!.month}/${_dateFin!.year}',
                  style: TextStyle(color: Colors.blue[900], fontSize: 12),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () {
                    setState(() {
                      _dateDebut = null;
                      _dateFin = null;
                      _selectedPeriode = 'tous';
                      _applyFilters();
                    });
                  },
                  child: Icon(Icons.close, size: 16, color: Colors.blue[900]),
                ),
              ],
            ),
          ),
        ],
        const Spacer(),
        // Compteur
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.green[50],
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.green[200]!),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.inventory_2, size: 20, color: Colors.green[700]),
              const SizedBox(width: 8),
              Text(
                '${_filteredColis.length} colis',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.green[900],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showDateRangePicker() async {
    final now = DateTime.now();
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: _dateDebut != null && _dateFin != null
          ? DateTimeRange(start: _dateDebut!, end: _dateFin!)
          : DateTimeRange(
              start: DateTime(now.year, now.month, 1),
              end: now,
            ),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: Colors.green,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _dateDebut = picked.start;
        _dateFin = DateTime(
          picked.end.year,
          picked.end.month,
          picked.end.day,
          23,
          59,
          59,
        );
        _applyFilters();
      });
    } else {
      // Si l'utilisateur annule, revenir à "tous"
      setState(() {
        _selectedPeriode = 'tous';
        _dateDebut = null;
        _dateFin = null;
        _applyFilters();
      });
    }
  }

  Widget _buildColisList() {
    if (_filteredColis.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text('Aucun colis à livrer', style: TextStyle(fontSize: 18, color: Colors.grey)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _filteredColis.length,
      itemBuilder: (context, index) {
        final colis = _filteredColis[index];
        return _buildColisCard(colis);
      },
    );
  }

  Widget _buildColisCard(ColisModel colis) {
    // Formater la date (utiliser dateEnregistrement en priorité, sinon dateCollecte)
    final dateReference = colis.dateEnregistrement ?? colis.dateCollecte;
    final dateStr =
        '${dateReference.day.toString().padLeft(2, '0')}/${dateReference.month.toString().padLeft(2, '0')}/${dateReference.year} ${dateReference.hour.toString().padLeft(2, '0')}:${dateReference.minute.toString().padLeft(2, '0')}';

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 600;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: isMobile
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Text(
                            colis.numeroSuivi,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.orange[100],
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              _libelleZone(colis),
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.orange[900],
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.blue[100],
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              colis.statut,
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.blue[900],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        colis.dateEnregistrement != null ? 'Enregistré le: $dateStr' : 'Collecté le: $dateStr',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey[600],
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('Destinataire: ${colis.destinataireNom}'),
                      Text('Téléphone: ${colis.destinataireTelephone}'),
                      Text('Adresse: ${colis.destinataireAdresse}'),
                      if (colis.destinataireQuartier != null) Text('Quartier: ${colis.destinataireQuartier}'),
                      const SizedBox(height: 4),
                      Text(
                        colis.poids != null ? 'Contenu: ${colis.contenu} (${colis.poids} kg)' : 'Contenu: ${colis.contenu}',
                        style: TextStyle(color: Colors.grey[600], fontSize: 12),
                      ),
                      if (colis.valeurDeclaree != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Valeur: ${colis.valeurDeclaree!.toStringAsFixed(0)} FCFA',
                          style: TextStyle(color: Colors.grey[600], fontSize: 12),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (_zoneManquante(colis, TypesLivraison.livraisonFinale))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            _messageZoneManquante,
                            style: TextStyle(color: Colors.orange[900], fontSize: 12),
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () => _showAttributionDialog(colis),
                          icon: const Icon(Icons.person_add),
                          label: const Text('Attribuer'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  colis.numeroSuivi,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.orange[100],
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    _libelleZone(colis),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.orange[900],
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.blue[100],
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    colis.statut,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.blue[900],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              colis.dateEnregistrement != null ? 'Enregistré le: $dateStr' : 'Collecté le: $dateStr',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey[600],
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text('Destinataire: ${colis.destinataireNom}'),
                            Text('Téléphone: ${colis.destinataireTelephone}'),
                            Text('Adresse: ${colis.destinataireAdresse}'),
                            if (colis.destinataireQuartier != null) Text('Quartier: ${colis.destinataireQuartier}'),
                            const SizedBox(height: 4),
                            Text(
                              colis.poids != null ? 'Contenu: ${colis.contenu} (${colis.poids} kg)' : 'Contenu: ${colis.contenu}',
                              style: TextStyle(color: Colors.grey[600], fontSize: 12),
                            ),
                            if (colis.valeurDeclaree != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Valeur: ${colis.valeurDeclaree!.toStringAsFixed(0)} FCFA',
                                style: TextStyle(color: Colors.grey[600], fontSize: 12),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Tooltip(
                        message: _zoneManquante(colis, TypesLivraison.livraisonFinale) ? _messageZoneManquante : '',
                        child: ElevatedButton.icon(
                          onPressed: () => _showAttributionDialog(colis),
                          icon: const Icon(Icons.person_add),
                          label: const Text('Attribuer'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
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
}
