-- Gravure de secours par scoretk quand le programme LilyPond est introuvable.
-- Lit la source .ly (géométrie, options), résout ses \include, grave par le
-- module lié, convertit chaque SVG en PDF vectoriel d'une page (lecteur SVG
-- de SILE, module « svg ») et écrit PREFIXE-N.pdf.

lfs = require("lfs")
scoretk = require("scoretk")
svg = require("svg")
systeme = require("scriptorium.systeme")

M = {}

POUCE = 25.4
-- Un point LilyPond (\pt, set-global-staff-size) vaut 1/72,27 pouce.
PT_LILYPOND = 72.0 / 72.27

-- Enlève les commentaires LilyPond en gardant les retours à la ligne.
sans_commentaires = (source) ->
  source = source\gsub "%%%b{}", (bloc) ->
    (bloc\gsub("[^\n]", " "))
  lignes = {}
  for ligne in (source .. "\n")\gmatch("(.-)\n")
    lignes[#lignes + 1] = (ligne\gsub("%%.*$", ""))
  table.concat(lignes, "\n")

-- Assigne les valeurs de \paper (et d'autres) : dernière affectation gagne.
affectations = (source) ->
  valeurs = {}
  for cle, valeur in source\gmatch("([%a-zA-Z_][%w%-]*)%s*=%s*([^%s}]+)")
    valeurs[cle] = valeur
  valeurs

nombre_pt = (valeur, defaut) ->
  unless valeur
    return defaut
  nombre, unite = valeur\match("^#?([%-%+]?[%d%.]+[eE]?[%-%+]?[%d%.]*)\\?(%a*)")
  unless nombre
    return defaut
  nombre = tonumber(nombre)
  unless nombre
    return defaut
  facteur = ({ pt: PT_LILYPOND, mm: 72 / POUCE, cm: 72 / 2.54, ["in"]: 72 })[unite\lower()]
  if not facteur
    facteur = 1
  nombre * facteur

booleen = (valeur) ->
  unless valeur
    return false
  (valeur == "##t" or valeur == "#t" or valeur == "true")

PAPIERS = {
  a3: { 297, 420 }, a4: { 210, 297 }, a5: { 148, 210 }, a6: { 105, 148 },
  b4: { 250, 353 }, b5: { 176, 250 },
  letter: { 216, 279 }, legal: { 216, 356 }, executive: { 184, 267 },
  tabloid: { 279, 432 },
}

papier = (nom) ->
  dimensions = PAPIERS[nom\lower()]
  if dimensions
    return dimensions[1] * 72 / POUCE, dimensions[2] * 72 / POUCE
  nil

dossier = (chemin) ->
  chemin\match("^(.*)/[^/]*$") or "."

lire_fichier = (chemin) ->
  if lfs.attributes(chemin, "mode") != "file"
    return nil
  f = io.open(chemin, "rb")
  unless f
    return nil
  donnees = f\read("a")
  f\close()
  donnees

-- Analyse la source : géométrie pour scoretk et options du paquet non suivies.
M.analyser = (source, chemin_principal, dossiers) ->
  texte = sans_commentaires(source)
  valeurs = affectations(texte)

  local taille_papier
  nom_papier, paysage = texte\match('#%s*%(%s*set%-paper%-size%s+"([^"]+)"%s*([^%)]*)')
  if nom_papier
    l, h = papier(nom_papier)
    if l
      if paysage and paysage\find("landscape", 1, true)
        l, h = h, l
      taille_papier = { l, h }

  pleine_page = (texte\find("#(define default-toplevel-book-handler", 1, true) == nil) and (valeurs["print-first-page-number"] != nil or valeurs["print-page-number"] != nil or taille_papier != nil or (valeurs["paper-height"] != nil and valeurs["line-width"] == nil))

  gauche_mm = 15.0
  droite_mm = 15.0
  haut_mm = 10.0
  bas_mm = 10.0
  local largeur_papier, hauteur_papier
  local largeur, hauteur, retrait, gauche, droite, haut, bas

  if pleine_page
    largeur_papier = nombre_pt(valeurs["paper-width"], taille_papier and taille_papier[1] or 210.0 * 72 / POUCE)
    hauteur_papier = nombre_pt(valeurs["paper-height"], taille_papier and taille_papier[2] or 297.0 * 72 / POUCE)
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

  options = {}
  vues = {}
  signaler = (nom) ->
    unless vues[nom]
      vues[nom] = true
      options[#options + 1] = nom
  if (valeurs["system-count"] or "")\match("^%d+$") and tonumber(valeurs["system-count"]) > 0
    signaler("system-count")
  if texte\find('\\remove%s+"Clef_engraver"')
    signaler("noclef")
  if texte\find('\\remove%s+"Time_signature_engraver"')
    signaler("notimesig")
  if texte\find('\\remove%s+"Staff_symbol_engraver"')
    signaler("nostaffsymbol")
  if texte\find("timing%s*=%s*##f")
    signaler("notiming")
  if texte\find("after%-line%-breaking")
    signaler("fixbrackets")
  if texte\find("property%-defaults%.fonts") or texte\find("make%-pango%-font%-tree") or texte\find("fonts%.serif")
    signaler("pass-fonts/rmfamily/sffamily/ttfamily (polices de texte)")
  if booleen(valeurs["print-page-number"])
    signaler("print-page-number")
  if nom_papier and not taille_papier
    signaler("papersize=" .. nom_papier)

  geometrie = {
    largeur: largeur,
    retrait: retrait,
    hauteur: pleine_page and hauteur or nil,
    gauche: gauche,
    droite: droite,
    haut: haut,
    bas: bas,
  }

  -- Résolution des \include : dossiers -I, puis à côté du fichier inclus.
  base = dossier(chemin_principal)
  dossiers = dossiers or {}
  inclure = (chemin, depuis) ->
    candidats = {}
    if chemin\sub(1, 1) == "/"
      candidats[#candidats + 1] = chemin
    else
      for _, d in ipairs(dossiers)
        candidats[#candidats + 1] = d\gsub("/$", "") .. "/" .. chemin
      if depuis
        sous = dossier(depuis)
        if sous != "."
          candidats[#candidats + 1] = base .. "/" .. sous .. "/" .. chemin
      candidats[#candidats + 1] = base .. "/" .. chemin
      candidats[#candidats + 1] = chemin
    for _, candidat in ipairs(candidats)
      contenu = lire_fichier(candidat)
      if contenu
        return contenu
    nil

  {
    geometrie: geometrie,
    options: options,
    inclure: inclure,
  }

-- Prépare l'analyse avec les dossiers d'inclusion de la commande.
M.preparer = (source, chemin_principal, dossiers) ->
  M.analyser(source, chemin_principal, dossiers)

nombre_pdf = (x) ->
  s = string.format("%.4f", x)
  (s\gsub(",", "."))

-- Retire la déclaration XML (inutile à nanosvg), copie la chaîne (le parseur
-- SVG de SILE écrit dans son tampon) et rend les opérateurs de tracé et la
-- taille en points ; scoretk donne déjà width/height en mm justes.
svg_vers_flux = (texte) ->
  sans_declaration = texte\gsub("^%s*<%?xml[^>]*%?>\n?", "")
  copie = " " .. sans_declaration
  ok, figure, largeur, hauteur = pcall(svg.svg_to_ps, copie, 72)
  if not ok or type(figure) != "string"
    return nil, "lecture SVG impossible : " .. tostring(figure)
  figure, largeur, hauteur

pdf_page = (figure, largeur, hauteur) ->
  flux = "q\n1 0 0 -1 0 " .. nombre_pdf(hauteur) .. " cm\n" .. figure .. "\nQ\n"
  filtre = ""
  ok, zlib = pcall(require, "zlib")
  if ok and type(zlib) == "table" and type(zlib.deflate) == "function"
    ok2, comprime = pcall(->
      zlib.deflate()(flux, "finish"))
    if ok2 and type(comprime) == "string"
      flux = comprime
      filtre = " /Filter /FlateDecode"
  objets = {
    "<< /Type /Catalog /Pages 2 0 R >>",
    "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    string.format("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %s %s]" .. " /Resources << >> /Contents 4 0 R >>",
      nombre_pdf(largeur), nombre_pdf(hauteur)),
    string.format("<< /Length %d%s >>\nstream\n", #flux, filtre) .. flux .. "\nendstream",
  }
  pdf = { "%PDF-1.4\n%\226\227\207\211\n" }
  offsets = {}
  position = #pdf[1]
  for i, objet in ipairs(objets)
    offsets[i] = position
    bloc = string.format("%d 0 obj\n%s\nendobj\n", i, objet)
    pdf[#pdf + 1] = bloc
    position = position + #bloc
  xref = position
  morceaux = { string.format("xref\n0 %d\n0000000000 65535 f \n", #objets + 1) }
  for i = 1, #objets
    morceaux[#morceaux + 1] = string.format("%010d 00000 n \n", offsets[i])
  morceaux[#morceaux + 1] = string.format("trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n",
    #objets + 1, xref)
  pdf[#pdf + 1] = table.concat(morceaux)
  table.concat(pdf)

echapper_motif = (texte) ->
  (texte\gsub("[^%w]", "%%%0"))

nettoyer_anciens = (prefixe, garder) ->
  dossier_sortie = dossier(prefixe)
  base = prefixe\match("([^/]*)$")
  motif = "^" .. echapper_motif(base) .. "%-(%d+)%.pdf$"
  ok, iter, etat = pcall(lfs.dir, dossier_sortie)
  unless ok
    return nil
  for nom in iter, etat
    n = nom\match(motif)
    if n and tonumber(n) > garder
      os.remove(dossier_sortie .. "/" .. nom)
  nil

ecrire_pdfs = (dessins, prefixe, nom) ->
  contenus = {}
  for i, dessin in ipairs(dessins)
    genre = dessin\sub(1, 1)
    if genre != "T" and genre != "S" and genre != "P"
      return nil, "dessin inconnu : " .. genre
    figure, largeur, hauteur = svg_vers_flux(dessin\sub(2))
    unless figure
      return nil, largeur .. " (dessin " .. i .. ")"
    contenus[i] = pdf_page(figure, largeur, hauteur)
  if #contenus == 0
    return nil, "aucun dessin gravé pour " .. nom
  temps = {}
  for i, contenu in ipairs(contenus)
    cible = prefixe .. "-" .. i .. ".pdf"
    tmp = cible .. ".tmp"
    f, raison = io.open(tmp, "wb")
    unless f
      for _, t in ipairs(temps)
        os.remove(t)
      return nil, "écriture de " .. cible .. " impossible : " .. tostring(raison)
    ok = f\write(contenu)
    ferme, raison2 = f\close()
    if not ok or not ferme
      os.remove(tmp)
      for _, t in ipairs(temps)
        os.remove(t)
      return nil, "écriture de " .. cible .. " impossible : " .. tostring(raison2)
    temps[#temps + 1] = tmp
  for i, tmp in ipairs(temps)
    cible = prefixe .. "-" .. i .. ".pdf"
    ok, raison = systeme.renommer(tmp, cible)
    unless ok
      for j = i, #temps
        os.remove(temps[j])
      return nil, "renommage de " .. cible .. " impossible : " .. tostring(raison)
  nettoyer_anciens(prefixe, #contenus)
  true, #contenus

-- Grave octets et écrit les PDF PREFIXE-N.pdf.
-- Rend vrai, omissions, options ; ou nil, message, code.
M.graver = (octets, nom, prep, prefixe) ->
  dessins, omissions, message, code = scoretk.graver(octets, nom, prep.geometrie, prep.inclure)
  unless dessins
    return nil, message or "gravure impossible", code or 1
  ok, resultat = ecrire_pdfs(dessins, prefixe, nom)
  unless ok
    return nil, resultat, 1
  true, omissions, prep.options

M
