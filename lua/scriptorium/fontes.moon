-- Polices du document : lues dans un seul dossier (tables « name », « OS/2 »,
-- « head » et « cmap »). Aucune police de l'hôte n'est consultée.

lfs = require("lfs")

fontes = {}

-- Polices livrées dans l'exécutable : /zip/sile/polices/.
EMBARQUEES = "/zip/sile/polices"

local dossier, liste

fontes.dossier = (chemin) ->
  dossier, liste = chemin, nil

u16 = (s, i) ->
  (string.unpack(">I2", s, i))

u32 = (s, i) ->
  (string.unpack(">I4", s, i))

utf16 = (s) ->
  r, i = {}, 1
  while i + 1 <= #s
    c = u16(s, i)
    i = i + 2
    if c >= 0xD800 and c < 0xDC00 and i + 1 <= #s
      c = 0x10000 + (c - 0xD800) * 1024 + (u16(s, i) - 0xDC00)
      i = i + 2
    r[#r + 1] = utf8.char(c)
  table.concat(r)

noms = (t) ->
  r, rang = {}, {}
  n, debut = u16(t, 3), u16(t, 5)
  for k = 0, n - 1
    p = 7 + 12 * k
    plateforme, codage, langue, id = u16(t, p), u16(t, p + 2), u16(t, p + 4), u16(t, p + 6)
    taille, decalage = u16(t, p + 8), u16(t, p + 10)
    brut = t\sub(debut + decalage + 1, debut + decalage + taille)
    local valeur, priorite
    if plateforme == 3 and (codage == 1 or codage == 10)
      valeur, priorite = utf16(brut), langue == 0x409 and 3 or 2
    elseif plateforme == 1 and codage == 0
      valeur, priorite = brut, 1
    if valeur and priorite > (rang[id] or 0)
      r[id], rang[id] = valeur, priorite
  r

-- Vrai si la table cmap couvre le point de code c (formats 4 et 12).
couvre_cmap = (cmap, c) ->
  for k = 0, u16(cmap, 3) - 1
    d = u32(cmap, 9 + 8 * k) + 1
    format = u16(cmap, d)
    if format == 4 and c <= 0xFFFF
      x2 = u16(cmap, d + 6)
      for s = 0, x2 - 2, 2
        fin, debut = u16(cmap, d + 14 + s), u16(cmap, d + 16 + x2 + s)
        if c >= debut and c <= fin
          delta, ro = u16(cmap, d + 16 + 2 * x2 + s), u16(cmap, d + 16 + 3 * x2 + s)
          if ro == 0
            return (c + delta) % 65536 != 0
          return u16(cmap, d + 16 + 3 * x2 + s + ro + 2 * (c - debut)) != 0
    elseif format == 12
      for g = 0, u32(cmap, d + 12) - 1
        p = d + 16 + 12 * g
        if c >= u32(cmap, p) and c <= u32(cmap, p + 4)
          return true
  false

lire = (chemin) ->
  f = assert(io.open(chemin, "rb"))
  s = f\read("a")
  f\close()
  signature = s\sub(1, 4)
  if signature != "OTTO" and signature != "\0\1\0\0" and signature != "true"
    error("police non prise en charge (ni OpenType ni TrueType simple) : " .. chemin)
  tables = {}
  for k = 0, u16(s, 5) - 1
    p = 13 + 16 * k
    tables[s\sub(p, p + 3)] = s\sub(u32(s, p + 8) + 1, u32(s, p + 8) + u32(s, p + 12))
  n = noms(assert(tables.name, "police sans table name : " .. chemin))
  graisse, italique, oblique = 400, false, false
  os2 = tables["OS/2"]
  if os2
    graisse = u16(os2, 5)
    selection = u16(os2, 63)
    italique, oblique = (selection & 1) != 0, (selection & 0x200) != 0
  elseif tables.head
    style = u16(tables.head, 45)
    graisse, italique = ((style & 1) != 0 and 700 or 400), (style & 2) != 0
  familles = {}
  if n[16]
    familles[#familles + 1] = n[16]
  if n[1] and n[1] != n[16]
    familles[#familles + 1] = n[1]
  {
    fichier: chemin,
    familles: familles,
    style: n[17] or n[2] or "",
    complet: n[4],
    graisse: graisse,
    italique: italique or oblique,
    cmap: tables.cmap,
  }

-- Fichiers .otf/.ttf d'un dossier (sans sous-dossiers), nom -> chemin ;
-- unix.opendir lit aussi /zip. Un dossier absent ne rend rien.
fichiers_du_dossier = (chemin) ->
  r = {}
  if not chemin or chemin == ""
    return r
  ok, repertoire = pcall(unix.opendir, chemin)
  if not ok or not repertoire
    return r
  for nom in repertoire
    if nom != "." and nom != ".." and nom\lower()\match("%.[ot]tf$")
      entree = chemin .. "/" .. nom
      etat = unix.stat(entree)
      if etat and unix.S_ISREG(etat\mode())
        r[nom] = entree
  r

local embarquees

fichiers_embarques = ->
  unless embarquees
    embarquees = fichiers_du_dossier(EMBARQUEES)
  embarquees

-- Règle unique de résolution des polices : pour un même nom de fichier, le
-- premier dossier de « dossiers » l'emporte ; les polices de l'exécutable
-- (/zip/sile/polices) viennent en dernier recours. Rend nom de fichier -> chemin.
table_polices = (dossiers) ->
  r = {}
  for _, d in ipairs(dossiers or {})
    for nom, chemin in pairs(fichiers_du_dossier(d))
      unless r[nom]
        r[nom] = chemin
  for nom, chemin in pairs(fichiers_embarques())
    unless r[nom]
      r[nom] = chemin
  r

-- Polices retenues par la règle unique, triées par nom de fichier.
fontes.choisir = (dossiers) ->
  r = {}
  for nom, chemin in pairs(table_polices(dossiers))
    r[#r + 1] = { nom: nom, chemin: chemin }
  table.sort(r, (a, b) -> a.nom < b.nom)
  r

-- Chemin de la police de nom de fichier « nom » selon la même règle.
fontes.chemin = (nom, dossiers) ->
  table_polices(dossiers)[nom]

-- Comme fontconfig : casse et espaces ignorées.
cle = (nom) ->
  (nom\lower()\gsub("%s+", ""))

-- Face désignée par une spécification « Famille[:style=…] » (style Italic,
-- Bold, Bold Italic, Semibold…) dans les dossiers de la règle unique : rend
-- { nom = nom du fichier, chemin = chemin } ou nil.
fontes.face = (spec, dossiers) ->
  return nil unless type(spec) == "string" and spec != ""
  famille, style = spec\match("^([^:]+):style=(.*)$")
  unless famille
    famille, style = spec, nil
  cible = cle(famille)
  graisse, italique = 400, false
  if style
    s = style\lower()
    if s\find("semibold", 1, true) or s\find("smbd", 1, true)
      graisse = 600
    elseif s\find("bold", 1, true)
      graisse = 700
    italique = s\find("italic", 1, true) != nil
  meilleur, score = nil, nil
  for _, entree in ipairs(fontes.choisir(dossiers))
    ok, police = pcall(lire, entree.chemin)
    continue unless ok
    for _, f in ipairs(police.familles)
      if cle(f) == cible
        s = math.abs(police.graisse - graisse)
        if police.italique != italique
          s = s + 10000
        if style and police.style and cle(police.style) != cle(style)
          s = s + 1000
        if not score or s < score
          meilleur, score = { nom: entree.nom, chemin: entree.chemin }, s
  meilleur

-- Familles des polices retenues par la règle unique, triées.
fontes.familles_choisies = (dossiers) ->
  vues, r = {}, {}
  for _, entree in ipairs(fontes.choisir(dossiers))
    ok, police = pcall(lire, entree.chemin)
    nom = ok and police.familles[1]
    if nom and not vues[nom]
      vues[nom] = true
      r[#r + 1] = nom
  table.sort(r)
  r

fontes.liste = ->
  if liste
    return liste
  if not dossier or lfs.attributes(dossier, "mode") != "directory"
    error("dossier des polices introuvable : " .. tostring(dossier) .. " (un document fournit ses polices dans « fonts/ »)", 0)
  fichiers = {}
  parcourir = (d) ->
    for nom in lfs.dir(d)
      if nom != "." and nom != ".."
        chemin = d .. "/" .. nom
        if lfs.attributes(chemin, "mode") == "directory"
          parcourir(chemin)
        elseif nom\lower()\match("%.[ot]tf$")
          fichiers[#fichiers + 1] = chemin
  parcourir(dossier)
  table.sort(fichiers)
  r = {}
  for i, chemin in ipairs(fichiers)
    r[i] = lire(chemin)
  liste = r
  r

-- Meilleure police de la famille, ou nil si la famille est absente.
fontes.trouver = (famille, graisse, italique, style) ->
  voulue = cle(famille)
  local meilleure, score, nom
  for _, police in ipairs(fontes.liste())
    for _, f in ipairs(police.familles)
      if cle(f) == voulue
        s = math.abs(police.graisse - graisse)
        if police.italique != italique
          s = s + 10000
        if style and cle(police.style) != cle(style)
          s = s + 1000
        if not score or s < score
          meilleure, score, nom = police, s, f
  meilleure, nom

-- Noms des familles du dossier, triés.
fontes.familles = ->
  vues, r = {}, {}
  for _, police in ipairs(fontes.liste())
    nom = police.familles[1]
    if nom and not vues[nom]
      vues[nom] = true
      r[#r + 1] = nom
  table.sort(r)
  r

-- Famille à prendre si « voulue » est absente : Linux Libertine O, sinon celle
-- de la première police. Rien si « voulue » est là ou sans police lisible.
fontes.defaut = (voulue) ->
  ok, liste_polices = pcall(fontes.liste)
  if not ok or (voulue and fontes.trouver(voulue, 400, false))
    return nil
  _, nom = fontes.trouver("Linux Libertine O", 400, false)
  nom or (liste_polices[1] and liste_polices[1].familles[1])

fontes.couvre = (police, points) ->
  unless police.cmap
    return false
  for _, c in ipairs(points)
    unless couvre_cmap(police.cmap, c)
      return false
  true

fontes
