-- Opérations système du générateur de document (module « livre » de scriptorium),
-- réalisées dans l'exécutable : le programme vient de /zip, les polices de
-- <données>/polices/ ou, à défaut, de /zip/sile/polices/, sans shell ni outil
-- externe. Les fonctions attendues sont celles de src/depot.moon (dépôt
-- scriptorium).

local fontes = require("scriptorium.fontes")

local zip = "/zip/sile"

-- Faces demandées par le générateur et fichiers attendus dans polices/.
local polices = {
  ["Linux Libertine O"] = "LinLibertine_R.otf",
  ["Linux Libertine O:style=Italic"] = "LinLibertine_RI.otf",
  ["Linux Libertine O:style=Bold"] = "LinLibertine_RB.otf",
  ["Linux Libertine O:style=Bold Italic"] = "LinLibertine_RBI.otf",
  ["EB Garamond"] = "EBGaramond-Regular.otf",
}

local marque = "# Versions des fichiers copiés dans ce document\n"

local function verifie (resultat, erreur, contexte)
  if not resultat then
    error(contexte .. " : " .. tostring(erreur), 0)
  end
  return resultat
end

local function mode_de (chemin, drapeaux)
  local etat = unix.stat(chemin, drapeaux)
  return etat and etat:mode()
end

local function est_dossier (chemin)
  local mode = mode_de(chemin)
  return mode ~= nil and unix.S_ISDIR(mode)
end

local function est_fichier (chemin)
  local mode = mode_de(chemin)
  return mode ~= nil and unix.S_ISREG(mode)
end

local function entrees (dossier)
  local r = {}
  for nom in verifie(unix.opendir(dossier), "dossier illisible", dossier) do
    if nom ~= "." and nom ~= ".." then
      r[#r + 1] = nom
    end
  end
  table.sort(r)
  return r
end

local function lire (chemin)
  local f, erreur = io.open(chemin, "rb")
  verifie(f, erreur, "lecture impossible")
  local s = f:read("a")
  f:close()
  return s
end

local function ecrire (chemin, contenu)
  local f, erreur = io.open(chemin, "wb")
  verifie(f, erreur, "écriture impossible")
  verifie(f:write(contenu), "écriture interrompue", chemin)
  verifie(f:close(), "écriture interrompue", chemin)
end

local function creer_dossier (chemin)
  local fait, erreur = unix.makedirs(chemin, 493) -- 0755
  if not fait and not est_dossier(chemin) then
    verifie(fait, erreur, "création impossible de " .. chemin)
  end
end

-- Comme « rm -rf » : un lien symbolique est retiré, jamais suivi.
local function effacer (chemin)
  local mode = mode_de(chemin, unix.AT_SYMLINK_NOFOLLOW)
  if not mode then
    return
  end
  if unix.S_ISDIR(mode) then
    unix.chmod(chemin, (mode & 4095) | 448) -- u+rwx
    for _, nom in ipairs(entrees(chemin)) do
      effacer(chemin .. "/" .. nom)
    end
    verifie(unix.rmdir(chemin), "dossier non vidé", chemin)
  else
    verifie(unix.unlink(chemin), "suppression impossible", chemin)
  end
end

local function copier (source, cible)
  ecrire(cible, lire(source))
end

-- Copie un arbre en suivant les liens symboliques : la copie n'en contient
-- aucun, le document reste autonome. Sans « cible », vérifie seulement que la
-- copie réussira (avant tout effacement) ; « interdit » : chemin réel du
-- dossier que la copie va vider, où aucun lien ne doit mener ; « filtre »
-- facultatif : fonction appelée sur chaque fichier copié, qui décide de le
-- retenir ou non.
local function copier_arbre (source, cible, interdit, ancetres, filtre)
  ancetres = ancetres or {}
  local etat = unix.stat(source)
  if not etat then
    local lien = mode_de(source, unix.AT_SYMLINK_NOFOLLOW)
    error((lien and "lien symbolique cassé ou en boucle : " or "absent : ") .. source, 0)
  end
  if interdit then
    local reel = verifie(unix.realpath(source), "chemin illisible", source)
    if reel == interdit or reel:sub(1, #interdit + 1) == interdit .. "/" then
      error("données prises dans le dossier de sortie : " .. source, 0)
    end
  end
  local mode = etat:mode()
  if unix.S_ISDIR(mode) then
    local cle = etat:dev() .. ":" .. etat:ino()
    if ancetres[cle] then
      error("boucle de liens symboliques : " .. source, 0)
    end
    ancetres[cle] = true
    if cible then
      creer_dossier(cible)
    end
    for _, nom in ipairs(entrees(source)) do
      copier_arbre(source .. "/" .. nom, cible and cible .. "/" .. nom, interdit, ancetres,
        filtre)
    end
    ancetres[cle] = nil
  elseif not unix.S_ISREG(mode) then
    error("ni fichier ni dossier : " .. source, 0)
  elseif cible then
    if not filtre or filtre(source) then
      copier(source, cible)
    end
  elseif not unix.access(source, unix.R_OK) then
    error("fichier illisible : " .. source, 0)
  end
end

-- Fichiers « *.lua » d'un dossier (sans ses sous-dossiers).
local function copier_modules (source, cible)
  for _, nom in ipairs(entrees(source)) do
    if nom:match("%.lua$") then
      copier(source .. "/" .. nom, cible .. "/" .. nom)
    end
  end
end

-- Un dossier non vide n'est réécrit que s'il porte la marque d'un document :
-- « .document » (posé par nous avant toute écriture, par make après) ou le
-- couple livre.sil et VERSIONS.
local function verifier_sortie (sortie)
  local mode = mode_de(sortie)
  if not mode then
    return
  end
  if not unix.S_ISDIR(mode) then
    error("la sortie existe et n'est pas un dossier : " .. sortie, 0)
  end
  local contenu = entrees(sortie)
  if #contenu == 0 or (#contenu == 1 and contenu[1] == ".verrou") then
    return
  end
  if est_fichier(sortie .. "/.document") then
    return
  end
  if est_fichier(sortie .. "/livre.sil") and est_fichier(sortie .. "/VERSIONS")
    and lire(sortie .. "/VERSIONS"):sub(1, #marque) == marque then
    return
  end
  error("le dossier de sortie n'est pas vide et n'est pas un document : " .. sortie
    .. " (rien n'a été modifié)", 0)
end

local depot = {}

depot.creer_dossier = creer_dossier

function depot.verifier (reglages)
  local racine = reglages.racine or ""
  local sortie = reglages.sortie
  verifier_sortie(sortie)
  local absentes = {}
  for _, chemin in ipairs({ "cache/gregobase.sqlite", "ordo/ordo.lua",
    "ordo/tons-psaume.lua" }) do
    if not est_fichier(racine .. chemin) then
      absentes[#absentes + 1] = chemin
    end
  end
  for _, chemin in ipairs({ "profils", "ressources" }) do
    if not est_dossier(racine .. chemin) then
      absentes[#absentes + 1] = chemin .. "/"
    end
  end
  if #absentes > 0 then
    error("données absentes de " .. (racine == "" and "./" or racine) .. " : "
      .. table.concat(absentes, ", ") .. " (voir --donnees)", 0)
  end
  copier_arbre(racine .. "ressources", nil, (unix.realpath(sortie)))
  local dossier = racine .. "polices"
  local noms, manquantes = {}, {}
  for _, nom in pairs(polices) do
    noms[#noms + 1] = nom
  end
  table.sort(noms)
  local disponibles = {}
  for _, entree in ipairs(fontes.choisir({ dossier })) do
    disponibles[entree.nom] = entree.chemin
  end
  for _, nom in ipairs(noms) do
    if not disponibles[nom] then
      manquantes[#manquantes + 1] = nom
    end
  end
  if #manquantes > 0 then
    error("polices absentes de " .. dossier .. "/ et de l'exécutable : "
      .. table.concat(manquantes, ", ")
      .. " (fichiers attendus : " .. table.concat(noms, ", ") .. ")", 0)
  end
end

function depot.preparer (sortie, gabc)
  creer_dossier(sortie)
  -- Remplace le tampon de make : « make livre » réécrira alors le dossier.
  ecrire(sortie .. "/.document", "scriptorium.com\n")
  for _, chemin in ipairs({ gabc, sortie .. "/profils", sortie .. "/packages",
    sortie .. "/vendor", sortie .. "/fonts", sortie .. "/ressources",
    sortie .. "/partes" }) do
    effacer(chemin)
  end
  for _, chemin in ipairs({ gabc, sortie .. "/profils", sortie .. "/packages/scriptorium",
    sortie .. "/packages/gabc", sortie .. "/fonts", sortie .. "/partes" }) do
    creer_dossier(chemin)
  end
end

function depot.copier_programme (sortie)
  local scriptorium = zip .. "/packages/scriptorium"
  copier_modules(scriptorium, sortie .. "/packages/scriptorium")
  copier(scriptorium .. "/grave", sortie .. "/grave")
  verifie(unix.chmod(sortie .. "/grave", 493), "chmod impossible", sortie .. "/grave")
  local paquet = zip .. "/packages/gabc"
  copier_modules(paquet, sortie .. "/packages/gabc")
  copier(paquet .. "/async-worker.sil", sortie .. "/packages/gabc/async-worker.sil")
  local moteur, cible = zip .. "/vendor/gabc", sortie .. "/vendor/gabc"
  creer_dossier(cible)
  copier_modules(moteur, cible)
  copier_arbre(moteur .. "/exsurge", cible .. "/exsurge")
  for _, nom in ipairs({ "LICENSE", "LICENSE-OFL.txt", "README.md" }) do
    copier(moteur .. "/" .. nom, cible .. "/" .. nom)
  end
end

-- Original dont la version gravée existe : pour une lettrine, le paquet
-- scriptorium substitue le contour PNG et le PDF ; pour une illustration, seul le
-- PDF gravé est utilisé. Sans la version gravée attendue, l'original reste
-- copié.
local function original_grave (source)
  local dossier, nom = source:match("^(.*/lettrines/)([^/]+)%.png$")
  if nom then
    local gravure = dossier .. "gravure/" .. nom
    return est_fichier(gravure .. ".png") and est_fichier(gravure .. ".pdf")
  end
  dossier, nom = source:match("^(.*/illustrations/)([^/]+)%.png$")
  if not nom then
    dossier, nom = source:match("^(.*/illustrations/)([^/]+)%.webp$")
  end
  if nom then
    return est_fichier(dossier .. "gravure/" .. nom .. ".pdf")
  end
  return false
end

function depot.copier_donnees (sortie, racine, profil)
  copier(racine .. "profils/" .. profil .. ".lua", sortie .. "/profils/" .. profil .. ".lua")
  copier_arbre(racine .. "ressources", sortie .. "/ressources", nil, nil,
    function (source)
      return not original_grave(source)
    end)
end

local function copier_police (racine, spec, sortie)
  local nom = verifie(polices[spec], "police inconnue de scriptorium.com", spec)
  local source = fontes.chemin(nom, { racine .. "polices" })
  verifie(source, "police absente", nom)
  copier(source, sortie .. "/fonts/" .. nom)
end

function depot.versions (sortie)
  local versions = require("scriptorium.versions")
  local paquet = lire(zip .. "/packages/gabc/init.lua")
  -- Même empreinte que « find … | LC_ALL=C sort | xargs cat | sha1sum ».
  local fichiers = {}
  local function parcourir (relatif)
    local chemin = sortie .. "/" .. relatif
    if est_dossier(chemin) then
      for _, nom in ipairs(entrees(chemin)) do
        parcourir(relatif .. "/" .. nom)
      end
    elseif relatif:match("%.lua$") then
      fichiers[#fichiers + 1] = relatif
    end
  end
  parcourir("vendor/gabc")
  parcourir("packages/gabc")
  table.sort(fichiers)
  local contenus = {}
  for i, relatif in ipairs(fichiers) do
    contenus[i] = lire(sortie .. "/" .. relatif)
  end
  return {
    sile = versions.sile,
    gabc = paquet:match("sile%-gabc/([%d%.]+)") or "inconnue",
    rev = versions.sile_gabc_rev,
    empreinte = EncodeHex(Sha1(table.concat(contenus))),
  }
end

function depot.terminer () end

-- Dépôt d'un appel : les polices viennent de la racine donnée, ou à défaut de
-- l'exécutable.
return function (racine)
  local d = {}
  for nom, f in pairs(depot) do
    d[nom] = f
  end
  d.copier_police = function (spec, sortie)
    return copier_police(racine, spec, sortie)
  end
  return d
end
