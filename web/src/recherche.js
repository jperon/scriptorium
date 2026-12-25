// Fonctions pures de la page d'un modele : recherche d'un jour, comptes.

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

// « choix » : { mode, jours, periodes, parties, entier }.
export function resume({ mode, jours, periodes, parties, entier }) {
  let texte;
  if (mode === "jours") {
    texte = compte(jours, "jour");
  } else if (mode === "periodes") {
    texte = compte(periodes, "période");
  } else if (entier) {
    texte = "livre entier : peut durer plusieurs heures la première fois";
  } else {
    texte = compte(parties, "partie");
  }
  return `Le livre contiendra : ${texte}.`;
}
