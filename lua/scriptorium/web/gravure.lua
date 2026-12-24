-- Gravure en arrière-plan d'un document web.
--
-- lancer() (dans un processus du serveur) détache un processus à lui (double
-- fork, nouvelle session) qui relance l'exécutable ; superviser() (ce
-- processus) écrit le document puis le grave dans un fils, et arrête tout sur
-- demande (fichier « arreter ») ou quand le serveur disparaît.
--
-- Verrous fcntl : <données>/documents/.verrou (une gravure à la fois) et
-- <document>/.verrou (ce document est en cours). Un état « en cours » sans
-- verrou est celui d'une gravure interrompue.

local donnees = require("scriptorium.web.donnees")
local diagnostiquer = require("scriptorium.web.diagnostic")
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

-- État d'un document : { etat = "jamais" | "en-cours" | "fini" | "echec" |
-- "arrete" | "interrompu", phase, passe, page, message }.
function M.etat (racine, nom)
  local dossier = donnees.dossier(racine, nom)
  -- Le verrou d'abord : un superviseur note son état avant de le lâcher.
  local actif = verrouille(dossier .. "/.verrou")
  local texte = donnees.lire(dossier .. "/etat.json")
  local etat = texte and DecodeJson(texte) or { etat = "jamais" }
  if etat.etat == "en-cours" and not actif then
    etat.etat = "interrompu"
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

function M.arreter (racine, nom)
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
  local ok, resultat = pcall(action)
  unix.close(fd)
  if not ok then
    error(resultat, 0)
  end
  return resultat
end

-- Détache la gravure du document. Refus si une gravure est déjà en cours.
function M.lancer (racine, nom, serveur)
  local dossier = donnees.dossier(racine, nom)
  local reglages = donnees.reglages(racine, nom)
  -- Un choix vide est refusé tout de suite, pas au fond du journal.
  if donnees.type(reglages) ~= "libre" then
    donnees.selection(donnees.ordo(racine), reglages)
  end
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
      unix.unlink(dossier .. "/arreter")
      noter(dossier, { etat = "en-cours", phase = "génération" })
      local journal = assert(unix.open(dossier .. "/gravure.log",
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
      unix.execve(SCRIPTORIUM_EXE, { SCRIPTORIUM_EXE, "web-gravure", racine, nom, tostring(serveur) },
        unix.environ())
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

-- Dans le fils du superviseur : grave un document libre avec SILE.
local function graver_libre (racine, nom, dossier)
  local libre = dossier .. "/libre"
  donnees.preparer_polices(racine, nom)
  processus.intercepter()
  unix.unlink(libre .. "/document.pdf")
  assert(unix.chdir(libre))
  return processus.executer(SCRIPTORIUM_EXE, { SCRIPTORIUM_EXE, "sile", "document.sil" },
    unix.environ(), true, function (donnees_lues)
      processus.ecrire(1, donnees_lues)
    end) and 0 or 1
end

-- Dans le fils du superviseur : écrit le document puis le grave.
local function graver (racine, nom, dossier)
  local reglages = donnees.reglages(racine, nom)
  if donnees.type(reglages) == "libre" then
    return graver_libre(racine, nom, dossier)
  end
  local derive = require("scriptorium.web.derive")(racine, dossier, reglages)
  local arguments = { SCRIPTORIUM_EXE, "document", "--donnees", derive.racine,
    "--profil", derive.profil, "-o", dossier .. "/livre" }
  for _, cle in ipairs({ "sections", "jours", "periode" }) do
    if derive.selection[cle] then
      arguments[#arguments + 1] = "--" .. cle
      arguments[#arguments + 1] = derive.selection[cle]
    end
  end
  processus.intercepter()
  unix.unlink(dossier .. "/livre/livre.pdf")
  if not processus.executer(SCRIPTORIUM_EXE, arguments, unix.environ(), true, function (d)
    processus.ecrire(1, d)
  end) then
    return 1
  end
  return require("scriptorium.grave")({
    sil = dossier .. "/livre/livre.sil",
    passesMax = 6,
    progression = function (passe)
      noter(dossier, { etat = "en-cours", phase = "gravure", passe = passe })
    end,
  })
end

local function dernier_message (journal)
  local lignes = {}
  for ligne in (journal or ""):gmatch("[^\n]+") do
    lignes[#lignes + 1] = ligne
  end
  local message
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
      message = ligne
    end
  end
  return message
end

local function abreger (message)
  if message and #message > 2000 then
    return message:sub(1, 2000):gsub("[\192-\255][\128-\191]*$", "") .. "…"
  end
  return message
end

function M.superviser (racine, nom, serveur)
  local dossier = donnees.dossier(racine, nom)
  local signal_recu = false
  for _, signal in ipairs({ unix.SIGINT, unix.SIGTERM, unix.SIGHUP }) do
    unix.sigaction(signal, function () signal_recu = true end)
  end
  local fils = assert(unix.fork())
  if fils == 0 then
    unix.setpgid(0, 0)
    local ok, code = pcall(graver, racine, nom, dossier)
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
  local etat = { etat = arret or (reussi and "fini" or "echec") }
  if etat.etat == "echec" then
    local message = dernier_message(donnees.lire(dossier .. "/gravure.log"))
    if message and donnees.type(donnees.reglages(racine, nom)) == "libre" then
      local traduction, ligne, colonne = diagnostiquer(message)
      etat.ligne, etat.colonne = ligne, colonne
      if traduction then
        etat.message, etat.origine = abreger(traduction), abreger(message)
      end
    end
    etat.message = etat.message or abreger(message)
      or "la gravure s'est arrêtée sans message : recommencez ; le journal donne le détail."
  elseif etat.etat == "fini" then
    -- Copie du dernier PDF réussi avant d'annoncer la fin : l'aperçu peut être
    -- relu tout de suite, et reste affiché pendant la gravure suivante.
    local ok, erreur = pcall(donnees.copier_atomique,
      donnees.pdf(racine, nom), donnees.apercu_pdf(racine, nom))
    if not ok then
      etat = { etat = "echec", message = "copie de l'aperçu impossible : " .. tostring(erreur) }
    end
  end
  noter(dossier, etat)
  unix.unlink(dossier .. "/arreter")
end

return M
