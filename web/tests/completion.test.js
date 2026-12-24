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
  assert.ok(labels("\\begin[initial=none]{li").includes("lilypond"));
  assert.ok(labels("\\use[module=").includes("packages.color"));
  assert.deepEqual(labels("\\font[family="), ["Linux Libertine O"]);
  assert.deepEqual(labels("\\img[src="), ["a.png"]);
  assert.deepEqual(labels("\\gabcfile{"), ["b.gabc"]);
  assert.ok(labels("\\font[size=10pt,").includes("family"));
  assert.ok(labels("\\begin[").includes("papersize"));
  assert.equal(analyser("du texte", donnees), null);
});
