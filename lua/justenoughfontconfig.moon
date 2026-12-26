-- Remplace justenoughfontconfig.so : « _face » sur les seules polices du
-- document. Formes relevées dans justenough/justenoughfontconfig.c.

fontes = require "scriptorium.fontes"

fontconfig = {}

ordinaires = { [""]: true, regular: true, roman: true, normal: true, book: true }

fontconfig._face = (options) ->
  taille = tonumber(options.size) or 12
  if options.filename and options.filename != ""
    return { filename: options.filename, index: 0, pointsize: taille }
  famille = options.family or "Gentium"
  graisse = math.tointeger(tonumber(options.weight)) or 400
  style, italique = options.style or "", false
  s = style\lower!
  if s\find("italic", 1, true) or s\find("oblique", 1, true)
    italique, style = true, nil
  elseif ordinaires[s]
    style = nil
  police, nom = fontes.trouver famille, graisse, italique, style
  unless police
    familles = fontes.familles!
    message = "police introuvable : famille « " .. famille .. " » absente du dossier des polices du document."
    if #familles > 0
      message = message .. "\nPolices disponibles : " .. table.concat(familles, ", ") .. "."
    -- L'endroit du document, comme dans les erreurs de SILE.
    ok, lieu = pcall -> SILE.traceStack\locationHead!
    if ok and lieu
      message = message .. "\n\n  at " .. lieu
    error message, 0
  {
    filename: police.fichier,
    family: nom,
    fullname: police.complet,
    index: 0,
    pointsize: taille,
  }

fontconfig
