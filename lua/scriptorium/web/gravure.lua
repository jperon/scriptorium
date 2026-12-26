-- Gravure en arrière-plan d'un document web, du maître ou d'un fragment
-- (partie).
--
-- lancer() (dans un processus du serveur) détache un processus à lui (double
-- fork, nouvelle session) qui relance l'exécutable ; superviser() (ce
-- processus) écrit le document puis le grave dans un fils, et arrête tout sur
-- demande (fichier « arreter ») ou quand le serveur disparaît.
--
-- Verrous fcntl : <données>/documents/.verrou (une gravure à la fois) et
-- <document>/.verrou (ce document est en cours). Un état « en cours » sans
-- verrou est celui d'une gravure interrompue. Pour un fragment, état, journal
-- et aperçu sont dans <document>/<livre|libre>/gravures/…/ ; le verrou et le
-- fichier « arreter » restent ceux du document.

local donnees = require("scriptorium.web.donnees")
local diagnostiquer = require("scriptorium.web.diagnostic")
local inclusions = require("scriptorium.inclusions")
local lfs = require("lfs")
local processus = require("scriptorium.processus")

local M = {}

local function verrouiller (chemin)
  local fd = assert(unix.open(chemin, unix.O_RDWR | unix.O_CREAT, 420))
  if unix.fcntl(fd, unix.F_SETLK, unix.F_WRLCK) then
    return fd
  end
  unix.close(fd)
end

local function verrouille (chemin)
  local fd = unix.open(chemin, unix.O_RDWR)
  if not fd then
    return false
  end
  local genre = unix.fcntl(fd, unix.F_GETLK, unix.F_WRLCK)
  unix.close(fd)
  return genre ~= nil and genre ~= unix.F_UNLCK
end

local function noter (dossier, etat)
  donnees.ecrire(dossier .. "/etat.json", assert(EncodeJson(etat)))
end

local function normaliser_partie (partie)
  if partie == nil or partie == "" then
    return nil
  end
  return partie
end

local function dossier_cible (racine, nom, partie, reglages)
  return donnees.dossier_etat(racine, nom, partie, reglages)
end

-- Contenu brut d'etat.json dans un dossier d'état (sans verrou ni journal).
function M.etat_fichier (dossier)
  local texte = donnees.lire(dossier .. "/etat.json")
  return texte and DecodeJson(texte) or { etat = "jamais" }
end

-- État d'un document (ou d'un fragment) : { etat = "jamais" | "en-cours" |
-- "fini" | "echec" | "arrete" | "interrompu", phase, passe, page, message }.
function M.etat (racine, nom, partie)
  partie = normaliser_partie(partie)
  local document = donnees.dossier(racine, nom)
  local reglages
  if partie then
    reglages = donnees.reglages(racine, nom)
  end
  local dossier = dossier_cible(racine, nom, partie, reglages)
  -- Le verrou d'abord : un superviseur note son état avant de le lâcher.
  local actif = verrouille(document .. "/.verrou")
  local etat = M.etat_fichier(dossier)
  if etat.etat == "en-cours" and not actif then
    etat.etat = "interrompu"
  elseif etat.etat == "en-cours" and actif then
    local cible = donnees.lire(document .. "/.cible")
    if cible ~= nil then
      cible = cible:gsub("\n$", "")
      if cible ~= (partie or "") then
        etat.etat = "interrompu"
      end
    end
  end
  local journal = unix.open(dossier .. "/gravure.log", unix.O_RDONLY)
  if journal then
    local taille = unix.fstat(journal):size()
    local fin = unix.read(journal, 4000, math.max(0, taille - 4000)) or ""
    unix.close(journal)
    etat.journal = fin
    if etat.etat == "en-cours" and etat.phase == "gravure" then
      for page in fin:gmatch("%[(%d+)%]") do
        etat.page = tonumber(page)
      end
    end
  end
  return etat
end

-- Vrai si une gravure (du maître ou d'un fragment) tient le verrou du
-- document.
function M.en_cours (racine, nom)
  return verrouille(donnees.dossier(racine, nom) .. "/.verrou")
end

function M.arreter (racine, nom, partie)
  -- « arrêter » arrête la gravure du document, quelle que soit la partie.
  donnees.ecrire(donnees.dossier(racine, nom) .. "/arreter", "")
end

-- Exécute « action » en tenant le verrou du document : aucune gravure ne peut
-- être en cours ni démarrer pendant ce temps.
function M.exclusivement (racine, nom, action)
  local fd = verrouiller(donnees.dossier(racine, nom) .. "/.verrou")
  if not fd then
    donnees.refus("Ce document est en cours de gravure : attendez qu’elle finisse ou "
      .. "arrêtez-la, puis recommencez.", 409)
  end
  local resultats = table.pack(pcall(action))
  unix.close(fd)
  if not resultats[1] then
    error(resultats[2], 0)
  end
  return table.unpack(resultats, 2, resultats.n)
end

-- Écrit le dossier de document d'un modele avec la commande « document »,
-- dans un dossier temporaire voisin, puis le renomme en <document>/livre.
-- Rend true, ou false et un message clair. À appeler sous exclusivement().
function M.creer_document (racine, nom, reglages)
  local dossier = donnees.dossier(racine, nom)
  local tmp = dossier .. "/livre.tmp-" .. unix.getpid()
  donnees.supprimer_dossier(tmp)
  local derive = require("scriptorium.web.derive")(racine, dossier, reglages)
  local arguments = { SCRIPTORIUM_EXE, "document", "--donnees", derive.racine,
    "--profil", derive.profil, "-o", tmp }
  for _, cle in ipairs({ "sections", "jours", "periode" }) do
    if derive.selection[cle] then
      arguments[#arguments + 1] = "--" .. cle
      arguments[#arguments + 1] = derive.selection[cle]
    end
  end
  local morceaux = {}
  local reussi = require("scriptorium.processus").executer(SCRIPTORIUM_EXE, arguments,
    unix.environ(), true, function (sortie)
      if #morceaux < 4000 then
        morceaux[#morceaux + 1] = sortie
      end
    end)
  if not reussi then
    donnees.supprimer_dossier(tmp)
    local texte = table.concat(morceaux)
    local message
    for ligne in texte:gmatch("[^\n]+") do
      local detail = ligne:match("^document : (.*)$")
      if detail then
        message = detail
      end
    end
    if not message or message == "" then
      for ligne in texte:gmatch("[^\n]+") do
        if ligne:match("%S") then
          message = ligne
        end
      end
    end
    return false, message or "la commande document a échoué."
  end
  -- Le manifeste du générateur ne vaut plus quand l'utilisateur retire,
  -- déplace ou ajoute un \cantus : sans lui, le paquet vérifie le compte
  -- lui-même.
  unix.unlink(tmp .. "/occurrences.tsv")
  local cible = dossier .. "/livre"
  local ancien
  if unix.stat(cible, unix.AT_SYMLINK_NOFOLLOW) then
    ancien = dossier .. "/livre.ancien-" .. unix.getpid()
    donnees.supprimer_dossier(ancien)
    local renomme, erreur = unix.rename(cible, ancien)
    if not renomme then
      donnees.supprimer_dossier(tmp)
      return false, "remplacement du dossier livre impossible : " .. tostring(erreur)
    end
  end
  local renomme, erreur = unix.rename(tmp, cible)
  if not renomme then
    if ancien then
      unix.rename(ancien, cible)
    end
    donnees.supprimer_dossier(tmp)
    return false, "renommage du document impossible : " .. tostring(erreur)
  end
  if ancien then
    -- Garde le cache de gravure de l'ancien document dans le nouveau.
    local cache_ancien = ancien .. "/tmp-gabc"
    if unix.stat(cache_ancien) then
      local cache_nouveau = cible .. "/tmp-gabc"
      donnees.supprimer_dossier(cache_nouveau)
      local ok_cache, erreur_cache = unix.rename(cache_ancien, cache_nouveau)
      if not ok_cache then
        donnees.supprimer_dossier(cible)
        unix.rename(ancien, cible)
        return false, "déplacement du cache de gravure impossible : " .. tostring(erreur_cache)
      end
    end
    donnees.supprimer_dossier(ancien)
  end
  return true
end

-- Refuse un jour sans contenu (\dies sans chant ni autre contenu) et, pour
-- le document entier, nomme les jours vides.
local function verifier_jours_vides (racine, nom, reglages, e, partie)
  local base = donnees.dossier_editable(racine, nom, reglages)
  local function lire_rel (rel)
    if not inclusions.chemin_valide(base, rel) then
      return nil
    end
    return donnees.lire(base .. "/" .. rel)
  end
  if partie then
    local contenu = lire_rel(partie)
    if contenu and inclusions.jour_sans_contenu(contenu) then
      donnees.refus("Ce jour n’a encore aucun chant : ajoutez-en un depuis le plan "
        .. "(menu ⋯), puis gravez.", 400)
    end
    return
  end
  local vides = inclusions.jours_sans_contenu(e.source, lire_rel)
  if #vides == 0 then
    return
  end
  local noms = {}
  for _, vide in ipairs(vides) do
    noms[#noms + 1] = "« " .. vide.titre .. " »"
  end
  if #vides == 1 then
    donnees.refus("Le jour " .. noms[1] .. " n’a encore aucun chant : ajoutez-en un "
      .. "depuis le plan (menu ⋯), puis gravez.", 400)
  end
  donnees.refus("Les jours " .. table.concat(noms, ", ") .. " n’ont encore aucun chant : "
    .. "ajoutez-en un depuis le plan (menu ⋯), puis gravez.", 400)
end

local function est_partition (partie)
  return type(partie) == "string" and (partie:match("%.gabc$") or partie:match("%.ly$") or partie:match("%.ily$"))
end
-- Détache la gravure du document (ou du fragment partie). Refus si une
-- gravure est déjà en cours.
function M.lancer (racine, nom, serveur, partie)
  partie = normaliser_partie(partie)
  local dossier = donnees.dossier(racine, nom)
  local reglages = donnees.reglages(racine, nom)
  local e = donnees.editable(reglages)
  if not e then
    donnees.refus("Ce modele est encore en préparation : ouvrez-le et cliquez sur "
      .. "« Créer le document ».", 400)
  end
  if partie then
    partie = donnees.valider_partie(racine, nom, reglages, partie)
  end
  local partition = est_partition(partie)
  if not partition then
    verifier_jours_vides(racine, nom, reglages, e, partie)
  end
  local cible = dossier_cible(racine, nom, partie, reglages)
  local modele_cree = (not partition) and donnees.type(reglages) ~= "libre"
  local empreinte = donnees.empreinte_editable(racine, nom, reglages, partie)
  local lecture, ecriture = assert(unix.pipe())
  local relais = assert(unix.fork())
  if relais == 0 then
    unix.close(lecture)
    unix.setsid()
    if assert(unix.fork()) ~= 0 then
      unix.exit(0)
    end
    local ok, erreur = pcall(function ()
      -- Aucun descripteur du serveur (écoute, connexion) ne doit survivre.
      for fd = 3, 255 do
        if fd ~= ecriture then
          unix.close(fd)
        end
      end
      -- Les verrous survivent à execve : leurs descripteurs restent ouverts.
      if not verrouiller(racine .. "/documents/.verrou") then
        unix.write(ecriture, "occupe")
        unix.exit(0)
      end
      assert(verrouiller(dossier .. "/.verrou"))
      assert(unix.makedirs(cible))
      donnees.ecrire(dossier .. "/.cible", partie or "")
      unix.unlink(dossier .. "/arreter")
      if modele_cree then
        noter(cible, { etat = "en-cours", phase = "gravure", passe = 1,
          texte_sha256 = empreinte })
      else
        noter(cible, { etat = "en-cours", phase = "génération",
          texte_sha256 = empreinte })
      end
      local journal = assert(unix.open(cible .. "/gravure.log",
        unix.O_WRONLY | unix.O_CREAT | unix.O_TRUNC, 420))
      local nul = assert(unix.open("/dev/null", unix.O_RDONLY))
      unix.dup(nul, 0)
      unix.dup(journal, 1)
      unix.dup(journal, 2)
      unix.close(nul)
      unix.close(journal)
      unix.sigprocmask(unix.SIG_SETMASK, unix.Sigset())
      for _, signal in ipairs({ unix.SIGINT, unix.SIGTERM, unix.SIGHUP, unix.SIGPIPE, unix.SIGCHLD }) do
        unix.sigaction(signal, unix.SIG_DFL)
      end
      unix.write(ecriture, "ok")
      unix.close(ecriture)
      local arguments = { SCRIPTORIUM_EXE, "web-gravure", racine, nom, tostring(serveur),
        partie or "" }
      local env = unix.environ()
      env[#env + 1] = "SCRIPTORIUM_SYNC=1"
      unix.execve(SCRIPTORIUM_EXE, arguments, env)
    end)
    unix.write(ecriture, tostring(erreur))
    unix.exit(1)
  end
  unix.close(ecriture)
  unix.wait(relais)
  local reponse = unix.read(lecture)
  unix.close(lecture)
  if reponse == "occupe" then
    donnees.refus("Une gravure est déjà en cours : attendez qu’elle finisse ou arrêtez-la, "
      .. "puis recommencez.", 409)
  elseif reponse ~= "ok" then
    Log(kLogError, "lancement de la gravure : " .. tostring(reponse))
    donnees.refus("La gravure n’a pas pu démarrer : fermez Scriptorium, relancez-le et "
      .. "recommencez.", 500)
  end
end

-- Dans le fils du superviseur : grave un document éditable avec SILE.
local function graver_sile (racine, nom, dossier, reglages, e)
  local ed = dossier .. "/" .. e.dossier
  donnees.preparer_polices(racine, nom, reglages)
  processus.intercepter()
  unix.unlink(ed .. "/" .. e.pdf)
  assert(unix.chdir(ed))
  return processus.executer(SCRIPTORIUM_EXE, { SCRIPTORIUM_EXE, "sile", e.source },
    unix.environ(), true, function (donnees_lues)
      processus.ecrire(1, donnees_lues)
    end) and 0 or 1
end

local function nom_enveloppe (base)
  local debut = ".partie-" .. tostring(unix.getpid())
  local nom, rang = debut .. ".sil", 1
  while lfs.attributes(base .. "/" .. nom, "mode") do
    rang = rang + 1
    nom = debut .. "-" .. rang .. ".sil"
  end
  return nom
end


-- Dans le fils du superviseur : grave un fragment en une seule passe.
-- Pour une partition (.gabc/.ly), l'enveloppe contient la commande de citation.
local function graver_sile_partie (racine, nom, dossier, reglages, e, partie)
  local ed = dossier .. "/" .. e.dossier
  donnees.preparer_polices(racine, nom, reglages)
  processus.intercepter()
  local pdf = donnees.pdf(racine, nom, reglages, partie)
  unix.unlink(pdf)
  local sous = "gravures/" .. inclusions.chemin_gravure(partie)
  assert(unix.makedirs(ed .. "/" .. sous))
  local contenu_maitre = donnees.lire(ed .. "/" .. e.source) or ""
  local enveloppe = nom_enveloppe(ed)
  local corps
  local preambule = inclusions.preamble(contenu_maitre)
  if est_partition(partie) then
    local source_partie = donnees.lire(ed .. "/" .. partie) or ""
    -- chercher la commande de citation dans le maître (et les fragments ?)
    local commande = inclusions.commande_pour_fichier(contenu_maitre, partie, donnees.type(reglages))
    if not commande then
      -- chercher dans les fichiers inclus du maître
      for _, inc in ipairs(inclusions.lister(contenu_maitre)) do
        local f = donnees.lire(ed .. "/" .. inc.chemin)
        if f then
          commande = inclusions.commande_pour_fichier(f, partie, donnees.type(reglages))
          if commande then break end
        end
      end
    end
    if not commande then
      commande = inclusions.commande_pour_fichier("", partie, donnees.type(reglages))
    end
    corps = commande
    -- Préambule élargi : garder tous les \use/script avant le corps.
    local lignes = {}
    local en_bloc = false
    for ligne in ((contenu_maitre or "") .. "\n"):gmatch("([^\n]*)\n") do
      local code = ligne
      if en_bloc then
        local finb = code:find("%}", 1, true)
        if finb then en_bloc = false; code = code:sub(finb+2) else code = "" end
      end
      if not en_bloc then
        local pos = 1
        while true do
          local p = code:find("%%", pos, true)
          if not p then break end
          local nbs = 0; local j = p-1; while j>=1 and code:sub(j,j)=="\\" do nbs=nbs+1; j=j-1 end
          if nbs % 2 == 0 then
            if code:sub(p+1,p+1) == "{" then en_bloc = code:sub(p+2):find("%}",1,true) == nil; code = code:sub(1,p-1); break
            else code = code:sub(1,p-1); break end
          end
          pos = p+1
        end
      end
      if code:match("^%s*\\include") or code:match("^%s*\\cantus") or code:match("^%s*\\gabcfile")
        or code:match("^%s*\\lilypondfile") or code:match("^%s*\\includely") or code:match("^%s*\\musicfile")
        or code:match("^%s*\\end{document}") then
        -- stop before body
      else
        lignes[#lignes+1] = ligne
        -- keep going? we should stop at real body; but safe to keep until content markers
      end
      if code:match("^%s*\\include") or code:match("^%s*\\cantus") or code:match("^%s*\\gabcfile")
        or code:match("^%s*\\lilypondfile") or code:match("^%s*\\includely") or code:match("^%s*\\musicfile")
        or code:match("^%s*\\end{document}") then
        break
      end
    end
    local pre2 = table.concat(lignes, "\n")
    if pre2:match("\\use") or pre2:match("\\script") then preambule = pre2 end
  end
  local contenu = inclusions.enveloppe(preambule, partie, sous, corps)
  local f = assert(io.open(ed .. "/" .. enveloppe, "wb"))
  assert(f:write(contenu))
  assert(f:close())
  local ok, code = pcall(function ()
    assert(unix.chdir(ed))
    local reussi = processus.executer(SCRIPTORIUM_EXE,
      { SCRIPTORIUM_EXE, "sile", "-o", sous .. "/" .. inclusions.nom_partie(partie) .. ".pdf",
        enveloppe },
      unix.environ(), true, function (donnees_lues)
        processus.ecrire(1, donnees_lues)
      end)
    local signal = processus.interruption()
    if signal then
      return 128 + signal
    end
    return reussi and 0 or 1
  end)
  os.remove(ed .. "/" .. enveloppe)
  local prefixe = enveloppe:gsub("%.sil$", "")
  for _, extension in ipairs({ ".aux", ".toc", ".log", ".pdf" }) do
    os.remove(ed .. "/" .. prefixe .. extension)
  end
  if not ok then
    error(code, 0)
  end
  return code
end

-- Dans le fils du superviseur : grave un modele créé, sans jamais réécrire
-- son texte : plusieurs passes sur livre/livre.sil (ou sur un fragment).
local function graver_modele (racine, nom, dossier, reglages, e, empreinte, partie)
  local ed = dossier .. "/" .. e.dossier
  donnees.preparer_polices(racine, nom, reglages)
  unix.unlink(donnees.pdf(racine, nom, reglages, partie))
  local cible = dossier_cible(racine, nom, partie, reglages)
  return require("scriptorium.grave")({
    sil = ed .. "/" .. e.source,
    partie = partie,
    passesMax = 6,
    -- Pièces gravées en parallèle à cache vide ; le bassin demande un shell.
    async = unix.access("/bin/sh", unix.X_OK) == true,
    progression = function (passe)
      noter(cible, { etat = "en-cours", phase = "gravure", passe = passe,
        texte_sha256 = empreinte })
    end,
    avancementSections = function (faites, total)
      noter(cible, { etat = "en-cours", phase = "sections", passe = 1,
        sections_faites = faites, sections_total = total, texte_sha256 = empreinte })
    end,
  })
end

local function graver (racine, nom, dossier, empreinte, partie)
  local reglages = donnees.reglages(racine, nom)
  local e = donnees.editable(reglages)
  if not e then
    io.stderr:write("web : ce modele est encore en préparation.\n")
    return 1
  end
  if partie and est_partition(partie) then
    return graver_sile_partie(racine, nom, dossier, reglages, e, partie)
  end
  if donnees.type(reglages) == "libre" then
    if partie then
      return graver_sile_partie(racine, nom, dossier, reglages, e, partie)
    end
    return graver_sile(racine, nom, dossier, reglages, e)
  end
  return graver_modele(racine, nom, dossier, reglages, e, empreinte, partie)
end

local function dernier_message (journal)
  local lignes = {}
  for ligne in (journal or ""):gmatch("[^\n]+") do
    lignes[#lignes + 1] = ligne
  end
  local message, message_grave
  for i, ligne in ipairs(lignes) do
    if ligne:match("^! ") or ligne:match("^police introuvable") then
      local bloc = { ligne }
      local j = i + 1
      while j <= #lignes do
        local l = lignes[j]
        if l:match("^/zip/") or l:match("^stack traceback:") or l:match("^%[C%]") then
          break
        end
        bloc[#bloc + 1] = l
        j = j + 1
      end
      while #bloc > 1 and bloc[#bloc]:match("^%s*$") do
        table.remove(bloc)
      end
      message = table.concat(bloc, "\n")
    elseif ligne:match("^document : ") or ligne:match("^grave : ")
      or ligne:match("^pas de point fixe") or ligne:match("^web : ")
      or ligne:match("^police ") then
      message_grave = ligne
    end
  end
  -- Le lanceur de passes ajoute « grave : SILE a échoué… » après le message
  -- de SILE : garder le message de SILE, plus utile.
  if message then
    return message
  end
  return message_grave
end

local function abreger (message)
  if message and #message > 2000 then
    return message:sub(1, 2000):gsub("[\192-\255][\128-\191]*$", "") .. "…"
  end
  return message
end

function M.superviser (racine, nom, serveur, partie)
  partie = normaliser_partie(partie)
  local dossier = donnees.dossier(racine, nom)
  local reglages = donnees.reglages(racine, nom)
  local cible = dossier_cible(racine, nom, partie, reglages)
  local empreinte
  local etat_initial = donnees.lire(cible .. "/etat.json")
  if etat_initial then
    local decode = DecodeJson(etat_initial)
    empreinte = decode and decode.texte_sha256
  end
  local signal_recu = false
  for _, signal in ipairs({ unix.SIGINT, unix.SIGTERM, unix.SIGHUP }) do
    unix.sigaction(signal, function () signal_recu = true end)
  end
  local fils = assert(unix.fork())
  if fils == 0 then
    unix.setpgid(0, 0)
    local ok, code = pcall(graver, racine, nom, dossier, empreinte, partie)
    if not ok then
      io.stderr:write("web : ", type(code) == "table" and code.message or tostring(code), "\n")
      code = 1
    end
    io.stdout:flush()
    unix.exit(code)
  end
  unix.setpgid(fils, fils)
  local arret, depuis, statut
  while true do
    local fini, s = unix.wait(fils, unix.WNOHANG)
    if fini == fils then
      statut = s
      break
    end
    if not arret then
      if unix.stat(dossier .. "/arreter") then
        arret = "arrete"
      elseif signal_recu or not unix.kill(serveur, 0) then
        arret = "interrompu"
      end
      if arret then
        depuis = unix.clock_gettime()
        unix.kill(-fils, unix.SIGTERM)
      end
    elseif unix.clock_gettime() - depuis > 10 then
      unix.kill(-fils, unix.SIGKILL)
    end
    unix.nanosleep(0, 200000000)
  end
  -- Ne rien laisser du groupe (passes, ouvriers).
  unix.kill(-fils, unix.SIGKILL)
  local reussi = unix.WIFEXITED(statut) and unix.WEXITSTATUS(statut) == 0
  local etat = { etat = arret or (reussi and "fini" or "echec"),
    texte_sha256 = empreinte }
  if etat.etat == "echec" then
    local message = dernier_message(donnees.lire(cible .. "/gravure.log"))
    local e = donnees.editable(reglages)
    if message and e then
      local source = partie or e.source
      local traduction, ligne, colonne, fichier = diagnostiquer(message, source)
      etat.ligne, etat.colonne, etat.fichier = ligne, colonne, fichier
      if traduction then
        etat.message, etat.origine = abreger(traduction), abreger(message)
      end
    end
    etat.message = etat.message or abreger(message)
      or "la gravure s'est arrêtée sans message : recommencez ; le journal donne le détail."
  elseif etat.etat == "fini" then
    -- Copie du dernier PDF réussi avant d'annoncer la fin : l'aperçu peut être
    -- relu tout de suite, et reste affiché pendant la gravure suivante.
    local pdf = donnees.pdf(racine, nom, reglages, partie)
    local apercu = donnees.apercu_pdf(racine, nom, partie, reglages)
    local ok, erreur = pcall(donnees.copier_atomique, pdf, apercu)
    if not ok then
      etat = { etat = "echec", message = "copie de l'aperçu impossible : " .. tostring(erreur),
        texte_sha256 = empreinte }
    else
      -- Repères de synchronisation (absents sur les anciens PDF) : copie
      -- best-effort, sans faire échouer la gravure.
      local sync = pdf .. ".sync.json"
      local sync_apercu = apercu .. ".sync.json"
      if unix.stat(sync) then
        pcall(donnees.copier_atomique, sync, sync_apercu)
      else
        pcall(unix.unlink, sync_apercu)
      end
    end
  end
  noter(cible, etat)
  unix.unlink(dossier .. "/arreter")
  unix.unlink(dossier .. "/.cible")
end

return M
