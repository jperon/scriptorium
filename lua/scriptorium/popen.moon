-- sile-gabc interroge fontconfig par « fc-list » et « fc-match » pour choisir
-- la police des signes ℣ et ℟ : répondre depuis les polices du document, sans
-- jamais lancer ceux de l'hôte.

fontes = require "scriptorium.fontes"

popen = io.popen

reponse = (texte) ->
  lignes, position = {}, 1
  for ligne in texte\gmatch "[^\n]+"
    lignes[#lignes + 1] = ligne
  {
    lines: ->
      ->
        l = lignes[position]
        position += 1
        l
    read: -> texte
    close: -> true
  }

io.popen = (commande, mode) ->
  if commande\match "^fc%-list "
    points = {}
    for hexa in (commande\match(":charset=([%x ]+)") or "")\gmatch "%x+"
      points[#points + 1] = tonumber hexa, 16
    r = {}
    for _, police in ipairs fontes.liste!
      if fontes.couvre police, points
        r[#r + 1] = police.fichier .. "\t" .. table.concat(police.familles, ",") .. "\n"
    return reponse table.concat r
  if commande\match "^fc%-match "
    famille = commande\match "^fc%-match %-f '%%{file}' '(.*)' 2>"
    unless famille
      error "fc-match : commande non reconnue : " .. commande
    famille = famille\gsub "'\\''", "'"
    police = fontes.trouver famille, 400, false
    return reponse (police and police.fichier or "")
  popen commande, mode
