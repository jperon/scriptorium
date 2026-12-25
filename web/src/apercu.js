// Afficheur PDF de l'interface web : PDF.js embarqué (/pdf.worker.js), un
// défilement continu dont seules les pages proches de la vue sont dessinées,
// avec conservation de la page, de la position et du zoom au rechargement.
import * as pdfjs from "pdfjs-dist/build/pdf.mjs";
import { creerEtatAuto, prochaineEcheance, reduireAuto } from "./auto.js";
import {
  LARGEUR_SAISIE,
  borneLargeur,
  defilementPourPosition,
  largeurMemorisee,
  pageCourante,
  pagesVisibles,
  positionDepuisDefilement,
} from "./calcul.js";

pdfjs.GlobalWorkerOptions.workerSrc = "/pdf.worker.js";

const ECART_PAGES = 12;
const ECART_ZOOM = 1.15;

function initialiserAfficheur() {
  const racine = document.getElementById("apercu");
  const defilement = document.getElementById("apercu-defilement");
  const pages = document.getElementById("apercu-pages");
  const message = document.getElementById("apercu-message");
  if (!racine || !defilement || !pages) {
    return null;
  }
  const nom = racine.dataset.nom || "";
  const champPage = document.getElementById("apercu-page");
  const totalAffichage = document.getElementById("apercu-total");
  const boutonPrecedent = document.getElementById("apercu-precedent");
  const boutonSuivant = document.getElementById("apercu-suivant");
  const boutonMoins = document.getElementById("apercu-zoom-moins");
  const boutonPlus = document.getElementById("apercu-zoom-plus");
  const boutonLargeur = document.getElementById("apercu-largeur");
  const boutonPage = document.getElementById("apercu-page-entiere");

  let pdf = null;
  let total = 0;
  let dimensions = [];
  let formatoBase = { largeur: 595, hauteur: 842 };
  let hauteurs = [];
  let echelle = 1;
  let modeZoom = "largeur";
  let boites = [];
  let generation = 0;
  let pageAffichee = 0;
  let raf = 0;
  const actives = new Map();

  const afficherMessage = (texte) => {
    if (!message) return;
    message.textContent = texte || "";
    if (!texte) message.hidden = true;
    else message.hidden = false;
  };

  const majPageAffichee = () => {
    if (total <= 0) return;
    if (champPage) {
      champPage.max = String(total);
      if (document.activeElement !== champPage) {
        champPage.value = String(pageAffichee + 1);
      }
    }
    if (totalAffichage) totalAffichage.textContent = "/ " + total;
    if (boutonPrecedent) boutonPrecedent.disabled = pageAffichee <= 0;
    if (boutonSuivant) boutonSuivant.disabled = pageAffichee >= total - 1;
  };

  const terminerPage = (entree) => {
    if (entree.nettoye) return;
    entree.nettoye = true;
    if (entree.page) {
      try {
        entree.page.cleanup();
      } catch (_ignorer) {
        // Page déjà libérée.
      }
      entree.page = null;
    }
    entree.tache = null;
  };

  const libererPage = (index) => {
    const entree = actives.get(index);
    if (!entree) return;
    entree.annule = true;
    if (entree.tache) {
      try {
        entree.tache.cancel();
      } catch (_ignorer) {
        // Rendu déjà terminé.
      }
    }
    terminerPage(entree);
    for (const lien of entree.liens) {
      lien.remove();
    }
    entree.liens.length = 0;
    if (entree.canvas) {
      entree.canvas.remove();
      entree.canvas = null;
    }
    actives.delete(index);
  };

  const libererTous = () => {
    for (const index of [...actives.keys()]) {
      libererPage(index);
    }
  };

  const recalculerHauteurs = () => {
    hauteurs = dimensions.map((dim, i) => {
      const largeur = dim.largeur * echelle;
      const hauteur = dim.hauteur * echelle;
      const boite = boites[i];
      if (boite) {
        boite.style.width = largeur + "px";
        boite.style.height = hauteur + "px";
      }
      return hauteur + ECART_PAGES;
    });
  };

  const construirePages = () => {
    const fragment = document.createDocumentFragment();
    boites = [];
    for (let i = 0; i < total; i++) {
      const boite = document.createElement("div");
      boite.className = "apercu-page";
      boite.dataset.page = String(i + 1);
      boite.setAttribute("role", "group");
      boite.setAttribute("aria-label", "Page " + (i + 1));
      fragment.appendChild(boite);
      boites.push(boite);
    }
    pages.replaceChildren(fragment);
    recalculerHauteurs();
  };

  const destinationIndex = async (dest) => {
    if (!pdf || !dest) return null;
    let destination = dest;
    try {
      if (typeof destination === "string") {
        destination = await pdf.getDestination(destination);
      }
      if (!Array.isArray(destination) || destination.length === 0) {
        return null;
      }
      const reference = destination[0];
      let index;
      if (typeof reference === "number") {
        index = reference;
      } else if (reference) {
        index = await pdf.getPageIndex(reference);
      }
      if (typeof index !== "number" || !Number.isFinite(index)) {
        return null;
      }
      return Math.max(0, Math.min(total - 1, Math.floor(index)));
    } catch (_ignorer) {
      return null;
    }
  };

  const placerLiens = async (index, page, viewport, boite, entree) => {
    const annotations = await page.getAnnotations({ intent: "display" });
    for (const annotation of annotations) {
      if (annotation.subtype !== "Link") continue;
      const rect = viewport.convertToViewportRectangle(annotation.rect);
      const gauche = Math.min(rect[0], rect[2]);
      const haut = Math.min(rect[1], rect[3]);
      const largeur = Math.abs(rect[2] - rect[0]);
      const hauteur = Math.abs(rect[3] - rect[1]);
      if (largeur <= 0 || hauteur <= 0) continue;
      let lien;
      if (annotation.dest) {
        const cible = await destinationIndex(annotation.dest);
        if (cible === null) continue;
        lien = document.createElement("a");
        lien.href = "#page-" + (cible + 1);
        lien.setAttribute("aria-label", "Aller à la page " + (cible + 1));
        lien.addEventListener("click", (evenement) => {
          evenement.preventDefault();
          allerPage(cible);
        });
      } else if (annotation.url || annotation.unsafeUrl) {
        const url = annotation.url || annotation.unsafeUrl;
        if (!/^(https?:\/\/|mailto:)/i.test(url)) continue;
        lien = document.createElement("a");
        lien.href = url;
        lien.target = "_blank";
        lien.rel = "noopener noreferrer";
      } else {
        continue;
      }
      lien.className = "apercu-lien";
      if (annotation.title) lien.title = annotation.title;
      lien.style.left = gauche + "px";
      lien.style.top = haut + "px";
      lien.style.width = largeur + "px";
      lien.style.height = hauteur + "px";
      boite.appendChild(lien);
      entree.liens.push(lien);
    }
  };

  const dessinerPage = (index) => {
    if (!pdf || index < 0 || index >= total || actives.has(index)) return;
    const entree = {
      annule: false,
      canvas: null,
      liens: [],
      tache: null,
      page: null,
      nettoye: false,
    };
    actives.set(index, entree);
    const gen = generation;
    pdf
      .getPage(index + 1)
      .then((page) => {
        if (entree.annule || gen !== generation) {
          entree.page = page;
          terminerPage(entree);
          return;
        }
        entree.page = page;
        const vpBase = page.getViewport({ scale: 1 });
        const connue = dimensions[index];
        if (
          connue &&
          (Math.abs(vpBase.width - connue.largeur) > 0.5 ||
            Math.abs(vpBase.height - connue.hauteur) > 0.5)
        ) {
          const position = positionDepuisDefilement(
            hauteurs,
            defilement.scrollTop,
          );
          dimensions[index] = { largeur: vpBase.width, hauteur: vpBase.height };
          recalculerHauteurs();
          defilement.scrollTop = defilementPourPosition(
            hauteurs,
            position.page,
            position.fraction,
          );
        }
        const boite = boites[index];
        if (!boite || entree.annule || gen !== generation) {
          terminerPage(entree);
          return;
        }
        const viewport = page.getViewport({ scale: echelle });
        const dpr = window.devicePixelRatio || 1;
        const viewportDpr = page.getViewport({ scale: echelle * dpr });
        const canvas = document.createElement("canvas");
        canvas.className = "apercu-canvas";
        canvas.setAttribute("aria-hidden", "true");
        canvas.width = Math.max(1, Math.floor(viewportDpr.width));
        canvas.height = Math.max(1, Math.floor(viewportDpr.height));
        canvas.style.width = viewport.width + "px";
        canvas.style.height = viewport.height + "px";
        const contexte = canvas.getContext("2d", { alpha: false });
        if (contexte) {
          contexte.fillStyle = "#ffffff";
          contexte.fillRect(0, 0, canvas.width, canvas.height);
        }
        entree.canvas = canvas;
        boite.appendChild(canvas);
        const tache = page.render({
          canvasContext: contexte,
          viewport: viewportDpr,
          intent: "display",
        });
        entree.tache = tache;
        tache.promise
          .then(async () => {
            if (entree.annule || gen !== generation) {
              terminerPage(entree);
              return;
            }
            try {
              await placerLiens(index, page, viewport, boite, entree);
            } catch (_ignorer) {
              // Un lien illisible ne doit pas empêcher l'affichage.
            }
            terminerPage(entree);
          })
          .catch((erreur) => {
            if (
              entree.annule ||
              (erreur && erreur.name === "RenderingCancelledException")
            ) {
              terminerPage(entree);
              return;
            }
            afficherMessage("Une page de l'aperçu n'a pas pu être dessinée.");
            terminerPage(entree);
          });
      })
      .catch((erreur) => {
        if (entree.annule) return;
        if (
          !(erreur && erreur.name === "RenderingCancelledException") &&
          gen === generation
        ) {
          afficherMessage("Une page de l'aperçu n'a pas pu être chargée.");
        }
        actives.delete(index);
      });
  };

  const mettreAJour = (avecPage = true) => {
    if (!pdf) return;
    const scrollTop = defilement.scrollTop;
    const hauteurVue = defilement.clientHeight || 1;
    if (avecPage) {
      pageAffichee = pageCourante(hauteurs, scrollTop, hauteurVue);
      majPageAffichee();
    }
    const marge = Math.max(200, hauteurVue * 0.5);
    const visibles = pagesVisibles(hauteurs, scrollTop, hauteurVue, marge);
    const ensemble = new Set(visibles);
    for (const index of [...actives.keys()]) {
      if (!ensemble.has(index)) {
        libererPage(index);
      }
    }
    for (const index of visibles) {
      if (!actives.has(index)) {
        dessinerPage(index);
      }
    }
  };

  const planifierMiseAJour = () => {
    if (raf) return;
    raf = requestAnimationFrame(() => {
      raf = 0;
      mettreAJour();
    });
  };

  const calculerEchelle = (mode) => {
    const largeurDispo = Math.max(100, defilement.clientWidth - 24);
    const hauteurDispo = Math.max(100, defilement.clientHeight - 24);
    if (mode === "page") {
      return Math.max(
        0.1,
        Math.min(
          largeurDispo / formatoBase.largeur,
          hauteurDispo / formatoBase.hauteur,
        ),
      );
    }
    if (mode === "largeur") {
      return Math.max(0.1, largeurDispo / formatoBase.largeur);
    }
    return echelle;
  };

  const appliquerEchelle = (nouvelleEchelle, nouveauMode) => {
    if (!pdf) return;
    const position = positionDepuisDefilement(hauteurs, defilement.scrollTop);
    modeZoom = nouveauMode;
    echelle = Math.max(0.1, Math.min(8, nouvelleEchelle));
    libererTous();
    recalculerHauteurs();
    defilement.scrollTop = defilementPourPosition(
      hauteurs,
      position.page,
      position.fraction,
    );
    mettreAJour();
  };

  const appliquerMode = (mode) => {
    if (!pdf) return;
    const position = positionDepuisDefilement(hauteurs, defilement.scrollTop);
    modeZoom = mode;
    echelle = calculerEchelle(mode);
    libererTous();
    recalculerHauteurs();
    defilement.scrollTop = defilementPourPosition(
      hauteurs,
      position.page,
      position.fraction,
    );
    mettreAJour();
  };

  const allerPage = (index) => {
    if (!pdf || total <= 0) return;
    const cible = Math.max(0, Math.min(total - 1, Math.floor(index)));
    defilement.scrollTop = defilementPourPosition(hauteurs, cible, 0);
    pageAffichee = cible;
    majPageAffichee();
    mettreAJour(false);
  };

  const chargerDocument = async (conserver) => {
    if (!nom) return;
    const partie = racine.dataset.partie || "";
    let url = "/pdf?nom=" + encodeURIComponent(nom);
    if (partie) url += "&partie=" + encodeURIComponent(partie);
    url += "&apercu=1";
    if (conserver) {
      url += "&v=" + Date.now();
    }
    const position =
      pdf && conserver
        ? positionDepuisDefilement(hauteurs, defilement.scrollTop)
        : null;
    const zoom =
      pdf && conserver ? { mode: modeZoom, echelle } : null;
    afficherMessage("Chargement de l'aperçu…");
    let tache = null;
    try {
      tache = pdfjs.getDocument({
        url,
        isEvalSupported: false,
        rangeChunkSize: 65536,
      });
      const documentPdf = await tache.promise;
      const premiere = await documentPdf.getPage(1);
      const vp1 = premiere.getViewport({ scale: 1 });
      try {
        premiere.cleanup();
      } catch (_ignorer) {
        // Rien à libérer.
      }
      const ancien = pdf;
      generation += 1;
      libererTous();
      if (ancien) {
        Promise.resolve(ancien.destroy()).catch(() => {});
      }
      pdf = documentPdf;
      total = documentPdf.numPages;
      formatoBase = { largeur: vp1.width, hauteur: vp1.height };
      dimensions = Array.from({ length: total }, () => ({
        largeur: vp1.width,
        hauteur: vp1.height,
      }));
      if (zoom && zoom.mode === "libre") {
        modeZoom = "libre";
        echelle = Math.max(0.1, Math.min(8, zoom.echelle));
      } else if (zoom) {
        modeZoom = zoom.mode;
        echelle = calculerEchelle(modeZoom);
      } else {
        modeZoom = "largeur";
        echelle = calculerEchelle("largeur");
      }
      construirePages();
      if (position) {
        const page = Math.max(0, Math.min(total - 1, position.page));
        defilement.scrollTop = defilementPourPosition(
          hauteurs,
          page,
          position.fraction,
        );
      } else {
        defilement.scrollTop = 0;
      }
      pageAffichee = pageCourante(
        hauteurs,
        defilement.scrollTop,
        defilement.clientHeight || 1,
      );
      majPageAffichee();
      afficherMessage("");
      racine.dataset.apercu = "1";
      mettreAJour(false);
    } catch (_erreur) {
      if (tache && tache.destroy) {
        try {
          tache.destroy();
        } catch (_ignorer) {
          // Tâche déjà terminée.
        }
      }
      if (pdf) {
        afficherMessage("L'aperçu n'a pas pu être rechargé.");
      } else {
        afficherMessage("L'aperçu n'a pas pu être affiché : rechargez la page.");
      }
    }
  };

  defilement.addEventListener("scroll", planifierMiseAJour, { passive: true });

  if (boutonPrecedent) {
    boutonPrecedent.addEventListener("click", () => allerPage(pageAffichee - 1));
  }
  if (boutonSuivant) {
    boutonSuivant.addEventListener("click", () => allerPage(pageAffichee + 1));
  }
  if (champPage) {
    const allerAuChamp = () => {
      const valeur = Number.parseInt(champPage.value, 10);
      if (Number.isFinite(valeur)) {
        allerPage(valeur - 1);
      } else {
        majPageAffichee();
      }
    };
    champPage.addEventListener("change", allerAuChamp);
    champPage.addEventListener("keydown", (evenement) => {
      if (evenement.key === "Enter") {
        evenement.preventDefault();
        allerAuChamp();
      }
    });
  }
  if (boutonMoins) {
    boutonMoins.addEventListener("click", () => {
      appliquerEchelle(echelle / ECART_ZOOM, "libre");
    });
  }
  if (boutonPlus) {
    boutonPlus.addEventListener("click", () => {
      appliquerEchelle(echelle * ECART_ZOOM, "libre");
    });
  }
  if (boutonLargeur) {
    boutonLargeur.addEventListener("click", () => appliquerMode("largeur"));
  }
  if (boutonPage) {
    boutonPage.addEventListener("click", () => appliquerMode("page"));
  }

  let tailleConnue = "";
  const surRedimension = () => {
    if (!pdf) return;
    const taille =
      defilement.clientWidth + "x" + defilement.clientHeight;
    if (taille === tailleConnue) return;
    tailleConnue = taille;
    if (modeZoom === "largeur" || modeZoom === "page") {
      const position = positionDepuisDefilement(hauteurs, defilement.scrollTop);
      const nouvelle = calculerEchelle(modeZoom);
      if (Math.abs(nouvelle - echelle) > 0.001) {
        libererTous();
        echelle = nouvelle;
        recalculerHauteurs();
        defilement.scrollTop = defilementPourPosition(
          hauteurs,
          position.page,
          position.fraction,
        );
        mettreAJour();
      } else {
        planifierMiseAJour();
      }
    } else {
      planifierMiseAJour();
    }
  };
  if (typeof ResizeObserver !== "undefined") {
    const observateur = new ResizeObserver(surRedimension);
    observateur.observe(defilement);
  } else {
    window.addEventListener("resize", surRedimension);
  }

  const api = {
    recharger: () => chargerDocument(true),
    aContenu: () => Boolean(pdf),
  };
  window.apercuScriptorium = api;
  if (racine.dataset.apercu === "1") {
    chargerDocument(false);
  } else {
    afficherMessage(
      "Cliquez sur « Enregistrer et graver » : votre document apparaîtra ici.",
    );
  }
  return api;
}

function initialiserPanneaux() {
  const disposition = document.getElementById("disposition-document");
  if (!disposition) return;
  const panneaux = disposition.querySelector(".panneaux");
  const separateur = document.getElementById("separateur");
  const CLE = "scriptorium.largeur-saisie";
  const { min: MIN, max: MAX, defaut: MOITIE } = LARGEUR_SAISIE;

  const lireLargeur = () => {
    try {
      return largeurMemorisee(localStorage.getItem(CLE));
    } catch (_ignorer) {
      // Stockage local indisponible.
      return MOITIE;
    }
  };
  const enregistrerLargeur = (valeur) => {
    try {
      localStorage.setItem(CLE, String(Math.round(valeur)));
    } catch (_ignorer) {
      // Position non mémorisable.
    }
  };

  let largeur = lireLargeur();
  const appliquerLargeur = (valeur) => {
    largeur = borneLargeur(valeur);
    disposition.style.setProperty("--largeur-saisie", largeur + "%");
    if (separateur) {
      separateur.setAttribute("aria-valuenow", String(Math.round(largeur)));
      separateur.setAttribute("aria-valuetext", Math.round(largeur) + " % pour la saisie");
    }
  };
  appliquerLargeur(largeur);

  if (separateur && panneaux) {
    let glissement = null;
    const finGlissement = (evenement) => {
      if (glissement === null) return;
      if (evenement && evenement.pointerId !== glissement) return;
      glissement = null;
      separateur.classList.remove("actif");
      disposition.classList.remove("glisse");
      if (evenement && separateur.releasePointerCapture) {
        try {
          separateur.releasePointerCapture(evenement.pointerId);
        } catch (_ignorer) {
          // Capture déjà relâchée.
        }
      }
      enregistrerLargeur(largeur);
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
      // Pas de sélection de texte pendant le glisser.
      disposition.classList.add("glisse");
      evenement.preventDefault();
    });
    separateur.addEventListener("pointermove", (evenement) => {
      if (glissement === null || evenement.pointerId !== glissement) return;
      const rect = panneaux.getBoundingClientRect();
      if (!rect.width) return;
      const pourcentage = ((evenement.clientX - rect.left) / rect.width) * 100;
      appliquerLargeur(pourcentage);
    });
    separateur.addEventListener("pointerup", finGlissement);
    separateur.addEventListener("pointercancel", finGlissement);
    separateur.addEventListener("dblclick", () => {
      appliquerLargeur(MOITIE);
      enregistrerLargeur(largeur);
    });
    separateur.addEventListener("keydown", (evenement) => {
      let pas = 0;
      if (evenement.key === "ArrowLeft") pas = -2;
      else if (evenement.key === "ArrowRight") pas = 2;
      else if (evenement.key === "Home") {
        appliquerLargeur(MIN);
        enregistrerLargeur(largeur);
        evenement.preventDefault();
        return;
      } else if (evenement.key === "End") {
        appliquerLargeur(MAX);
        enregistrerLargeur(largeur);
        evenement.preventDefault();
        return;
      }
      if (pas) {
        appliquerLargeur(largeur + pas);
        enregistrerLargeur(largeur);
        evenement.preventDefault();
      }
    });
  }

  const onglets = Array.from(disposition.querySelectorAll(".onglets-vue [role=tab]"));
  const choisirVue = (vue) => {
    disposition.dataset.vue = vue;
    for (const onglet of onglets) {
      const actif = onglet.getAttribute("aria-controls") === "panneau-" + vue;
      onglet.setAttribute("aria-selected", actif ? "true" : "false");
      onglet.tabIndex = actif ? 0 : -1;
    }
  };
  for (const onglet of onglets) {
    onglet.addEventListener("click", () => {
      const vue = onglet.getAttribute("aria-controls") === "panneau-apercu" ? "apercu" : "saisie";
      choisirVue(vue);
    });
    onglet.addEventListener("keydown", (evenement) => {
      if (!["ArrowLeft", "ArrowRight", "Home", "End"].includes(evenement.key)) return;
      evenement.preventDefault();
      let index = onglets.indexOf(onglet);
      if (evenement.key === "ArrowLeft") index = (index - 1 + onglets.length) % onglets.length;
      else if (evenement.key === "ArrowRight") index = (index + 1) % onglets.length;
      else if (evenement.key === "Home") index = 0;
      else index = onglets.length - 1;
      const cible = onglets[index];
      cible.focus();
      const vue = cible.getAttribute("aria-controls") === "panneau-apercu" ? "apercu" : "saisie";
      choisirVue(vue);
    });
  }
  choisirVue(disposition.dataset.vue || "saisie");

  const bascule = document.getElementById("bascule-apercu");
  const agrandir = document.getElementById("agrandir-apercu");
  const majControles = () => {
    const actuel = disposition.dataset.disposition || "normal";
    if (bascule) {
      const masque = actuel === "masque";
      bascule.textContent = masque ? "Afficher l'aperçu" : "Masquer l'aperçu";
      bascule.setAttribute("aria-pressed", masque ? "true" : "false");
    }
    if (agrandir) {
      const agrandi = actuel === "agrandi";
      agrandir.textContent = agrandi ? "Réduire l'aperçu" : "Agrandir l'aperçu";
      agrandir.setAttribute("aria-pressed", agrandi ? "true" : "false");
    }
  };
  if (bascule) {
    bascule.addEventListener("click", () => {
      disposition.dataset.disposition =
        disposition.dataset.disposition === "masque" ? "normal" : "masque";
      majControles();
    });
  }
  if (agrandir) {
    agrandir.addEventListener("click", () => {
      disposition.dataset.disposition =
        disposition.dataset.disposition === "agrandi" ? "normal" : "agrandi";
      majControles();
    });
  }
  majControles();
}

function initialiserDocument() {
  const formDoc =
    Array.from(document.querySelectorAll("form")).find((formulaire) => {
      try {
        return new URL(formulaire.action, location.href).pathname === "/doc";
      } catch (_ignorer) {
        return false;
      }
    }) || null;
  if (!formDoc) return;
  const blocEtat = document.getElementById("etat");
  const apercuRacine = document.getElementById("apercu");
  const erreurDoc = document.getElementById("erreur-document");
  const messageDoc = document.getElementById("message-document");
  const champAuto = document.getElementById("graver_auto");
  const textareaSource = document.getElementById("source");
  const MESSAGE_ATTENTE =
    "Texte enregistré. Il sera gravé dès la fin de la gravure en cours.";

  const afficherErreur = (texte) => {
    if (!erreurDoc) return;
    erreurDoc.textContent = texte || "";
    erreurDoc.hidden = !texte;
  };
  const afficherMessageDoc = (texte) => {
    if (!messageDoc) return;
    messageDoc.textContent = texte || "";
  };
  const contenuActuel = () => {
    if (window.editeurScriptorium) {
      window.editeurScriptorium.synchroniser();
      return window.editeurScriptorium.contenu();
    }
    return textareaSource ? textareaSource.value : "";
  };

  let etatServeur = blocEtat ? blocEtat.dataset.etat || "jamais" : "jamais";
  let gravureAttendue = etatServeur === "en-cours";
  let etatAuto = creerEtatAuto();
  if (etatServeur === "en-cours") {
    etatAuto = reduireAuto(etatAuto, { type: "debut-gravure" }).etat;
  }
  let minuterieAuto = null;
  let chaineEnvoi = Promise.resolve(true);

  const majMention = (perime, precedent) => {
    if (!apercuRacine) return;
    let mention = document.getElementById("apercu-mention");
    const texte = perime
      ? "Aperçu antérieur à vos dernières modifications"
      : precedent
        ? "Aperçu de la gravure précédente"
        : "";
    if (!texte) {
      if (mention) mention.remove();
      return;
    }
    if (!mention) {
      mention = document.createElement("p");
      mention.id = "apercu-mention";
      mention.className = "note apercu-mention";
      const barre = apercuRacine.querySelector(".barre-apercu");
      if (barre && barre.parentNode === apercuRacine) {
        apercuRacine.insertBefore(mention, barre.nextSibling);
      } else {
        apercuRacine.insertBefore(mention, apercuRacine.firstChild);
      }
    }
    if (mention.textContent !== texte) {
      mention.textContent = texte;
    }
  };

  const demanderRafraichissement = () => {
    if (!window.scriptoriumEtat) return Promise.resolve(null);
    return window.scriptoriumEtat.rafraichir().then((etat) => {
      if (!etat && gravureAttendue) {
        setTimeout(demanderRafraichissement, 1500);
      }
      return etat;
    });
  };

  function traiterActionsAuto(actions) {
    for (const action of actions) {
      if (action.type !== "graver") continue;
      envoyerDocument(true, { auto: true }).then((ok) => {
        if (!ok) {
          etatAuto = reduireAuto(etatAuto, { type: "fin-gravure" }).etat;
          programmerAuto();
        }
      });
    }
  }

  function programmerAuto() {
    if (minuterieAuto) {
      clearTimeout(minuterieAuto);
      minuterieAuto = null;
    }
    if (!champAuto || !champAuto.checked) return;
    const echeance = prochaineEcheance(etatAuto);
    if (echeance === null || echeance === undefined) return;
    const attente = Math.max(0, echeance - Date.now());
    minuterieAuto = setTimeout(() => {
      minuterieAuto = null;
      const resultat = reduireAuto(etatAuto, {
        type: "echeance",
        maintenant: Date.now(),
      });
      etatAuto = resultat.etat;
      programmerAuto();
      traiterActionsAuto(resultat.actions);
    }, attente);
  }

  async function effectuerEnvoi(graver, options) {
    const instantane = contenuActuel();
    const donnees = new FormData(formDoc);
    if (window.editeurScriptorium) {
      donnees.set("source", instantane);
    }
    if (graver) {
      donnees.set("graver", "1");
    } else {
      donnees.delete("graver");
    }
    const params = new URLSearchParams();
    for (const [cle, valeur] of donnees.entries()) {
      if (typeof valeur === "string") params.append(cle, valeur);
    }
    afficherErreur("");
    const messageAttente = graver
      ? "Enregistrement et gravure…"
      : "Enregistrement…";
    afficherMessageDoc(messageAttente);
    try {
      const reponse = await fetch(formDoc.action, {
        method: "POST",
        headers: {
          "Content-Type": "application/x-www-form-urlencoded;charset=UTF-8",
          "X-Scriptorium": "1",
        },
        body: params.toString(),
        credentials: "same-origin",
      });
      if (!reponse.ok) {
        // Le texte vient d'être enregistré alors qu'une gravure de ce document
        // tourne : la relance est confiée à l'automate, pas affichée en erreur.
        if (reponse.status === 409 && graver) {
          await demanderRafraichissement();
          if (etatServeur === "en-cours") {
            if (window.editeurScriptorium) {
              window.editeurScriptorium.marquerEnregistre(instantane);
            }
            const resultat = reduireAuto(etatAuto, {
              type: "gravure-manuelle",
              texte: instantane,
              enAttente: true,
              auto: Boolean(options && options.auto),
            });
            etatAuto = resultat.etat;
            programmerAuto();
            gravureAttendue = true;
            afficherErreur("");
            if (options && options.auto) {
              afficherMessageDoc("Texte enregistré.");
            } else {
              afficherMessageDoc(MESSAGE_ATTENTE);
            }
            return true;
          }
        }
        let message =
          "Échec de l'enregistrement (code " + reponse.status + ").";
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
        afficherErreur(message);
        afficherMessageDoc("");
        return false;
      }
      if (window.editeurScriptorium) {
        window.editeurScriptorium.marquerEnregistre(instantane);
      }
      if (graver) {
        gravureAttendue = true;
        if (options && options.auto) {
          // L'automate a déjà marqué la gravure en cours.
        } else {
          const resultat = reduireAuto(etatAuto, {
            type: "gravure-manuelle",
            texte: instantane,
          });
          etatAuto = resultat.etat;
          programmerAuto();
          traiterActionsAuto(resultat.actions);
        }
        afficherMessageDoc("Gravure lancée.");
      } else {
        afficherMessageDoc("Enregistré.");
      }
      await demanderRafraichissement();
      return true;
    } catch (erreur) {
      const message =
        "Enregistrement impossible : " +
        (erreur && erreur.message ? erreur.message : String(erreur));
      afficherErreur(message);
      afficherMessageDoc("");
      return false;
    }
  }

  function envoyerDocument(graver, options = {}) {
    const tache = chaineEnvoi.then(() => effectuerEnvoi(graver, options));
    chaineEnvoi = tache.catch(() => false);
    return tache;
  }

  if (blocEtat) {
    document.addEventListener("scriptorium-etat", (evenement) => {
      const etat = evenement.detail || {};
      const avant = etatServeur;
      etatServeur = etat.etat || "jamais";
      majMention(Boolean(etat.apercu_perime), Boolean(etat.apercu_precedent));
      // La ligne d'état de la gravure prend le relais.
      if (messageDoc && etatServeur !== "en-cours" && messageDoc.textContent === "Gravure lancée.") {
        afficherMessageDoc("");
      }
      // Une gravure lancée ou terminée avec succès efface l'erreur précédente.
      if (
        (etatServeur === "en-cours" && avant !== "en-cours") ||
        (etatServeur === "fini" && avant !== "fini")
      ) {
        afficherErreur("");
      }
      if (etatServeur === "fini" && gravureAttendue) {
        gravureAttendue = false;
        if (window.apercuScriptorium) {
          window.apercuScriptorium.recharger();
        }
      } else if (etatServeur !== "en-cours" && etatServeur !== "fini") {
        gravureAttendue = false;
      }
      if (etatServeur === "en-cours") {
        etatAuto = reduireAuto(etatAuto, { type: "debut-gravure" }).etat;
      } else if (avant === "en-cours") {
        const resultat = reduireAuto(etatAuto, { type: "fin-gravure" });
        etatAuto = resultat.etat;
        programmerAuto();
        traiterActionsAuto(resultat.actions);
      }
    });
  }

  formDoc.addEventListener("scriptorium-modification", () => {
    if (!champAuto || !champAuto.checked) return;
    const resultat = reduireAuto(etatAuto, {
      type: "frappe",
      texte: contenuActuel(),
      actif: true,
      maintenant: Date.now(),
    });
    etatAuto = resultat.etat;
    programmerAuto();
  });

  if (champAuto) {
    champAuto.addEventListener("change", () => {
      const actif = champAuto.checked;
      if (!actif) {
        etatAuto = reduireAuto(etatAuto, { type: "desactiver" }).etat;
      }
      programmerAuto();
      envoyerDocument(false, { sansGraver: true }).then((ok) => {
        if (ok) {
          afficherMessageDoc(
            actif
              ? "Gravure automatique activée."
              : "Gravure automatique désactivée.",
          );
        }
      });
    });
  }

  document.addEventListener("submit", (evenement) => {
    const formulaire = evenement.target;
    if (!(formulaire instanceof HTMLFormElement)) return;
    let chemin;
    try {
      chemin = new URL(formulaire.action, location.href).pathname;
    } catch (_ignorer) {
      return;
    }
    if (chemin === "/doc" && formulaire === formDoc) {
      const soumetteur = evenement.submitter;
      // « pièces » : envoi ordinaire, qui enregistre puis change de page.
      if (soumetteur && soumetteur.name === "pieces") return;
      evenement.preventDefault();
      const graver = Boolean(
        soumetteur && soumetteur.name === "graver" && soumetteur.value === "1",
      );
      envoyerDocument(graver);
      return;
    }
    if (chemin === "/arreter") {
      evenement.preventDefault();
      const donnees = new FormData(formulaire);
      const params = new URLSearchParams();
      for (const [cle, valeur] of donnees.entries()) {
        if (typeof valeur === "string") params.append(cle, valeur);
      }
      afficherErreur("");
      if (messageDoc && messageDoc.textContent === MESSAGE_ATTENTE) {
        afficherMessageDoc("");
      }
      etatAuto = reduireAuto(etatAuto, { type: "arreter" }).etat;
      programmerAuto();
      fetch(formulaire.action, {
        method: "POST",
        headers: {
          "Content-Type": "application/x-www-form-urlencoded;charset=UTF-8",
          "X-Scriptorium": "1",
        },
        body: params.toString(),
        credentials: "same-origin",
      })
        .then(async (reponse) => {
          if (!reponse.ok) {
            let message =
              "Échec de la demande (code " + reponse.status + ").";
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
            afficherErreur(message);
            return;
          }
          await demanderRafraichissement();
        })
        .catch((erreur) => {
          afficherErreur(
            "Demande impossible : " +
              (erreur && erreur.message ? erreur.message : String(erreur)),
          );
        });
    }
  });

  document.addEventListener("keydown", (evenement) => {
    if (evenement.defaultPrevented) return;
    if (!(evenement.ctrlKey || evenement.metaKey) || evenement.altKey) return;
    const cible = evenement.target;
    if (cible && cible.closest && cible.closest(".cm-editor")) return;
    if (evenement.key === "Enter") {
      evenement.preventDefault();
      envoyerDocument(true);
    } else if (evenement.key === "s" || evenement.key === "S") {
      evenement.preventDefault();
      envoyerDocument(false);
    }
  });

  window.scriptoriumDocument = {
    enregistrer: (graver) => envoyerDocument(Boolean(graver)),
  };
}

function initialiserPage() {
  initialiserPanneaux();
  initialiserDocument();
  initialiserAfficheur();
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", initialiserPage);
} else {
  initialiserPage();
}
