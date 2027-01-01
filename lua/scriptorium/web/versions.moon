-- Versions précédentes d'un fichier éditable : l'ancien texte est conservé
-- juste avant qu'un enregistrement le remplace par un texte différent, dans
-- <dossier éditable>/versions/<chemin relatif>/<horodatage UTC>.txt.
-- Une version manquée ne doit jamais empêcher l'enregistrement.

M = {}

systeme = require "scriptorium.systeme"

-- Constantes de la conservation et de l'affichage des versions.
DELAI_MIN = 5 * 60        -- une version au plus par tranche de 5 minutes
MAX_VERSIONS = 30         -- versions gardées par fichier
TAILLE_DIFF_MAX = 64 * 1024 -- caractères au-delà : texte seul, sans diff
LIGNES_DIFF_MAX = 400     -- lignes au-delà : texte seul, sans diff
MOTIF_ID = "^%d%d%d%d%d%d%d%dT%d%d%d%d%d%dZ$"

M.DELAI_MIN = DELAI_MIN
M.MAX_VERSIONS = MAX_VERSIONS
M.TAILLE_DIFF_MAX = TAILLE_DIFF_MAX
M.LIGNES_DIFF_MAX = LIGNES_DIFF_MAX
M.MOTIF_ID = MOTIF_ID

mois = { "janvier", "février", "mars", "avril", "mai", "juin", "juillet",
  "août", "septembre", "octobre", "novembre", "décembre" }

lire_fichier = (chemin) ->
  f = io.open(chemin, "rb")
  unless f
    return nil
  s = f\read("a")
  f\close()
  s

est_dossier = (chemin) ->
  etat = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
  etat != nil and unix.S_ISDIR(etat\mode())

-- Chemin relatif d'un fichier du dossier éditable : segments sans point
-- initial ni antislashe, comme les chemins d'inclusion.
rel_valide = (rel) ->
  if type(rel) != "string" or rel == "" or #rel > 4096
    return false
  if rel\sub(1, 1) == "/" or rel\find("\\", 1, true) or rel\sub(-1) == "/" or rel\find("\0", 1, true)
    return false
  for segment in (rel .. "/")\gmatch("(.-)/")
    if segment == "" or segment\sub(1, 1) == "." or not segment\match("^[A-Za-z0-9._-]+$")
      return false
  true

bissextile = (annee) ->
  annee % 4 == 0 and (annee % 100 != 0 or annee % 400 == 0)

jours_dans_mois = (annee, m) ->
  if m == 2
    return bissextile(annee) and 29 or 28
  if m == 4 or m == 6 or m == 9 or m == 11
    return 30
  31

-- Jours depuis 1970-01-01 pour une date grégorienne (UTC).
jours_civils = (annee, m, jour) ->
  if m <= 2
    annee = annee - 1
  ere = math.floor(annee / 400)
  dan_ere = annee - ere * 400
  mois_depuis_mars = m > 2 and m - 3 or m + 9
  jour_annee = math.floor((153 * mois_depuis_mars + 2) / 5) + jour - 1
  jour_ere = dan_ere * 365 + math.floor(dan_ere / 4) - math.floor(dan_ere / 100) + jour_annee
  ere * 146097 + jour_ere - 719468

-- Secondes depuis l'époque d'un identifiant strict, ou nil. Le motif borne
-- l'identifiant à seize chiffres et lettres ; ce n'est jamais un chemin.
M.temps = (id) ->
  if type(id) != "string" or #id != 16 or not id\match(MOTIF_ID)
    return nil
  annee, m, jour, heure, minute, seconde = id\match("^(%d%d%d%d)(%d%d)(%d%d)T(%d%d)(%d%d)(%d%d)Z$")
  annee, m, jour = tonumber(annee), tonumber(m), tonumber(jour)
  heure, minute, seconde = tonumber(heure), tonumber(minute), tonumber(seconde)
  if m < 1 or m > 12 or jour < 1 or jour > jours_dans_mois(annee, m) or heure > 23 or minute > 59 or seconde > 59
    return nil
  jours_civils(annee, m, jour) * 86400 + heure * 3600 + minute * 60 + seconde

M.id_valide = (id) ->
  M.temps(id) != nil

heure_francaise = (d) ->
  ("%d h %02d")\format(d.hour, d.min)

-- Date complète en français, heure locale : « 25 décembre 2026 à 14 h 32 ».
M.date_complete = (secondes) ->
  d = os.date("*t", secondes)
  jour = d.day == 1 and "1er" or tostring(d.day)
  jour .. " " .. mois[d.month] .. " " .. d.year .. " à " .. heure_francaise(d)

-- Date d'une version : « aujourd’hui à 14 h 32 » le jour même, date complète
-- sinon.
M.date_fr = (secondes, maintenant) ->
  d = os.date("*t", secondes)
  a = os.date("*t", maintenant or os.time())
  if d.year == a.year and d.month == a.month and d.day == a.day
    return "aujourd’hui à " .. heure_francaise(d)
  M.date_complete(secondes)

dossier = (base, rel) ->
  base .. "/versions/" .. rel

-- Versions d'un fichier, de la plus récente à la plus ancienne ; chaque
-- entrée porte son identifiant (horodatage UTC) et son temps.
M.lister = (base, rel) ->
  r = {}
  if type(base) != "string" or not rel_valide(rel)
    return r
  chemin = dossier(base, rel)
  repertoire = unix.opendir(chemin)
  unless repertoire
    return r
  for nom in repertoire
    id = nom\match("^([%d]+T[%d]+Z)%.txt$")
    if id and M.id_valide(id)
      fichier = chemin .. "/" .. nom
      etat = unix.stat(fichier, unix.AT_SYMLINK_NOFOLLOW)
      if etat and unix.S_ISREG(etat\mode())
        r[#r + 1] = {
          id: id, temps: M.temps(id),
          nom: nom, chemin: fichier,
        }
  table.sort r, (a, b) -> a.id > b.id
  r

-- Texte d'une version, ou nil si l'identifiant est invalide ou le fichier
-- absent. L'identifiant est validé par son motif strict avant tout chemin.
M.lire = (base, rel, id) ->
  if type(base) != "string" or not rel_valide(rel) or not M.id_valide(id)
    return nil
  lire_fichier(dossier(base, rel) .. "/" .. id .. ".txt")

elaguer = (base, rel) ->
  apres = M.lister(base, rel)
  for i = MAX_VERSIONS + 1, #apres
    pcall(unix.unlink, apres[i].chemin)
  return nil

-- Conserve l'ancien texte dans la version datée en UTC ; une version de moins
-- de DELAI_MIN est sautée sauf si force est vrai. Au-delà de MAX_VERSIONS,
-- les plus anciennes sont effacées. Toute erreur est tue : l'enregistrement
-- du texte a lieu ensuite.
garder_impl = (base, rel, ancien, force) ->
  if type(ancien) != "string" or not rel_valide(rel)
    return nil
  liste = M.lister(base, rel)
  derniere = liste[1]
  maintenant = os.time()
  -- La tranche de 5 minutes se juge sur l'identifiant de la dernière
  -- version ; un identifiant dans le futur (horloge reculée) ne bloque pas
  -- la conservation.
  if not force and derniere and derniere.temps <= maintenant and maintenant - derniere.temps < DELAI_MIN
    elaguer(base, rel)
    return nil
  chemin = dossier(base, rel)
  unless est_dossier(chemin)
    unix.makedirs(chemin)
  unless est_dossier(chemin)
    return nil
  secondes = maintenant
  local id, cible
  for _ = 1, 1000
    id = os.date("!%Y%m%dT%H%M%SZ", secondes)
    cible = chemin .. "/" .. id .. ".txt"
    unless unix.stat(cible, unix.AT_SYMLINK_NOFOLLOW)
      break
    secondes = secondes + 1
    id = nil
  unless id
    return nil
  tmp = cible .. ".tmp" .. unix.getpid()
  f = io.open(tmp, "wb")
  unless f
    return nil
  unless f\write(ancien)
    f\close()
    unix.unlink(tmp)
    return nil
  unless f\close()
    unix.unlink(tmp)
    return nil
  unless systeme.renommer(tmp, cible)
    unix.unlink(tmp)
    return nil
  elaguer(base, rel)
  id

M.garder = (base, rel, ancien, force) ->
  ok, id = pcall(garder_impl, base, rel, ancien, force)
  if ok
    return id
  nil

decouper_lignes = (texte) ->
  lignes = {}
  debut = 1
  while true
    fin = texte\find("\n", debut, true)
    unless fin
      lignes[#lignes + 1] = texte\sub(debut)
      break
    lignes[#lignes + 1] = texte\sub(debut, fin - 1)
    debut = fin + 1
  lignes

-- Diff par lignes simple entre le texte actuel et la version choisie : rend
-- les lignes de la version et, pour chacune, true si elle n'appartient pas à
-- la plus longue sous-séquence commune avec le texte actuel. Au-delà de la
-- borne, rend nil (le texte seul, sans évidence).
M.diff_lignes = (actuel, choisi) ->
  if type(actuel) != "string" or type(choisi) != "string" or #actuel > TAILLE_DIFF_MAX or #choisi > TAILLE_DIFF_MAX
    return nil
  a = decouper_lignes(actuel)
  b = decouper_lignes(choisi)
  n, m = #a, #b
  if n > LIGNES_DIFF_MAX or m > LIGNES_DIFF_MAX
    return nil
  largeur = m + 1
  lcs = {}
  for j = 0, m
    lcs[j] = 0
  for i = 1, n
    ligne = a[i]
    lcs[i * largeur] = 0
    for j = 1, m
      if ligne == b[j]
        lcs[i * largeur + j] = lcs[(i - 1) * largeur + j - 1] + 1
      else
        haut = lcs[(i - 1) * largeur + j]
        gauche = lcs[i * largeur + j - 1]
        lcs[i * largeur + j] = haut >= gauche and haut or gauche
  changees = {}
  for j = 1, m
    changees[j] = false
  i, j = n, m
  while j > 0
    if i > 0 and a[i] == b[j]
      i, j = i - 1, j - 1
    elseif i > 0 and lcs[(i - 1) * largeur + j] >= lcs[i * largeur + j - 1]
      i = i - 1
    else
      changees[j] = true
      j = j - 1
  b, changees

-- Même comparaison mot à mot, pour un GABC dont toute la musique tient sur
-- une ligne : rend les mots (« \n » pour une fin de ligne) et leurs marques.
en_mots = (texte) ->
  (texte\gsub("\r", "")\gsub("\n", " \1 ")\gsub("[ \t]+", "\n"))

M.diff_mots = (actuel, choisi) ->
  mots, changes = M.diff_lignes(en_mots(actuel), en_mots(choisi))
  return nil unless mots
  [mot == "\1" and "\n" or mot for mot in *mots], changes

M
