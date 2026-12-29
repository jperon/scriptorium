import { test } from "node:test";
import assert from "node:assert/strict";
import { analyser } from "../src/completion.js";

const donnees = { polices: ["Linux Libertine O"], fichiers: ["a.png", "b.gabc"] };
const labels = (texte) => analyser(texte, donnees)?.options.map((o) => o.label);

test("commandes après une barre oblique", () => {
  const r = analyser("abc \\str", donnees);
  assert.equal(r.de, 4);
  assert.ok(r.commande);
  assert.ok(labels("\\").includes("\\strong"));
  assert.equal(analyser("fin \\\\", donnees), null);
});

test("dans un bloc de chant, seulement sa fermeture", () => {
  assert.deepEqual(labels("\\begin{gabc}\n(c4) \\"), ["\\end"]);
  assert.ok(labels("\\begin{gabc}\n\\end{gabc}\n\\").length > 5);
});

test("environnements, modules, polices, fichiers, options", () => {
  assert.ok(labels("\\begin{").includes("gabc"));
  assert.ok(labels("\\begin[initial=none]{ra").includes("raw"));
  assert.ok(labels("\\use[module=").includes("packages.color"));
  assert.deepEqual(labels("\\font[family="), ["Linux Libertine O"]);
  assert.deepEqual(labels("\\img[src="), ["a.png"]);
  assert.deepEqual(labels("\\gabcfile{"), ["b.gabc"]);
  assert.ok(labels("\\font[size=10pt,").includes("family"));
  assert.ok(labels("\\begin[").includes("papersize"));
  assert.equal(analyser("du texte", donnees), null);
});

test("bloc LilyPond littéral : modèle depuis « \\begin », fermeture", () => {
  const raw = analyser("abc\n\\begin{ra", donnees).options.find((o) => o.label === "raw");
  assert.equal(raw.depuis, 4);
  assert.match(raw.modele, /^\\begin\[type=lilypond\]\{raw\}\n\$\{\}\n\\end\{raw\}$/);
  const ouvert = "\\begin[type=lilypond]{raw}\n{ c4 }\n";
  assert.deepEqual(labels(ouvert + "\\"), ["\\end"]);
  assert.deepEqual(labels(ouvert + "\\end{"), ["raw"]);
  assert.ok(labels(ouvert + "\\end{raw}\n\\").length > 5);
});


test("commandes du modèle : seulement pour un document à modèle", () => {
  const modele = { ...donnees, fichiers: ["a.png", "b.gabc"], modele: true };
  for (const commande of ["\\sectio", "\\dies", "\\cantus", "\\versus"]) {
    assert.ok(analyser("\\", modele)?.options.some((o) => o.label === commande));
    assert.ok(!analyser("\\", donnees)?.options.some((o) => o.label === commande));
  }
  assert.ok(analyser("\\dies[", modele)?.options.some((o) => o.label === "clavis"));
  assert.ok(analyser("\\dies[", modele)?.options.some((o) => o.label === "gradus"));
  assert.ok(analyser("\\dies[", modele)?.options.some((o) => o.label === "date"));
  assert.ok(analyser("\\cantus[", modele)?.options.some((o) => o.label === "hic"));
  assert.ok(analyser("\\cantus[", modele)?.options.some((o) => o.label === "nota"));
  assert.ok(analyser("\\cantus[", modele)?.options.some((o) => o.label === "suite"));
  assert.ok(analyser("\\sectio[", modele)?.options.some((o) => o.label === "id"));
  assert.deepEqual(analyser("\\cantus{", modele)?.options.map((o) => o.label), ["b.gabc"]);
  assert.equal(analyser("\\cantus{", donnees)?.options, undefined);
});
