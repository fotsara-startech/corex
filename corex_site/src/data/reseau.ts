// Réseau : agences partenaires, villes desservies, chiffres clés.
// ⚠️ Valeurs de démonstration (noms d'agences et chiffres fictifs).

export const partenaires = ['Général Express', 'Touristique', 'Garanti Express', 'Buca Voyages', 'Musango', '+ 12 autres'];

export const villes: { nom: string; hub?: boolean }[] = [
  { nom: 'Douala', hub: true },
  { nom: 'Yaoundé', hub: true },
  { nom: 'Bafoussam' },
  { nom: 'Bamenda' },
  { nom: 'Buea' },
  { nom: 'Limbe' },
  { nom: 'Kribi' },
  { nom: 'Edéa' },
  { nom: 'Garoua' },
  { nom: 'Maroua' },
  { nom: 'Ngaoundéré' },
  { nom: 'Bertoua' },
];

export const chiffres = [
  { valeur: '18 400', libelle: 'colis livrés depuis 2023' },
  { valeur: '17', libelle: 'agences partenaires' },
  { valeur: '98,2 %', libelle: 'livrés dans le délai annoncé' },
  { valeur: '24 h', libelle: 'délai moyen Douala ⇄ Yaoundé' },
];
