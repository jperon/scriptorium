import { test } from "node:test";
import assert from "node:assert/strict";
import { EditorState } from "@codemirror/state";
import { marqueErreur, marquer, position } from "../src/erreur.js";

test("position d'une ligne", () => {
  const { doc } = EditorState.create({ doc: "un\ndeux\ntrois" });
  assert.equal(position(doc, 2), 3);
  assert.equal(position(doc, 4), null);
  assert.equal(position(doc, undefined), null);
});

test("la marque se pose puis s'efface", () => {
  let etat = EditorState.create({ doc: "un\ndeux", extensions: [marqueErreur] });
  etat = etat.update(marquer(etat, 2, "erreur")).state;
  assert.equal(etat.field(marqueErreur).size, 1);
  etat = etat.update(marquer(etat, undefined)).state;
  assert.equal(etat.field(marqueErreur).size, 0);
});
