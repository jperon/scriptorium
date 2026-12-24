-- Cale autour de packages.lilypond (sile-lilypond), pour ses seules commandes :
-- LilyPond et les convertisseurs sont des programmes externes facultatifs,
-- sauf « scoretk », servi par la bibliothèque liée (module « scoretk »).
--   * « scoretk » (le défaut de l'option « converter ») : aucun programme n'est
--     lancé ; un « converter » nommé autrement (chemin, autre nom) reste
--     externe ;
--   * « lilypond » introuvable dans le PATH : la gravure est faite par scoretk
--     (lua/scriptorium/graveur.lua), comme repli ; ses PDF ne sont jamais mis en
--     cache, et les PDF de LilyPond déjà en cache restent réutilisés ;
--   * autre programme absent du PATH : arrêt avec un message qui le nomme,
--     sans quoi le paquet peut (« showfailed ») produire un PDF privé de ses
--     partitions ;
--   * environnement de l'hôte : « grave » impose à SILE la configuration de
--     polices du document, qui priverait LilyPond de ses polices de texte ;
--   * polices du document ajoutées à celles de LilyPond (option « pass-fonts »).

local lfs = require("lfs")
local scoretk = require("scoretk")
local graveur = require("scriptorium.graveur")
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

-- Mots d'une commande de sile-lilypond : mots nus et chaînes entre apostrophes
-- (« shellquote » écrit une apostrophe « '\'' »).
local function mots (commande)
  local r, i = {}, 1
  while true do
    i = commande:find("%S", i)
    if not i then
      return r
    end
    local mot = {}
    while i <= #commande and not commande:find("^%s", i) do
      local c = commande:sub(i, i)
      if c == "'" then
        local j = assert(commande:find("'", i + 1, true), commande)
        mot[#mot + 1], i = commande:sub(i + 1, j - 1), j + 1
      elseif c == "\\" then
        mot[#mot + 1], i = commande:sub(i + 1, i + 1), i + 2
      else
        mot[#mot + 1], i = c, i + 1
      end
    end
    r[#r + 1] = table.concat(mot)
  end
end

-- Écrit « contenu » ; rend vrai, ou rien et la raison.
local function ecrire (nom, contenu)
  local f, raison = io.open(nom, "wb")
  if not f then
    return nil, raison
  end
  f:write(contenu)
  return f:close()
end

-- Lit un fichier en octets ; rend nil et la raison en cas d'échec.
local function lire (nom)
  local f, raison = io.open(nom, "rb")
  if not f then
    return nil, raison
  end
  local donnees, erreur = f:read("a")
  f:close()
  return donnees, erreur
end

-- Ce que ferait le programme scoretk des deux commandes du paquet :
--   'scoretk' --version
--   'scoretk' SOURCE --from FORMAT --to ly -o SORTIE
-- chacune suivie de « > JOURNAL 2>&1 ». Rend le code de sortie et le journal.
local function scoretk_lie (m)
  if #m == 4 and m[2] == "--version" then
    return 0, "scoretk " .. scoretk.version .. "\n"
  end
  if not (#m == 11 and m[3] == "--from" and m[5] == "--to" and m[6] == "ly" and m[7] == "-o") then
    return 2, "scriptorium.com : appel de scoretk que la bibliothèque liée ne reproduit pas : "
      .. table.concat(m, " ", 1, #m - 3) .. "\n"
  end
  local source, de, vers, sortie = m[2], m[4], m[6], m[8]
  local f, raison = io.open(source, "rb")
  local octets
  if f then
    octets, raison = f:read("a")
    f:close()
  end
  if not octets then
    return 1, "scoretk : lecture de " .. source .. " impossible : " .. tostring(raison) .. "\n"
  end
  local resultat, message, code = scoretk.convertir(octets, de, vers, source)
  if not resultat then
    return code, "scoretk : " .. message .. "\n"
  end
  local ok
  ok, raison = ecrire(sortie, resultat)
  if not ok then
    return 1, "scoretk : écriture de " .. sortie .. " impossible : " .. tostring(raison) .. "\n"
  end
  return 0, ""
end

return function (polices)
  local execute = os.execute
  local averti_scoretk = false
  -- Les manifestes .files des gravures de scoretk ne doivent jamais être
  -- écrits : sile-lilypond les relirait à l'exécution suivante, même si
  -- LilyPond est revenu ou si scoretk a changé.
  local manifestes_scoretk = {}
  local io_open = io.open
  io.open = function (nom, mode)
    if type(nom) == "string" and manifestes_scoretk[nom]
      and type(mode) == "string" and mode:find("[wa]") then
      return {
        write = function () return true end,
        close = function () return true end,
        flush = function () return true end,
      }
    end
    return io_open(nom, mode)
  end

  local function servir_lilypond (m, journal)
    -- « 'lilypond' --version » : absent, échec silencieux.
    if #m == 5 and m[2] == "--version" then
      return nil, "exit", 1
    end
    local prefixe, lyfile, dossiers = nil, nil, {}
    local i = 2
    while i <= #m - 3 do
      local mot = m[i]
      if mot == "-I" then
        i = i + 1
        if m[i] then
          dossiers[#dossiers + 1] = m[i]
        end
      elseif mot:sub(1, 2) == "-I" then
        dossiers[#dossiers + 1] = mot:sub(3)
      elseif mot == "-o" then
        i = i + 1
        prefixe = m[i]
      elseif mot:sub(1, 2) == "-o" then
        prefixe = mot:sub(3)
      elseif mot:sub(1, 1) ~= "-" then
        lyfile = mot
      end
      i = i + 1
    end
    local function echouer (message, code)
      ecrire(journal, "scoretk : " .. tostring(message) .. "\n"
        .. "installer LilyPond pour la graver.\n")
      return nil, "exit", code or 1
    end
    if not (prefixe and lyfile) then
      return echouer("commande de gravure LilyPond non reconnue : " .. table.concat(m, " ", 1, #m - 3))
    end
    local octets, raison = lire(lyfile)
    if not octets then
      return echouer("lecture de " .. lyfile .. " impossible : " .. tostring(raison))
    end
    if not averti_scoretk then
      averti_scoretk = true
      io.stderr:write("scriptorium.com : LilyPond introuvable, les partitions sont gravées par scoretk ",
        scoretk.version, ".\n")
    end
    local prep = graveur.preparer(octets, lyfile, dossiers)
    if #prep.options > 0 then
      io.stderr:write("scriptorium.com : options que scoretk ne suit pas (", lyfile, ") : ",
        table.concat(prep.options, ", "), "\n")
    end
    local manifeste = prefixe .. ".files"
    os.remove(manifeste)
    manifestes_scoretk[manifeste] = true
    local resultat, omissions, code = graveur.graver(octets, lyfile, prep, prefixe)
    if not resultat then
      return echouer(omissions, code)
    end
    if omissions and omissions ~= "" then
      io.stderr:write("scriptorium.com : éléments non gravés (", lyfile, ") : ", omissions, "\n")
    end
    ecrire(journal, "")
    return true, "exit", 0
  end

  os.execute = function (commande)
    local appelant = debug.getinfo(2, "S")
    if not commande or not (appelant and appelant.source:find("packages/lilypond/init.lua", 1, true)) then
      return execute(commande)
    end
    local mot = commande:match("^('.-') ")
    local programme = mot and mot:sub(2, -2):gsub("'\\''", "'")
    if programme == "scoretk" then
      local m = mots(commande)
      -- Les trois derniers mots : « > », le journal et « 2>&1 ».
      assert(m[#m - 2] == ">" and m[#m] == "2>&1", commande)
      local code, journal = scoretk_lie(m)
      assert(ecrire(m[#m - 1], journal))
      -- Les valeurs d'os.execute pour un programme sorti avec ce code.
      return code == 0 or nil, "exit", code
    end
    if programme == "lilypond" and not unix.commandv(programme) then
      local m = mots(commande)
      assert(m[#m - 2] == ">" and m[#m] == "2>&1", commande)
      return servir_lilypond(m, m[#m - 1])
    end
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
