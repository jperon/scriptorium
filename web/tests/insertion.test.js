import { test } from "node:test";
import assert from "node:assert/strict";
import { inserer } from "../src/insertion.js";

const DOC = "\\begin{document}\n\\use[module=packages.gabc]\nTexte ici.\n\\end{document}\n";

function appliquer(texte, { changes, selection }) {
  let r = texte;
  for (const c of [...changes].sort((x, y) => y.from - x.from)) {
    r = r.slice(0, c.from) + c.insert + r.slice(c.to ?? c.from);
  }
  return [r, r.slice(selection.anchor, selection.head), selection.anchor];
}

test("entoure la sélection", () => {
  const i = DOC.indexOf("ici");
  const [r, sel] = appliquer(DOC, inserer(DOC, i, i + 3, "gras"));
  assert.match(r, /Texte \\strong\{ici\}\./);
  assert.equal(sel, "ici");
});

test("sans sélection, le curseur est entre les accolades", () => {
  const i = DOC.indexOf("ici");
  const [r, sel, ancre] = appliquer(DOC, inserer(DOC, i, i, "italique"));
  assert.equal(r.slice(ancre - 4, ancre + 1), "\\em{}");
  assert.equal(sel, "");
});

test("ajoute le module manquant une seule fois, sélection conservée", () => {
  const i = DOC.indexOf("ici");
  const [r, sel] = appliquer(DOC, inserer(DOC, i, i + 3, "rouge"));
  assert.match(r, /packages\.gabc\]\n\\use\[module=packages\.color\]\n/);
  assert.equal(sel, "ici");
  const j = r.indexOf("Texte");
  const [r2] = appliquer(r, inserer(r, j, j, "rouge"));
  assert.equal(r2.match(/packages\.color/g).length, 1);
});

test("un bloc est isolé par des lignes vides", () => {
  const i = DOC.indexOf("Texte ici.") + 10;
  const [r, sel] = appliquer(DOC, inserer(DOC, i, i, "chant"));
  assert.match(r, /ici\.\n\n\\begin\[initial=none\]\{gabc\}\n\(c4\).*\n\\end\{gabc\}\n\n\\end\{document\}/);
  assert.match(sel, /^\(c4\)/);
});

test("curseur avant le corps : insertion avant la fin du document", () => {
  const [r] = appliquer(DOC, inserer(DOC, 0, 0, "saut"));
  assert.match(r, /ici\.\n\n\\supereject\n\n\\end\{document\}/);
});

test("un module commenté ne compte pas", () => {
  const t = "\\begin{document}\n% \\use[module=packages.image]\nA\n\\end{document}\n";
  const i = t.indexOf("A");
  const [r] = appliquer(t, inserer(t, i, i, "image", "photo.png"));
  assert.match(r, /\}\n\\use\[module=packages\.image\]\n%/);
  assert.match(r, /\\img\[src=photo\.png,width=80%fw\]/);
});

test("une image SVG prend \\svg", () => {
  const i = DOC.indexOf("ici");
  const [r] = appliquer(DOC, inserer(DOC, i, i, "image", "a.svg"));
  assert.match(r, /\\svg\[src=a\.svg/);
  assert.match(r, /packages\.svg/);
});

test("la musique est un bloc littéral, accolades ordinaires", () => {
  const i = DOC.indexOf("ici");
  const [r, sel] = appliquer(DOC, inserer(DOC, i, i, "musique"));
  assert.match(r, /\\begin\[type=lilypond\]\{raw\}\n\\relative c' \{ c4[^\n]*\}\n\\end\{raw\}/);
  assert.match(sel, /^\\relative/);
});
