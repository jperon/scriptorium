// La barre d'insertion : une ligne de boutons au-dessus de l'éditeur, parcourue
// aux flèches (un seul arrêt de tabulation).
import { IMAGES } from "./insertion.js";

// [action, libellé, info-bulle]
const BOUTONS = [
  ["titre", "Titre", "Titre centré"],
  ["gras", "G", "Gras"],
  ["italique", "I", "Italique"],
  ["rouge", "Rouge", "Texte en rouge"],
  ["chant", "Chant", "Chant grégorien (bloc GABC)"],
  ["musique", "Musique", "Musique (bloc LilyPond)"],
  ["image", "Image", "Insérer une image jointe"],
  ["saut", "Saut", "Saut de page"],
];

function bouton(libelle, titre) {
  const b = document.createElement("button");
  b.type = "button";
  b.textContent = libelle;
  b.title = titre;
  b.setAttribute("aria-label", titre);
  return b;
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

  const boutons = BOUTONS.map(([action, libelle, titre], rang) => {
    const b = bouton(libelle, titre);
    b.dataset.action = action;
    b.tabIndex = rang === 0 ? 0 : -1;
    b.addEventListener("click", () => {
      if (action !== "image") {
        fermer();
        inserer(action);
      } else if (!images.length) {
        inviter();
      } else if (choix.hidden) {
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
    const b = bouton(fichier, `Insérer ${fichier}`);
    b.addEventListener("click", () => {
      fermer();
      inserer("image", fichier);
    });
    choix.appendChild(b);
  }

  if (opt.partition) {
    const b = bouton("Nouvelle partition", "Créer une partition et l’insérer");
    b.dataset.action = "partition";
    b.tabIndex = -1;
    b.addEventListener("click", () => { fermer(); opt.partition(); });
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
    }
  });
  return enveloppe;
}
