-- Test des modules natifs : scriptorium.com -i tests/natif.lua [OTF TTF [SORTIE]]
-- Charge les dix modules, convertit avec scoretk, mesure un mot avec HarfBuzz avec une police OTF
-- (contours CFF) et une police TTF, puis écrit un PDF d'une page contenant ce
-- mot dans les deux polices. Code de sortie non nul au premier échec.

echec = (message) ->
  io.stderr\write "échec : ", message, "\n"
  os.exit 1

modules = {
  "lpeg", "lfs", "lua-utf8", "lxp", "zlib",
  "justenoughharfbuzz", "justenoughlibtexpdf", "fontmetrics", "svg",
  "scoretk",
}
m = {}
for _, nom in ipairs modules
  ok, resultat = pcall require, nom
  if not ok or type(resultat) != "table"
    echec "module " .. nom .. " : " .. tostring resultat
  m[nom] = resultat
  print "module chargé : " .. nom

-- scoretk : une conversion courte, puis des erreurs rendues sans arrêt.
abc = "X:1\nK:C\nCDEF|\n"
ly, message = m.scoretk.convertir abc, "abc", "ly"
unless ly and (ly\find("\\relative") or ly\find("c", 1, true))
  echec "scoretk : abc vers ly : " .. tostring message
r, message, code = m.scoretk.convertir "pas une partition", "musicxml", "ly", "faux.xml"
if r or code != 1 or not message\find "^faux%.xml : "
  echec "scoretk : entrée abîmée : " .. tostring message
r, message, code = m.scoretk.convertir abc, "inconnu", "ly"
if r or code != 2
  echec "scoretk : format inconnu : " .. tostring message
print "scoretk " .. m.scoretk.version .. " : conversion et erreurs" 

otf = arg[1] or os.getenv "SCRIPTORIUM_POLICE_OTF"
ttf = arg[2] or os.getenv "SCRIPTORIUM_POLICE_TTF"
sortie = arg[3] or "build/natif.pdf"
if not otf or not ttf
  echec "polices absentes : arguments OTF TTF, ou SCRIPTORIUM_POLICE_OTF et SCRIPTORIUM_POLICE_TTF"
dossier = sortie\match "^(.*)/[^/]*$"
if dossier and not m.lfs.attributes dossier
  assert m.lfs.mkdir dossier

hb = m.justenoughharfbuzz
pdf = m.justenoughlibtexpdf
mot, corps = "Glória", 24
assert m["lua-utf8"].len(mot) == 6

signature = (chemin) ->
  f = io.open(chemin, "rb") or echec "police illisible : " .. chemin
  s = f\read 4
  f\close!
  s

mesurer = (chemin) ->
  glyphes = { hb._shape mot, { filename: chemin, index: 0 }, "Latn", "LTR", "la", corps, "", "" }
  largeur = 0
  for _, g in ipairs glyphes
    if g.gid == 0
      echec "glyphe manquant dans " .. chemin
    largeur = largeur + g.width
  if largeur <= 0
    echec "largeur nulle avec " .. chemin
  print string.format("« %s » en %d pt : %.3f pt, %d glyphes (%s)",
    mot, corps, largeur, #glyphes, chemin)
  glyphes

if signature(otf) != "OTTO"
  echec "la police OTF n'a pas de contours CFF : " .. otf
if signature(ttf) != "\0\1\0\0"
  echec "la police TTF n'est pas une TrueType : " .. ttf

mesures = { { otf, mesurer(otf) }, { ttf, mesurer(ttf) } }

-- A6 en points ; origine des ordonnées en bas de page.
pdf.init sortie, 298, 420, "scriptorium"
pdf.beginpage!
for i, mesure in ipairs mesures
  chemin, glyphes = mesure[1], mesure[2]
  police = pdf.loadfont { tempfilename: chemin, index: 0, pointsize: corps }
  if police < 0
    echec "libtexpdf ne charge pas " .. chemin
  x, y = 36, 420 - 60 * i
  for _, g in ipairs glyphes
    -- Identifiant de glyphe sur deux octets, gros-boutiste.
    code = string.char g.gid // 256, g.gid % 256
    pdf.setstring x + (g.x_offset or 0), y + (g.y_offset or 0),
      code, #code, police, g.glyphAdvance
    x = x + g.width
pdf.endpage!
pdf.finish!

-- Une sortie bien plus longue que le tampon de lauxlib (cas des PNG de
-- lettrine) : voir scripts/bibliotheques.sh.
clair = string.rep "scriptorium ", 200000
comprime = m.zlib.deflate!!(clair, "finish")
if m.zlib.inflate!!(comprime) != clair
  echec "zlib : aller-retour"
-- Entrée non compressible : la sortie de deflate dépasse aussi le tampon.
octets = {}
for i = 1, 200000
  octets[i] = string.char math.random 0, 255
clair = table.concat octets
if m.zlib.inflate!!((m.zlib.deflate!!(clair, "finish"))) != clair
  echec "zlib : aller-retour incompressible"
print "zlib : grands aller-retours" 

taille = m.lfs.attributes sortie, "size"
if not taille or taille == 0
  echec "PDF non écrit : " .. sortie
print string.format "PDF écrit : %s (%d octets)", sortie, taille
return
