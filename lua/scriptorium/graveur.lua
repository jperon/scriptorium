-- Gravure de secours par scoretk quand le programme LilyPond est introuvable.
-- Lit la source .ly (géométrie, options), résout ses \include, grave par le
-- module lié, convertit chaque SVG en PDF vectoriel d'une page (lecteur SVG
-- de SILE, module « svg ») et écrit PREFIXE-N.pdf.

local lfs = require("lfs")
local scoretk = require("scoretk")
local svg = require("svg")

local M = {}

local POUCE = 25.4
local PT_MM = POUCE / 72.0
-- Un point LilyPond (\pt, set-global-staff-size) vaut 1/72,27 pouce.
local PT_LILYPOND = 72.0 / 72.27

-- Enlève les commentaires LilyPond en gardant les retours à la ligne.
local function sans_commentaires(source)
  source = source:gsub("%%%b{}", function(bloc)
    return (bloc:gsub("[^\n]", " "))
  end)
  local lignes = {}
  for ligne in (source .. "\n"):gmatch("(.-)\n") do
    lignes[#lignes + 1] = (ligne:gsub("%%.*$", ""))
  end
  return table.concat(lignes, "\n")
end

-- Assigne les valeurs de \paper (et d'autres) : dernière affectation gagne.
local function affectations(source)
  local valeurs = {}
  for cle, valeur in source:gmatch("([%a-zA-Z_][%w%-]*)%s*=%s*([^%s}]+)") do
    valeurs[cle] = valeur
  end
  return valeurs
end

local function nombre_pt(valeur, defaut)
  if not valeur then
    return defaut
  end
  local nombre, unite = valeur:match("^#?([%-%+]?[%d%.]+[eE]?[%-%+]?[%d%.]*)\\?(%a*)")
  if not nombre then
    return defaut
  end
  nombre = tonumber(nombre)
  if not nombre then
    return defaut
  end
  local facteur = ({ pt = PT_LILYPOND, mm = 72 / POUCE, cm = 72 / 2.54, ["in"] = 72 })[unite:lower()]
  if not facteur then
    facteur = 1
  end
  return nombre * facteur
end

local function booleen(valeur)
  if not valeur then
    return false
  end
  return (valeur == "##t" or valeur == "#t" or valeur == "true")
end

local PAPIERS = {
  a3 = { 297, 420 }, a4 = { 210, 297 }, a5 = { 148, 210 }, a6 = { 105, 148 },
  b4 = { 250, 353 }, b5 = { 176, 250 },
  letter = { 216, 279 }, legal = { 216, 356 }, executive = { 184, 267 },
  tabloid = { 279, 432 },
}

local function papier(nom)
  local dimensions = PAPIERS[nom:lower()]
  if dimensions then
    return dimensions[1] * 72 / POUCE, dimensions[2] * 72 / POUCE
  end
  return nil
end

local function dernier_motif(source, motif)
  local dernier, position = nil, 1
  while true do
    local debut, fin = source:find(motif, position)
    if not debut then
      return dernier
    end
    dernier = source:sub(debut, fin)
    position = fin + 1
  end
end

local function dernier_nombre(source, motif)
  local dernier, position = nil, 1
  while true do
    local debut, fin, valeur = source:find(motif, position)
    if not debut then
      return dernier
    end
    dernier = tonumber(valeur)
    position = fin + 1
  end
end

local function dossier(chemin)
  return chemin:match("^(.*)/[^/]*$") or "."
end

local function lire_fichier(chemin)
  if lfs.attributes(chemin, "mode") ~= "file" then
    return nil
  end
  local f = io.open(chemin, "rb")
  if not f then
    return nil
  end
  local donnees = f:read("a")
  f:close()
  return donnees
end

-- Analyse la source : géométrie pour scoretk et options du paquet non suivies.
function M.analyser(source, chemin_principal, dossiers)
  local texte = sans_commentaires(source)
  local valeurs = affectations(texte)

  local portee = (dernier_nombre(texte, "#%s*%(%s*set%-global%-staff%-size%s+([%d%.]+)")
    or 20.0) * PT_LILYPOND

  local taille_papier
  local nom_papier, paysage = texte:match('#%s*%(%s*set%-paper%-size%s+"([^"]+)"%s*([^%)]*)')
  if nom_papier then
    local l, h = papier(nom_papier)
    if l then
      if paysage and paysage:find("landscape", 1, true) then
        l, h = h, l
      end
      taille_papier = { l, h }
    end
  end

  local pleine_page = (texte:find("#(define default-toplevel-book-handler", 1, true) == nil)
    and (valeurs["print-first-page-number"] ~= nil
      or valeurs["print-page-number"] ~= nil
      or taille_papier ~= nil
      or (valeurs["paper-height"] ~= nil and valeurs["line-width"] == nil))

  local gauche_mm = 15.0
  local droite_mm = 15.0
  local haut_mm = 10.0
  local bas_mm = 10.0
  local largeur_papier, hauteur_papier
  local largeur, hauteur, retrait, gauche, droite, haut, bas

  if pleine_page then
    largeur_papier = nombre_pt(valeurs["paper-width"],
      taille_papier and taille_papier[1] or 210.0 * 72 / POUCE)
    hauteur_papier = nombre_pt(valeurs["paper-height"],
      taille_papier and taille_papier[2] or 297.0 * 72 / POUCE)
    largeur = largeur_papier
    hauteur = hauteur_papier
    gauche = nombre_pt(valeurs["left-margin"], gauche_mm * 72 / POUCE)
    droite = nombre_pt(valeurs["right-margin"], droite_mm * 72 / POUCE)
    haut = nombre_pt(valeurs["top-margin"], haut_mm * 72 / POUCE)
    bas = nombre_pt(valeurs["bottom-margin"], bas_mm * 72 / POUCE)
    retrait = nombre_pt(valeurs["indent"], 15.0 * 72 / POUCE)
  else
    gauche, droite, haut, bas = 0, 0, 0, 0
    hauteur = 0
    largeur = nombre_pt(valeurs["line-width"], 180.0 * 72 / POUCE)
    retrait = nombre_pt(valeurs["indent"], 15.0 * 72 / POUCE)
  end

  local drapeau = booleen(valeurs["ragged-right"]) or booleen(valeurs["ragged-last"])

  local options = {}
  local vues = {}
  local function signaler(nom)
    if not vues[nom] then
      vues[nom] = true
      options[#options + 1] = nom
    end
  end
  if (valeurs["system-count"] or ""):match("^%d+$") and tonumber(valeurs["system-count"]) > 0 then
    signaler("system-count")
  end
  if texte:find('\\remove%s+"Clef_engraver"') then
    signaler("noclef")
  end
  if texte:find('\\remove%s+"Time_signature_engraver"') then
    signaler("notimesig")
  end
  if texte:find('\\remove%s+"Staff_symbol_engraver"') then
    signaler("nostaffsymbol")
  end
  if texte:find("timing%s*=%s*##f") then
    signaler("notiming")
  end
  if texte:find("after%-line%-breaking") then
    signaler("fixbrackets")
  end
  if texte:find("property%-defaults%.fonts") or texte:find("make%-pango%-font%-tree")
    or texte:find("fonts%.serif") then
    signaler("pass-fonts/rmfamily/sffamily/ttfamily (polices de texte)")
  end
  if booleen(valeurs["ragged-right"]) then
    signaler("ragged-right (seul le dernier système est non justifié)")
  end
  if booleen(valeurs["print-page-number"]) then
    signaler("print-page-number")
  end
  if nom_papier and not taille_papier then
    signaler("papersize=" .. nom_papier)
  end

  local geometrie = {
    portee = portee,
    largeur = largeur,
    retrait = retrait,
    hauteur = pleine_page and hauteur or nil,
    drapeau = drapeau,
    gauche = gauche,
    droite = droite,
    haut = haut,
    bas = bas,
  }

  -- Résolution des \include : dossiers -I, puis à côté du fichier inclus.
  local base = dossier(chemin_principal)
  dossiers = dossiers or {}
  local function inclure(chemin, depuis)
    local candidats = {}
    if chemin:sub(1, 1) == "/" then
      candidats[#candidats + 1] = chemin
    else
      for _, d in ipairs(dossiers) do
        candidats[#candidats + 1] = d:gsub("/$", "") .. "/" .. chemin
      end
      if depuis then
        local sous = dossier(depuis)
        if sous ~= "." then
          candidats[#candidats + 1] = base .. "/" .. sous .. "/" .. chemin
        end
      end
      candidats[#candidats + 1] = base .. "/" .. chemin
      candidats[#candidats + 1] = chemin
    end
    for _, candidat in ipairs(candidats) do
      local contenu = lire_fichier(candidat)
      if contenu then
        return contenu
      end
    end
    return nil
  end

  return {
    geometrie = geometrie,
    options = options,
    inclure = inclure,
  }
end

-- Prépare l'analyse avec les dossiers d'inclusion de la commande.
function M.preparer(source, chemin_principal, dossiers)
  return M.analyser(source, chemin_principal, dossiers)
end

local function nombre_pdf(x)
  local s = string.format("%.4f", x)
  return (s:gsub(",", "."))
end

-- Corrige width/height du SVG d'après le viewBox et le spatium réel (les
-- en-têtes de scoretk valent 1,75 mm/sp quelle que soit la portée), puis rend
-- les opérateurs de tracé et la taille en points.
local function svg_vers_flux(texte, spatium_mm)
  local vb = texte:match('viewBox="([^"]+)"')
  if not vb then
    return nil, "SVG sans viewBox"
  end
  local vx, vy, vw, vh = vb:match("^([%-%+%.%d]+)[%s,]+([%-%+%.%d]+)[%s,]+([%-%+%.%d]+)[%s,]+([%-%+%.%d]+)$")
  if not vx then
    return nil, "viewBox illisible"
  end
  local largeur_mm = tonumber(vw) * spatium_mm / 1024.0
  local hauteur_mm = tonumber(vh) * spatium_mm / 1024.0
  local avant, attributs, apres = texte:match("^(.-<svg)([^>]*)(>.*)$")
  if not avant then
    return nil, "balise svg absente"
  end
  local function attribut(nom, valeur)
    local motif = "(%s" .. nom .. '=")[^"]*(")'
    local remplace = attributs:gsub(motif, function(a, b)
      return a .. valeur .. b
    end, 1)
    if remplace == attributs then
      attributs = attributs .. ' ' .. nom .. '="' .. valeur .. '"'
    else
      attributs = remplace
    end
  end
  attribut("width", string.format("%.4fmm", largeur_mm))
  attribut("height", string.format("%.4fmm", hauteur_mm))
  -- Retire la déclaration XML (inutile à nanosvg) et copie la chaîne : le
  -- parseur SVG de SILE écrit dans son tampon.
  local sans_declaration = (avant .. attributs .. apres):gsub("^%s*<%?xml[^>]*%?>\n?", "")
  local copie = " " .. sans_declaration
  local ok, figure, largeur, hauteur = pcall(svg.svg_to_ps, copie, 72)
  if not ok or type(figure) ~= "string" then
    return nil, "lecture SVG impossible : " .. tostring(figure)
  end
  return figure, largeur, hauteur
end

local function pdf_page(figure, largeur, hauteur)
  local flux = "q\n1 0 0 -1 0 " .. nombre_pdf(hauteur) .. " cm\n"
    .. figure .. "\nQ\n"
  local filtre = ""
  local ok, zlib = pcall(require, "zlib")
  if ok and type(zlib) == "table" and type(zlib.deflate) == "function" then
    local ok2, comprime = pcall(function ()
      return zlib.deflate()(flux, "finish")
    end)
    if ok2 and type(comprime) == "string" then
      flux = comprime
      filtre = " /Filter /FlateDecode"
    end
  end
  local objets = {
    "<< /Type /Catalog /Pages 2 0 R >>",
    "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    string.format("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %s %s]"
      .. " /Resources << >> /Contents 4 0 R >>",
      nombre_pdf(largeur), nombre_pdf(hauteur)),
    string.format("<< /Length %d%s >>\nstream\n", #flux, filtre) .. flux
      .. "\nendstream",
  }
  local pdf = { "%PDF-1.4\n%\226\227\207\211\n" }
  local offsets = {}
  local position = #pdf[1]
  for i, objet in ipairs(objets) do
    offsets[i] = position
    local bloc = string.format("%d 0 obj\n%s\nendobj\n", i, objet)
    pdf[#pdf + 1] = bloc
    position = position + #bloc
  end
  local xref = position
  local morceaux = { string.format("xref\n0 %d\n0000000000 65535 f \n", #objets + 1) }
  for i = 1, #objets do
    morceaux[#morceaux + 1] = string.format("%010d 00000 n \n", offsets[i])
  end
  morceaux[#morceaux + 1] = string.format(
    "trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n",
    #objets + 1, xref)
  pdf[#pdf + 1] = table.concat(morceaux)
  return table.concat(pdf)
end

local function echapper_motif(texte)
  return (texte:gsub("[^%w]", "%%%0"))
end

local function nettoyer_anciens(prefixe, garder)
  local dossier_sortie = dossier(prefixe)
  local base = prefixe:match("([^/]*)$")
  local motif = "^" .. echapper_motif(base) .. "%-(%d+)%.pdf$"
  local ok, iter, etat = pcall(lfs.dir, dossier_sortie)
  if not ok then
    return
  end
  for nom in iter, etat do
    local n = nom:match(motif)
    if n and tonumber(n) > garder then
      os.remove(dossier_sortie .. "/" .. nom)
    end
  end
end

local function ecrire_pdfs(dessins, geometrie, prefixe, nom)
  local spatium_mm = (geometrie.portee or 20.0) / 4.0 * PT_MM
  local contenus = {}
  for i, dessin in ipairs(dessins) do
    local genre = dessin:sub(1, 1)
    if genre ~= "T" and genre ~= "S" and genre ~= "P" then
      return nil, "dessin inconnu : " .. genre
    end
    local figure, largeur, hauteur = svg_vers_flux(dessin:sub(2), spatium_mm)
    if not figure then
      return nil, largeur .. " (dessin " .. i .. ")"
    end
    contenus[i] = pdf_page(figure, largeur, hauteur)
  end
  if #contenus == 0 then
    return nil, "aucun dessin gravé pour " .. nom
  end
  local temps = {}
  for i, contenu in ipairs(contenus) do
    local cible = prefixe .. "-" .. i .. ".pdf"
    local tmp = cible .. ".tmp"
    local f, raison = io.open(tmp, "wb")
    if not f then
      for _, t in ipairs(temps) do os.remove(t) end
      return nil, "écriture de " .. cible .. " impossible : " .. tostring(raison)
    end
    local ok = f:write(contenu)
    local ferme, raison2 = f:close()
    if not ok or not ferme then
      os.remove(tmp)
      for _, t in ipairs(temps) do os.remove(t) end
      return nil, "écriture de " .. cible .. " impossible : " .. tostring(raison2)
    end
    temps[#temps + 1] = tmp
  end
  for i, tmp in ipairs(temps) do
    local cible = prefixe .. "-" .. i .. ".pdf"
    local ok, raison = os.rename(tmp, cible)
    if not ok then
      for j = i, #temps do os.remove(temps[j]) end
      return nil, "renommage de " .. cible .. " impossible : " .. tostring(raison)
    end
  end
  nettoyer_anciens(prefixe, #contenus)
  return true, #contenus
end

-- Grave octets et écrit les PDF PREFIXE-N.pdf.
-- Rend vrai, omissions, options ; ou nil, message, code.
function M.graver(octets, nom, prep, prefixe)
  local dessins, omissions, message, code = scoretk.graver(
    octets, nom, prep.geometrie, prep.inclure)
  if not dessins then
    return nil, message or "gravure impossible", code or 1
  end
  local ok, resultat = ecrire_pdfs(dessins, prep.geometrie, prefixe, nom)
  if not ok then
    return nil, resultat, 1
  end
  return true, omissions, prep.options
end

return M
