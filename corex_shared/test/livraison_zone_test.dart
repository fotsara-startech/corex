import 'package:corex_shared/constants/types_livraison.dart';
import 'package:corex_shared/models/livraison_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Zone d\'une livraison', () {
    test('une expédition par agence de transport (sans zone) est attribuable', () {
      // Le cas signalé : à la collecte, la zone n'est demandée qu'en mode
      // domicile. Un colis en mode agenceTransport n'en a donc jamais.
      final zone = LivraisonModel.zonePourAttribution(zoneId: null, modeLivraison: 'agenceTransport');
      expect(zone, LivraisonModel.zoneHorsZone);
    });

    test('une zone vide est traitée comme une zone absente', () {
      expect(
        LivraisonModel.zonePourAttribution(zoneId: '', modeLivraison: 'agenceTransport'),
        LivraisonModel.zoneHorsZone,
      );
    });

    test('un retrait au bureau n\'exige pas de zone', () {
      expect(
        LivraisonModel.zonePourAttribution(zoneId: null, modeLivraison: 'bureauCorex'),
        LivraisonModel.zoneHorsZone,
      );
    });

    test('une livraison à domicile sans zone reste refusée', () {
      // Donnée incomplète : la zone fixe le tarif, on ne la devine pas.
      expect(
        () => LivraisonModel.zonePourAttribution(zoneId: null, modeLivraison: 'domicile'),
        throwsA(predicate((e) => e.toString().contains('pas de zone'))),
      );
      expect(
        () => LivraisonModel.zonePourAttribution(zoneId: '', modeLivraison: 'domicile'),
        throwsException,
      );
    });

    test('une expédition à domicile sans zone est attribuable', () {
      // Le cas signalé : colis en mode domicile dont la zone n'a pas été
      // saisie, à envoyer vers une agence de transport. La zone ne sert qu'à
      // fixer le tarif de la remise chez le destinataire.
      expect(
        LivraisonModel.zonePourAttribution(
          zoneId: null,
          modeLivraison: 'domicile',
          typeLivraison: TypesLivraison.expedition,
        ),
        LivraisonModel.zoneHorsZone,
      );
    });

    test('une récupération à domicile sans zone est attribuable', () {
      expect(
        LivraisonModel.zonePourAttribution(
          zoneId: '',
          modeLivraison: 'domicile',
          typeLivraison: TypesLivraison.recuperation,
        ),
        LivraisonModel.zoneHorsZone,
      );
    });

    test('une livraison finale à domicile sans zone reste refusée, explicitement', () {
      expect(
        () => LivraisonModel.zonePourAttribution(
          zoneId: null,
          modeLivraison: 'domicile',
          typeLivraison: TypesLivraison.livraisonFinale,
        ),
        throwsException,
      );
    });

    test('zoneRequise : seulement livraison finale ET mode domicile', () {
      bool requise(String mode, String type) => LivraisonModel.zoneRequise(modeLivraison: mode, typeLivraison: type);

      expect(requise('domicile', TypesLivraison.livraisonFinale), isTrue);
      expect(requise('domicile', TypesLivraison.expedition), isFalse);
      expect(requise('domicile', TypesLivraison.recuperation), isFalse);
      expect(requise('agenceTransport', TypesLivraison.livraisonFinale), isFalse);
      expect(requise('bureauCorex', TypesLivraison.livraisonFinale), isFalse);
      expect(requise('', TypesLivraison.livraisonFinale), isFalse);
    });

    test('une zone renseignée est reprise telle quelle, quel que soit le mode', () {
      expect(LivraisonModel.zonePourAttribution(zoneId: 'zone-42', modeLivraison: 'domicile'), 'zone-42');
      expect(LivraisonModel.zonePourAttribution(zoneId: 'zone-42', modeLivraison: 'agenceTransport'), 'zone-42');
    });

    test('le libellé « Hors zone » est lisible tel quel à l\'écran', () {
      // Les écrans affichent `zoneNoms[zone] ?? zone` : sans nom de zone
      // trouvé, c'est cette valeur qui s'affiche.
      expect(LivraisonModel.zoneHorsZone, 'Hors zone');
      expect(LivraisonModel.zoneHorsZone.isNotEmpty, isTrue);
    });
  });
}
