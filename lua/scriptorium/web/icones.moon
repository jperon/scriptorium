-- Icônes des boutons : l'icône seule s'affiche, le libellé passe en infobulle
-- (après une explication éventuelle) et en aria-label.

h = require "scriptorium.web.html"

ICONES = {
  enregistrer: { "💾", "Enregistrer" },
  enregistrer_graver: { "🖨", "Enregistrer et graver" },
  graver: { "🖨", "Graver" },
  arreter: { "⏹", "Arrêter" },
  plan: { "🗂", "Plan" },
  saisie: { "✏", "Saisie" },
  apercu: { "👁", "Aperçu" },
  afficher_apercu: { "👁", "Afficher l'aperçu" },
  largeur: { "↔", "Largeur" },
  page_entiere: { "⛶", "Page entière" },
  repartir: { "✂", "Répartir en parties" },
  envoyer: { "📤", "Envoyer" },
  refaire: { "📑", "Nouveau document à modèle avec les mêmes choix" },
  revenir: { "↩", "Revenir à cette version" },
  quitter: { "⏻", "Quitter" },
  confirmer_quitter: { "⏻", "Arrêter la gravure et quitter" },
  renommer: { "✏", "Renommer" },
  dupliquer: { "⧉", "Dupliquer" },
  corbeille: { "🗑", "Mettre à la corbeille" },
  confirmer_corbeille: { "🗑", "Mettre à la corbeille" },
  creer: { "➕", "Créer" },
  creer_document: { "➕", "Créer le document" },
  enregistrer_choix: { "💾", "Enregistrer les choix" },
  ajouter: { "➕", "Ajouter" },
  retirer: { "🗑", "Retirer" },
  annuler: { "✖", "Annuler" },
  recuperer_gregobase: { "⬇", "Récupérer depuis GregoBase" },
  corriger_gregobase: { "📝", "Corriger sur GregoBase" },
  actualiser_gregobase: { "🔄", "Actualiser les GABC depuis GregoBase" },
  comparer_gregobase: { "🔍", "Comparer avec GregoBase" },
  enregistrer_coches: { "💾", "Enregistrer les chants cochés" },
  ouvrir: { "📂", "Ouvrir" },
  continuer: { "📂", "Continuer" },
  pdf: { "📄", "PDF" },
  nouveau_document: { "➕", "Nouveau document" },
  suivi: { "🔁", "Suivi" },
  commencer_suivi: { "🔁", "Commencer le suivi" },
  confirmer_gravure: { "✔", "J’ai confiance : graver" },
  enregistrer_reglages: { "💾", "Enregistrer les réglages" },
}

M = { ICONES: ICONES }

-- attributs.title, s'il existe, est l'explication gardée après le libellé ;
-- avec_libelle garde le libellé visible à côté de l'icône (actions risquées).
element = (balise, cle, attributs) ->
  entree = ICONES[cle]
  error "Icône inconnue : #{cle}" unless entree
  icone, libelle = entree[1], entree[2]
  attrs = {}
  if attributs
    for k, v in pairs attributs
      attrs[k] = v
  explication = attrs.title
  attrs.title = explication and "#{libelle} — #{explication}" or libelle
  attrs["aria-label"] = libelle
  avec_libelle = attrs.avec_libelle
  attrs.avec_libelle = nil
  if avec_libelle
    return h[balise](attrs, icone .. " " .. libelle)
  attrs.class = attrs.class and "#{attrs.class} icone" or "icone"
  h[balise](attrs, icone)

M.bouton = (cle, attributs) -> element("button", cle, attributs)

-- Lien présenté comme un bouton.
M.lien = (cle, attributs) ->
  attributs.class = "bouton"
  element("a", cle, attributs)

M
