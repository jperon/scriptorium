-- Erreur d'une gravure de document libre : traduction en français des cas
-- courants et ligne fautive de document.sil. Rien n'est inventé : sans ligne
-- dans le message de SILE, pas de ligne ; un message inconnu reste tel quel.

local modules = { gabc = "gabc", gabcfile = "gabc", lilypond = "lilypond",
  lilypondfile = "lilypond", color = "color", img = "image", svg = "svg" }

local function commande (nom)
  local texte = "Commande inconnue : « \\" .. nom .. " ». "
  if modules[nom] then
    return texte .. "Ajoutez « \\use[module=packages." .. modules[nom] .. "] » en tête du document."
  end
  return texte .. "Vérifiez son orthographe, ou le « \\use » du module qui la fournit."
end

local function absent (fichier)
  return "Fichier introuvable : « " .. fichier .. " ». Joignez-le au document ou corrigez son nom."
end

local function syntaxe (detail)
  if detail:find("} expected", 1, true) then
    return "Une accolade « { » n'est pas fermée."
  elseif detail:find("Environment mismatch", 1, true) then
    return "Un « \\end » ne correspond pas au « \\begin » ouvert."
  elseif detail:find("never ended", 1, true) then
    return "Un « \\begin » n'a pas son « \\end », ou une accolade « } » est en trop."
  end
  return "Le texte ne peut pas être lu : vérifiez les accolades et les « \\end »."
end

local function partition (bloc)
  local raison = bloc:match("%.ly:%d+:%d+: ([^\n]+)") or bloc:match("scoretk : ([^\n]+)")
  raison = raison and raison:gsub("^[Ee]rreur ?: ", ""):gsub("^error: ", "")
  return "La partition LilyPond est refusée" .. (raison and (" : " .. raison) or ".")
end

-- { motif, traduction(captures) }, essayés dans l'ordre.
local traductions = {
  { "^! Unknown command (%S+)", commande },
  { "%]:%d+: parse error([^\n]*)", syntaxe },
  { "^! Couldn't find file ([^\n]+)", absent },
  { "^! Could not find file '([^\n]+)'", absent },
  { "^! Could not open %a+ file: ([^\n]+)", absent },
  { "^! gabcfile: cannot find '([^\n]+)'", absent },
  { "^! scriptorium: GABC illisible : ([^\n]+)", absent },
  { "^! GABC invalide : ([^\n]+)", function (raison)
    return "Erreur dans un chant grégorien : " .. raison .. "."
  end },
  { "^! LilyPond compilation failed(.*)", partition },
  { "^! Could not parse measurement '([^'\n]*)'", function (mesure)
    return "Mesure non comprise : « " .. mesure .. " » (exemples : 12pt, 5mm)."
  end },
  { "titre%(s%) orphelin%(s%)", function ()
    return "Un titre de jour ou de section est resté seul sur une page, sans chant ni texte "
      .. "pour le suivre, ou un titre est coupé ou finit par un point. Vérifiez qu’il y a "
      .. "du contenu sous chaque titre."
  end },
}

local function normaliser (chemin)
  chemin = chemin:gsub("^%./", "")
  return chemin
end

local function nom_fichier (chemin)
  return chemin:match("([^/]+)$") or chemin
end

-- Ligne, colonne et fichier désignés par le message de SILE. « source » est
-- le fichier édité (document.sil, livre.sil ou fragment) ; un message peut
-- désigner un autre .sil du document (fichier inclus) ou un GABC.
local function position (bloc, source)
  local candidats = {}
  for chemin, ligne, colonne in
    bloc:gmatch("([%w%._/%-]+%.sil):(%d+):?(%d*)") do
    if colonne == "" then
      colonne = nil
    end
    candidats[#candidats + 1] = { chemin = normaliser(chemin), ligne = tonumber(ligne),
      colonne = tonumber(colonne) }
  end
  for chemin, ligne, colonne in
    bloc:gmatch("([%w%._/%-]+%.gabc):(%d+):?(%d*)") do
    if colonne == "" then
      colonne = nil
    end
    candidats[#candidats + 1] = { chemin = normaliser(chemin), ligne = tonumber(ligne),
      colonne = tonumber(colonne), partition = true }
  end
  for chemin, ligne, colonne in
    bloc:gmatch("([%w%._/%-]+%.i?ly):(%d+):?(%d*)") do
    if colonne == "" then
      colonne = nil
    end
    candidats[#candidats + 1] = { chemin = normaliser(chemin), ligne = tonumber(ligne),
      colonne = tonumber(colonne), partition = true }
  end
  for _, c in ipairs(candidats) do
    if c.partition and (c.chemin == source or c.chemin:sub(-(#source + 1)) == "/" .. source) then
      return c.ligne, c.colonne, source
    end
  end
  local motif = source:gsub("%.", "%%.")
  local ligne, colonne = bloc:match("\n%s*at " .. motif .. ":(%d+):(%d+)")
  if not ligne then
    ligne, colonne = bloc:match(" near " .. motif .. ":(%d+):(%d+)")
  end
  if not ligne and bloc:find("at " .. source .. ": in <snippet>", 1, true)
    and not bloc:find(" near ", 1, true) then
    ligne = bloc:match("%]:(%d+): parse error")
  end
  if ligne then
    return tonumber(ligne), tonumber(colonne), source
  end
  for _, c in ipairs(candidats) do
    if c.chemin == source then
      return c.ligne, c.colonne, source
    end
  end
  local function temporaire (chemin)
    return chemin:match("^%.partie%-") ~= nil
      or chemin:find("%.partie%-", 1, true) ~= nil
      or chemin:find("tmp-gabc/", 1, true) ~= nil
      or chemin:find("tmp-ly/", 1, true) ~= nil
      or chemin:sub(1, 1) == "/"
  end
  for _, c in ipairs(candidats) do
    if not temporaire(c.chemin) then
      return c.ligne, c.colonne, c.chemin
    end
  end
  -- Enveloppe temporaire (.partie-*.sil) : sa ligne ne correspond pas au
  -- fichier source.
  return nil, nil, source
end

-- « bloc » : le message complet de SILE. « source » : nom du fichier éditable
-- (document.sil par défaut, livre.sil pour un modele créé). Rend la
-- traduction (ou rien), la ligne et la colonne.
return function (bloc, source)
  source = source or "document.sil"
  local ligne, colonne, fichier = position(bloc, source)
  for _, t in ipairs(traductions) do
    local capture = bloc:match(t[1])
    if capture then
      return t[2](capture), ligne, colonne, fichier
    end
  end
  -- Déjà en français : sans l'endroit, que la ligne donne.
  if bloc:match("^police introuvable") then
    return (bloc:gsub("\n%s*at " .. source:gsub("%.", "%%.") .. ":.*$", "")), ligne, colonne, fichier
  end
  return nil, ligne, colonne, fichier
end
