-- Test des modules natifs : scriptorium.com -i tests/natif.lua [OTF TTF [SORTIE]]
-- Charge les dix modules, convertit avec scoretk, mesure un mot avec HarfBuzz avec une police OTF
-- (contours CFF) et une police TTF, puis écrit un PDF d'une page contenant ce
-- mot dans les deux polices. Code de sortie non nul au premier échec.

local function echec(message)
  io.stderr:write("échec : ", message, "\n")
  os.exit(1)
end

local modules = {
  "lpeg", "lfs", "lua-utf8", "lxp", "zlib",
  "justenoughharfbuzz", "justenoughlibtexpdf", "fontmetrics", "svg",
  "scoretk",
}
local m = {}
for _, nom in ipairs(modules) do
  local ok, resultat = pcall(require, nom)
  if not ok or type(resultat) ~= "table" then
    echec("module " .. nom .. " : " .. tostring(resultat))
  end
  m[nom] = resultat
  print("module chargé : " .. nom)
end

-- scoretk : une conversion courte, puis des erreurs rendues sans arrêt.
do
  local abc = "X:1\nK:C\nCDEF|\n"
  local ly, message = m.scoretk.convertir(abc, "abc", "ly")
  if not (ly and ly:find("\\relative") or ly and ly:find("c", 1, true)) then
    echec("scoretk : abc vers ly : " .. tostring(message))
  end
  local r, code
  r, message, code = m.scoretk.convertir("pas une partition", "musicxml", "ly", "faux.xml")
  if r or code ~= 1 or not message:find("^faux%.xml : ") then
    echec("scoretk : entrée abîmée : " .. tostring(message))
  end
  r, message, code = m.scoretk.convertir(abc, "inconnu", "ly")
  if r or code ~= 2 then echec("scoretk : format inconnu : " .. tostring(message)) end
  print("scoretk " .. m.scoretk.version .. " : conversion et erreurs")
end

local otf = arg[1] or os.getenv("SCRIPTORIUM_POLICE_OTF")
local ttf = arg[2] or os.getenv("SCRIPTORIUM_POLICE_TTF")
local sortie = arg[3] or "build/natif.pdf"
if not otf or not ttf then
  echec("polices absentes : arguments OTF TTF, ou SCRIPTORIUM_POLICE_OTF et SCRIPTORIUM_POLICE_TTF")
end
local dossier = sortie:match("^(.*)/[^/]*$")
if dossier and not m.lfs.attributes(dossier) then
  assert(m.lfs.mkdir(dossier))
end

local hb = m.justenoughharfbuzz
local pdf = m.justenoughlibtexpdf
local mot, corps = "Glória", 24
assert(m["lua-utf8"].len(mot) == 6)

local function signature(chemin)
  local f = io.open(chemin, "rb") or echec("police illisible : " .. chemin)
  local s = f:read(4)
  f:close()
  return s
end
if signature(otf) ~= "OTTO" then echec("la police OTF n'a pas de contours CFF : " .. otf) end
if signature(ttf) ~= "\0\1\0\0" then echec("la police TTF n'est pas une TrueType : " .. ttf) end

local function mesurer(chemin)
  local glyphes = { hb._shape(mot, { filename = chemin, index = 0 },
    "Latn", "LTR", "la", corps, "", "") }
  local largeur = 0
  for _, g in ipairs(glyphes) do
    if g.gid == 0 then echec("glyphe manquant dans " .. chemin) end
    largeur = largeur + g.width
  end
  if largeur <= 0 then echec("largeur nulle avec " .. chemin) end
  print(string.format("« %s » en %d pt : %.3f pt, %d glyphes (%s)",
    mot, corps, largeur, #glyphes, chemin))
  return glyphes
end

local mesures = { { otf, mesurer(otf) }, { ttf, mesurer(ttf) } }

-- A6 en points ; origine des ordonnées en bas de page.
pdf.init(sortie, 298, 420, "scriptorium")
pdf.beginpage()
for i, mesure in ipairs(mesures) do
  local chemin, glyphes = mesure[1], mesure[2]
  local police = pdf.loadfont({ tempfilename = chemin, index = 0, pointsize = corps })
  if police < 0 then echec("libtexpdf ne charge pas " .. chemin) end
  local x, y = 36, 420 - 60 * i
  for _, g in ipairs(glyphes) do
    -- Identifiant de glyphe sur deux octets, gros-boutiste.
    local code = string.char(g.gid // 256, g.gid % 256)
    pdf.setstring(x + (g.x_offset or 0), y + (g.y_offset or 0),
      code, #code, police, g.glyphAdvance)
    x = x + g.width
  end
end
pdf.endpage()
pdf.finish()

-- Une sortie bien plus longue que le tampon de lauxlib (cas des PNG de
-- lettrine) : voir scripts/bibliotheques.sh.
do
  local clair = string.rep("scriptorium ", 200000)
  local comprime = m.zlib.deflate()(clair, "finish")
  if m.zlib.inflate()(comprime) ~= clair then echec("zlib : aller-retour") end
  -- Entrée non compressible : la sortie de deflate dépasse aussi le tampon.
  local octets = {}
  for i = 1, 200000 do octets[i] = string.char(math.random(0, 255)) end
  clair = table.concat(octets)
  if m.zlib.inflate()((m.zlib.deflate()(clair, "finish"))) ~= clair then
    echec("zlib : aller-retour incompressible")
  end
  print("zlib : grands aller-retours")
end

local taille = m.lfs.attributes(sortie, "size")
if not taille or taille == 0 then echec("PDF non écrit : " .. sortie) end
print(string.format("PDF écrit : %s (%d octets)", sortie, taille))
