import 'package:cloud_firestore/cloud_firestore.dart';

import '../constants/app_constants.dart';

class HistoriqueStatut {
  final String statut;
  final DateTime date;
  final String userId;
  final String? commentaire;

  HistoriqueStatut({
    required this.statut,
    required this.date,
    required this.userId,
    this.commentaire,
  });

  factory HistoriqueStatut.fromMap(Map<String, dynamic> map) {
    return HistoriqueStatut(
      statut: map['statut'] ?? '',
      date: _parseDateTime(map['date']) ?? DateTime.now(),
      userId: map['userId'] ?? '',
      commentaire: map['commentaire'],
    );
  }

  /// Parse une date qui peut être un Timestamp ou une String ISO8601
  static DateTime _parseDateTime(dynamic dateValue) {
    if (dateValue == null) return DateTime.now();

    try {
      if (dateValue is Timestamp) {
        return dateValue.toDate();
      } else if (dateValue is String) {
        return DateTime.parse(dateValue);
      } else {
        print('⚠️ [HISTORIQUE] Type de date non supporté: ${dateValue.runtimeType}');
        return DateTime.now();
      }
    } catch (e) {
      print('⚠️ [HISTORIQUE] Erreur parsing date: $e');
      return DateTime.now();
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'statut': statut,
      'date': Timestamp.fromDate(date),
      'userId': userId,
      'commentaire': commentaire,
    };
  }
}

class ColisModel {
  final String id;
  final String numeroSuivi;
  final String expediteurNom;
  final String expediteurTelephone;
  final String? expediteurEmail;
  final String expediteurAdresse;
  final String destinataireNom;
  final String destinataireTelephone;
  final String? destinataireEmail;
  final String destinataireAdresse;
  final String destinataireVille;
  final String? destinataireQuartier;
  final String contenu;
  final double? poids;
  final String? dimensions;
  final double? valeurDeclaree;
  /// Total de référence du colis, calculé à l'enregistrement selon le mode :
  /// - agenceTransport : fraisLivraison - fraisCollecte + commissionVente (= marge COREX)
  /// - autres modes    : fraisLivraison + fraisCollecte + commissionVente (= dû du client)
  /// Ne jamais l'interpréter sans passer par [montantClient] / [margeCorex].
  final double montantTarif;
  final double fraisLivraison; // Ce que Corex encaisse pour le service de livraison
  /// Double sens selon [modeLivraison] :
  /// - agenceTransport : frais d'expédition payés À l'agence (une dépense, à déduire)
  /// - autres modes    : montant collecté POUR le vendeur (à reverser, à additionner)
  final double fraisCollecte;
  final double commissionVente; // Commission optionnelle payée à Corex comme intermédiaire
  final double montantDejaPaye; // Montant déjà encaissé (en cas de paiement partiel)
  final bool isPaye;

  /// Montant restant à payer (0 si entièrement payé)
  double get resteAPayer => isPaye ? 0 : (montantTarif - montantDejaPaye).clamp(0, double.infinity);

  /// Vrai si le colis est expédié via une agence de transport tierce, mode dans
  /// lequel [fraisCollecte] est une dépense COREX et non de l'argent du vendeur.
  bool get isAgenceTransport => modeLivraison == AppConstants.modeAgenceTransport;

  /// Ce que le client verse réellement à COREX (chiffre d'affaires encaissé).
  /// En mode agence de transport les frais d'expédition sont une dépense COREX,
  /// pas un supplément facturé au client : le client ne paie que la livraison.
  double get montantClient => isAgenceTransport ? fraisLivraison : montantTarif;

  /// Ce que COREX gagne réellement sur le colis, une fois reversé l'argent qui
  /// ne lui appartient pas (vendeur) ou déduit ce qu'il paie à l'agence.
  double get margeCorex => isAgenceTransport ? montantTarif : fraisLivraison + commissionVente;
  final DateTime? datePaiement;
  final String modeLivraison;
  final String? zoneId;
  final String? agenceTransportId;
  final String? agenceTransportNom;
  final double? tarifAgenceTransport;
  final String statut;
  final String agenceCorexId;
  final String commercialId;
  final String? coursierId;
  final DateTime dateCollecte;
  final DateTime? dateEnregistrement;
  final DateTime? dateLivraison;
  final List<HistoriqueStatut> historique;
  final String? commentaire;
  final bool isRetour;
  final String? colisInitialId;
  final String? retourId;

  ColisModel({
    required this.id,
    required this.numeroSuivi,
    required this.expediteurNom,
    required this.expediteurTelephone,
    this.expediteurEmail,
    required this.expediteurAdresse,
    required this.destinataireNom,
    required this.destinataireTelephone,
    this.destinataireEmail,
    required this.destinataireAdresse,
    required this.destinataireVille,
    this.destinataireQuartier,
    required this.contenu,
    this.poids,
    this.dimensions,
    this.valeurDeclaree,
    required this.montantTarif,
    this.fraisLivraison = 0,
    this.fraisCollecte = 0,
    this.commissionVente = 0,
    this.montantDejaPaye = 0,
    required this.isPaye,
    this.datePaiement,
    required this.modeLivraison,
    this.zoneId,
    this.agenceTransportId,
    this.agenceTransportNom,
    this.tarifAgenceTransport,
    required this.statut,
    required this.agenceCorexId,
    required this.commercialId,
    this.coursierId,
    required this.dateCollecte,
    this.dateEnregistrement,
    this.dateLivraison,
    required this.historique,
    this.commentaire,
    required this.isRetour,
    this.colisInitialId,
    this.retourId,
  });

  factory ColisModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return ColisModel(
      id: doc.id,
      numeroSuivi: data['numeroSuivi'] ?? '',
      expediteurNom: data['expediteurNom'] ?? '',
      expediteurTelephone: data['expediteurTelephone'] ?? '',
      expediteurEmail: data['expediteurEmail'],
      expediteurAdresse: data['expediteurAdresse'] ?? '',
      destinataireNom: data['destinataireNom'] ?? '',
      destinataireTelephone: data['destinataireTelephone'] ?? '',
      destinataireEmail: data['destinataireEmail'],
      destinataireAdresse: data['destinataireAdresse'] ?? '',
      destinataireVille: data['destinataireVille'] ?? '',
      destinataireQuartier: data['destinataireQuartier'],
      contenu: data['contenu'] ?? '',
      poids: data['poids']?.toDouble(),
      dimensions: data['dimensions'],
      valeurDeclaree: data['valeurDeclaree']?.toDouble(),
      montantTarif: (data['montantTarif'] ?? 0).toDouble(),
      fraisLivraison: (data['fraisLivraison'] ?? 0).toDouble(),
      fraisCollecte: (data['fraisCollecte'] ?? 0).toDouble(),
      commissionVente: (data['commissionVente'] ?? 0).toDouble(),
      montantDejaPaye: (data['montantDejaPaye'] ?? 0).toDouble(),
      isPaye: data['isPaye'] ?? false,
      datePaiement: _parseDateTime(data['datePaiement']),
      modeLivraison: data['modeLivraison'] ?? '',
      zoneId: data['zoneId'],
      agenceTransportId: data['agenceTransportId'],
      agenceTransportNom: data['agenceTransportNom'],
      tarifAgenceTransport: data['tarifAgenceTransport']?.toDouble(),
      statut: data['statut'] ?? '',
      agenceCorexId: data['agenceCorexId'] ?? '',
      commercialId: data['commercialId'] ?? '',
      coursierId: data['coursierId'],
      dateCollecte: _parseDateTime(data['dateCollecte']) ?? DateTime.now(),
      dateEnregistrement: _parseDateTime(data['dateEnregistrement']),
      dateLivraison: _parseDateTime(data['dateLivraison']),
      historique: (data['historique'] as List<dynamic>?)?.map((h) => HistoriqueStatut.fromMap(h as Map<String, dynamic>)).toList() ?? [],
      commentaire: data['commentaire'],
      isRetour: data['isRetour'] ?? false,
      colisInitialId: data['colisInitialId'],
      retourId: data['retourId'],
    );
  }

  /// Parse une date qui peut être un Timestamp ou une String ISO8601
  static DateTime? _parseDateTime(dynamic dateValue) {
    if (dateValue == null) return null;

    try {
      if (dateValue is Timestamp) {
        return dateValue.toDate();
      } else if (dateValue is String) {
        return DateTime.parse(dateValue);
      } else {
        print('⚠️ [COLIS_MODEL] Type de date non supporté: ${dateValue.runtimeType}');
        return null;
      }
    } catch (e) {
      print('⚠️ [COLIS_MODEL] Erreur parsing date: $e');
      return null;
    }
  }

  Map<String, dynamic> toFirestore() {
    return {
      'numeroSuivi': numeroSuivi,
      'expediteurNom': expediteurNom,
      'expediteurTelephone': expediteurTelephone,
      'expediteurEmail': expediteurEmail,
      'expediteurAdresse': expediteurAdresse,
      'destinataireNom': destinataireNom,
      'destinataireTelephone': destinataireTelephone,
      'destinataireEmail': destinataireEmail,
      'destinataireAdresse': destinataireAdresse,
      'destinataireVille': destinataireVille,
      'destinataireQuartier': destinataireQuartier,
      'contenu': contenu,
      'poids': poids,
      'dimensions': dimensions,
      'valeurDeclaree': valeurDeclaree,
      'montantTarif': montantTarif,
      'fraisLivraison': fraisLivraison,
      'fraisCollecte': fraisCollecte,
      'commissionVente': commissionVente,
      'montantDejaPaye': montantDejaPaye,
      'isPaye': isPaye,
      'datePaiement': datePaiement != null ? Timestamp.fromDate(datePaiement!) : null,
      'modeLivraison': modeLivraison,
      'zoneId': zoneId,
      'agenceTransportId': agenceTransportId,
      'agenceTransportNom': agenceTransportNom,
      'tarifAgenceTransport': tarifAgenceTransport,
      'statut': statut,
      'agenceCorexId': agenceCorexId,
      'commercialId': commercialId,
      'coursierId': coursierId,
      'dateCollecte': Timestamp.fromDate(dateCollecte),
      'dateEnregistrement': dateEnregistrement != null ? Timestamp.fromDate(dateEnregistrement!) : null,
      'dateLivraison': dateLivraison != null ? Timestamp.fromDate(dateLivraison!) : null,
      'historique': historique.map((h) => h.toMap()).toList(),
      'commentaire': commentaire,
      'isRetour': isRetour,
      'colisInitialId': colisInitialId,
      'retourId': retourId,
    };
  }

  /// Crée une copie du colis avec les champs modifiés
  ColisModel copyWith({
    String? id,
    String? numeroSuivi,
    String? expediteurNom,
    String? expediteurTelephone,
    String? expediteurEmail,
    String? expediteurAdresse,
    String? destinataireNom,
    String? destinataireTelephone,
    String? destinataireEmail,
    String? destinataireAdresse,
    String? destinataireVille,
    String? destinataireQuartier,
    String? contenu,
    double? poids,
    String? dimensions,
    double? valeurDeclaree,
    double? montantTarif,
    double? fraisLivraison,
    double? fraisCollecte,
    double? commissionVente,
    double? montantDejaPaye,
    bool? isPaye,
    DateTime? datePaiement,
    String? modeLivraison,
    String? zoneId,
    String? agenceTransportId,
    String? agenceTransportNom,
    double? tarifAgenceTransport,
    String? statut,
    String? agenceCorexId,
    String? commercialId,
    String? coursierId,
    DateTime? dateCollecte,
    DateTime? dateEnregistrement,
    DateTime? dateLivraison,
    List<HistoriqueStatut>? historique,
    String? commentaire,
    bool? isRetour,
    String? colisInitialId,
    String? retourId,
  }) {
    return ColisModel(
      id: id ?? this.id,
      numeroSuivi: numeroSuivi ?? this.numeroSuivi,
      expediteurNom: expediteurNom ?? this.expediteurNom,
      expediteurTelephone: expediteurTelephone ?? this.expediteurTelephone,
      expediteurEmail: expediteurEmail ?? this.expediteurEmail,
      expediteurAdresse: expediteurAdresse ?? this.expediteurAdresse,
      destinataireNom: destinataireNom ?? this.destinataireNom,
      destinataireTelephone: destinataireTelephone ?? this.destinataireTelephone,
      destinataireEmail: destinataireEmail ?? this.destinataireEmail,
      destinataireAdresse: destinataireAdresse ?? this.destinataireAdresse,
      destinataireVille: destinataireVille ?? this.destinataireVille,
      destinataireQuartier: destinataireQuartier ?? this.destinataireQuartier,
      contenu: contenu ?? this.contenu,
      poids: poids ?? this.poids,
      dimensions: dimensions ?? this.dimensions,
      valeurDeclaree: valeurDeclaree ?? this.valeurDeclaree,
      montantTarif: montantTarif ?? this.montantTarif,
      fraisLivraison: fraisLivraison ?? this.fraisLivraison,
      fraisCollecte: fraisCollecte ?? this.fraisCollecte,
      commissionVente: commissionVente ?? this.commissionVente,
      montantDejaPaye: montantDejaPaye ?? this.montantDejaPaye,
      isPaye: isPaye ?? this.isPaye,
      datePaiement: datePaiement ?? this.datePaiement,
      modeLivraison: modeLivraison ?? this.modeLivraison,
      zoneId: zoneId ?? this.zoneId,
      agenceTransportId: agenceTransportId ?? this.agenceTransportId,
      agenceTransportNom: agenceTransportNom ?? this.agenceTransportNom,
      tarifAgenceTransport: tarifAgenceTransport ?? this.tarifAgenceTransport,
      statut: statut ?? this.statut,
      agenceCorexId: agenceCorexId ?? this.agenceCorexId,
      commercialId: commercialId ?? this.commercialId,
      coursierId: coursierId ?? this.coursierId,
      dateCollecte: dateCollecte ?? this.dateCollecte,
      dateEnregistrement: dateEnregistrement ?? this.dateEnregistrement,
      dateLivraison: dateLivraison ?? this.dateLivraison,
      historique: historique ?? this.historique,
      commentaire: commentaire ?? this.commentaire,
      isRetour: isRetour ?? this.isRetour,
      colisInitialId: colisInitialId ?? this.colisInitialId,
      retourId: retourId ?? this.retourId,
    );
  }
}
