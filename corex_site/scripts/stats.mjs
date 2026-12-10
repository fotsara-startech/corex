// Lit les chiffres réels de COREX dans Firestore et les écrit dans
// src/data/stats.json, utilisé au build par le site.
//
// Usage (depuis corex_site/) :
//   $env:GOOGLE_APPLICATION_CREDENTIALS = "C:\chemin\hors-du-depot\cle-corex.json"
//   npm run stats
//
// La clé de compte de service se génère dans la console Firebase :
// Paramètres du projet > Comptes de service > Générer une nouvelle clé privée.
// Ne la placez JAMAIS dans le dépôt.
//
// Ce script ne lit QUE des agrégats et des informations publiques :
// comptages, noms des agences partenaires, villes, dates. Aucun montant, aucun
// chiffre d'affaires, aucune donnée de client n'est écrit dans stats.json.

import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

const PROJET = process.env.COREX_FIREBASE_PROJECT ?? 'corex-a1c1e';
const SORTIE = fileURLToPath(new URL('../src/data/stats.json', import.meta.url));

if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  console.error(
    'GOOGLE_APPLICATION_CREDENTIALS n\'est pas défini.\n' +
      'Générez une clé de compte de service (console Firebase > Paramètres > Comptes de service),\n' +
      'enregistrez-la HORS du dépôt, puis :\n' +
      '  $env:GOOGLE_APPLICATION_CREDENTIALS = "C:\\chemin\\cle.json"; npm run stats',
  );
  process.exit(1);
}

initializeApp({ credential: applicationDefault(), projectId: PROJET });
const db = getFirestore();

const compter = async (q) => (await q.count().get()).data().count;
const nettoyer = (v) => (typeof v === 'string' ? v.trim() : '');
// Les noms sont saisis à la main dans l'application : majuscules, sans
// accents, parfois plusieurs villes sur une ligne (« YAOUNDE - EDEA »).
const sansAccent = (v) => v.normalize('NFD').replace(/\p{M}/gu, '').toUpperCase();
const enTitre = (v) =>
  v.toLowerCase().replace(/(^|[\s'-])(\p{L})/gu, (_, sep, c) => sep + c.toUpperCase());

/** Orthographe correcte des villes connues (clé : majuscules sans accent). */
const VILLES = {
  YAOUNDE: 'Yaoundé', NGAOUNDERE: 'Ngaoundéré', EDEA: 'Édéa', ESEKA: 'Éséka',
  DSHANG: 'Dschang', DSCHANG: 'Dschang', SANGMELIMA: 'Sangmélima', BANGANGTE: 'Bangangté',
  IDINAU: 'Idenau', IDENAU: 'Idenau', MUTENGUENE: 'Mutengene', 'GAROUA BOULAI': 'Garoua-Boulaï',
};
/** Pays saisis comme des villes : ignorés (la ville suffit). */
const PAYS = new Set(['GABON', 'CAMEROUN', 'TCHAD', 'GUINEE EQUATORIALE']);
/** Villes hors du Cameroun, mises en avant sur le site. */
const ETRANGER = { LIBREVILLE: 'Gabon' };

function villesDe(brut) {
  return nettoyer(brut)
    .split(/\s*[-–,/]\s*/)
    .map((v) => v.replace(/\s+/g, ' ').trim())
    .filter((v) => v.length > 1 && !PAYS.has(sansAccent(v)))
    .map((v) => VILLES[sansAccent(v)] ?? enTitre(v));
}

/** Entrées de agencesTransport qui ne sont pas des compagnies de voyage. */
const PAS_PARTENAIRE = /COREX|CHAUFFEUR|BUREAU/;
const titre = enTitre;

async function main() {
  const colis = db.collection('colis');

  const [colisTotal, colisLivres, clients] = await Promise.all([
    compter(colis),
    compter(colis.where('statut', 'in', ['livre', 'retire'])),
    compter(db.collection('clients')),
  ]);

  // Agences partenaires (compagnies de transport) : noms publics + villes.
  const transport = await db.collection('agencesTransport').get();
  const partenaires = [];
  const villes = new Set();
  for (const d of transport.docs) {
    const a = d.data();
    if (a.isActive === false) continue;
    const nom = nettoyer(a.nom).replace(/\s+/g, ' ');
    if (nom && !PAS_PARTENAIRE.test(sansAccent(nom))) partenaires.push(enTitre(nom));
    for (const v of a.villesDesservies ?? []) villesDe(v).forEach((x) => villes.add(x));
  }

  // Agences COREX : leurs villes sont les « hubs ».
  const agences = await db.collection('agences').get();
  const hubs = new Set();
  for (const d of agences.docs) {
    const a = d.data();
    if (a.isActive === false) continue;
    for (const v of villesDe(a.ville)) {
      hubs.add(v);
      villes.add(v);
    }
  }

  // Villes des zones de livraison.
  const zones = await db.collection('zones').get();
  for (const d of zones.docs) {
    villesDe(d.data().ville).forEach((v) => villes.add(v));
  }

  // Ancienneté : premier colis collecté.
  const premier = await colis.orderBy('dateCollecte', 'asc').limit(1).get();
  const depuis = premier.empty ? null : premier.docs[0].data().dateCollecte?.toDate()?.getFullYear() ?? null;

  // Délai médian collecte -> livraison, sur les 400 dernières livraisons.
  const recents = await colis.orderBy('dateLivraison', 'desc').limit(400).select('dateCollecte', 'dateLivraison').get();
  const heures = recents.docs
    .map((d) => {
      const { dateCollecte, dateLivraison } = d.data();
      if (!dateCollecte || !dateLivraison) return null;
      const h = (dateLivraison.toMillis() - dateCollecte.toMillis()) / 36e5;
      return h > 0 && h < 24 * 30 ? h : null; // écarte les valeurs aberrantes
    })
    .filter((h) => h !== null)
    .sort((a, b) => a - b);
  // En dessous de 50 livraisons datées, la médiane ne veut rien dire.
  const delaiMedianHeures = heures.length >= 50 ? Math.round(heures[Math.floor(heures.length / 2)]) : null;

  const stats = {
    source: 'firestore',
    projet: PROJET,
    genereLe: new Date().toISOString(),
    colisTotal,
    colisLivres,
    clients,
    partenaires: [...new Map(partenaires.map((p) => [sansAccent(p), p])).values()].sort((a, b) => a.localeCompare(b, 'fr')),
    hubs: [...hubs].sort((a, b) => a.localeCompare(b, 'fr')),
    villes: [...villes].filter((v) => !ETRANGER[sansAccent(v)]).sort((a, b) => a.localeCompare(b, 'fr')),
    etranger: [...villes].filter((v) => ETRANGER[sansAccent(v)]).map((v) => ({ ville: v, pays: ETRANGER[sansAccent(v)] })),
    depuis,
    delaiMedianHeures,
    echantillonDelai: heures.length,
  };

  writeFileSync(SORTIE, JSON.stringify(stats, null, 2) + '\n', 'utf8');
  console.log(`Écrit ${SORTIE}`);
  console.log({ ...stats, partenaires: stats.partenaires.length + ' agences', villes: stats.villes.length + ' villes' });
}

main().catch((e) => {
  console.error('Échec de la lecture Firestore :', e.message);
  process.exit(1);
});
