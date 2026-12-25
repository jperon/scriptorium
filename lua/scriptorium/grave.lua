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
local function environnement (document)
  local ajouts = {
    HOME = document .. "/.home",
    XDG_DATA_HOME = document,
    XDG_CONFIG_HOME = document .. "/.config",
    XDG_CACHE_HOME = document .. "/.cache",
    TMPDIR = document .. "/.tmp",
    TZ = "UTC0",
  }
  if existe("fonts.conf") then
    ajouts.FONTCONFIG_FILE = document .. "/fonts.conf"
  end
  for _, dossier in ipairs({ ajouts.HOME, ajouts.XDG_CACHE_HOME, ajouts.TMPDIR }) do
    assert(unix.makedirs(dossier))
  end
  local r = {}
  for _, ligne in ipairs(unix.environ()) do
    local nom = ligne:match("^([^=]*)=")
    if not ajouts[nom] and nom ~= "GABC_ASYNC" and nom ~= "SCRIPTORIUM_PASSE" then
      r[#r + 1] = ligne
    end
  end
  for nom, v in pairs(ajouts) do
    r[#r + 1] = nom .. "=" .. v
  end
  return r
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

local function identiques (fichier)
  local avant = lire(fichier .. ".avant")
  return avant ~= nil and avant == lire(fichier)
end

local function oublier (ctx)
  os.remove(chemin(ctx, AUX) .. ".avant")
  os.remove(chemin(ctx, RET) .. ".avant")
end

local function tracer (ctx, dossier, numero)
  local cible = dossier .. "/p" .. numero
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

local function boucle (ctx, passesMax)
  for i = 1, passesMax do
    local aux = chemin(ctx, AUX)
    local ret = chemin(ctx, RET)
    copier(aux, aux .. ".avant")
    copier(ret, ret .. ".avant")
    local reussie = passe(ctx, i, false)
    local signal = processus.interruption()
    if signal then
      return 128 + signal
    end
    if not reussie then
      dire(("grave : SILE a échoué à la passe %d (%s)"):format(i, chemin(ctx, JOURNAL)))
      return 1
    end
    local trace = os.getenv("SCRIPTORIUM_TRACE")
    if trace and trace ~= "" then
      tracer(ctx, trace, i)
    end
    if identiques(aux)
      and (identiques(ret) or (not existe(ret .. ".avant") and not existe(ret))) then
      oublier(ctx)
      return controler(ctx, i)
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
return function (options)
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
    -- Préchauffage à cache froid seulement : une gravure reprise ou un cache
    -- rempli n'a rien de neuf à graver.
    if options.async and not reprise and cacheVide() then
      local reussie = prechauffer(ctx)
      if processus.interruption() then
        return 128 + processus.interruption()
      end
      if not reussie then
        return 1
      end
    end
    return boucle(ctx, options.passesMax)
  end)
  if enveloppe then
    os.remove(enveloppe)
  end
  if not ok then
    error(code, 0)
  end
  return code
end
