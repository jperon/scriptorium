// Calculs purs de l'afficheur PDF : pages visibles et conservation de la
// position dans le document. Les pages sont numérotées à partir de 0 ici.

// Indices des pages dont la zone [haut - marge, bas + marge] croise la vue
// [defilement, defilement + hauteurVue].
export function pagesVisibles(hauteurs, defilement, hauteurVue, marge = 0) {
  const visibles = [];
  const debut = defilement - marge;
  const fin = defilement + hauteurVue + marge;
  let haut = 0;
  for (let i = 0; i < hauteurs.length; i++) {
    const h = Math.max(0, hauteurs[i] || 0);
    const bas = haut + h;
    if (h > 0 && bas > debut && haut < fin) {
      visibles.push(i);
    }
    haut = bas;
  }
  return visibles;
}

// Page qui occupe la plus grande partie de la vue (la première en cas
// d'égalité, ou la première / dernière si la vue est hors du document).
export function pageCourante(hauteurs, defilement, hauteurVue) {
  const debut = defilement;
  const fin = defilement + Math.max(0, hauteurVue);
  let haut = 0;
  let meilleure = -1;
  let meilleur = 0;
  for (let i = 0; i < hauteurs.length; i++) {
    const h = Math.max(0, hauteurs[i] || 0);
    const bas = haut + h;
    const commun = Math.min(bas, fin) - Math.max(haut, debut);
    if (commun > meilleure) {
      meilleure = commun;
      meilleur = i;
    }
    haut = bas;
  }
  if (meilleure > 0) {
    return meilleur;
  }
  if (hauteurs.length === 0) {
    return 0;
  }
  return defilement < 0 ? 0 : hauteurs.length - 1;
}

// Position du haut de la vue : page (0 ou plus) et fraction dans la page.
export function positionDepuisDefilement(hauteurs, defilement) {
  if (hauteurs.length === 0) {
    return { page: 0, fraction: 0 };
  }
  const cible = Math.max(0, defilement);
  let haut = 0;
  for (let i = 0; i < hauteurs.length; i++) {
    const h = Math.max(0, hauteurs[i] || 0);
    const bas = haut + h;
    if (h > 0 && (cible < bas || i === hauteurs.length - 1)) {
      const fraction = Math.max(0, Math.min(1, (cible - haut) / h));
      return { page: i, fraction };
    }
    haut = bas;
  }
  return { page: hauteurs.length - 1, fraction: 1 };
}

// Défilement qui place la même page et la même fraction en haut de la vue.
export function defilementPourPosition(hauteurs, page, fraction) {
  if (hauteurs.length === 0) {
    return 0;
  }
  const index = Math.max(0, Math.min(hauteurs.length - 1, page));
  let haut = 0;
  for (let i = 0; i < index; i++) {
    haut += Math.max(0, hauteurs[i] || 0);
  }
  const h = Math.max(0, hauteurs[index] || 0);
  const f = Math.max(0, Math.min(1, fraction));
  return haut + f * h;
}

// Décalage du haut d'une page dans la liste.
export function decalagePage(hauteurs, page) {
  const index = Math.max(0, Math.min(hauteurs.length, page));
  let haut = 0;
  for (let i = 0; i < index; i++) {
    haut += Math.max(0, hauteurs[i] || 0);
  }
  return haut;
}

// Largeur du panneau de saisie, en pourcentage, à partir de la valeur
// mémorisée (texte, ou null si rien ne l'est). « Number(null) » vaut 0 : sans
// ce contrôle, la saisie s'ouvrirait à la largeur minimale.
export const LARGEUR_SAISIE = { min: 20, max: 80, defaut: 50 };
export const LARGEUR_PLAN = { min: 12, max: 45, defaut: 22 };

export function borneLargeur(valeur, bornes = LARGEUR_SAISIE) {
  return Math.max(bornes.min, Math.min(bornes.max, valeur));
}

export function largeurMemorisee(texte, bornes = LARGEUR_SAISIE) {
  if (texte === null || texte === undefined || String(texte).trim() === "") {
    return bornes.defaut;
  }
  const valeur = Number(texte);
  return Number.isFinite(valeur) ? borneLargeur(valeur, bornes) : bornes.defaut;
}

// Identifiant d'un chargement d'aperçu : un nouveau chargement dépasse
// l'ancien, qui doit alors s'arrêter sans rien modifier.
export function commencerChargement(courant) {
  return (courant || 0) + 1;
}

export function chargementActuel(courant, id) {
  return courant === id;
}
