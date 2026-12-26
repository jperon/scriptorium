-- Boucle de passes d'un document scriptorium autonome, jusqu'au point fixe de
-- livre.aux (renvois, Index, table) et de retournements.tsv (tournes), puis
-- contrôles. Reprend le lanceur « grave » des documents, sans shell.
--
-- Avec options.partie (chemin relatif d'un fragment), grave ce fragment seul :
-- une enveloppe temporaire est écrite à la racine du document avec le
-- préambule du maître et exitus vers gravures/<chemin>/ ; ses sorties, son
-- état et son PDF y restent, ceux du maître ne sont jamais touchés.

local controles = require("scriptorium.controles")
local inclusions = require("scriptorium.inclusions")
local processus = require("scriptorium.processus")
local lfs = require("lfs")

local AUX, RET, JOURNAL = "livre.aux", "retournements.tsv", "livre-sile.log"
local RAPPORT, ETAT, CACHE = "livre-rapport.tsv", "sil.etat", "tmp-gabc"
-- Fichiers qu'une passe réécrit et que le préchauffage ne doit pas laisser.
local FICHIERS_PASSE = { AUX, "pieces-mesures.tsv", RET, "pages.tsv" }

local function dire (message)
  io.stderr:write(message, "\n")
end

local function lire (chemin)
  local f = io.open(chemin, "rb")
  if not f then
    return nil
  end
  local donnees = f:read("a")
  f:close()
  return donnees
end

local function ecrire (chemin, donnees, mode)
  local f = assert(io.open(chemin, mode or "wb"))
  assert(f:write(donnees))
  assert(f:close())
end

local function existe (chemin)
  return lfs.attributes(chemin, "mode") == "file"
end

-- Copie source sur cible ; sans source, la cible disparaît.
local function copier (source, cible)
  local donnees = lire(source)
  if donnees then
    ecrire(cible, donnees)
  else
    os.remove(cible)
  end
end

local function chemin (ctx, nom)
  return ctx.sortie .. nom
end

-- État des passes lié au contenu du document et de tous ses fragments
-- atteints : s'il a changé, les fichiers de passe présents sont ceux d'un
-- autre contenu. L'empreinte n'a pas la forme de celle du lanceur shell
-- (cksum) : un état écrit par lui fait repartir de zéro. Rend true si la
-- gravure reprend celle du même document.
local function preparerEtat (ctx)
  local somme = "sha256 " .. inclusions.empreinte(ctx.depart, lire, nil, ctx.preambule)
    .. " " .. ctx.depart .. "\n"
  local fichier_etat = chemin(ctx, ETAT)
  local ancien = lire(fichier_etat)
  local aux = chemin(ctx, AUX)
  local ret = chemin(ctx, RET)
  local reprise = ancien == somme and existe(aux)
  if ancien ~= somme and (ancien or existe(aux) or existe(ret)) then
    for _, f in ipairs({ aux, chemin(ctx, "pieces-mesures.tsv"), ret }) do
      os.remove(f)
    end
  end
  ecrire(fichier_etat, somme)
  return reprise
end

local function cacheVide ()
  if lfs.attributes(CACHE, "mode") ~= "directory" then
    return true
  end
  for entree in lfs.dir(CACHE) do
    if entree ~= "." and entree ~= ".." then
      return false
    end
  end
  return true
end

-- Environnement d'une passe : tout reste dans le dossier du document, l'heure
-- est universelle.
local function environnement (racine, exclure_extra)
  local ajouts = {
    HOME = racine .. "/.home",
    XDG_DATA_HOME = racine,
    XDG_CONFIG_HOME = racine .. "/.config",
    XDG_CACHE_HOME = racine .. "/.cache",
    TMPDIR = racine .. "/.tmp",
    TZ = "UTC0",
  }
  if existe(racine .. "/fonts.conf") then
    ajouts.FONTCONFIG_FILE = racine .. "/fonts.conf"
  end
  for _, dossier in ipairs({ ajouts.HOME, ajouts.XDG_CACHE_HOME, ajouts.TMPDIR }) do
    assert(unix.makedirs(dossier))
  end
  local exclure = { GABC_ASYNC = true, SCRIPTORIUM_PASSE = true }
  for _, nom in ipairs(exclure_extra or {}) do
    exclure[nom] = true
  end
  local r = {}
  for _, ligne in ipairs(unix.environ()) do
    local nom = ligne:match("^([^=]*)=")
    if not ajouts[nom] and not exclure[nom] then
      r[#r + 1] = ligne
    end
  end
  for nom, v in pairs(ajouts) do
    r[#r + 1] = nom .. "=" .. v
  end
  return r
end

local function nombre_processeurs ()
  local f = io.open("/proc/cpuinfo", "rb")
  if not f then
    return 1
  end
  local n = 0
  for l in f:lines() do
    if l:match("^processor%s*:") then
      n = n + 1
    end
  end
  f:close()
  if n < 1 then n = 1 end
  return n
end

local function supprimer_recursif (chemin)
  local mode = lfs.symlinkattributes(chemin, "mode")
  if not mode then
    return
  end
  if mode == "directory" then
    for nom in lfs.dir(chemin) do
      if nom ~= "." and nom ~= ".." then
        supprimer_recursif(chemin .. "/" .. nom)
      end
    end
    unix.rmdir(chemin)
  else
    os.remove(chemin)
  end
end

-- Exécute amorce_sections.lua dans un fils (fork) : pas de shell ni d'outil
-- externe. Le script s'appuie sur arg et se termine par os.exit().
local function lancer_script_lua (script, arguments)
  local lecture, ecriture = assert(unix.pipe())
  local pid = assert(unix.fork())
  if pid == 0 then
    unix.close(lecture)
    unix.dup(ecriture, 1)
    unix.close(ecriture)
    unix.sigprocmask(unix.SIG_SETMASK, unix.Sigset())
    for _, signal in ipairs({ unix.SIGINT, unix.SIGTERM, unix.SIGHUP, unix.SIGPIPE, unix.SIGCHLD }) do
      unix.sigaction(signal, unix.SIG_DFL)
    end
    io.stdout:setvbuf("no")
    io.stderr:setvbuf("no")
    os.exit = function (code)
      io.stdout:flush()
      io.stderr:flush()
      unix.exit(code or 0)
    end
    local a = { [0] = script }
    for i, v in ipairs(arguments) do
      a[i] = v
    end
    arg = a
    local ok, err = pcall(dofile, script)
    if not ok then
      io.stderr:write("amorce_sections : " .. tostring(err) .. "\n")
      io.stderr:flush()
      unix.exit(1)
    end
    io.stdout:flush()
    unix.exit(0)
  end
  unix.close(ecriture)
  local morceaux = {}
  while true do
    local donnees, erreur = unix.read(lecture)
    if donnees == "" or (not donnees and erreur:errno() ~= unix.EINTR) then
      break
    end
    if donnees then
      morceaux[#morceaux + 1] = donnees
    end
  end
  unix.close(lecture)
  local fini, statut
  repeat
    fini, statut = unix.wait(pid)
  until fini or statut:errno() ~= unix.EINTR
  local reussi = fini ~= nil and unix.WIFEXITED(statut) and unix.WEXITSTATUS(statut) == 0
  return reussi, table.concat(morceaux)
end

-- Une passe : un processus neuf, sa sortie dans le journal et à l'écran.
local function passe (ctx, numero, asynchrone, options)
  local env = { table.unpack(ctx.env) }
  env[#env + 1] = "GABC_ASYNC=" .. (asynchrone and "1" or "0")
  env[#env + 1] = "SCRIPTORIUM_PASSE=" .. numero
  local arguments = { SCRIPTORIUM_EXE, "sile" }
  for _, a in ipairs(options or ctx.options_sile or {}) do
    arguments[#arguments + 1] = a
  end
  arguments[#arguments + 1] = ctx.sil
  local journal = assert(io.open(chemin(ctx, JOURNAL), "wb"))
  local reussie = processus.executer(SCRIPTORIUM_EXE, arguments, env, true, function (donnees)
    journal:write(donnees)
    processus.ecrire(1, donnees)
  end, function (pid)
    ctx.progression(numero, pid)
  end, asynchrone)
  journal:close()
  return reussie
end

-- Passe de préchauffage du cache de gravure : ses fichiers sont jetés.
local function prechauffer (ctx)
  for _, f in ipairs(FICHIERS_PASSE) do
    local cible = chemin(ctx, f)
    copier(cible, cible .. ".avant")
  end
  local reussie = passe(ctx, 1, true, { "-o", "/dev/null" })
  for _, f in ipairs(FICHIERS_PASSE) do
    local cible = chemin(ctx, f)
    os.remove(cible)
    os.rename(cible .. ".avant", cible)
  end
  return reussie
end

local function identiques (fichier, suffixe)
  suffixe = suffixe or ".avant"
  local avant = lire(fichier .. suffixe)
  return avant ~= nil and avant == lire(fichier)
end

local function oublier (ctx)
  os.remove(chemin(ctx, AUX) .. ".avant")
  os.remove(chemin(ctx, RET) .. ".avant")
end

local function tracer (ctx, dossier, etiquette)
  local nom = tostring(etiquette)
  if type(etiquette) == "number" then
    nom = "p" .. etiquette
  end
  local cible = dossier .. "/" .. nom
  if unix.makedirs(cible) then
    for _, f in ipairs({ AUX, RET }) do
      local donnees = lire(chemin(ctx, f))
      if donnees then
        ecrire(cible .. "/" .. f, donnees)
      end
    end
  end
end

-- « ?? » du PDF : sans pdftotext, pas de texte à examiner.
local function texteDuPdf (ctx, env)
  local pdftotext = unix.commandv("pdftotext")
  if not pdftotext then
    return ""
  end
  local morceaux = {}
  processus.executer(pdftotext, { pdftotext, ctx.pdf, "-" }, env, false, function (d)
    morceaux[#morceaux + 1] = d
  end)
  return table.concat(morceaux)
end

local function controler (ctx, passes)
  local ajouts, renvois, glyphes = controles.ajouts({
    journal = lire(chemin(ctx, JOURNAL)),
    rapport = lire(chemin(ctx, RAPPORT)),
    pieces = lire(chemin(ctx, "pieces-pages.tsv")),
    texte = texteDuPdf(ctx, ctx.env),
  })
  ecrire(chemin(ctx, RAPPORT), ajouts, "ab")
  local reussi, messages = controles.verdict(lire(chemin(ctx, RAPPORT)),
    lire(chemin(ctx, "titres.tsv")), renvois, glyphes)
  for _, message in ipairs(messages) do
    dire(message)
  end
  if reussi then
    dire(("grave : point fixe en %d passe(s), PDF %s"):format(passes, ctx.pdf))
  end
  return reussi and 0 or 1
end

-- Parse la sortie « list » d'amorce_sections.lua en liste de débuts.
local function lister_debuts (liste)
  local debuts = {}
  if type(liste) ~= "string" then
    return debuts
  end
  for ligne in (liste .. "\n"):gmatch("([^\n]*)\n") do
    local id, folio, len = ligne:match("^(.-)\t(.-)\t(.*)$")
    if id and id ~= "" then
      debuts[#debuts + 1] = { id = id, folio = folio, len = len }
    end
  end
  return debuts
end

-- Décision pure : relancer une amorce seulement si les débuts de section ont
-- changé et si l'amorce a duré moins de la moitié de la dernière passe
-- séquentielle.
local function amorce_encore_utile (debuts_avant, debuts_apres, duree_amorce, duree_passe)
  if not duree_passe or duree_passe <= 0 then
    return false
  end
  if not duree_amorce or duree_amorce >= duree_passe / 2 then
    return false
  end
  if #debuts_avant ~= #debuts_apres then
    return true
  end
  for i, a in ipairs(debuts_avant) do
    local b = debuts_apres[i]
    if not b or a.id ~= b.id or a.folio ~= b.folio or a.len ~= b.len then
      return true
    end
  end
  return false
end

local function preparer_sdir (document, sdir)
  assert(unix.makedirs(sdir))
  for nom in lfs.dir(document) do
    if nom ~= "." and nom ~= ".." and nom ~= ".tmp" then
      local src = document .. "/" .. nom
      local dst = sdir .. "/" .. nom
      if not lfs.symlinkattributes(dst) then
        unix.symlink(src, dst)
      end
    end
  end
  for _, inp in ipairs({ "livre.aux", "pieces-mesures.tsv", "retournements.tsv",
    "livre-rapport.tsv", "pages.tsv" }) do
    local cible = sdir .. "/" .. inp
    local mode = lfs.symlinkattributes(cible, "mode")
    if mode then
      os.remove(cible)
    end
    local contenu = lire(document .. "/" .. inp)
    if contenu then
      ecrire(cible, contenu)
    end
  end
  for _, out in ipairs({ "pieces-pages.tsv", "frises.tsv", "titres.tsv", "tournes.tsv",
    "dernier-recours.tsv", "livre-sile.log", "livre.pdf", "placement.aux",
    "placement-plan.tsv", "placement-rapport.tsv", "largeur.tsv", "section-suivante.tsv" }) do
    local cible = sdir .. "/" .. out
    if lfs.symlinkattributes(cible) then
      os.remove(cible)
    end
  end
end

-- Amorçage parallèle des sections (passe 1 séquentielle déjà faite). Rend true
-- si une amorce fusionnée a été produite, false pour repli séquentiel.
local function amorce_sections (ctx, passe, sections_paralleles, cache_chaud, avancementSections)
  if (sections_paralleles or 0) <= 1 then return false end
  if ctx.partie then return false end
  local aux = chemin(ctx, AUX)
  if not existe(aux) then return false end
  local script = "packages/scriptorium/amorce_sections.lua"
  if lfs.attributes(script, "mode") ~= "file" then return false end
  if not cache_chaud then return false end

  local nproc = nombre_processeurs()
  local nproc_max = sections_paralleles
  if nproc_max > 3 then nproc_max = 3 end
  local disponible = nproc - 1
  if nproc_max > disponible then nproc_max = disponible end
  if nproc_max < 2 then return false end

  local ok_liste, liste = false, ""
  local ok_call, res1, res2 = pcall(lancer_script_lua, script, { "list", aux })
  if ok_call then
    ok_liste, liste = res1, res2
  end
  if not ok_liste or type(liste) ~= "string" or liste == "" then return false end

  local sections = {}
  local n_sections = 0
  for ligne in (liste .. "\n"):gmatch("([^\n]*)\n") do
    local id, folio, len = ligne:match("^(.-)\t(.-)\t(.*)$")
    if id and id ~= "" then
      sections[#sections + 1] = {
        id = id,
        folio = tonumber(folio) or 1,
        len = tonumber(len) or 1,
      }
      if id ~= "__tete__" then
        n_sections = n_sections + 1
      end
    end
  end
  if n_sections < 2 then return false end

  local document = assert(unix.getcwd())
  local tmpbase = document .. "/.tmp/amorce-" .. unix.getpid()
  supprimer_recursif(tmpbase)
  assert(unix.makedirs(tmpbase))

  dire(("grave : amorçage parallèle (passe %d, %d sections, max %d processus)")
    :format(passe, n_sections, nproc_max))

  local ordonnees = {}
  for _, s in ipairs(sections) do ordonnees[#ordonnees + 1] = s end
  table.sort(ordonnees, function (a, b) return a.len > b.len end)

  local total_sections = #ordonnees
  local sections_faites = 0
  local function notifier_avancement ()
    if type(avancementSections) ~= "function" then
      return
    end
    pcall(avancementSections, sections_faites, total_sections)
  end
  notifier_avancement()

  local actifs = {}
  local en_echec = false

  local function recolter ()
    local restants = {}
    for _, p in ipairs(actifs) do
      local fini, statut = unix.wait(p.pid, unix.WNOHANG)
      if fini == nil then
        restants[#restants + 1] = p
      elseif fini == 0 then
        restants[#restants + 1] = p
      else
        processus.oublier(p.pid)
        local reussi = unix.WIFEXITED(statut) and unix.WEXITSTATUS(statut) == 0
        if not reussi then
          dire("grave : amorçage parallèle : section " .. p.id .. " en échec")
          local journal = lire(p.sdir .. "/livre-sile.log")
          if journal then
            local lignes = {}
            for l in journal:gmatch("[^\n]+") do lignes[#lignes + 1] = l end
            local debut = math.max(1, #lignes - 19)
            for i = debut, #lignes do
              io.stderr:write(lignes[i], "\n")
            end
          end
          en_echec = true
        end
        sections_faites = sections_faites + 1
        notifier_avancement()
      end
    end
    actifs = restants
  end

  local ok_lancement = pcall(function ()
    for _, sec in ipairs(ordonnees) do
      if en_echec or processus.interruption() then break end
      while #actifs >= nproc_max do
        unix.nanosleep(0, 100000000)
        recolter()
        if en_echec or processus.interruption() then break end
      end
      if en_echec or processus.interruption() then break end
      local sdir = tmpbase .. "/" .. sec.id
      preparer_sdir(document, sdir)
      local env = environnement(sdir, { "SCRIPTORIUM_SYNC", "SCRIPTORIUM_SECTION_CIBLE", "SCRIPTORIUM_SECTION_FOLIO" })
      local logfd = assert(unix.open(sdir .. "/livre-sile.log",
        unix.O_WRONLY | unix.O_CREAT | unix.O_TRUNC, 420))
      local pid = assert(unix.fork())
      if pid == 0 then
        unix.chdir(sdir)
        unix.dup(logfd, 1)
        unix.dup(logfd, 2)
        unix.close(logfd)
        local e = {}
        for _, v in ipairs(env) do e[#e + 1] = v end
        e[#e + 1] = "GABC_ASYNC=0"
        e[#e + 1] = "SCRIPTORIUM_PASSE=" .. tostring(passe)
        e[#e + 1] = "SCRIPTORIUM_SECTION_CIBLE=" .. sec.id
        e[#e + 1] = "SCRIPTORIUM_SECTION_FOLIO=" .. tostring(math.floor(sec.folio))
        local arguments = { SCRIPTORIUM_EXE, "sile", "-o", "/dev/null", ctx.sil }
        local _, err = unix.execve(SCRIPTORIUM_EXE, arguments, e)
        unix.write(2, "grave : execve sile : " .. tostring(err) .. "\n")
        unix.exit(127)
      end
      unix.close(logfd)
      processus.suivre(pid)
      actifs[#actifs + 1] = { pid = pid, id = sec.id, sdir = sdir }
    end
    while #actifs > 0 do
      unix.nanosleep(0, 100000000)
      recolter()
      if (en_echec or processus.interruption()) and #actifs > 0 then
        for _, p in ipairs(actifs) do unix.kill(p.pid, unix.SIGTERM) end
      end
    end
  end)

  if not ok_lancement then
    en_echec = true
    dire("grave : amorçage parallèle : erreur interne")
  end
  if #actifs > 0 then
    for _, p in ipairs(actifs) do unix.kill(p.pid, unix.SIGTERM) end
    for _, p in ipairs(actifs) do
      processus.oublier(p.pid)
      local fini, statut
      repeat fini, statut = unix.wait(p.pid) until fini or (statut and statut:errno() ~= unix.EINTR)
    end
    actifs = {}
  end

  local reussi = ok_lancement and not en_echec and not processus.interruption()
  if not reussi then
    supprimer_recursif(tmpbase)
    return false
  end

  local args_merge = { "merge", document }
  for _, sec in ipairs(sections) do
    args_merge[#args_merge + 1] = sec.id
    args_merge[#args_merge + 1] = tmpbase .. "/" .. sec.id
  end
  local ok_merge = lancer_script_lua(script, args_merge)
  supprimer_recursif(tmpbase)
  if not ok_merge then
    dire("grave : amorçage parallèle : fusion échouée, repli séquentiel")
    return false
  end
  return true
end

local function boucle (ctx, passesMax, sectionsParalleles, cache_chaud)
  local duree_passe = nil
  for i = 1, passesMax do
    local aux = chemin(ctx, AUX)
    local ret = chemin(ctx, RET)
    copier(aux, aux .. ".avant")
    copier(ret, ret .. ".avant")
    local t_passe = unix.clock_gettime()
    local reussie = passe(ctx, i, false)
    duree_passe = unix.clock_gettime() - t_passe
    local signal = processus.interruption()
    if signal then
      return 128 + signal
    end
    if not reussie then
      dire(("grave : SILE a échoué à la passe %d (%s)"):format(i, chemin(ctx, JOURNAL)))
      return 1
    end
    cache_chaud = true
    local trace = os.getenv("SCRIPTORIUM_TRACE")
    if trace and trace ~= "" then
      tracer(ctx, trace, i)
    end
    if identiques(aux)
      and (identiques(ret) or (not existe(ret .. ".avant") and not existe(ret))) then
      oublier(ctx)
      return controler(ctx, i)
    end

    -- Après la première passe séquentielle : amorces parallèles.
    if i == 1 and (sectionsParalleles or 0) > 1 and not ctx.partie then
      local amorce_n = 0
      while amorce_n < passesMax do
        amorce_n = amorce_n + 1
        for _, f in ipairs({ aux, chemin(ctx, "pieces-mesures.tsv"), ret, chemin(ctx, "pages.tsv") }) do
          copier(f, f .. ".amorce-avant")
        end
        local script = "packages/scriptorium/amorce_sections.lua"
        local debuts_avant = {}
        local ok_av, liste_av = pcall(lancer_script_lua, script, { "list", aux })
        if ok_av and liste_av then
          debuts_avant = lister_debuts(liste_av)
        end
        local t0 = unix.clock_gettime()
        local ok_appel, ok = pcall(amorce_sections, ctx, i, sectionsParalleles, cache_chaud, ctx.avancementSections)
        local duree_amorce = unix.clock_gettime() - t0
        if not ok_appel then
          ok = false
        end
        if processus.interruption() then
          for _, f in ipairs({ aux, chemin(ctx, "pieces-mesures.tsv"), ret, chemin(ctx, "pages.tsv") }) do
            os.remove(f .. ".amorce-avant")
          end
          return 128 + processus.interruption()
        end
        if ok then
          dire(("grave : amorce %d (%d s)"):format(amorce_n, math.floor(duree_amorce)))
          local trace2 = os.getenv("SCRIPTORIUM_TRACE")
          if trace2 and trace2 ~= "" then
            tracer(ctx, trace2, "amorce" .. amorce_n)
          end
          for _, f in ipairs({ aux, chemin(ctx, "pieces-mesures.tsv"), ret, chemin(ctx, "pages.tsv") }) do
            os.remove(f .. ".amorce-avant")
          end
          local debuts_apres = {}
          local ok_ap, liste_ap = pcall(lancer_script_lua, script, { "list", aux })
          if ok_ap and liste_ap then
            debuts_apres = lister_debuts(liste_ap)
          end
          if not amorce_encore_utile(debuts_avant, debuts_apres, duree_amorce, duree_passe) then
            break
          end
        else
          for _, f in ipairs({ aux, chemin(ctx, "pieces-mesures.tsv"), ret, chemin(ctx, "pages.tsv") }) do
            local bak = f .. ".amorce-avant"
            if existe(bak) then
              os.rename(bak, f)
            else
              os.remove(f)
            end
            os.remove(bak)
          end
          dire("grave : amorçage abandonné, repli séquentiel")
          break
        end
      end
    end
  end
  dire(("pas de point fixe après %d passes (livre.aux, retournements.tsv)"):format(passesMax))
  oublier(ctx)
  return 1
end

-- Nom d'une enveloppe temporaire libre à la racine.
local function nom_enveloppe ()
  local base = ".partie-" .. tostring(unix.getpid())
  local essai, rang = base .. ".sil", 1
  while lfs.attributes(essai, "mode") do
    rang = rang + 1
    essai = base .. "-" .. rang .. ".sil"
  end
  return essai
end

-- Grave options.sil (fichier existant), ou options.partie (fragment relatif à
-- la racine du document) et rend le code de sortie. options : sil, partie,
-- passesMax, async, progression(passe, pid) facultatif. Le processus se place
-- dans le dossier du document et intercepte les signaux : à appeler dans un
-- processus à lui ; SIGTERM l'arrête avec ses passes.
local function graver_run (options)
  local dossier, sil = options.sil:match("^(.*/)([^/]*)$")
  if dossier then
    assert(unix.chdir(dossier))
  else
    sil = options.sil
  end
  local racine = assert(unix.getcwd())
  local partie = options.partie
  if partie == "" then
    partie = nil
  end
  processus.intercepter()
  local ctx = {
    sil = sil,
    depart = sil,
    sortie = "",
    pdf = "livre.pdf",
    options_sile = {},
    progression = options.progression or function () end,
    avancementSections = options.avancementSections,
  }
  local enveloppe
  local ok, code = pcall(function ()
    if partie then
      if not inclusions.chemin_valide(racine, partie) then
        error("chemin de fragment invalide : " .. tostring(partie), 0)
      end
      local contenu_maitre = assert(lire(sil), "maître introuvable : " .. tostring(sil))
      local sous = inclusions.chemin_gravure(partie)
      local sortie = "gravures/" .. sous .. "/"
      assert(unix.makedirs("gravures/" .. sous))
      local nom = inclusions.nom_partie(partie)
      local pdf = sortie .. nom .. ".pdf"
      local preambule = inclusions.preamble(contenu_maitre)
      enveloppe = nom_enveloppe()
      ecrire(enveloppe, inclusions.enveloppe(preambule, partie, "gravures/" .. sous))
      ctx.sil = enveloppe
      ctx.depart = partie
      ctx.sortie = sortie
      ctx.pdf = pdf
      ctx.options_sile = { "-o", pdf }
      ctx.preambule = preambule
    end
    ctx.env = environnement(racine)
    local reprise = preparerEtat(ctx)
    local cache_chaud = reprise or not cacheVide()
    -- Préchauffage à cache froid seulement : une gravure reprise ou un cache
    -- rempli n'a rien de neuf à graver.
    if options.async and not cache_chaud then
      local reussie = prechauffer(ctx)
      if processus.interruption() then
        return 128 + processus.interruption()
      end
      if not reussie then
        return 1
      end
      cache_chaud = not cacheVide()
    end
    local sectionsParalleles = options.sectionsParalleles
    if sectionsParalleles == nil then
      sectionsParalleles = 3
    end
    return boucle(ctx, options.passesMax, sectionsParalleles, cache_chaud)
  end)
  if enveloppe then
    os.remove(enveloppe)
  end
  if not ok then
    error(code, 0)
  end
  return code
end

local graver = setmetatable({
  amorce_encore_utile = amorce_encore_utile,
  lister_debuts = lister_debuts,
}, {
  __call = function (_, options)
    return graver_run(options)
  end,
})
return graver
