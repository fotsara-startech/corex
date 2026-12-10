// Chiffres affichés sur le site.
//
// Si src/data/stats.json existe (généré par `npm run stats` depuis Firestore),
// ce sont les vrais chiffres de COREX. Sinon, valeurs de démonstration.

export interface Stats {
  source: 'firestore' | 'demo';
  genereLe?: string;
  colisTotal: number;
  colisLivres: number;
  clients: number;
  partenaires: string[];
  hubs: string[];
  villes: string[];
  /** Villes desservies hors du Cameroun. */
  etranger: { ville: string; pays: string }[];
  depuis: number | null;
  delaiMedianHeures: number | null;
}

const DEMO: Stats = {
  source: 'demo',
  colisTotal: 18_400,
  colisLivres: 17_950,
  clients: 2_350,
  partenaires: ['Général Express', 'Touristique Express', 'Garanti Express', 'Buca Voyages', 'Musango', 'Finexs Voyages', 'Avenir Voyages', 'United Express'],
  hubs: ['Douala', 'Yaoundé'],
  villes: ['Bafoussam', 'Bamenda', 'Bertoua', 'Buea', 'Douala', 'Ebolowa', 'Edéa', 'Garoua', 'Kribi', 'Limbe', 'Maroua', 'Ngaoundéré', 'Nkongsamba', 'Yaoundé'],
  etranger: [],
  depuis: 2023,
  delaiMedianHeures: 26,
};

// Import optionnel : le fichier n'existe qu'après `npm run stats`.
const fichiers = import.meta.glob<{ default: Omit<Stats, 'source'> & { source: string } }>('./stats.json', { eager: true });
const reel = Object.values(fichiers)[0]?.default;

/** Complète les listes vides de Firestore par la démo, pour ne jamais afficher une section vide. */
export const stats: Stats = reel
  ? {
      ...DEMO,
      ...reel,
      source: 'firestore',
      partenaires: reel.partenaires?.length ? reel.partenaires : DEMO.partenaires,
      hubs: reel.hubs?.length ? reel.hubs : DEMO.hubs,
      villes: reel.villes?.length ? reel.villes : DEMO.villes,
      etranger: reel.etranger ?? [],
    }
  : DEMO;

/** 18400 -> « 18 400 » (espace fine insécable, usage français). */
/** Nombre total de villes desservies, étranger compris. */
export const nbVilles = stats.villes.length + stats.etranger.length;

/** ["Douala", "Yaoundé", "Bertoua"] -> « Douala, Yaoundé et Bertoua ». */
export const liste = (l: string[]) => new Intl.ListFormat('fr', { type: 'conjunction' }).format(l);

export const nombre = (n: number) => n.toLocaleString('fr-FR').replace(/\s/g, ' ');
