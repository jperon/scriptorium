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

-- Forme de recherche sans accents ni casse, æ ramené à ae (et œ à oe).
function M.normaliser_recherche (texte)
  local r = {}
  for c in tostring(texte or ""):gmatch(utf8.charpattern) do
    local point = utf8.codepoint(c)
    if point < 0x300 or point > 0x36F then
      local base = sans_accent[c]
      if base then
        r[#r + 1] = base
      elseif point < 128 then
        r[#r + 1] = c:lower()
      else
        r[#r + 1] = c
      end
    end
  end
  return (table.concat(r):gsub("%s+", " "):match("^%s*(.-)%s*$"))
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
local function modifie (racine, nom, reglages)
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
  local e = donnees.editable(reglages)
  if e then
    voir(dossier .. "/" .. e.dossier .. "/" .. e.source)
  end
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
      editable = donnees.editable(reglages) ~= nil, profil = reglages.profil,
      modifie = modifie(racine, nom, reglages) }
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

-- Crée un dossier de document sous le premier identifiant libre pour ce titre.
local function dossier_libre_pour (racine, titre)
  local base = M.identifiant(titre)
  local copie, rang = base, 1
  assert(unix.makedirs(racine .. "/documents"))
  while not unix.mkdir(donnees.dossier(racine, copie)) do
    rang = rang + 1
    if rang > 1000 then
      donnees.refus("Trop de copies de ce document : renommez-en quelques-unes.", 409)
    end
    copie = base .. "-" .. rang
  end
  return copie
end

-- Copie réglages, source et fichiers joints ; jamais PDF ni gravure. Un
-- modele créé copie tout livre/ sauf son PDF, son journal et tmp-gabc.
function M.dupliquer (racine, nom)
  local reglages = donnees.reglages(racine, nom)
  reglages.titre = titre_copie(M.titre(reglages, nom))
  local copie = dossier_libre_pour(racine, reglages.titre)
  local e = donnees.editable(reglages)
  if e then
    local source = donnees.dossier(racine, nom) .. "/" .. e.dossier
    local cible = donnees.dossier(racine, copie) .. "/" .. e.dossier
    if donnees.type(reglages) == "libre" then
      assert(unix.mkdir(cible))
      local fichiers = donnees.fichiers(racine, nom, reglages)
      fichiers[#fichiers + 1] = e.source
      for _, fichier in ipairs(fichiers) do
        local chemin = source .. "/" .. fichier
        if unix.stat(chemin) then
          donnees.copier_atomique(chemin, cible .. "/" .. fichier)
        end
      end
    else
      local function ignorer (relatif, est_dossier)
        if relatif == "" then
          return false
        end
        if est_dossier then
          return relatif == "tmp-gabc" or relatif == "gravures" or relatif == ".cache"
            or relatif == ".home" or relatif == ".tmp" or relatif == "versions"
        end
        local racine_relatif = not relatif:find("/", 1, true)
        if racine_relatif and (relatif == e.pdf or relatif == "livre-sile.log") then
          return true
        end
        return relatif:match("%.log$") ~= nil
      end
      donnees.copier_arbre(source, cible, ignorer)
    end
    local empreinte = donnees.lire_empreinte(racine, nom)
    if empreinte then
      donnees.ecrire_empreinte(racine, copie, empreinte)
    end
  end
  -- En dernier : un document n'apparaît qu'avec ses réglages.
  donnees.enregistrer(racine, copie, reglages)
  return copie
end

-- Crée un autre document, en préparation, avec les choix d'un modele créé.
function M.refaire (racine, nom)
  local reglages = donnees.reglages(racine, nom)
  if donnees.type(reglages) ~= "modele" or not reglages.cree then
    donnees.refus("Seul un modele créé peut être refait avec les mêmes choix.")
  end
  local choix = {}
  for cle, valeur in pairs(reglages) do
    choix[cle] = valeur
  end
  choix.titre = titre_copie(M.titre(reglages, nom))
  choix.cree = nil
  choix.graver_auto = nil
  local copie = dossier_libre_pour(racine, choix.titre)
  donnees.enregistrer(racine, copie, choix)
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
