-- Gestion des documents depuis l'accueil : titres, identifiants de dossier,
-- liste, renommer, dupliquer, mettre à la corbeille. Rien n'est jamais effacé.

local donnees = require("scriptorium.web.donnees")

local M = {}

local TITRE_MAX = 100

-- Lettres latines accentuées et ligatures, ramenées à l'ASCII.
local sans_accent = {}
for lettres, base in pairs({
  ["àáâãäåāăÀÁÂÃÄÅĀĂ"] = "a", ["çćčÇĆČ"] = "c", ["èéêëēĕėęÈÉÊËĒĔĖĘ"] = "e",
  ["ìíîïīĭįÌÍÎÏĪĬĮ"] = "i", ["ñńňÑŃŇ"] = "n", ["òóôõöøōŏőÒÓÔÕÖØŌŎŐ"] = "o",
  ["ùúûüūŭůűÙÚÛÜŪŬŮŰ"] = "u", ["ýÿÝŸ"] = "y", ["æǽÆǼ"] = "ae", ["œŒ"] = "oe", ["ß"] = "ss",
}) do
  for lettre in lettres:gmatch(utf8.charpattern) do
    sans_accent[lettre] = base
  end
end

-- Titre reçu : une ligne, 100 caractères au plus, espaces de bord ôtées.
function M.titre_valide (titre)
  titre = (titre or ""):match("^%s*(.-)%s*$")
  local longueur = utf8.len(titre)
  if titre == "" then
    donnees.refus("Il manque un titre : donnez un nom à votre document.")
  end
  if not longueur or titre:find("%c") then
    donnees.refus("Ce titre ne peut pas être lu : écrivez-le sur une seule ligne.")
  end
  if longueur > TITRE_MAX then
    donnees.refus("Ce titre est trop long : raccourcissez-le à 100 caractères au plus.")
  end
  return titre
end

-- Identifiant de dossier déduit du titre ; 60 caractères pour laisser la
-- place d'un suffixe « -2 ».
function M.identifiant (titre)
  local simple = titre:gsub(utf8.charpattern, function (c)
    local point = utf8.codepoint(c)
    if point >= 0x300 and point <= 0x36F then
      return "" -- accent combiné (forme décomposée)
    end
    return sans_accent[c] or (point < 128 and c:lower() or "-")
  end)
  simple = simple:gsub("[^a-z0-9]+", "-"):gsub("^%-+", "")
  simple = simple:sub(1, 60):gsub("%-+$", "")
  return simple == "" and "document" or simple
end

function M.titre (reglages, nom)
  return reglages.titre or nom
end

-- Crée un document sous le premier identifiant libre pour ce titre.
function M.creer (racine, choix)
  local base = M.identifiant(choix.titre)
  for rang = 1, 1000 do
    local nom = rang == 1 and base or (base .. "-" .. rang)
    if not unix.stat(donnees.dossier(racine, nom)) then
      local ok, erreur = pcall(donnees.creer, racine, nom, choix)
      if ok then
        return nom
      elseif type(erreur) ~= "table" or erreur.code ~= 409 then
        error(erreur, 0)
      end
    end
  end
  donnees.refus("Trop de documents portent ce titre : choisissez-en un autre.", 409)
end

-- Date de la dernière modification de ce qu'écrit l'utilisateur (ni PDF, ni
-- journal), en secondes.
local function modifie (racine, nom)
  local dossier = donnees.dossier(racine, nom)
  local recent = 0
  local function voir (chemin)
    local etat = unix.stat(chemin)
    if etat then
      local s, ns = etat:mtim()
      recent = math.max(recent, s + (ns or 0) / 1e9)
    end
  end
  voir(dossier .. "/reglages.json")
  voir(dossier .. "/libre/document.sil")
  return recent
end

local mois = { "janvier", "février", "mars", "avril", "mai", "juin", "juillet",
  "août", "septembre", "octobre", "novembre", "décembre" }

function M.date (secondes)
  local d = os.date("*t", math.floor(secondes))
  return ("%s %s %d à %d h %02d"):format(d.day == 1 and "1er" or d.day, mois[d.month],
    d.year, d.hour, d.min)
end

-- Tous les documents, les plus récemment modifiés d'abord.
function M.liste (racine)
  local r = {}
  for _, nom in ipairs(donnees.documents(racine)) do
    local reglages = donnees.reglages(racine, nom)
    r[#r + 1] = { nom = nom, titre = M.titre(reglages, nom), type = donnees.type(reglages),
      profil = reglages.profil, modifie = modifie(racine, nom) }
  end
  table.sort(r, function (a, b)
    if a.modifie ~= b.modifie then
      return a.modifie > b.modifie
    end
    return a.nom < b.nom
  end)
  return r
end

function M.renommer (racine, nom, titre)
  local reglages = donnees.reglages(racine, nom)
  reglages.titre = M.titre_valide(titre)
  donnees.enregistrer(racine, nom, reglages)
end

local function titre_copie (titre)
  local suffixe = " (copie)"
  local place = TITRE_MAX - #suffixe
  if utf8.len(titre) > place then
    titre = titre:sub(1, utf8.offset(titre, place + 1) - 1)
  end
  return titre .. suffixe
end

-- Copie réglages, source et fichiers joints ; jamais PDF ni gravure.
function M.dupliquer (racine, nom)
  local reglages = donnees.reglages(racine, nom)
  reglages.titre = titre_copie(M.titre(reglages, nom))
  local base = M.identifiant(reglages.titre)
  local copie, rang = base, 1
  assert(unix.makedirs(racine .. "/documents"))
  while not unix.mkdir(donnees.dossier(racine, copie)) do
    rang = rang + 1
    if rang > 1000 then
      donnees.refus("Trop de copies de ce document : renommez-en quelques-unes.", 409)
    end
    copie = base .. "-" .. rang
  end
  if donnees.type(reglages) == "libre" then
    assert(unix.mkdir(donnees.dossier_libre(racine, copie)))
    local fichiers = donnees.fichiers(racine, nom)
    fichiers[#fichiers + 1] = "document.sil"
    for _, fichier in ipairs(fichiers) do
      local source = donnees.dossier_libre(racine, nom) .. "/" .. fichier
      if unix.stat(source) then
        donnees.copier_atomique(source, donnees.dossier_libre(racine, copie) .. "/" .. fichier)
      end
    end
  end
  -- En dernier : un document n'apparaît qu'avec ses réglages.
  donnees.enregistrer(racine, copie, reglages)
  return copie
end

-- Déplace le dossier dans <données>/corbeille/ ; rend son nom là-bas.
function M.jeter (racine, nom)
  donnees.reglages(racine, nom)
  local corbeille = racine .. "/corbeille"
  assert(unix.makedirs(corbeille))
  local base = nom .. "-" .. os.date("%Y%m%d-%H%M%S")
  local cible, rang = base, 1
  while unix.stat(corbeille .. "/" .. cible) do
    rang = rang + 1
    cible = base .. "-" .. rang
  end
  assert(unix.rename(donnees.dossier(racine, nom), corbeille .. "/" .. cible))
  return cible
end

-- Chemin d'un document jeté, si ce nom désigne bien un dossier de la corbeille.
function M.jete (racine, cible)
  if cible and cible:match("^[a-z0-9-]+$") and unix.stat(racine .. "/corbeille/" .. cible) then
    return racine .. "/corbeille/" .. cible
  end
end

return M
