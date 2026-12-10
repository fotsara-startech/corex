import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:corex_shared/corex_shared.dart';
import 'package:intl/intl.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../utils/telechargement_fichier.dart';
import 'client_form_dialog.dart';

class ClientsListScreen extends StatefulWidget {
  const ClientsListScreen({super.key});

  @override
  State<ClientsListScreen> createState() => _ClientsListScreenState();
}

class _ClientsListScreenState extends State<ClientsListScreen> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Initialiser les services nécessaires
    _initializeServices();
  }

  Future<void> _initializeServices() async {
    // S'assurer que AuthController est disponible
    if (!Get.isRegistered<AuthController>()) {
      Get.put(AuthController(), permanent: true);
    }

    // S'assurer que ClientService est disponible
    if (!Get.isRegistered<ClientService>()) {
      Get.put(ClientService(), permanent: true);
    }

    // Initialiser le ClientController
    if (!Get.isRegistered<ClientController>()) {
      Get.put(ClientController(), permanent: true);
    }

    // Premiere page de clients : la liste est paginee (50 par page).
    await Get.find<ClientController>().loadClientsPage();
  }

  /// Role de l'utilisateur connecte (null si l'AuthController n'est pas encore
  /// enregistre, par exemple pendant l'initialisation des services).
  String? get _currentRole => Get.isRegistered<AuthController>()
      ? Get.find<AuthController>().currentUser.value?.role
      : null;

  /// Liste des clients affichee, filtree par la recherche en cours.
  /// Sert a la fois a la liste et a l'export : on exporte exactement ce que
  /// l'utilisateur voit a l'ecran.
  List<ClientModel> _filteredClients(ClientController clientController) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return clientController.clientsPage.toList();

    return clientController.clientsPage
        .where((c) =>
            c.nom.toLowerCase().contains(query) ||
            c.telephone.contains(query) ||
            c.ville.toLowerCase().contains(query) ||
            (c.email?.toLowerCase().contains(query) ?? false))
        .toList();
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'expediteur':
        return 'Expediteur';
      case 'destinataire':
        return 'Destinataire';
      case 'les_deux':
        return 'Expediteur / Destinataire';
      default:
        return type;
    }
  }

  /// Export Excel du fichier client avec les contacts.
  Future<void> _exporterClients(ClientController clientController) async {
    // Liste paginee : l'export doit couvrir tous les clients, pas seulement
    // les pages deja affichees.
    await clientController.chargerTousLesClients();

    final clients = _filteredClients(clientController);

    if (clients.isEmpty) {
      safeSnackbar(
        'Aucune donnee',
        'Aucun client a exporter',
        backgroundColor: Colors.orange,
        colorText: Colors.white,
      );
      return;
    }

    try {
      final excel = Excel.createExcel();
      final sheet = excel['Clients'];

      const headers = [
        'Nom',
        'Telephone',
        'Email',
        'Adresse',
        'Quartier',
        'Ville',
        'Type de client',
        'Date de creation',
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

      for (var rowIndex = 0; rowIndex < clients.length; rowIndex++) {
        final client = clients[rowIndex];
        final data = [
          client.nom,
          client.telephone,
          client.email ?? '',
          client.adresse,
          client.quartier ?? '',
          client.ville,
          _typeLabel(client.type),
          DateFormat('dd/MM/yyyy').format(client.createdAt),
        ];

        for (var colIndex = 0; colIndex < data.length; colIndex++) {
          final cell = sheet.cell(
            CellIndex.indexByColumnRow(columnIndex: colIndex, rowIndex: rowIndex + 1),
          );
          cell.value = TextCellValue(data[colIndex]);
        }
      }

      excel.delete('Sheet1');

      final bytes = excel.encode();
      if (bytes == null) return;

      final filename = 'Clients_${DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now())}.xlsx';

      if (kIsWeb) {
        telechargerFichier(
          bytes,
          filename,
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
      } else {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/$filename');
        await file.writeAsBytes(bytes);
        await Share.shareXFiles([XFile(file.path)], subject: filename);
      }

      safeSnackbar(
        'Succes',
        'Export Excel genere (${clients.length} clients)',
        backgroundColor: Colors.green,
        colorText: Colors.white,
      );
    } catch (e) {
      safeSnackbar(
        'Erreur',
        "Impossible d'exporter le fichier client: $e",
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clientController = Get.find<ClientController>();

    // Pas de rechargement ici : build() est rejoue a chaque lettre tapee dans la
    // recherche (setState), ce qui relancait une lecture complete des clients a
    // chaque frappe. Le chargement se fait a l'ouverture (initState) et via le
    // bouton d'actualisation ; creer, modifier ou supprimer un client rafraichit
    // la liste (ClientController).

    return Scaffold(
      appBar: AppBar(
        title: const Text('Clients'),
        actions: [
          if (AppPermissions.canExportClients(_currentRole))
            IconButton(
              icon: const Icon(Icons.file_download),
              tooltip: 'Exporter les clients (Excel)',
              onPressed: () => _exporterClients(clientController),
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => clientController.loadClientsPage(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          showDialog(
            context: context,
            builder: (context) => const ClientFormDialog(),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Nouveau client'),
        backgroundColor: const Color(0xFF2E7D32),
      ),
      body: Column(
        children: [
          // Barre de recherche
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Rechercher un client',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
              ),
              onChanged: (value) {
                setState(() {});
                // La recherche porte sur les clients charges : on charge le
                // reste (une seule fois) pour qu'elle couvre toute la liste.
                if (value.trim().isNotEmpty) clientController.chargerTousLesClients();
              },
            ),
          ),

          // Liste des clients
          Expanded(
            child: Obx(() {
              if (clientController.isLoading.value) {
                return const Center(child: CircularProgressIndicator());
              }

              final clients = _filteredClients(clientController);

              final pied = PiedListePagine(
                aPlus: clientController.aPlusDeClients,
                chargement: clientController.isLoadingMoreClients,
                nbCharges: clientController.clientsPage.length,
                libelle: 'clients',
                onChargerPlus: clientController.loadMoreClients,
              );

              if (clients.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Aucun client trouvé'),
                      pied,
                    ],
                  ),
                );
              }

              return ListView.builder(
                itemCount: clients.length + 1,
                itemBuilder: (context, index) {
                  if (index == clients.length) return pied;
                  final client = clients[index];
                  return Card(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Text(client.nom[0].toUpperCase()),
                      ),
                      title: Text(client.nom),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('📞 ${client.telephone}'),
                          if (client.email != null && client.email!.isNotEmpty) Text('📧 ${client.email}'),
                          Text('📍 ${client.ville} - ${client.adresse}'),
                          if (client.quartier != null) Text('🏘️ ${client.quartier}'),
                        ],
                      ),
                      trailing: Chip(
                        label: Text(
                          client.type == 'expediteur'
                              ? 'Expéditeur'
                              : client.type == 'destinataire'
                                  ? 'Destinataire'
                                  : 'Les deux',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      isThreeLine: true,
                      onTap: () {
                        // Afficher les détails
                        _showClientDetails(client);
                      },
                    ),
                  );
                },
              );
            }),
          ),
        ],
      ),
    );
  }

  void _showClientDetails(ClientModel client) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(client.nom),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDetailRow('Téléphone', client.telephone),
            if (client.email != null && client.email!.isNotEmpty) _buildDetailRow('Email', client.email!),
            _buildDetailRow('Ville', client.ville),
            _buildDetailRow('Adresse', client.adresse),
            if (client.quartier != null) _buildDetailRow('Quartier', client.quartier!),
            _buildDetailRow('Type', _getTypeLabel(client.type)),
            _buildDetailRow(
              'Créé le',
              DateFormatter.formatDateTime(client.createdAt),
            ),
            _buildDetailRow(
              'Modifié le',
              DateFormatter.formatDateTime(client.updatedAt),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text('Fermer'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Get.back();
              showDialog(
                context: context,
                builder: (context) => ClientFormDialog(client: client),
              );
            },
            icon: const Icon(Icons.edit),
            label: const Text('Modifier'),
          ),
        ],
      ),
    );
  }

  String _getTypeLabel(String type) {
    switch (type) {
      case 'expediteur':
        return 'Expéditeur';
      case 'destinataire':
        return 'Destinataire';
      case 'les_deux':
        return 'Les deux';
      default:
        return type;
    }
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
