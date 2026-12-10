// Contenu éditable : voyage d'un colis, services, tarifs.
// ⚠️ Les tarifs sont des valeurs de démonstration.
import type { PhotoNom } from './photos';

export interface EtapeVoyage {
  heure: string;
  lieu: string;
  titre: string;
  texte: string;
  photo: PhotoNom;
}

/** Histoire d'un colis Douala → Yaoundé, racontée étape par étape. */
export const voyage: EtapeVoyage[] = [
  {
    heure: '09:14',
    lieu: 'Akwa, Douala',
    titre: 'La collecte',
    texte: 'Un coursier COREX passe chez vous. Il pèse, emballe si besoin et vous remet un reçu avec votre numéro de suivi.',
    photo: 'collecte',
  },
  {
    heure: '11:02',
    lieu: 'Agence COREX, Douala',
    titre: "L'enregistrement",
    texte: 'Étiqueté, enregistré, rattaché à son destinataire. À partir de là, rien ne se perd : chaque mouvement laisse une trace.',
    photo: 'enregistrement',
  },
  {
    heure: '15:40',
    lieu: 'Gare routière partenaire',
    titre: 'Le départ',
    texte: 'Nous le confions au prochain départ d’une compagnie partenaire. Un bordereau, un responsable, jamais un dépôt anonyme.',
    photo: 'depart',
  },
  {
    heure: '06:20',
    lieu: 'Axe Douala – Yaoundé',
    titre: 'La route',
    texte: 'Le colis voyage en soute. Vous, vous recevez un SMS à chaque étape, sans avoir à appeler qui que ce soit.',
    photo: 'route',
  },
  {
    heure: '08:30',
    lieu: 'Agence COREX, Yaoundé',
    titre: 'La tournée',
    texte: 'Réceptionné, contrôlé, confié à un coursier de la bonne zone. Il appelle le destinataire avant de passer.',
    photo: 'tournee',
  },
  {
    heure: '10:37',
    lieu: 'Bastos, Yaoundé',
    titre: 'La remise',
    texte: 'Remis en main propre. Si le destinataire paie à la livraison, l’argent est encaissé puis reversé à l’expéditeur.',
    photo: 'remise',
  },
];

export interface Service {
  numero: string;
  titre: string;
  texte: string;
  points: string[];
  photo: PhotoNom;
}

export const services: Service[] = [
  {
    numero: '01',
    titre: 'Collecte à domicile',
    texte: 'Plus besoin de traverser la ville : un coursier vient chercher le colis chez vous ou à votre boutique.',
    points: ['Créneau au choix', 'Reçu remis sur place', 'Emballage possible'],
    photo: 'serviceCollecte',
  },
  {
    numero: '02',
    titre: 'Expédition inter-villes',
    texte: 'Départs quotidiens avec nos compagnies de voyage partenaires, vers toutes les grandes villes du pays.',
    points: ['Douala ⇄ Yaoundé en 24 h', 'Colis tracé à chaque relais', 'Assurance sur déclaration'],
    photo: 'serviceExpedition',
  },
  {
    numero: '03',
    titre: 'Livraison à domicile',
    texte: 'Le destinataire est livré chez lui, par zone, ou retire son colis en agence s’il le préfère.',
    points: ['Appel avant passage', 'Preuve de remise', 'Retrait en agence possible'],
    photo: 'serviceLivraison',
  },
  {
    numero: '04',
    titre: 'Paiement à la livraison',
    texte: 'Vous vendez, nous encaissons à la remise et vous reversons. Vos clients paient en confiance.',
    points: ['Espèces, Orange Money, MoMo', 'Reversement rapide', 'Relevé détaillé'],
    photo: 'servicePaiement',
  },
];

export interface Tarif {
  titre: string;
  sousTitre: string;
  prix: string;
  delai: string;
  vedette?: boolean;
  points: string[];
}

export const tarifs: Tarif[] = [
  {
    titre: 'Intra-ville',
    sousTitre: 'Dans Douala ou dans Yaoundé',
    prix: '1 500',
    delai: 'livré le jour même',
    points: ['Collecte et livraison incluses', 'Suivi et notifications', 'Zones périphériques : +500 FCFA'],
  },
  {
    titre: 'Douala ⇄ Yaoundé',
    sousTitre: 'Départs tous les jours',
    prix: '2 500',
    delai: 'livré en 24 h',
    vedette: true,
    points: [
      'Collecte à domicile incluse',
      'Livraison à domicile incluse',
      'Paiement à la livraison possible',
      "Assurance jusqu'à 100 000 FCFA",
    ],
  },
  {
    titre: 'Autres villes',
    sousTitre: 'Bafoussam, Bamenda, Garoua, Kribi…',
    prix: '3 500',
    delai: 'à partir de · 24 à 72 h',
    points: ['Selon la distance et la ligne', 'Retrait en agence ou à domicile', 'Devis immédiat par WhatsApp'],
  },
];

export const tarifsIntro = "Tarifs indicatifs par colis jusqu'à 5 kg. Au-delà, 300 FCFA par kilo supplémentaire.";
export const tarifsNote =
  "au-delà de 50 000 FCFA déclarés, une assurance de 1 % de la valeur s'ajoute au tarif. Les colis fragiles, volumineux ou alimentaires font l'objet d'un devis sur mesure.";
