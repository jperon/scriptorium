// Icônes et libellés des boutons créés en JS. U+FE0E (variante texte) sur les
// caractères qui l'admettent dans la barre d'insertion, pour un rendu uni.

// Portée grégorienne : quatre lignes rouges, clé d'ut et une note carrée.
// Aucun caractère courant ne la représente.
const PORTEE_GREGORIENNE = '<svg viewBox="0 0 22 20" width="19" height="17" aria-hidden="true">' +
  '<path d="M0 2.5H22M0 7.5H22M0 12.5H22M0 17.5H22" stroke="#d64545"/>' +
  '<path d="M3 3.5L9 2V6L5.5 6.8V8.2L9 9V13L3 11.5Z" fill="currentColor"/>' +
  '<path d="M14 10.3h4.4v4.4h-4.4z" fill="currentColor"/></svg>';

export const ICONES = {
  annuler: { icone: "✖", libelle: "Annuler" },
  annulerRetrait: { icone: "✖", libelle: "Annuler le retrait" },
  retirer: { icone: "🗑", libelle: "Retirer" },
  ajouter: { icone: "➕", libelle: "Ajouter" },
  creer: { icone: "➕", libelle: "Créer" },
  creerOuvrir: { icone: "➕", libelle: "Créer et ouvrir" },
  partition: { icone: "➕", libelle: "Partition" },
  titre: { icone: "𝐓", libelle: "Titre" },
  gras: { icone: "G", libelle: "Gras" },
  italique: { icone: "I", libelle: "Italique" },
  rouge: { icone: "🖍︎", libelle: "Rouge" },
  chant: { icone: PORTEE_GREGORIENNE, libelle: "Grégorien (gabc)" },
  musique: { icone: "🎵︎", libelle: "Musique (ly)" },
  image: { icone: "🖼︎", libelle: "Image" },
  saut: { icone: "⤓", libelle: "Saut" },
  pdf: { icone: "🔎︎", libelle: "↔ PDF" },
};

// Icône (texte, ou dessin SVG de ce fichier) seule, libellé en infobulle (suivi
// de l'explication éventuelle) et aria-label ; ajoute la classe des boutons carrés.
export function habiller(bouton, icone, libelle, explication) {
  if (icone.startsWith("<svg")) bouton.innerHTML = icone;
  else bouton.textContent = icone;
  bouton.title = explication ? `${libelle} — ${explication}` : libelle;
  bouton.setAttribute("aria-label", libelle);
  bouton.classList.add("icone");
  return bouton;
}
