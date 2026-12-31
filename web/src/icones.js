// Icônes et libellés des boutons créés en JS. U+FE0E (variante texte) sur les
// caractères qui l'admettent dans la barre d'insertion, pour un rendu uni.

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
  chant: { icone: "🎼︎", libelle: "Chant" },
  musique: { icone: "🎵︎", libelle: "Musique" },
  image: { icone: "🖼︎", libelle: "Image" },
  saut: { icone: "⤓", libelle: "Saut" },
  pdf: { icone: "🔎︎", libelle: "↔ PDF" },
};

// Icône seule, libellé en infobulle (suivi de l'explication éventuelle) et
// aria-label ; ajoute la classe des boutons carrés.
export function habiller(bouton, icone, libelle, explication) {
  bouton.textContent = icone;
  bouton.title = explication ? `${libelle} — ${explication}` : libelle;
  bouton.setAttribute("aria-label", libelle);
  bouton.classList.add("icone");
  return bouton;
}
