import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:corex_shared/controllers/suivi_controller.dart';
import 'package:corex_shared/models/colis_model.dart';
import 'package:corex_shared/constants/app_constants.dart';
import 'package:corex_shared/services/user_service.dart';
import 'package:corex_shared/widgets/pied_liste_pagine.dart';
import 'package:intl/intl.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../utils/telechargement_fichier.dart';
import 'details_colis_screen.dart';
import 'package:corex_shared/utils/safe_snackbar.dart';

class SuiviColisScreen extends StatelessWidget {
  const SuiviColisScreen({super.key});

  /// Affiche un snackbar de manière sécurisée sans crasher si l'Overlay n'est pas disponible
  void _showSafeSnackbar(String title, String message, {Color? backgroundColor, Color? textColor}) {
    // Utiliser Future.delayed pour s'assurer que le context est disponible
    Future.delayed(const Duration(milliseconds: 100), () {
      try {
        // Vérifier que GetMaterialApp est monté et que l'overlay existe
        final context = Get.context;
        if (context == null) return;

        // Vérifier explicitement qu'un Overlay existe dans l'arbre des widgets
        final overlay = Overlay.maybeOf(context);
        if (overlay == null) {
          print('⚠️ [SUIVI] Overlay non disponible pour le snackbar');
          return;
        }

        safeSnackbar(
          title,
          message,
          backgroundColor: backgroundColor,
          colorText: textColor,
        );
      } catch (e) {
        // Ignorer silencieusement si l'overlay n'est pas disponible
        print('⚠️ [SUIVI] Erreur snackbar: $e');
      }
    });
  }

  // Noms résolus via le cache d'UserService : une lecture par utilisateur et
  // par durée de vie du cache, au lieu d'une par ligne et par reconstruction
  // (donc par lettre tapée dans la recherche).
  Future<String> _getCommercialName(String commercialId) async {
    try {
      final userService = Get.find<UserService>();
      final user = await userService.getUserByIdCached(commercialId);
      return user?.nomComplet ?? 'Inconnu';
    } catch (e) {
      return '';
    }
  }

  /// Nom déjà connu, sans lecture : alimente `FutureBuilder.initialData`.
  String? _commercialEnCache(String commercialId) {
    try {
      return Get.find<UserService>().nomEnCache(commercialId);
    } catch (_) {
      return null;
    }
  }

  Future<String> _getEnregistreurName(ColisModel colis) async {
    try {
      // Chercher dans l'historique l'entrée avec statut "enregistre"
      final enregistreEntry = colis.historique.firstWhere(
        (h) => h.statut == 'enregistre',
        orElse: () => HistoriqueStatut(statut: '', date: DateTime.now(), userId: ''),
      );

      if (enregistreEntry.userId.isNotEmpty) {
        final userService = Get.find<UserService>();
        final user = await userService.getUserByIdCached(enregistreEntry.userId);
        return user?.nomComplet ?? 'Inconnu';
      }
      return '';
    } catch (e) {
      return '';
    }
  }

  /// Nom de l'enregistreur déjà connu, sans lecture.
  String? _enregistreurEnCache(ColisModel colis) {
    final entree = colis.historique.where((h) => h.statut == 'enregistre' && h.userId.isNotEmpty);
    if (entree.isEmpty) return null;
    return _commercialEnCache(entree.first.userId);
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(SuiviController());

    return Scaffold(
      appBar: AppBar(
        title: const Text('Suivi des Colis'),
        actions: [
          IconButton(
            icon: const Icon(Icons.table_chart),
            onPressed: () => _exporterExcel(controller),
            tooltip: 'Exporter Excel',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => controller.loadColis(),
            tooltip: 'Actualiser',
          ),
          IconButton(
            icon: const Icon(Icons.filter_list_off),
            onPressed: () => controller.resetFilters(),
            tooltip: 'Réinitialiser les filtres',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSearchBar(controller),
          _buildFilters(controller),
          Expanded(child: _buildColisList(controller)),
        ],
      ),
    );
  }

  String _getModeLivraisonLabel(String mode) {
    switch (mode) {
      case AppConstants.modeDomicile:
        return 'Livraison à domicile';
      case AppConstants.modeBureauCorex:
        return 'Retrait au bureau';
      case AppConstants.modeAgenceTransport:
        return 'Agence de transport';
      default:
        return mode;
    }
  }

  Future<void> _exporterExcel(SuiviController controller) async {
    // La liste est paginee : l'export doit porter sur TOUS les colis du filtre
    // de dates, pas seulement sur les pages deja affichees.
    if (controller.aPlusDeColis.value) {
      _showSafeSnackbar(
        'Export',
        'Chargement de tous les colis avant l\'export...',
        backgroundColor: Colors.blue,
        textColor: Colors.white,
      );
      await controller.chargerTout();
    }

    if (controller.filteredColisList.isEmpty) {
      _showSafeSnackbar(
        'Aucune donnée',
        'Aucun colis à exporter',
        backgroundColor: Colors.orange,
        textColor: Colors.white,
      );
      return;
    }

    try {
      final excel = Excel.createExcel();
      final sheet = excel['Suivi des Colis'];

      // Charger tous les utilisateurs nécessaires
      final userService = Get.find<UserService>();
      final usersMap = <String, String>{}; // userId -> nomComplet

      // Collecter tous les IDs uniques d'utilisateurs
      final userIds = <String>{};
      for (var colis in controller.filteredColisList) {
        if (colis.commercialId.isNotEmpty) userIds.add(colis.commercialId);
        if (colis.coursierId != null && colis.coursierId!.isNotEmpty) userIds.add(colis.coursierId!);
        // Ajouter l'ID de l'enregistreur depuis l'historique
        final enregistreEntry = colis.historique.firstWhere(
          (h) => h.statut == 'enregistre',
          orElse: () => HistoriqueStatut(statut: '', date: DateTime.now(), userId: ''),
        );
        if (enregistreEntry.userId.isNotEmpty) userIds.add(enregistreEntry.userId);
      }

      // Charger les utilisateurs
      for (var userId in userIds) {
        try {
          final user = await userService.getUserByIdCached(userId);
          if (user != null) {
            usersMap[userId] = user.nomComplet;
          }
        } catch (e) {
          print('⚠️ Erreur chargement utilisateur $userId: $e');
        }
      }

      // En-têtes
      final headers = [
        'Numéro de Suivi',
        'Date de Collecte',
        'Expéditeur',
        'Destinataire',
        'Agence Voyage',
        'Destination',
        'Mode Livraison',
        'Montant Versé',
        'Frais Collecte / Expédition',
        'Frais Livraison',
        'Commission',
        'Statut',
        'Paiement',
        'Collecté par',
        'Enregistré par',
        'Coursier',
      ];

      for (var i = 0; i < headers.length; i++) {
        final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
        cell.value = TextCellValue(headers[i]);
        cell.cellStyle = CellStyle(
          bold: true,
          backgroundColorHex: ExcelColor.fromHexString('#2E7D32'),
          fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
        );
      }

      // Données
      for (var rowIndex = 0; rowIndex < controller.filteredColisList.length; rowIndex++) {
        final colis = controller.filteredColisList[rowIndex];
        final dataRowIndex = rowIndex + 1;

        // Trouver l'enregistreur
        final enregistreEntry = colis.historique.firstWhere(
          (h) => h.statut == 'enregistre',
          orElse: () => HistoriqueStatut(statut: '', date: DateTime.now(), userId: ''),
        );
        final enregistreurNom = enregistreEntry.userId.isNotEmpty ? (usersMap[enregistreEntry.userId] ?? '') : '';

        // Les montants sont écrits en numérique pour que les totaux calculés
        // dans Excel soient justes. "Frais Livraison" contient maintenant
        // la marge COREX (anciennement dans la colonne "Marge COREX").
        final data = <CellValue>[
          TextCellValue(colis.numeroSuivi),
          TextCellValue(DateFormat('dd/MM/yyyy HH:mm').format(colis.dateCollecte)),
          TextCellValue(colis.expediteurNom),
          TextCellValue(colis.destinataireNom),
          TextCellValue(colis.agenceTransportNom ?? '-'),
          TextCellValue(colis.destinataireVille),
          TextCellValue(_getModeLivraisonLabel(colis.modeLivraison)),
          DoubleCellValue(colis.montantClient),
          DoubleCellValue(colis.fraisCollecte),
          DoubleCellValue(colis.margeCorex),
          DoubleCellValue(colis.commissionVente),
          TextCellValue(controller.getStatutLabel(colis.statut)),
          TextCellValue(colis.isPaye
              ? 'Payé'
              : colis.montantDejaPaye > 0
                  ? 'Partiel'
                  : 'Non payé'),
          TextCellValue(usersMap[colis.commercialId] ?? ''),
          TextCellValue(enregistreurNom),
          TextCellValue(colis.coursierId != null ? (usersMap[colis.coursierId] ?? '') : ''),
        ];

        for (var colIndex = 0; colIndex < data.length; colIndex++) {
          final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: dataRowIndex));
          cell.value = data[colIndex];
        }
      }

      // Supprimer la feuille par défaut
      excel.delete('Sheet1');

      final bytes = excel.encode();
      if (bytes == null) return;

      final filename = 'Suivi_Colis_${DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now())}.xlsx';

      if (kIsWeb) {
        // Sur Web, utiliser un téléchargement direct
        try {
          telechargerFichier(
            bytes,
            filename,
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          );

          _showSafeSnackbar(
            'Succès',
            'Export Excel téléchargé (${controller.filteredColisList.length} colis)',
            backgroundColor: Colors.green,
            textColor: Colors.white,
          );
        } catch (e) {
          _showSafeSnackbar(
            'Erreur',
            'Impossible d\'exporter Excel: $e',
            backgroundColor: Colors.red,
            textColor: Colors.white,
          );
        }
      } else {
        try {
          final dir = await getTemporaryDirectory();
          final file = File('${dir.path}/$filename');
          await file.writeAsBytes(bytes);
          await Share.shareXFiles([XFile(file.path)], subject: filename);

          _showSafeSnackbar(
            'Succès',
            'Export Excel créé (${controller.filteredColisList.length} colis)',
            backgroundColor: Colors.green,
            textColor: Colors.white,
          );
        } catch (e) {
          _showSafeSnackbar(
            'Erreur',
            'Impossible d\'exporter Excel: $e',
            backgroundColor: Colors.red,
            textColor: Colors.white,
          );
        }
      }
    } catch (e) {
      _showSafeSnackbar(
        'Erreur',
        'Erreur lors de l\'export: $e',
        backgroundColor: Colors.red,
        textColor: Colors.white,
      );
    }
  }

  Widget _buildSearchBar(SuiviController controller) {
    return Container(
      padding: const EdgeInsets.all(16),
      color: Colors.white,
      child: TextField(
        onChanged: (value) => controller.searchQuery.value = value,
        decoration: InputDecoration(
          hintText: 'Rechercher par numéro, nom, téléphone...',
          prefixIcon: const Icon(Icons.search),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          filled: true,
          fillColor: Colors.grey[100],
        ),
      ),
    );
  }

  Widget _buildFilters(SuiviController controller) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.grey[100],
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Filtres principaux
            Row(
              children: [
                _buildStatutFilter(controller),
                const SizedBox(width: 16),
                _buildPaiementFilter(controller),
                const SizedBox(width: 16),
                _buildRetoursSwitch(controller),
                const SizedBox(width: 16),
                _buildDateFilter(controller),
              ],
            ),
            const SizedBox(height: 8),
            // Filtres rapides de date
            Row(
              children: [
                _buildQuickDateFilter('Aujourd\'hui', 0, controller),
                const SizedBox(width: 8),
                _buildQuickDateFilter('Hier', -1, controller),
                const SizedBox(width: 8),
                _buildQuickDateFilter('Cette semaine', -7, controller),
                const SizedBox(width: 8),
                _buildQuickDateFilter('Ce mois', -30, controller),
                const SizedBox(width: 8),
                _buildQuickDateFilter('Cette année', -365, controller),
                const SizedBox(width: 8),
                _buildQuickDateFilter('Tous', null, controller),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRetoursSwitch(SuiviController controller) {
    return Obx(() => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.keyboard_return,
                size: 20,
                color: controller.afficherRetours.value ? const Color(0xFF2E7D32) : Colors.grey,
              ),
              const SizedBox(width: 8),
              const Text('Afficher les retours'),
              const SizedBox(width: 8),
              Switch(
                value: controller.afficherRetours.value,
                onChanged: (value) => controller.afficherRetours.value = value,
                activeTrackColor: const Color(0xFF2E7D32),
              ),
            ],
          ),
        ));
  }

  Widget _buildStatutFilter(SuiviController controller) {
    return Obx(() => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: DropdownButton<String>(
            value: controller.selectedStatutFilter.value,
            underline: const SizedBox(),
            items: [
              const DropdownMenuItem(value: 'tous', child: Text('Tous les statuts')),
              ...controller.statutsDisponibles.where((s) => s != 'tous').map((statut) => DropdownMenuItem(
                    value: statut,
                    child: Text(controller.getStatutLabel(statut)),
                  )),
            ],
            onChanged: (value) {
              if (value != null) {
                controller.selectedStatutFilter.value = value;
              }
            },
          ),
        ));
  }

  Widget _buildPaiementFilter(SuiviController controller) {
    return Obx(() => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: DropdownButton<String>(
            value: controller.selectedPaiementFilter.value,
            underline: const SizedBox(),
            icon: const Icon(Icons.payment),
            items: const [
              DropdownMenuItem(
                value: 'tous',
                child: Row(
                  children: [
                    Icon(Icons.all_inclusive, size: 18, color: Colors.grey),
                    SizedBox(width: 8),
                    Text('Tous les paiements'),
                  ],
                ),
              ),
              DropdownMenuItem(
                value: 'paye',
                child: Row(
                  children: [
                    Icon(Icons.check_circle, size: 18, color: Colors.green),
                    SizedBox(width: 8),
                    Text('Payés'),
                  ],
                ),
              ),
              DropdownMenuItem(
                value: 'non_paye',
                child: Row(
                  children: [
                    Icon(Icons.cancel, size: 18, color: Colors.red),
                    SizedBox(width: 8),
                    Text('Non payés'),
                  ],
                ),
              ),
            ],
            onChanged: (value) {
              if (value != null) {
                controller.selectedPaiementFilter.value = value;
              }
            },
          ),
        ));
  }

  Widget _buildDateFilter(SuiviController controller) {
    return Row(
      children: [
        _buildDateButton(
          label: 'Date début',
          date: controller.dateDebutFilter.value,
          onPressed: () async {
            final date = await Get.dialog<DateTime>(
              _DatePickerDialog(initialDate: controller.dateDebutFilter.value),
            );
            if (date != null) {
              controller.dateDebutFilter.value = date;
            }
          },
        ),
        const SizedBox(width: 8),
        _buildDateButton(
          label: 'Date fin',
          date: controller.dateFinFilter.value,
          onPressed: () async {
            final date = await Get.dialog<DateTime>(
              _DatePickerDialog(initialDate: controller.dateFinFilter.value),
            );
            if (date != null) {
              controller.dateFinFilter.value = date;
            }
          },
        ),
      ],
    );
  }

  Widget _buildQuickDateFilter(String label, int? daysOffset, SuiviController controller) {
    return Obx(() {
      final now = DateTime.now();
      DateTime startOfPeriod;
      DateTime endOfPeriod;

      if (daysOffset == null) {
        // Tous les filtres
        startOfPeriod = DateTime(2020);
        endOfPeriod = DateTime(2030);
      } else if (daysOffset == 0) {
        // Aujourd'hui
        startOfPeriod = DateTime(now.year, now.month, now.day);
        endOfPeriod = DateTime(now.year, now.month, now.day, 23, 59, 59);
      } else if (daysOffset == -1) {
        // Hier
        final yesterday = now.subtract(const Duration(days: 1));
        startOfPeriod = DateTime(yesterday.year, yesterday.month, yesterday.day);
        endOfPeriod = DateTime(yesterday.year, yesterday.month, yesterday.day, 23, 59, 59);
      } else if (daysOffset == -7) {
        // Cette semaine
        final firstDayOfWeek = now.subtract(Duration(days: now.weekday - 1));
        startOfPeriod = DateTime(firstDayOfWeek.year, firstDayOfWeek.month, firstDayOfWeek.day);
        endOfPeriod = DateTime(now.year, now.month, now.day, 23, 59, 59);
      } else if (daysOffset == -30) {
        // Ce mois
        startOfPeriod = DateTime(now.year, now.month, 1);
        endOfPeriod = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
      } else {
        // Cette année
        startOfPeriod = DateTime(now.year, 1, 1);
        endOfPeriod = DateTime(now.year, 12, 31, 23, 59, 59);
      }

      final isActive = controller.dateDebutFilter.value?.year == startOfPeriod.year &&
          controller.dateDebutFilter.value?.month == startOfPeriod.month &&
          controller.dateDebutFilter.value?.day == startOfPeriod.day &&
          controller.dateFinFilter.value?.year == endOfPeriod.year &&
          controller.dateFinFilter.value?.month == endOfPeriod.month &&
          controller.dateFinFilter.value?.day == endOfPeriod.day;

      return ElevatedButton(
        onPressed: () {
          controller.dateDebutFilter.value = startOfPeriod;
          controller.dateFinFilter.value = endOfPeriod;
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: isActive ? const Color(0xFF2E7D32) : Colors.white,
          foregroundColor: isActive ? Colors.white : Colors.grey[800],
          side: BorderSide(
            color: isActive ? const Color(0xFF2E7D32) : Colors.grey[300]!,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        ),
        child: Text(label),
      );
    });
  }

  Widget _buildDateButton({
    required String label,
    required DateTime? date,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.calendar_today, size: 16),
      label: Text(date != null ? DateFormat('dd/MM/yyyy').format(date) : label),
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
      ),
    );
  }

  void _showPaymentDialog(ColisModel colis, SuiviController controller) {
    final montantAPayer = colis.resteAPayer > 0 ? colis.resteAPayer : colis.montantTarif;
    Get.dialog(
      AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.payment, color: Color(0xFF2E7D32)),
            SizedBox(width: 8),
            Text('Paiement du colis'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Numéro de suivi: ${colis.numeroSuivi}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            _buildPaymentDetailRow('Expéditeur', colis.expediteurNom),
            _buildPaymentDetailRow('Destinataire', colis.destinataireNom),
            _buildPaymentDetailRow('Contenu', colis.contenu),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            if (colis.fraisLivraison > 0) _buildPaymentDetailRow('Frais de livraison', '${colis.fraisLivraison.toStringAsFixed(0)} FCFA'),
            if (colis.fraisCollecte > 0) _buildPaymentDetailRow('Frais de collecte', '${colis.fraisCollecte.toStringAsFixed(0)} FCFA'),
            if (colis.commissionVente > 0) _buildPaymentDetailRow('Commission vente', '${colis.commissionVente.toStringAsFixed(0)} FCFA'),
            const Divider(),
            _buildPaymentDetailRow('Total', '${colis.montantTarif.toStringAsFixed(0)} FCFA'),
            if (colis.montantDejaPaye > 0) ...[
              _buildPaymentDetailRow('Déjà payé', '${colis.montantDejaPaye.toStringAsFixed(0)} FCFA', color: Colors.green),
            ],
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green[200]!),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    colis.montantDejaPaye > 0 ? 'Reste à payer:' : 'Montant à payer:',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${montantAPayer.toStringAsFixed(0)} FCFA',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF2E7D32)),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text('Annuler'),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              Get.back();
              await controller.payerColis(colis, montantOverride: montantAPayer);
            },
            icon: const Icon(Icons.check_circle),
            label: const Text('Confirmer le paiement'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D32),
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentDetailRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: TextStyle(color: color ?? Colors.grey[600], fontSize: 13, fontWeight: color != null ? FontWeight.bold : FontWeight.normal),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontWeight: FontWeight.w500, fontSize: 13, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColisList(SuiviController controller) {
    return Obx(() {
      if (controller.isLoading.value) {
        return const Center(child: CircularProgressIndicator());
      }

      final pied = PiedListePagine(
        aPlus: controller.aPlusDeColis,
        chargement: controller.isLoadingMore,
        nbCharges: controller.colisList.length,
        libelle: 'colis',
        onChargerPlus: controller.chargerPlus,
      );

      if (controller.filteredColisList.isEmpty) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.inbox, size: 64, color: Colors.grey[400]),
              const SizedBox(height: 16),
              Text(
                'Aucun colis trouvé',
                style: TextStyle(fontSize: 18, color: Colors.grey[600]),
              ),
              // Le filtre ne porte que sur les colis charges : s'il en reste,
              // le bouton permet de chercher plus loin.
              pied,
            ],
          ),
        );
      }

      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: controller.filteredColisList.length + 1,
        itemBuilder: (context, index) {
          if (index == controller.filteredColisList.length) return pied;
          final colis = controller.filteredColisList[index];
          return _buildColisCard(colis, controller);
        },
      );
    });
  }

  Widget _buildColisCard(ColisModel colis, SuiviController controller) {
    final statutColor = Color(int.parse(controller.getStatutColor(colis.statut).replaceFirst('#', '0xFF')));

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () {
          controller.selectColis(colis);
          Get.to(() => const DetailsColisScreen());
        },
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
                          colis.numeroSuivi,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Collecté le ${DateFormat('dd/MM/yyyy à HH:mm').format(colis.dateCollecte)}',
                          style: TextStyle(color: Colors.grey[600], fontSize: 12),
                        ),
                        if (colis.commercialId.isNotEmpty)
                          FutureBuilder<String>(
                            future: _getCommercialName(colis.commercialId),
                            initialData: _commercialEnCache(colis.commercialId),
                            builder: (context, snapshot) {
                              if (snapshot.hasData && snapshot.data!.isNotEmpty) {
                                return Row(
                                  children: [
                                    Icon(Icons.person_outline, size: 12, color: Colors.blue[700]),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Collecté par: ${snapshot.data}',
                                      style: TextStyle(color: Colors.blue[700], fontSize: 11, fontWeight: FontWeight.w500),
                                    ),
                                  ],
                                );
                              }
                              return const SizedBox.shrink();
                            },
                          ),
                        FutureBuilder<String>(
                          future: _getEnregistreurName(colis),
                          initialData: _enregistreurEnCache(colis),
                          builder: (context, snapshot) {
                            if (snapshot.hasData && snapshot.data!.isNotEmpty) {
                              return Row(
                                children: [
                                  Icon(Icons.how_to_reg, size: 12, color: Colors.green[700]),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Enregistré par: ${snapshot.data}',
                                    style: TextStyle(color: Colors.green[700], fontSize: 11, fontWeight: FontWeight.w500),
                                  ),
                                ],
                              );
                            }
                            return const SizedBox.shrink();
                          },
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: statutColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: statutColor),
                    ),
                    child: Text(
                      controller.getStatutLabel(colis.statut),
                      style: TextStyle(
                        color: statutColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              // Contenu du colis
              if (colis.contenu.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.blue[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.blue[200]!),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Contenu',
                        style: TextStyle(
                          color: Colors.blue[800],
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        colis.contenu,
                        style: TextStyle(
                          color: Colors.blue[900],
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Expéditeur',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(colis.expediteurNom),
                        Text(
                          colis.expediteurTelephone,
                          style: TextStyle(color: Colors.grey[600], fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward, color: Colors.grey),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Destinataire',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(colis.destinataireNom),
                        Text(
                          colis.destinataireTelephone,
                          style: TextStyle(color: Colors.grey[600], fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.location_on, size: 16, color: Colors.grey[600]),
                  const SizedBox(width: 4),
                  Text(
                    colis.destinataireVille,
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                  const SizedBox(width: 16),
                  if (colis.poids != null) ...[
                    Icon(Icons.inventory_2, size: 16, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(
                      '${colis.poids} kg',
                      style: TextStyle(color: Colors.grey[600], fontSize: 12),
                    ),
                    const SizedBox(width: 16),
                  ],
                  Icon(Icons.payments, size: 16, color: Colors.grey[600]),
                  const SizedBox(width: 4),
                  Text(
                    colis.isPaye
                        ? '${colis.montantTarif.toStringAsFixed(0)} FCFA'
                        : colis.montantDejaPaye > 0
                            ? 'Reste: ${colis.resteAPayer.toStringAsFixed(0)} FCFA'
                            : '${colis.montantTarif.toStringAsFixed(0)} FCFA',
                    style: TextStyle(
                      color: colis.isPaye ? Colors.green : Colors.red,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (!colis.isPaye) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.red[100],
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        colis.montantDejaPaye > 0 ? 'PARTIEL' : 'NON PAYÉ',
                        style: TextStyle(
                          color: Colors.red[900],
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              // Bouton de paiement si non payé
              if (!colis.isPaye) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _showPaymentDialog(colis, controller),
                    icon: const Icon(Icons.payment),
                    label: Text(colis.montantDejaPaye > 0 ? 'PAYER LE RESTE (${colis.resteAPayer.toStringAsFixed(0)} FCFA)' : 'PAYER CE COLIS'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E7D32),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DatePickerDialog extends StatelessWidget {
  final DateTime? initialDate;

  const _DatePickerDialog({this.initialDate});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CalendarDatePicker(
              initialDate: initialDate ?? DateTime.now(),
              firstDate: DateTime(2020),
              lastDate: DateTime(2030),
              onDateChanged: (date) => Get.back(result: date),
            ),
          ],
        ),
      ),
    );
  }
}
