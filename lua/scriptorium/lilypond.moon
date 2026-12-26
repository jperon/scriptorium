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

lfs = require("lfs")
scoretk = require("scoretk")
graveur = require("scriptorium.graveur")
processus = require("scriptorium.processus")

-- Variables posées par « grave », relatives au dossier du document (le dossier
-- courant) ; celles de l'utilisateur sont laissées.
imposees = {
  FONTCONFIG_FILE: "/fonts.conf",
  XDG_CONFIG_HOME: "/.config",
  XDG_DATA_HOME: "",
}

environnement = ->
  courant = lfs.currentdir()
  r, fontconfig = {}, nil
  for _, variable in ipairs(unix.environ())
    nom, valeur = variable\match("^([^=]+)=(.*)$")
    suffixe = imposees[nom]
    -- « grave » ne crée pas tout ce qu'il désigne (.config) : comparer aussi
    -- les noms, sans les résoudre.
    impose = suffixe and (valeur == courant .. suffixe or (unix.realpath(valeur) or false) == unix.realpath(courant .. suffixe))
    unless impose
      if nom == "FONTCONFIG_FILE"
        fontconfig = valeur
      else
        r[#r + 1] = variable
  r, fontconfig

xml = (texte) ->
  (texte\gsub("[&<>]", { ["&"]: "&amp;", ["<"]: "&lt;", [">"]: "&gt;" }))

-- Configuration fontconfig de LilyPond : celle de l'hôte plus le dossier des
-- polices du document. Une configuration, et non ly:font-config-add-directory,
-- que tout « set-global-staff-size » postérieur fait oublier. Rend le fichier
-- temporaire, ou rien s'il n'y a pas de dossier ou pas de configuration.
ajouter_polices = (origine, polices) ->
  dossier = unix.realpath(polices)
  hote = unix.realpath(origine or "/etc/fonts/fonts.conf")
  unless dossier and hote
    return nil
  nom = os.tmpname()
  f = assert(io.open(nom, "wb"))
  f\write('<?xml version="1.0"?>\n<fontconfig><include ignore_missing="yes">', xml(hote),
    "</include><dir>", xml(dossier), "</dir></fontconfig>\n")
  f\close()
  nom

-- L'arrêt en cours de document laisse un PDF sans fin : le retirer. Un PDF
-- entier (d'une gravure précédente) est laissé.
retirer_pdf_tronque = ->
  ok, nom = pcall(-> SILE.outputter\getOutputFilename())
  f = ok and io.open(nom, "rb")
  unless f
    return nil
  f\seek("end", -math.min(32, f\seek("end")))
  fin = f\read("a")
  f\close()
  unless fin\find("%%EOF", 1, true)
    os.remove(nom)
  nil

-- Mots d'une commande de sile-lilypond : mots nus et chaînes entre apostrophes
-- (« shellquote » écrit une apostrophe « '\'' »).
mots = (commande) ->
  r, i = {}, 1
  while true
    i = commande\find("%S", i)
    unless i
      return r
    mot = {}
    while i <= #commande and not commande\find("^%s", i)
      c = commande\sub(i, i)
      if c == "'"
        j = assert(commande\find("'", i + 1, true), commande)
        mot[#mot + 1], i = commande\sub(i + 1, j - 1), j + 1
      elseif c == "\\"
        mot[#mot + 1], i = commande\sub(i + 1, i + 1), i + 2
      else
        mot[#mot + 1], i = c, i + 1
    r[#r + 1] = table.concat(mot)

-- Écrit « contenu » ; rend vrai, ou rien et la raison.
ecrire = (nom, contenu) ->
  f, raison = io.open(nom, "wb")
  unless f
    return nil, raison
  f\write(contenu)
  f\close()

-- Lit un fichier en octets ; rend nil et la raison en cas d'échec.
lire = (nom) ->
  f, raison = io.open(nom, "rb")
  unless f
    return nil, raison
  donnees, erreur = f\read("a")
  f\close()
  donnees, erreur

-- Ce que ferait le programme scoretk des deux commandes du paquet :
--   'scoretk' --version
--   'scoretk' SOURCE --from FORMAT --to ly -o SORTIE
-- chacune suivie de « > JOURNAL 2>&1 ». Rend le code de sortie et le journal.
scoretk_lie = (m) ->
  if #m == 4 and m[2] == "--version"
    return 0, "scoretk " .. scoretk.version .. "\n"
  if not (#m == 11 and m[3] == "--from" and m[5] == "--to" and m[6] == "ly" and m[7] == "-o")
    return 2, "scriptorium.com : appel de scoretk que la bibliothèque liée ne reproduit pas : " .. table.concat(m, " ", 1, #m - 3) .. "\n"
  source, de, vers, sortie = m[2], m[4], m[6], m[8]
  f, raison = io.open(source, "rb")
  local octets
  if f
    octets, raison = f\read("a")
    f\close()
  unless octets
    return 1, "scoretk : lecture de " .. source .. " impossible : " .. tostring(raison) .. "\n"
  resultat, message, code = scoretk.convertir(octets, de, vers, source)
  unless resultat
    return code, "scoretk : " .. message .. "\n"
  ok, raison = ecrire(sortie, resultat)
  unless ok
    return 1, "scoretk : écriture de " .. sortie .. " impossible : " .. tostring(raison) .. "\n"
  0, ""

(polices) ->
  execute = os.execute
  averti_scoretk = false
  -- Les manifestes .files des gravures de scoretk ne doivent jamais être
  -- écrits : sile-lilypond les relirait à l'exécution suivante, même si
  -- LilyPond est revenu ou si scoretk a changé.
  manifestes_scoretk = {}
  io_open = io.open
  io.open = (nom, mode) ->
    if type(nom) == "string" and manifestes_scoretk[nom] and type(mode) == "string" and mode\find("[wa]")
      return {
        write: -> true
        close: -> true
        flush: -> true
      }
    io_open(nom, mode)

  servir_lilypond = (m, journal) ->
    -- « 'lilypond' --version » : absent, échec silencieux.
    if #m == 5 and m[2] == "--version"
      return nil, "exit", 1
    local prefixe, lyfile, dossiers
    dossiers = {}
    i = 2
    while i <= #m - 3
      mot = m[i]
      if mot == "-I"
        i = i + 1
        if m[i]
          dossiers[#dossiers + 1] = m[i]
      elseif mot\sub(1, 2) == "-I"
        dossiers[#dossiers + 1] = mot\sub(3)
      elseif mot == "-o"
        i = i + 1
        prefixe = m[i]
      elseif mot\sub(1, 2) == "-o"
        prefixe = mot\sub(3)
      elseif mot\sub(1, 1) != "-"
        lyfile = mot
      i = i + 1
    echouer = (message, code) ->
      ecrire(journal, "scoretk : " .. tostring(message) .. "\n" .. "installer LilyPond pour la graver.\n")
      nil, "exit", code or 1
    unless prefixe and lyfile
      return echouer("commande de gravure LilyPond non reconnue : " .. table.concat(m, " ", 1, #m - 3))
    octets, raison = lire(lyfile)
    unless octets
      return echouer("lecture de " .. lyfile .. " impossible : " .. tostring(raison))
    unless averti_scoretk
      averti_scoretk = true
      io.stderr\write("scriptorium.com : LilyPond introuvable, les partitions sont gravées par scoretk ",
        scoretk.version, ".\n")
    prep = graveur.preparer(octets, lyfile, dossiers)
    if #prep.options > 0
      io.stderr\write("scriptorium.com : options que scoretk ne suit pas (", lyfile, ") : ",
        table.concat(prep.options, ", "), "\n")
    manifeste = prefixe .. ".files"
    os.remove(manifeste)
    manifestes_scoretk[manifeste] = true
    resultat, omissions, code = graveur.graver(octets, lyfile, prep, prefixe)
    unless resultat
      return echouer(omissions, code)
    if omissions and omissions != ""
      io.stderr\write("scriptorium.com : éléments non gravés (", lyfile, ") : ", omissions, "\n")
    ecrire(journal, "")
    true, "exit", 0

  os.execute = (commande) ->
    appelant = debug.getinfo(2, "S")
    if not commande or not (appelant and appelant.source\find("packages/lilypond/init.lua", 1, true))
      return execute(commande)
    mot = commande\match("^('.-') ")
    programme = mot and mot\sub(2, -2)\gsub("'\\''", "'")
    if programme == "scoretk"
      m = mots(commande)
      -- Les trois derniers mots : « > », le journal et « 2>&1 ».
      assert(m[#m - 2] == ">" and m[#m] == "2>&1", commande)
      code, journal = scoretk_lie(m)
      assert(ecrire(m[#m - 1], journal))
      -- Les valeurs d'os.execute pour un programme sorti avec ce code.
      return (code == 0 or nil), "exit", code
    if programme == "lilypond" and not unix.commandv(programme)
      m = mots(commande)
      assert(m[#m - 2] == ">" and m[#m] == "2>&1", commande)
      return servir_lilypond(m, m[#m - 1])
    if programme and not unix.commandv(programme)
      os.remove(commande\match("> '([^']*)' 2>&1$") or "")
      io.stderr\write("\nscriptorium.com : programme « ", programme, " » introuvable dans le PATH.\n",
        "Ce document contient des partitions que ce programme doit ",
        programme\match("lilypond$") and "graver : installer LilyPond" or "convertir : l'installer",
        ".\n")
      retirer_pdf_tronque()
      os.exit(1)
    env, fontconfig = environnement()
    ajout = ajouter_polices(fontconfig, polices)
    if ajout or fontconfig
      env[#env + 1] = "FONTCONFIG_FILE=" .. (ajout or fontconfig)
    local r
    if unix.access("/bin/sh", unix.X_OK)
      r = table.pack(processus.shell(commande, env))
    else
      r = table.pack(execute(commande))
    if ajout
      os.remove(ajout)
    table.unpack(r, 1, r.n)
