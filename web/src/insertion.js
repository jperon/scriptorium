// Modèles insérés par la barre au-dessus de l'éditeur : fonctions pures qui
// rendent les changements (une seule transaction, donc un seul Ctrl+Z).

export const IMAGES = /\.(png|jpe?g|pdf|eps|svg)$/i;

// « avant » et « apres » entourent la sélection, ou « defaut » s'il n'y en a pas.
export const ACTIONS = {
  titre: {
    bloc: true,
    avant: "\\center{\\font[size=16pt,weight=700]{",
    defaut: "Titre",
    apres: "}}\n\\medskip",
  },
  gras: { avant: "\\strong{", defaut: "", apres: "}" },
  italique: { avant: "\\em{", defaut: "", apres: "}" },
  rouge: { module: "packages.color", avant: "\\color[color=red]{", defaut: "", apres: "}" },
  chant: {
    module: "packages.gabc",
    bloc: true,
    avant: "\\begin[initial=none]{gabc}\n",
    defaut: "(c4) Al(g)le(gh)lú(hg)ia.(g) (::)",
    apres: "\n\\end{gabc}",
  },
  musique: {
    module: "packages.lilypond",
    bloc: true,
    avant: "\\begin{lilypond}\n",
    // Dans le bloc, SILE lit les accolades : « \\{ » et « \\} » pour LilyPond.
    defaut: "\\relative c' \\{ c4 d e f | g2 g \\}",
    apres: "\n\\end{lilypond}",
  },
  image: { module: "packages.image", bloc: true },
  saut: { bloc: true, avant: "\\supereject", defaut: "", apres: "", sansSelection: true },
};

function modeleImage(fichier) {
  const svg = /\.svg$/i.test(fichier);
  return {
    module: svg ? "packages.svg" : "packages.image",
    bloc: true,
    avant: `\\${svg ? "svg" : "img"}[src=${fichier},width=80%fw]`,
    defaut: "",
    apres: "",
    sansSelection: true,
  };
}

// Le texte sans ses commentaires, à positions conservées.
function sansCommentaires(texte) {
  return texte.replace(/(^|[^\\])(%[^\n]*)/gm, (_, a, c) => a + " ".repeat(c.length));
}

function finDeLigne(texte, i) {
  const n = texte.indexOf("\n", i);
  return n < 0 ? texte.length : n;
}

// Où ajouter « \use » (après le dernier, sinon après « \begin{document} ») et
// bornes du corps du document.
export function reperes(texte) {
  const net = sansCommentaires(texte);
  const debut = /\\begin\s*(\[[^\]]*\])?\s*\{document\}/.exec(net);
  let preambule = debut ? finDeLigne(net, debut.index) : 0;
  const uses = /\\use\s*\[[^\]]*\]/g;
  for (let m = uses.exec(net); m; m = uses.exec(net)) {
    preambule = Math.max(preambule, finDeLigne(net, m.index));
  }
  const fin = net.lastIndexOf("\\end{document}");
  return { preambule, fin: fin < 0 ? texte.length : fin };
}

function utilise(texte, module) {
  const nom = module.replace(/\./g, "\\.");
  return new RegExp(`\\\\use\\s*\\[[^\\]]*module\\s*=\\s*"?${nom}(?![\\w.])`).test(
    sansCommentaires(texte),
  );
}

// Lignes vides à ajouter pour isoler un bloc.
function marge(voisin, avant) {
  if (voisin === "") {
    return "";
  }
  const n = (avant ? /\n*$/ : /^\n*/).exec(voisin)[0].length;
  return "\n".repeat(Math.max(0, 2 - n));
}

// Rend { changes, selection } pour une transaction CodeMirror.
export function inserer(texte, de, a, nom, fichier) {
  const action = fichier ? modeleImage(fichier) : ACTIONS[nom];
  const { preambule, fin } = reperes(texte);
  if (action.sansSelection) {
    de = a;
  }
  // Curseur hors du corps (éditeur jamais cliqué, par exemple) : à la fin.
  if (de <= preambule && preambule > 0) {
    de = a = fin;
  } else if (de > fin) {
    de = a = fin;
  }
  const selection = texte.slice(de, a);
  const corps = selection || action.defaut;
  let avant = action.avant;
  let apres = action.apres;
  if (action.bloc) {
    avant = marge(texte.slice(0, de), true) + avant;
    apres += marge(texte.slice(a), false);
  }
  const changes = [];
  let decalage = 0;
  if (action.module && !utilise(texte, action.module)) {
    const use = `\\use[module=${action.module}]`;
    const ajout = preambule > 0 ? `\n${use}` : `${use}\n`;
    changes.push({ from: preambule, insert: ajout });
    decalage = ajout.length;
  }
  changes.push({ from: de, to: a, insert: avant + corps + apres });
  const ancre = de + decalage + avant.length;
  return {
    changes,
    selection: action.sansSelection
      ? { anchor: ancre + apres.length, head: ancre + apres.length }
      : { anchor: ancre, head: ancre + corps.length },
  };
}
