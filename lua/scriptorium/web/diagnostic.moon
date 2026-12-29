-- Erreur d'une gravure de document libre : traduction en français des cas
-- courants et ligne fautive de document.sil. Rien n'est inventé : sans ligne
-- dans le message de SILE, pas de ligne ; un message inconnu reste tel quel.

modules = { gabc: "gabc", gabcfile: "gabc", lilypond: "lilypond",
  lilypondfile: "lilypond", color: "color", img: "image", svg: "svg" }

commande = (nom) ->
  texte = "Commande inconnue : « \\" .. nom .. " ». "
  if modules[nom]
    return texte .. "Ajoutez « \\use[module=packages." .. modules[nom] .. "] » en tête du document."
  texte .. "Vérifiez son orthographe, ou le « \\use » du module qui la fournit."

absent = (fichier) ->
  "Fichier introuvable : « " .. fichier .. " ». Joignez-le au document ou corrigez son nom."

syntaxe = (detail) ->
  if detail\find "} expected", 1, true
    return "Une accolade « { » n'est pas fermée."
  elseif detail\find "Environment mismatch", 1, true
    return "Un « \\end » ne correspond pas au « \\begin » ouvert."
  elseif detail\find "never ended", 1, true
    return "Un « \\begin » n'a pas son « \\end », ou une accolade « } » est en trop."
  "Le texte ne peut pas être lu : vérifiez les accolades et les « \\end »."

partition = (bloc) ->
  raison = bloc\match("%.ly:%d+:%d+: ([^\n]+)") or bloc\match "scoretk : ([^\n]+)"
  raison = raison and raison\gsub("^[Ee][Rr][Rr][Ee][Uu][Rr][ \194\160\226\128\175]*:[ \194\160\226\128\175]*", "")\gsub("^[Ee][Rr][Rr][Oo][Rr][ \194\160\226\128\175]*:[ \194\160\226\128\175]*", "")
  "La partition LilyPond est refusée" .. (raison and (" : " .. raison) or ".")

-- { motif, traduction(captures) }, essayés dans l'ordre.
traductions = {
  { "^! Unknown command (%S+)", commande },
  { "%]:%d+: parse error([^\n]*)", syntaxe },
  { "^! Couldn't find file ([^\n]+)", absent },
  { "^! Could not find file '([^\n]+)'", absent },
  { "^! Could not open %a+ file: ([^\n]+)", absent },
  { "^! gabcfile: cannot find '([^\n]+)'", absent },
  { "^! scriptorium: GABC illisible : ([^\n]+)", absent },
  { "^! GABC invalide : ([^\n]+)", (raison) ->
    "Erreur dans un chant grégorien : " .. raison .. "."
  },
  { "^! LilyPond compilation failed(.*)", partition },
  { "^! Could not parse measurement '([^'\n]*)'", (mesure) ->
    "Mesure non comprise : « " .. mesure .. " » (exemples : 12pt, 5mm)."
  },
  { "titre%(s%) orphelin%(s%)", ->
    "Un titre de jour ou de section est resté seul sur une page, sans chant ni texte " ..
      "pour le suivre, ou un titre est coupé ou finit par un point. Vérifiez qu’il y a " ..
      "du contenu sous chaque titre."
  },
}

normaliser = (chemin) ->
  chemin = chemin\gsub "^%./", ""
  chemin

nom_fichier = (chemin) ->
  chemin\match("([^/]+)$") or chemin

-- Ligne, colonne et fichier désignés par le message de SILE. « source » est
-- le fichier édité (document.sil, livre.sil ou fragment) ; un message peut
-- désigner un autre .sil du document (fichier inclus) ou un GABC.
position = (bloc, source) ->
  candidats = {}
  for chemin, ligne, colonne in bloc\gmatch "([%w%._/%-]+%.sil):(%d+):?(%d*)"
    if colonne == ""
      colonne = nil
    candidats[#candidats + 1] = { chemin: normaliser(chemin), ligne: tonumber(ligne),
      colonne: tonumber(colonne) }
  for chemin, ligne, colonne in bloc\gmatch "([%w%._/%-]+%.gabc):(%d+):?(%d*)"
    if colonne == ""
      colonne = nil
    candidats[#candidats + 1] = { chemin: normaliser(chemin), ligne: tonumber(ligne),
      colonne: tonumber(colonne), partition: true }
  for chemin, ligne, colonne in bloc\gmatch "([%w%._/%-]+%.i?ly):(%d+):?(%d*)"
    if colonne == ""
      colonne = nil
    candidats[#candidats + 1] = { chemin: normaliser(chemin), ligne: tonumber(ligne),
      colonne: tonumber(colonne), partition: true }
  for _, c in ipairs candidats
    if c.partition and (c.chemin == source or c.chemin\sub(-(#source + 1)) == "/" .. source)
      return c.ligne, c.colonne, source
  motif = source\gsub "%.", "%%."
  ligne, colonne = bloc\match "\n%s*at " .. motif .. ":(%d+):(%d+)"
  unless ligne
    ligne, colonne = bloc\match " near " .. motif .. ":(%d+):(%d+)"
  if not ligne and bloc\find("at " .. source .. ": in <snippet>", 1, true) and not bloc\find(" near ", 1, true)
    ligne = bloc\match "%]:(%d+): parse error"
  if ligne
    return tonumber(ligne), tonumber(colonne), source
  for _, c in ipairs candidats
    if c.chemin == source
      return c.ligne, c.colonne, source
  temporaire = (chemin) ->
    return chemin\match("^%.partie%-") != nil or chemin\find("%.partie%-", 1, true) != nil or chemin\find("tmp-gabc/", 1, true) != nil or chemin\find("tmp-ly/", 1, true) != nil or chemin\sub(1, 1) == "/"
  for _, c in ipairs candidats
    if not temporaire(c.chemin)
      return c.ligne, c.colonne, c.chemin
  -- Enveloppe temporaire (.partie-*.sil) : sa ligne ne correspond pas au
  -- fichier source.
  nil, nil, source

-- « bloc » : le message complet de SILE. « source » : nom du fichier éditable
-- (document.sil par défaut, livre.sil pour un document à modèle créé). Rend la
-- traduction (ou rien), la ligne et la colonne.
(bloc, source) ->
  source = source or "document.sil"
  ligne, colonne, fichier = position bloc, source
  for _, t in ipairs traductions
    capture = bloc\match t[1]
    if capture
      return t[2](capture), ligne, colonne, fichier
  -- Déjà en français : sans l'endroit, que la ligne donne.
  if bloc\match "^police introuvable"
    return (bloc\gsub "\n%s*at " .. source\gsub("%.", "%%.") .. ":.*$", ""), ligne, colonne, fichier
  nil, ligne, colonne, fichier
