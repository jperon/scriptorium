// Fonctions pures de la page d'un document à modèle : recherche d'un jour, comptes.

export function normaliser(texte) {
  return texte
    .normalize("NFD")
    .replace(/\p{Diacritic}/gu, "")
    .toLowerCase()
    .replace(/æ/g, "ae")
    .replace(/œ/g, "oe")
    .replace(/\s+/g, " ")
    .trim();
}

// Tous les mots cherchés figurent dans le texte.
export function correspond(texte, requete) {
  const net = normaliser(texte);
  return normaliser(requete)
    .split(" ")
    .every((mot) => net.includes(mot));
}

// « 3 jours choisis », « aucune période choisie »… (même règle que
// lua/scriptorium/web/contenu.lua).
export function compte(nombre, chose) {
  const e = chose === "jour" ? "" : "e";
  if (nombre === 0) {
    return `${e ? "aucune" : "aucun"} ${chose} choisi${e}`;
  }
  const s = nombre > 1 ? "s" : "";
  return `${nombre} ${chose}${s} choisi${e}${s}`;
}

function resumeLivre(nombre, singulier, pluriel, vide) {
  if (nombre === 0) {
    return vide;
  }
  return `Le livre contiendra ${nombre} ${nombre > 1 ? pluriel : singulier}.`;
}

// « choix » : { mode, jours, periodes, parties, entier }.
export function resume({ mode, jours, periodes, parties, entier }) {
  if (mode === "jours") {
    return resumeLivre(jours, "jour", "jours", "Aucun jour choisi pour l’instant.");
  }
  if (mode === "periodes") {
    return resumeLivre(
      periodes,
      "période",
      "périodes",
      "Aucune période choisie pour l’instant.",
    );
  }
  if (entier) {
    return "Le livre contiendra tout le modèle (première gravure : plusieurs heures).";
  }
  return resumeLivre(parties, "partie", "parties", "Aucune partie choisie pour l’instant.");
}
