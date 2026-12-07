import 'statuts_colis.dart';

/// Types de livraison disponibles dans le système COREX
class TypesLivraison {
  /// Livraison finale au destinataire
  /// Utilisé quand le colis est livré directement au client final
  /// Exemple: Expéditeur et destinataire dans la même ville
  static const String livraisonFinale = 'livraison_finale';

  /// Expédition vers une agence de transport
  /// Utilisé quand le colis doit être transféré vers une autre ville
  /// Le coursier transporte le colis du bureau vers l'agence de transport
  static const String expedition = 'expedition';

  /// Récupération depuis une agence de transport
  /// Utilisé quand le colis arrive d'une autre ville
  /// Le coursier récupère le colis à l'agence de transport pour le ramener au bureau
  static const String recuperation = 'recuperation';

  /// Liste de tous les types disponibles
  static const List<String> all = [
    livraisonFinale,
    expedition,
    recuperation,
  ];

  /// Obtenir le libellé d'un type de livraison
  static String getLibelle(String type) {
    switch (type) {
      case livraisonFinale:
        return 'Livraison finale au destinataire';
      case expedition:
        return 'Expédition vers agence de transport';
      case recuperation:
        return 'Récupération depuis agence de transport';
      default:
        return 'Type inconnu';
    }
  }

  /// Statut du colis une fois la livraison de ce type CONFIRMÉE par le coursier.
  ///
  /// Seule la livraison finale livre le colis. Les deux autres types ne sont
  /// que des étapes du parcours :
  /// - expédition : le colis vient d'être remis à l'agence de transport, il
  ///   voyage désormais vers la ville de destination → `enTransit` ;
  /// - récupération : le colis est de retour au bureau de la ville de
  ///   destination → `arriveDestination`.
  ///
  /// `enTransit` et non `deposeAgence` : ce dernier existe dans les constantes
  /// mais n'a aucune transition dans la machine à états (suivi_controller),
  /// un colis qui y entrerait n'aurait plus aucun statut suivant proposé.
  ///
  /// Un type inconnu ou ancien retombe sur `livre`, comportement historique,
  /// pour ne pas changer celui des livraisons déjà enregistrées.
  static String statutColisApresConfirmation(String type) {
    switch (type) {
      case expedition:
        return StatutsColis.enTransit;
      case recuperation:
        return StatutsColis.arriveDestination;
      case livraisonFinale:
      default:
        return StatutsColis.livre;
    }
  }

  /// Commentaire ajouté à l'historique du colis à la confirmation.
  static String commentaireConfirmation(String type) {
    switch (type) {
      case expedition:
        return 'Colis remis à l\'agence de transport';
      case recuperation:
        return 'Colis récupéré à l\'agence de transport';
      case livraisonFinale:
      default:
        return 'Colis livré avec succès';
    }
  }

  /// Obtenir la description d'un type de livraison
  static String getDescription(String type) {
    switch (type) {
      case livraisonFinale:
        return 'Le coursier livre directement le colis au destinataire final';
      case expedition:
        return 'Le coursier transporte le colis du bureau vers l\'agence de transport';
      case recuperation:
        return 'Le coursier récupère le colis à l\'agence de transport pour le ramener au bureau';
      default:
        return '';
    }
  }

  /// Obtenir l'icône associée à un type de livraison
  static String getIcon(String type) {
    switch (type) {
      case livraisonFinale:
        return '📦'; // Livraison directe
      case expedition:
        return '🚚'; // Transport vers agence
      case recuperation:
        return '📥'; // Récupération
      default:
        return '❓';
    }
  }
}
