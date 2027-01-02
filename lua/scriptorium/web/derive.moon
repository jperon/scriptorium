-- Données dérivées d'un document web : <document>/donnees/, liens vers les
-- données d'origine, sauf ce que les réglages changent.
-- Rend { racine, profil, selection }.

systeme = require "scriptorium.systeme"
donnees = require "scriptorium.web.donnees"

local valeur
valeur = (v) ->
  if type(v) == "number"
    return ("%.14g")\format v
  champs = {}
  for cle, x in pairs v
    champs[#champs + 1] = cle .. " = " .. valeur x
  table.sort champs
  "{ " .. table.concat(champs, ", ") .. " }"

-- Champs du profil qui changent, en lignes Lua. Seuls des nombres calculés ici
-- et des noms fixes sont écrits.
changements = (options, profil) ->
  lignes = {}
  poser = (chemin, v) ->
    lignes[#lignes + 1] = "profil." .. chemin .. " = " .. valeur v
  arrondi = (n) ->
    math.floor(n * 1000 + 0.5) / 1000
  m = profil.margins
  marges = { top: options.haut or m.top, bottom: options.bas or m.bottom,
    left: options.gauche or m.left, right: options.droite or m.right }
  if options.haut or options.bas or options.gauche or options.droite
    poser "margins", marges
  largeur, hauteur = donnees.format options, profil
  ancienne = profil.format.height
  if largeur != profil.format.width or hauteur != ancienne
    poser "format", { width: largeur, height: hauteur }
  -- Titre courant et folio sont placés en mm depuis le haut de la page, dans
  -- les marges : ils suivent le bord de page, et rétrécissent avec la marge.
  k = math.min 1, marges.top / m.top
  c = profil.running
  if c and k != 1
    poser "running.top", arrondi c.top * k
    poser "running.bottom", arrondi c.bottom * k
    poser "running.size", arrondi c.size * k
  k = math.min 1, marges.bottom / m.bottom
  f = profil.folio
  if f and (k != 1 or hauteur != ancienne)
    poser "folio.top", arrondi hauteur - (ancienne - f.top) * k
    poser "folio.bottom", arrondi hauteur - (ancienne - f.bottom) * k
    poser "folio.size", arrondi f.size * k
  if options.corps and options.corps != profil.font.size
    r = options.corps / profil.font.size
    poser "font.size", options.corps
    if profil.title
      poser "title.size", arrondi profil.title.size * r
    titres = (profil.livre or {}).titres or {}
    for _, niveau in ipairs { "section", "mois", "jour", "date" }
      if titres[niveau]
        poser "livre.titres." .. niveau .. ".size", arrondi titres[niveau].size * r
    for _, niveau in ipairs { "title", "section", "month", "day", "entry", "part" }
      if (profil.index or {})[niveau]
        poser "index." .. niveau .. ".size", arrondi profil.index[niveau].size * r
  if options.notation and options.notation != 100
    for _, cle in ipairs { "staffsize", "textscale" }
      poser "gabc." .. cle, arrondi profil.gabc[cle] * options.notation / 100
  lignes

-- Retire de l'ordo les pièces exclues, puis les renvois vers une pièce qui n'y
-- est plus (la pièce est alors gravée à sa première occurrence).
elaguer = (ordo, exclues) ->
  _, jours = donnees.index ordo
  for cle, rangs in pairs exclues
    j = jours[cle]
    if j
      hors = {}
      for _, rang in ipairs rangs
        hors[rang] = true
      gardees = {}
      for rang, partie in ipairs j.jour.parts or {}
        unless hors[rang]
          gardees[#gardees + 1] = partie
      j.jour.parts = gardees
  for _, j in pairs jours
    for _, partie in ipairs j.jour.parts or {}
      cible = partie.renvoi and jours[partie.renvoi]
      if cible
        presente = false
        for _, p in ipairs cible.jour.parts or {}
          presente = presente or p.id == partie.id
        unless presente
          partie.renvoi = nil

(racine, dossier, reglages) ->
  derive = dossier .. "/donnees"
  lien = (chemin) ->
    cible = derive .. "/" .. chemin
    unix.unlink cible
    source = unix.realpath donnees.chemin_donnee(racine, chemin)
    if source
      assert systeme.relier source, cible
  assert unix.makedirs derive .. "/ordo"
  assert unix.makedirs derive .. "/profils"
  for _, chemin in ipairs { "cache", "ressources", "polices", "ordo/periodes.lua",
    "ordo/tons-psaume.lua", "ordo/ordo.lua" }
    lien chemin
  ordo = donnees.ordo racine
  selection = donnees.selection ordo, reglages
  if next reglages.exclues
    elaguer ordo, reglages.exclues
    unix.unlink derive .. "/ordo/ordo.lua"
    donnees.ecrire derive .. "/ordo/ordo.lua", "return " .. assert(EncodeLua(ordo)) .. "\n"
  -- Profil dérivé : le texte d'origine, puis les seuls champs qui changent.
  nom = reglages.profil
  lignes = changements reglages.options, donnees.profil racine, nom
  if #lignes == 0
    lien "profils/" .. nom .. ".lua"
  else
    original = donnees.lire donnees.chemin_donnee(racine, "profils/" .. nom .. ".lua")
    nom = nom .. "-web"
    donnees.ecrire derive .. "/profils/" .. nom .. ".lua",
      "-- Profil dérivé de " .. reglages.profil .. " par scriptorium.com web.\nlocal profil = (function ()\n" .. original .. "\nend)()\n" .. table.concat(lignes, "\n") .. "\nreturn profil\n"
  {
    racine: derive,
    profil: nom,
    selection: selection,
  }
