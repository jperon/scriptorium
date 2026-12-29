// Confort de la page d'un document à modèle : recherche d'un jour, comptes et résumé
// tenus à jour. Sans ce script, tous les jours restent visibles.

import { compte, correspond, resume } from "./recherche.js";

function initialiser() {
  const formulaire = document.querySelector("form.modele");
  if (!formulaire) return;
  const champ = document.getElementById("chercher-jour");
  const sections = Array.from(formulaire.querySelectorAll(".bloc-jours details"));
  const coches = (racine, nom) =>
    racine.querySelectorAll(`input[name="${nom}"]:checked`).length;

  const majComptes = () => {
    for (const section of sections) {
      const n = coches(section, "jour");
      section.querySelector(".compte-section").textContent = n
        ? ` (${n} choisi(s))`
        : "";
    }
    const jours = coches(formulaire, "jour");
    document.getElementById("compte-jours").textContent = compte(jours, "jour");
    const principales = formulaire.querySelectorAll(
      'input[name="section"][data-entier]',
    );
    document.getElementById("resume-gravure").textContent = resume({
      mode: formulaire.elements.mode.value,
      jours,
      periodes: coches(formulaire, "periode"),
      parties: coches(formulaire, "section"),
      entier: Array.from(principales).every((c) => c.checked),
    });
  };

  // Sections dépliées avant la recherche, à rétablir quand elle est effacée.
  let depliees = null;
  const filtrer = () => {
    const requete = champ.value.trim();
    if (requete && !depliees) depliees = sections.map((s) => s.open);
    let trouves = 0;
    sections.forEach((section, i) => {
      let visibles = 0;
      for (const jour of section.querySelectorAll(".jour")) {
        jour.hidden =
          Boolean(requete) && !correspond(jour.dataset.recherche, requete);
        if (!jour.hidden) visibles += 1;
      }
      section.hidden = visibles === 0;
      if (requete) section.open = visibles > 0;
      else if (depliees) section.open = depliees[i];
      trouves += visibles;
    });
    if (!requete) depliees = null;
    document.getElementById("aucun-jour").hidden = trouves > 0;
  };

  document.getElementById("recherche-jours").hidden = false;
  champ.addEventListener("input", filtrer);
  // Entrée dans la recherche n'enregistre pas le formulaire.
  champ.addEventListener("keydown", (evenement) => {
    if (evenement.key === "Enter") evenement.preventDefault();
  });
  formulaire.addEventListener("change", majComptes);
  majComptes();
}

initialiser();
