import { test } from "node:test";
import assert from "node:assert/strict";
import { compte, correspond, normaliser, resume } from "../src/recherche.js";

test("normaliser ignore accents, casse et ligatures", () => {
  assert.equal(normaliser("  Féria  VI in Parasceve "), "feria vi in parasceve");
  assert.equal(normaliser("Sǽculi Paschæ"), "saeculi paschae");
});

test("correspond exige tous les mots, dans n'importe quel ordre", () => {
  assert.ok(correspond("Dominica II Adventus. Adv2", "advent dominica"));
  assert.ok(correspond("In Nativitate Dómini", "domini"));
  assert.ok(correspond("Dominica Paschæ", "paschae"));
  assert.ok(correspond("quoi que ce soit", ""));
  assert.ok(!correspond("Dominica I Adventus", "epiphania"));
});

test("compte accorde en genre et en nombre", () => {
  assert.equal(compte(0, "jour"), "aucun jour choisi");
  assert.equal(compte(1, "jour"), "1 jour choisi");
  assert.equal(compte(3, "jour"), "3 jours choisis");
  assert.equal(compte(0, "période"), "aucune période choisie");
  assert.equal(compte(2, "partie"), "2 parties choisies");
});

test("resume dit ce que contiendra le livre", () => {
  const choix = { mode: "jours", jours: 3, periodes: 1, parties: 2, entier: true };
  assert.equal(resume(choix), "Le livre contiendra 3 jours.");
  assert.equal(resume({ ...choix, jours: 1 }), "Le livre contiendra 1 jour.");
  assert.equal(resume({ ...choix, jours: 0 }), "Aucun jour choisi pour l’instant.");
  assert.equal(resume({ ...choix, mode: "periodes" }), "Le livre contiendra 1 période.");
  assert.equal(resume({ ...choix, mode: "periodes", periodes: 0 }),
    "Aucune période choisie pour l’instant.");
  assert.equal(resume({ ...choix, mode: "periodes", periodes: 2 }),
    "Le livre contiendra 2 périodes.");
  assert.equal(resume({ ...choix, mode: "sections" }),
    "Le livre contiendra tout le modèle (première gravure : plusieurs heures).");
  assert.equal(
    resume({ ...choix, mode: "sections", entier: false }),
    "Le livre contiendra 2 parties.",
  );
  assert.equal(
    resume({ ...choix, mode: "sections", entier: false, parties: 1 }),
    "Le livre contiendra 1 partie.",
  );
  assert.equal(
    resume({ ...choix, mode: "sections", entier: false, parties: 0 }),
    "Aucune partie choisie pour l’instant.",
  );
});
