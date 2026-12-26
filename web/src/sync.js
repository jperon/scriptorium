// Recherche de repères de synchronisation source ↔ PDF (fonctions pures).

function avant(a, b) {
  if (a.p !== b.p) return a.p < b.p;
  if (a.y !== b.y) return a.y < b.y;
  return (a.x || 0) < (b.x || 0);
}

// Premier repère d'un fichier (ordre de lecture : page, puis y, puis x).
export function premierRepereFichier(reperes, fichier) {
  if (!Array.isArray(reperes) || !fichier) return null;
  let meilleur = null;
  for (const r of reperes) {
    if (!r || r.f !== fichier || !Number.isFinite(r.p)) continue;
    if (!meilleur || avant(r, meilleur)) meilleur = r;
  }
  return meilleur;
}

// Nom du fichier inclus sur une ligne de source SILE (\include[src=...]), ou null.
export function fichierInclus(ligneTexte) {
  if (typeof ligneTexte !== "string") return null;
  const m = ligneTexte.match(/\\include\b[^\]]*\bsrc\s*=\s*["']?([^"'\],\s}]+)/);
  return m ? m[1] : null;
}

// Repère le plus proche d'une ligne dans le même fichier.
// Prend le premier repère (page puis y) de la plus grande ligne <= ligne
// demandée ; si aucune n'est avant, le premier repère de la plus petite ligne
// suivante.
export function reperePourLigne(reperes, fichier, ligne) {
  if (!Array.isArray(reperes) || !fichier || !Number.isFinite(ligne)) return null;
  let cible = null;
  let suivante = null;
  for (const r of reperes) {
    if (!r || r.f !== fichier || !Number.isFinite(r.l)) continue;
    if (r.l <= ligne) {
      if (cible === null || r.l > cible) cible = r.l;
    } else if (suivante === null || r.l < suivante) {
      suivante = r.l;
    }
  }
  const ligneCible = cible !== null ? cible : suivante;
  if (ligneCible === null) return null;
  let meilleur = null;
  for (const r of reperes) {
    if (!r || r.f !== fichier || r.l !== ligneCible) continue;
    if (!meilleur || avant(r, meilleur)) meilleur = r;
  }
  return meilleur;
}

export function premierRepereDescendants(reperes, fichier) {
  if (!Array.isArray(reperes) || typeof fichier !== "string") return null;
  const m = fichier.match(/^(.*)\.sil$/);
  if (!m) return null;
  const prefixe = m[1] + "/";
  let meilleur = null;
  for (const r of reperes) {
    if (!r || typeof r.f !== "string" || !r.f.startsWith(prefixe) || !Number.isFinite(r.p)) continue;
    if (!meilleur || avant(r, meilleur)) meilleur = r;
  }
  return meilleur;
}

// Repère visé par un clic sur une ligne de source.
// Une ligne d'inclusion vise d'abord le premier repère du fichier inclus, puis
// le premier repère de ses descendants (dossier de même nom), puis à défaut le
// comportement habituel. Une ligne sans repère d'un fichier qui n'en a aucun
// en propre vise le premier repère de ses descendants.
export function reperePourClic(reperes, fichier, ligne, texteLigne) {
  if (!Array.isArray(reperes) || !fichier || !Number.isFinite(ligne)) return null;
  if (texteLigne) {
    const inclus = fichierInclus(texteLigne);
    if (inclus) {
      return (
        premierRepereFichier(reperes, inclus) ||
        premierRepereDescendants(reperes, inclus) ||
        reperePourLigne(reperes, fichier, ligne)
      );
    }
  }
  const repere = reperePourLigne(reperes, fichier, ligne);
  if (repere) return repere;
  return premierRepereDescendants(reperes, fichier);
}

// Repère d'une partition ouverte : parmi les citations {f,l} du document entier,
// garde la citation dont le repère a la plus grande hauteur (pièce gravée, pas
// un renvoi) ; à égalité, la première page.
export function reperePourPartition(reperes, citations) {
  if (!Array.isArray(reperes) || !Array.isArray(citations)) return null;
  let meilleur = null;
  let meilleurH = -Infinity;
  let meilleurP = Infinity;
  for (const c of citations) {
    if (!c || typeof c.f !== "string" || !Number.isFinite(c.l)) continue;
    let rep = null;
    let maxH = 0;
    for (const r of reperes) {
      if (!r || r.f !== c.f || r.l !== c.l || !Number.isFinite(r.p)) continue;
      if (!rep || avant(r, rep)) rep = r;
      const h = Number.isFinite(r.h) ? r.h : 0;
      if (h > maxH) maxH = h;
    }
    if (!rep) continue;
    const p = rep.p;
    if (!meilleur || maxH > meilleurH || (maxH === meilleurH && p < meilleurP)) {
      meilleur = rep;
      meilleurH = maxH;
      meilleurP = p;
    }
  }
  return meilleur;
}

// Repère sous un point du PDF (page 1-based, coordonnées en points, origine en haut).
// Prend le repère dont le rectangle contient le point ; à défaut le plus proche
// sur la même page par distance verticale au centre.
export function reperePourPoint(reperes, page, x, y) {
  if (!Array.isArray(reperes) || !Number.isFinite(page)) return null;
  let meilleur = null;
  let meilleureDistance = Infinity;
  for (const r of reperes) {
    if (!r || r.p !== page) continue;
    const rx = Number.isFinite(r.x) ? r.x : 0;
    const ry = Number.isFinite(r.y) ? r.y : 0;
    const rw = Number.isFinite(r.w) && r.w > 0 ? r.w : 10000;
    const rh = Number.isFinite(r.h) && r.h > 0 ? r.h : 0;
    if (x >= rx && x <= rx + rw && y >= ry && y <= ry + rh) {
      // un repère qui contient le point gagne sur une simple proximité
      const hMeilleur = meilleur && Number.isFinite(meilleur.h) ? meilleur.h : Infinity;
      if (!meilleur || meilleureDistance !== -1 || rh < hMeilleur) {
        meilleur = r;
        meilleureDistance = -1;
      }
      continue;
    }
    if (meilleureDistance === -1) continue;
    const cy = ry + rh / 2;
    const d = Math.abs(y - cy);
    if (d < meilleureDistance) {
      meilleureDistance = d;
      meilleur = r;
    }
  }
  return meilleur;
}
