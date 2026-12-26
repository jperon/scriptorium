// Vérifie les jetons de coloration du mode SILE et de ses blocs imbriqués.
import test from "node:test";
import assert from "node:assert/strict";
import { StringStream } from "@codemirror/language";
import { modeSile, modeLy } from "../src/langage.js";

function tokeniser(texte) {
  const lignes = texte.split("\n");
  const etat = modeSile.startState(2);
  const jetons = [];
  let mode = "sile";
  for (const ligne of lignes) {
    const stream = new StringStream(ligne, 4, 2);
    if (stream.eol()) {
      if (modeSile.blankLine) {
        modeSile.blankLine(etat, 2);
      }
      continue;
    }
    let garde = 0;
    while (!stream.eol()) {
      stream.start = stream.pos;
      const avant = stream.pos;
      const modeAvant = etat.pile[etat.pile.length - 1].mode;
      const jeton = modeSile.token(stream, etat);
      assert.ok(
        stream.pos > avant,
        `le flux doit avancer à « ${ligne.slice(avant)} » (mode ${modeAvant})`,
      );
      if (jeton) {
        jetons.push({
          texte: ligne.slice(avant, stream.pos),
          jeton,
          modeAvant,
          modeApres: etat.pile[etat.pile.length - 1].mode,
        });
      }
      if (++garde > 10000) {
        throw new Error("boucle de tokenisation interminable");
      }
    }
    mode = etat.pile[etat.pile.length - 1].mode;
  }
  return { jetons, etat, mode };
}

function modeSileApres(etat) {
  assert.equal(etat.pile.length, 1, "la pile doit revenir au seul contexte SILE");
  assert.equal(etat.pile[0].mode, "sile");
}

function a(jetons, texte, jeton) {
  const j = jetons.find((x) => x.texte === texte && (jeton === undefined || x.jeton === jeton));
  assert.ok(j, `jeton « ${texte} » (${jeton}) absent de ${JSON.stringify(jetons)}`);
  return j;
}

test("SILE : commandes, options, accolades, commentaires et échappements", () => {
  const { jetons, etat } = tokeniser(
    [
      "\\use[module=packages.gabc]",
      "% commentaire SILE",
      "\\center{\\font[family=Linux Libertine O,size=16pt]{Titre}}",
      "\\gabcsetup[stafflinecolor=#e5352c] \\%",
    ].join("\n"),
  );
  a(jetons, "\\use", "keyword");
  a(jetons, "[", "punctuation");
  a(jetons, "module", "attributeName");
  a(jetons, "=", "operator");
  a(jetons, "packages.gabc", "attributeValue");
  a(jetons, "]", "punctuation");
  a(jetons, "% commentaire SILE", "comment");
  a(jetons, "\\center", "keyword");
  a(jetons, "\\font", "keyword");
  a(jetons, "family", "attributeName");
  a(jetons, "Linux Libertine O", "attributeValue");
  a(jetons, "size", "attributeName");
  a(jetons, "16pt", "attributeValue");
  const ouvertures = jetons.filter((x) => x.texte === "{" && x.jeton === "punctuation");
  const fermetures = jetons.filter((x) => x.texte === "}" && x.jeton === "punctuation");
  assert.ok(ouvertures.length >= 2);
  assert.ok(fermetures.length >= 2);
  a(jetons, "\\%", "escape");
  modeSileApres(etat);
});

test("GABC : en-tête, notes, clefs, barres, balises et commentaires", () => {
  const { jetons, etat } = tokeniser(
    [
      "\\gabc[staffsize=12]{",
      "name: Alleluia;",
      "mode: 1;",
      "(c4) Al(g)le(gh)lú(hg)ia.(g) (::) <i>Al</i>",
      "% commentaire GABC",
      "}",
      "\\use",
    ].join("\n"),
  );
  a(jetons, "\\gabc", "keyword");
  a(jetons, "staffsize", "attributeName");
  a(jetons, "12", "attributeValue");
  a(jetons, "name", "propertyName");
  a(jetons, "Alleluia", "string");
  a(jetons, "mode", "propertyName");
  a(jetons, "1", "string");
  a(jetons, "(", "punctuation");
  a(jetons, "c4", "keyword");
  a(jetons, ")", "punctuation");
  a(jetons, "g", "atom");
  a(jetons, "gh", "atom");
  a(jetons, "::", "operator");
  a(jetons, "<i>", "tagName");
  a(jetons, "</i>", "tagName");
  a(jetons, "% commentaire GABC", "comment");
  const fermeture = jetons.filter((x) => x.texte === "}" && x.modeAvant === "gabc").pop();
  assert.ok(fermeture, "accolade fermante GABC absente");
  assert.equal(fermeture.modeApres, "sile");
  const usage = a(jetons, "\\use", "keyword");
  assert.equal(usage.modeAvant, "sile");
  modeSileApres(etat);
});

test("GABC en environnement : retour au SILE après \\end{gabc}", () => {
  const { jetons, etat } = tokeniser(
    [
      "\\begin{gabc}",
      "(c4) A(g) (::)",
      "\\end{gabc}",
      "\\use",
    ].join("\n"),
  );
  a(jetons, "\\begin", "keyword");
  a(jetons, "gabc", "typeName");
  a(jetons, "c4", "keyword");
  a(jetons, "::", "operator");
  const fin = jetons.find((x) => x.texte === "\\end{gabc}" && x.jeton === "keyword");
  assert.ok(fin, "fin d'environnement GABC absente");
  assert.equal(fin.modeAvant, "gabc");
  assert.equal(fin.modeApres, "sile");
  a(jetons, "\\use", "keyword");
  modeSileApres(etat);
});

test("LilyPond en ligne : commandes, notes, accolades échappées", () => {
  const { jetons, etat } = tokeniser(
    [
      "\\lilypond{\\relative c' \\{ c4 d e f \\}}",
      "\\use",
    ].join("\n"),
  );
  a(jetons, "\\lilypond", "keyword");
  a(jetons, "\\relative", "keyword");
  a(jetons, "c'", "atom");
  a(jetons, "\\{", "escape");
  a(jetons, "c4", "atom");
  a(jetons, "\\}", "escape");
  const fermeture = jetons.filter((x) => x.texte === "}" && x.modeAvant === "lilypond").pop();
  assert.ok(fermeture, "accolade fermante LilyPond absente");
  assert.equal(fermeture.modeApres, "sile");
  const usage = a(jetons, "\\use", "keyword");
  assert.equal(usage.modeAvant, "sile");
  modeSileApres(etat);
});

test("LilyPond en environnement : chaînes, scheme, commentaires et bloc", () => {
  const { jetons, etat } = tokeniser(
    [
      "\\begin{lilypond}",
      "\\relative c' \\{ c4 d \\}",
      '"Police" #(set! x 1) % commentaire',
      "%{ bloc sur deux lignes",
      "encore %} \\time 3/4",
      "\\end{lilypond}",
      "\\use",
    ].join("\n"),
  );
  a(jetons, "lilypond", "typeName");
  a(jetons, "\\relative", "keyword");
  a(jetons, "\\{", "escape");
  a(jetons, "\\}", "escape");
  a(jetons, '"Police"', "string");
  a(jetons, "#", "meta");
  a(jetons, "% commentaire", "comment");
  assert.ok(
    jetons.some((x) => x.jeton === "comment" && x.texte.includes("%{")),
    "commentaire de bloc LilyPond absent",
  );
  a(jetons, "\\time", "keyword");
  a(jetons, "3", "number");
  const fin = jetons.find((x) => x.texte === "\\end{lilypond}" && x.jeton === "keyword");
  assert.ok(fin, "fin d'environnement LilyPond absente");
  assert.equal(fin.modeAvant, "lilypond");
  assert.equal(fin.modeApres, "sile");
  a(jetons, "\\use", "keyword");
  modeSileApres(etat);
});

test("LilyPond en bloc littéral : raw de type lilypond", () => {
  const { jetons, etat } = tokeniser(
    "\\begin[type=lilypond]{raw}\n\\relative c' { c4 d }\n\\end{raw}\n\\use",
  );
  assert.equal(a(jetons, "\\relative", "keyword").modeAvant, "lilypond");
  a(jetons, "c4", "atom");
  assert.equal(a(jetons, "\\end{raw}", "keyword").modeApres, "sile");
  a(jetons, "\\use", "keyword");
  modeSileApres(etat);
  const autre = tokeniser("\\begin{raw}\n\\relative\n\\end{raw}");
  assert.equal(a(autre.jetons, "\\relative", "keyword").modeAvant, "sile");
});

test("Lua dans \\lua, \\script et les environnements", () => {
  const inline = tokeniser(
    [
      "\\lua{ local x = 10 -- commentaire",
      'print("bonjour") }',
      "\\script{ for i = 1, 3 do print(i) end }",
      "\\use",
    ].join("\n"),
  );
  a(inline.jetons, "\\lua", "keyword");
  a(inline.jetons, "local", "keyword");
  a(inline.jetons, "x", "variableName");
  a(inline.jetons, "=", "operator");
  a(inline.jetons, "10", "number");
  a(inline.jetons, "-- commentaire", "comment");
  a(inline.jetons, '"bonjour"', "string");
  a(inline.jetons, "\\script", "keyword");
  a(inline.jetons, "for", "keyword");
  a(inline.jetons, ",", "punctuation");
  a(inline.jetons, "do", "keyword");
  a(inline.jetons, "end", "keyword");
  a(inline.jetons, "\\use", "keyword");
  modeSileApres(inline.etat);

  const env = tokeniser(
    [
      "\\begin{script}",
      "local t = {1, 2}",
      "return t",
      "\\end{script}",
      "\\use",
    ].join("\n"),
  );
  a(env.jetons, "script", "typeName");
  a(env.jetons, "local", "keyword");
  a(env.jetons, "{", "punctuation");
  a(env.jetons, "1", "number");
  a(env.jetons, "return", "keyword");
  const fin = env.jetons.find((x) => x.texte === "\\end{script}" && x.jeton === "keyword");
  assert.ok(fin, "fin d'environnement Lua absente");
  assert.equal(fin.modeAvant, "lua");
  assert.equal(fin.modeApres, "sile");
  a(env.jetons, "\\use", "keyword");
  modeSileApres(env.etat);
});

test("Blocs non fermés : jamais de boucle ni d'exception", () => {
  const echantillons = [
    "\\gabc{(c4) A(g)",
    "\\gabc{(g",
    "\\gabc{name: Essai;",
    "\\begin{gabc}\n(c4) A(g)",
    "\\begin{gabc\n(texte)",
    "\\lilypond{\\relative c' \\{ c4",
    "\\lilypond{\\relative c' { c4",
    "\\begin{lilypond}\n%{ jamais fermé\n\\relative c' \\{ c4",
    "\\lua{ local x = \"chaîne non fermée",
    "\\script{ --[[ commentaire long",
    "\\lua{ local t = {1, 2}",
    "\\begin{script}\nlocal t = {1, 2",
    "\\lilypond{} \\lilypond{\\relative c' \\{ c4 \\}} \\use",
    "\\gabc{(g)} \\use",
  ];
  for (const texte of echantillons) {
    assert.doesNotThrow(() => tokeniser(texte), `échantillon : ${texte}`);
  }
});

test("Les blocs fermés rendent la main au SILE même imbriqués dans une ligne", () => {
  const { jetons, etat } = tokeniser(
    "\\gabc{(c4) A(g)} \\lilypond{\\relative c' \\{ c4 \\}} \\lua{local x = 1} \\use",
  );
  const usage = a(jetons, "\\use", "keyword");
  assert.equal(usage.modeAvant, "sile");
  const commandes = jetons.filter((x) => x.jeton === "keyword" && x.texte.startsWith("\\")).map((x) => x.texte);
  assert.ok(commandes.includes("\\gabc"));
  assert.ok(commandes.includes("\\lilypond"));
  assert.ok(commandes.includes("\\lua"));
  assert.ok(commandes.includes("\\use"));
  modeSileApres(etat);
});

function tokeniserLy(texte) {
  const lignes = texte.split("\n");
  const etat = modeLy.startState(2);
  const jetons = [];
  for (const ligne of lignes) {
    const stream = new StringStream(ligne, 4, 2);
    if (stream.eol()) {
      continue;
    }
    let garde = 0;
    while (!stream.eol()) {
      stream.start = stream.pos;
      const avant = stream.pos;
      const jeton = modeLy.token(stream, etat);
      assert.ok(
        stream.pos > avant,
        `le flux doit avancer à « ${ligne.slice(avant)} »`,
      );
      if (jeton) {
        jetons.push({ texte: ligne.slice(avant, stream.pos), jeton });
      }
      if (++garde > 10000) {
        throw new Error("boucle de tokenisation interminable");
      }
    }
  }
  return { jetons, etat };
}

test("LilyPond : commentaire %{ %} sur plusieurs lignes puis code", () => {
  const { jetons, etat } = tokeniserLy("%{ debut\nmilieu\nfin %} c4 d e");
  assert.equal(etat.commentaireBloc, false);
  assert.ok(jetons.some((j) => j.jeton === "comment" && j.texte.includes("debut")));
  assert.ok(jetons.some((j) => j.jeton === "comment" && j.texte.includes("milieu")));
  const fin = jetons.find((j) => j.jeton === "comment" && j.texte.includes("fin"));
  assert.ok(fin, "commentaire de fin absent");
  const note = jetons.find((j) => j.texte === "c4");
  assert.ok(note, "note après %} absente");
  assert.notEqual(note.jeton, "comment");
});
