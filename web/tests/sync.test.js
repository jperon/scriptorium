import { describe, it } from "node:test";
import assert from "node:assert/strict";

import { reperePourLigne, reperePourPoint } from "../src/sync.js";

describe("reperePourLigne", () => {
  const reperes = [
    { p: 1, x: 20, y: 30, w: 100, h: 12, f: "livre.sil", l: 3 },
    { p: 1, x: 20, y: 50, w: 100, h: 12, f: "parties/a.sil", l: 1 },
    { p: 1, x: 20, y: 70, w: 100, h: 12, f: "parties/a.sil", l: 5 },
    { p: 2, x: 20, y: 30, w: 100, h: 12, f: "livre.sil", l: 9 },
  ];

  it("prend le repère le plus proche avant la ligne dans le même fichier", () => {
    assert.deepEqual(reperePourLigne(reperes, "livre.sil", 10), reperes[3]);
    assert.deepEqual(reperePourLigne(reperes, "livre.sil", 9), reperes[3]);
    assert.deepEqual(reperePourLigne(reperes, "livre.sil", 5), reperes[0]);
  });

  it("ignore les autres fichiers", () => {
    assert.deepEqual(reperePourLigne(reperes, "parties/a.sil", 3), reperes[1]);
    assert.equal(reperePourLigne(reperes, "autre.sil", 3), null);
  });

  it("renvoie null sans repère avant la ligne", () => {
    assert.equal(reperePourLigne(reperes, "parties/a.sil", 0), null);
  });

  it("renvoie null sur entrée invalide", () => {
    assert.equal(reperePourLigne(null, "livre.sil", 1), null);
    assert.equal(reperePourLigne(reperes, "", 1), null);
    assert.equal(reperePourLigne(reperes, "livre.sil", NaN), null);
  });
});

describe("reperePourPoint", () => {
  const reperes = [
    { p: 1, x: 20, y: 30, w: 100, h: 12, f: "livre.sil", l: 3 },
    { p: 1, x: 20, y: 50, w: 100, h: 12, f: "livre.sil", l: 5 },
    { p: 2, x: 20, y: 30, w: 100, h: 12, f: "livre.sil", l: 9 },
  ];

  it("trouve le repère qui contient le point", () => {
    assert.deepEqual(reperePourPoint(reperes, 1, 40, 55), reperes[1]);
  });

  it("prend le plus proche sur la même page hors des rectangles", () => {
    assert.deepEqual(reperePourPoint(reperes, 1, 40, 47), reperes[1]);
  });

  it("ignore les autres pages", () => {
    assert.equal(reperePourPoint(reperes, 3, 40, 55), null);
  });
});
