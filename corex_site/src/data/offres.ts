// Contenu éditable : services, étapes et tarifs.
// ⚠️ Les tarifs sont des valeurs de démonstration.

export interface Service {
  titre: string;
  resume: string;
  points: string[];
  /** Contenu interne d'un <svg viewBox="0 0 24 24"> (trait, 2px). */
  icone: string;
}

export const services: Service[] = [
  {
    titre: 'Collecte à domicile',
    resume: 'Un coursier passe prendre le colis chez vous ou à votre boutique.',
    points: ['Créneau au choix', 'Reçu remis sur place', 'Emballage possible'],
    icone: '<path d="M3 9l9-6 9 6v10a2 2 0 01-2 2H5a2 2 0 01-2-2V9z"/><path d="M9 21V12h6v9"/>',
  },
  {
    titre: 'Expédition inter-villes',
    resume: 'Départs quotidiens via nos agences de voyage partenaires.',
    points: ['Douala ⇄ Yaoundé en 1 jour', '10 régions couvertes', 'Colis tracé à chaque relais'],
    icone:
      '<path d="M1 3h15v13H1zM16 8h4l3 3v5h-7"/><circle cx="5.5" cy="18.5" r="2.5"/><circle cx="18.5" cy="18.5" r="2.5"/>',
  },
  {
    titre: 'Livraison à domicile',
    resume: 'Le destinataire est livré chez lui, par zone, sans se déplacer.',
    points: ['Appel avant passage', 'Preuve de livraison signée', 'Ou retrait en agence'],
    icone: '<circle cx="12" cy="10" r="3"/><path d="M12 22s8-5.5 8-12a8 8 0 10-16 0c0 6.5 8 12 8 12z"/>',
  },
  {
    titre: 'Paiement à la livraison',
    resume: 'Vous vendez, nous encaissons pour vous et vous reversons.',
    points: ['Espèces, OM, MoMo', 'Reversement sous 48 h', 'Relevé détaillé'],
    icone: '<rect x="2" y="5" width="20" height="14" rx="2"/><path d="M2 10h20"/><path d="M6 15h4"/>',
  },
];

export const etapes = [
  {
    titre: 'Vous nous appelez',
    texte: 'Par téléphone, WhatsApp ou le formulaire. On confirme le tarif avant toute collecte.',
  },
  {
    titre: 'On collecte le colis',
    texte: 'Le coursier pèse, enregistre et vous remet un reçu avec votre numéro de suivi.',
  },
  {
    titre: 'Le colis voyage',
    texte: 'Dépôt en agence partenaire, transit, arrivée. Chaque étape est enregistrée et notifiée.',
  },
  {
    titre: 'Livraison et paiement',
    texte: 'Livré à domicile ou retiré en agence. Le destinataire paie, vous êtes reversé.',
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
  'au-delà de 50 000 FCFA déclarés, une assurance de 1 % de la valeur s\'ajoute au tarif. Les colis fragiles, volumineux ou alimentaires font l\'objet d\'un devis sur mesure.';
