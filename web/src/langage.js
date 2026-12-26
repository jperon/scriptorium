// Coloration syntaxique SILE (avec les blocs GABC, LilyPond et Lua) pour
// l'éditeur web. Un seul analyseur à flux, sans dépendance de coloration :
// une pile de contextes permet de revenir au SILE après chaque bloc, même
// imbriqué, sans jamais bloquer sur un bloc mal fermé.
import { StreamLanguage } from "@codemirror/language";

const MOTS_LUA = new Set([
  "and", "break", "do", "else", "elseif", "end", "false", "for", "function",
  "goto", "if", "in", "local", "nil", "not", "or", "repeat", "return", "then",
  "true", "until", "while",
]);

function contexteSile() {
  return {
    mode: "sile",
    derniereCommande: null,
    dansOptions: false,
    optionPhase: null,
    envPhase: null,
    envNom: null,
    nomOption: null,
    typeBrut: null,
  };
}

function contexteGabc(fin, nomEnv) {
  return {
    mode: "gabc",
    fin,
    nomEnv,
    profondeur: 1,
    entete: true,
    enteteValeur: false,
    note: false,
  };
}

function contexteLily(fin, nomEnv) {
  return {
    mode: "lilypond",
    fin,
    nomEnv,
    profondeur: 1,
    commentaireBloc: false,
  };
}

function contexteLua(fin, nomEnv) {
  return {
    mode: "lua",
    fin,
    nomEnv,
    profondeur: 1,
    commentaireBloc: null,
    chaineLongue: null,
  };
}

function sommet(etat) {
  return etat.pile[etat.pile.length - 1];
}

function entrer(etat, contexte) {
  etat.pile.push(contexte);
}

function sortir(etat) {
  if (etat.pile.length > 1) {
    etat.pile.pop();
  }
}

// Lit une chaîne délimitée par quote, avec échappement par barre oblique
// inversée. Une chaîne non fermée s'arrête en fin de ligne : jamais de boucle.
function lireChaine(stream, quote) {
  stream.next();
  let echappe = false;
  while (!stream.eol()) {
    const c = stream.next();
    if (echappe) {
      echappe = false;
    } else if (c === "\\") {
      echappe = true;
    } else if (c === quote) {
      break;
    }
  }
}

// « [type=lilypond] » : le langage du bloc « raw » qui suit.
function noterType(ctx, valeur) {
  if (ctx.nomOption === "type") {
    ctx.typeBrut = valeur.trim();
  }
}

// Options SILE : [clé=valeur, clé="valeur quotée"]
function tokeniserOption(stream, ctx) {
  if (stream.eatSpace()) {
    return null;
  }
  const c = stream.peek();
  if (ctx.optionPhase === "avantValeur") {
    if (stream.eat("=")) {
      ctx.optionPhase = "valeur";
      return "operator";
    }
    if (stream.eat(",") || stream.eat(";")) {
      ctx.optionPhase = "separateurs";
      return "punctuation";
    }
    if (stream.eat("]")) {
      ctx.dansOptions = false;
      ctx.optionPhase = null;
      return "punctuation";
    }
    ctx.optionPhase = "valeur";
  }
  if (ctx.optionPhase === "valeur") {
    if (c === '"') {
      const debut = stream.pos;
      lireChaine(stream, '"');
      noterType(ctx, stream.string.slice(debut + 1, stream.pos - 1));
      ctx.optionPhase = "separateurs";
      return "string";
    }
    if (stream.eat(",") || stream.eat(";")) {
      ctx.optionPhase = "separateurs";
      return "punctuation";
    }
    if (stream.eat("]")) {
      ctx.dansOptions = false;
      ctx.optionPhase = null;
      return "punctuation";
    }
    const valeur = stream.match(/^[^,;\]]+/);
    if (valeur) {
      noterType(ctx, valeur[0]);
      return "attributeValue";
    }
    stream.next();
    return null;
  }
  if (stream.eat(",") || stream.eat(";")) {
    return "punctuation";
  }
  if (stream.eat("]")) {
    ctx.dansOptions = false;
    ctx.optionPhase = null;
    return "punctuation";
  }
  if (stream.eat("=")) {
    return "operator";
  }
  const nom = stream.match(/^[A-Za-z_][A-Za-z0-9_:-]*/);
  if (nom) {
    ctx.nomOption = nom[0];
    ctx.optionPhase = "avantValeur";
    return "attributeName";
  }
  stream.next();
  return null;
}

function tokeniserSile(stream, ctx, etat) {
  if (ctx.envPhase) {
    if (stream.eat("}")) {
      const phase = ctx.envPhase;
      const nom = ctx.envNom;
      ctx.envPhase = null;
      ctx.envNom = null;
      ctx.derniereCommande = null;
      if (phase === "begin") {
        if (nom === "gabc") {
          entrer(etat, contexteGabc("env", nom));
        } else if (
          nom === "lilypond" || nom === "ly" || nom === "lily" ||
          (nom === "raw" && ctx.typeBrut === "lilypond")
        ) {
          entrer(etat, contexteLily("env", nom));
        } else if (nom === "script" || nom === "lua") {
          entrer(etat, contexteLua("env", nom));
        }
      }
      return "punctuation";
    }
    const m = stream.match(/^[A-Za-z0-9_:-]+/);
    if (m) {
      ctx.envNom = m[0];
      return "typeName";
    }
    stream.next();
    ctx.envPhase = null;
    ctx.envNom = null;
    ctx.derniereCommande = null;
    return null;
  }
  if (ctx.dansOptions) {
    return tokeniserOption(stream, ctx);
  }
  if (stream.eatSpace()) {
    ctx.derniereCommande = null;
    return null;
  }
  const c = stream.peek();
  if (c === "%") {
    stream.skipToEnd();
    return "comment";
  }
  if (c === "\\") {
    const suivant = stream.string.charAt(stream.pos + 1);
    if (suivant === "{" || suivant === "}" || suivant === "%" || suivant === "\\") {
      stream.next();
      stream.next();
      ctx.derniereCommande = null;
      return "escape";
    }
    stream.next();
    const m = stream.match(/^[A-Za-z_][A-Za-z0-9_:-]*/);
    ctx.derniereCommande = m ? m[0] : null;
    if (ctx.derniereCommande !== "end") {
      ctx.typeBrut = null;
    }
    return "keyword";
  }
  if (c === "{") {
    const commande = ctx.derniereCommande;
    stream.next();
    ctx.derniereCommande = null;
    if (commande === "begin" || commande === "end") {
      if (stream.string.indexOf("}", stream.pos) !== -1) {
        ctx.envPhase = commande;
        ctx.envNom = null;
      }
      return "punctuation";
    }
    if (commande === "gabc") {
      entrer(etat, contexteGabc("accolade", null));
    } else if (commande === "lilypond" || commande === "lily") {
      entrer(etat, contexteLily("accolade", null));
    } else if (commande === "lua" || commande === "script") {
      entrer(etat, contexteLua("accolade", null));
    }
    return "punctuation";
  }
  if (c === "}") {
    stream.next();
    ctx.derniereCommande = null;
    return "punctuation";
  }
  if (c === "[") {
    stream.next();
    if (ctx.derniereCommande !== null) {
      ctx.dansOptions = true;
      ctx.optionPhase = "separateurs";
    }
    return "punctuation";
  }
  if (c === "]" || c === "(" || c === ")") {
    stream.next();
    return "punctuation";
  }
  ctx.derniereCommande = null;
  if (stream.match(/^[^\\{}%\[\]()\s]+/)) {
    return null;
  }
  stream.next();
  return null;
}

function tokeniserNoteGabc(stream, ctx) {
  if (stream.eatSpace()) {
    return null;
  }
  const c = stream.peek();
  if (c === ")") {
    stream.next();
    ctx.note = false;
    return "punctuation";
  }
  if (c === "%") {
    stream.skipToEnd();
    ctx.note = false;
    return "comment";
  }
  if (stream.match(/^[cfCF][1-4]/)) {
    return "keyword";
  }
  if (stream.match(/^(?:::|[:;,])/)) {
    return "operator";
  }
  if (stream.match(/^[a-mA-M][a-mA-M0-9.'_~vwoxyz<>|-]*/)) {
    return "atom";
  }
  stream.next();
  return "atom";
}

function tokeniserGabc(stream, ctx, etat) {
  if (ctx.note) {
    return tokeniserNoteGabc(stream, ctx);
  }
  if (stream.eatSpace()) {
    return null;
  }
  const c = stream.peek();
  if (c === "%") {
    stream.skipToEnd();
    return "comment";
  }
  if (c === "\\") {
    if (ctx.fin === "env" && stream.match("\\end{" + ctx.nomEnv + "}")) {
      sortir(etat);
      return "keyword";
    }
    const suivant = stream.string.charAt(stream.pos + 1);
    if (suivant === "{" || suivant === "}" || suivant === "%" || suivant === "\\") {
      stream.next();
      stream.next();
      return "escape";
    }
    stream.next();
    if (stream.match(/^[A-Za-z_][A-Za-z0-9_:-]*/)) {
      return "keyword";
    }
    return "escape";
  }
  if (c === "(") {
    ctx.entete = false;
    ctx.enteteValeur = false;
    stream.next();
    if (stream.string.indexOf(")", stream.pos) !== -1) {
      ctx.note = true;
    }
    return "punctuation";
  }
  if (c === ")") {
    stream.next();
    return "punctuation";
  }
  if (c === "<") {
    if (stream.match(/^<[^>\n]*>/)) {
      return "tagName";
    }
    stream.next();
    return "punctuation";
  }
  if (c === "{") {
    stream.next();
    if (ctx.fin === "accolade") {
      ctx.profondeur += 1;
    }
    return "punctuation";
  }
  if (c === "}") {
    stream.next();
    if (ctx.fin === "accolade") {
      if (ctx.profondeur <= 1) {
        sortir(etat);
        return "punctuation";
      }
      ctx.profondeur -= 1;
    }
    return "punctuation";
  }
  if (ctx.entete) {
    if (ctx.enteteValeur) {
      if (c === ";") {
        stream.next();
        ctx.enteteValeur = false;
        return "punctuation";
      }
      if (stream.match(/^[^;%]+/)) {
        return "string";
      }
      stream.next();
      return null;
    }
    if (c === ":") {
      stream.next();
      ctx.enteteValeur = true;
      return "punctuation";
    }
    if (stream.match(/^[A-Za-z][A-Za-z0-9_-]*(?=\s*:)/)) {
      return "propertyName";
    }
    ctx.entete = false;
  }
  if (stream.match(/^[^%\\()<>{}]+/)) {
    return null;
  }
  stream.next();
  return null;
}

function tokeniserLily(stream, ctx, etat) {
  if (ctx.commentaireBloc) {
    const fin = stream.string.indexOf("%}", stream.pos);
    if (fin >= 0) {
      stream.pos = fin + 2;
      ctx.commentaireBloc = false;
      return "comment";
    }
    stream.skipToEnd();
    return "comment";
  }
  if (ctx.fin === "env" && stream.match("\\end{" + ctx.nomEnv + "}")) {
    sortir(etat);
    return "keyword";
  }
  if (stream.eatSpace()) {
    return null;
  }
  const c = stream.peek();
  if (c === "%") {
    if (stream.match("%{")) {
      const fin = stream.string.indexOf("%}", stream.pos);
      if (fin >= 0) {
        stream.pos = fin + 2;
        return "comment";
      }
      stream.skipToEnd();
      ctx.commentaireBloc = true;
      return "comment";
    }
    stream.skipToEnd();
    return "comment";
  }
  if (c === '"') {
    lireChaine(stream, '"');
    return "string";
  }
  if (c === "#") {
    stream.next();
    return "meta";
  }
  if (c === "\\") {
    const suivant = stream.string.charAt(stream.pos + 1);
    if (suivant === "{" || suivant === "}" || suivant === "%" || suivant === "\\") {
      stream.next();
      stream.next();
      return "escape";
    }
    stream.next();
    if (stream.match(/^[A-Za-zÀ-ÿ_][A-Za-zÀ-ÿ0-9_:-]*/)) {
      return "keyword";
    }
    if (!stream.eol()) {
      stream.next();
    }
    return "keyword";
  }
  if (c === "{") {
    stream.next();
    if (ctx.fin === "accolade") {
      ctx.profondeur += 1;
    }
    return "punctuation";
  }
  if (c === "}") {
    stream.next();
    if (ctx.fin === "accolade") {
      if (ctx.profondeur <= 1) {
        sortir(etat);
        return "punctuation";
      }
      ctx.profondeur -= 1;
    }
    return "punctuation";
  }
  if (c === "(" || c === ")" || c === "[" || c === "]") {
    stream.next();
    return "punctuation";
  }
  if (stream.match(/^[0-9]+(?:\.[0-9]*)?/)) {
    return "number";
  }
  if (stream.match(/^[a-g](?:[',]*)(?:[0-9]+\.*)?(?![A-Za-z0-9])/)) {
    return "atom";
  }
  if (stream.match(/^r(?![A-Za-z0-9])/)) {
    return "atom";
  }
  if (stream.match(/^[A-Za-zÀ-ÿ_][A-Za-zÀ-ÿ0-9_-]*/)) {
    return "variableName";
  }
  if (stream.match(/^[=<>+\-*/^_!?:~|&.,;]/)) {
    return "operator";
  }
  stream.next();
  return null;
}

function tokeniserLua(stream, ctx, etat) {
  if (ctx.commentaireBloc) {
    const fin = stream.string.indexOf(ctx.commentaireBloc, stream.pos);
    if (fin >= 0) {
      stream.pos = fin + ctx.commentaireBloc.length;
      ctx.commentaireBloc = null;
      return "comment";
    }
    stream.skipToEnd();
    return "comment";
  }
  if (ctx.chaineLongue) {
    const fin = stream.string.indexOf(ctx.chaineLongue, stream.pos);
    if (fin >= 0) {
      stream.pos = fin + ctx.chaineLongue.length;
      ctx.chaineLongue = null;
      return "string";
    }
    stream.skipToEnd();
    return "string";
  }
  if (ctx.fin === "env" && stream.match("\\end{" + ctx.nomEnv + "}")) {
    sortir(etat);
    return "keyword";
  }
  if (stream.eatSpace()) {
    return null;
  }
  const c = stream.peek();
  if (c === "-" && stream.string.charAt(stream.pos + 1) === "-") {
    stream.match("--");
    const m = stream.match(/^\[(=*)\[/);
    if (m) {
      const fermeture = "]" + m[1] + "]";
      const fin = stream.string.indexOf(fermeture, stream.pos);
      if (fin >= 0) {
        stream.pos = fin + fermeture.length;
        return "comment";
      }
      stream.skipToEnd();
      ctx.commentaireBloc = fermeture;
      return "comment";
    }
    stream.skipToEnd();
    return "comment";
  }
  if (c === "[") {
    const m = stream.match(/^\[(=*)\[/);
    if (m) {
      const fermeture = "]" + m[1] + "]";
      const fin = stream.string.indexOf(fermeture, stream.pos);
      if (fin >= 0) {
        stream.pos = fin + fermeture.length;
        return "string";
      }
      stream.skipToEnd();
      ctx.chaineLongue = fermeture;
      return "string";
    }
  }
  if (c === '"' || c === "'") {
    lireChaine(stream, c);
    return "string";
  }
  if (c === "{") {
    stream.next();
    if (ctx.fin === "accolade") {
      ctx.profondeur += 1;
    }
    return "punctuation";
  }
  if (c === "}") {
    stream.next();
    if (ctx.fin === "accolade") {
      if (ctx.profondeur <= 1) {
        sortir(etat);
        return "punctuation";
      }
      ctx.profondeur -= 1;
    }
    return "punctuation";
  }
  if (c === "(" || c === ")" || c === "[" || c === "]") {
    stream.next();
    return "punctuation";
  }
  if (stream.match(/^0[xX][0-9A-Fa-f]+/)) {
    return "number";
  }
  if (stream.match(/^[0-9]+(?:\.[0-9]*)?(?:[eE][+-]?[0-9]+)?/)) {
    return "number";
  }
  const mot = stream.match(/^[A-Za-z_][A-Za-z0-9_]*/);
  if (mot) {
    return MOTS_LUA.has(mot[0]) ? "keyword" : "variableName";
  }
  if (stream.match(/^(?:\.\.\.|\.\.|==|~=|<=|>=|<<|>>|\/\/|[+\-*/%^#&~|<>=])/)) {
    return "operator";
  }
  if (stream.match(/^[:,;.]/)) {
    return "punctuation";
  }
  stream.next();
  return null;
}

export const modeSile = {
  name: "sile",
  startState() {
    return { pile: [contexteSile()] };
  },
  copyState(etat) {
    return { pile: etat.pile.map((c) => Object.assign({}, c)) };
  },
  blankLine(etat) {
    const ctx = sommet(etat);
    if (ctx.mode === "gabc") {
      ctx.note = false;
    } else if (ctx.mode === "sile") {
      ctx.derniereCommande = null;
    }
  },
  token(stream, etat) {
    const ctx = sommet(etat);
    if (ctx.mode === "gabc") {
      return tokeniserGabc(stream, ctx, etat);
    }
    if (ctx.mode === "lilypond") {
      return tokeniserLily(stream, ctx, etat);
    }
    if (ctx.mode === "lua") {
      return tokeniserLua(stream, ctx, etat);
    }
    return tokeniserSile(stream, ctx, etat);
  },
};

export const langueSile = StreamLanguage.define(modeSile);

// Mode GABC seul, pour l'édition d'un fichier gabc/<id>.gabc : réutilise le
// tokeniseur des blocs de chant de modeSile, sans contexte SILE autour.
export const modeGabc = {
  name: "gabc",
  startState() {
    return contexteGabc("fichier", null);
  },
  copyState(etat) {
    return Object.assign({}, etat);
  },
  blankLine(etat) {
    etat.note = false;
  },
  token(stream, etat) {
    return tokeniserGabc(stream, etat, { pile: [etat] });
  },
};

export const langueGabc = StreamLanguage.define(modeGabc);

function tokeniserLySimple(stream, etat) {
  if (etat.commentaireBloc) {
    const fin = stream.string.indexOf("%}", stream.pos);
    if (fin >= 0) {
      stream.pos = fin + 2;
      etat.commentaireBloc = false;
      return "comment";
    }
    stream.skipToEnd();
    return "comment";
  }
  if (stream.match(/^\s+/)) return null;
  if (stream.match(/^%{?/)) {
    if (stream.current().startsWith("%{")) {
      const fin = stream.string.indexOf("%}", stream.pos);
      if (fin >= 0) { stream.pos = fin + 2; return "comment"; }
      etat.commentaireBloc = true;
      stream.skipToEnd();
      return "comment";
    }
    stream.skipToEnd();
    return "comment";
  }
  if (stream.match(/^"(?:[^"\\]|\\.)*"?/)) return "string";
  if (stream.match(/^\\[A-Za-z][A-Za-z-]*/)) return "keyword";
  if (stream.match(/^[a-g](?:is|es|isis|eses)?[,']*[0-9]*\.*/)) return "atom";
  if (stream.match(/^[rs][0-9]*\.*/)) return "atom";
  if (stream.match(/^[0-9]+(?:\/[0-9]+)?/)) return "number";
  if (stream.match(/^[{}<>()|~\[\]]/)) return "punctuation";
  if (stream.match(/^[-_^=.,!]/)) return "operator";
  stream.next();
  return null;
}

export const modeLy = {
  name: "lilypond",
  startState() { return { commentaireBloc: false }; },
  copyState(etat) { return { commentaireBloc: etat.commentaireBloc }; },
  token(stream, etat) { return tokeniserLySimple(stream, etat); },
};

export const langueLy = StreamLanguage.define(modeLy);
