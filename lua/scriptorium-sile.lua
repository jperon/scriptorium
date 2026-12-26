-- Point d'entrée de « scriptorium.com sile » : une passe SILE, comme le binaire
-- Rust de SILE 0.15.13 (src/lib.rs, fonction run).

local usage = [[
usage : scriptorium.com sile [options] document.sil
  -o, --output=FICHIER   PDF produit (défaut : nom du document en .pdf)
  -u, --use=MODULE       charge un module avant le document
  -d, --debug=DRAPEAU    drapeau de trace de SILE
  -q, --quiet            n'affiche pas la version
  -t, --traceback        trace complète en cas d'erreur
      --fonts=DOSSIER    polices (défaut : « fonts/ » à côté du document)
]]

local function echec (message)
  io.stderr:write("scriptorium.com sile : ", message, "\n", usage)
  os.exit(2)
end

local entrees, uses, debugs = {}, {}, {}
local sortie, polices, silencieux, trace
do
  local alias = { o = "output", u = "use", d = "debug", q = "quiet", t = "traceback", h = "help" }
  local avecValeur = { output = true, use = true, debug = true, fonts = true }
  local i = 1
  while arg[i] do
    local a = arg[i]
    local nom, valeur = a:match("^%-%-([%a%-]+)=(.*)$")
    if not nom then
      nom = a:match("^%-%-([%a%-]+)$")
    end
    if not nom then
      local lettre, suite = a:match("^%-(%a)(.*)$")
      if lettre then
        nom = alias[lettre] or lettre
        valeur = suite ~= "" and suite or nil
      end
    end
    if not nom then
      entrees[#entrees + 1] = a
    else
      if avecValeur[nom] and not valeur then
        i = i + 1
        valeur = arg[i] or echec("valeur manquante pour " .. a)
      end
      if nom == "output" then
        sortie = valeur
      elseif nom == "use" then
        uses[#uses + 1] = valeur
      elseif nom == "debug" then
        for d in valeur:gmatch("[^,]+") do
          debugs[#debugs + 1] = d
        end
      elseif nom == "fonts" then
        polices = valeur
      elseif nom == "quiet" then
        silencieux = true
      elseif nom == "traceback" then
        trace = true
      elseif nom == "help" then
        io.write(usage)
        os.exit(0)
      else
        echec("option inconnue : " .. a)
      end
    end
    i = i + 1
  end
end
if #entrees == 0 then
  echec("aucun document")
end

-- Redbean place son propre « re » dans package.loaded : SILE et LPeg
-- attendent celui de LPeg.
package.loaded.re, _G.re = nil, nil

require("scriptorium.lua54")
-- Le SHA-1 de sile-gabc est écrit pour le `bit` de LuaJIT : émulé, il coûte plus
-- de dix secondes par passe (empreinte du moteur, ~500 ko). Celui de redbean
-- rend la même chaîne hexadécimale minuscule.
do
  local sha1, hex = Sha1, EncodeHex
  package.preload.gabc_sha1 = function()
    return function(donnees) return hex(sha1(donnees)) end
  end
end

-- Le Lua vient de l'exécutable ; le dossier du document ne sert que pour ce
-- que l'exécutable n'a pas (profils, paquets propres au document).
local racine = "/zip/sile"
package.path = table.concat({
  racine .. "/?.lua",
  racine .. "/?/init.lua",
  racine .. "/lua-libraries/?.lua",
  racine .. "/lua-libraries/?/init.lua",
  "/zip/.lua/?.lua",
  "/zip/.lua/?/init.lua",
  "./?.lua",
  "./?/init.lua",
  "./sile/?.lua",
  "./sile/?/init.lua",
}, ";")
package.cpath = ""

_G.executablePath = SCRIPTORIUM_EXE
-- sile-gabc relance « arg[0] » pour ses ouvriers asynchrones.
arg[0] = SCRIPTORIUM_EXE
_G.extendSilePath = function (chemin)
  for _, motif in ipairs({ "/?.lua", "/?/init.lua", "/sile/?.lua", "/sile/?/init.lua" }) do
    package.path = package.path .. ";" .. chemin .. motif
  end
end
-- SILE l'appelle pour tout document désigné avec son dossier, les ouvriers
-- asynchrones de sile-gabc compris.
_G.extendSilePathRocks = function (dossier)
  if require("lfs").attributes(dossier, "mode") then
    error("luarocks n'est pas pris en charge : " .. dossier)
  end
end

-- Le bassin asynchrone de sile-gabc est écrit pour « sh » (rm -r, kill,
-- tâches de fond), que le shell réduit de l'exécutable ne couvre pas.
if os.getenv("GABC_ASYNC") == "1" and unix.access("/bin/sh", unix.X_OK) then
  os.execute = require("scriptorium.processus").shell
end

local fontes = require("scriptorium.fontes")
-- Un document de l'exécutable (ouvrier asynchrone) prend les polices du
-- dossier courant.
local dossier = entrees[1]:match("^(.*)/")
if not dossier or dossier:match("^/zip/") then
  dossier = require("lfs").currentdir()
end
fontes.dossier(polices or dossier .. "/fonts")
require("scriptorium.popen")
require("scriptorium.lilypond")(polices or dossier .. "/fonts")

local ok, message = xpcall(function ()
  require("core.sile")
  -- Le « rsvg-convert » qu'attend le rendu « auto » de sile-gabc peut manquer :
  -- le rendu direct est le défaut ; le document reste libre d'en choisir un.
  local declarer = SILE.settings.declare
  SILE.settings.declare = function (self, spec)
    if spec.parameter == "gabc.renderer" then
      spec.default = "direct"
    end
    return declarer(self, spec)
  end
  SILE.full_version = SILE.full_version .. " [scriptorium]"
  SILE.traceback = trace
  SILE.quiet = silencieux
  for _, d in ipairs(debugs) do
    SILE.debugFlags[d] = true
  end
  if sortie then
    SILE.outputFilename = sortie
  end
  for _, module in ipairs(uses) do
    table.insert(SILE.input.uses, SILE.parserBits.cliuse:match(module))
  end
  if not silencieux then
    io.stderr:write(SILE.full_version, "\n")
  end
  SILE.init()
  -- La police par défaut de SILE (Gentium Plus) n'est pas fournie : sans
  -- « \font », prendre une police réellement présente.
  local defaut = fontes.defaut(SILE.settings:get("font.family"))
  if defaut then
    SILE.settings:set("font.family", defaut, true)
  end
  if os.getenv("SCRIPTORIUM_SYNC") == "1" then
    local ok_sync, sync = pcall(require, "scriptorium.sync")
    if ok_sync and type(sync.activer) == "function" then
      pcall(sync.activer)
    end
  end
  SILE.input.filenames = entrees
  for _, spec in ipairs(SILE.input.uses) do
    SILE.use(spec.module, spec.options)
  end
  for _, fichier in ipairs(entrees) do
    SILE.processFile(fichier)
  end
  SILE.finish()
end, function (e)
  return debug.traceback(tostring(e), 2)
end)

if not ok then
  io.stderr:write("\n", message, "\n")
  os.exit(1)
end
os.exit(0)
