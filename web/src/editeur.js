// Éditeur CodeMirror 6 de la page d'un document libre.
// Amélioration progressive : le <textarea> et le formulaire restent en place
// sans script ; avec, l'éditeur le remplace à l'écran et recopie son contenu
// dans le <textarea> avant toute soumission.
import { Compartment, EditorState, StateField } from "@codemirror/state";
import {
  Decoration,
  EditorView,
  drawSelection,
  dropCursor,
  highlightActiveLine,
  highlightActiveLineGutter,
  keymap,
  lineNumbers,
  rectangularSelection,
} from "@codemirror/view";
import {
  addCursorAbove,
  addCursorBelow,
  defaultKeymap,
  history,
  historyKeymap,
  indentWithTab,
  isolateHistory,
} from "@codemirror/commands";
import {
  highlightSelectionMatches,
  search,
  searchKeymap,
  selectNextOccurrence,
} from "@codemirror/search";
import {
  autocompletion,
  closeBrackets,
  closeBracketsKeymap,
} from "@codemirror/autocomplete";
import {
  HighlightStyle,
  bracketMatching,
  syntaxHighlighting,
} from "@codemirror/language";
import { tags } from "@lezer/highlight";
import { langueGabc, langueSile } from "./langage.js";
import { creerBarre } from "./barre.js";
import { sourceCompletion } from "./completion.js";
import { inserer } from "./insertion.js";
import { marqueErreur, marquer, position } from "./erreur.js";
import { cheminsCantus, cheminsInclude, initialiserArbre } from "./arbre.js";

// Listes données par la page (attributs « data-… » du <textarea>).
function liste(element, nom) {
  try {
    const valeur = JSON.parse(element.dataset[nom] || "[]");
    return Array.isArray(valeur) ? valeur : [];
  } catch (erreur) {
    return [];
  }
}

// Interface de recherche, remplacement et navigation en français.
const phrasesFr = {
  "Find": "Rechercher",
  "Replace": "Remplacer",
  "next": "suivant",
  "previous": "précédent",
  "all": "tout sélectionner",
  "match case": "respecter la casse",
  "regexp": "expression régulière",
  "by word": "mot entier",
  "replace": "remplacer",
  "replace all": "tout remplacer",
  "close": "fermer",
  "current match": "Correspondance actuelle",
  "on line": "à la ligne",
  "Go to line": "Aller à la ligne",
  "go": "aller",
  "Control character": "Caractère de contrôle",
  "replaced $ matches": "$ correspondances remplacées",
  "replaced match on line $": "correspondance remplacée à la ligne $",
};

const themeClair = EditorView.theme(
  {
    "&": {
      color: "#1a1a1a",
      backgroundColor: "#ffffff",
      border: "1px solid #888",
      borderRadius: "4px",
      maxWidth: "100%",
    },
    ".cm-scroller": {
      fontFamily: "monospace",
      fontSize: "0.9rem",
      lineHeight: "1.45",
    },
    ".cm-content": { caretColor: "#1a1a1a" },
    ".cm-gutters": {
      backgroundColor: "#f4f4f4",
      color: "#595959",
      borderRight: "1px solid #cccccc",
    },
    ".cm-activeLine": { backgroundColor: "#f0f4f8" },
    ".cm-activeLineGutter": { backgroundColor: "#e4eaf0" },
    "&.cm-focused .cm-selectionBackground, .cm-selectionBackground, ::selection":
      { backgroundColor: "#cfe2ff" },
    ".cm-cursor, .cm-dropCursor": { borderLeftColor: "#1a1a1a" },
    ".cm-matchingBracket": {
      backgroundColor: "#b7e1cd",
      outline: "1px solid #2e7d32",
    },
    ".cm-nonmatchingBracket": { backgroundColor: "#ffd6d6" },
    ".cm-searchMatch": { backgroundColor: "#ffe08a" },
    ".cm-searchMatch.cm-searchMatch-selected": { backgroundColor: "#ffc34d" },
    ".cm-selectionMatch": { backgroundColor: "#d9ead3" },
    ".cm-panels": {
      backgroundColor: "#f4f4f4",
      color: "#1a1a1a",
      borderColor: "#cccccc",
    },
    ".cm-textfield": {
      backgroundColor: "#ffffff",
      color: "#1a1a1a",
      border: "1px solid #888888",
    },
    ".cm-button": {
      backgroundColor: "#e6e6e6",
      backgroundImage: "none",
      color: "#1a1a1a",
      border: "1px solid #888888",
    },
  },
  { dark: false },
);

const themeSombre = EditorView.theme(
  {
    "&": {
      color: "#e6e6e6",
      backgroundColor: "#1e1e1e",
      border: "1px solid #666666",
      borderRadius: "4px",
      maxWidth: "100%",
    },
    ".cm-scroller": {
      fontFamily: "monospace",
      fontSize: "0.9rem",
      lineHeight: "1.45",
    },
    ".cm-content": { caretColor: "#e6e6e6" },
    ".cm-gutters": {
      backgroundColor: "#252526",
      color: "#c4c4c4",
      borderRight: "1px solid #444444",
    },
    ".cm-activeLine": { backgroundColor: "#2a2d2e" },
    ".cm-activeLineGutter": { backgroundColor: "#2f3337" },
    "&.cm-focused .cm-selectionBackground, .cm-selectionBackground, ::selection":
      { backgroundColor: "#1f3f66" },
    ".cm-cursor, .cm-dropCursor": { borderLeftColor: "#e6e6e6" },
    ".cm-matchingBracket": {
      backgroundColor: "#2e6b3f",
      outline: "1px solid #7bc47f",
    },
    ".cm-nonmatchingBracket": { backgroundColor: "#6b1f1f" },
    ".cm-searchMatch": { backgroundColor: "#5a4a00" },
    ".cm-searchMatch.cm-searchMatch-selected": { backgroundColor: "#7a5c00" },
    ".cm-selectionMatch": { backgroundColor: "#3a4a5a" },
    ".cm-panels": {
      backgroundColor: "#252526",
      color: "#e6e6e6",
      borderColor: "#444444",
    },
    ".cm-textfield": {
      backgroundColor: "#1e1e1e",
      color: "#e6e6e6",
      border: "1px solid #888888",
    },
    ".cm-button": {
      backgroundColor: "#3a3a3a",
      backgroundImage: "none",
      color: "#e6e6e6",
      border: "1px solid #888888",
    },
  },
  { dark: true },
);

const colorationClaire = HighlightStyle.define([
  { tag: tags.comment, color: "#555555" },
  { tag: tags.keyword, color: "#0b4f8a" },
  { tag: tags.string, color: "#7a2e00" },
  { tag: tags.number, color: "#5b2a86" },
  { tag: tags.atom, color: "#1a4d2e" },
  { tag: tags.operator, color: "#4a4a4a" },
  { tag: tags.punctuation, color: "#333333" },
  { tag: tags.propertyName, color: "#6a3d00" },
  { tag: tags.attributeName, color: "#6a3d00" },
  { tag: tags.attributeValue, color: "#7a2e00" },
  { tag: tags.typeName, color: "#14532d" },
  { tag: tags.variableName, color: "#1f3a5f" },
  { tag: tags.tagName, color: "#005a5a" },
  { tag: tags.meta, color: "#5b2a86" },
  { tag: tags.escape, color: "#7a2e00" },
  { tag: tags.invalid, color: "#b00020" },
]);

const colorationSombre = HighlightStyle.define([
  { tag: tags.comment, color: "#c4c4c4" },
  { tag: tags.keyword, color: "#8ab4f8" },
  { tag: tags.string, color: "#f8c58a" },
  { tag: tags.number, color: "#c9a7ff" },
  { tag: tags.atom, color: "#a5d6a7" },
  { tag: tags.operator, color: "#d4d4d4" },
  { tag: tags.punctuation, color: "#e0e0e0" },
  { tag: tags.propertyName, color: "#ffd580" },
  { tag: tags.attributeName, color: "#ffd580" },
  { tag: tags.attributeValue, color: "#f8c58a" },
  { tag: tags.typeName, color: "#a5d6a7" },
  { tag: tags.variableName, color: "#cfe2ff" },
  { tag: tags.tagName, color: "#80cbc4" },
  { tag: tags.meta, color: "#c9a7ff" },
  { tag: tags.escape, color: "#f8c58a" },
  { tag: tags.invalid, color: "#ff8a8a" },
]);

// La ligne fautive de la dernière gravure : marque et lien « Aller à la ligne ».
// Si l'erreur désigne un autre fichier du document, le lien y navigue.
function suivreErreur(vue, sourceNom) {
  const lien = () => document.querySelector("#etat-ligne a");
  const message = () => {
    const element = document.getElementById("etat-message");
    return element ? element.textContent : "";
  };
  const memeFichier = (fichier) => !fichier || fichier === sourceNom;
  const aller = (ligne) => {
    const ou = position(vue.state.doc, ligne);
    if (ou === null) {
      return;
    }
    // Montrer la saisie, si elle est masquée ou dans l'autre onglet.
    const agrandi = document.getElementById("agrandir-apercu");
    if (agrandi && agrandi.getAttribute("aria-pressed") === "true") {
      agrandi.click();
    }
    const onglet = document.getElementById("onglet-saisie");
    if (onglet && onglet.offsetParent) {
      onglet.click();
    }
    vue.dispatch({ selection: { anchor: ou }, scrollIntoView: true });
    vue.focus();
  };

  if (lien() && lien().dataset.ligne && memeFichier(lien().dataset.fichier)) {
    vue.dispatch(marquer(vue.state, Number(lien().dataset.ligne), message()));
  }
  document.addEventListener("scriptorium-etat", (evenement) => {
    const etat = evenement.detail || {};
    vue.dispatch(
      marquer(
        vue.state,
        memeFichier(etat.fichier) ? etat.ligne : null,
        etat.message,
      ),
    );
  });
  document.addEventListener("click", (evenement) => {
    const cible = evenement.target.closest && evenement.target.closest("#etat-ligne a");
    if (cible) {
      if (!memeFichier(cible.dataset.fichier)) return;
      evenement.preventDefault();
      aller(Number(cible.dataset.ligne));
    }
  });
  const allerHash = (hash = window.location.hash) => {
    const demandee = /^#ligne-(\d+)$/.exec(hash);
    if (demandee) {
      aller(Number(demandee[1]));
    }
  };
  window.addEventListener("hashchange", () => allerHash());
  document.addEventListener("click", (evenement) => {
    const cible =
      evenement.target &&
      evenement.target.closest &&
      evenement.target.closest('a[href*="#ligne-"]');
    if (!cible || cible.closest("#etat-ligne")) return;
    if (
      evenement.ctrlKey ||
      evenement.metaKey ||
      evenement.shiftKey ||
      evenement.altKey ||
      (evenement.button !== undefined && evenement.button !== 0)
    ) {
      return;
    }
    let adresse;
    try {
      adresse = new URL(cible.href, window.location.href);
    } catch (_ignorer) {
      return;
    }
    const courante = new URL(window.location.href);
    if (
      adresse.origin !== courante.origin ||
      adresse.pathname !== courante.pathname ||
      adresse.searchParams.toString() !== courante.searchParams.toString() ||
      !/^#ligne-\d+$/.test(adresse.hash)
    ) {
      return;
    }
    evenement.preventDefault();
    if (window.location.hash !== adresse.hash) {
      window.history.pushState(null, "", adresse.hash);
    }
    allerHash(adresse.hash);
  });
  allerHash();
}

// Chemins des \include et \cantus : info-bulle au survol et Ctrl+clic pour
// ouvrir le niveau ou le chant correspondant.
function liensSource(texte) {
  const includes = cheminsInclude(texte).map((c) => ({ ...c, genre: "include" }));
  return includes
    .concat(cheminsCantus(texte))
    .sort((a, b) => a.debut - b.debut);
}

const champChemins = StateField.define({
  create(state) {
    return liensSource(state.doc.toString());
  },
  update(chemins, transaction) {
    return transaction.docChanged
      ? liensSource(transaction.state.doc.toString())
      : chemins;
  },
  provide: (champ) =>
    EditorView.decorations.from(champ, (chemins) => {
      if (!chemins.length) return Decoration.none;
      return Decoration.set(
        chemins.map((chemin) =>
          Decoration.mark({
            class:
              chemin.genre === "cantus"
                ? "cm-chemin-chant"
                : "cm-chemin-include",
            attributes: {
              title:
                chemin.genre === "cantus"
                  ? "Ctrl+clic (ou Cmd+clic) pour ouvrir ce chant"
                  : "Ctrl+clic (ou Cmd+clic) pour ouvrir ce niveau",
            },
          }).range(chemin.debut, chemin.fin),
        ),
      );
    }),
});

function ouvrirChemins(nom, partie) {
  return EditorView.domEventHandlers({
    click(evenement, vue) {
      if (
        !(evenement.ctrlKey || evenement.metaKey) ||
        evenement.altKey ||
        evenement.shiftKey
      ) {
        return false;
      }
      const pos = vue.posAtCoords({
        x: evenement.clientX,
        y: evenement.clientY,
      });
      if (pos === null) return false;
      const trouve = vue.state
        .field(champChemins)
        .find((chemin) => pos >= chemin.debut && pos < chemin.fin);
      if (!trouve || !nom) return false;
      evenement.preventDefault();
      const adresse = new URL("/doc", window.location.origin);
      adresse.searchParams.set("nom", nom);
      if (trouve.genre === "cantus") {
        if (partie) adresse.searchParams.set("partie", partie);
        adresse.searchParams.set("fichier", trouve.chemin);
      } else {
        adresse.searchParams.set("partie", trouve.chemin);
      }
      window.location.href = adresse.pathname + adresse.search;
      return true;
    },
  });
}

function initialiser() {
  const textarea = document.getElementById("source");
  if (!textarea || !textarea.form) {
    return;
  }
  const form = textarea.form;
  const fichiers = liste(textarea, "fichiers");
  const polices = liste(textarea, "polices");
  const modele = textarea.dataset.modele === "1";
  const sourceNom = textarea.dataset.source || "document.sil";
  const nom = textarea.dataset.nom || "";
  const fichier = textarea.dataset.fichier || "";
  const estGabc = Boolean(fichier);
  const partie = textarea.dataset.partie || "";

  const zone = document.createElement("div");
  zone.className = "zone-editeur";
  textarea.parentNode.insertBefore(zone, textarea);
  // L'aide des touches va dans le bloc repliable sous l'éditeur.
  const aide = document.createElement("p");
  aide.className = "note";
  aide.textContent =
    "Tab indente ; Échap puis Tab déplace le focus hors de l'éditeur. " +
    "Ctrl+S enregistre, Ctrl+Entrée enregistre et grave.";
  (document.getElementById("aide-saisie") || form).appendChild(aide);

  const theme = new Compartment();
  const coloration = new Compartment();
  const media =
    window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)");
  const estSombre = () => Boolean(media && media.matches);
  let sourceEnregistree = textarea.value;

  const contenu = () => vue.state.doc.toString();
  const synchroniser = () => {
    textarea.value = contenu();
  };
  const estModifie = () => contenu() !== sourceEnregistree;

  const demanderEnregistrement = (graver) => {
    if (
      window.scriptoriumDocument &&
      typeof window.scriptoriumDocument.enregistrer === "function"
    ) {
      window.scriptoriumDocument.enregistrer(graver);
      return;
    }
    // Les boutons sont hors du formulaire (attribut « form »).
    const bouton = Array.from(form.elements).find(
      (element) =>
        element.type === "submit" && element.name === (graver ? "graver" : ""),
    );
    if (form.requestSubmit) {
      form.requestSubmit(bouton || undefined);
    } else {
      form.submit();
    }
  };

  const raccourcis = [
    {
      key: "Mod-s",
      preventDefault: true,
      run: () => {
        demanderEnregistrement(false);
        return true;
      },
    },
    {
      key: "Mod-Enter",
      preventDefault: true,
      run: () => {
        demanderEnregistrement(true);
        return true;
      },
    },
    {
      key: "Ctrl-s",
      preventDefault: true,
      run: () => {
        demanderEnregistrement(false);
        return true;
      },
    },
    {
      key: "Ctrl-Enter",
      preventDefault: true,
      run: () => {
        demanderEnregistrement(true);
        return true;
      },
    },
    { key: "Mod-d", preventDefault: true, run: selectNextOccurrence },
    { key: "Alt-ArrowUp", run: addCursorAbove },
    { key: "Alt-ArrowDown", run: addCursorBelow },
  ];

  let vue;
  try {
    vue = new EditorView({
      parent: zone,
      state: EditorState.create({
        doc: textarea.value,
        extensions: [
          EditorState.phrases.of(phrasesFr),
          EditorState.tabSize.of(2),
          EditorState.allowMultipleSelections.of(true),
          lineNumbers(),
          highlightActiveLine(),
          highlightActiveLineGutter(),
          drawSelection(),
          dropCursor(),
          rectangularSelection(),
          history(),
          bracketMatching(),
          closeBrackets(),
          ...(estGabc
            ? []
            : [
                autocompletion({
                  override: [sourceCompletion({ polices, fichiers, modele })],
                }),
              ]),
          search({ top: true }),
          highlightSelectionMatches(),
          EditorView.lineWrapping,
          EditorView.updateListener.of((maj) => {
            if (maj.docChanged) {
              synchroniser();
              form.dispatchEvent(
                new CustomEvent("scriptorium-modification", {
                  bubbles: true,
                  detail: { contenu: contenu() },
                }),
              );
            }
          }),
          EditorView.contentAttributes.of({
            "aria-label": estGabc
              ? `Chant GABC (${sourceNom})`
              : `Source SILE (${sourceNom})`,
            spellcheck: "false",
            autocapitalize: "off",
            autocorrect: "off",
          }),
          theme.of(estSombre() ? themeSombre : themeClair),
          coloration.of(
            syntaxHighlighting(estSombre() ? colorationSombre : colorationClaire),
          ),
          estGabc ? langueGabc : langueSile,
          marqueErreur,
          ...(estGabc ? [] : [champChemins, ouvrirChemins(nom, partie)]),
          keymap.of([
            ...raccourcis,
            indentWithTab,
            ...closeBracketsKeymap,
            ...searchKeymap,
            ...historyKeymap,
            ...defaultKeymap,
          ]),
        ],
      }),
    });
  } catch (erreur) {
    zone.remove();
    aide.remove();
    return;
  }

  if (!estGabc) {
    const barre = creerBarre(fichiers, (action, fichier) => {
      const { from, to } = vue.state.selection.main;
      vue.dispatch({
        ...inserer(contenu(), from, to, action, fichier),
        annotations: isolateHistory.of("full"),
        scrollIntoView: true,
        userEvent: "input",
      });
      vue.focus();
    });
    zone.insertBefore(barre, zone.firstChild);
  }

  suivreErreur(vue, sourceNom);
  initialiserArbre();

  textarea.hidden = true;
  window.editeurScriptorium = {
    contenu: () => contenu(),
    synchroniser,
    estModifie,
    marquerEnregistre: (texte) => {
      sourceEnregistree = typeof texte === "string" ? texte : contenu();
    },
  };

  if (media) {
    const majTheme = () => {
      vue.dispatch({
        effects: [
          theme.reconfigure(estSombre() ? themeSombre : themeClair),
          coloration.reconfigure(
            syntaxHighlighting(estSombre() ? colorationSombre : colorationClaire),
          ),
        ],
      });
    };
    if (media.addEventListener) {
      media.addEventListener("change", majTheme);
    } else if (media.addListener) {
      media.addListener(majTheme);
    }
  }

  form.addEventListener("submit", () => {
    synchroniser();
  });

  window.addEventListener("beforeunload", (evenement) => {
    if (!estModifie()) {
      return;
    }
    evenement.preventDefault();
    evenement.returnValue = "";
  });
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", initialiser);
} else {
  initialiser();
}
