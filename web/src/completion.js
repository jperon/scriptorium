// Complétion du source SILE : commandes, environnements, options, polices et
// fichiers joints. « analyser » est pure ; « sourceCompletion » l'adapte à
// @codemirror/autocomplete.
import { snippet } from "@codemirror/autocomplete";

// [nom, description, modèle après la barre oblique]
const COMMANDES = [
  ["begin", "ouvrir un environnement", "begin{${env}}\n${}\n\\end{${env}}"],
  ["use", "charger un module", "use[module=${}]"],
  ["font", "police, corps, graisse", "font[family=${}]{${texte}}"],
  ["strong", "gras", "strong{${}}"],
  ["em", "italique", "em{${}}"],
  ["color", "couleur (packages.color)", "color[color=${red}]{${}}"],
  ["center", "centrer", "center{${}}"],
  ["raggedright", "aligner à gauche", "raggedright{${}}"],
  ["raggedleft", "aligner à droite", "raggedleft{${}}"],
  ["par", "fin de paragraphe", "par"],
  ["noindent", "sans alinéa", "noindent"],
  ["smallskip", "petit espace vertical", "smallskip"],
  ["medskip", "espace vertical moyen", "medskip"],
  ["bigskip", "grand espace vertical", "bigskip"],
  ["hfill", "espace horizontal extensible", "hfill"],
  ["vfill", "espace vertical extensible", "vfill"],
  ["break", "à la ligne", "break"],
  ["supereject", "saut de page", "supereject"],
  ["nofolios", "sans numéros de page", "nofolios"],
  ["img", "image (packages.image)", "img[src=${},width=80%fw]"],
  ["svg", "image SVG (packages.svg)", "svg[src=${},width=80%fw]"],
  ["gabcfile", "chant d'un fichier GABC", "gabcfile{${}}"],
  ["gabcsetup", "réglages du chant", "gabcsetup[${}]"],
  ["lilypond", "musique LilyPond en ligne", "lilypond{${}}"],
  ["lilypondfile", "fichier LilyPond", "lilypondfile{${}}"],
  ["musicfile", "MusicXML, MIDI, ABC, MEI…", "musicfile{${}}"],
  ["include", "insérer un autre fichier SILE", "include[src=${}]"],
];

const ENVIRONNEMENTS = [
  ["gabc", "chant grégorien"],
  ["lilypond", "musique LilyPond"],
  ["center", "centré"],
  ["raggedright", "aligné à gauche"],
  ["raggedleft", "aligné à droite"],
  ["document", "document entier"],
];

const MODULES = [
  ["packages.gabc", "chant grégorien"],
  ["packages.lilypond", "musique LilyPond"],
  ["packages.color", "couleurs"],
  ["packages.image", "images"],
  ["packages.svg", "images SVG"],
  ["packages.lists", "listes"],
  ["packages.footnotes", "notes de bas de page"],
  ["packages.rules", "filets"],
  ["packages.url", "adresses web"],
];

const OPTIONS = {
  font: [
    ["family", "famille de police"],
    ["size", "corps"],
    ["weight", "graisse (400, 700)"],
    ["style", "Regular ou Italic"],
    ["language", "langue (césure)"],
  ],
  gabc: [
    ["initial", "lettrine (auto, none)"],
    ["fontsize", "corps des paroles"],
    ["textfont", "police des paroles"],
    ["notescale", "taille des notes"],
    ["stafflinecolor", "couleur de la portée"],
    ["renderer", "moteur de rendu"],
  ],
  lilypond: [
    ["staffsize", "taille de la portée"],
    ["line-width", "largeur de ligne"],
    ["indent", "retrait du premier système"],
    ["ragged-right", "lignes non justifiées"],
    ["quote", "mettre en retrait"],
  ],
  img: [["src", "fichier"], ["width", "largeur"], ["height", "hauteur"]],
  color: [["color", "couleur"]],
  begin: [["papersize", "format du papier"], ["class", "classe"]],
};

const MUSIQUE = /\.(ly|abc|mei|musicxml|mxl|mid|midi|mscz)$/i;

// Fichiers attendus selon la commande en cours de saisie.
const FICHIERS = [
  [/\\img\[[^\]]*src=([^,\]]*)$/, /\.(png|jpe?g|pdf|eps)$/i],
  [/\\svg\[[^\]]*src=([^,\]]*)$/, /\.svg$/i],
  [/\\gabcfile\{([^}]*)$/, /\.gabc$/i],
  [/\\lilypondfile(?:\[[^\]]*\])?\{([^}]*)$/, /\.(ly|ily)$/i],
  [/\\musicfile(?:\[[^\]]*\])?\{([^}]*)$/, MUSIQUE],
  [/\\include\[[^\]]*src=([^,\]]*)$/, /\.sil$/i],
];

// L'environnement gabc ou lilypond encore ouvert à la fin du texte, sinon null.
function blocOuvert(texte) {
  const re = /\\(begin|end)(?:\[[^\]]*\])?\{(gabc|lilypond)\}/g;
  let ouvert = null;
  for (let m = re.exec(texte); m; m = re.exec(texte)) {
    ouvert = m[1] === "begin" ? m[2] : null;
  }
  return ouvert;
}

const entrees = (liste, type, suite = "") =>
  liste.map(([nom, detail]) => ({ label: nom, apply: nom + suite, detail, type }));

// « avant » : le texte jusqu'au curseur. Rend { de, options, commande } ou null ;
// « commande » dit que la liste peut s'ouvrir d'elle-même.
export function analyser(avant, { polices = [], fichiers = [] } = {}) {
  const ligne = avant.slice(avant.lastIndexOf("\n") + 1);
  const resultat = (saisi, options, commande = false) =>
    options.length ? { de: avant.length - saisi.length, options, commande } : null;

  const bloc = blocOuvert(avant);
  const barres = /(\\+)([A-Za-z]*)$/.exec(ligne);
  if (barres && barres[1].length % 2 === 1) {
    const commandes = bloc
      ? [["end", `fermer ${bloc}`, `end{${bloc}}`]]
      : COMMANDES;
    return resultat(
      "\\" + barres[2],
      commandes.map(([nom, detail, modele]) => ({
        label: "\\" + nom,
        detail,
        modele: "\\" + modele,
        type: "function",
      })),
      true,
    );
  }
  if (bloc) {
    return null;
  }
  let m = /\\(begin|end)(?:\[[^\]]*\])?\{([A-Za-z]*)$/.exec(ligne);
  if (m) {
    return resultat(m[2], entrees(ENVIRONNEMENTS, "type"));
  }
  m = /module=([\w.]*)$/.exec(ligne);
  if (m) {
    return resultat(m[1], entrees(MODULES, "namespace"));
  }
  m = /family=([^,\]"]*)$/.exec(ligne);
  if (m) {
    return resultat(m[1], polices.map((p) => ({ label: p, detail: "police disponible", type: "text" })));
  }
  for (const [motif, extensions] of FICHIERS) {
    m = motif.exec(ligne);
    if (m) {
      return resultat(
        m[1],
        fichiers
          .filter((f) => extensions.test(f))
          .map((f) => ({ label: f, detail: "fichier joint", type: "text" })),
      );
    }
  }
  m = /\\([A-Za-z]+)(?:\{[a-z]*\})?\[(?:[^\]]*,)?\s*([\w-]*)$/.exec(ligne);
  if (m) {
    const environnement = /\\begin\[[^\]]*$/.test(ligne);
    const options = OPTIONS[m[1]] || (environnement && OPTIONS.begin);
    return options ? resultat(m[2], entrees(options, "property", "=")) : null;
  }
  return null;
}

export const sourceCompletion = (donnees) => (contexte) => {
  const debut = Math.max(0, contexte.pos - 20000);
  const trouve = analyser(contexte.state.sliceDoc(debut, contexte.pos), donnees);
  // Hors d'une commande, seulement sur demande (Ctrl+Espace).
  if (!trouve || (!trouve.commande && !contexte.explicit)) {
    return null;
  }
  return {
    from: debut + trouve.de,
    options: trouve.options.map((o) => (o.modele ? { ...o, apply: snippet(o.modele) } : o)),
  };
};
