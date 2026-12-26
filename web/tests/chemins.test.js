import test from "node:test";
import assert from "node:assert/strict";
import { cheminsPartitions } from "../src/arbre.js";

test("les partitions citées sont des liens, hors commentaires et blocs bruts", () => {
  const texte = [
    "\\cantus{gabc/a.gabc}",
    "\\gabcfile[x=1]{gabc/b.gabc}",
    "\\lilypondfile{partitions/c.ly}",
    "% \\gabcfile{gabc/non.gabc}",
    "\\begin[type=t]{raw}",
    "\\gabcfile{gabc/brut.gabc}",
    "\\end{raw}",
  ].join("\n");
  const liens = cheminsPartitions(texte);
  assert.deepEqual(
    liens.map((l) => texte.slice(l.debut, l.fin)).sort(),
    ["gabc/a.gabc", "gabc/b.gabc", "partitions/c.ly"],
  );
});
