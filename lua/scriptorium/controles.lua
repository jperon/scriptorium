-- Contrôles de fin de gravure, repris du lanceur « grave » d'un document.
-- Calcul seul : des textes en entrée, les lignes à ajouter au rapport et le
-- verdict en sortie.

local controles = {}

local function lignes (texte)
  return (texte or ""):gmatch("([^\n]*)\n?")
end

local function champs (ligne)
  local r = {}
  for champ in (ligne .. "\t"):gmatch("([^\t]*)\t") do
    r[#r + 1] = champ
  end
  return r
end

-- Lignes du journal contenant l'un des motifs (en minuscules), sans les blancs
-- de tête.
local function relever (journal, ...)
  local r = {}
  for ligne in lignes(journal) do
    local basse = ligne:lower()
    for _, motif in ipairs({ ... }) do
      if basse:find(motif, 1, true) then
        r[#r + 1] = ligne:gsub("^%s+", "")
        break
      end
    end
  end
  return r
end

-- « ?? » et « ⁇ » dans le texte du PDF.
local function interrogations (texte)
  local _, ascii = texte:gsub("%?%?", "")
  local _, unique = texte:gsub("⁇", "")
  return ascii + unique
end

-- Dernière valeur (4e champ) d'une ligne « sorte nom » du rapport.
local function valeur (rapport, sorte, nom)
  local v
  for ligne in lignes(rapport) do
    local c = champs(ligne)
    if c[1] == sorte and c[2] == nom then
      v = c[4]
    end
  end
  return tonumber(v) or 0
end

-- Nombre de pièces (hors en-tête) dont les colonnes données valent ces textes.
local function compter (tsv, conditions)
  local n, numero = 0, 0
  for ligne in lignes(tsv) do
    numero = numero + 1
    if numero > 1 then
      local c, oui = champs(ligne), true
      for colonne, attendu in pairs(conditions) do
        oui = oui and c[colonne] == attendu
      end
      if oui then
        n = n + 1
      end
    end
  end
  return n
end

-- Lignes à ajouter au rapport, et nombre de renvois non résolus et de glyphes
-- manquants. sources : journal (dernière passe), rapport, pieces
-- (pieces-pages.tsv), texte (pdftotext, "" sans lui).
function controles.ajouts (sources)
  local r = {}
  local function ajouter (nom, v)
    r[#r + 1] = "controle\t" .. nom .. "\t\t" .. v .. "\n"
  end

  local debordements = relever(sources.journal, "overfull", "underfull")
  for _, ligne in ipairs(debordements) do
    ajouter("debordement", ligne)
  end
  ajouter("debordements-sile", #debordements)

  local manquants, vus = relever(sources.journal, "missing glyph"), {}
  for _, ligne in ipairs(manquants) do
    if not vus[ligne] then
      vus[ligne] = true
      ajouter("glyphe-manquant", ligne)
    end
  end
  ajouter("glyphes-manquants", #manquants)

  local renvois = interrogations(sources.texte)
    + valeur(sources.rapport, "resume", "renvois-non-resolus")
  ajouter("points-interrogation", renvois)

  local pieces = sources.pieces
  ajouter("orphelines", ("%d evitables, %d restantes"):format(
    compter(pieces, { [14] = "1" }), compter(pieces, { [14] = "1", [10] = "garde" })))
  ajouter("veuves", ("%d evitables, %d restantes"):format(
    compter(pieces, { [15] = "1" }), compter(pieces, { [16] = "1" })))
  ajouter("veuves-tourne", compter(pieces, { [17] = "1" }))

  return table.concat(r), renvois, #manquants
end

-- Messages d'erreur et d'avertissement, et succès. rapport : complété des
-- ajouts ; titres : titres.tsv.
function controles.verdict (rapport, titres, renvois, glyphes)
  local messages = {}
  local function echec (message)
    messages[#messages + 1] = message
    return false, messages
  end
  local function controle (nom)
    return valeur(rapport, "controle", nom)
  end

  if controle("titres-perdus") ~= 0 then
    for ligne in lignes(titres) do
      local c = champs(ligne)
      if ligne ~= "" and ligne:sub(1, 1) ~= "#" and (c[2] or "") == "" then
        messages[#messages + 1] = "grave : titre sans page : " .. (c[10] or "") .. " (" .. c[1] .. ")"
      end
    end
    return false, messages
  end
  local espaces = controle("titres-espaces")
  if espaces ~= 0 then
    messages[#messages + 1] = ("grave : espacement de titres anormal (controle titres-espaces = %d, titres.tsv)")
      :format(espaces)
  end
  if controle("titres-orphelins") ~= 0 or controle("titres-cesures") ~= 0 or controle("titres-points") ~= 0 then
    return echec("grave : titre(s) orphelin(s), césurable(s) ou avec point final (titres.tsv)")
  end
  if renvois ~= 0 then
    return echec(("grave : %d renvoi(s) non résolu(s) (« ?? », « ⁇ » ou rapport) dans livre.pdf"):format(renvois))
  end
  if glyphes ~= 0 then
    return echec(("grave : %d glyphe(s) manquant(s) dans livre.pdf (carré vide)"):format(glyphes))
  end
  for ligne in lignes(rapport) do
    if ligne:find("^controle%s+pieces%-ordo%s+ECART") then
      return echec("grave : pièces de l'ordo manquantes ou non comptées (livre-rapport.tsv)")
    end
  end
  for ligne in lignes(rapport) do
    if ligne:find("^controle%s+debordement%s+.*Overfull") then
      return echec("grave : débordement horizontal SILE (Overfull) relevé (livre-rapport.tsv)")
    end
  end
  return true, messages
end

return controles
