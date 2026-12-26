import { describe, it } from "node:test";
import assert from "node:assert/strict";

import {
  fichierInclus,
  premierRepereFichier,
  reperePourClic,
  reperePourLigne,
  reperePourPartition,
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

describe("reperePourClic", () => {
  const reperes = [
    { p: 1, x: 20, y: 30, w: 100, h: 12, f: "livre.sil", l: 3 },
    { p: 1, x: 20, y: 50, w: 100, h: 12, f: "livre.sil", l: 10 },
    { p: 5, x: 20, y: 80, w: 100, h: 12, f: "partes/messe.sil", l: 1 },
    { p: 5, x: 20, y: 100, w: 100, h: 12, f: "partes/messe.sil", l: 8 },
    { p: 12, x: 20, y: 30, w: 100, h: 12, f: "partes/temps/avent/jour.sil", l: 2 },
    { p: 12, x: 20, y: 60, w: 100, h: 12, f: "partes/temps/avent/jour.sil", l: 9 },
  ];

  it("une ligne d'inclusion vise le premier repère du fichier inclus, pas la ligne précédente", () => {
    // ligne 10 du livre a un repère propre (reperes[1]) mais c'est un include :
    // on doit aller au premier repère de la messe.
    assert.deepEqual(
      reperePourClic(reperes, "livre.sil", 10, "\\include[src=partes/messe.sil]"),
      reperes[2],
    );
  });

  it("une ligne d'inclusion sans repère du fichier inclus tombe sur ses descendants", () => {
    // parties/temps/avent.sil n'a pas de repère propre, mais son dossier a un jour.
    const r = [
      { p: 1, x: 20, y: 30, w: 100, h: 12, f: "livre.sil", l: 1 },
      { p: 9, x: 20, y: 10, w: 100, h: 12, f: "partes/temps/avent/j1.sil", l: 1 },
      { p: 10, x: 20, y: 10, w: 100, h: 12, f: "partes/temps/avent/j2.sil", l: 1 },
    ];
    assert.deepEqual(
      reperePourClic(r, "livre.sil", 5, "\\include[src=partes/temps/avent.sil]"),
      r[1],
    );
  });

  it("une ligne d'inclusion sans repère du fichier ni descendant garde le comportement habituel", () => {
    // l'include pointe vers un fichier absent des repères : repli sur la ligne précédente.
    assert.deepEqual(
      reperePourClic(reperes, "livre.sil", 10, "\\include[src=partes/absent.sil]"),
      reperes[1],
    );
  });

  it("une ligne sans repère d'un fichier sans repère propre vise le premier descendant", () => {
    const r = [
      { p: 1, x: 20, y: 30, w: 100, h: 12, f: "livre.sil", l: 1 },
      { p: 12, x: 20, y: 30, w: 100, h: 12, f: "partes/temps/avent/jour.sil", l: 2 },
    ];
    // commentaire en tête de partes/temps/avent.sil (aucun repère propre)
    assert.deepEqual(reperePourClic(r, "partes/temps/avent.sil", 1, "% commentaire"), r[1]);
  });

  it("une ligne ordinaire garde le comportement habituel", () => {
    assert.deepEqual(reperePourClic(reperes, "partes/messe.sil", 5, "texte"), reperes[2]);
  });

  it("renvoie null sans correspondance possible", () => {
    assert.equal(reperePourClic(reperes, "inconnu.sil", 1, "rien"), null);
  });
});

describe("reperePourPartition", () => {
  it("choisit la citation gravée parmi plusieurs", () => {
    const reperes = [
      { p: 1, x: 20, y: 30, w: 100, h: 8, f: "a.sil", l: 5 },
      { p: 3, x: 20, y: 40, w: 100, h: 60, f: "b.sil", l: 2 },
      { p: 2, x: 20, y: 10, w: 100, h: 8, f: "c.sil", l: 1 },
    ];
    const citations = [
      { f: "a.sil", l: 5 },
      { f: "b.sil", l: 2 },
      { f: "c.sil", l: 1 },
    ];
    // b.sil l.2 est le plus haut (h=60) : c'est la pièce gravée.
    assert.deepEqual(reperePourPartition(reperes, citations), reperes[1]);
  });

  it("une seule citation", () => {
    const reperes = [
      { p: 4, x: 20, y: 30, w: 100, h: 40, f: "partie.sil", l: 7 },
    ];
    assert.deepEqual(reperePourPartition(reperes, [{ f: "partie.sil", l: 7 }]), reperes[0]);
  });

  it("pièce absente du PDF", () => {
    const reperes = [
      { p: 1, x: 20, y: 30, w: 100, h: 40, f: "autre.sil", l: 1 },
    ];
    assert.equal(reperePourPartition(reperes, [{ f: "partie.sil", l: 7 }]), null);
    assert.equal(reperePourPartition(reperes, []), null);
    assert.equal(reperePourPartition([], [{ f: "partie.sil", l: 7 }]), null);
  });

  it("à hauteur égale, prend la première page", () => {
    const reperes = [
      { p: 5, x: 20, y: 30, w: 100, h: 12, f: "b.sil", l: 2 },
      { p: 2, x: 20, y: 80, w: 100, h: 12, f: "a.sil", l: 1 },
    ];
    const citations = [
      { f: "b.sil", l: 2 },
      { f: "a.sil", l: 1 },
    ];
    // même h : la plus petite page gagne (page 2).
    assert.deepEqual(reperePourPartition(reperes, citations), reperes[1]);
  });

  it("prend la plus grande hauteur des repères de la citation, mais cible le premier repère", () => {
    const reperes = [
      { p: 1, x: 20, y: 10, w: 100, h: 8, f: "a.sil", l: 1 },
      { p: 1, x: 20, y: 50, w: 100, h: 60, f: "a.sil", l: 1 },
      { p: 2, x: 20, y: 10, w: 100, h: 40, f: "b.sil", l: 1 },
    ];
    const citations = [{ f: "a.sil", l: 1 }, { f: "b.sil", l: 1 }];
    // a.sil gagne (hauteur max 60 > 40) mais la cible est son premier repère.
    assert.deepEqual(reperePourPartition(reperes, citations), reperes[0]);
  });
});
