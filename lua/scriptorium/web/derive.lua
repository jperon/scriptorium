-- Données dérivées d'un document web : <document>/donnees/, liens vers les
-- données d'origine, sauf ce que les réglages changent.
-- Rend { racine, profil, selection }.

local donnees = require("scriptorium.web.donnees")

local function valeur (v)
  if type(v) == "number" then
    return ("%.14g"):format(v)
  end
  local champs = {}
  for cle, x in pairs(v) do
    champs[#champs + 1] = cle .. " = " .. valeur(x)
  end
  table.sort(champs)
  return "{ " .. table.concat(champs, ", ") .. " }"
end

-- Champs du profil qui changent, en lignes Lua. Seuls des nombres calculés ici
-- et des noms fixes sont écrits.
local function changements (options, profil)
  local lignes = {}
  local function poser (chemin, v)
    lignes[#lignes + 1] = "profil." .. chemin .. " = " .. valeur(v)
  end
  local function arrondi (n)
    return math.floor(n * 1000 + 0.5) / 1000
  end
  local m = profil.margins
  local marges = { top = options.haut or m.top, bottom = options.bas or m.bottom,
    left = options.gauche or m.left, right = options.droite or m.right }
  if options.haut or options.bas or options.gauche or options.droite then
    poser("margins", marges)
  end
  local largeur, hauteur = donnees.format(options, profil)
  local ancienne = profil.format.height
  if largeur ~= profil.format.width or hauteur ~= ancienne then
    poser("format", { width = largeur, height = hauteur })
  end
  -- Titre courant et folio sont placés en mm depuis le haut de la page, dans
  -- les marges : ils suivent le bord de page, et rétrécissent avec la marge.
  local k = math.min(1, marges.top / m.top)
  local c = profil.running
  if c and k ~= 1 then
    poser("running.top", arrondi(c.top * k))
    poser("running.bottom", arrondi(c.bottom * k))
    poser("running.size", arrondi(c.size * k))
  end
  k = math.min(1, marges.bottom / m.bottom)
  local f = profil.folio
  if f and (k ~= 1 or hauteur ~= ancienne) then
    poser("folio.top", arrondi(hauteur - (ancienne - f.top) * k))
    poser("folio.bottom", arrondi(hauteur - (ancienne - f.bottom) * k))
    poser("folio.size", arrondi(f.size * k))
  end
  if options.corps and options.corps ~= profil.font.size then
    local r = options.corps / profil.font.size
    poser("font.size", options.corps)
    if profil.title then
      poser("title.size", arrondi(profil.title.size * r))
    end
    local titres = (profil.livre or {}).titres or {}
    for _, niveau in ipairs({ "section", "mois", "jour", "date" }) do
      if titres[niveau] then
        poser("livre.titres." .. niveau .. ".size", arrondi(titres[niveau].size * r))
      end
    end
    for _, niveau in ipairs({ "title", "section", "month", "day", "entry", "part" }) do
      if (profil.index or {})[niveau] then
        poser("index." .. niveau .. ".size", arrondi(profil.index[niveau].size * r))
      end
    end
  end
  if options.notation and options.notation ~= 100 then
    for _, cle in ipairs({ "staffsize", "textscale" }) do
      poser("gabc." .. cle, arrondi(profil.gabc[cle] * options.notation / 100))
    end
  end
  return lignes
end

-- Retire de l'ordo les pièces exclues, puis les renvois vers une pièce qui n'y
-- est plus (la pièce est alors gravée à sa première occurrence).
local function elaguer (ordo, exclues)
  local _, jours = donnees.index(ordo)
  for cle, rangs in pairs(exclues) do
    local j = jours[cle]
    if j then
      local hors = {}
      for _, rang in ipairs(rangs) do
        hors[rang] = true
      end
      local gardees = {}
      for rang, partie in ipairs(j.jour.parts or {}) do
        if not hors[rang] then
          gardees[#gardees + 1] = partie
        end
      end
      j.jour.parts = gardees
    end
  end
  for _, j in pairs(jours) do
    for _, partie in ipairs(j.jour.parts or {}) do
      local cible = partie.renvoi and jours[partie.renvoi]
      if cible then
        local presente = false
        for _, p in ipairs(cible.jour.parts or {}) do
          presente = presente or p.id == partie.id
        end
        if not presente then
          partie.renvoi = nil
        end
      end
    end
  end
end

return function (racine, dossier, reglages)
  local derive = dossier .. "/donnees"
  local function lien (chemin)
    local cible = derive .. "/" .. chemin
    unix.unlink(cible)
    local source = unix.realpath(racine .. "/" .. chemin)
    if source then
      assert(unix.symlink(source, cible))
    end
  end
  assert(unix.makedirs(derive .. "/ordo"))
  assert(unix.makedirs(derive .. "/profils"))
  for _, chemin in ipairs({ "cache", "ressources", "polices", "ordo/periodes.lua",
    "ordo/tons-psaume.lua", "ordo/ordo.lua" }) do
    lien(chemin)
  end
  local ordo = donnees.ordo(racine)
  local selection = donnees.selection(ordo, reglages)
  if next(reglages.exclues) then
    elaguer(ordo, reglages.exclues)
    unix.unlink(derive .. "/ordo/ordo.lua")
    donnees.ecrire(derive .. "/ordo/ordo.lua", "return " .. assert(EncodeLua(ordo)) .. "\n")
  end
  -- Profil dérivé : le texte d'origine, puis les seuls champs qui changent.
  local nom = reglages.profil
  local lignes = changements(reglages.options, donnees.profil(racine, nom))
  if #lignes == 0 then
    lien("profils/" .. nom .. ".lua")
  else
    local original = donnees.lire(racine .. "/profils/" .. nom .. ".lua")
    nom = nom .. "-web"
    donnees.ecrire(derive .. "/profils/" .. nom .. ".lua",
      "-- Profil dérivé de " .. reglages.profil .. " par scriptorium.com web.\nlocal profil = (function ()\n"
      .. original .. "\nend)()\n" .. table.concat(lignes, "\n") .. "\nreturn profil\n")
  end
  return {
    racine = derive,
    profil = nom,
    selection = selection,
  }
end
