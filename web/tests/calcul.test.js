// Tests des calculs purs de l'afficheur PDF.
import test from "node:test";
import assert from "node:assert/strict";
import {
  borneLargeur,
  chargementActuel,
  commencerChargement,
  decalagePage,
  defilementPourPosition,
  largeurMemorisee,
  pageCourante,
  pagesVisibles,
  positionDepuisDefilement,
} from "../src/calcul.js";

test("pagesVisibles : seulement les pages qui croisent la vue, marge comprise", () => {
  const hauteurs = [100, 100, 100, 100, 100];
  assert.deepEqual(pagesVisibles(hauteurs, 0, 100, 0), [0]);
  assert.deepEqual(pagesVisibles(hauteurs, 50, 100, 0), [0, 1]);
  assert.deepEqual(pagesVisibles(hauteurs, 100, 100, 0), [1]);
  assert.deepEqual(pagesVisibles(hauteurs, 99, 1, 0), [0]);
  assert.deepEqual(pagesVisibles(hauteurs, 0, 100, 100), [0, 1]);
  assert.deepEqual(pagesVisibles(hauteurs, 250, 100, 100), [1, 2, 3, 4]);
  assert.deepEqual(pagesVisibles(hauteurs, 500, 100, 0), []);
  assert.deepEqual(pagesVisibles([], 0, 100, 0), []);
  // Grand document : seules les pages proches sont retenues.
  const mille = Array.from({ length: 1500 }, () => 200);
  const vus = pagesVisibles(mille, 1000 * 200, 800, 200);
  assert.ok(vus.length <= 8, `trop de pages visibles : ${vus.length}`);
  assert.ok(vus.includes(1000));
  assert.ok(!vus.includes(0) && !vus.includes(1499));
});

test("pagesVisibles : les pages de taille nulle sont ignorées", () => {
  assert.deepEqual(pagesVisibles([100, 0, 100], 0, 100, 0), [0]);
  assert.deepEqual(pagesVisibles([100, 0, 100], 100, 100, 0), [2]);
});

test("pageCourante : page la plus visible, bornée aux extrémités", () => {
  const hauteurs = [100, 100, 100];
  assert.equal(pageCourante(hauteurs, 0, 100), 0);
  assert.equal(pageCourante(hauteurs, 60, 100), 1);
  assert.equal(pageCourante(hauteurs, 20, 100), 0);
  assert.equal(pageCourante(hauteurs, 250, 100), 2);
  assert.equal(pageCourante(hauteurs, -50, 100), 0);
  assert.equal(pageCourante(hauteurs, 1000, 100), 2);
  assert.equal(pageCourante([], 0, 100), 0);
});

test("position : page et fraction conservées au changement de zoom", () => {
  const avant = [400, 400, 400];
  const pos = positionDepuisDefilement(avant, 600);
  assert.deepEqual(pos, { page: 1, fraction: 0.5 });
  assert.equal(defilementPourPosition(avant, pos.page, pos.fraction), 600);

  const apres = avant.map((h) => h * 2);
  const nouveau = defilementPourPosition(apres, pos.page, pos.fraction);
  assert.equal(nouveau, 1200);
  assert.deepEqual(positionDepuisDefilement(apres, nouveau), { page: 1, fraction: 0.5 });
});

test("position : bornes et pages de hauteurs différentes", () => {
  const hauteurs = [300, 500, 200];
  assert.deepEqual(positionDepuisDefilement(hauteurs, 0), { page: 0, fraction: 0 });
  assert.deepEqual(positionDepuisDefilement(hauteurs, 300), { page: 1, fraction: 0 });
  assert.deepEqual(positionDepuisDefilement(hauteurs, 550), { page: 1, fraction: 0.5 });
  assert.deepEqual(positionDepuisDefilement(hauteurs, 1000), { page: 2, fraction: 1 });
  assert.equal(decalagePage(hauteurs, 0), 0);
  assert.equal(decalagePage(hauteurs, 1), 300);
  assert.equal(decalagePage(hauteurs, 2), 800);
  assert.equal(decalagePage(hauteurs, 3), 1000);
  assert.equal(defilementPourPosition([], 0, 0.5), 0);
  assert.equal(defilementPourPosition(hauteurs, 99, 0.5), 900);
});

test("largeur mémorisée : la moitié sans valeur lisible, bornée sinon", () => {
  for (const absente of [null, undefined, "", "  ", "abc", "NaN", "Infinity"]) {
    assert.equal(largeurMemorisee(absente), 50, String(absente));
  }
  assert.equal(largeurMemorisee("35"), 35);
  assert.equal(largeurMemorisee("0"), 20);
  assert.equal(largeurMemorisee("-5"), 20);
  assert.equal(largeurMemorisee("100"), 80);
  assert.equal(borneLargeur(10), 20);
  assert.equal(borneLargeur(90), 80);
});

test("chargement d'aperçu : un lent dépassé par un rapide, seul le second s'affiche", () => {
  let courant = 0;
  const lent = commencerChargement(courant);
  courant = lent;
  const rapide = commencerChargement(courant);
  courant = rapide;
  // Le rapide a pris la main.
  assert.equal(chargementActuel(courant, rapide), true);
  assert.equal(chargementActuel(courant, lent), false);
  // Simulation : le lent finit après le rapide => ignoré, le rapide s'applique.
  let affiche = null;
  const finir = (id, nom) => { if (chargementActuel(courant, id)) affiche = nom; };
  finir(rapide, "partition");
  finir(lent, "livre");
  assert.equal(affiche, "partition");
});
