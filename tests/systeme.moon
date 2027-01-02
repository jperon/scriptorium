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

-- Destination existante refusée et laissée intacte.
dest_existant = dossier .. "/existant"
assert(unix.makedirs(dest_existant))
f = io.open(dest_existant .. "/garde.txt", "w")
assert(f)
f\write("garde")
f\close()
ok4, err4 = systeme.copier_repli(src3, dest_existant)
if ok4
  echec "copier_repli aurait dû refuser une destination existante"
unless err4 and tostring(err4)\match("destination déjà présente")
  echec "copier_repli : message inattendu : " .. tostring(err4)
if lfs.attributes(dest_existant .. "/garde.txt", "mode") != "file"
  echec "copier_repli : destination modifiée"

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



-- garder_detache et execve avec un unix et un GetHostOs factices.
unix_reel = _G.unix
GetHostOs_reel = _G.GetHostOs
os_getenv_reel = os.getenv
eacces = unix_reel.EACCES

-- Windows, variable présente : setsid appelé.
env_detache = "1"
setsid_appels = 0
temps = 0
fake_unix = {
  EACCES: eacces,
  setsid: -> setsid_appels = setsid_appels + 1,
  clock_gettime: ->
    temps = temps + 0.02
    temps,
  nanosleep: (s, ns) -> nil,
  execve: (prog, args, env) -> nil,
}
_G.unix = fake_unix
_G.GetHostOs = -> "WINDOWS"
os.getenv = (nom) -> if nom == "SCRIPTORIUM_DETACHE" then env_detache else nil
systeme.garder_detache()
if setsid_appels != 1
  echec "garder_detache : setsid attendu sous Windows avec variable (obtenu " .. tostring(setsid_appels) .. ")"

-- Windows, variable vide : setsid non appelé.
env_detache = ""
setsid_appels = 0
systeme.garder_detache()
if setsid_appels != 0
  echec "garder_detache : setsid inattendu sans variable"

-- Hors Windows : setsid non appelé, même avec la variable.
env_detache = "1"
setsid_appels = 0
_G.GetHostOs = -> "LINUX"
systeme.garder_detache()
if setsid_appels != 0
  echec "garder_detache : setsid inattendu hors Windows"

-- execve : EACCES deux fois puis succès simulé (3 appels).
_G.GetHostOs = -> "WINDOWS"
appels = 0
temps = 0
fake_unix.execve = (prog, args, env) ->
  appels = appels + 1
  if appels <= 2
    return nil, eacces
  return nil
ok, err = systeme.execve("prog", { "prog" }, { "X=1" })
if appels != 3
  echec "execve : attendu 3 appels (EACCES x2 puis succès), obtenu " .. tostring(appels)

-- execve : autre erreur, un seul essai.
appels = 0
temps = 0
fake_unix.execve = (prog, args, env) ->
  appels = appels + 1
  return nil, 1
systeme.execve("prog", { "prog" }, { "X=1" })
if appels != 1
  echec "execve : attendu 1 appel pour autre erreur, obtenu " .. tostring(appels)

-- execve : hors Windows, un seul essai même sur EACCES.
_G.GetHostOs = -> "LINUX"
appels = 0
temps = 0
fake_unix.execve = (prog, args, env) ->
  appels = appels + 1
  return nil, eacces
systeme.execve("prog", { "prog" }, { "X=1" })
if appels != 1
  echec "execve : attendu 1 appel hors Windows, obtenu " .. tostring(appels)

-- Restauration des globales.
_G.unix = unix_reel
_G.GetHostOs = GetHostOs_reel
os.getenv = os_getenv_reel

print "systeme : réussi"