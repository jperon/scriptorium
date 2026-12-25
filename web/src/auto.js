// Automate pur de la gravure automatique : anti-rebond de 1,5 s après la
// dernière frappe, attente de la fin d'une gravure en cours et jamais deux
// gravures lancées pour le même texte.
export const DELAI_AUTO = 1500;

export function creerEtatAuto() {
  return {
    echeance: null,
    textePlanifie: null,
    gravureEnCours: false,
    gravureTexte: null,
    attenteTexte: null,
    attenteManuelle: false,
    dernierLance: null,
  };
}

// Rend { etat, actions } ; une action est { type: "graver", texte }.
export function reduireAuto(etatInitial, evenement, delai = DELAI_AUTO) {
  const etat = { ...etatInitial };
  const actions = [];
  switch (evenement.type) {
    case "frappe": {
      etat.attenteTexte = null;
      etat.attenteManuelle = false;
      if (!evenement.actif) {
        etat.echeance = null;
        etat.textePlanifie = null;
        break;
      }
      etat.echeance = evenement.maintenant + delai;
      etat.textePlanifie = evenement.texte;
      break;
    }
    case "desactiver": {
      etat.echeance = null;
      etat.textePlanifie = null;
      etat.attenteTexte = null;
      etat.attenteManuelle = false;
      break;
    }
    case "echeance": {
      if (etat.echeance === null) break;
      if (evenement.maintenant < etat.echeance) break;
      const texte = etat.textePlanifie;
      etat.echeance = null;
      etat.textePlanifie = null;
      if (texte === null || texte === undefined) break;
      if (etat.gravureEnCours) {
        if (texte !== etat.gravureTexte) {
          etat.attenteTexte = texte;
          etat.attenteManuelle = false;
        }
        break;
      }
      if (texte === etat.dernierLance) break;
      etat.gravureEnCours = true;
      etat.gravureTexte = texte;
      etat.dernierLance = texte;
      etat.attenteTexte = null;
      etat.attenteManuelle = false;
      actions.push({ type: "graver", texte });
      break;
    }
    case "debut-gravure": {
      if (!etat.gravureEnCours) {
        etat.gravureEnCours = true;
        etat.gravureTexte = null;
      }
      break;
    }
    case "gravure-manuelle": {
      const texte = evenement.texte ?? null;
      if (etat.textePlanifie !== null && etat.textePlanifie === texte) {
        etat.echeance = null;
        etat.textePlanifie = null;
      }
      if (evenement.enAttente) {
        // Une gravure tourne déjà : le texte enregistré attend son tour.
        if (texte !== null) {
          if (texte === etat.dernierLance) {
            etat.attenteTexte = null;
            etat.attenteManuelle = false;
          } else if (etat.attenteTexte !== texte) {
            etat.attenteTexte = texte;
            etat.attenteManuelle = evenement.auto !== true;
          }
        }
        break;
      }
      if (etat.attenteTexte === texte) {
        etat.attenteTexte = null;
        etat.attenteManuelle = false;
      }
      etat.gravureEnCours = true;
      etat.gravureTexte = texte;
      if (texte !== null) {
        etat.dernierLance = texte;
      }
      break;
    }
    case "arreter": {
      // Arrêter annule la demande manuelle en attente ; une attente décidée
      // par la gravure automatique suit ses propres règles.
      if (etat.attenteManuelle) {
        etat.attenteTexte = null;
        etat.attenteManuelle = false;
      }
      break;
    }
    case "fin-gravure": {
      etat.gravureEnCours = false;
      etat.gravureTexte = null;
      const attente = etat.attenteTexte;
      etat.attenteTexte = null;
      etat.attenteManuelle = false;
      if (
        attente !== null &&
        attente !== undefined &&
        attente !== etat.dernierLance
      ) {
        etat.gravureEnCours = true;
        etat.gravureTexte = attente;
        etat.dernierLance = attente;
        actions.push({ type: "graver", texte: attente });
      }
      break;
    }
    default:
      break;
  }
  return { etat, actions };
}

export function prochaineEcheance(etat) {
  return etat.echeance;
}
