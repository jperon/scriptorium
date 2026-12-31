// Panneau « Plan » de la page d'un document : arbre repliable des niveaux,
// filtre, pièces d'un jour, état d'aperçu, et séparateur redimensionnable
// commun aux panneaux (saisie, plan).
import { ICONES, habiller } from "./icones.js";
import { LARGEUR_PLAN, borneLargeur, largeurMemorisee } from "./calcul.js";
import { correspond } from "./recherche.js";

const TITRES_ETAT = {
  "a-jour": "Aperçu à jour",
  "en-retard": "Aperçu en retard",
  absent: "Jamais gravé",
};
const SYMBOLES_ETAT = { "a-jour": "●", "en-retard": "◐", absent: "○" };
const CLE_VISIBLE = "scriptorium.plan-visible";
const CLE_LARGEUR = "scriptorium.largeur-plan";

// Séparateur vertical entre deux panneaux : largeur en pourcentage de la zone
// (.panneaux), mémorisée par clé, réglable à la souris et au clavier.
export function initialiserSeparateur({
  separateur,
  zone,
  cible,
  panneau,
  variable,
  cle,
  bornes,
  texteValeur,
  pas = 2,
}) {
  if (!separateur || !zone || !cible || !panneau) return null;
  const lire = () => {
    try {
      return largeurMemorisee(localStorage.getItem(cle), bornes);
    } catch (_ignorer) {
      return bornes.defaut;
    }
  };
  const enregistrer = (valeur) => {
    try {
      localStorage.setItem(cle, String(Math.round(valeur)));
    } catch (_ignorer) {
      // Stockage local indisponible.
    }
  };
  let largeur = lire();
  const appliquer = (valeur) => {
    largeur = borneLargeur(valeur, bornes);
    cible.style.setProperty(variable, largeur + "%");
    separateur.setAttribute("aria-valuemin", String(bornes.min));
    separateur.setAttribute("aria-valuemax", String(bornes.max));
    separateur.setAttribute("aria-valuenow", String(Math.round(largeur)));
    if (texteValeur) {
      separateur.setAttribute("aria-valuetext", texteValeur(Math.round(largeur)));
    }
  };
  appliquer(largeur);

  let glissement = null;
  const finGlissement = (evenement) => {
    if (glissement === null) return;
    if (evenement && evenement.pointerId !== glissement) return;
    glissement = null;
    separateur.classList.remove("actif");
    cible.classList.remove("glisse");
    if (evenement && separateur.releasePointerCapture) {
      try {
        separateur.releasePointerCapture(evenement.pointerId);
      } catch (_ignorer) {
        // Capture déjà relâchée.
      }
    }
    enregistrer(largeur);
  };
  separateur.addEventListener("pointerdown", (evenement) => {
    if (evenement.button !== undefined && evenement.button !== 0) return;
    glissement = evenement.pointerId;
    try {
      if (separateur.setPointerCapture) {
        separateur.setPointerCapture(evenement.pointerId);
      }
    } catch (_ignorer) {
      // Sans capture, pointermove sur le séparateur suffit souvent.
    }
    separateur.classList.add("actif");
    cible.classList.add("glisse");
    evenement.preventDefault();
  });
  separateur.addEventListener("pointermove", (evenement) => {
    if (glissement === null || evenement.pointerId !== glissement) return;
    const rectZone = zone.getBoundingClientRect();
    if (!rectZone.width) return;
    const rectPanneau = panneau.getBoundingClientRect();
    const pourcentage =
      ((evenement.clientX - rectPanneau.left) / rectZone.width) * 100;
    appliquer(pourcentage);
  });
  separateur.addEventListener("pointerup", finGlissement);
  separateur.addEventListener("pointercancel", finGlissement);
  separateur.addEventListener("dblclick", () => {
    appliquer(bornes.defaut);
    enregistrer(largeur);
  });
  separateur.addEventListener("keydown", (evenement) => {
    let delta = 0;
    if (evenement.key === "ArrowLeft") delta = -pas;
    else if (evenement.key === "ArrowRight") delta = pas;
    else if (evenement.key === "Home") {
      appliquer(bornes.min);
      enregistrer(largeur);
      evenement.preventDefault();
      return;
    } else if (evenement.key === "End") {
      appliquer(bornes.max);
      enregistrer(largeur);
      evenement.preventDefault();
      return;
    }
    if (delta) {
      appliquer(largeur + delta);
      enregistrer(largeur);
      evenement.preventDefault();
    }
  });
}

// Remplace les commentaires SILE (ligne et bloc) par des espaces de même
// longueur : les indices du texte restent ceux du source.
export function masquerCommentaires(texte) {
  const sortie = texte.split("");
  let enBloc = false;
  let i = 0;
  while (i < texte.length) {
    if (enBloc) {
      if (texte[i] === "%" && texte[i + 1] === "}") {
        sortie[i] = " ";
        sortie[i + 1] = " ";
        enBloc = false;
        i += 2;
      } else {
        if (texte[i] !== "\n") sortie[i] = " ";
        i += 1;
      }
    } else if (texte[i] === "%") {
      let n = 0;
      let j = i - 1;
      while (j >= 0 && texte[j] === "\\") {
        n += 1;
        j -= 1;
      }
      if (n % 2 === 1) {
        i += 1;
      } else if (texte[i + 1] === "{") {
        sortie[i] = " ";
        sortie[i + 1] = " ";
        enBloc = true;
        i += 2;
      } else {
        while (i < texte.length && texte[i] !== "\n") {
          sortie[i] = " ";
          i += 1;
        }
      }
    } else {
      i += 1;
    }
  }
  // Masque aussi les blocs bruts (raw), dont les commandes ne sont pas des liens.
  const brut = /\\begin[^{]*\{raw\}[\s\S]*?\\end\{raw\}/g;
  let m;
  while ((m = brut.exec(texte)) !== null) {
    for (let i = m.index; i < m.index + m[0].length; i++) {
      if (texte[i] !== "\n") sortie[i] = " ";
    }
  }
  return sortie.join("");
}

function fermerOptions(texte, debut) {
  let quote = null;
  for (let i = debut; i < texte.length; i++) {
    const c = texte[i];
    if (quote) {
      if (c === "\\") i += 1;
      else if (c === quote) quote = null;
    } else if (c === '"' || c === "'") {
      quote = c;
    } else if (c === "]") {
      return i;
    }
  }
  return -1;
}

function extraireSrc(options, base) {
  let i = 0;
  while (i < options.length) {
    while (i < options.length && /[\s,;]/.test(options[i])) i += 1;
    const debutCle = i;
    while (i < options.length && /[A-Za-z0-9_-]/.test(options[i])) i += 1;
    const cle = options.slice(debutCle, i);
    while (i < options.length && /\s/.test(options[i])) i += 1;
    if (options[i] !== "=") {
      while (i < options.length && options[i] !== "," && options[i] !== ";") i += 1;
      continue;
    }
    i += 1;
    while (i < options.length && /\s/.test(options[i])) i += 1;
    let debutVal;
    let finVal;
    const q = options[i];
    if (q === '"' || q === "'") {
      i += 1;
      debutVal = i;
      while (i < options.length && options[i] !== q) {
        if (options[i] === "\\") i += 1;
        i += 1;
      }
      finVal = i;
      if (i < options.length && options[i] === q) i += 1;
    } else {
      debutVal = i;
      while (
        i < options.length &&
        options[i] !== "," &&
        options[i] !== ";" &&
        !/\s/.test(options[i])
      ) {
        i += 1;
      }
      finVal = i;
    }
    if (cle === "src" && debutVal !== undefined && finVal > debutVal) {
      return {
        debut: base + debutVal,
        fin: base + finVal,
        chemin: options.slice(debutVal, finVal),
      };
    }
    while (i < options.length && options[i] !== "," && options[i] !== ";") i += 1;
  }
  return null;
}

// Chemins des \include du source, avec leur position dans le texte.
export function cheminsInclude(texte) {
  const code = masquerCommentaires(texte || "");
  const resultats = [];
  let depart = 0;
  while (true) {
    const pos = code.indexOf("\\include", depart);
    if (pos < 0) break;
    const avant = pos > 0 ? code[pos - 1] : "";
    const apres = code[pos + 8] || "";
    if (avant === "\\" || /[A-Za-z]/.test(apres)) {
      depart = pos + 8;
      continue;
    }
    let i = pos + 8;
    while (i < code.length && /\s/.test(code[i])) i += 1;
    if (code[i] !== "[") {
      depart = pos + 8;
      continue;
    }
    const fin = fermerOptions(code, i + 1);
    if (fin < 0) break;
    const trouve = extraireSrc(code.slice(i + 1, fin), i + 1);
    if (trouve) resultats.push(trouve);
    depart = fin + 1;
  }
  return resultats;
}

// Table unique commande -> genre pour les citations de partition.
const GENRES_PARTITIONS = {
  cantus: "cantus",
  gabcfile: "cantus",
  lilypondfile: "lilypond",
  includely: "lilypond",
  musicfile: (source) => /\.ly$/.test(source) ? "lilypond" : null,
};

// Chemins des commandes de partition du source, avec leur position dans le texte.
export function cheminsPartitions(texte) {
  const code = masquerCommentaires(texte || "");
  const resultats = [];
  for (const [commande, genreOuFn] of Object.entries(GENRES_PARTITIONS)) {
    const aiguille = "\\" + commande;
    let depart = 0;
    while (true) {
      const pos = code.indexOf(aiguille, depart);
      if (pos < 0) break;
      const avant = pos > 0 ? code[pos - 1] : "";
      const apres = code[pos + aiguille.length] || "";
      if (avant === "\\" || /[A-Za-z]/.test(apres)) {
        depart = pos + aiguille.length;
        continue;
      }
      let i = pos + aiguille.length;
      while (i < code.length && /\s/.test(code[i])) i += 1;
      if (code[i] === "[") {
        const finOptions = fermerOptions(code, i + 1);
        if (finOptions < 0) break;
        i = finOptions + 1;
        while (i < code.length && /\s/.test(code[i])) i += 1;
      }
      if (code[i] !== "{") {
        depart = pos + aiguille.length;
        continue;
      }
      const fin = code.indexOf("}", i + 1);
      if (fin < 0) break;
      let debut = i + 1;
      let finVal = fin;
      while (debut < finVal && /\s/.test(code[debut])) debut += 1;
      while (finVal > debut && /\s/.test(code[finVal - 1])) finVal -= 1;
      if (finVal > debut) {
        const source = code.slice(debut, finVal);
        const genre = typeof genreOuFn === "function" ? genreOuFn(source) : genreOuFn;
        if (genre) {
          resultats.push({ debut, fin: finVal, chemin: source, genre });
        }
      }
      depart = fin + 1;
    }
  }
  return resultats.sort((a, b) => a.debut - b.debut);
}


function creerElement(nom, classe, texte) {
  const element = document.createElement(nom);
  if (classe) element.className = classe;
  if (texte !== undefined) element.textContent = texte;
  return element;
}

export function initialiserArbre(options = {}) {
  const panneau = document.getElementById("panneau-plan");
  const disposition = document.getElementById("disposition-document");
  if (!panneau || !disposition) return null;
  const nom = panneau.dataset.nom || "";
  const maitre = panneau.dataset.maitre || "";
  const partieCourante = panneau.dataset.partie || "";
  const fichierCourant = panneau.dataset.fichier || "";
  const champ = document.getElementById("plan-filtre");
  const arbreEl = document.getElementById("plan-arbre");
  const autresListe = document.getElementById("plan-autres-liste");
  const bouton = document.getElementById("bascule-plan");
  const separateur = document.getElementById("separateur-plan");
  const messagePlan = document.getElementById("plan-message");
  const editeurExterne = options.editeur || null;
  if (!arbreEl) return null;

  initialiserSeparateur({
    separateur,
    zone: disposition.querySelector(".panneaux"),
    cible: disposition,
    panneau,
    variable: "--largeur-plan",
    cle: CLE_LARGEUR,
    bornes: LARGEUR_PLAN,
    texteValeur: (n) => n + " % pour le plan",
  });

  let preferenceLarge = true;
  try {
    const memorise = localStorage.getItem(CLE_VISIBLE);
    if (memorise !== null) preferenceLarge = memorise !== "0";
  } catch (_ignorer) {
    // Stockage local indisponible : plan affiché sur écran large.
  }
  // Retour d'une répartition : le plan est visible.
  try {
    if (new URLSearchParams(window.location.search).has("reparti")) {
      preferenceLarge = true;
      localStorage.setItem(CLE_VISIBLE, "1");
    }
  } catch (_ignorer) {
    // Stockage local indisponible : la préférence lue ci-dessus tient lieu.
  }
  const requeteEtroit =
    window.matchMedia && window.matchMedia("(max-width: 59.99rem)");
  const etroit = () => Boolean(requeteEtroit && requeteEtroit.matches);
  const enregistrerPreference = (valeur) => {
    try {
      localStorage.setItem(CLE_VISIBLE, valeur ? "1" : "0");
    } catch (_ignorer) {
      // Position non mémorisable.
    }
  };
  let visible = false;
  const appliquerVisible = (valeur) => {
    visible = valeur;
    disposition.dataset.plan = valeur ? "visible" : "cache";
    if (bouton) bouton.setAttribute("aria-pressed", valeur ? "true" : "false");
  };
  const choisirVisible = (valeur) => {
    if (!etroit()) {
      preferenceLarge = valeur;
      enregistrerPreference(valeur);
    }
    appliquerVisible(valeur);
  };
  appliquerVisible(etroit() ? false : preferenceLarge);
  if (bouton) {
    bouton.addEventListener("click", () => choisirVisible(!visible));
  }
  const surSeuilLargeur = () => {
    appliquerVisible(etroit() ? false : preferenceLarge);
  };
  if (requeteEtroit) {
    if (requeteEtroit.addEventListener) {
      requeteEtroit.addEventListener("change", surSeuilLargeur);
    } else if (requeteEtroit.addListener) {
      requeteEtroit.addListener(surSeuilLargeur);
    }
  }
  panneau.addEventListener("click", (evenement) => {
    const lien =
      evenement.target && evenement.target.closest
        ? evenement.target.closest("a")
        : null;
    if (lien && etroit()) appliquerVisible(false);
  });
  document.addEventListener(
    "keydown",
    (evenement) => {
      if (evenement.key === "Escape" && visible && etroit()) {
        appliquerVisible(false);
      }
    },
    true,
  );

  let arbre = null;
  let autres = [];
  let ouverts = new Set();
  let fermesFiltre = new Set();
  let ouvertsJoints = new Set();
  let pieces = new Map();
  let focusDemande = false;
  let menuActif = null;
  let annulation = null;
  let piecesRelire = null;
  let envoiPlan = false;
  function creerDialoguePlan (classe) {
    let element = null;
    let declencheur = null;
    let surAnnulation = null;
    const fermer = (rendreFocus) => {
      if (element && element.open) element.close();
      if (rendreFocus && declencheur && declencheur.isConnected) {
        declencheur.focus();
      }
      declencheur = null;
      surAnnulation = null;
    };
    const ouvrir = (contenu, apres, annulation) => {
      if (!element) {
        element = document.createElement("dialog");
        element.className = classe;
        document.body.appendChild(element);
        element.addEventListener("cancel", (evenement) => {
          evenement.preventDefault();
          if (surAnnulation) {
            const rappel = surAnnulation;
            surAnnulation = null;
            rappel();
          } else {
            fermer(true);
          }
        });
      }
      surAnnulation = annulation || null;
      const actif = document.activeElement;
      const actionsActives =
        actif && actif.closest ? actif.closest(".plan-actions") : null;
      declencheur = actionsActives
        ? actionsActives.querySelector(".plan-menu-bouton")
        : actif && actif.isConnected
          ? actif
          : null;
      element.replaceChildren(...contenu);
      element.showModal();
      if (apres) apres();
    };
    return {
      ouvrir,
      fermer,
      get ouvert() {
        return Boolean(element && element.open);
      },
    };
  }

  const dialogueRetrait = creerDialoguePlan("plan-confirmation");
  const dialogueJour = creerDialoguePlan(
    "plan-confirmation plan-ajout-jour",
  );
  const dialogueChant = creerDialoguePlan(
    "plan-confirmation plan-ajout-chant",
  );
  let compteurMenu = 0;
  let focusPlan = null;

  const cleNoeud = (noeud) => noeud.partie || "";

  function afficherMessagePlan(texte, erreur, avecAnnuler = false) {
    if (!messagePlan) return;
    messagePlan.replaceChildren();
    messagePlan.classList.toggle("plan-message-erreur", Boolean(erreur));
    if (!texte) return;
    const contenu = document.createElement("span");
    contenu.textContent = texte;
    messagePlan.appendChild(contenu);
    if (avecAnnuler) {
      const bouton = document.createElement("button");
      bouton.type = "button";
      bouton.className = "discret plan-annuler";
      habiller(bouton, ICONES.annulerRetrait.icone, ICONES.annulerRetrait.libelle);
      bouton.addEventListener("click", () => {
        if (!annulation || envoiPlan) return;
        const { rel, genre, empreinte, source, focus } = annulation;
        envoyerOperation({
          operation: "annuler",
          genre,
          rel,
          empreinte,
          source,
          focus,
        });
      });
      messagePlan.appendChild(document.createTextNode(" "));
      messagePlan.appendChild(bouton);
    }
  }

  function editeurModifiePour(rel) {
    return Boolean(
      editeurExterne &&
        editeurExterne.fichier === rel &&
        typeof editeurExterne.estModifie === "function" &&
        editeurExterne.estModifie(),
    );
  }

  function appliquerTexteEditeur(rel, texte) {
    if (
      editeurExterne &&
      editeurExterne.fichier === rel &&
      typeof editeurExterne.remplacer === "function"
    ) {
      editeurExterne.remplacer(texte);
    }
  }

  // Répartition en parties du fichier ouvert : même garde que les autres
  // actions du plan (texte modifié dans l'éditeur), puis retour sur la
  // page du document avec le plan visible.
  const formulaireRepartir = document.getElementById("formulaire-repartir");
  if (formulaireRepartir) {
    formulaireRepartir.addEventListener("submit", async (evenement) => {
      evenement.preventDefault();
      if (envoiPlan) return;
      const rel = partieCourante || maitre;
      if (editeurModifiePour(rel)) {
        afficherMessagePlan(
          "Le texte de ce fichier est modifié dans l’éditeur : enregistrez-le d’abord.",
          true,
        );
        return;
      }
      const bouton = formulaireRepartir.querySelector('button[type="submit"]');
      if (bouton) bouton.disabled = true;
      envoiPlan = true;
      try {
        const params = new URLSearchParams(
          new FormData(formulaireRepartir),
        );
        const reponse = await fetch(formulaireRepartir.action, {
          method: "POST",
          headers: {
            "Content-Type": "application/x-www-form-urlencoded;charset=UTF-8",
            "X-Scriptorium": "1",
          },
          body: params.toString(),
          credentials: "same-origin",
        });
        if (!reponse.ok) {
          let message = "Action impossible (code " + reponse.status + ").";
          try {
            const texte = await reponse.text();
            const documentErreur = new DOMParser().parseFromString(
              texte,
              "text/html",
            );
            const erreur = documentErreur.querySelector(".erreur");
            if (erreur && erreur.textContent.trim()) {
              message = erreur.textContent.trim();
            }
          } catch (_ignorer) {
            // Garde le message avec le code HTTP.
          }
          throw new Error(message);
        }
        const resultat = await reponse.json();
        const nombre =
          resultat && resultat.parties !== undefined ? resultat.parties : "";
        window.location.href =
          adresseNiveau(partieCourante) + "&reparti=" + encodeURIComponent(nombre);
      } catch (erreur) {
        afficherMessagePlan(
          erreur && erreur.message ? erreur.message : String(erreur),
          true,
        );
        if (bouton) bouton.disabled = false;
      } finally {
        envoiPlan = false;
      }
    });
  }

  async function envoyerPlan(donnees) {
    const params = new URLSearchParams();
    for (const [cle, valeur] of Object.entries(donnees)) {
      if (valeur !== undefined && valeur !== null) {
        params.append(cle, String(valeur));
      }
    }
    const reponse = await fetch("/plan?nom=" + encodeURIComponent(nom), {
      method: "POST",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded;charset=UTF-8",
        "X-Scriptorium": "1",
      },
      body: params.toString(),
      credentials: "same-origin",
    });
    if (!reponse.ok) {
      let message = "Action impossible (code " + reponse.status + ").";
      try {
        const texte = await reponse.text();
        const documentErreur = new DOMParser().parseFromString(
          texte,
          "text/html",
        );
        const erreur = documentErreur.querySelector(".erreur");
        if (erreur && erreur.textContent.trim()) {
          message = erreur.textContent.trim();
        }
      } catch (_ignorer) {
        // Garde le message avec le code HTTP.
      }
      throw new Error(message);
    }
    return reponse.json();
  }

  async function envoyerOperation({
    operation,
    genre,
    ligne,
    rel,
    empreinte,
    source,
    titre,
    genre_chant,
    id,
    focus,
  }) {
    if (envoiPlan) return;
    if (editeurModifiePour(rel)) {
      afficherMessagePlan(
        "Le texte de ce fichier est modifié dans l’éditeur : enregistrez-le d’abord.",
        true,
      );
      return;
    }
    envoiPlan = true;
    try {
      const donnees = {
        operation,
        partie: rel === maitre ? "" : rel,
        empreinte,
      };
      if (operation === "annuler") {
        donnees.source = source;
      } else if (operation === "ajouter-jour") {
        donnees.genre = "include";
        if (ligne !== undefined && ligne !== null) {
          donnees.ligne = ligne;
        }
        donnees.titre = titre;
      } else if (operation === "ajouter-chant") {
        donnees.genre = "cantus";
        if (ligne !== undefined && ligne !== null) {
          donnees.ligne = ligne;
        }
        if (id !== undefined && id !== null) {
          donnees.id = id;
        } else {
          donnees.titre = titre;
          donnees.genre_chant = genre_chant;
        }
      } else {
        donnees.genre = genre;
        donnees.ligne = ligne;
      }
      const resultat = await envoyerPlan(donnees);
      if (resultat && typeof resultat.texte === "string") {
        appliquerTexteEditeur(rel, resultat.texte);
      }
      if (operation === "ajouter-jour") {
        if (resultat && resultat.partie) {
          window.location.href =
            adresseNiveau(resultat.partie) + "&ajouter-chant=1";
          return;
        }
        afficherMessagePlan(
          (resultat && resultat.message) || "Jour ajouté.",
          false,
          false,
        );
        await chargerArbre({ initial: false });
        return;
      }
      if (operation === "ajouter-chant") {
        if (resultat && resultat.ouvrir) {
          let url =
            "/doc?nom=" +
            encodeURIComponent(nom) +
            (rel === maitre ? "" : "&partie=" + encodeURI(rel));
          url += "&fichier=" + encodeURI(resultat.ouvrir);
          window.location.href = url;
          return;
        }
        annulation = null;
        afficherMessagePlan(
          (resultat && resultat.message) || "Chant ajouté.",
          false,
          false,
        );
        piecesRelire = rel;
        await chargerArbre({ initial: false });
        return;
      }
      if (operation === "retirer") {
        annulation = {
          rel,
          genre,
          empreinte: resultat.empreinte,
          source: resultat.avant,
          focus,
        };
        afficherMessagePlan(resultat.message, false, true);
      } else {
        annulation = null;
        afficherMessagePlan(resultat.message, false, false);
      }
      if (operation !== "retirer" && focus) {
        focusPlan = focus;
      }
      if (genre === "cantus") piecesRelire = rel;
      await chargerArbre({ initial: false });
      if (operation === "retirer" && messagePlan) {
        const boutonAnnuler = messagePlan.querySelector(".plan-annuler");
        if (boutonAnnuler) boutonAnnuler.focus();
      }
    } catch (erreur) {
      afficherMessagePlan(
        erreur && erreur.message ? erreur.message : String(erreur),
        true,
      );
    } finally {
      envoiPlan = false;
    }
  }

  function confirmerRetrait({
    titre,
    portee,
    genre,
    ligne,
    rel,
    empreinte,
    focus,
    lignes,
  }) {
    const texte = document.createElement("p");
    let phrase = "Retirer « " + titre + " » ";
    if (portee === "livre") {
      phrase += "du livre";
    } else if (lignes && lignes > 1) {
      phrase +=
        "du jour, avec les versets qui le suivent (" + lignes + " lignes)";
    } else {
      phrase += "du jour";
    }
    texte.textContent = phrase + " ?";
    const actions = document.createElement("div");
    actions.className = "plan-confirmation-actions";
    const boutonRetirer = document.createElement("button");
    boutonRetirer.type = "button";
    boutonRetirer.className = "danger";
    habiller(boutonRetirer, ICONES.retirer.icone, ICONES.retirer.libelle);
    const boutonAnnuler = document.createElement("button");
    boutonAnnuler.type = "button";
    habiller(boutonAnnuler, ICONES.annuler.icone, ICONES.annuler.libelle);
    boutonAnnuler.addEventListener("click", () => {
      dialogueRetrait.fermer(true);
    });
    boutonRetirer.addEventListener("click", () => {
      dialogueRetrait.fermer(false);
      envoyerOperation({
        operation: "retirer",
        genre,
        ligne,
        rel,
        empreinte,
        focus,
      });
    });
    actions.append(boutonRetirer, boutonAnnuler);
    dialogueRetrait.ouvrir([texte, actions], () => boutonAnnuler.focus());
  }

  function demanderTitreJour({ parentRel, empreinte, ligne, apresTitre, niveauTitre }) {
    const texte = document.createElement("p");
    if (apresTitre) {
      texte.textContent = "Ajouter un jour après « " + apresTitre + " »";
    } else if (niveauTitre) {
      texte.textContent =
        "Ajouter un jour à la fin de « " + niveauTitre + " »";
    } else {
      texte.textContent = "Ajouter un jour";
    }
    const etiquette = document.createElement("label");
    etiquette.setAttribute("for", "plan-titre-jour");
    etiquette.textContent = "Titre du jour";
    const champ = document.createElement("input");
    champ.type = "text";
    champ.id = "plan-titre-jour";
    champ.name = "titre";
    champ.autocomplete = "off";
    champ.required = true;
    const actions = document.createElement("div");
    actions.className = "plan-confirmation-actions";
    const boutonAjouter = document.createElement("button");
    boutonAjouter.type = "button";
    boutonAjouter.className = "principal";
    habiller(boutonAjouter, ICONES.ajouter.icone, ICONES.ajouter.libelle);
    const boutonAnnuler = document.createElement("button");
    boutonAnnuler.type = "button";
    habiller(boutonAnnuler, ICONES.annuler.icone, ICONES.annuler.libelle);
    boutonAnnuler.addEventListener("click", () => {
      dialogueJour.fermer(true);
    });
    boutonAjouter.addEventListener("click", () => {
      const titre = champ.value.trim();
      if (!titre) {
        champ.focus();
        return;
      }
      dialogueJour.fermer(false);
      envoyerOperation({
        operation: "ajouter-jour",
        genre: "include",
        ligne,
        rel: parentRel,
        empreinte,
        titre,
      });
    });
    champ.addEventListener("keydown", (evenement) => {
      if (evenement.key === "Enter") {
        evenement.preventDefault();
        boutonAjouter.click();
      }
    });
    actions.append(boutonAjouter, boutonAnnuler);
    dialogueJour.ouvrir([texte, etiquette, champ, actions], () => champ.focus());
  }

  function demanderAjoutChant({ parentRel, empreinte, ligne, apresTitre, jourTitre }) {
    let minuterieChant = null;
    let sequenceChant = 0;
    let resultats = [];
    let champRecherche = null;
    let zoneRecherche = null;
    let listeResultats = null;
    let etatRecherche = null;

    const fermerDialogueAjoutChant = (rendreFocus) => {
      if (minuterieChant) {
        clearTimeout(minuterieChant);
        minuterieChant = null;
      }
      sequenceChant += 1;
      dialogueChant.fermer(rendreFocus);
    };

    const ajouterChantCache = (chant) => {
      if (!chant || !chant.id) return;
      fermerDialogueAjoutChant(false);
      envoyerOperation({
        operation: "ajouter-chant",
        genre: "cantus",
        ligne,
        rel: parentRel,
        empreinte,
        id: chant.id,
      });
    };

    const afficherResultats = () => {
      if (!listeResultats) return;
      listeResultats.replaceChildren();
      resultats.forEach((chant, index) => {
        const item = document.createElement("li");
        item.className = "plan-resultat-chant";
        item.setAttribute("role", "option");
        item.setAttribute("aria-selected", "false");
        item.tabIndex = -1;
        item.dataset.index = String(index);
        const titre = document.createElement("span");
        titre.className = "plan-chant-titre";
        titre.textContent = chant.titre || "";
        const genre = document.createElement("span");
        genre.className = "plan-chant-genre";
        genre.textContent = chant.genre || "";
        item.append(titre, genre);
        item.addEventListener("click", () => ajouterChantCache(chant));
        listeResultats.appendChild(item);
      });
    };

    const choisirOption = (option) => {
      if (!option || !listeResultats) return;
      for (const autre of listeResultats.querySelectorAll('[role="option"]')) {
        autre.setAttribute("aria-selected", autre === option ? "true" : "false");
      }
      option.focus();
      if (option.scrollIntoView) option.scrollIntoView({ block: "nearest" });
    };

    const contexte = document.createElement("p");
    if (apresTitre) {
      contexte.textContent = "Ajouter un chant après « " + apresTitre + " »";
    } else if (jourTitre) {
      contexte.textContent =
        "Ajouter un chant à la fin de « " + jourTitre + " »";
    } else {
      contexte.textContent = "Ajouter un chant";
    }

    const saisie = document.createElement("fieldset");
    saisie.className = "plan-saisie-chant";
    const legende = document.createElement("legend");
    legende.textContent = "Un chant à saisir";
    const etiquetteTitre = document.createElement("label");
    etiquetteTitre.setAttribute("for", "plan-chant-titre");
    etiquetteTitre.textContent = "Titre";
    const champTitre = document.createElement("input");
    champTitre.type = "text";
    champTitre.id = "plan-chant-titre";
    champTitre.autocomplete = "off";
    const etiquetteGenre = document.createElement("label");
    etiquetteGenre.setAttribute("for", "plan-chant-genre");
    etiquetteGenre.textContent = "Genre";
    const champGenre = document.createElement("input");
    champGenre.type = "text";
    champGenre.id = "plan-chant-genre";
    champGenre.autocomplete = "off";
    champGenre.setAttribute("list", "plan-genres-chant");
    const listeGenres = document.createElement("datalist");
    listeGenres.id = "plan-genres-chant";
    for (const genre of [
      "Introitus",
      "Cantus",
      "Alleluia",
      "Tractus",
      "Sequentia",
      "Offertorium",
      "Communio",
      "Antiphona",
      "Hymnus",
    ]) {
      const option = document.createElement("option");
      option.value = genre;
      listeGenres.appendChild(option);
    }
    const boutonCreer = document.createElement("button");
    boutonCreer.type = "button";
    boutonCreer.className = "plan-creer-chant";
    habiller(boutonCreer, ICONES.creerOuvrir.icone, ICONES.creerOuvrir.libelle);
    const creerChant = () => {
      const titre = champTitre.value.trim();
      const genre = champGenre.value.trim();
      if (!titre) {
        champTitre.focus();
        return;
      }
      if (!genre) {
        champGenre.focus();
        return;
      }
      fermerDialogueAjoutChant(false);
      envoyerOperation({
        operation: "ajouter-chant",
        genre: "cantus",
        ligne,
        rel: parentRel,
        empreinte,
        titre,
        genre_chant: genre,
      });
    };
    boutonCreer.addEventListener("click", creerChant);
    champTitre.addEventListener("keydown", (evenement) => {
      if (evenement.key === "Enter") {
        evenement.preventDefault();
        creerChant();
      }
    });
    champGenre.addEventListener("keydown", (evenement) => {
      if (evenement.key === "Enter") {
        evenement.preventDefault();
        creerChant();
      }
    });
    saisie.append(
      legende,
      etiquetteTitre,
      champTitre,
      etiquetteGenre,
      champGenre,
      listeGenres,
      boutonCreer,
    );

    zoneRecherche = document.createElement("div");
    zoneRecherche.className = "plan-recherche-chant";
    zoneRecherche.id = "plan-recherche-zone";
    const etiquetteRecherche = document.createElement("label");
    etiquetteRecherche.setAttribute("for", "plan-recherche-chant");
    etiquetteRecherche.textContent = "Chercher un chant";
    champRecherche = document.createElement("input");
    champRecherche.type = "search";
    champRecherche.id = "plan-recherche-chant";
    champRecherche.autocomplete = "off";
    champRecherche.spellcheck = false;
    etatRecherche = document.createElement("p");
    etatRecherche.className = "note plan-recherche-etat";
    etatRecherche.setAttribute("role", "status");
    etatRecherche.setAttribute("aria-live", "polite");
    listeResultats = document.createElement("ul");
    listeResultats.className = "plan-resultats-chants";
    listeResultats.id = "plan-resultats-chants";
    listeResultats.setAttribute("role", "listbox");
    listeResultats.setAttribute("aria-label", "Chants du cache");
    zoneRecherche.append(
      etiquetteRecherche,
      champRecherche,
      etatRecherche,
      listeResultats,
    );

    const lancerRecherche = () => {
      const requete = champRecherche.value.trim();
      const sequence = ++sequenceChant;
      if (!requete) {
        resultats = [];
        afficherResultats();
        etatRecherche.textContent = "";
        return;
      }
      etatRecherche.textContent = "Recherche…";
      const url =
        "/chants?nom=" +
        encodeURIComponent(nom) +
        "&requete=" +
        encodeURIComponent(requete);
      fetch(url, {
        headers: { Accept: "application/json" },
        credentials: "same-origin",
      })
        .then((reponse) => {
          if (!reponse.ok) throw new Error("HTTP " + reponse.status);
          return reponse.json();
        })
        .then((donnees) => {
          if (sequence !== sequenceChant || !dialogueChant.ouvert) return;
          if (donnees && donnees.disponibles === false) {
            zoneRecherche.hidden = true;
            resultats = [];
            afficherResultats();
            etatRecherche.textContent = "";
            champTitre.focus();
            return;
          }
          resultats = Array.isArray(donnees && donnees.chants)
            ? donnees.chants
            : [];
          afficherResultats();
          etatRecherche.textContent = resultats.length
            ? ""
            : "Aucun chant trouvé.";
        })
        .catch(() => {
          if (sequence === sequenceChant) {
            etatRecherche.textContent = "Recherche impossible : réessayez.";
          }
        });
    };
    champRecherche.addEventListener("input", () => {
      if (minuterieChant) clearTimeout(minuterieChant);
      minuterieChant = setTimeout(() => {
        minuterieChant = null;
        lancerRecherche();
      }, 200);
    });
    champRecherche.addEventListener("keydown", (evenement) => {
      if (evenement.key === "ArrowDown") {
        evenement.preventDefault();
        const premier = listeResultats.querySelector('[role="option"]');
        if (premier) choisirOption(premier);
      } else if (evenement.key === "Enter") {
        evenement.preventDefault();
        const premier = listeResultats.querySelector('[role="option"]');
        if (premier) premier.click();
      }
    });
    listeResultats.addEventListener("keydown", (evenement) => {
      const options = Array.from(
        listeResultats.querySelectorAll('[role="option"]'),
      );
      if (!options.length) return;
      const index = options.indexOf(document.activeElement);
      if (evenement.key === "ArrowDown") {
        evenement.preventDefault();
        choisirOption(options[(index + 1) % options.length]);
      } else if (evenement.key === "ArrowUp") {
        evenement.preventDefault();
        choisirOption(options[(index - 1 + options.length) % options.length]);
      } else if (evenement.key === "Home") {
        evenement.preventDefault();
        choisirOption(options[0]);
      } else if (evenement.key === "End") {
        evenement.preventDefault();
        choisirOption(options[options.length - 1]);
      } else if (evenement.key === "Enter") {
        evenement.preventDefault();
        if (index >= 0) options[index].click();
      } else if (evenement.key === "Escape") {
        evenement.preventDefault();
        evenement.stopPropagation();
        fermerDialogueAjoutChant(true);
      }
    });

    const actions = document.createElement("div");
    actions.className = "plan-confirmation-actions";
    const boutonFermer = document.createElement("button");
    boutonFermer.type = "button";
    habiller(boutonFermer, ICONES.annuler.icone, ICONES.annuler.libelle);
    boutonFermer.addEventListener("click", () => fermerDialogueAjoutChant(true));

    actions.append(boutonFermer);
    dialogueChant.ouvrir(
      [contexte, zoneRecherche, saisie, actions],
      () => champRecherche.focus(),
      () => fermerDialogueAjoutChant(true),
    );

    // Vérifie la présence des données du modèle : sans cache, seule la
    // saisie est proposée.
    fetch("/chants?nom=" + encodeURIComponent(nom) + "&requete=", {
      headers: { Accept: "application/json" },
      credentials: "same-origin",
    })
      .then((reponse) => (reponse.ok ? reponse.json() : null))
      .then((donnees) => {
        if (!dialogueChant.ouvert) return;
        if (donnees && donnees.disponibles === false) {
          zoneRecherche.hidden = true;
          champTitre.focus();
        }
      })
      .catch(() => {
        // Le champ de recherche reste disponible.
      });
  }

  function creerMenu(titre, actions) {
    const enveloppe = creerElement("span", "plan-actions");
    const bouton = creerElement("button", "plan-menu-bouton", "⋯");
    bouton.type = "button";
    bouton.title = "Actions pour « " + titre + " »";
    bouton.setAttribute("aria-label", "Actions pour « " + titre + " »");
    bouton.setAttribute("aria-haspopup", "menu");
    bouton.setAttribute("aria-expanded", "false");
    const menu = creerElement("div", "plan-menu");
    compteurMenu += 1;
    menu.id = "plan-menu-" + compteurMenu;
    menu.setAttribute("role", "menu");
    menu.setAttribute("aria-label", "Actions pour « " + titre + " »");
    bouton.setAttribute("aria-controls", menu.id);
    menu.hidden = true;
    const items = [];
    const fermer = (rendreFocus) => {
      if (menu.hidden) return;
      menu.hidden = true;
      bouton.setAttribute("aria-expanded", "false");
      if (menuActif && menuActif.menu === menu) menuActif = null;
      if (rendreFocus) bouton.focus();
    };
    const ouvrir = (versDernier) => {
      if (menuActif && menuActif.menu !== menu) menuActif.fermer(false);
      if (envoiPlan) return;
      menu.hidden = false;
      menu.classList.remove("plan-menu-haut");
      menu.style.transform = "";
      menu.style.maxWidth = "";
      bouton.setAttribute("aria-expanded", "true");
      menuActif = { menu, fermer };
      const zone = panneau.getBoundingClientRect();
      const rectBouton = bouton.getBoundingClientRect();
      if (zone.width > 0) {
        menu.style.maxWidth = Math.max(80, Math.floor(zone.width - 8)) + "px";
      }
      const rectMenu = menu.getBoundingClientRect();
      const placeBas = zone.bottom - rectBouton.bottom;
      const placeHaut = rectBouton.top - zone.top;
      if (placeBas < rectMenu.height + 4 && placeHaut > placeBas) {
        menu.classList.add("plan-menu-haut");
      }
      const rectPlace = menu.getBoundingClientRect();
      let decalage = 0;
      if (zone.width > 0) {
        if (rectPlace.right > zone.right - 4) {
          decalage = zone.right - 4 - rectPlace.right;
        }
        if (rectPlace.left + decalage < zone.left + 4) {
          decalage = zone.left + 4 - rectPlace.left;
        }
      }
      if (decalage) {
        menu.style.transform = "translateX(" + Math.round(decalage) + "px)";
      }
      const actifs = items.filter((item) => !item.disabled);
      const cible = versDernier ? actifs[actifs.length - 1] : actifs[0];
      if (cible) cible.focus();
    };
    for (const action of actions) {
      const item = creerElement("button", "plan-menu-item", action.libelle);
      item.type = "button";
      item.title = action.libelle;
      item.setAttribute("aria-label", action.libelle);
      item.setAttribute("role", "menuitem");
      item.tabIndex = -1;
      if (action.desactive) item.disabled = true;
      item.addEventListener("click", () => {
        fermer(true);
        action.executer();
      });
      items.push(item);
      menu.appendChild(item);
    }
    menu.addEventListener("keydown", (evenement) => {
      const actifs = items.filter((item) => !item.disabled);
      if (!actifs.length) return;
      const index = actifs.indexOf(document.activeElement);
      if (evenement.key === "ArrowDown") {
        evenement.preventDefault();
        actifs[(index + 1) % actifs.length].focus();
      } else if (evenement.key === "ArrowUp") {
        evenement.preventDefault();
        actifs[(index - 1 + actifs.length) % actifs.length].focus();
      } else if (evenement.key === "Home") {
        evenement.preventDefault();
        actifs[0].focus();
      } else if (evenement.key === "End") {
        evenement.preventDefault();
        actifs[actifs.length - 1].focus();
      } else if (evenement.key === "Escape") {
        evenement.preventDefault();
        evenement.stopPropagation();
        fermer(true);
      } else if (evenement.key === "Tab") {
        fermer(false);
      }
    });
    bouton.addEventListener("click", (evenement) => {
      evenement.preventDefault();
      evenement.stopPropagation();
      if (envoiPlan) return;
      if (menu.hidden) ouvrir(false);
      else fermer(false);
    });
    bouton.addEventListener("keydown", (evenement) => {
      if (evenement.key === "ArrowDown") {
        evenement.preventDefault();
        evenement.stopPropagation();
        ouvrir(false);
      } else if (evenement.key === "ArrowUp") {
        evenement.preventDefault();
        evenement.stopPropagation();
        ouvrir(true);
      } else if (evenement.key === "Escape" && !menu.hidden) {
        evenement.preventDefault();
        fermer(true);
      }
    });
    enveloppe.append(bouton, menu);
    return enveloppe;
  }

  function trouverChemin(noeud, cible, chemin = []) {
    if (!noeud) return null;
    const ici = chemin.concat([noeud]);
    if (cleNoeud(noeud) === cible) return ici;
    for (const enfant of noeud.enfants || []) {
      const trouve = trouverChemin(enfant, cible, ici);
      if (trouve) return trouve;
    }
    return null;
  }

  function filtreContient(noeud, requete) {
    if (!requete) return true;
    if (correspond(noeud.titre || "", requete)) return true;
    return (noeud.enfants || []).some((enfant) =>
      filtreContient(enfant, requete),
    );
  }

  function modeApercuMaitre() {
    const a = document.getElementById("apercu");
    if (!a) return false;
    // depuis une partie déjà en mode maître, ou depuis le document entier
    if (a.dataset.apercuMode === "maitre" && a.dataset.partie) return true;
    if (!a.dataset.partie) return true; // document entier
    return false;
  }

  function adresseNiveau(partie) {
    let url = "/doc?nom=" + encodeURIComponent(nom);
    if (partie) url += "&partie=" + encodeURI(partie);
    if (partie && modeApercuMaitre()) url += "&apercu=maitre";
    return url;
  }

  function titrePiece(piece) {
    if (piece.type === "ly") return piece.titre || piece.source || "Partition";
    if (piece.genre && piece.titre) return piece.genre + " : " + piece.titre;
    if (piece.titre) return piece.titre;
    if (piece.genre) return piece.genre;
    return piece.id || "Chant";
  }

  function demanderPieces(noeud) {
    if (!noeud || !noeud.partie) return;
    const cle = cleNoeud(noeud);
    let etat = pieces.get(cle);
    if (etat && (etat.charge || etat.chargement)) return;
    etat = etat || { charge: false, chargement: false, liste: [], erreur: false };
    etat.chargement = true;
    etat.erreur = false;
    pieces.set(cle, etat);
    const url =
      "/arbre?nom=" +
      encodeURIComponent(nom) +
      "&partie=" +
      encodeURIComponent(noeud.partie);
    fetch(url, {
      headers: { Accept: "application/json" },
      credentials: "same-origin",
    })
      .then((reponse) => {
        if (!reponse.ok) throw new Error("HTTP " + reponse.status);
        return reponse.json();
      })
      .then((liste) => {
        etat.liste = Array.isArray(liste) ? liste : [];
        etat.charge = true;
        etat.chargement = false;
        render();
      })
      .catch(() => {
        etat.chargement = false;
        etat.erreur = true;
        render();
      });
  }

  function basculer(noeud, etaitOuvert) {
    const cle = cleNoeud(noeud);
    const requete = (champ ? champ.value : "").trim();
    const aEnfants = (noeud.enfants || []).length > 0;
    if (etaitOuvert) {
      if (requete && aEnfants) {
        fermesFiltre.add(cle);
      } else {
        ouverts.delete(cle);
      }
    } else if (requete && aEnfants) {
      fermesFiltre.delete(cle);
    } else {
      ouverts.add(cle);
      demanderPieces(noeud);
    }
    focusDemande = true;
    render();
  }

  function render() {
    const actif =
      document.activeElement &&
      document.activeElement.closest &&
      document.activeElement.closest('#plan-arbre [role="treeitem"]');
    const cleFocus = actif ? actif.dataset.cle : null;
    menuActif = null;
    arbreEl.replaceChildren();
    if (!arbre) return;
    const requete = (champ ? champ.value : "").trim();
    const ul = creerElement("ul", "plan-niveau");
    ul.setAttribute("role", "group");
    arbreEl.appendChild(ul);
    const courant = partieCourante;

    const rendreNoeud = (noeud, parent, niveau, tout, parentNode) => {
      if (requete && !tout && !filtreContient(noeud, requete)) return;
      const cle = cleNoeud(noeud);
      const estCourant = cle === courant;
      const correspondIci =
        Boolean(requete) && correspond(noeud.titre || "", requete);
      const montrerTout = Boolean(tout || correspondIci);
      const tousEnfants = noeud.enfants || [];
      const enfants =
        requete && !montrerTout
          ? tousEnfants.filter((enfant) => filtreContient(enfant, requete))
          : tousEnfants;
      const ouvertReel = ouverts.has(cle);
      let ouvert = ouvertReel;
      if (requete) {
        if (tousEnfants.length === 0) {
          // Un jour sans niveau enfant ne s'ouvre que sur un clic (ses pièces
          // ne sont jamais chargées par le filtre).
          ouvert = ouvertReel;
        } else if (montrerTout || enfants.length > 0) {
          ouvert = !fermesFiltre.has(cle);
        } else {
          ouvert = false;
        }
      }
      const etatPiecesRacine = !noeud.partie ? pieces.get("") : null;
      const aPiecesRacine =
        Boolean(etatPiecesRacine) &&
        Array.isArray(etatPiecesRacine.liste) &&
        etatPiecesRacine.liste.length > 0;
      const depliable =
        !noeud.manquant &&
        (tousEnfants.length > 0 || Boolean(noeud.partie) || aPiecesRacine);

      const li = creerElement("li");
      li.setAttribute("role", "treeitem");
      li.dataset.cle = cle;
      li.tabIndex = -1;
      li.setAttribute("aria-level", String(niveau));
      if (depliable) li.setAttribute("aria-expanded", ouvert ? "true" : "false");
      const chantOuvert =
        estCourant && Boolean(fichierCourant) && Boolean(noeud.partie);
      const courantSurPiece = chantOuvert && ouvert;
      if (estCourant && !courantSurPiece) {
        li.setAttribute("aria-current", "page");
      } else if (courantSurPiece) {
        li.classList.add("plan-niveau-courant");
      }
      li._noeud = noeud;

      const ligne = creerElement("div", "plan-ligne");
      if (depliable) {
        const bascule = creerElement(
          "button",
          "plan-bascule",
          ouvert ? "▾" : "▸",
        );
        bascule.type = "button";
        bascule.tabIndex = -1;
        bascule.title = ouvert ? "Replier" : "Déplier";
        bascule.setAttribute("aria-label", bascule.title);
        bascule.setAttribute("aria-hidden", "true");
        bascule.addEventListener("click", (evenement) => {
          evenement.preventDefault();
          evenement.stopPropagation();
          basculer(noeud, ouvert);
        });
        ligne.appendChild(bascule);
      } else {
        const espace = creerElement("span", "plan-bascule", "");
        espace.setAttribute("aria-hidden", "true");
        ligne.appendChild(espace);
      }

      const titre = noeud.titre || noeud.partie || "";
      if (noeud.manquant) {
        const span = creerElement("span", "plan-titre", titre);
        span.setAttribute("aria-disabled", "true");
        span.title = titre + " — " + noeud.partie + " (fichier introuvable)";
        ligne.appendChild(span);
      } else {
        const lien = document.createElement("a");
        lien.className = "plan-titre";
        lien.href = adresseNiveau(noeud.partie);
        lien.textContent = titre;
        const chemin = noeud.partie || maitre;
        lien.title = chemin ? titre + " — " + chemin : titre;
        ligne.appendChild(lien);
      }

      const statut = noeud.manquant ? "absent" : noeud.apercu || "absent";
      const marque = creerElement("span", "plan-marque", SYMBOLES_ETAT[statut] || "○");
      marque.dataset.etat = statut;
      marque.setAttribute("role", "img");
      const libelle = noeud.manquant
        ? "Fichier introuvable"
        : TITRES_ETAT[statut] || TITRES_ETAT.absent;
      marque.title = libelle;
      marque.setAttribute("aria-label", libelle);
      ligne.appendChild(marque);
      if (noeud.partie) {
        const parentRel = parentNode ? parentNode.partie || maitre : maitre;
        const empreinteParent = parentNode ? parentNode.empreinte : arbre.empreinte;
        const freres = (parentNode && parentNode.enfants) || [];
        const rang = freres.indexOf(noeud);
        const titreMenu = noeud.titre || noeud.partie || "";
        const actionsNiveau = [
          {
            libelle: "Monter",
            desactive: rang <= 0,
            executer: () =>
              envoyerOperation({
                operation: "monter",
                genre: "include",
                ligne: noeud.ligne,
                rel: parentRel,
                empreinte: empreinteParent,
                focus: {
                  genre: "include",
                  rel: parentRel,
                  rang: rang - 1,
                },
              }),
          },
          {
            libelle: "Descendre",
            desactive: rang < 0 || rang >= freres.length - 1,
            executer: () =>
              envoyerOperation({
                operation: "descendre",
                genre: "include",
                ligne: noeud.ligne,
                rel: parentRel,
                empreinte: empreinteParent,
                focus: {
                  genre: "include",
                  rel: parentRel,
                  rang: rang + 1,
                },
              }),
          },
        ];
        const estJour = noeud.jour === true;
        const contientJours = (noeud.enfants || []).some(
          (enfant) => enfant.jour === true,
        );
        if (estJour) {
          actionsNiveau.push({
            libelle: "Ajouter un jour après…",
            executer: () =>
              demanderTitreJour({
                parentRel,
                empreinte: empreinteParent,
                ligne: noeud.ligne,
                apresTitre: titreMenu,
              }),
          });
        } else if (contientJours) {
          actionsNiveau.push({
            libelle: "Ajouter un jour…",
            executer: () =>
              demanderTitreJour({
                parentRel: noeud.partie,
                empreinte: noeud.empreinte,
                ligne: null,
                niveauTitre: titreMenu,
              }),
          });
        }
        if (estJour) {
          actionsNiveau.push({
            libelle: "Ajouter un chant…",
            executer: () =>
              demanderAjoutChant({
                parentRel: noeud.partie,
                empreinte: noeud.empreinte,
                ligne: null,
                jourTitre: titreMenu,
              }),
          });
        }
        actionsNiveau.push({
          libelle: "Retirer du livre…",
          executer: () =>
            confirmerRetrait({
              titre: titreMenu,
              portee: "livre",
              genre: "include",
              ligne: noeud.ligne,
              rel: parentRel,
              empreinte: empreinteParent,
              focus: { genre: "include", rel: parentRel, rang },
            }),
        });
        ligne.appendChild(creerMenu(titreMenu, actionsNiveau));
      }
      li.appendChild(ligne);

      if (depliable && ouvert) {
        if (enfants.length > 0) {
          const sous = creerElement("ul", "plan-niveau");
          sous.setAttribute("role", "group");
          li.appendChild(sous);
          for (const enfant of enfants) {
            rendreNoeud(enfant, sous, niveau + 1, montrerTout, noeud);
          }
        }
        if ((noeud.partie || aPiecesRacine) && ouvert) {
          const etatPieces = pieces.get(cle);
          if (etatPieces) {
            const relNoeud = noeud.partie || maitre;
            const ulPieces = creerElement("ul", "plan-niveau plan-pieces");
            ulPieces.setAttribute("role", "group");
            let contenu = false;
            if (etatPieces.chargement && etatPieces.liste.length === 0) {
              const attente = creerElement("li", "plan-chargement", "Chargement…");
              attente.setAttribute("role", "none");
              ulPieces.appendChild(attente);
              contenu = true;
            } else if (etatPieces.erreur) {
              const erreur = creerElement(
                "li",
                "plan-chargement",
                "Chargement impossible.",
              );
              erreur.setAttribute("role", "none");
              ulPieces.appendChild(erreur);
              contenu = true;
            } else {
              etatPieces.liste.forEach((piece, rang) => {
                const source = piece.source || "";
                const pieceLi = creerElement("li", "plan-piece");
                pieceLi.setAttribute("role", "treeitem");
                pieceLi.tabIndex = -1;
                pieceLi.setAttribute("aria-level", String(niveau + 1));
                pieceLi.dataset.cle = "piece:" + cle + ":" + rang;
                pieceLi._partie = relNoeud;
                pieceLi._rang = rang;
                if (source && source === fichierCourant) {
                  pieceLi.setAttribute("aria-current", "page");
                }
                const pieceLigne = creerElement("div", "plan-ligne");
                const espace = creerElement("span", "plan-bascule", "");
                espace.setAttribute("aria-hidden", "true");
                pieceLigne.appendChild(espace);
                const lienPiece = document.createElement("a");
                lienPiece.className = "plan-titre";
                lienPiece.href =
                  adresseNiveau(noeud.partie) + "#ligne-" + piece.ligne;
                lienPiece.textContent = titrePiece(piece);
                lienPiece.title = titrePiece(piece) + " — ligne " + piece.ligne;
                pieceLigne.appendChild(lienPiece);
                if (source) {
                  const crayon = document.createElement("a");
                  crayon.className = "plan-crayon";
                  crayon.href =
                    adresseNiveau(noeud.partie) +
                    "&fichier=" +
                    encodeURI(source);
                  crayon.textContent = "✎";
                  crayon.title = "Modifier ce chant";
                  crayon.setAttribute("aria-label", "Modifier ce chant");
                  pieceLigne.appendChild(crayon);
                }
                const titreChant = titrePiece(piece);
                const actionsChant = [
                  {
                    libelle: "Monter",
                    desactive: rang <= 0,
                    executer: () =>
                      envoyerOperation({
                        operation: "monter",
                        genre: "cantus",
                        ligne: piece.ligne,
                        rel: relNoeud,
                        empreinte: noeud.empreinte,
                        focus: {
                          genre: "cantus",
                          rel: noeud.partie,
                          rang: rang - 1,
                        },
                      }),
                  },
                  {
                    libelle: "Descendre",
                    desactive: rang >= etatPieces.liste.length - 1,
                    executer: () =>
                      envoyerOperation({
                        operation: "descendre",
                        genre: "cantus",
                        ligne: piece.ligne,
                        rel: relNoeud,
                        empreinte: noeud.empreinte,
                        focus: {
                          genre: "cantus",
                          rel: noeud.partie,
                          rang: rang + 1,
                        },
                      }),
                  },
                  {
                    libelle: "Ajouter un chant après…",
                    executer: () =>
                      demanderAjoutChant({
                        parentRel: noeud.partie,
                        empreinte: noeud.empreinte,
                        ligne: piece.ligne,
                        apresTitre: titreChant,
                      }),
                  },
                  {
                    libelle: "Retirer du jour…",
                    executer: () =>
                      confirmerRetrait({
                        titre: titreChant,
                        portee: "jour",
                        genre: "cantus",
                        ligne: piece.ligne,
                        rel: relNoeud,
                        empreinte: noeud.empreinte,
                        focus: {
                          genre: "cantus",
                          rel: noeud.partie,
                          rang,
                        },
                        lignes: piece.lignes,
                      }),
                  },
                ];
                pieceLigne.appendChild(creerMenu(titreChant, actionsChant));
                pieceLi.appendChild(pieceLigne);
                ulPieces.appendChild(pieceLi);
                contenu = true;
              });
            }
            if (contenu) li.appendChild(ulPieces);
          }
        }
      }
      parent.appendChild(li);
    };

    rendreNoeud(arbre, ul, 1, false, null);
    if (!arbreEl.querySelector('[role="treeitem"]')) {
      const vide = creerElement("p", "plan-vide", "Aucun résultat.");
      arbreEl.appendChild(vide);
    }

    const items = Array.from(arbreEl.querySelectorAll('[role="treeitem"]'));
    let tabStop = items.find((item) => item.dataset.cle === cleFocus);
    if (!tabStop) tabStop = items.find((item) => item.dataset.cle === courant);
    if (!tabStop) tabStop = items[0];
    if (tabStop) tabStop.tabIndex = 0;
    if (focusDemande && items.length > 0) {
      const cible =
        items.find((item) => item.dataset.cle === cleFocus) ||
        items.find((item) => item.dataset.cle === courant) ||
        items[0];
      if (cible) cible.focus();
      focusDemande = false;
    }
    appliquerFocusPlan();
  }

  function trouverNoeudParPartie(noeud, partie) {
    if (!noeud) return null;
    if (noeud.partie === partie) return noeud;
    for (const enfant of noeud.enfants || []) {
      const trouve = trouverNoeudParPartie(enfant, partie);
      if (trouve) return trouve;
    }
    return null;
  }

  function appliquerFocusPlan() {
    if (!focusPlan || !arbre) return;
    let bouton = null;
    if (focusPlan.genre === "include") {
      const parent =
        focusPlan.rel === maitre || focusPlan.rel === ""
          ? arbre
          : trouverNoeudParPartie(arbre, focusPlan.rel);
      const cible =
        parent && parent.enfants ? parent.enfants[focusPlan.rang] : null;
      if (!cible) {
        focusPlan = null;
        return;
      }
      const li = Array.from(
        arbreEl.querySelectorAll('[role="treeitem"]'),
      ).find((element) => element._noeud === cible);
      bouton = li ? li.querySelector(".plan-menu-bouton") : null;
      if (!bouton) {
        focusPlan = null;
        return;
      }
    } else if (focusPlan.genre === "cantus") {
      const etat = pieces.get(focusPlan.rel);
      if (!etat) return;
      if (etat.erreur) {
        focusPlan = null;
        return;
      }
      if (!etat.charge) return;
      const li = Array.from(
        arbreEl.querySelectorAll('[role="treeitem"]'),
      ).find(
        (element) =>
          element._partie === focusPlan.rel && element._rang === focusPlan.rang,
      );
      bouton = li ? li.querySelector(".plan-menu-bouton") : null;
      if (!bouton) {
        focusPlan = null;
        return;
      }
    }
    if (bouton) {
      bouton.focus();
      focusPlan = null;
    }
  }

  function renderAutres() {
    if (!autresListe) return;
    autresListe.replaceChildren();
    const details = document.getElementById("plan-autres");
    const summary = details ? details.querySelector("summary") : null;
    if (summary) summary.textContent = "Fichiers joints (" + autres.length + ")";
    if (!autres.length) {
      const li = creerElement("li", "plan-vide", "Aucun fichier joint.");
      autresListe.appendChild(li);
      return;
    }
    const base =
      "nom=" + encodeURIComponent(nom) +
      (partieCourante ? "&partie=" + encodeURIComponent(partieCourante) : "");

    const racine = { dossiers: new Map(), fichiers: [] };
    for (const chemin of autres) {
      const parts = chemin.split("/");
      let noeud = racine;
      for (let i = 0; i < parts.length - 1; i++) {
        const part = parts[i];
        if (!noeud.dossiers.has(part)) {
          noeud.dossiers.set(part, { dossiers: new Map(), fichiers: [] });
        }
        noeud = noeud.dossiers.get(part);
      }
      noeud.fichiers.push(chemin);
    }

    const rendreFichier = (chemin, parent, niveau) => {
      const li = creerElement("li", "plan-fichier-joint");
      li.setAttribute("role", "treeitem");
      li.setAttribute("aria-level", String(niveau));
      const ligne = creerElement("div", "plan-ligne");
      const espace = creerElement("span", "plan-bascule", "");
      espace.setAttribute("aria-hidden", "true");
      ligne.appendChild(espace);
      const nomFichier = chemin.split("/").pop() || chemin;
      const code = creerElement("code", "plan-joint-nom plan-titre", nomFichier);
      code.title = chemin;
      ligne.appendChild(code);
      const actions = creerElement("span", "plan-joint-actions");
      const voir = creerElement("a", "plan-joint-action", "👁");
      voir.href = "/joint?" + base + "&fichier=" + encodeURIComponent(chemin);
      voir.target = "_blank";
      voir.rel = "noopener";
      voir.title = "Voir";
      voir.setAttribute("aria-label", "Voir " + nomFichier);
      actions.appendChild(voir);
      const dl = creerElement("a", "plan-joint-action", "⬇");
      dl.href =
        "/joint?" + base + "&fichier=" + encodeURIComponent(chemin) +
        "&telecharger=1";
      dl.title = "Télécharger";
      dl.setAttribute("aria-label", "Télécharger " + nomFichier);
      actions.appendChild(dl);
      const form = document.createElement("form");
      form.method = "post";
      form.action = "/fichier/supprimer?" + base;
      form.className = "plan-joint-supprimer";
      const champF = document.createElement("input");
      champF.type = "hidden";
      champF.name = "fichier";
      champF.value = chemin;
      form.appendChild(champF);
      const btn = creerElement("button", "danger plan-joint-action", "🗑");
      btn.type = "submit";
      btn.title = "Supprimer";
      btn.setAttribute("aria-label", "Supprimer " + nomFichier);
      form.appendChild(btn);
      actions.appendChild(form);
      ligne.appendChild(actions);
      li.appendChild(ligne);
      parent.appendChild(li);
    };

    const rendreDossier = (nomDossier, noeud, cheminDossier, parent, niveau) => {
      const li = creerElement("li", "plan-joint-dossier");
      li.setAttribute("role", "treeitem");
      li.setAttribute("aria-level", String(niveau));
      const ouvert = ouvertsJoints.has(cheminDossier);
      li.setAttribute("aria-expanded", ouvert ? "true" : "false");
      const ligne = creerElement("div", "plan-ligne");
      const bascule = creerElement("button", "plan-bascule", ouvert ? "▾" : "▸");
      bascule.type = "button";
      bascule.tabIndex = -1;
      bascule.title = ouvert ? "Replier" : "Déplier";
      bascule.setAttribute("aria-label", bascule.title);
      bascule.setAttribute("aria-hidden", "true");
      bascule.addEventListener("click", (evenement) => {
        evenement.preventDefault();
        evenement.stopPropagation();
        if (ouvertsJoints.has(cheminDossier)) ouvertsJoints.delete(cheminDossier);
        else ouvertsJoints.add(cheminDossier);
        renderAutres();
      });
      ligne.appendChild(bascule);
      const nomBtn = creerElement("button", "plan-titre plan-joint-dossier-nom", nomDossier);
      nomBtn.type = "button";
      nomBtn.title = cheminDossier;
      nomBtn.setAttribute("aria-label", nomDossier);
      nomBtn.addEventListener("click", (evenement) => {
        evenement.preventDefault();
        if (ouvertsJoints.has(cheminDossier)) ouvertsJoints.delete(cheminDossier);
        else ouvertsJoints.add(cheminDossier);
        renderAutres();
      });
      ligne.appendChild(nomBtn);
      li.appendChild(ligne);
      if (ouvert) {
        const ul = creerElement("ul", "plan-niveau");
        ul.setAttribute("role", "group");
        rendreContenu(noeud, cheminDossier, ul, niveau + 1);
        li.appendChild(ul);
      }
      parent.appendChild(li);
    };

    const rendreContenu = (noeud, prefixe, parent, niveau) => {
      const nomsDossiers = Array.from(noeud.dossiers.keys()).sort((a, b) =>
        a.localeCompare(b),
      );
      for (const nomDossier of nomsDossiers) {
        const cheminDossier = prefixe ? prefixe + "/" + nomDossier : nomDossier;
        rendreDossier(
          nomDossier,
          noeud.dossiers.get(nomDossier),
          cheminDossier,
          parent,
          niveau,
        );
      }
      const fichiers = noeud.fichiers.slice().sort((a, b) => a.localeCompare(b));
      for (const chemin of fichiers) rendreFichier(chemin, parent, niveau);
    };

    rendreContenu(racine, "", autresListe, 1);
  }

  let ajoutChantAdresseOuvert = false;

  function ouvrirAjoutChantDepuisAdresse() {
    if (ajoutChantAdresseOuvert) return;
    let url;
    try {
      url = new URL(window.location.href);
    } catch (_ignorer) {
      return;
    }
    if (url.searchParams.get("ajouter-chant") !== "1") return;
    ajoutChantAdresseOuvert = true;
    url.searchParams.delete("ajouter-chant");
    if (window.history && window.history.replaceState) {
      window.history.replaceState(
        null,
        "",
        url.pathname + url.search + url.hash,
      );
    }
    if (!partieCourante || !arbre) return;
    const noeud = trouverNoeudParPartie(arbre, partieCourante);
    if (!noeud || !noeud.partie || !noeud.empreinte) return;
    demanderAjoutChant({
      parentRel: noeud.partie,
      empreinte: noeud.empreinte,
      ligne: null,
      jourTitre: noeud.titre || noeud.partie,
    });
  }

  function chargerArbre({ initial }) {
    const url = "/arbre?nom=" + encodeURIComponent(nom);
    return fetch(url, {
      headers: { Accept: "application/json" },
      credentials: "same-origin",
    })
      .then((reponse) => {
        if (!reponse.ok) throw new Error("HTTP " + reponse.status);
        return reponse.json();
      })
      .then((donnees) => {
        arbre = donnees && donnees.arbre ? donnees.arbre : null;
        autres = Array.isArray(donnees && donnees.autres) ? donnees.autres : [];
        const relPieces = piecesRelire;
        piecesRelire = null;
        if (relPieces) pieces.delete(relPieces);
        // Pièces du maître (racine) : préchargées avec l'arbre.
        const piecesRacine = Array.isArray(donnees && donnees.pieces)
          ? donnees.pieces
          : [];
        pieces.set("", {
          charge: true,
          chargement: false,
          liste: piecesRacine,
          erreur: false,
        });
        if (initial && arbre) {
          ouverts = new Set();
          const chemin = trouverChemin(arbre, partieCourante);
          const noeuds = chemin || [arbre];
          for (const noeud of noeuds) ouverts.add(cleNoeud(noeud));
          // Ouvre en chaîne les niveaux sans choix jusqu'au jour.
          let fin = noeuds[noeuds.length - 1];
          while (fin) {
            const enfants = fin.enfants || [];
            if (enfants.length !== 1) break;
            const enfant = enfants[0];
            if (!enfant.partie || enfant.manquant) break;
            ouverts.add(cleNoeud(enfant));
            noeuds.push(enfant);
            fin = enfant;
            if (enfant.jour) break;
          }
          for (const noeud of noeuds) {
            if (
              noeud.partie &&
              (chemin && cleNoeud(noeud) === partieCourante
                ? true
                : (noeud.enfants || []).length === 0)
            ) {
              demanderPieces(noeud);
            }
          }
        }
        render();
        renderAutres();
        if (relPieces && arbre) {
          const noeud = trouverNoeudParPartie(arbre, relPieces);
          if (noeud && noeud.partie && ouverts.has(cleNoeud(noeud))) {
            demanderPieces(noeud);
          }
        }
        if (initial) {
          const courant = arbreEl.querySelector('[aria-current="page"]');
          if (courant && courant.scrollIntoView) {
            courant.scrollIntoView({ block: "nearest" });
          }
          ouvrirAjoutChantDepuisAdresse();
        }
      })
      .catch(() => {
        if (initial) {
          arbre = null;
          render();
          renderAutres();
        }
      });
  }

  if (champ) {
    champ.addEventListener("input", () => {
      fermesFiltre = new Set();
      render();
    });
  }

  document.addEventListener("click", (evenement) => {
    if (!menuActif) return;
    if (
      evenement.target &&
      evenement.target.closest &&
      evenement.target.closest(".plan-actions")
    ) {
      return;
    }
    menuActif.fermer(false);
  });

  arbreEl.addEventListener("keydown", (evenement) => {
    if (
      evenement.target &&
      evenement.target.closest &&
      evenement.target.closest(".plan-actions")
    ) {
      return;
    }
    const item =
      evenement.target && evenement.target.closest
        ? evenement.target.closest('[role="treeitem"]')
        : null;
    if (!item) return;
    if (
      evenement.target.classList &&
      evenement.target.classList.contains("plan-bascule")
    ) {
      return;
    }
    const items = Array.from(arbreEl.querySelectorAll('[role="treeitem"]'));
    const index = items.indexOf(item);
    const cle = item.dataset.cle;
    const noeud = item._noeud;
    const deplier = () => {
      if (!noeud) return;
      if (item.getAttribute("aria-expanded") === "false") {
        basculer(noeud, false);
      }
    };
    const replier = () => {
      if (noeud && item.getAttribute("aria-expanded") === "true") {
        basculer(noeud, true);
      }
    };
    const focaliser = (cible) => {
      if (!cible) return;
      for (const autre of items) autre.tabIndex = -1;
      cible.tabIndex = 0;
      cible.focus();
    };
    if (evenement.key === "ArrowDown") {
      evenement.preventDefault();
      focaliser(items[Math.min(items.length - 1, index + 1)]);
    } else if (evenement.key === "ArrowUp") {
      evenement.preventDefault();
      focaliser(items[Math.max(0, index - 1)]);
    } else if (evenement.key === "Home") {
      evenement.preventDefault();
      focaliser(items[0]);
    } else if (evenement.key === "End") {
      evenement.preventDefault();
      focaliser(items[items.length - 1]);
    } else if (evenement.key === "ArrowRight") {
      evenement.preventDefault();
      if (item.getAttribute("aria-expanded") === "false") {
        deplier();
      } else if (item.getAttribute("aria-expanded") === "true") {
        const premier = item.querySelector(
          ':scope > ul[role="group"] > [role="treeitem"]',
        );
        if (premier) focaliser(premier);
      }
    } else if (evenement.key === "ArrowLeft") {
      evenement.preventDefault();
      if (item.getAttribute("aria-expanded") === "true") {
        replier();
      } else {
        const parent = item.parentElement
          ? item.parentElement.closest('[role="treeitem"]')
          : null;
        if (parent && parent !== item) focaliser(parent);
      }
    } else if (evenement.key === "Enter") {
      if (
        evenement.target.closest &&
        evenement.target.closest(".plan-crayon")
      ) {
        return;
      }
      const ligne = Array.from(item.children).find((enfant) =>
        enfant.classList && enfant.classList.contains("plan-ligne"),
      );
      const lien = ligne ? ligne.querySelector("a.plan-titre") : null;
      if (lien) {
        evenement.preventDefault();
        lien.click();
      } else if (noeud && item.getAttribute("aria-expanded") === "false") {
        evenement.preventDefault();
        deplier();
      }
    }
  });

  let dernierEtat = null;
  let minuterieRafraichir = null;
  document.addEventListener("scriptorium-etat", (evenement) => {
    const etat = evenement.detail || {};
    const signature = [
      etat.etat || "",
      etat.apercu_perime ? "1" : "0",
      etat.message || "",
      etat.ligne || "",
      etat.fichier || "",
    ].join("|");
    if (signature === dernierEtat) return;
    dernierEtat = signature;
    if (minuterieRafraichir) clearTimeout(minuterieRafraichir);
    minuterieRafraichir = setTimeout(() => {
      minuterieRafraichir = null;
      chargerArbre({ initial: false });
    }, 100);
  });

  if (nom) chargerArbre({ initial: true });
  return {
    rafraichir: () => chargerArbre({ initial: false }),
  };
}
