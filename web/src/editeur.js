// Éditeur CodeMirror 6 de la page d'un document libre.
// Amélioration progressive : le <textarea> et le formulaire restent en place
// sans script ; avec, l'éditeur le remplace à l'écran et recopie son contenu
// dans le <textarea> avant toute soumission.
import { Compartment, EditorState } from "@codemirror/state";
import {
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
} from "@codemirror/commands";
import {
  highlightSelectionMatches,
  search,
  searchKeymap,
  selectNextOccurrence,
} from "@codemirror/search";
import { closeBrackets, closeBracketsKeymap } from "@codemirror/autocomplete";
import {
  HighlightStyle,
  bracketMatching,
  syntaxHighlighting,
} from "@codemirror/language";
import { tags } from "@lezer/highlight";
import { langueSile } from "./langage.js";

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

function initialiser() {
  const textarea = document.getElementById("source");
  if (!textarea || !textarea.form) {
    return;
  }
  const form = textarea.form;

  const style = document.createElement("style");
  style.textContent =
    ".zone-editeur{margin:.5rem 0;max-width:100%}" +
    ".statut-editeur{min-height:1.2em;font-size:.9rem;margin:.3rem 0}" +
    ".editeur-aide{font-size:.85rem;opacity:.8;margin:.2rem 0 .5rem}";
  document.head.appendChild(style);

  const zone = document.createElement("div");
  zone.className = "zone-editeur";
  textarea.parentNode.insertBefore(zone, textarea);
  const statut = document.createElement("p");
  statut.className = "statut-editeur";
  statut.setAttribute("role", "status");
  statut.setAttribute("aria-live", "polite");
  zone.parentNode.insertBefore(statut, textarea);
  const aide = document.createElement("p");
  aide.className = "editeur-aide";
  aide.textContent =
    "Tab indente ; Échap puis Tab déplace le focus hors de l'éditeur. " +
    "Ctrl+S enregistre, Ctrl+Entrée enregistre et grave.";
  zone.parentNode.insertBefore(aide, textarea);

  const theme = new Compartment();
  const coloration = new Compartment();
  const media =
    window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)");
  const estSombre = () => Boolean(media && media.matches);
  let sourceEnregistree = textarea.value;
  let enCours = false;
  let soumissionEnCours = false;

  const majStatut = (message) => {
    statut.textContent = message;
  };
  const contenu = () => vue.state.doc.toString();
  const synchroniser = () => {
    textarea.value = contenu();
  };
  const estModifie = () => contenu() !== sourceEnregistree;

  const enregistrer = async (graver) => {
    if (enCours) {
      return false;
    }
    const instantane = contenu();
    synchroniser();
    const params = new URLSearchParams();
    params.set("source", instantane);
    if (graver) {
      params.set("graver", "1");
    }
    enCours = true;
    majStatut(graver ? "Enregistrement et gravure…" : "Enregistrement…");
    try {
      const reponse = await fetch(form.action, {
        method: "POST",
        headers: {
          "Content-Type": "application/x-www-form-urlencoded;charset=UTF-8",
        },
        body: params.toString(),
        credentials: "same-origin",
      });
      if (!reponse.ok) {
        let message =
          "Échec de l'enregistrement (code " + reponse.status + ").";
        try {
          const texte = await reponse.text();
          const doc = new DOMParser().parseFromString(texte, "text/html");
          const erreur = doc.querySelector(".erreur");
          if (erreur && erreur.textContent.trim()) {
            message = erreur.textContent.trim();
          }
        } catch (_ignorer) {
          // Garde le message avec le code HTTP.
        }
        majStatut(message);
        return false;
      }
      sourceEnregistree = instantane;
      if (graver) {
        soumissionEnCours = true;
        const adresse = new URL(form.action, location.href);
        const nom = adresse.searchParams.get("nom");
        location.assign(
          nom ? "/suivi?nom=" + encodeURIComponent(nom) : adresse.pathname + adresse.search,
        );
      } else {
        majStatut("Enregistré.");
      }
      return true;
    } catch (erreur) {
      majStatut(
        "Enregistrement impossible : " +
          (erreur && erreur.message ? erreur.message : String(erreur)),
      );
      return false;
    } finally {
      enCours = false;
    }
  };

  const raccourcis = [
    {
      key: "Mod-s",
      preventDefault: true,
      run: () => {
        enregistrer(false);
        return true;
      },
    },
    {
      key: "Mod-Enter",
      preventDefault: true,
      run: () => {
        enregistrer(true);
        return true;
      },
    },
    {
      key: "Ctrl-s",
      preventDefault: true,
      run: () => {
        enregistrer(false);
        return true;
      },
    },
    {
      key: "Ctrl-Enter",
      preventDefault: true,
      run: () => {
        enregistrer(true);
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
          search({ top: true }),
          highlightSelectionMatches(),
          EditorView.lineWrapping,
          EditorView.contentAttributes.of({
            "aria-label": "Source SILE (document.sil)",
            spellcheck: "false",
            autocapitalize: "off",
            autocorrect: "off",
          }),
          theme.of(estSombre() ? themeSombre : themeClair),
          coloration.of(
            syntaxHighlighting(estSombre() ? colorationSombre : colorationClaire),
          ),
          langueSile,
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
    statut.remove();
    aide.remove();
    style.remove();
    return;
  }

  textarea.hidden = true;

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
    sourceEnregistree = contenu();
    soumissionEnCours = true;
  });

  window.addEventListener("beforeunload", (evenement) => {
    if (soumissionEnCours || !estModifie()) {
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
