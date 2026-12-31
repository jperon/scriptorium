// Afficheur PDF de l'interface web : PDF.js embarqué (/pdf.worker.js), un
// défilement continu dont seules les pages proches de la vue sont dessinées,
// avec conservation de la page, de la position et du zoom au rechargement.
import * as pdfjs from "pdfjs-dist/build/pdf.mjs";
import { creerEtatAuto, prochaineEcheance, reduireAuto } from "./auto.js";
import {
  LARGEUR_SAISIE,
  chargementActuel,
  commencerChargement,
  defilementPourPosition,
  pageCourante,
  pagesVisibles,
  positionDepuisDefilement,
} from "./calcul.js";
import { premierRepereDescendants, premierRepereFichier, reperePourClic, reperePourPartition, reperePourPoint } from "./sync.js";
import { initialiserSeparateur } from "./arbre.js";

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
  let modeCharge = null;
  let chargementId = 0;
  let tachePdfEnCours = null;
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
  let reperes = [];
  let surbrillance = null;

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

  const modeApercu = () => racine.dataset.apercuMode || "partie";

  const estPartition = (chemin) =>
    typeof chemin === "string" && (/\.gabc$/.test(chemin) || /\.ly$/.test(chemin) || /\.ily$/.test(chemin));

  const citationsPartition = () => {
    try {
      const v = JSON.parse(racine.dataset.citations || "[]");
      return Array.isArray(v) ? v : [];
    } catch (_e) {
      return [];
    }
  };

  const chargerReperes = async () => {
    if (!nom) { return []; }
    const partie = racine.dataset.partie || "";
    let url = "/sync?nom=" + encodeURIComponent(nom);
    if (partie) url += "&partie=" + encodeURIComponent(partie);
    if (partie && modeApercu() === "maitre") url += "&apercu=maitre";
    try {
      const r = await fetch(url, { headers: { Accept: "application/json" }, credentials: "same-origin" });
      if (!r.ok) { return []; }
      const d = await r.json();
      return Array.isArray(d) ? d : [];
    } catch (_e) {
      return [];
    }
  };

  const montrerAvis = (texte) => {
    const el = document.getElementById("apercu-avis");
    if (!el) return;
    el.textContent = texte || "";
    el.hidden = !texte;
    if (texte) {
      clearTimeout(el._timer);
      el._timer = setTimeout(() => { el.hidden = true; }, 3200);
    }
  };

  const montrerSurbrillance = (pageIndex, y, h) => {
    if (surbrillance) { surbrillance.remove(); surbrillance = null; }
    const boite = boites[pageIndex];
    if (!boite) return;
    const el = document.createElement("div");
    el.className = "sync-surbrillance";
    el.style.left = "0";
    el.style.right = "0";
    el.style.top = (y * echelle) + "px";
    el.style.height = Math.max(4, h * echelle) + "px";
    boite.appendChild(el);
    surbrillance = el;
    setTimeout(() => { if (surbrillance === el) { el.remove(); surbrillance = null; } }, 1800);
  };

  const allerAuRepere = (repere) => {
    if (!repere || !pdf) return false;
    const index = Math.max(0, Math.min(total - 1, (repere.p || 1) - 1));
    const y = Number.isFinite(repere.y) ? repere.y : 0;
    const h = Number.isFinite(repere.h) ? repere.h : 12;
    const marge = Math.max(40, (defilement.clientHeight || 200) / 3);
    let haut = 0;
    for (let i = 0; i < index; i++) haut += (hauteurs[i] || 0);
    defilement.scrollTop = Math.max(0, haut + y * echelle - marge);
    pageAffichee = index;
    majPageAffichee();
    mettreAJour(false);
    // Le surlignage est posé après la mise à jour (la boîte existe).
    montrerSurbrillance(index, y, h);
    return true;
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
          contexte.fillStyle =
            getComputedStyle(document.documentElement)
              .getPropertyValue("--papier")
              .trim() || "white";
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

  const allerALigne = (fichier, ligne, texteLigne) => {
    if (!pdf) { montrerAvis("L’aperçu n’est pas encore prêt."); return false; }
    if (estPartition(fichier)) {
      if (modeApercu() !== "maitre") {
        montrerAvis("");
        defilement.scrollTop = 0;
        pageAffichee = 0;
        majPageAffichee();
        mettreAJour(false);
        return true;
      }
      const citations = citationsPartition();
      if (!reperes || reperes.length === 0) { montrerAvis("Aucune correspondance disponible pour ce PDF."); return false; }
      const repere = reperePourPartition(reperes, citations);
      if (!repere) { montrerAvis("Cette partition n’apparaît pas dans cet aperçu."); return false; }
      montrerAvis("");
      return allerAuRepere(repere);
    }
    if (!reperes || reperes.length === 0) { montrerAvis("Aucune correspondance disponible pour ce PDF."); return false; }
    const repere = reperePourClic(reperes, fichier, ligne, texteLigne);
    if (!repere) { montrerAvis("Aucune correspondance trouvée pour cette ligne."); return false; }
    montrerAvis("");
    return allerAuRepere(repere);
  };

  defilement.addEventListener("dblclick", (evenement) => {
    if (!pdf) return;
    if (!reperes || reperes.length === 0) {
      montrerAvis("Aucune correspondance disponible pour ce PDF.");
      return;
    }
    const boite = evenement.target.closest(".apercu-page");
    if (!boite) return;
    const index = Number(boite.dataset.page) - 1;
    if (!Number.isFinite(index) || index < 0) return;
    const rect = boite.getBoundingClientRect();
    const x = (evenement.clientX - rect.left) / echelle;
    const y = (evenement.clientY - rect.top) / echelle;
    const repere = reperePourPoint(reperes, index + 1, x, y);
    if (!repere) {
      montrerAvis("Aucune correspondance trouvée dans le code.");
      return;
    }
    document.dispatchEvent(new CustomEvent("scriptorium-sync-vers-code", { detail: repere }));
  });

  const cleEtat = () => "sync-apercu:" + nom;
  const sauverEtat = () => {
    try {
      sessionStorage.setItem(cleEtat(), JSON.stringify({
        scroll: defilement.scrollTop, mode: modeZoom, echelle,
      }));
    } catch (_e) {}
  };
  const etatSauve = () => {
    try {
      const v = sessionStorage.getItem(cleEtat());
      if (v) { sessionStorage.removeItem(cleEtat()); return JSON.parse(v); }
    } catch (_e) {}
    return null;
  };

  window.scriptoriumSync = window.scriptoriumSync || {};
  window.scriptoriumSync.allerALigne = allerALigne;
  window.scriptoriumSync.reperes = () => reperes;
  window.scriptoriumSync.sauverEtat = sauverEtat;
  window.scriptoriumSync.modeMaitre = () => !!(racine.dataset.partie && modeApercu() === "maitre");

  const chargerDocument = async (conserver) => {
    if (!nom) return;
    const id = commencerChargement(chargementId);
    chargementId = id;
    if (tachePdfEnCours) {
      try { tachePdfEnCours.destroy(); } catch (_e) {}
      tachePdfEnCours = null;
    }
    const partie = racine.dataset.partie || "";
    const fichier = racine.dataset.fichier || "";
    const maitre = partie && modeApercu() === "maitre";
    let url = "/pdf?nom=" + encodeURIComponent(nom);
    if (partie) url += "&partie=" + encodeURIComponent(partie);
    if (fichier) url += "&fichier=" + encodeURIComponent(fichier);
    url += maitre ? "&apercu=maitre" : "&apercu=1";
    if (conserver) {
      url += "&v=" + Date.now();
    }
    afficherMessage("Chargement de l'aperçu…");
    const nouveauxReperes = await chargerReperes();
    if (!chargementActuel(chargementId, id)) return;
    const sauve = (!pdf && !conserver) ? etatSauve() : null;
    // La position ne vaut que pour le même PDF : du livre à une partie, on
    // repart du début.
    const position =
      pdf && conserver && modeCharge === modeApercu()
        ? positionDepuisDefilement(hauteurs, defilement.scrollTop)
        : null;
    const zoom =
      pdf && conserver ? { mode: modeZoom, echelle } : (sauve && sauve.mode ? { mode: sauve.mode, echelle: sauve.echelle } : null);
    let tache = null;
    try {
      tache = pdfjs.getDocument({
        url,
        isEvalSupported: false,
        rangeChunkSize: 65536,
      });
      tachePdfEnCours = tache;
      const documentPdf = await tache.promise;
      if (!chargementActuel(chargementId, id)) { try { tache.destroy(); } catch (_e) {} return; }
      const premiere = await documentPdf.getPage(1);
      if (!chargementActuel(chargementId, id)) { try { documentPdf.destroy(); } catch (_e) {} return; }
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
      reperes = nouveauxReperes;
      pdf = documentPdf;
      modeCharge = modeApercu();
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
      if (sauve && Number.isFinite(sauve.scroll)) {
        defilement.scrollTop = sauve.scroll;
      } else if (position) {
        const page = Math.max(0, Math.min(total - 1, position.page));
        defilement.scrollTop = defilementPourPosition(
          hauteurs,
          page,
          position.fraction,
        );
      } else {
        const partieCible = racine.dataset.partie || "";
        const fichierCible = racine.dataset.fichier || "";
        let repereInitial = null;
        if (modeApercu() === "maitre" && estPartition(fichierCible)) {
          repereInitial = reperePourPartition(nouveauxReperes, citationsPartition());
        } else if (partieCible && modeApercu() === "maitre") {
          repereInitial = premierRepereFichier(nouveauxReperes, partieCible) || premierRepereDescendants(nouveauxReperes, partieCible);
        }
        if (repereInitial) {
          const index = Math.max(0, Math.min(total - 1, (repereInitial.p || 1) - 1));
          const y = Number.isFinite(repereInitial.y) ? repereInitial.y : 0;
          const marge = Math.max(40, (defilement.clientHeight || 200) / 3);
          let haut = 0;
          for (let i = 0; i < index; i++) haut += (hauteurs[i] || 0);
          defilement.scrollTop = Math.max(0, haut + y * echelle - marge);
          pageAffichee = index;
        } else {
          defilement.scrollTop = 0;
        }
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
      if (!chargementActuel(chargementId, id)) {
        if (tache && tache.destroy) { try { tache.destroy(); } catch (_e) {} }
        return;
      }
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
    } finally {
      if (tachePdfEnCours === tache) tachePdfEnCours = null;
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
      "Cliquez sur 🖨 (« Enregistrer et graver ») : votre document apparaîtra ici.",
    );
  }
  return api;
}

function initialiserPanneaux() {
  const disposition = document.getElementById("disposition-document");
  if (!disposition) return;
  const panneaux = disposition.querySelector(".panneaux");
  const zoneEdition =
    disposition.querySelector(".panneaux-edition") || panneaux;
  const separateur = document.getElementById("separateur");
  const panneauSaisie = disposition.querySelector(".panneau-saisie");
  initialiserSeparateur({
    separateur,
    zone: zoneEdition,
    cible: disposition,
    panneau: panneauSaisie,
    variable: "--largeur-saisie",
    cle: "scriptorium.largeur-saisie",
    bornes: LARGEUR_SAISIE,
    texteValeur: (n) => n + " % pour la saisie",
  });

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
  const afficher = document.getElementById("afficher-apercu");
  const majControles = () => {
    const actuel = disposition.dataset.disposition || "normal";
    const masque = actuel === "masque";
    if (bascule) {
      bascule.textContent = "✕";
      bascule.setAttribute("aria-label", "Masquer l'aperçu");
      bascule.setAttribute("title", "Masquer l'aperçu");
      bascule.setAttribute("aria-pressed", "false");
    }
    if (afficher) {
      afficher.hidden = !masque;
      afficher.setAttribute("aria-pressed", masque ? "true" : "false");
    }
    if (agrandir) {
      const agrandi = actuel === "agrandi";
      const libelle = agrandi ? "Réduire l'aperçu" : "Agrandir l'aperçu";
      agrandir.textContent = agrandi ? "⤡" : "⤢";
      agrandir.setAttribute("aria-label", libelle);
      agrandir.setAttribute("title", libelle);
      agrandir.setAttribute("aria-pressed", agrandi ? "true" : "false");
    }
  };
  const basculerApercu = () => {
    disposition.dataset.disposition =
      disposition.dataset.disposition === "masque" ? "normal" : "masque";
    majControles();
  };
  if (bascule) bascule.addEventListener("click", basculerApercu);
  if (afficher) afficher.addEventListener("click", basculerApercu);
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

  let passerAPartieApresGravure = false;

  const basculerApercuVersPartie = () => {
    if (!apercuRacine) return;
    apercuRacine.dataset.apercuMode = "partie";
    const choix = apercuRacine.querySelector(".choix-apercu");
    if (!choix) return;
    const nomDoc = apercuRacine.dataset.nom || "";
    const partieDoc = apercuRacine.dataset.partieDoc || apercuRacine.dataset.partie || "";
    const fichierDoc = apercuRacine.dataset.fichier || "";
    const lienMaitre = choix.querySelector("[data-apercu-choix='maitre']");
    const lienPartie = choix.querySelector("[data-apercu-choix='partie']");
    const libMaitre = (lienMaitre ? lienMaitre.textContent : "") || "Livre entier";
    const libPartie = (lienPartie ? lienPartie.textContent : "") || "Cette partie";
    choix.replaceChildren();
    const hrefBase = "/doc?nom=" + encodeURIComponent(nomDoc)
      + (partieDoc ? "&partie=" + encodeURIComponent(partieDoc) : "")
      + (fichierDoc ? "&fichier=" + encodeURIComponent(fichierDoc) : "");
    const aMaitre = document.createElement("a");
    aMaitre.href = hrefBase + "&apercu=maitre";
    aMaitre.className = "choix-apercu-lien";
    aMaitre.dataset.apercuChoix = "maitre";
    aMaitre.textContent = libMaitre;
    const sep = document.createElement("span");
    sep.className = "choix-apercu-sep";
    sep.setAttribute("aria-hidden", "true");
    sep.textContent = " | ";
    const spanPartie = document.createElement("span");
    spanPartie.className = "choix-apercu-actif";
    spanPartie.dataset.apercuChoix = "partie";
    spanPartie.textContent = libPartie;
    choix.append(aMaitre, sep, spanPartie);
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

  async function empreinteTexte(texte) {
    try {
      const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(texte));
      return Array.from(new Uint8Array(buf)).map((b) => b.toString(16).padStart(2, "0")).join("");
    } catch (_e) {
      return null;
    }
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
            const champEmpreinte = document.getElementById("empreinte-doc");
            if (champEmpreinte) {
              const h = await empreinteTexte(instantane);
              champEmpreinte.value = h || "";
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
      const champEmpreinte = document.getElementById("empreinte-doc");
      if (champEmpreinte) {
        const h = await empreinteTexte(instantane);
        champEmpreinte.value = h || "";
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
      if (messageDoc && etatServeur !== "en-cours"
        && (messageDoc.textContent === "Gravure lancée." || messageDoc.textContent === "Gravure de cette partie…")) {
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
        if (passerAPartieApresGravure) {
          passerAPartieApresGravure = false;
          basculerApercuVersPartie();
        }
        if (window.apercuScriptorium) {
          window.apercuScriptorium.recharger();
        }
      } else if (etatServeur !== "en-cours" && etatServeur !== "fini") {
        gravureAttendue = false;
        passerAPartieApresGravure = false;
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

  const lancerGravurePartieAuto = () => {
    if (!apercuRacine || apercuRacine.dataset.autoGraver !== "1") return;
    apercuRacine.dataset.autoGraver = "";
    const nomDoc = apercuRacine.dataset.nom || "";
    const partieDoc = apercuRacine.dataset.partie || "";
    if (!nomDoc || !partieDoc) return;
    passerAPartieApresGravure = (apercuRacine.dataset.apercuMode === "maitre");
    afficherErreur("");
    afficherMessageDoc("Gravure de cette partie…");
    gravureAttendue = true;
    fetch("/graver?nom=" + encodeURIComponent(nomDoc) + "&partie=" + encodeURIComponent(partieDoc), {
      method: "POST",
      headers: { "X-Scriptorium": "1" },
      credentials: "same-origin",
    })
      .then(async (reponse) => {
        if (!reponse.ok) {
          gravureAttendue = false;
          passerAPartieApresGravure = false;
          if (reponse.status === 409) {
            afficherMessageDoc("");
            await demanderRafraichissement();
            return;
          }
          let message = "La gravure n’a pas pu démarrer.";
          try {
            const texte = await reponse.text();
            const doc = new DOMParser().parseFromString(texte, "text/html");
            const err = doc.querySelector(".erreur");
            if (err && err.textContent.trim()) message = err.textContent.trim();
          } catch (_e) {}
          afficherErreur(message);
          afficherMessageDoc("");
          return;
        }
        await demanderRafraichissement();
      })
      .catch((erreur) => {
        gravureAttendue = false;
        passerAPartieApresGravure = false;
        afficherErreur("La gravure n’a pas pu démarrer : " + (erreur && erreur.message ? erreur.message : String(erreur)));
        afficherMessageDoc("");
      });
  };
  lancerGravurePartieAuto();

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
