-- Abstraction des différences d'exploitation (Windows et autres). Sans
-- dépendance sur le web. Sous Windows, les chemins reçus sont convertis en
-- forme POSIX (/D/...) et les renommages et liens symboliques sont tolérants.

lfs = require "lfs"

M = {}

-- Vrai sous Windows (redbean/cosmopolitan).
M.windows = ->
  gh = _G.GetHostOs
  return type(gh) == "function" and gh() == "WINDOWS"

-- Conversion pure d'un chemin Windows en forme POSIX. Exposée pour les tests.
M.convertir = (texte) ->
  if texte == nil
    return nil
  s = texte
  if type(s) == "string" and #s >= 2
    premier = s\sub(1, 1)
    dernier = s\sub(-1)
    if (premier == '"' and dernier == '"') or (premier == "'" and dernier == "'")
      s = s\sub(2, #s - 1)
  s = (s\gsub("\\", "/"))
  s = (s\gsub("^([A-Za-z]):/(.*)$", "/%1/%2"))
  s = (s\gsub("^([A-Za-z]):$", "/%1/"))
  return s

-- Chemin reçu de l'utilisateur : conversion sous Windows seulement ; ailleurs,
-- inchangé.
M.chemin = (texte) ->
  if M.windows()
    return M.convertir(texte)
  return texte

errno_de = (err) ->
  if type(err) == "table" or type(err) == "userdata"
    ok, n = pcall(-> err\errno())
    if ok
      return n
  if type(err) == "number"
    return err
  return

copier_fichier = (source, destination) ->
  entree = io.open(source, "rb")
  if not entree
    return false, "source illisible : " .. tostring(source)
  sortie = io.open(destination, "wb")
  if not sortie
    entree\close()
    return false, "destination inouvrable : " .. tostring(destination)
  ok = true
  while true
    bloc = entree\read(65536)
    if not bloc
      break
    if not sortie\write(bloc)
      ok = false
      break
  entree\close()
  sortie\close()
  if not ok
    pcall(os.remove, destination)
    return false, "copie interrompue"
  return true, nil

copier_dossier = (source, destination) ->
  lfs.mkdir(destination)
  for nom in lfs.dir(source)
    continue if nom == "." or nom == ".."
    s = source .. "/" .. nom
    d = destination .. "/" .. nom
    attr = lfs.attributes(s, "mode")
    ok, err = nil, nil
    if attr == "directory"
      lfs.mkdir(d)
      ok, err = copier_dossier(s, d)
    else
      ok, err = copier_fichier(s, d)
    unless ok
      return false, err
  return true, nil

copier_repli = (source, destination) ->
  if lfs.symlinkattributes(destination)
    return false, "destination déjà présente : " .. destination
  attr_src = lfs.attributes(source, "mode")
  if attr_src == "directory"
    lfs.mkdir(destination)
    return copier_dossier(source, destination)
  return copier_fichier(source, destination)

-- Renommage tolérant sous Windows.
M.renommer = (source, destination) ->
  ok, err = unix.rename(source, destination)
  unless M.windows()
    return ok, err
  if ok
    return ok, err
  errnum = errno_de(err)
  if errnum != unix.EACCES and errnum != unix.EPERM and errnum != unix.EBUSY
    return ok, err
  for i = 1, 40
    unix.nanosleep(0, 50000000)
    ok, err = unix.rename(source, destination)
    if ok
      return ok, err
    errnum = errno_de(err)
    if errnum != unix.EACCES and errnum != unix.EPERM and errnum != unix.EBUSY
      return ok, err
  return ok, err

-- Lien symbolique, avec copie de repli sous Windows.
M.relier = (source, destination) ->
  ok, err = unix.symlink(source, destination)
  unless M.windows()
    return ok, err
  if ok
    return ok, err
  return copier_repli(source, destination)

-- Expose la copie de repli pour les tests.
M.copier_repli = copier_repli

-- Sous Windows, setsid() ne fait que poser, dans ce processus, un drapeau
-- « sans console » appliqué aux processus créés ensuite (fork le garde, execve
-- le remet à zéro dans le nouveau programme) : chaque programme de la chaîne
-- doit l'appeler lui-même, sinon ses fils reçoivent une console et l'execve
-- suivant (scriptorium.com sile) meurt avant sa première instruction.
M.garder_detache = ->
  if M.windows()
    env = os.getenv("SCRIPTORIUM_DETACHE")
    if env and env != ""
      unix.setsid()
  return

-- Comme unix.execve (ne revient qu'en cas d'échec, rend nil, erreur), mais sous
-- Windows EACCES (win32 5) peut survenir juste après la mort du père dans le
-- double fork, l'ancien processus restant connu un court instant : réessayer
-- suffit.
M.execve = (programme, arguments, environnement) ->
  unless M.windows()
    return unix.execve(programme, arguments, environnement)
  maintenant = ->
    s, ns = unix.clock_gettime()
    if ns == nil
      return s
    s + ns / 1000000000
  debut = maintenant()
  while true
    ok, err = unix.execve(programme, arguments, environnement)
    errnum = errno_de(err)
    if errnum != unix.EACCES
      return ok, err
    if maintenant() - debut >= 3
      return ok, err
    unix.nanosleep(0, 20000000)

return M
