import 'package:corex_shared/constants/statuts_colis.dart';
import 'package:corex_shared/constants/types_livraison.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Statut du colis après confirmation d\'une livraison', () {
    test('seule la livraison finale livre le colis', () {
      expect(TypesLivraison.statutColisApresConfirmation(TypesLivraison.livraisonFinale), StatutsColis.livre);
    });

    test('une expédition place le colis en transit, il n\'est PAS livré', () {
      // Le défaut signalé : confirmer une expédition (colis remis à l'agence de
      // transport) le déclarait « livré », prévenait le client, et le sortait
      // de l'écran d'attribution.
      final statut = TypesLivraison.statutColisApresConfirmation(TypesLivraison.expedition);

      expect(statut, StatutsColis.enTransit);
      expect(statut, isNot(StatutsColis.livre));
    });

    test('une récupération place le colis à destination, il n\'est PAS livré', () {
      final statut = TypesLivraison.statutColisApresConfirmation(TypesLivraison.recuperation);

      expect(statut, StatutsColis.arriveDestination);
      expect(statut, isNot(StatutsColis.livre));
    });

    test('un type inconnu ou vide garde le comportement historique (livré)', () {
      // Les livraisons créées avant l'existence des types n'ont pas de type :
      // elles doivent continuer à se comporter exactement comme avant.
      expect(TypesLivraison.statutColisApresConfirmation(''), StatutsColis.livre);
      expect(TypesLivraison.statutColisApresConfirmation('inconnu'), StatutsColis.livre);
    });

    test('chaque statut produit est un statut connu', () {
      for (final type in TypesLivraison.all) {
        expect(StatutsColis.allStatuts, contains(TypesLivraison.statutColisApresConfirmation(type)), reason: type);
      }
    });

    test('un colis en étape intermédiaire n\'atteint jamais un statut terminal', () {
      const terminaux = {StatutsColis.livre, StatutsColis.retire, StatutsColis.retourne};

      for (final type in [TypesLivraison.expedition, TypesLivraison.recuperation]) {
        expect(terminaux, isNot(contains(TypesLivraison.statutColisApresConfirmation(type))), reason: type);
      }
    });

    test('l\'expédition évite deposeAgence : aucune transition ne part de ce statut', () {
      // deposeAgence existe dans les constantes mais pas dans la machine à
      // états du suivi : un colis qui y entrerait serait bloqué.
      expect(TypesLivraison.statutColisApresConfirmation(TypesLivraison.expedition), isNot(StatutsColis.deposeAgence));
    });
  });

  group('Commentaire d\'historique', () {
    test('un message distinct et non vide par type', () {
      final messages = TypesLivraison.all.map(TypesLivraison.commentaireConfirmation).toList();

      expect(messages.every((m) => m.isNotEmpty), isTrue);
      expect(messages.toSet().length, TypesLivraison.all.length, reason: 'trois types, trois messages différents');
    });

    test('le message d\'expédition ne parle pas de livraison au destinataire', () {
      final m = TypesLivraison.commentaireConfirmation(TypesLivraison.expedition);
      expect(m.toLowerCase(), isNot(contains('livré')));
    });

    test('la livraison finale garde son message d\'origine', () {
      expect(TypesLivraison.commentaireConfirmation(TypesLivraison.livraisonFinale), 'Colis livré avec succès');
    });
  });
}
