-- Opérations système du générateur de document (module « livre » de
-- scriptorium), réalisées dans l'exécutable : le paquet SILE vient du modèle
-- désigné par --modele, les polices de <données>/polices/, du modèle ou, à
-- défaut, de /zip/sile/polices/, sans shell ni outil externe. Les fonctions
-- attendues sont celles de src/depot.moon (dépôt scriptorium).

fontes = require("scriptorium.fontes")

zip = "/zip/sile"

marque = "# Versions des fichiers copiés dans ce document\n"

verifie = (resultat, erreur, contexte) ->
  unless resultat
    error(contexte .. " : " .. tostring(erreur), 0)
  resultat

mode_de = (chemin, drapeaux) ->
  etat = unix.stat(chemin, drapeaux)
  etat and etat\mode()

est_dossier = (chemin) ->
  mode = mode_de(chemin)
  mode != nil and unix.S_ISDIR(mode)

est_fichier = (chemin) ->
  mode = mode_de(chemin)
  mode != nil and unix.S_ISREG(mode)

-- Chemin relatif sûr sous un dossier : chaîne non vide, sans racine absolue,
-- sans segment « .. », sans barre oblique inverse ni octet nul.
chemin_relatif_valide = (chemin) ->
  return false if type(chemin) != "string" or chemin == ""
  return false if chemin\sub(1, 1) == "/"
  return false if chemin\find("\\", 1, true) or chemin\find("\0", 1, true)
  for segment in (chemin .. "/")\gmatch "(.-)/"
    return false if segment == ".."
  true

joindre = (base, relatif) ->
  return relatif if not base or base == ""
  (base\gsub "/+$", "") .. "/" .. relatif

valider_chemin_manifeste = (nom, chemin) ->
  unless type(chemin) == "string"
    error("manifeste du modèle : « " .. nom .. " » doit être une chaîne (chemin relatif)", 0)
  unless chemin_relatif_valide(chemin)
    error("manifeste du modèle : « " .. nom .. " » doit être un chemin relatif sans « .. » : " .. chemin, 0)

entrees = (dossier) ->
  r = {}
  for nom in verifie(unix.opendir(dossier), "dossier illisible", dossier)
    if nom != "." and nom != ".."
      r[#r + 1] = nom
  table.sort(r)
  r

lire = (chemin) ->
  f, erreur = io.open(chemin, "rb")
  verifie(f, erreur, "lecture impossible")
  s = f\read("a")
  f\close()
  s

-- Manifeste implicite d'un projet sans manifeste.json : générateur Lua compilé
-- sous src/livre.lua ou build/livre.lua, paquet SILE sous sile/packages/<nom>,
-- données habituelles (cache/, ordo/, profils/, ressources/). Permet de
-- désigner directement un projet existant de cette forme par son chemin, sans
-- lui ajouter de fichier.
manifeste_implicite = (modele, racine) ->
  generateur = nil
  for _, candidat in ipairs { "src/livre.lua", "build/livre.lua" }
    if est_fichier(joindre(modele, candidat))
      generateur = candidat
      break
  paquet, module_sile = nil, nil
  ok, repertoire = pcall(unix.opendir, joindre(modele, "sile/packages"))
  if ok and repertoire
    trouves = {}
    for nom in repertoire
      if nom != "." and nom != ".." and nom != "gabc"
        etat = unix.stat(joindre(modele, "sile/packages/" .. nom))
        if etat and unix.S_ISDIR(etat\mode())
          trouves[#trouves + 1] = nom
    table.sort(trouves)
    choisi = nil
    for _, nom in ipairs trouves
      if est_fichier(joindre(modele, "sile/packages/" .. nom .. "/init.lua"))
        choisi = nom
        break
    choisi = choisi or trouves[1]
    if choisi
      paquet = "sile/packages/" .. choisi
      module_sile = "packages." .. choisi
  donnees = {}
  for _, rel in ipairs { "cache", "ordo", "profils", "ressources" }
    if unix.stat(joindre(modele, rel)) or unix.stat(joindre(racine or "", rel))
      donnees[#donnees + 1] = rel
  if generateur and paquet and #donnees > 0
    return { generateur: generateur, paquet_sile: paquet,
      module_sile: module_sile, donnees_requises: donnees }
  nil

-- Lit et valide <modele>/manifeste.json avant toute exécution du générateur.
-- Sans manifeste.json, un projet de disposition conventionnelle (voir
-- manifeste_implicite) est accepté. Les données requises sont cherchées
-- d'abord dans --donnees, puis dans le dossier du modèle. « module_sile »
-- (facultatif, défaut packages.scriptorium) est le nom du module Lua du paquet
-- SILE du modèle : le dossier du paquet est installé sous packages/<dernier
-- élément> et résolu sous ce nom. Quand tolerer_absences est vrai (serveur
-- web, sile, grave), des données requises absentes ne sont pas une erreur :
-- elles restent marquées « absente » dans la liste.
valider_manifeste = (modele, racine, tolerer_absences) ->
  chemin = joindre(modele, "manifeste.json")
  local manifeste
  if unix.stat chemin
    unless est_fichier chemin
      error("le manifeste du modèle n'est pas un fichier : " .. chemin, 0)
    local erreur
    manifeste, erreur = DecodeJson(lire(chemin))
    if erreur
      error("manifeste du modèle illisible (JSON invalide) (" .. tostring(erreur) .. ") : " .. chemin, 0)
    unless type(manifeste) == "table"
      error("manifeste du modèle : un objet JSON est attendu", 0)
  else
    manifeste = manifeste_implicite(modele, racine)
    unless manifeste
      error("manifeste du modèle absent : " .. chemin ..
        " (et aucune disposition conventionnelle reconnue : générateur Lua " ..
        "src/livre.lua ou build/livre.lua, paquet SILE sile/packages/<nom>, " ..
        "données cache/, ordo/, profils/, ressources/)", 0)
  for cle in pairs manifeste
    unless type(cle) == "string"
      error("manifeste du modèle : un objet JSON est attendu", 0)
  valider_chemin_manifeste "generateur", manifeste.generateur
  valider_chemin_manifeste "paquet_sile", manifeste.paquet_sile
  module_sile = manifeste.module_sile
  if module_sile == nil
    module_sile = "packages.scriptorium"
  unless type(module_sile) == "string" and module_sile\match("^packages%.[%a_][%w_]*$")
    error("manifeste du modèle : « module_sile » doit être un nom de module sous packages (par exemple packages.scriptorium)", 0)
  nom_paquet = module_sile\match("^packages%.(.+)$")
  liste = manifeste.donnees_requises
  unless type(liste) == "table"
    error("manifeste du modèle : « donnees_requises » doit être une liste de chemins relatifs", 0)
  -- DecodeJson marque un tableau vide d'un élément [0] = false.
  for cle in pairs liste
    unless type(cle) == "number" and cle >= 0 and cle == math.floor(cle)
      error("manifeste du modèle : « donnees_requises » doit être une liste de chemins relatifs", 0)
  for i, rel in ipairs liste
    unless type(rel) == "string"
      error("manifeste du modèle : donnees_requises[" .. i .. "] doit être une chaîne (chemin relatif)", 0)
    unless chemin_relatif_valide(rel)
      error("manifeste du modèle : donnees_requises[" .. i .. "] doit être un chemin relatif sans « .. » : " .. rel, 0)
  generateur = joindre(modele, manifeste.generateur)
  unless unix.stat generateur
    error("générateur du modèle introuvable : " .. generateur, 0)
  unless est_fichier generateur
    error("le générateur du modèle n'est pas un fichier : " .. generateur, 0)
  paquet_sile = joindre(modele, manifeste.paquet_sile)
  unless unix.stat paquet_sile
    error("paquet SILE du modèle introuvable : " .. paquet_sile, 0)
  unless est_dossier paquet_sile
    error("le paquet SILE du modèle n'est pas un dossier : " .. paquet_sile, 0)
  donnees_requises = {}
  absentes = {}
  for _, rel in ipairs liste
    chemin_donnees = joindre(racine, rel)
    chemin_modele = joindre(modele, rel)
    if unix.stat chemin_donnees
      donnees_requises[#donnees_requises + 1] = { chemin: rel, source: "donnees", resolu: chemin_donnees }
    elseif unix.stat chemin_modele
      donnees_requises[#donnees_requises + 1] = { chemin: rel, source: "modele", resolu: chemin_modele }
    else
      absentes[#absentes + 1] = rel
      donnees_requises[#donnees_requises + 1] = { chemin: rel, source: "absente" }
  if #absentes > 0 and not tolerer_absences
    nom_donnees = racine
    if not nom_donnees or nom_donnees == ""
      nom_donnees = "le dossier courant"
    error("données requises absentes de " .. nom_donnees .. " et de " .. modele .. " : " .. table.concat(absentes, ", "), 0)
  { manifeste: manifeste, generateur: generateur, paquet_sile: paquet_sile,
    module_sile: module_sile, nom_paquet: nom_paquet,
    donnees_requises: donnees_requises, donnees_manquantes: absentes }

ecrire = (chemin, contenu) ->
  f, erreur = io.open(chemin, "wb")
  verifie(f, erreur, "écriture impossible")
  verifie(f\write(contenu), "écriture interrompue", chemin)
  verifie(f\close(), "écriture interrompue", chemin)

creer_dossier = (chemin) ->
  fait, erreur = unix.makedirs(chemin, 493) -- 0755
  if not fait and not est_dossier(chemin)
    verifie(fait, erreur, "création impossible de " .. chemin)

-- Comme « rm -rf » : un lien symbolique est retiré, jamais suivi.
effacer = (chemin) ->
  mode = mode_de(chemin, unix.AT_SYMLINK_NOFOLLOW)
  unless mode
    return nil
  if unix.S_ISDIR(mode)
    unix.chmod(chemin, (mode & 4095) | 448) -- u+rwx
    for _, nom in ipairs(entrees(chemin))
      effacer(chemin .. "/" .. nom)
    verifie(unix.rmdir(chemin), "dossier non vidé", chemin)
  else
    verifie(unix.unlink(chemin), "suppression impossible", chemin)
  nil

copier = (source, cible) ->
  ecrire(cible, lire(source))

-- Copie un arbre en suivant les liens symboliques : la copie n'en contient
-- aucun, le document reste autonome. Sans « cible », vérifie seulement que la
-- copie réussira (avant tout effacement) ; « interdit » : chemin réel du
-- dossier que la copie va vider, où aucun lien ne doit mener ; « filtre »
-- facultatif : fonction appelée sur chaque fichier copié, qui décide de le
-- retenir ou non.
copier_arbre = (source, cible, interdit, ancetres, filtre) ->
  ancetres = ancetres or {}
  etat = unix.stat(source)
  unless etat
    lien = mode_de(source, unix.AT_SYMLINK_NOFOLLOW)
    error((lien and "lien symbolique cassé ou en boucle : " or "absent : ") .. source, 0)
  if interdit
    reel = verifie(unix.realpath(source), "chemin illisible", source)
    if reel == interdit or reel\sub(1, #interdit + 1) == interdit .. "/"
      error("données prises dans le dossier de sortie : " .. source, 0)
  mode = etat\mode()
  if unix.S_ISDIR(mode)
    cle = etat\dev() .. ":" .. etat\ino()
    if ancetres[cle]
      error("boucle de liens symboliques : " .. source, 0)
    ancetres[cle] = true
    if cible
      creer_dossier(cible)
    for _, nom in ipairs(entrees(source))
      copier_arbre(source .. "/" .. nom, cible and cible .. "/" .. nom, interdit, ancetres, filtre)
    ancetres[cle] = nil
  elseif not unix.S_ISREG(mode)
    error("ni fichier ni dossier : " .. source, 0)
  elseif cible
    if not filtre or filtre(source)
      copier(source, cible)
  elseif not unix.access(source, unix.R_OK)
    error("fichier illisible : " .. source, 0)
  nil

-- Fichiers « *.lua » d'un dossier (sans ses sous-dossiers).
copier_modules = (source, cible) ->
  for _, nom in ipairs(entrees(source))
    if nom\match("%.lua$")
      copier(source .. "/" .. nom, cible .. "/" .. nom)
  nil

-- Un dossier non vide n'est réécrit que s'il porte la marque d'un document :
-- « .document » (posé par nous avant toute écriture, par make après) ou le
-- couple livre.sil et VERSIONS.
verifier_sortie = (sortie) ->
  mode = mode_de(sortie)
  unless mode
    return nil
  unless unix.S_ISDIR(mode)
    error("la sortie existe et n'est pas un dossier : " .. sortie, 0)
  -- Les verrous fcntl (.verrou, .verrou-1…N, .verrou-gravure) ne sont pas du
  -- contenu de document.
  contenu = {}
  for _, entree in ipairs(entrees(sortie))
    contenu[#contenu + 1] = entree unless entree\match("^%.verrou")
  if #contenu == 0
    return nil
  if est_fichier(sortie .. "/.document")
    return nil
  if est_fichier(sortie .. "/livre.sil") and est_fichier(sortie .. "/VERSIONS") and lire(sortie .. "/VERSIONS")\sub(1, #marque) == marque
    return nil
  error("le dossier de sortie n'est pas vide et n'est pas un document : " .. sortie .. " (rien n'a été modifié)", 0)

depot = {}

depot.creer_dossier = creer_dossier

-- Vérifie les données requises par le manifeste dans la racine fusionnée, et
-- la sécurité de leurs entrées avant copie (liens symboliques et sortie).
depot.verifier = (reglages) ->
  racine = reglages.racine or ""
  sortie = reglages.sortie
  verifier_sortie(sortie)
  entrees_donnees = (reglages.depot and reglages.depot.donnees_requises) or {}
  absentes = {}
  for _, entree in ipairs(entrees_donnees)
    unless unix.stat(joindre(racine, entree.chemin))
      absentes[#absentes + 1] = entree.chemin
  if #absentes > 0
    error("données absentes de " .. (racine == "" and "./" or racine) .. " : " .. table.concat(absentes, ", ") .. " (voir --donnees)", 0)
  if #entrees_donnees > 0
    interdit = unix.realpath(sortie)
    for _, entree in ipairs(entrees_donnees)
      resolu = entree.resolu or joindre(racine, entree.chemin)
      if est_dossier(resolu)
        copier_arbre(resolu, nil, interdit)
      elseif est_fichier(resolu)
        unless unix.access(resolu, unix.R_OK)
          error("fichier illisible : " .. resolu, 0)
      else
        error("donnée introuvable : " .. resolu, 0)
  nil

-- Prépare le dossier de sortie : efface les dossiers structurels SILE et les
-- données du manifeste, puis crée les dossiers nécessaires. Pour chaque donnée
-- requise, la cible est effacée ; le dossier créé est la cible si la source est
-- un dossier, sinon son parent.
preparer = (depot_courant, sortie, gabc) ->
  creer_dossier(sortie)
  -- Remplace le tampon de make : « make livre » réécrira alors le dossier.
  ecrire(sortie .. "/.document", "scriptorium.com\n")
  donnees = (depot_courant and depot_courant.donnees_requises) or {}
  a_effacer = { gabc, sortie .. "/packages", sortie .. "/vendor", sortie .. "/fonts", sortie .. "/partes" }
  for _, entree in ipairs(donnees)
    a_effacer[#a_effacer + 1] = joindre(sortie, entree.chemin)
  for _, chemin in ipairs(a_effacer)
    effacer(chemin)
  nom_paquet = (depot_courant and depot_courant.nom_paquet) or "scriptorium"
  a_creer = { gabc, sortie .. "/packages/" .. nom_paquet, sortie .. "/packages/gabc", sortie .. "/fonts", sortie .. "/partes" }
  for _, entree in ipairs(donnees)
    cible = joindre(sortie, entree.chemin)
    if entree.resolu and est_dossier(entree.resolu)
      a_creer[#a_creer + 1] = cible
    else
      parent = cible\match "^(.*)/[^/]*$"
      if parent and parent != ""
        a_creer[#a_creer + 1] = parent
  for _, chemin in ipairs(a_creer)
    creer_dossier(chemin)
  nil

-- Copie le programme : le paquet SILE du modèle (paquet_sile du manifeste,
-- résolu par la validation) fournit les modules Lua et « grave » ; les
-- composants gabc publics restent embarqués dans l'exécutable.
copier_programme = (depot_courant, sortie) ->
  paquet_sile = depot_courant and depot_courant.paquet_sile
  unless type(paquet_sile) == "string" and paquet_sile != ""
    error("paquet SILE du modèle absent : la copie du programme exige un document à modèle", 0)
  unless est_dossier paquet_sile
    error("paquet SILE du modèle introuvable ou invalide (dossier attendu) : " .. paquet_sile, 0)
  grave = paquet_sile .. "/grave"
  nom_paquet = depot_courant.nom_paquet or "scriptorium"
  copier_modules(paquet_sile, sortie .. "/packages/" .. nom_paquet)
  if est_fichier grave
    copier(grave, sortie .. "/grave")
    verifie(unix.chmod(sortie .. "/grave", 493), "chmod impossible", sortie .. "/grave")
  paquet = zip .. "/packages/gabc"
  copier_modules(paquet, sortie .. "/packages/gabc")
  copier(paquet .. "/async-worker.sil", sortie .. "/packages/gabc/async-worker.sil")
  moteur, cible = zip .. "/vendor/gabc", sortie .. "/vendor/gabc"
  creer_dossier(cible)
  copier_modules(moteur, cible)
  copier_arbre(moteur .. "/exsurge", cible .. "/exsurge")
  for _, nom in ipairs({ "LICENSE", "LICENSE-OFL.txt", "README.md" })
    copier(moteur .. "/" .. nom, cible .. "/" .. nom)
  nil

-- Original dont la version gravée existe : pour une lettrine, le paquet
-- scriptorium substitue le contour PNG et le PDF ; pour une illustration, seul le
-- PDF gravé est utilisé. Sans la version gravée attendue, l'original reste
-- copié.
original_grave = (source) ->
  dossier, nom = source\match("^(.*/lettrines/)([^/]+)%.png$")
  if nom
    gravure = dossier .. "gravure/" .. nom
    return est_fichier(gravure .. ".png") and est_fichier(gravure .. ".pdf")
  dossier, nom = source\match("^(.*/illustrations/)([^/]+)%.png$")
  unless nom
    dossier, nom = source\match("^(.*/illustrations/)([^/]+)%.webp$")
  if nom
    return est_fichier(dossier .. "gravure/" .. nom .. ".pdf")
  false

-- Copie les données requises par le manifeste dans le dossier de sortie. Pour
-- chaque entrée, la source est la racine demandée si elle contient le chemin,
-- sinon le chemin résolu du manifeste ; les originaux remplacés par leur
-- version gravée sont écartés.
copier_donnees = (depot_courant, sortie, racine, profil) ->
  donnees = (depot_courant and depot_courant.donnees_requises) or {}
  if #donnees == 0
    error("aucune donnée requise dans le manifeste : copie des données impossible (profil : " .. tostring(profil) .. ")", 0)
  for _, entree in ipairs(donnees)
    source = joindre(racine, entree.chemin)
    unless unix.stat source
      source = entree.resolu
    if not source or not unix.stat source
      error("donnée introuvable : " .. tostring(source or entree.chemin), 0)
    cible = joindre(sortie, entree.chemin)
    parent = cible\match "^(.*)/[^/]*$"
    if est_dossier(source)
      if parent and parent != ""
        creer_dossier(parent)
      copier_arbre(source, cible, nil, nil, (chemin) ->
        not original_grave(chemin))
    elseif est_fichier(source)
      unless original_grave(source)
        if parent and parent != ""
          creer_dossier(parent)
        copier(source, cible)
    else
      error("donnée introuvable : " .. source, 0)
  nil

copier_police = (racine, spec, sortie) ->
  face = fontes.face(spec, { racine .. "polices" })
  verifie(face, "police absente", spec)
  copier(face.chemin, sortie .. "/fonts/" .. face.nom)

depot.versions = (sortie) ->
  versions = require("scriptorium.versions")
  paquet = lire(zip .. "/packages/gabc/init.lua")
  -- Même empreinte que « find … | LC_ALL=C sort | xargs cat | sha1sum ».
  fichiers = {}
  parcourir = (relatif) ->
    chemin = sortie .. "/" .. relatif
    if est_dossier(chemin)
      for _, nom in ipairs(entrees(chemin))
        parcourir(relatif .. "/" .. nom)
    elseif relatif\match("%.lua$")
      fichiers[#fichiers + 1] = relatif
  parcourir("vendor/gabc")
  parcourir("packages/gabc")
  table.sort(fichiers)
  contenus = {}
  for i, relatif in ipairs(fichiers)
    contenus[i] = lire(sortie .. "/" .. relatif)
  {
    sile: versions.sile,
    gabc: paquet\match("sile%-gabc/([%d%.]+)") or "inconnue",
    rev: versions.sile_gabc_rev,
    empreinte: EncodeHex(Sha1(table.concat(contenus))),
  }

depot.terminer = ->

-- Crée un dossier temporaire vide et rend son chemin.
creer_dossier_temporaire = ->
  for _ = 1, 10
    chemin = os.tmpname()
    -- os.tmpname crée un fichier : le retirer avant de créer le dossier.
    effacer(chemin)
    fait = unix.makedirs(chemin, 493) -- 0755
    if fait
      return chemin
  error("création du dossier temporaire impossible", 0)

-- Copie une entrée (fichier ou dossier) dans la racine fusionnée, en
-- recréant les dossiers parents du chemin cible.
copier_entree_donnees = (source, cible) ->
  parent = cible\match "^(.*)/[^/]*$"
  if parent and parent != ""
    creer_dossier(parent)
  copier_arbre(source, cible)

-- Fusionne dans un dossier temporaire les entrées de donnees_requises depuis
-- leur chemin résolu (--donnees d'abord, puis le dossier du modèle), ainsi que
-- polices/ s'il existe dans --donnees ou dans le modèle.
depot.preparer_donnees = (reglages) ->
  depot_courant = reglages.depot
  temp = creer_dossier_temporaire()
  ok, erreur = pcall ->
    for _, entree in ipairs(depot_courant.donnees_requises or {})
      unless chemin_relatif_valide(entree.chemin)
        error("chemin de donnée invalide : " .. tostring(entree.chemin), 0)
      cible = joindre(temp, entree.chemin)
      -- Le dossier du modèle d'abord, puis --donnees par-dessus : un fichier
      -- de --donnees l'emporte sur celui du modèle du même chemin.
      source_modele = depot_courant.modele and joindre(depot_courant.modele, entree.chemin)
      if source_modele and unix.stat source_modele
        copier_entree_donnees(source_modele, cible)
      if entree.source == "donnees" and entree.resolu
        copier_entree_donnees(entree.resolu, cible)
      elseif not unix.stat(cible)
        error("donnée introuvable : " .. tostring(entree.resolu or entree.chemin), 0)
    -- Le modèle d'abord, puis --donnees, qui l'emporte fichier par fichier.
    racine_originale = reglages.racine_original or reglages.racine or ""
    bases = {}
    if depot_courant.modele and depot_courant.modele != ""
      bases[#bases + 1] = depot_courant.modele
    bases[#bases + 1] = racine_originale
    for _, base in ipairs bases
      source = joindre(base, "polices")
      if est_dossier source
        copier_arbre(source, joindre(temp, "polices"))
  unless ok
    pcall(effacer, temp)
    depot_courant.donnees_temp = nil
    error("préparation des données impossible : " .. tostring(erreur), 0)
  depot_courant.donnees_temp = temp
  temp

depot.nettoyer_donnees = (reglages) ->
  depot_courant = reglages and reglages.depot
  if depot_courant and depot_courant.donnees_temp
    temp = depot_courant.donnees_temp
    effacer temp
    depot_courant.donnees_temp = nil
  nil

-- Prépende les chemins du modèle (racine, src et paquet SILE) à package.path
-- sans retirer les chemins existants ; le serveur web s'en sert pour charger les
-- modules du générateur qu'il appelle (par exemple la lecture du cache).
depot.ajouter_chemins = (modele, paquet_sile) ->
  unless type(modele) == "string" and modele != ""
    error("dossier du modèle absent", 0)
  modele = modele\gsub "/+$", ""
  paquet_sile = paquet_sile or joindre(modele, "sile")
  motifs = {
    modele .. "/?.lua",
    modele .. "/?/init.lua",
    modele .. "/src/?.lua",
    modele .. "/src/?/init.lua",
    modele .. "/build/?.lua",
    modele .. "/build/?/init.lua",
    paquet_sile .. "/?.lua",
    paquet_sile .. "/?/init.lua",
    paquet_sile .. "/lua-libraries/?.lua",
    paquet_sile .. "/lua-libraries/?/init.lua",
  }
  vus = {}
  ajoutes = {}
  for _, motif in ipairs motifs
    unless vus[motif]
      vus[motif] = true
      ajoutes[#ajoutes + 1] = motif
  ancien = package.path or ""
  nouveau = table.concat(ajoutes, ";")
  if ancien != ""
    nouveau = nouveau .. ";" .. ancien
  package.path = nouveau

-- Charge le générateur compilé en Lua du dossier de modèle « modele ».
depot.charger_generateur = (modele, chemin) ->
  unless type(modele) == "string" and modele != ""
    error("lecture du générateur impossible : dossier du modèle absent (" .. tostring(chemin) .. ")", 0)
  modele = modele\gsub "/+$", ""
  chemin = tostring(chemin)
  paquet_sile = joindre(modele, "sile")
  manifeste_chemin = joindre(modele, "manifeste.json")
  if est_fichier manifeste_chemin
    ok_manifeste, contenu = pcall(lire, manifeste_chemin)
    if ok_manifeste and type(DecodeJson) == "function"
      manifeste, erreur = DecodeJson(contenu)
      if not erreur and type(manifeste) == "table" and type(manifeste.paquet_sile) == "string" and chemin_relatif_valide(manifeste.paquet_sile)
        paquet_sile = joindre(modele, manifeste.paquet_sile)
  depot.ajouter_chemins(modele, paquet_sile)
  unless est_fichier chemin
    error("lecture du générateur impossible (fichier absent ou illisible) : " .. chemin, 0)
  fichier, erreur_lecture = io.open(chemin, "rb")
  unless fichier
    error("lecture du générateur impossible : " .. chemin .. " (" .. tostring(erreur_lecture) .. ")", 0)
  fichier\close()
  chunk, erreur_compilation = loadfile(chemin)
  unless chunk
    error("compilation du générateur impossible : " .. chemin .. " (" .. tostring(erreur_compilation) .. ")", 0)
  ok, resultat = pcall(chunk)
  unless ok
    error("exécution du générateur impossible : " .. chemin .. " (" .. tostring(resultat) .. ")", 0)
  unless type(resultat) == "table"
    error("format du générateur invalide : " .. chemin .. " doit retourner une table avec une fonction ecrire (reçu : " .. type(resultat) .. ")", 0)
  unless type(resultat.ecrire) == "function"
    error("format du générateur invalide : " .. chemin .. " doit retourner une table avec une fonction ecrire", 0)
  resultat

-- Dépôt d'un appel : les polices viennent de la racine donnée, ou à défaut de
-- l'exécutable ; « modele » est le dossier du modèle de document externe
-- désigné par --modele, s'il y en a un. Son manifeste est validé ici, avant
-- toute exécution du générateur, et exposé avec les chemins résolus.
(racine, modele, options) ->
  d = {}
  for nom, f in pairs(depot)
    d[nom] = f
  d.modele = modele
  if modele and modele != ""
    valide = valider_manifeste(modele, racine, options and options.tolerer_donnees_absentes)
    d.manifeste = valide.manifeste
    d.generateur = valide.generateur
    d.paquet_sile = valide.paquet_sile
    d.module_sile = valide.module_sile
    d.nom_paquet = valide.nom_paquet
    d.donnees_requises = valide.donnees_requises
    d.donnees_manquantes = valide.donnees_manquantes
  d.ajouter_chemins = () -> depot.ajouter_chemins(modele, d.paquet_sile)
  d.copier_police = (spec, sortie) ->
    base = racine
    if d.donnees_temp
      base = (d.donnees_temp\gsub "/+$", "") .. "/"
    copier_police(base, spec, sortie)
  d.preparer = (sortie, gabc) -> preparer(d, sortie, gabc)
  d.copier_donnees = (sortie, racine, profil) -> copier_donnees(d, sortie, racine, profil)
  d.copier_programme = (sortie) -> copier_programme(d, sortie)
  d
