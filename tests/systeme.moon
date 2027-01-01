-- Test du module système : scriptorium.com -i tests/systeme.lua
-- Conversion de chemins, renommage et lien/copie de repli. Code de sortie
-- non nul au premier échec.

echec = (message) ->
  io.stderr\write "échec : ", message, "\n"
  os.exit 1

systeme = require "scriptorium.systeme"
lfs = require "lfs"
unix = _G.unix

-- convertir : cas Windows, testés sous Linux comme fonction pure.
cas_conversion = {
  { [[D:\a b\c]], "/D/a b/c" },
  { "d:/x", "/d/x" },
  { [["C:\x"]], "/C/x" },
  { "C:", "/C/" },
  { "C:x", "C:x" },
  { "/d/x", "/d/x" },
  { [[relatif\a]], "relatif/a" },
  { "", "" },
  { nil, nil },
}
for _, c in ipairs cas_conversion
  obtenu = systeme.convertir(c[1])
  if obtenu != c[2]
    echec "convertir " .. tostring(c[1]) .. " : obtenu " .. tostring(obtenu) ..
      ", attendu " .. tostring(c[2])

-- chemin : inchangé sous Linux.
for _, texte in ipairs { "D:\\a", "/d/x", "relatif", "", nil }
  if systeme.chemin(texte) != texte
    echec "chemin doit être inchangé sous Linux : " .. tostring(texte)

-- Dossier temporaire.
dossier = "/tmp/systeme-" .. tostring(unix.getpid())
assert(unix.makedirs(dossier))

-- renommer.
src = dossier .. "/a"
dst = dossier .. "/b"
f = io.open(src, "w")
assert(f)
f\write("x")
f\close()
ok, err = systeme.renommer(src, dst)
unless ok
  echec "renommer : " .. tostring(err)
if not lfs.attributes(dst, "mode")
  echec "renommer : destination absente"

-- relier.
src2 = dossier .. "/src"
dst2 = dossier .. "/lien"
f = io.open(src2, "w")
assert(f)
f\write("y")
f\close()
ok2, err2 = systeme.relier(src2, dst2)
unless ok2
  echec "relier : " .. tostring(err2)
if not lfs.attributes(dst2, "mode")
  echec "relier : destination absente"

-- Copie de repli appelée directement.
src3 = dossier .. "/orig"
dst3 = dossier .. "/copie"
assert(unix.makedirs(src3))
f = io.open(src3 .. "/fichier.txt", "w")
assert(f)
f\write("z")
f\close()
ok3, err3 = systeme.copier_repli(src3, dst3)
unless ok3
  echec "copier_repli : " .. tostring(err3)
if lfs.attributes(dst3 .. "/fichier.txt", "mode") != "file"
  echec "copier_repli : fichier manquant"

-- Nettoyage.
supprimer = (chemin) ->
  attr = lfs.attributes(chemin, "mode")
  if attr == "directory"
    for nom in lfs.dir(chemin)
      continue if nom == "." or nom == ".."
      supprimer(chemin .. "/" .. nom)
    unix.rmdir(chemin)
  else
    os.remove(chemin)
supprimer(dossier)

print "systeme : réussi"