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

// Commandes propres au document à modèle, telles qu'elles figurent dans un livre.sil.
const COMMANDES_MODELE = [
  ["sectio", "titre de section du livre", "sectio[id=${}]{${}}"],
  ["dies", "titre de jour", "dies[clavis=${}]{${}}"],
  ["cantus", "chant d'un fichier GABC", "cantus{${}}"],
  ["versus", "verset de psaume", "versus{${}}"],
];

const ENVIRONNEMENTS = [
  ["gabc", "chant grégorien"],
  // Bloc littéral : les accolades de LilyPond y restent.
  ["raw", "musique LilyPond", "\\begin[type=lilypond]{raw}\n${}\n\\end{raw}"],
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
  sectio: [["id", "identifiant de la section"]],
  dies: [["clavis", "clé du jour"], ["gradus", "rang liturgique"], ["date", "date liturgique"]],
  cantus: [["hic", "graver ici"], ["nota", "note sur la pièce"], ["suite", "suite d'une pièce"]],
};

const MUSIQUE = /\.(ly|abc|mei|musicxml|mxl|mid|midi|mscz)$/i;

// Fichiers attendus selon la commande en cours de saisie.
const FICHIERS = [
  [/\\img\[[^\]]*src=([^,\]]*)$/, /\.(png|jpe?g|pdf|eps)$/i],
  [/\\svg\[[^\]]*src=([^,\]]*)$/, /\.svg$/i],
  [/\\gabcfile\{([^}]*)$/, /\.gabc$/i],
  [/\\cantus\{([^}]*)$/, /\.gabc$/i, true],
  [/\\lilypondfile(?:\[[^\]]*\])?\{([^}]*)$/, /\.(ly|ily)$/i],
  [/\\musicfile(?:\[[^\]]*\])?\{([^}]*)$/, MUSIQUE],
  [/\\include\[[^\]]*src=([^,\]]*)$/, /\.sil$/i],
];

// L'environnement de musique (gabc, lilypond, raw) encore ouvert à la fin du
// texte, sinon null. Seul son propre « \end » le ferme.
function blocOuvert(texte) {
  const re = /\\(begin|end)(?:\[[^\]]*\])?\{(gabc|lilypond|raw)\}/g;
  let ouvert = null;
  for (let m = re.exec(texte); m; m = re.exec(texte)) {
    if (!ouvert && m[1] === "begin") {
      ouvert = m[2];
    } else if (m[1] === "end" && m[2] === ouvert) {
      ouvert = null;
    }
  }
  return ouvert;
}

const entrees = (liste, type, suite = "") =>
  liste.map(([nom, detail]) => ({ label: nom, apply: nom + suite, detail, type }));

// « avant » : le texte jusqu'au curseur. Rend { de, options, commande } ou null ;
// « commande » dit que la liste peut s'ouvrir d'elle-même.
export function analyser(avant, { polices = [], fichiers = [], modele = false } = {}) {
  const ligne = avant.slice(avant.lastIndexOf("\n") + 1);
  const resultat = (saisi, options, commande = false) =>
    options.length ? { de: avant.length - saisi.length, options, commande } : null;

  const bloc = blocOuvert(avant);
  const barres = /(\\+)([A-Za-z]*)$/.exec(ligne);
  if (barres && barres[1].length % 2 === 1) {
    const commandes = bloc
      ? [["end", `fermer ${bloc}`, `end{${bloc}}`]]
      : modele
        ? [...COMMANDES, ...COMMANDES_MODELE]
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
  let m = /\\(begin|end)(?:\[[^\]]*\])?\{([A-Za-z]*)$/.exec(ligne);
  if (bloc) {
    return m?.[1] === "end" ? resultat(m[2], entrees([[bloc, `fermer ${bloc}`]], "type")) : null;
  }
  if (m) {
    const options = entrees(ENVIRONNEMENTS, "type");
    if (m[1] === "begin") {
      // Un modèle récrit la commande depuis « \begin » : ses options précèdent le nom.
      ENVIRONNEMENTS.forEach(([, , modele], i) => {
        if (modele) {
          options[i] = { ...options[i], modele, depuis: avant.length - m[0].length };
        }
      });
    }
    return resultat(m[2], options);
  }
  m = /module=([\w.]*)$/.exec(ligne);
  if (m) {
    return resultat(m[1], entrees(MODULES, "namespace"));
  }
  m = /family=([^,\]"]*)$/.exec(ligne);
  if (m) {
    return resultat(m[1], polices.map((p) => ({ label: p, detail: "police disponible", type: "text" })));
  }
  for (const [motif, extensions, seulementModele] of FICHIERS) {
    if (seulementModele && !modele) {
      continue;
    }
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
    options: trouve.options.map((o) => {
      if (!o.modele) {
        return o;
      }
      if (o.depuis === undefined) {
        return { ...o, apply: snippet(o.modele) };
      }
      const apply = (vue, choix, _, a) => {
        // L'accolade déjà fermée par l'éditeur fait partie du remplacement.
        const fin = vue.state.sliceDoc(a, a + 1) === "}" ? a + 1 : a;
        snippet(o.modele)(vue, choix, debut + o.depuis, fin);
      };
      return { ...o, apply };
    }),
  };
};
