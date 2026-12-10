// ⚠️ Valeurs de démonstration : à remplacer par les vraies coordonnées COREX
// avant toute mise en ligne (téléphone, WhatsApp, e-mail, adresses, RCCM/NIU).
export const site = {
  nom: 'COREX SARL',
  url: 'https://corex-sarl.com',
  titre: 'COREX SARL — Collecte, expédition et livraison de colis au Cameroun',
  description:
    "COREX SARL assure la collecte, l'expédition inter-villes via agences de voyage partenaires, le suivi en temps réel et la livraison à domicile de vos colis partout au Cameroun.",
  telephone: '+237 6 00 00 00 00',
  telephoneHref: 'tel:+237600000000',
  whatsapp: 'https://wa.me/237600000000',
  email: 'contact@corex-sarl.com',
  horaires: 'Lun – Sam · 7h30 – 18h30',
  adresses: [
    { ville: 'Douala', ligne: 'Akwa, rue X' },
    { ville: 'Yaoundé', ligne: 'Mvan, rue Y' },
  ],
  mentions: 'RCCM / NIU à compléter',
  paiements: ['Orange Money', 'MTN MoMo', 'Espèces', 'Virement'],
} as const;

export const navigation = [
  { label: 'Services', href: '#services' },
  { label: 'Comment ça marche', href: '#etapes' },
  { label: 'Tarifs', href: '#tarifs' },
  { label: 'Nos agences', href: '#couverture' },
  { label: 'Entreprises', href: '#devis' },
] as const;
