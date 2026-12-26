import { describe, it } from "node:test";
import assert from "node:assert/strict";

import {
  fichierInclus,
  premierRepereFichier,
  reperePourLigne,
  reperePourPoint,
} from "../src/sync.js";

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

  it("sans ligne avant, prend le premier repère de la plus petite ligne suivante", () => {
    assert.deepEqual(reperePourLigne(reperes, "parties/a.sil", 0), reperes[1]);
  });

  it("renvoie null sur entrée invalide ou fichier absent", () => {
    assert.equal(reperePourLigne(null, "livre.sil", 1), null);
    assert.equal(reperePourLigne(reperes, "", 1), null);
    assert.equal(reperePourLigne(reperes, "livre.sil", NaN), null);
    assert.equal(reperePourLigne(reperes, "absent.sil", 1), null);
  });

  it("prend le premier repère (page puis y) quand une ligne en a plusieurs", () => {
    const r = [
      { p: 2, x: 20, y: 90, w: 100, h: 12, f: "a.sil", l: 7 },
      { p: 1, x: 20, y: 50, w: 100, h: 12, f: "a.sil", l: 7 },
      { p: 2, x: 20, y: 30, w: 100, h: 12, f: "a.sil", l: 7 },
      { p: 1, x: 20, y: 80, w: 100, h: 12, f: "a.sil", l: 7 },
    ];
    // première position de la ligne 7 : page 1, y 50
    assert.deepEqual(reperePourLigne(r, "a.sil", 7), r[1]);
    // ligne demandée après la ligne 7 : même repère (premier de la ligne 7)
    assert.deepEqual(reperePourLigne(r, "a.sil", 20), r[1]);
  });
});

describe("premierRepereFichier", () => {
  it("renvoie le premier repère du fichier en ordre de lecture", () => {
    const reperes = [
      { p: 2, x: 20, y: 10, w: 100, h: 12, f: "b.sil", l: 1 },
      { p: 1, x: 20, y: 80, w: 100, h: 12, f: "a.sil", l: 5 },
      { p: 1, x: 20, y: 30, w: 100, h: 12, f: "a.sil", l: 2 },
    ];
    assert.deepEqual(premierRepereFichier(reperes, "a.sil"), reperes[2]);
    assert.deepEqual(premierRepereFichier(reperes, "b.sil"), reperes[0]);
    assert.equal(premierRepereFichier(reperes, "z.sil"), null);
  });
});

describe("fichierInclus", () => {
  it("lit le chemin d'un include SILE", () => {
    assert.equal(fichierInclus("\\include[src=parties/jour.sil]"), "parties/jour.sil");
    assert.equal(fichierInclus('  \\include[src="partes/a.sil"]% note'), "partes/a.sil");
    assert.equal(fichierInclus("\\include[foo=1, src=parties/x.sil]"), "parties/x.sil");
  });

  it("renvoie null sans include", () => {
    assert.equal(fichierInclus("\\dies[titre=Test]"), null);
    assert.equal(fichierInclus(""), null);
    assert.equal(fichierInclus(null), null);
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
