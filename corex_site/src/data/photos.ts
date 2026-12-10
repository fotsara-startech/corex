// Photos PROVISOIRES (Pexels, licence libre, usage commercial autorisé,
// attribution non requise) servies depuis le CDN Pexels.
// À remplacer par un shooting COREX : il suffira de changer `src` ici par un
// chemin local (ex. '/photos/hero.jpg') — voir Photo.astro.

export interface PhotoDef {
  /** Identifiant Pexels, ou chemin local commençant par « / ». */
  src: string;
  alt: string;
  /** Point focal CSS (object-position), ex. '30% 40%'. */
  focus?: string;
}

export const photos = {
  hero: { src: '7362948', alt: 'Coursier à scooter avec une caisse de livraison dans une rue animée', focus: '40% 40%' },
  doualaCoucher: { src: '12251157', alt: 'Vue aérienne de Douala au coucher du soleil', focus: '50% 60%' },
  doualaVille: { src: '12251153', alt: 'Douala vue du ciel en fin de journée', focus: '50% 50%' },

  // Le voyage d'un colis
  collecte: { src: '6868625', alt: 'Une cliente tient un colis prêt à être expédié', focus: '50% 45%' },
  enregistrement: { src: '8069547', alt: 'Un agent souriant au milieu des colis en entrepôt', focus: '50% 30%' },
  depart: { src: '40487287', alt: "Car de ligne en gare routière, prêt au départ", focus: '45% 50%' },
  route: { src: '37145355', alt: 'Car de voyage sur une route bordée de verdure', focus: '50% 55%' },
  tournee: { src: '36547284', alt: 'Coursier à moto avec un coffre de livraison', focus: '45% 45%' },
  remise: { src: '6994262', alt: 'Une destinataire sourit en recevant son colis', focus: '50% 40%' },

  // Services et entreprises
  serviceCollecte: { src: '8988466', alt: 'Coursier portant des colis et un sac de livraison', focus: '50% 35%' },
  serviceExpedition: { src: '27081934', alt: 'Cars de voyage stationnés en gare', focus: '50% 50%' },
  serviceLivraison: { src: '12415511', alt: 'Coursier à moto sur une avenue ombragée', focus: '50% 40%' },
  servicePaiement: { src: '5622555', alt: 'Une cliente au téléphone avec ses achats', focus: '50% 30%' },
  entreprise: { src: '7172813', alt: 'Une commerçante en ligne au téléphone devant son ordinateur', focus: '60% 40%' },
  entrepot: { src: '8069576', alt: 'Un agent scanne les colis dans un entrepôt', focus: '55% 40%' },
} satisfies Record<string, PhotoDef>;

export type PhotoNom = keyof typeof photos;

const LARGEURS = [480, 800, 1200, 1600, 2200];

/** URL d'une photo à la largeur demandée (CDN Pexels ou fichier local). */
export function urlPhoto(src: string, largeur: number): string {
  if (src.startsWith('/')) return src;
  return `https://images.pexels.com/photos/${src}/pexels-photo-${src}.jpeg?auto=compress&cs=tinysrgb&w=${largeur}`;
}

export function srcsetPhoto(src: string, max = 2200): string | undefined {
  if (src.startsWith('/')) return undefined;
  return LARGEURS.filter((w) => w <= max)
    .map((w) => `${urlPhoto(src, w)} ${w}w`)
    .join(', ');
}
