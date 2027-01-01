require("scriptorium.systeme").garder_detache()
-- Point d'entrée de « scriptorium.com sile » : une passe SILE, comme le binaire
-- Rust de SILE 0.15.13 (src/lib.rs, fonction run).

usage = [[
usage : scriptorium.com sile [options] document.sil
  -o, --output=FICHIER   PDF produit (défaut : nom du document en .pdf)
  -u, --use=MODULE       charge un module avant le document
  -d, --debug=DRAPEAU    drapeau de trace de SILE
  -q, --quiet            n'affiche pas la version
  -t, --traceback        trace complète en cas d'erreur
      --fonts=DOSSIER    polices (défaut : « fonts/ » à côté du document)
      --modele=CHEMIN    dossier du modèle de document externe
]]

echec = (message) ->
  io.stderr\write "scriptorium.com sile : ", message, "\n", usage
  os.exit 2

systeme = require "scriptorium.systeme"

entrees, uses, debugs = {}, {}, {}
local sortie, polices, silencieux, trace, modele
alias = { o: "output", u: "use", d: "debug", q: "quiet", t: "traceback", h: "help" }
avecValeur = { output: true, use: true, debug: true, fonts: true, modele: true }
i = 1
while arg[i]
  a = arg[i]
  nom, valeur = a\match "^%-%-([%a%-]+)=(.*)$"
  unless nom
    nom = a\match "^%-%-([%a%-]+)$"
  unless nom
    lettre, suite = a\match "^%-(%a)(.*)$"
    if lettre
      nom = alias[lettre] or lettre
      valeur = suite != "" and suite or nil
  unless nom
    entrees[#entrees + 1] = systeme.chemin(a)
  else
    if avecValeur[nom] and not valeur
      i += 1
      valeur = arg[i] or echec "valeur manquante pour " .. a
    if nom == "output"
      sortie = valeur
    elseif nom == "use"
      uses[#uses + 1] = valeur
    elseif nom == "debug"
      for d in valeur\gmatch "[^,]+"
        debugs[#debugs + 1] = d
    elseif nom == "fonts"
      polices = systeme.chemin(valeur)
    elseif nom == "modele"
      modele = systeme.chemin(valeur)
    elseif nom == "quiet"
      silencieux = true
    elseif nom == "traceback"
      trace = true
    elseif nom == "help"
      io.write usage
      os.exit 0
    else
      echec "option inconnue : " .. a
  i += 1

if #entrees == 0
  echec "aucun document"

-- Redbean place son propre « re » dans package.loaded : SILE et LPeg
-- attendent celui de LPeg.
package.loaded.re, _G.re = nil, nil

require "scriptorium.lua54"
-- Le SHA-1 de sile-gabc est écrit pour le `bit` de LuaJIT : émulé, il coûte plus
-- de dix secondes par passe (empreinte du moteur, ~500 ko). Celui de redbean
-- rend la même chaîne hexadécimale minuscule.
sha1, hex = Sha1, EncodeHex
package.preload.gabc_sha1 = ->
  (donnees) -> hex sha1 donnees

-- Le Lua vient de l'exécutable ; le dossier du document ne sert que pour ce
-- que l'exécutable n'a pas (profils, paquets propres au document).
racine = "/zip/sile"
package.path = table.concat {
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
}, ";"
package.cpath = ""

_G.executablePath = SCRIPTORIUM_EXE
-- sile-gabc relance « arg[0] » pour ses ouvriers asynchrones.
arg[0] = SCRIPTORIUM_EXE
_G.extendSilePath = (chemin) ->
  for _, motif in ipairs { "/?.lua", "/?/init.lua", "/sile/?.lua", "/sile/?/init.lua" }
    package.path = package.path .. ";" .. chemin .. motif

-- SILE l'appelle pour tout document désigné avec son dossier, les ouvriers
-- asynchrones de sile-gabc compris.
_G.extendSilePathRocks = (dossier) ->
  if require("lfs").attributes(dossier, "mode")
    error "luarocks n'est pas pris en charge : " .. dossier

-- Le bassin asynchrone de sile-gabc est écrit pour « sh » (rm -r, kill,
-- tâches de fond), que le shell réduit de l'exécutable ne couvre pas.
if os.getenv("GABC_ASYNC") == "1" and unix.access("/bin/sh", unix.X_OK)
  os.execute = require("scriptorium.processus").shell

fontes = require "scriptorium.fontes"
-- Un document de l'exécutable (ouvrier asynchrone) prend les polices du
-- dossier courant.
dossier = entrees[1]\match "^(.*)/"
if not dossier or dossier\match "^/zip/"
  dossier = require("lfs").currentdir!

if modele
  if modele == ""
    echec "--modele attend un chemin"
  etat = unix.stat modele
  unless etat
    echec "modèle absent : " .. modele
  unless unix.S_ISDIR etat\mode!
    echec "le modèle n'est pas un dossier : " .. modele
  unless unix.access modele, unix.R_OK
    echec "modèle illisible : " .. modele
  reel = unix.realpath modele
  unless reel
    echec "modèle illisible : " .. modele
  modele = (reel\gsub "(.)/+$", "%1")
  racine_donnees = (dossier\gsub "/*$", "") .. "/"
  ok, depot = pcall -> require("scriptorium.depot") racine_donnees, modele,
    { tolerer_donnees_absentes: true }
  unless ok
    echec tostring depot
  _G.SCRIPTORIUM_DEPOT = depot
  paquet = (depot.paquet_sile\gsub "/+$", "")
  motifs = {
    modele .. "/?.lua",
    modele .. "/?/init.lua",
    modele .. "/src/?.lua",
    modele .. "/src/?/init.lua",
    paquet .. "/?.lua",
    paquet .. "/?/init.lua",
    paquet .. "/lua-libraries/?.lua",
    paquet .. "/lua-libraries/?/init.lua",
  }
  ancien = package.path or ""
  package.path = table.concat(motifs, ";") .. (ancien != "" and ";" .. ancien or "")
  -- Le dossier du paquet du modèle est plat, comme /zip/sile/packages/
  -- scriptorium : résoudre « packages.scriptorium » et ses sous-modules
  -- depuis ce dossier (SILE charge le paquet sous ce nom).
  charger_paquet_modele = (nom) ->
    prefixe = (depot and depot.module_sile) or "packages.scriptorium"
    local relatif
    if nom == prefixe
      relatif = "init"
    elseif nom\sub(1, #prefixe + 1) == prefixe .. "."
      relatif = nom\sub(#prefixe + 2)\gsub("%.", "/")
    else
      return nil
    trouve = package.searchpath relatif, paquet .. "/?.lua;" .. paquet .. "/?/init.lua"
    unless trouve
      return "\n\tmodule du paquet du modèle introuvable : " .. nom .. " (cherché dans " .. paquet .. ")"
    morceau, erreur = loadfile trouve
    unless morceau
      return "\n\t" .. tostring erreur
    morceau, trouve
  table.insert package.searchers, 2, charger_paquet_modele

dossier_polices = polices
unless dossier_polices
  candidat = dossier .. "/fonts"
  if modele and not unix.stat(candidat)
    if unix.stat(modele .. "/polices")
      candidat = modele .. "/polices"
    elseif unix.stat(modele .. "/fonts")
      candidat = modele .. "/fonts"
  dossier_polices = candidat
fontes.dossier dossier_polices
require "scriptorium.popen"
require("scriptorium.lilypond") dossier_polices

principal = ->
  require "core.sile"
  -- Le « rsvg-convert » qu'attend le rendu « auto » de sile-gabc peut manquer :
  -- le rendu direct est le défaut ; le document reste libre d'en choisir un.
  declarer = SILE.settings.declare
  SILE.settings.declare = (self, spec) ->
    if spec.parameter == "gabc.renderer"
      spec.default = "direct"
    declarer self, spec
  SILE.full_version = SILE.full_version .. " [scriptorium]"
  SILE.traceback = trace
  SILE.quiet = silencieux
  for _, d in ipairs debugs
    SILE.debugFlags[d] = true
  if sortie
    SILE.outputFilename = sortie
  for _, module in ipairs uses
    table.insert SILE.input.uses, SILE.parserBits.cliuse\match module
  unless silencieux
    io.stderr\write SILE.full_version, "\n"
  SILE.init!
  -- La police par défaut de SILE (Gentium Plus) n'est pas fournie : sans
  -- « \font », prendre une police réellement présente.
  defaut = fontes.defaut SILE.settings\get "font.family"
  if defaut
    SILE.settings\set "font.family", defaut, true
  if os.getenv("SCRIPTORIUM_SYNC") == "1"
    ok_sync, sync = pcall require, "scriptorium.sync"
    if ok_sync and type(sync.activer) == "function"
      pcall sync.activer
  SILE.input.filenames = entrees
  for _, spec in ipairs SILE.input.uses
    SILE.use spec.module, spec.options
  for _, fichier in ipairs entrees
    SILE.processFile fichier
  SILE.finish!

ok, message = xpcall principal, (e) ->
  debug.traceback tostring(e), 2

unless ok
  io.stderr\write "\n", message, "\n"
  os.exit 1
os.exit 0
