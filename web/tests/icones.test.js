import { test } from "node:test";
import assert from "node:assert/strict";
import { ICONES, habiller } from "../src/icones.js";

function fauxBouton() {
  const classes = new Set();
  return {
    textContent: "",
    title: "",
    classes,
    classList: { add: (c) => classes.add(c) },
    setAttribute(nom, valeur) {
      this[nom] = valeur;
    },
  };
}

test("habiller : icône seule, libellé en infobulle et aria-label", () => {
  const b = fauxBouton();
  habiller(b, "💾", "Enregistrer");
  assert.equal(b.textContent, "💾");
  assert.equal(b.title, "Enregistrer");
  assert.equal(b["aria-label"], "Enregistrer");
  assert.ok(b.classes.has("icone"));
});

test("habiller : l'explication suit le libellé dans le title seul", () => {
  const b = fauxBouton();
  habiller(b, "🖨", "Enregistrer et graver", "Compose le document et crée le PDF");
  assert.equal(b.textContent, "🖨");
  assert.equal(b.title, "Enregistrer et graver — Compose le document et crée le PDF");
  assert.equal(b["aria-label"], "Enregistrer et graver");
});

test("icônes de la barre d'insertion, avec variante texte", () => {
  const attendu = {
    titre: "𝐓",
    gras: "G",
    italique: "I",
    rouge: "🖍︎",
    musique: "🎵︎",
    image: "🖼︎",
    saut: "⤓",
    pdf: "🔎︎",
    annuler: "✖",
    retirer: "🗑",
    ajouter: "➕",
    creer: "➕",
    creerOuvrir: "➕",
  };
  for (const [cle, icone] of Object.entries(attendu)) {
    assert.equal(ICONES[cle].icone, icone, cle);
    assert.ok(ICONES[cle].libelle, cle);
  }
});

test("chant : portée grégorienne dessinée, de quatre lignes", () => {
  const { icone, libelle } = ICONES.chant;
  assert.match(icone, /^<svg [^>]*aria-hidden="true">.*<\/svg>$/);
  assert.equal(icone.match(/M0 [\d.]+H22/g).length, 4);
  const b = fauxBouton();
  habiller(b, icone, libelle);
  assert.equal(b.innerHTML, icone);
  assert.equal(b.textContent, "");
  assert.equal(b["aria-label"], "Grégorien (gabc)");
});
