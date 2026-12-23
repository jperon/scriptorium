-- Boucle de passes d'un document scriptorium autonome, jusqu'au point fixe de
-- livre.aux (renvois, Index, table) et de retournements.tsv (tournes), puis
-- contrôles. Reprend le lanceur « grave » des documents, sans shell.

local controles = require("scriptorium.controles")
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

-- État des passes lié au contenu du document : s'il a changé, les fichiers de
-- passe présents sont ceux d'un autre contenu. L'empreinte n'a pas la forme de
-- celle du lanceur shell (cksum) : un état écrit par lui fait repartir de zéro.
-- Rend true si la gravure reprend celle du même document.
local function preparerEtat (sil)
  local somme = "sha256 " .. EncodeHex(Sha256(assert(lire(sil)))) .. " " .. sil .. "\n"
  local ancien = lire(ETAT)
  local reprise = ancien == somme and existe(AUX)
  if ancien ~= somme and (ancien or existe(AUX) or existe(RET)) then
    for _, f in ipairs({ AUX, "pieces-mesures.tsv", RET }) do
      os.remove(f)
    end
  end
  ecrire(ETAT, somme)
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

-- Vrai si le profil du document demande des frises et qu'aucune n'est encore
-- convertie dans le cache.
local function frisesAConvertir (sil)
  local profil = (lire(sil) or ""):match("forma=([^],%s]+)")
  local charge = profil and loadfile(profil, "t", {})
  local ok, reglages = pcall(charge or error)
  if not (ok and type(reglages) == "table" and reglages.frises) then
    return false
  end
  if lfs.attributes(CACHE, "mode") == "directory" then
    for entree in lfs.dir(CACHE) do
      if entree:match("^frise%-.*%.pdf$") then
        return false
      end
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
  for _, a in ipairs(options or {}) do
    arguments[#arguments + 1] = a
  end
  arguments[#arguments + 1] = ctx.sil
  local journal = assert(io.open(JOURNAL, "wb"))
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
    copier(f, f .. ".avant")
  end
  local reussie = passe(ctx, 1, true, { "-o", "/dev/null" })
  for _, f in ipairs(FICHIERS_PASSE) do
    os.remove(f)
    os.rename(f .. ".avant", f)
  end
  return reussie
end

local function identiques (chemin)
  local avant = lire(chemin .. ".avant")
  return avant ~= nil and avant == lire(chemin)
end

local function oublier ()
  os.remove(AUX .. ".avant")
  os.remove(RET .. ".avant")
end

local function tracer (dossier, numero)
  local cible = dossier .. "/p" .. numero
  if unix.makedirs(cible) then
    for _, f in ipairs({ AUX, RET }) do
      local donnees = lire(f)
      if donnees then
        ecrire(cible .. "/" .. f, donnees)
      end
    end
  end
end

-- « ?? » du PDF : sans pdftotext, pas de texte à examiner.
local function texteDuPdf (env)
  local pdftotext = unix.commandv("pdftotext")
  if not pdftotext then
    return ""
  end
  local morceaux = {}
  processus.executer(pdftotext, { pdftotext, "livre.pdf", "-" }, env, false, function (d)
    morceaux[#morceaux + 1] = d
  end)
  return table.concat(morceaux)
end

local function controler (ctx, passes)
  local ajouts, renvois, glyphes = controles.ajouts({
    journal = lire(JOURNAL),
    rapport = lire(RAPPORT),
    pieces = lire("pieces-pages.tsv"),
    texte = texteDuPdf(ctx.env),
  })
  ecrire(RAPPORT, ajouts, "ab")
  local reussi, messages = controles.verdict(lire(RAPPORT), lire("titres.tsv"), renvois, glyphes)
  for _, message in ipairs(messages) do
    dire(message)
  end
  if reussi then
    dire(("grave : point fixe en %d passe(s), PDF livre.pdf"):format(passes))
  end
  return reussi and 0 or 1
end

local function boucle (ctx, passesMax)
  for i = 1, passesMax do
    copier(AUX, AUX .. ".avant")
    copier(RET, RET .. ".avant")
    local reussie = passe(ctx, i, false)
    local signal = processus.interruption()
    if signal then
      return 128 + signal
    end
    if not reussie then
      dire(("grave : SILE a échoué à la passe %d (%s)"):format(i, JOURNAL))
      return 1
    end
    -- Le paquet n'émet qu'un avertissement et change la mise en page.
    if (lire(JOURNAL) or ""):find("frise non convertie", 1, true) then
      dire(("grave : frise non convertie à la passe %d (rsvg-convert et gs requis, %s)"):format(i, JOURNAL))
      return 1
    end
    local trace = os.getenv("SCRIPTORIUM_TRACE")
    if trace and trace ~= "" then
      tracer(trace, i)
    end
    if identiques(AUX) and (identiques(RET) or (not existe(RET .. ".avant") and not existe(RET))) then
      oublier()
      return controler(ctx, i)
    end
  end
  dire(("pas de point fixe après %d passes (livre.aux, retournements.tsv)"):format(passesMax))
  oublier()
  return 1
end

-- Grave options.sil (fichier existant) et rend le code de sortie. options :
-- sil, passesMax, async, progression(passe, pid) facultatif. Le processus se
-- place dans le dossier du document et intercepte les signaux : à appeler dans
-- un processus à lui ; SIGTERM l'arrête avec ses passes.
return function (options)
  local dossier, sil = options.sil:match("^(.*/)([^/]*)$")
  if dossier then
    assert(unix.chdir(dossier))
  else
    sil = options.sil
  end
  local ctx = {
    sil = sil,
    env = environnement(assert(unix.getcwd())),
    progression = options.progression or function () end,
  }
  processus.intercepter()
  local reprise = preparerEtat(sil)
  if not unix.commandv("rsvg-convert") and frisesAConvertir(sil) then
    dire("grave : rsvg-convert introuvable dans le PATH (requis par les frises du profil)")
    return 127
  end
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
end
