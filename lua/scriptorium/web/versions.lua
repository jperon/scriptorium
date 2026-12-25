-- Versions précédentes d'un fichier éditable : l'ancien texte est conservé
-- juste avant qu'un enregistrement le remplace par un texte différent, dans
-- <dossier éditable>/versions/<chemin relatif>/<horodatage UTC>.txt.
-- Une version manquée ne doit jamais empêcher l'enregistrement.

local M = {}

-- Constantes de la conservation et de l'affichage des versions.
local DELAI_MIN = 5 * 60        -- une version au plus par tranche de 5 minutes
local MAX_VERSIONS = 30         -- versions gardées par fichier
local TAILLE_DIFF_MAX = 64 * 1024 -- caractères au-delà : texte seul, sans diff
local LIGNES_DIFF_MAX = 400     -- lignes au-delà : texte seul, sans diff
local MOTIF_ID = "^%d%d%d%d%d%d%d%dT%d%d%d%d%d%dZ$"

M.DELAI_MIN = DELAI_MIN
M.MAX_VERSIONS = MAX_VERSIONS
M.TAILLE_DIFF_MAX = TAILLE_DIFF_MAX
M.LIGNES_DIFF_MAX = LIGNES_DIFF_MAX
M.MOTIF_ID = MOTIF_ID

local mois = { "janvier", "février", "mars", "avril", "mai", "juin", "juillet",
  "août", "septembre", "octobre", "novembre", "décembre" }

local function lire (chemin)
  local f = io.open(chemin, "rb")
  if not f then
    return nil
  end
  local s = f:read("a")
  f:close()
  return s
end

local function est_dossier (chemin)
  local etat = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
  return etat ~= nil and unix.S_ISDIR(etat:mode())
end

-- Chemin relatif d'un fichier du dossier éditable : segments sans point
-- initial ni antislashe, comme les chemins d'inclusion.
local function rel_valide (rel)
  if type(rel) ~= "string" or rel == "" or #rel > 4096 then
    return false
  end
  if rel:sub(1, 1) == "/" or rel:find("\\", 1, true) or rel:sub(-1) == "/"
    or rel:find("\0", 1, true) then
    return false
  end
  for segment in (rel .. "/"):gmatch("(.-)/") do
    if segment == "" or segment:sub(1, 1) == "."
      or not segment:match("^[A-Za-z0-9._-]+$") then
      return false
    end
  end
  return true
end

local function bissextile (annee)
  return annee % 4 == 0 and (annee % 100 ~= 0 or annee % 400 == 0)
end

local function jours_dans_mois (annee, m)
  if m == 2 then
    return bissextile(annee) and 29 or 28
  end
  if m == 4 or m == 6 or m == 9 or m == 11 then
    return 30
  end
  return 31
end

-- Jours depuis 1970-01-01 pour une date grégorienne (UTC).
local function jours_civils (annee, m, jour)
  if m <= 2 then
    annee = annee - 1
  end
  local ere = math.floor(annee / 400)
  local dan_ere = annee - ere * 400
  local mois_depuis_mars = m > 2 and m - 3 or m + 9
  local jour_annee = math.floor((153 * mois_depuis_mars + 2) / 5) + jour - 1
  local jour_ere = dan_ere * 365 + math.floor(dan_ere / 4)
    - math.floor(dan_ere / 100) + jour_annee
  return ere * 146097 + jour_ere - 719468
end

-- Secondes depuis l'époque d'un identifiant strict, ou nil. Le motif borne
-- l'identifiant à seize chiffres et lettres ; ce n'est jamais un chemin.
function M.temps (id)
  if type(id) ~= "string" or #id ~= 16 or not id:match(MOTIF_ID) then
    return nil
  end
  local annee, m, jour, heure, minute, seconde =
    id:match("^(%d%d%d%d)(%d%d)(%d%d)T(%d%d)(%d%d)(%d%d)Z$")
  annee, m, jour = tonumber(annee), tonumber(m), tonumber(jour)
  heure, minute, seconde = tonumber(heure), tonumber(minute), tonumber(seconde)
  if m < 1 or m > 12 or jour < 1 or jour > jours_dans_mois(annee, m)
    or heure > 23 or minute > 59 or seconde > 59 then
    return nil
  end
  return jours_civils(annee, m, jour) * 86400
    + heure * 3600 + minute * 60 + seconde
end

function M.id_valide (id)
  return M.temps(id) ~= nil
end

local function heure_francaise (d)
  return ("%d h %02d"):format(d.hour, d.min)
end

-- Date complète en français, heure locale : « 25 décembre 2026 à 14 h 32 ».
function M.date_complete (secondes)
  local d = os.date("*t", secondes)
  local jour = d.day == 1 and "1er" or tostring(d.day)
  return jour .. " " .. mois[d.month] .. " " .. d.year .. " à " .. heure_francaise(d)
end

-- Date d'une version : « aujourd’hui à 14 h 32 » le jour même, date complète
-- sinon.
function M.date_fr (secondes, maintenant)
  local d = os.date("*t", secondes)
  local a = os.date("*t", maintenant or os.time())
  if d.year == a.year and d.month == a.month and d.day == a.day then
    return "aujourd’hui à " .. heure_francaise(d)
  end
  return M.date_complete(secondes)
end

local function dossier (base, rel)
  return base .. "/versions/" .. rel
end

-- Versions d'un fichier, de la plus récente à la plus ancienne ; chaque
-- entrée porte son identifiant (horodatage UTC), son temps et son effectif
-- (pour la tranche de 5 minutes).
function M.lister (base, rel)
  local r = {}
  if type(base) ~= "string" or not rel_valide(rel) then
    return r
  end
  local chemin = dossier(base, rel)
  local repertoire = unix.opendir(chemin)
  if not repertoire then
    return r
  end
  for nom in repertoire do
    local id = nom:match("^([%d]+T[%d]+Z)%.txt$")
    if id and M.id_valide(id) then
      local fichier = chemin .. "/" .. nom
      local etat = unix.stat(fichier, unix.AT_SYMLINK_NOFOLLOW)
      if etat and unix.S_ISREG(etat:mode()) then
        local temps = M.temps(id)
        local secondes, nanos = etat:mtim()
        local effectif = temps
        if secondes then
          local modif = secondes + (nanos or 0) / 1e9
          if modif < effectif then
            effectif = modif
          end
        end
        r[#r + 1] = {
          id = id, temps = temps, effectif = effectif,
          nom = nom, chemin = fichier,
        }
      end
    end
  end
  table.sort(r, function (a, b)
    return a.id > b.id
  end)
  return r
end

-- Texte d'une version, ou nil si l'identifiant est invalide ou le fichier
-- absent. L'identifiant est validé par son motif strict avant tout chemin.
function M.lire (base, rel, id)
  if type(base) ~= "string" or not rel_valide(rel) or not M.id_valide(id) then
    return nil
  end
  return lire(dossier(base, rel) .. "/" .. id .. ".txt")
end

local function elaguer (base, rel)
  local apres = M.lister(base, rel)
  for i = MAX_VERSIONS + 1, #apres do
    pcall(unix.unlink, apres[i].chemin)
  end
end

-- Conserve l'ancien texte dans la version datée en UTC ; une version de moins
-- de DELAI_MIN est sautée sauf si force est vrai. Au-delà de MAX_VERSIONS,
-- les plus anciennes sont effacées. Toute erreur est tue : l'enregistrement
-- du texte a lieu ensuite.
local function garder_impl (base, rel, ancien, force)
  if type(ancien) ~= "string" or not rel_valide(rel) then
    return nil
  end
  local liste = M.lister(base, rel)
  local recent
  for _, version in ipairs(liste) do
    if not recent or version.effectif > recent then
      recent = version.effectif
    end
  end
  local maintenant = os.time()
  if not force and recent and maintenant - recent < DELAI_MIN then
    elaguer(base, rel)
    return nil
  end
  local chemin = dossier(base, rel)
  if not est_dossier(chemin) then
    unix.makedirs(chemin)
  end
  if not est_dossier(chemin) then
    return nil
  end
  local secondes = maintenant
  local id, cible
  for _ = 1, 1000 do
    id = os.date("!%Y%m%dT%H%M%SZ", secondes)
    cible = chemin .. "/" .. id .. ".txt"
    if not unix.stat(cible, unix.AT_SYMLINK_NOFOLLOW) then
      break
    end
    secondes = secondes + 1
    id = nil
  end
  if not id then
    return nil
  end
  local tmp = cible .. ".tmp" .. unix.getpid()
  local f = io.open(tmp, "wb")
  if not f then
    return nil
  end
  if not f:write(ancien) then
    f:close()
    unix.unlink(tmp)
    return nil
  end
  if not f:close() then
    unix.unlink(tmp)
    return nil
  end
  if not unix.rename(tmp, cible) then
    unix.unlink(tmp)
    return nil
  end
  local apres = M.lister(base, rel)
  for i = MAX_VERSIONS + 1, #apres do
    pcall(unix.unlink, apres[i].chemin)
  end
  return id
end

function M.garder (base, rel, ancien, force)
  local ok, id = pcall(garder_impl, base, rel, ancien, force)
  if ok then
    return id
  end
  return nil
end

local function decouper_lignes (texte)
  local lignes = {}
  local debut = 1
  while true do
    local fin = texte:find("\n", debut, true)
    if not fin then
      lignes[#lignes + 1] = texte:sub(debut)
      break
    end
    lignes[#lignes + 1] = texte:sub(debut, fin - 1)
    debut = fin + 1
  end
  return lignes
end

-- Diff par lignes simple entre le texte actuel et la version choisie : rend
-- les lignes de la version et, pour chacune, true si elle n'appartient pas à
-- la plus longue sous-séquence commune avec le texte actuel. Au-delà de la
-- borne, rend nil (le texte seul, sans évidence).
function M.diff_lignes (actuel, choisi)
  if type(actuel) ~= "string" or type(choisi) ~= "string"
    or #actuel > TAILLE_DIFF_MAX or #choisi > TAILLE_DIFF_MAX then
    return nil
  end
  local a = decouper_lignes(actuel)
  local b = decouper_lignes(choisi)
  local n, m = #a, #b
  if n > LIGNES_DIFF_MAX or m > LIGNES_DIFF_MAX then
    return nil
  end
  local largeur = m + 1
  local lcs = {}
  for j = 0, m do
    lcs[j] = 0
  end
  for i = 1, n do
    local ligne = a[i]
    lcs[i * largeur] = 0
    for j = 1, m do
      if ligne == b[j] then
        lcs[i * largeur + j] = lcs[(i - 1) * largeur + j - 1] + 1
      else
        local haut = lcs[(i - 1) * largeur + j]
        local gauche = lcs[i * largeur + j - 1]
        lcs[i * largeur + j] = haut >= gauche and haut or gauche
      end
    end
  end
  local changees = {}
  for j = 1, m do
    changees[j] = false
  end
  local i, j = n, m
  while j > 0 do
    if i > 0 and a[i] == b[j] then
      i, j = i - 1, j - 1
    elseif i > 0 and lcs[(i - 1) * largeur + j] >= lcs[i * largeur + j - 1] then
      i = i - 1
    else
      changees[j] = true
      j = j - 1
    end
  end
  return b, changees
end

return M
