// La barre d'insertion : une ligne de boutons au-dessus de l'éditeur, parcourue
// aux flèches (un seul arrêt de tabulation).
import { ICONES, habiller } from "./icones.js";
import { IMAGES } from "./insertion.js";

// [action, clé d'icône, explication]
const BOUTONS = [
  ["titre", "titre", "Titre centré"],
  ["gras", "gras"],
  ["italique", "italique"],
  ["rouge", "rouge", "Texte en rouge"],
  ["chant", "chant", "Chant grégorien (bloc GABC)"],
  ["musique", "musique", "Musique (bloc LilyPond)"],
  ["image", "image", "Insérer une image jointe"],
  ["saut", "saut", "Saut de page"],
];

function bouton(cle, explication) {
  const b = document.createElement("button");
  b.type = "button";
  const { icone, libelle } = ICONES[cle];
  return habiller(b, icone, libelle, explication);
}

// Sans image jointe : montrer le champ d'envoi.
function inviter() {
  const champ = document.getElementById("fichier");
  const message = document.getElementById("message-document");
  if (champ) {
    champ.closest("details").open = true;
    champ.focus();
  }
  if (message) {
    message.textContent = "Joignez d'abord une image, puis cliquez « Image ».";
  }
}

export function creerBarre(fichiers, inserer, options) {
  const opt = options || {};
  const enveloppe = document.createElement("div");
  enveloppe.className = "barre-insertion";
  const barre = document.createElement("div");
  barre.setAttribute("role", "toolbar");
  barre.setAttribute("aria-label", "Insertion");
  const choix = document.createElement("div");
  choix.className = "choix-image";
  choix.hidden = true;
  choix.setAttribute("role", "group");
  choix.setAttribute("aria-label", "Images jointes");
  enveloppe.append(barre, choix);

  const images = fichiers.filter((f) => IMAGES.test(f));
  let declencheur;
  const fermer = () => {
    choix.hidden = true;
    declencheur.setAttribute("aria-expanded", "false");
  };

  const boutons = BOUTONS.map(([action, cle, explication], rang) => {
    const b = bouton(cle, explication);
    b.dataset.action = action;
    b.tabIndex = rang === 0 ? 0 : -1;
    b.addEventListener("click", () => {
      if (action !== "image") {
        fermer();
        fermerPartition();
        inserer(action);
      } else if (!images.length) {
        fermerPartition();
        inviter();
      } else if (choix.hidden) {
        fermerPartition();
        choix.hidden = false;
        b.setAttribute("aria-expanded", "true");
        choix.firstChild.focus();
      } else {
        fermer();
      }
    });
    barre.appendChild(b);
    return b;
  });
  declencheur = boutons.find((b) => b.dataset.action === "image");
  declencheur.setAttribute("aria-expanded", "false");

  for (const fichier of images) {
    // Le nom du fichier reste visible : l'aide invite à cliquer sur ce nom.
    const b = document.createElement("button");
    b.type = "button";
    b.textContent = `${ICONES.image.icone} ${fichier}`;
    b.title = `Insérer ${fichier}`;
    b.setAttribute("aria-label", `Insérer ${fichier}`);
    b.addEventListener("click", () => {
      fermer();
      inserer("image", fichier);
    });
    choix.appendChild(b);
  }

  let fermerPartition = () => {};
  if (opt.creerPartition) {
    const panneau = document.createElement("div");
    panneau.className = "choix-image";
    panneau.hidden = true;
    panneau.setAttribute("role", "group");
    panneau.setAttribute("aria-label", "Nouvelle partition");
    const etiquetteType = document.createElement("span");
    etiquetteType.textContent = "Type : ";
    const type = document.createElement("select");
    type.setAttribute("aria-label", "Type de partition");
    const optG = document.createElement("option");
    optG.value = "gabc";
    optG.textContent = "Chant grégorien";
    const optL = document.createElement("option");
    optL.value = "ly";
    optL.textContent = "Notation moderne";
    type.append(optG, optL);
    const titre = document.createElement("input");
    titre.type = "text";
    titre.placeholder = "Titre (optionnel)";
    titre.setAttribute("aria-label", "Titre de la partition");
    const creer = bouton("creer", "Créer la partition");
    const annuler = bouton("annuler");
    panneau.append(etiquetteType, type, titre, creer, annuler);
    enveloppe.appendChild(panneau);

    const b = bouton("partition", "Créer une partition et l’insérer");
    b.dataset.action = "partition";
    b.tabIndex = -1;
    b.setAttribute("aria-expanded", "false");
    fermerPartition = () => {
      panneau.hidden = true;
      b.setAttribute("aria-expanded", "false");
    };
    b.addEventListener("click", () => {
      fermer();
      if (panneau.hidden) {
        panneau.hidden = false;
        b.setAttribute("aria-expanded", "true");
        type.focus();
      } else {
        fermerPartition();
      }
    });
    const lancer = () => {
      const valeurType = type.value;
      const valeurTitre = titre.value;
      fermerPartition();
      opt.creerPartition({ type: valeurType, titre: valeurTitre });
    };
    creer.addEventListener("click", lancer);
    annuler.addEventListener("click", () => {
      fermerPartition();
      b.focus();
    });
    panneau.addEventListener("keydown", (e) => {
      if (e.key === "Escape") {
        e.preventDefault();
        fermerPartition();
        b.focus();
      } else if (e.key === "Enter" && e.target !== annuler) {
        e.preventDefault();
        lancer();
      }
    });
    barre.appendChild(b);
    boutons.push(b);
  }

  barre.addEventListener("keydown", (e) => {
    const i = boutons.indexOf(e.target);
    const pas = { ArrowRight: 1, ArrowLeft: -1 }[e.key];
    let j = null;
    if (pas) {
      j = (i + pas + boutons.length) % boutons.length;
    } else if (e.key === "Home") {
      j = 0;
    } else if (e.key === "End") {
      j = boutons.length - 1;
    }
    if (i < 0 || j === null) {
      return;
    }
    e.preventDefault();
    boutons[i].tabIndex = -1;
    boutons[j].tabIndex = 0;
    boutons[j].focus();
  });
  enveloppe.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && !choix.hidden) {
      fermer();
      declencheur.focus();
    }
  });
  enveloppe.addEventListener("focusout", (e) => {
    if (!enveloppe.contains(e.relatedTarget)) {
      fermer();
      fermerPartition();
    }
  });
  return enveloppe;
}
