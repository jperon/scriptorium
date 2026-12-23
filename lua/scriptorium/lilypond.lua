-- Cale autour de packages.lilypond (sile-lilypond), pour ses seules commandes :
-- LilyPond et les convertisseurs sont des programmes externes facultatifs.
--   * programme absent du PATH : arrêt avec un message qui le nomme, sans quoi
--     le paquet peut (« showfailed ») produire un PDF privé de ses partitions ;
--   * environnement de l'hôte : « grave » impose à SILE la configuration de
--     polices du document, qui priverait LilyPond de ses polices de texte ;
--   * polices du document ajoutées à celles de LilyPond (option « pass-fonts »).

local lfs = require("lfs")
local processus = require("scriptorium.processus")

-- Variables posées par « grave », relatives au dossier du document (le dossier
-- courant) ; celles de l'utilisateur sont laissées.
local imposees = {
  FONTCONFIG_FILE = "/fonts.conf",
  XDG_CONFIG_HOME = "/.config",
  XDG_DATA_HOME = "",
}

local function environnement ()
  local courant = lfs.currentdir()
  local r, fontconfig = {}, nil
  for _, variable in ipairs(unix.environ()) do
    local nom, valeur = variable:match("^([^=]+)=(.*)$")
    local suffixe = imposees[nom]
    -- « grave » ne crée pas tout ce qu'il désigne (.config) : comparer aussi
    -- les noms, sans les résoudre.
    local impose = suffixe and (valeur == courant .. suffixe
      or (unix.realpath(valeur) or false) == unix.realpath(courant .. suffixe))
    if not impose then
      if nom == "FONTCONFIG_FILE" then
        fontconfig = valeur
      else
        r[#r + 1] = variable
      end
    end
  end
  return r, fontconfig
end

local function xml (texte)
  return (texte:gsub("[&<>]", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;" }))
end

-- Configuration fontconfig de LilyPond : celle de l'hôte plus le dossier des
-- polices du document. Une configuration, et non ly:font-config-add-directory,
-- que tout « set-global-staff-size » postérieur fait oublier. Rend le fichier
-- temporaire, ou rien s'il n'y a pas de dossier ou pas de configuration.
local function ajouter_polices (origine, polices)
  local dossier = unix.realpath(polices)
  local hote = unix.realpath(origine or "/etc/fonts/fonts.conf")
  if not (dossier and hote) then
    return nil
  end
  local nom = os.tmpname()
  local f = assert(io.open(nom, "wb"))
  f:write('<?xml version="1.0"?>\n<fontconfig><include ignore_missing="yes">', xml(hote),
    "</include><dir>", xml(dossier), "</dir></fontconfig>\n")
  f:close()
  return nom
end

-- L'arrêt en cours de document laisse un PDF sans fin : le retirer. Un PDF
-- entier (d'une gravure précédente) est laissé.
local function retirer_pdf_tronque ()
  local ok, nom = pcall(function () return SILE.outputter:getOutputFilename() end)
  local f = ok and io.open(nom, "rb")
  if not f then
    return
  end
  f:seek("end", -math.min(32, f:seek("end")))
  local fin = f:read("a")
  f:close()
  if not fin:find("%%EOF", 1, true) then
    os.remove(nom)
  end
end

return function (polices)
  local execute = os.execute

  os.execute = function (commande)
    local appelant = debug.getinfo(2, "S")
    if not commande or not (appelant and appelant.source:find("packages/lilypond/init.lua", 1, true)) then
      return execute(commande)
    end
    local mot = commande:match("^('.-') ")
    local programme = mot and mot:sub(2, -2):gsub("'\\''", "'")
    if programme and not unix.commandv(programme) then
      os.remove(commande:match("> '([^']*)' 2>&1$") or "")
      io.stderr:write("\nscriptorium.com : programme « ", programme, " » introuvable dans le PATH.\n",
        "Ce document contient des partitions que ce programme doit ",
        programme:match("lilypond$") and "graver : installer LilyPond" or "convertir : l'installer",
        ".\n")
      retirer_pdf_tronque()
      os.exit(1)
    end
    local env, fontconfig = environnement()
    local ajout = ajouter_polices(fontconfig, polices)
    if ajout or fontconfig then
      env[#env + 1] = "FONTCONFIG_FILE=" .. (ajout or fontconfig)
    end
    local r
    if unix.access("/bin/sh", unix.X_OK) then
      r = table.pack(processus.shell(commande, env))
    else
      r = table.pack(execute(commande))
    end
    if ajout then
      os.remove(ajout)
    end
    return table.unpack(r, 1, r.n)
  end
end
