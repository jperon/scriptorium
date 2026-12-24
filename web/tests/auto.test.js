// Tests de l'automate pur de gravure automatique.
import test from "node:test";
import assert from "node:assert/strict";
import {
  creerEtatAuto,
  DELAI_AUTO,
  prochaineEcheance,
  reduireAuto,
} from "../src/auto.js";

function evenement(etat, type, donnees = {}) {
  const resultat = reduireAuto(etat, { type, ...donnees });
  return resultat;
}

test("anti-rebond : la dernière frappe relance le délai de 1,5 s", () => {
  let etat = creerEtatAuto();
  ({ etat } = evenement(etat, "frappe", { actif: true, texte: "A", maintenant: 0 }));
  assert.equal(prochaineEcheance(etat), DELAI_AUTO);
  ({ etat } = evenement(etat, "frappe", { actif: true, texte: "AB", maintenant: 1000 }));
  assert.equal(prochaineEcheance(etat), 1000 + DELAI_AUTO);

  let r = evenement(etat, "echeance", { maintenant: 2400 });
  assert.deepEqual(r.actions, []);
  r = evenement(r.etat, "echeance", { maintenant: 2500 });
  assert.deepEqual(r.actions, [{ type: "graver", texte: "AB" }]);
  assert.equal(r.etat.gravureEnCours, true);
  assert.equal(r.etat.gravureTexte, "AB");
  assert.equal(r.etat.dernierLance, "AB");
});

test("gravure en cours : le texte suivant attend la fin, sans doublon", () => {
  let etat = creerEtatAuto();
  ({ etat } = evenement(etat, "echeance", {
    maintenant: 0,
  }));
  etat = { ...etat, echeance: 0, textePlanifie: "T1" };
  let r = evenement(etat, "echeance", { maintenant: 0 });
  assert.deepEqual(r.actions, [{ type: "graver", texte: "T1" }]);
  etat = r.etat;

  // Nouvelle frappe T2 pendant la gravure de T1, échéance atteinte.
  etat = evenement(etat, "frappe", { actif: true, texte: "T2", maintenant: 100 }).etat;
  r = evenement(etat, "echeance", { maintenant: 1600 });
  assert.deepEqual(r.actions, []);
  assert.equal(r.etat.attenteTexte, "T2");
  etat = r.etat;

  r = evenement(etat, "fin-gravure", {});
  assert.deepEqual(r.actions, [{ type: "graver", texte: "T2" }]);
  assert.equal(r.etat.gravureEnCours, true);
  assert.equal(r.etat.gravureTexte, "T2");
});

test("jamais deux gravures pour le même texte", () => {
  let etat = creerEtatAuto();
  etat = evenement(etat, "frappe", { actif: true, texte: "T", maintenant: 0 }).etat;
  etat = evenement(etat, "echeance", { maintenant: 1500 }).etat;
  assert.equal(etat.dernierLance, "T");

  // Pendant la même gravure, une frappe revenue au même texte n'attend pas.
  etat = evenement(etat, "frappe", { actif: true, texte: "T", maintenant: 2000 }).etat;
  const pendant = evenement(etat, "echeance", { maintenant: 3500 });
  assert.deepEqual(pendant.actions, []);
  assert.equal(pendant.etat.attenteTexte, null);

  // Une fois finie, le même texte ne relance pas.
  etat = evenement(pendant.etat, "fin-gravure", {}).etat;
  etat = evenement(etat, "frappe", { actif: true, texte: "T", maintenant: 5000 }).etat;
  const apres = evenement(etat, "echeance", { maintenant: 6500 });
  assert.deepEqual(apres.actions, []);
  assert.equal(apres.etat.dernierLance, "T");
});

test("une nouvelle frappe remplace un texte en attente et désactive annule tout", () => {
  let etat = creerEtatAuto();
  etat = evenement(etat, "echeance", { maintenant: 0 }).etat;
  etat = { ...etat, gravureEnCours: true, gravureTexte: "T1", dernierLance: "T1" };
  etat = evenement(etat, "frappe", { actif: true, texte: "T2", maintenant: 0 }).etat;
  etat = evenement(etat, "echeance", { maintenant: 1500 }).etat;
  assert.equal(etat.attenteTexte, "T2");
  // T3 tapé avant la fin de la gravure : T2 n'est plus en attente.
  etat = evenement(etat, "frappe", { actif: true, texte: "T3", maintenant: 1600 }).etat;
  assert.equal(etat.attenteTexte, null);
  let r = evenement(etat, "fin-gravure", {});
  assert.deepEqual(r.actions, []);
  etat = r.etat;
  // T3 atteint son échéance.
  r = evenement(etat, "echeance", { maintenant: 3100 });
  assert.deepEqual(r.actions, [{ type: "graver", texte: "T3" }]);
  etat = r.etat;

  // La case décochée pendant une gravure garde la gravure en cours mais
  // n'en relance pas.
  etat = evenement(etat, "frappe", { actif: true, texte: "T4", maintenant: 3200 }).etat;
  etat = evenement(etat, "echeance", { maintenant: 4700 }).etat;
  assert.equal(etat.attenteTexte, "T4");
  etat = evenement(etat, "desactiver", {}).etat;
  assert.equal(etat.attenteTexte, null);
  r = evenement(etat, "fin-gravure", {});
  assert.deepEqual(r.actions, []);
});

test("gravure manuelle : annule l'échéance du même texte et le retient", () => {
  let etat = creerEtatAuto();
  etat = evenement(etat, "frappe", { actif: true, texte: "M", maintenant: 0 }).etat;
  etat = evenement(etat, "gravure-manuelle", { texte: "M" }).etat;
  assert.equal(etat.echeance, null);
  assert.equal(etat.gravureEnCours, true);
  assert.equal(etat.dernierLance, "M");
  let r = evenement(etat, "echeance", { maintenant: 1500 });
  assert.deepEqual(r.actions, []);
});
