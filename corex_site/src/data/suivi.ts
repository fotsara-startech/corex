// Modèle de suivi public + données de démonstration.
//
// Les statuts reprennent corex_shared/lib/constants/statuts_colis.dart.
// `retire` et `retourne` sont des fins de parcours alternatives à `livre`.

export type Statut =
  | 'collecte'
  | 'enregistre'
  | 'deposeAgence'
  | 'enTransit'
  | 'arriveDestination'
  | 'enCoursLivraison'
  | 'livre'
  | 'retire'
  | 'retourne';

/** Parcours nominal affiché dans la timeline. */
export const ETAPES: Statut[] = [
  'collecte',
  'enregistre',
  'deposeAgence',
  'enTransit',
  'arriveDestination',
  'enCoursLivraison',
  'livre',
];

export const LABELS: Record<Statut, string> = {
  collecte: 'Colis collecté',
  enregistre: 'Enregistré en agence',
  deposeAgence: "Déposé à l'agence de voyage",
  enTransit: 'En transit',
  arriveDestination: 'Arrivé à destination',
  enCoursLivraison: 'En cours de livraison',
  livre: 'Livré',
  retire: 'Retiré en agence',
  retourne: "Retourné à l'expéditeur",
};

/**
 * Seules données destinées à être publiques. Aucun nom, téléphone ni montant
 * n'est exposé ici — voir la collection miroir `suivi_public` prévue côté
 * Firestore (la collection `colis` n'est PAS lisible publiquement).
 */
export interface SuiviPublic {
  numero: string;
  statut: Statut;
  depart: string;
  arrivee: string;
  poids: string;
  paiement: string;
  /** Date/lieu lisibles par étape ; absent = « En attente ». */
  historique: Partial<Record<Statut, string>>;
}

export const DEMO: Record<string, SuiviPublic> = {
  'COL-2026-000148': {
    numero: 'COL-2026-000148',
    statut: 'enCoursLivraison',
    depart: 'Douala — Akwa',
    arrivee: 'Yaoundé — Bastos',
    poids: '4,2 kg',
    paiement: 'À la livraison · 2 500 FCFA',
    historique: {
      collecte: '08 déc. · 09h14 · Douala',
      enregistre: '08 déc. · 11h02 · Agence Akwa',
      deposeAgence: '08 déc. · 15h40 · Général Express',
      enTransit: '09 déc. · 06h20 · Ligne Douala–Yaoundé',
      arriveDestination: '09 déc. · 11h05 · Agence Mvan',
      enCoursLivraison: '10 déc. · 08h30 · Coursier Patrick',
    },
  },
  'COL-2026-000093': {
    numero: 'COL-2026-000093',
    statut: 'livre',
    depart: 'Yaoundé — Mvog-Mbi',
    arrivee: 'Bafoussam — Centre',
    poids: '11,8 kg',
    paiement: "Payé par l'expéditeur",
    historique: {
      collecte: '02 déc. · 14h22 · Yaoundé',
      enregistre: '02 déc. · 16h10 · Agence Mvan',
      deposeAgence: '03 déc. · 07h05 · Touristique',
      enTransit: '03 déc. · 08h00 · Ligne Yaoundé–Bafoussam',
      arriveDestination: '03 déc. · 14h48 · Agence Bafoussam',
      enCoursLivraison: '04 déc. · 09h12 · Coursier Aline',
      livre: '04 déc. · 10h37 · Signé par M. Kamga',
    },
  },
};
