-- Contrôles de fin de gravure, repris du lanceur « grave » d'un document.
-- Calcul seul : des textes en entrée, les lignes à ajouter au rapport et le
-- verdict en sortie.

controles = {}

lignes = (texte) ->
  (texte or "")\gmatch "([^\n]*)\n?"

champs = (ligne) ->
  r = {}
  for champ in (ligne .. "\t")\gmatch "([^\t]*)\t"
    r[#r + 1] = champ
  r

-- Lignes du journal contenant l'un des motifs (en minuscules), sans les blancs
-- de tête.
relever = (journal, ...) ->
  r = {}
  for ligne in lignes journal
    basse = ligne\lower!
    for _, motif in ipairs { ... }
      if basse\find motif, 1, true
        r[#r + 1] = ligne\gsub "^%s+", ""
        break
  r

-- « ?? » et « ⁇ » dans le texte du PDF.
interrogations = (texte) ->
  _, ascii = texte\gsub "%?%?", ""
  _, unique = texte\gsub "⁇", ""
  ascii + unique

-- Dernière valeur (4e champ) d'une ligne « sorte nom » du rapport.
valeur = (rapport, sorte, nom) ->
  v = nil
  for ligne in lignes rapport
    c = champs ligne
    if c[1] == sorte and c[2] == nom
      v = c[4]
  tonumber(v) or 0

-- Nombre de pièces (hors en-tête) dont les colonnes données valent ces textes.
compter = (tsv, conditions) ->
  n, numero = 0, 0
  for ligne in lignes tsv
    numero += 1
    if numero > 1
      c, oui = champs(ligne), true
      for colonne, attendu in pairs conditions
        oui = oui and c[colonne] == attendu
      if oui
        n += 1
  n

-- Lignes à ajouter au rapport, et nombre de renvois non résolus et de glyphes
-- manquants. sources : journal (dernière passe), rapport, pieces
-- (pieces-pages.tsv), texte (pdftotext, "" sans lui).
controles.ajouts = (sources) ->
  r = {}
  ajouter = (nom, v) ->
    r[#r + 1] = "controle\t" .. nom .. "\t\t" .. v .. "\n"

  debordements = relever sources.journal, "overfull", "underfull"
  for _, ligne in ipairs debordements
    ajouter "debordement", ligne
  ajouter "debordements-sile", #debordements

  manquants, vus = relever(sources.journal, "missing glyph"), {}
  for _, ligne in ipairs manquants
    unless vus[ligne]
      vus[ligne] = true
      ajouter "glyphe-manquant", ligne
  ajouter "glyphes-manquants", #manquants

  renvois = interrogations(sources.texte) + valeur sources.rapport, "resume", "renvois-non-resolus"
  ajouter "points-interrogation", renvois

  pieces = sources.pieces
  ajouter "orphelines", ("%d evitables, %d restantes")\format(
    compter(pieces, { [14]: "1" }), compter(pieces, { [14]: "1", [10]: "garde" }))
  ajouter "veuves", ("%d evitables, %d restantes")\format(
    compter(pieces, { [15]: "1" }), compter(pieces, { [16]: "1" }))
  ajouter "veuves-tourne", compter(pieces, { [17]: "1" })

  table.concat(r), renvois, #manquants

-- Messages d'erreur et d'avertissement, et succès. rapport : complété des
-- ajouts ; titres : titres.tsv.
controles.verdict = (rapport, titres, renvois, glyphes) ->
  messages = {}
  echec = (message) ->
    messages[#messages + 1] = message
    false, messages
  controle = (nom) ->
    valeur rapport, "controle", nom

  if controle("titres-perdus") != 0
    for ligne in lignes titres
      c = champs ligne
      if ligne != "" and ligne\sub(1, 1) != "#" and (c[2] or "") == ""
        messages[#messages + 1] = "grave : titre sans page : " .. (c[10] or "") .. " (" .. c[1] .. ")"
    return false, messages
  espaces = controle "titres-espaces"
  if espaces != 0
    messages[#messages + 1] = ("grave : espacement de titres anormal (controle titres-espaces = %d, titres.tsv)")\format espaces
  if controle("titres-orphelins") != 0 or controle("titres-cesures") != 0 or controle("titres-points") != 0
    return echec "grave : titre(s) orphelin(s), césurable(s) ou avec point final (titres.tsv)"
  if renvois != 0
    return echec ("grave : %d renvoi(s) non résolu(s) (« ?? », « ⁇ » ou rapport) dans livre.pdf")\format renvois
  if glyphes != 0
    return echec ("grave : %d glyphe(s) manquant(s) dans livre.pdf (carré vide)")\format glyphes
  for ligne in lignes rapport
    if ligne\find "^controle%s+pieces%-ordo%s+ECART"
      return echec "grave : pièces de l'ordo manquantes ou non comptées (livre-rapport.tsv)"
  for ligne in lignes rapport
    if ligne\find "^controle%s+debordement%s+.*Overfull"
      return echec "grave : débordement horizontal SILE (Overfull) relevé (livre-rapport.tsv)"
  true, messages

controles
