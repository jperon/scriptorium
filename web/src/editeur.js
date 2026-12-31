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
import { langueGabc, langueLy, langueSile } from "./langage.js";
import { creerBarre } from "./barre.js";
import { sourceCompletion } from "./completion.js";
import { inserer } from "./insertion.js";
import { marqueErreur, marquer, position } from "./erreur.js";
import { cheminsPartitions, cheminsInclude, initialiserArbre } from "./arbre.js";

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

// Les couleurs viennent des variables de pages.lua (light-dark() suit le thème
// clair ou sombre du système) ; seul le drapeau « dark » de CodeMirror change.
const themeEditeur = (sombre) =>
  EditorView.theme(
    {
      "&": {
        color: "var(--texte)",
        backgroundColor: "var(--editeur-fond)",
        border: "1px solid var(--bordure-forte)",
        borderRadius: "var(--rayon-petit)",
        maxWidth: "100%",
      },
      ".cm-scroller": {
        fontFamily: "var(--police-chasse)",
        fontSize: "0.9rem",
        lineHeight: "1.45",
      },
      ".cm-content": { caretColor: "var(--texte)" },
      ".cm-gutters": {
        backgroundColor: "var(--editeur-gouttiere)",
        color: "var(--texte-doux)",
        borderRight: "1px solid var(--bordure)",
      },
      ".cm-activeLine": { backgroundColor: "var(--editeur-ligne-active)" },
      ".cm-activeLineGutter": {
        backgroundColor: "var(--editeur-gouttiere-active)",
      },
      "&.cm-focused .cm-selectionBackground, .cm-selectionBackground, ::selection":
        { backgroundColor: "var(--selection)" },
      ".cm-cursor, .cm-dropCursor": { borderLeftColor: "var(--texte)" },
      ".cm-matchingBracket": {
        backgroundColor: "var(--editeur-crochet)",
        outline: "1px solid var(--editeur-crochet-bord)",
      },
      ".cm-nonmatchingBracket": {
        backgroundColor: "var(--editeur-crochet-ko)",
      },
      ".cm-searchMatch": { backgroundColor: "var(--editeur-recherche)" },
      ".cm-searchMatch.cm-searchMatch-selected": {
        backgroundColor: "var(--editeur-recherche-active)",
      },
      ".cm-selectionMatch": { backgroundColor: "var(--editeur-occurrence)" },
      ".cm-panels": {
        backgroundColor: "var(--editeur-panneau)",
        color: "var(--texte)",
        borderColor: "var(--bordure)",
      },
      ".cm-textfield": {
        backgroundColor: "var(--editeur-champ)",
        color: "var(--texte)",
        border: "1px solid var(--bordure-forte)",
      },
      ".cm-button": {
        backgroundColor: "var(--editeur-bouton)",
        backgroundImage: "none",
        color: "var(--texte)",
        border: "1px solid var(--bordure-forte)",
      },
    },
    { dark: sombre },
  );

const themeClair = themeEditeur(false);
const themeSombre = themeEditeur(true);

const coloration = HighlightStyle.define([
  { tag: tags.comment, color: "var(--syntaxe-commentaire)" },
  { tag: tags.keyword, color: "var(--syntaxe-mot-cle)" },
  { tag: tags.string, color: "var(--syntaxe-chaine)" },
  { tag: tags.number, color: "var(--syntaxe-nombre)" },
  { tag: tags.atom, color: "var(--syntaxe-atome)" },
  { tag: tags.operator, color: "var(--syntaxe-operateur)" },
  { tag: tags.punctuation, color: "var(--syntaxe-ponctuation)" },
  { tag: tags.propertyName, color: "var(--syntaxe-propriete)" },
  { tag: tags.attributeName, color: "var(--syntaxe-propriete)" },
  { tag: tags.attributeValue, color: "var(--syntaxe-chaine)" },
  { tag: tags.typeName, color: "var(--syntaxe-type)" },
  { tag: tags.variableName, color: "var(--syntaxe-variable)" },
  { tag: tags.tagName, color: "var(--syntaxe-balise)" },
  { tag: tags.meta, color: "var(--syntaxe-meta)" },
  { tag: tags.escape, color: "var(--syntaxe-echappement)" },
  { tag: tags.invalid, color: "var(--syntaxe-invalide)" },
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
    .concat(cheminsPartitions(texte))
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
              chemin.genre === "include"
                ? "cm-chemin-include"
                : "cm-chemin-chant",
            attributes: {
              title:
                chemin.genre === "include"
                  ? "Ctrl+clic (ou Cmd+clic) pour ouvrir ce niveau"
                  : "Ctrl+clic (ou Cmd+clic) pour ouvrir cette partition",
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
      if (trouve.genre !== "include") {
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

// La partition sans son en-tête, qui va jusqu’à la ligne %% comprise.
function sansEntete(texte) {
  return texte.replace(/^(?:.*\n)*?%%[ \t]*\n/, "");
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
  const nomSource = fichier || sourceNom;
  const estGabc = /\.gabc$/.test(nomSource);
  const estLy = /\.ly$|\.ily$/.test(nomSource);
  const partie = textarea.dataset.partie || "";

  // Copie synchrone : une copie différée échouerait dès que le nouvel onglet
  // prend la main.
  const blocGrego = document.getElementById("bloc-gregobase");
  if (blocGrego) {
    blocGrego.addEventListener("click", (e) => {
      const lien = e.target.closest("#corriger-gregobase");
      if (!lien) return;
      const copie = document.createElement("textarea");
      copie.value = sansEntete(window.editeurScriptorium.contenu());
      copie.style.position = "fixed";
      copie.style.opacity = "0";
      document.body.appendChild(copie);
      copie.select();
      const fait = document.execCommand("copy");
      copie.remove();
      const message = document.getElementById("message-document");
      if (message) {
        message.textContent = fait
          ? "Partition copiée : collez-la dans le champ « Score » de GregoBase."
          : "La copie de la partition a échoué : copiez-la à la main.";
      }
    });
  }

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
  let remplacementExterne = false;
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
          ...(estGabc || estLy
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
              if (!remplacementExterne) {
                form.dispatchEvent(
                  new CustomEvent("scriptorium-modification", {
                    bubbles: true,
                    detail: { contenu: contenu() },
                  }),
                );
              }
            }
          }),
          EditorView.contentAttributes.of({
            "aria-label": estGabc
              ? `Chant GABC (${sourceNom})`
              : estLy
                ? `Partition LilyPond (${sourceNom})`
                : `Source SILE (${sourceNom})`,
            spellcheck: "false",
            autocapitalize: "off",
            autocorrect: "off",
          }),
          theme.of(estSombre() ? themeSombre : themeClair),
          syntaxHighlighting(coloration),
          estGabc ? langueGabc : (estLy ? langueLy : langueSile),
          marqueErreur,
          ...(estGabc || estLy ? [] : [champChemins, ouvrirChemins(nom, partie)]),
          EditorView.domEventHandlers({
            click(evenement, vueClic) {
              if (!(evenement.ctrlKey || evenement.metaKey) || evenement.altKey || evenement.shiftKey) return false;
              const pos = vueClic.posAtCoords({ x: evenement.clientX, y: evenement.clientY });
              if (pos === null) return false;
              if (!estGabc && !estLy) {
                const chemins = vueClic.state.field(champChemins, false);
                if (chemins && chemins.find((c) => pos >= c.debut && pos < c.fin)) return false;
              }
              const ligneObj = vueClic.state.doc.lineAt(pos);
              const ligne = ligneObj.number;
              const sync = window.scriptoriumSync;
              if (sync && typeof sync.allerALigne === "function") {
                evenement.preventDefault();
                sync.allerALigne(sourceNom, ligne, ligneObj.text);
                return true;
              }
              return false;
            },
          }),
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

  if (!estGabc && !estLy) {
    const creerPartition = async ({ type, titre }) => {
      const ligneObj = vue.state.doc.lineAt(vue.state.selection.main.head);
      const params = new URLSearchParams();
      params.set("nom", nom);
      if (partie) params.set("partie", partie);
      params.set("type", type || "gabc");
      params.set("titre", titre || "");
      params.set("ligne", String(ligneObj.number));
      params.set("source", contenu());
      const champEmpreinte = document.getElementById("empreinte-doc");
      if (champEmpreinte && champEmpreinte.value) params.set("empreinte", champEmpreinte.value);
      const erreurDoc = document.getElementById("erreur-document");
      const messageDoc = document.getElementById("message-document");
      const afficherErreur = (texte) => {
        if (!erreurDoc) return;
        erreurDoc.textContent = texte || "";
        erreurDoc.hidden = !texte;
      };
      if (messageDoc) messageDoc.textContent = "";
      afficherErreur("");
      try {
        const reponse = await fetch("/partition", {
          method: "POST",
          headers: { "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8", "X-Scriptorium": "1" },
          body: params.toString(),
        });
        if (!reponse.ok) {
          let message = "Impossible de créer la partition.";
          try {
            const texte = await reponse.text();
            const doc = new DOMParser().parseFromString(texte, "text/html");
            const err = doc.querySelector(".erreur");
            if (err && err.textContent.trim()) message = err.textContent.trim();
          } catch (_ignorer) {}
          afficherErreur(message);
          return;
        }
        const data = await reponse.json().catch(() => ({}));
        // Le serveur vient d'enregistrer cette source.
        sourceEnregistree = params.get("source");
        if (data.url) window.location.href = data.url;
      } catch (_e) {
        afficherErreur("Impossible de créer la partition.");
      }
    };
    const barre = creerBarre(fichiers, (action, fichier) => {
      const { from, to } = vue.state.selection.main;
      vue.dispatch({
        ...inserer(contenu(), from, to, action, fichier),
        annotations: isolateHistory.of("full"),
        scrollIntoView: true,
        userEvent: "input",
      });
      vue.focus();
    }, { creerPartition });
    zone.insertBefore(barre, zone.firstChild);
    const outil = barre.querySelector('[role="toolbar"]');
    if (outil) {
      const b = document.createElement("button");
      b.type = "button";
      b.textContent = "↔ PDF";
      b.title = "Montrer cette ligne dans l’aperçu (Ctrl+clic dans le code)";
      b.setAttribute("aria-label", "Montrer cette ligne dans l’aperçu");
      b.tabIndex = -1;
      b.addEventListener("click", () => {
        const ligneObj = vue.state.doc.lineAt(vue.state.selection.main.head);
        const sync = window.scriptoriumSync;
        if (sync && typeof sync.allerALigne === "function") sync.allerALigne(sourceNom, ligneObj.number, ligneObj.text);
        vue.focus();
      });
      outil.appendChild(b);
    }
  }

  const remplacerSource = (texte) => {
    sourceEnregistree = texte;
    remplacementExterne = true;
    try {
      vue.dispatch({
        changes: { from: 0, to: vue.state.doc.length, insert: texte },
      });
    } finally {
      remplacementExterne = false;
    }
    synchroniser();
  };

  suivreErreur(vue, sourceNom);

  textarea.hidden = true;
  window.editeurScriptorium = {
    contenu: () => contenu(),
    synchroniser,
    estModifie,
    remplacer: remplacerSource,
    marquerEnregistre: (texte) => {
      sourceEnregistree = typeof texte === "string" ? texte : contenu();
    },
  };

  initialiserArbre({
    editeur: {
      fichier: sourceNom,
      estModifie,
      remplacer: remplacerSource,
    },
  });

  if (media) {
    const majTheme = () => {
      vue.dispatch({
        effects: [
          theme.reconfigure(estSombre() ? themeSombre : themeClair),
        ],
      });
    };
    if (media.addEventListener) {
      media.addEventListener("change", majTheme);
    } else if (media.addListener) {
      media.addListener(majTheme);
    }
  }

  const allerLigneLocale = (ligne) => {
    const ou = position(vue.state.doc, ligne);
    if (ou === null) return false;
    const agrandi = document.getElementById("agrandir-apercu");
    if (agrandi && agrandi.getAttribute("aria-pressed") === "true") agrandi.click();
    const onglet = document.getElementById("onglet-saisie");
    if (onglet && onglet.offsetParent) onglet.click();
    vue.dispatch(marquer(vue.state, ligne, "Ligne correspondante depuis l’aperçu."));
    vue.dispatch({ selection: { anchor: ou }, scrollIntoView: true });
    vue.focus();
    return true;
  };

  document.addEventListener("scriptorium-sync-vers-code", (evenement) => {
    const r = (evenement && evenement.detail) || {};
    if (!r.f || !Number.isFinite(r.l)) return;
    if (r.f === sourceNom) {
      allerLigneLocale(r.l);
      return;
    }
    // Autre fichier : navigation ; l'avertissement de modifications protège.
    const sync = window.scriptoriumSync;
    const modeMaitre = sync && typeof sync.modeMaitre === "function" && sync.modeMaitre();
    const surMaitre = !partie;
    if (sync && typeof sync.sauverEtat === "function") sync.sauverEtat();
    const adresse = new URL("/doc", window.location.origin);
    if (nom) adresse.searchParams.set("nom", nom);
    if (/\.gabc$/.test(r.f)) {
      if (partie) adresse.searchParams.set("partie", partie);
      adresse.searchParams.set("fichier", r.f);
    } else {
      const maitre = (document.getElementById("etat") && document.getElementById("etat").dataset.maitre) || "";
      if (!(maitre && r.f === maitre)) {
        adresse.searchParams.set("partie", r.f);
      }
    }
    if ((modeMaitre || surMaitre) && adresse.searchParams.get("partie")) {
      adresse.searchParams.set("apercu", "maitre");
    }
    adresse.hash = "#ligne-" + String(r.l);
    window.location.href = adresse.pathname + adresse.search + adresse.hash;
  });

  const boutonGrego = document.getElementById("recuperer-gregobase");
  const champGrego = document.getElementById("id-gregobase");
  if (boutonGrego && champGrego) {
    const messageDoc = () => document.getElementById("message-document");
    const majLienGrego = (id) => {
      if (!id) return;
      let lien = document.getElementById("corriger-gregobase");
      const href = "https://gregobase.net/chant/" + id + "/edit";
      if (!lien) {
        lien = document.createElement("a");
        lien.id = "corriger-gregobase";
        lien.target = "_blank";
        lien.rel = "noopener noreferrer";
        lien.title =
          "Copie la partition et ouvre sa page de modification sur GregoBase. La connexion se fait sur le site.";
        lien.textContent = "Corriger sur GregoBase";
        const bloc = document.getElementById("bloc-gregobase");
        if (bloc) {
          bloc.appendChild(document.createTextNode(" "));
          bloc.appendChild(lien);
        }
      }
      lien.href = href;
    };
    const recupererGrego = async () => {
      const id = (champGrego.value || "").trim();
      const msg = messageDoc();
      if (!id) {
        if (msg) msg.textContent = "Indiquez l’identifiant GregoBase (le nombre de l’adresse).";
        return;
      }
      boutonGrego.disabled = true;
      champGrego.disabled = true;
      if (msg) msg.textContent = "Récupération depuis GregoBase…";
      try {
        const params = new URLSearchParams();
        params.set("nom", nom);
        if (partie) params.set("partie", partie);
        params.set("fichier", fichier);
        params.set("id", id);
        const reponse = await fetch("/gregobase/recuperer", {
          method: "POST",
          headers: {
            "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
            "X-Scriptorium": "1",
          },
          body: params.toString(),
        });
        const texte = await reponse.text();
        let data = null;
        try { data = JSON.parse(texte); } catch (_e) {}
        if (!reponse.ok) {
          let message = "Impossible de récupérer le chant.";
          if (data && data.message) message = data.message;
          else if (!data) {
            const doc = new DOMParser().parseFromString(texte, "text/html");
            const err = doc.querySelector(".erreur");
            if (err && err.textContent.trim()) message = err.textContent.trim();
          }
          if (msg) msg.textContent = message;
          return;
        }
        const nouveau = data && typeof data.texte === "string" ? data.texte : "";
        const idRecu = data && data.id ? data.id : id;
        vue.dispatch({
          changes: { from: 0, to: vue.state.doc.length, insert: nouveau },
          scrollIntoView: true,
          userEvent: "input",
        });
        champGrego.value = String(idRecu);
        majLienGrego(idRecu);
        if (msg) msg.textContent = "Chant " + idRecu + " récupéré : relisez, puis enregistrez (Ctrl+Z pour annuler).";
      } catch (_e) {
        if (msg) msg.textContent = "Impossible de récupérer le chant.";
      } finally {
        boutonGrego.disabled = false;
        champGrego.disabled = false;
      }
    };
    boutonGrego.addEventListener("click", recupererGrego);
    champGrego.addEventListener("keydown", (e) => {
      if (e.key === "Enter") {
        e.preventDefault();
        recupererGrego();
      }
    });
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
