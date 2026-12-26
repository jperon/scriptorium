// Recherche de repères de synchronisation source ↔ PDF (fonctions pures).

// Repère le plus proche avant (ou sur) une ligne, dans le même fichier.
// repères : [{p,x,y,w,h,f,l}]  — renvoie le repère ou null.
export function reperePourLigne(reperes, fichier, ligne) {
  if (!Array.isArray(reperes) || !fichier || !Number.isFinite(ligne)) return null;
  let meilleur = null;
  for (const r of reperes) {
    if (!r || r.f !== fichier || !Number.isFinite(r.l)) continue;
    if (r.l <= ligne) {
      if (!meilleur || r.l > meilleur.l || (r.l === meilleur.l && r.p >= meilleur.p && r.y >= meilleur.y)) {
        meilleur = r;
      }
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
