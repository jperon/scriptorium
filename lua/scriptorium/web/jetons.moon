-- Jetons git en mémoire partagée (mapshared), jamais sur disque.
-- Repli : absent / en échec => jeton redemandé, rien ne plante.

M = {}

TAILLE = 16 * 1024
EN_TETE = 24 -- mot 0: verrou (8), mot 1: horodatage (8), offset 16: longueur (4), payload à 24
MAX_ENTREES = 32
ATTENTE_NS = 10000000
ESSAIS_MAX = 200

memoire = nil
disponible = false

maintenant = ->
  if unix and unix.clock_gettime and unix.CLOCK_MONOTONIC
    sec, nsec = unix.clock_gettime(unix.CLOCK_MONOTONIC)
    if sec
      return sec + (nsec or 0) / 1000000000
  os.time()

origine_de = (adresse) ->
  return nil if type(adresse) != "string"
  schema, reste = adresse\match("^([%a][%w%+%.%-]*)://(.*)$")
  return nil unless schema and reste
  autorite = reste\match("^([^/]+)")
  return nil unless autorite
  schema\lower() .. "://" .. autorite\lower()

lire_octets = (debut, n) ->
  ok, v = pcall(() -> memoire\read(debut, n))
  return nil unless ok
  v

ecrire_octets = (debut, texte) ->
  ok = pcall(() -> memoire\write(debut, texte, #texte))
  ok

lire_u32 = (debut) ->
  s = lire_octets(debut, 4)
  return nil unless s and #s == 4
  (string.unpack("<I4", s))

ecrire_u32 = (debut, n) ->
  ecrire_octets(debut, string.pack("<I4", n))

prendre_verrou = ->
  return false unless disponible
  pid = unix.getpid()
  for _ = 1, ESSAIS_MAX
    ok, old = memoire\cmpxchg(0, 0, pid)
    if ok
      memoire\store(1, math.floor(maintenant()))
      return true
    if type(old) == "number" and old > 0
      age = maintenant() - ((memoire\load(1) or 0))
      vivant = false
      ok_kill, res = pcall(unix.kill, old, 0)
      if ok_kill and res
        vivant = true
      if (not vivant) or age > 5
        ok2, _ = memoire\cmpxchg(0, old, pid)
        if ok2
          memoire\store(1, math.floor(maintenant()))
          return true
    pcall(unix.nanosleep, 0, ATTENTE_NS)
  false

lacher_verrou = ->
  return false unless disponible
  pid = unix.getpid()
  pcall(() -> memoire\cmpxchg(0, pid, 0))
  true

lire_table = ->
  return {} unless disponible
  n = lire_u32(16)
  return {} unless n and n > 0 and n <= (TAILLE - EN_TETE)
  texte = lire_octets(EN_TETE, n)
  return {} unless texte and #texte == n
  ok, t = pcall(DecodeJson, texte)
  if ok and type(t) == "table"
    return t
  {}

ecrire_table = (t) ->
  return false unless disponible
  ok, texte = pcall(EncodeJson, t)
  return false unless ok and type(texte) == "string"
  return false if #texte > (TAILLE - EN_TETE)
  ecrire_u32(16, #texte)
  ecrire_octets(EN_TETE, texte)
  true

avec_verrou = (f) ->
  return nil unless disponible
  unless prendre_verrou()
    return nil
  ok, r1, r2 = pcall(f)
  lacher_verrou()
  if ok
    return r1, r2
  nil

M.demarrer = ->
  disponible = false
  memoire = nil
  unless unix and unix.mapshared
    return false
  ok, mem = pcall(unix.mapshared, TAILLE)
  unless ok and mem
    return false
  memoire = mem
  ok_init = pcall(() ->
    -- initialiser seulement si vide
    lock = memoire\load(0)
    n = lire_u32(16)
    if lock == 0 and (n == nil or n == 0)
      memoire\store(0, 0)
      memoire\store(1, 0)
      ecrire_u32(16, 0)
  )
  unless ok_init
    memoire = nil
    return false
  disponible = true
  true

M.origine = origine_de

M.lire = (adresse) ->
  origine = origine_de(adresse)
  return nil unless origine
  entree = nil
  avec_verrou(() ->
    t = lire_table()
    e = t[origine]
    if type(e) == "table" and type(e.jeton) == "string" and e.jeton != ""
      entree = {
        utilisateur: type(e.utilisateur) == "string" and e.utilisateur or "",
        jeton: e.jeton,
      }
    nil
  )
  entree

M.retenir = (adresse, utilisateur, jeton) ->
  origine = origine_de(adresse)
  return false unless origine
  return false if type(jeton) != "string" or jeton == ""
  util = type(utilisateur) == "string" and utilisateur or ""
  ok = avec_verrou(() ->
    t = lire_table()
    n = 0
    for _ in pairs(t)
      n += 1
    unless t[origine]
      if n >= MAX_ENTREES
        for k in pairs(t)
          t[k] = nil
          break
    t[origine] = { utilisateur: util, jeton: jeton }
    ecrire_table(t)
    true
  )
  ok == true

M.oublier = (adresse) ->
  origine = origine_de(adresse)
  return false unless origine
  ok = avec_verrou(() ->
    t = lire_table()
    t[origine] = nil
    ecrire_table(t)
    true
  )
  ok == true

M.disponible = ->
  disponible

return M
