-- Boucle de passes d'un document scriptorium autonome, jusqu'au point fixe de
-- livre.aux (renvois, Index, table) et de retournements.tsv (tournes), puis
-- contrôles. Reprend le lanceur « grave » des documents, sans shell.
--
-- Avec options.partie (chemin relatif d'un fragment), grave ce fragment seul :
-- une enveloppe temporaire est écrite à la racine du document avec le
-- préambule du maître et exitus vers gravures/<chemin>/ ; ses sorties, son
-- état et son PDF y restent, ceux du maître ne sont jamais touchés.

controles = require("scriptorium.controles")
inclusions = require("scriptorium.inclusions")
processus = require("scriptorium.processus")
coeurs = require("scriptorium.coeurs")
lfs = require("lfs")
systeme = require("scriptorium.systeme")

AUX, RET, JOURNAL = "livre.aux", "retournements.tsv", "livre-sile.log"
RAPPORT, ETAT, CACHE = "livre-rapport.tsv", "sil.etat", "tmp-gabc"
-- Fichiers qu'une passe réécrit et que le préchauffage ne doit pas laisser.
FICHIERS_PASSE = { AUX, "pieces-mesures.tsv", RET, "pages.tsv" }

dire = (message) ->
  io.stderr\write(message, "\n")

lire = (chemin) ->
  f = io.open(chemin, "rb")
  if not f
    return nil
  donnees = f\read("a")
  f\close()
  return donnees

lisible_non_vide = (chemin) ->
  d = lire(chemin)
  return d != nil and d != ""

-- retournements.tsv peut être absent quand il n'y a pas de tourne.
fichier_passe_ok = (nom, chemin_f) ->
  if nom == RET
    d = lire(chemin_f)
    if d == nil then return true
    return d != ""
  return lisible_non_vide(chemin_f)

ecrire = (chemin, donnees, mode) ->
  f = assert(io.open(chemin, mode or "wb"))
  assert(f\write(donnees))
  assert(f\close())

maintenant = coeurs.maintenant

existe = (chemin) ->
  return lfs.attributes(chemin, "mode") == "file"

-- Dépôt du modèle transmis au lanceur, ou dépôt exposé par la commande sile.
depot_de = (ctx) ->
  return ((ctx and ctx.depot) or _G.SCRIPTORIUM_DEPOT)

-- Dossier du paquet SILE du modèle, ou le paquet du document.
chemin_paquet = (ctx) ->
  depot = depot_de(ctx)
  if depot and type(depot.paquet_sile) == "string" and depot.paquet_sile != ""
    return (depot.paquet_sile\gsub("/+$", ""))
  nom = inclusions.nom_paquet_document((ctx and ctx.racine) or ".")
  if nom
    return "packages/" .. nom
  return "packages/scriptorium"

-- Nom du module Lua du paquet SILE (« packages.<nom> »).
module_paquet = (ctx) ->
  depot = depot_de(ctx)
  if depot and type(depot.module_sile) == "string" and depot.module_sile != ""
    return depot.module_sile
  nom = inclusions.nom_paquet_document((ctx and ctx.racine) or ".")
  if nom
    return "packages." .. nom
  return "packages.scriptorium"

-- Chemin d'une donnée du document : données fusionnées temporaires, puis
-- chemin relatif du document, puis repli dans le dossier du modèle.
chemin_donnee = (ctx, rel) ->
  depot = depot_de(ctx)
  if depot and type(depot.donnees_temp) == "string" and depot.donnees_temp != ""
    return (depot.donnees_temp\gsub("/+$", "")) .. "/" .. rel
  if lfs.attributes(rel, "mode") != nil
    return rel
  modele = (depot and depot.modele) or (ctx and ctx.modele)
  if type(modele) == "string" and modele != ""
    return (modele\gsub("/+$", "")) .. "/" .. rel
  return rel

-- Copie source sur cible ; sans source, la cible disparaît.
copier = (source, cible) ->
  donnees = lire(source)
  if donnees
    ecrire(cible, donnees)
  else
    os.remove(cible)

chemin = (ctx, nom) ->
  return ctx.sortie .. nom

sha256_texte = (texte) ->
  if type(texte) != "string" then texte = ""
  return EncodeHex(Sha256(texte))

revision_gabc = () ->
  ok, v = pcall(require, "scriptorium.versions")
  if ok and type(v) == "table" and type(v.sile_gabc_rev) == "string"
    return v.sile_gabc_rev
  return "inconnue"

empreinte_arbre = (dir, motif) ->
  if lfs.attributes(dir, "mode") != "directory" then return dir .. "=absent"
  noms = {}
  for nom in lfs.dir(dir)
    if nom != "." and nom != ".." and (not motif or nom\match(motif))
      noms[#noms + 1] = nom
  table.sort(noms)
  h = {}
  for _, nom in ipairs(noms)
    p = dir .. "/" .. nom
    a = lfs.symlinkattributes(p)
    if a and a.mode == "directory"
      h[#h + 1] = empreinte_arbre(p, motif)
    elseif a
      h[#h + 1] = p .. ":" .. tostring(a.size or 0) .. ":" .. tostring(a.modification or 0)
  return table.concat(h, ",")

empreinte_paquets_profils = (ctx) ->
  return empreinte_arbre(chemin_paquet(ctx), "%.lua$") .. "\n" .. empreinte_arbre(chemin_donnee(ctx, "profils"), "%.lua$") .. "\n" .. empreinte_arbre(chemin_donnee(ctx, "ressources"), nil)

empreinte_contenu = (ctx) ->
  return "sha256 " .. inclusions.empreinte(ctx.depart, lire, nil, ctx.preambule) .. " " .. ctx.depart .. "\n"

CACHE_OK = "sil.cache-ok"
POINTFIXE = "sil.pointfixe"

noter_pointfixe = (ctx) ->
  ecrire(chemin(ctx, POINTFIXE), empreinte_contenu(ctx))

lire_pointfixe = (ctx) ->
  return lire(chemin(ctx, POINTFIXE))

empreinte_cache = () ->
  return "sile-gabc " .. revision_gabc() .. "\n"

noter_cache_ok = (ctx) ->
  if ctx.partie then return
  ecrire((ctx.racine or ".") .. "/" .. CACHE_OK, empreinte_cache())

cache_chaud_marque = (ctx) ->
  base = (ctx and ctx.racine) or "."
  return lire(base .. "/" .. CACHE_OK) == empreinte_cache()

-- État des passes lié au contenu du document et de tous ses fragments
-- atteints : un contenu modifié garde les fichiers de passe comme point de
-- départ (mais pas comme reprise du même contenu). Le dernier point fixe
-- (sil.pointfixe) sert à reconnaître ce cas, même après arrêt puis relance.
-- Rend (reprise, depart_autre_contenu).
preparerEtat = (ctx) ->
  somme = empreinte_contenu(ctx)
  fichier_etat = chemin(ctx, ETAT)
  ancien = lire(fichier_etat)
  aux = chemin(ctx, AUX)
  ret = chemin(ctx, RET)
  mes = chemin(ctx, "pieces-mesures.tsv")
  pointfixe = lire_pointfixe(ctx)
  reprise = (pointfixe == somme) and existe(aux)
  depart_autre = false
  if not reprise and (ancien != nil or pointfixe != nil or existe(aux) or existe(ret) or existe(mes))
    ancien_depart = nil
    if ancien
      ancien_depart = ancien\match("^sha256 %S+ (.-)\n?$")
      -- État du lanceur shell (make livre) : lignes cksum, document en tête.
      ancien_depart or= ancien\match("^%d+ %d+ ([^\n]+)")
    depart_change = ancien_depart != nil and ancien_depart != ctx.depart
    etat_inconnu = ancien == nil or ancien_depart == nil
    fichiers = { [AUX]: aux, [RET]: ret, ["pieces-mesures.tsv"]: mes }
    fichiers_ok = true
    for nom, f in pairs(fichiers)
      if not fichier_passe_ok(nom, f)
        fichiers_ok = false
        break
    if depart_change or etat_inconnu or not fichiers_ok
      for _, f in ipairs({ aux, mes, ret })
        os.remove(f)
    else
      -- Contenu modifié, mêmes maître/fragment et fichiers lisibles.
      if pointfixe != nil
        depart_autre = (pointfixe != somme)
      else
        depart_autre = (ancien != somme)
  ecrire(fichier_etat, somme)
  return reprise, depart_autre

cacheVide = () ->
  if lfs.attributes(CACHE, "mode") != "directory"
    return true
  for entree in lfs.dir(CACHE)
    if entree != "." and entree != ".."
      return false
  return true

-- Environnement d'une passe : tout reste dans le dossier du document, l'heure
-- est universelle.
environnement = (racine, exclure_extra) ->
  ajouts = {
    HOME: racine .. "/.home",
    XDG_DATA_HOME: racine,
    XDG_CONFIG_HOME: racine .. "/.config",
    XDG_CACHE_HOME: racine .. "/.cache",
    TMPDIR: racine .. "/.tmp",
    TZ: "UTC0",
  }
  if existe(racine .. "/fonts.conf")
    ajouts.FONTCONFIG_FILE = racine .. "/fonts.conf"
  for _, dossier in ipairs({ ajouts.HOME, ajouts.XDG_CACHE_HOME, ajouts.TMPDIR })
    assert(unix.makedirs(dossier))
  exclure = { GABC_ASYNC: true, GRADUALE_PASSE: true,
    SCRIPTORIUM_VERROU_FD: true, SCRIPTORIUM_PLACE: true }
  for _, nom in ipairs(exclure_extra or {})
    exclure[nom] = true
  r = {}
  for _, ligne in ipairs(unix.environ())
    nom = ligne\match("^([^=]*)=")
    if not ajouts[nom] and not exclure[nom]
      r[#r + 1] = ligne
  for nom, v in pairs(ajouts)
    r[#r + 1] = nom .. "=" .. v
  return r

nombre_processeurs = () ->
  f = io.open("/proc/cpuinfo", "rb")
  if not f
    return 1
  n = 0
  for l in f\lines()
    if l\match("^processor%s*:")
      n = n + 1
  f\close()
  if n < 1 then n = 1
  return n

supprimer_recursif = (chemin) ->
  mode = lfs.symlinkattributes(chemin, "mode")
  if not mode
    return
  if mode == "directory"
    for nom in lfs.dir(chemin)
      if nom != "." and nom != ".."
        supprimer_recursif(chemin .. "/" .. nom)
    unix.rmdir(chemin)
  else
    os.remove(chemin)

ecrire_atomique = (chemin, donnees) ->
  tmp = chemin .. ".tmp-" .. tostring(unix.getpid())
  ecrire(tmp, donnees)
  assert(systeme.renommer(tmp, chemin))

dossier_reprise_sections = (ctx) ->
  return (ctx.racine or assert(unix.getcwd())) .. "/.tmp/amorce-sections"

empreinte_amorce_globale = (ctx) ->
  aux = lire(chemin(ctx, AUX)) or ""
  ret = lire(chemin(ctx, RET)) or ""
  mes = lire(chemin(ctx, "pieces-mesures.tsv")) or ""
  return table.concat({
    "contenu=" .. inclusions.empreinte(ctx.depart, lire, nil, ctx.preambule),
    "gabc=" .. revision_gabc(),
    "paquets=" .. empreinte_paquets_profils(ctx),
    "aux=" .. sha256_texte(aux),
    "ret=" .. sha256_texte(ret),
    "mes=" .. sha256_texte(mes),
  }, "\n") .. "\n"

empreinte_amorce_section = (globale, section) ->
  return globale .. "id=" .. tostring(section.id) .. "\nfolio=" .. tostring(section.folio) .. "\nlen=" .. tostring(section.len) .. "\n"

supprimer_reprise_sections = (ctx) ->
  supprimer_recursif(dossier_reprise_sections(ctx))

ecrire_manifeste_reprise = (ctx, globale) ->
  dir = dossier_reprise_sections(ctx)
  assert(unix.makedirs(dir))
  ecrire_atomique(dir .. "/manifeste", globale)

lire_manifeste_reprise = (ctx) ->
  return lire(dossier_reprise_sections(ctx) .. "/manifeste")

chemin_ok_section = (dir, id) ->
  return dir .. "/" .. id .. ".ok"

marquer_section_ok = (dir, section, globale) ->
  ecrire_atomique(chemin_ok_section(dir, section.id), empreinte_amorce_section(globale, section))

section_ok = (dir, section, globale) ->
  return lire(chemin_ok_section(dir, section.id)) == empreinte_amorce_section(globale, section)

-- Exécute amorce_sections.lua dans un fils (fork) : pas de shell ni d'outil
-- externe. Le script s'appuie sur arg et se termine par os.exit().
lancer_script_lua = (script, arguments) ->
  lecture, ecriture = assert(unix.pipe())
  pid = assert(unix.fork())
  if pid == 0
    unix.close(lecture)
    unix.dup(ecriture, 1)
    unix.close(ecriture)
    unix.sigprocmask(unix.SIG_SETMASK, unix.Sigset())
    for _, signal in ipairs({ unix.SIGINT, unix.SIGTERM, unix.SIGHUP, unix.SIGPIPE, unix.SIGCHLD })
      unix.sigaction(signal, unix.SIG_DFL)
    io.stdout\setvbuf("no")
    io.stderr\setvbuf("no")
    os.exit = (code) ->
      io.stdout\flush()
      io.stderr\flush()
      unix.exit(code or 0)
    a = { [0]: script }
    for i, v in ipairs(arguments)
      a[i] = v
    _G.arg = a
    ok, err = pcall(dofile, script)
    if not ok
      io.stderr\write("amorce_sections : " .. tostring(err) .. "\n")
      io.stderr\flush()
      unix.exit(1)
    io.stdout\flush()
    unix.exit(0)
  unix.close(ecriture)
  morceaux = {}
  while true
    donnees, erreur = unix.read(lecture)
    if donnees == "" or (not donnees and erreur\errno() != unix.EINTR)
      break
    if donnees
      morceaux[#morceaux + 1] = donnees
  unix.close(lecture)
  local fini, statut
  while true
    fini, statut = unix.wait(pid)
    break if fini or statut\errno() != unix.EINTR
  reussi = fini != nil and unix.WIFEXITED(statut) and unix.WEXITSTATUS(statut) == 0
  return reussi, table.concat(morceaux)

-- Une passe : un processus neuf, sa sortie dans le journal et à l'écran.
passe = (ctx, numero, asynchrone, options, cpus) ->
  env = { table.unpack(ctx.env) }
  env[#env + 1] = "GABC_ASYNC=" .. (asynchrone and "1" or "0")
  env[#env + 1] = "GRADUALE_PASSE=" .. numero
  arguments = { SCRIPTORIUM_EXE, "sile" }
  modele = ctx.modele or (ctx.depot and ctx.depot.modele)
  if modele
    arguments[#arguments + 1] = "--modele"
    arguments[#arguments + 1] = modele
  for _, a in ipairs(options or ctx.options_sile or {})
    arguments[#arguments + 1] = a
  arguments[#arguments + 1] = ctx.sil
  journal = assert(io.open(chemin(ctx, JOURNAL), "wb"))
  reussie = processus.executer(SCRIPTORIUM_EXE, arguments, env, true, (donnees) ->
    journal\write(donnees)
    processus.ecrire(1, donnees)
   (pid) ->
    ctx.progression(numero, pid)
   asynchrone, cpus)
  journal\close()
  return reussie

-- Passe de préchauffage du cache de gravure : ses fichiers sont jetés.
prechauffer = (ctx) ->
  for _, f in ipairs(FICHIERS_PASSE)
    cible = chemin(ctx, f)
    copier(cible, cible .. ".avant")
  reussie = passe(ctx, 1, true, { "-o", "/dev/null" })
  for _, f in ipairs(FICHIERS_PASSE)
    cible = chemin(ctx, f)
    os.remove(cible)
    systeme.renommer(cible .. ".avant", cible)
  return reussie

identiques = (fichier, suffixe) ->
  suffixe = suffixe or ".avant"
  avant = lire(fichier .. suffixe)
  return avant != nil and avant == lire(fichier)

oublier = (ctx) ->
  os.remove(chemin(ctx, AUX) .. ".avant")
  os.remove(chemin(ctx, RET) .. ".avant")

tracer = (ctx, dossier, etiquette) ->
  nom = tostring(etiquette)
  if type(etiquette) == "number"
    nom = "p" .. etiquette
  cible = dossier .. "/" .. nom
  if unix.makedirs(cible)
    for _, f in ipairs({ AUX, RET })
      donnees = lire(chemin(ctx, f))
      if donnees
        ecrire(cible .. "/" .. f, donnees)

-- « ?? » du PDF : sans pdftotext, pas de texte à examiner.
texteDuPdf = (ctx, env) ->
  pdftotext = unix.commandv("pdftotext")
  if not pdftotext
    return ""
  morceaux = {}
  processus.executer(pdftotext, { pdftotext, ctx.pdf, "-" }, env, false, (d) ->
    morceaux[#morceaux + 1] = d
  )
  return table.concat(morceaux)

local ecrire_empreintes_sections

controler = (ctx, passes) ->
  ajouts, renvois, glyphes = controles.ajouts({
    journal: lire(chemin(ctx, JOURNAL)),
    rapport: lire(chemin(ctx, RAPPORT)),
    pieces: lire(chemin(ctx, "pieces-pages.tsv")),
    texte: texteDuPdf(ctx, ctx.env),
  })
  ecrire(chemin(ctx, RAPPORT), ajouts, "ab")
  reussi, messages = controles.verdict(lire(chemin(ctx, RAPPORT)),
    lire(chemin(ctx, "titres.tsv")), renvois, glyphes)
  for _, message in ipairs(messages)
    dire(message)
  if reussi
    dire(("grave : point fixe en %d passe(s), PDF %s")\format(passes, ctx.pdf))
    noter_cache_ok(ctx)
    noter_pointfixe(ctx)
    if not ctx.partie then ecrire_empreintes_sections(ctx)
  return reussi and 0 or 1

-- Découpe la sortie « list » d'amorce_sections.lua.
lire_sections = (liste) ->
  sections = {}
  if type(liste) != "string"
    return sections
  for ligne in (liste .. "\n")\gmatch("([^\n]*)\n")
    id, folio, len = ligne\match("^(.-)\t(.-)\t(.*)$")
    if id and id != ""
      sections[#sections + 1] = { id: id, folio: tonumber(folio) or 1, len: tonumber(len) or 1 }
  return sections

-- Décision pure : relancer une amorce seulement si les débuts de section ont
-- changé et si l'amorce a duré moins de la moitié de la dernière passe
-- séquentielle.
amorce_encore_utile = (debuts_avant, debuts_apres, duree_amorce, duree_passe) ->
  if not duree_passe or duree_passe <= 0
    return false
  if not duree_amorce or duree_amorce >= duree_passe / 2
    return false
  if #debuts_avant != #debuts_apres
    return true
  for i, a in ipairs(debuts_avant)
    b = debuts_apres[i]
    if not b or a.id != b.id or a.folio != b.folio or a.len != b.len
      return true
  return false

preparer_sdir = (document, sdir) ->
  assert(unix.makedirs(sdir))
  for nom in lfs.dir(document)
    if nom != "." and nom != ".." and nom != ".tmp"
      src = document .. "/" .. nom
      dst = sdir .. "/" .. nom
      if not lfs.symlinkattributes(dst)
        systeme.relier(src, dst)
  for _, inp in ipairs({ "livre.aux", "pieces-mesures.tsv", "retournements.tsv",
    "livre-rapport.tsv", "pages.tsv" }) do
    cible = sdir .. "/" .. inp
    mode = lfs.symlinkattributes(cible, "mode")
    if mode
      os.remove(cible)
    contenu = lire(document .. "/" .. inp)
    if contenu
      ecrire(cible, contenu)
  for _, out in ipairs({ "pieces-pages.tsv", "frises.tsv", "titres.tsv", "tournes.tsv",
    "dernier-recours.tsv", "livre-sile.log", "livre.pdf", "placement.aux",
    "placement-plan.tsv", "placement-rapport.tsv", "largeur.tsv", "section-suivante.tsv" }) do
    cible = sdir .. "/" .. out
    if lfs.symlinkattributes(cible)
      os.remove(cible)

lister_sections = (ctx, aux) ->
  script = chemin_paquet(ctx) .. "/amorce_sections.lua"
  if lfs.attributes(script, "mode") != "file" then return nil
  ok_call, res1, res2 = pcall(lancer_script_lua, script, { "list", aux })
  if not ok_call or not res1 or type(res2) != "string" or res2 == ""
    return nil
  sections = lire_sections(res2)
  if #sections == 0 then return nil
  return sections

EMPREINTES_SECTIONS = "sil.empreintes"

empreinte_commune_sections = (ctx, ids) ->
  set = {}
  for _, id in ipairs(ids)
    set[id] = true
  lire_sans_sections = (chemin) ->
    idsec = chemin\match("^partes/(.+)%.sil$")
    if idsec and set[idsec]
      return ""
    return lire(chemin)
  maitre = inclusions.empreinte(ctx.depart, lire_sans_sections, nil, ctx.preambule)
  ok_versions, module_versions = pcall(require, "scriptorium.versions")
  versions = (ok_versions and type(module_versions) == "table") and module_versions or {}
  texte = table.concat({
    "v1",
    "maitre=" .. tostring(maitre),
    "paquets=" .. empreinte_paquets_profils(ctx),
    "programme=" .. tostring(versions.sile_gabc_rev or "") .. "|" .. tostring(versions.sile or ""),
    "sile_path=" .. (os.getenv("SILE_PATH") or ""),
    "luafont_path=" .. (os.getenv("LUAFONT_PATH") or ""),
  }, "\n")
  if EncodeHex and Sha256
    return "sha256 " .. EncodeHex(Sha256(texte))
  return texte

empreinte_une_section = (ctx, id) ->
  if id == "__tete__"
    return "__tete__"
  chemin_section = "partes/" .. id .. ".sil"
  if not existe(chemin_section)
    return "absent:" .. tostring(id)
  return inclusions.empreinte(chemin_section, lire, nil, ctx.preambule)

ecrire_empreintes_sections = (ctx) ->
  aux = chemin(ctx, AUX)
  sections = lister_sections(ctx, aux)
  if not sections then return
  ids = {}
  for _, s in ipairs(sections)
    if s.id != "__tete__" then ids[#ids + 1] = s.id
  commun = empreinte_commune_sections(ctx, ids)
  lignes = { "return {", "  version = 1,", "  common = " .. string.format("%q", commun) .. ",", "  sections = {" }
  for _, s in ipairs(sections)
    emp = empreinte_une_section(ctx, s.id)
    lignes[#lignes + 1] = "    { id = " .. string.format("%q", tostring(s.id)) .. ", empreinte = " .. string.format("%q", tostring(emp)) .. " },"
  lignes[#lignes + 1] = "  },"
  lignes[#lignes + 1] = "}"
  ecrire(chemin(ctx, EMPREINTES_SECTIONS), table.concat(lignes, "\n") .. "\n")

lire_empreintes_sections = (ctx) ->
  nom = chemin(ctx, EMPREINTES_SECTIONS)
  chunk = loadfile(nom)
  if not chunk then return nil
  ok, t = pcall(chunk)
  if not ok or type(t) != "table" then return nil
  if t.version != 1 then return nil
  if type(t.common) != "string" or type(t.sections) != "table" then return nil
  return t

amorce_sections_supporte_partiel = (ctx) ->
  script = chemin_paquet(ctx) .. "/amorce_sections.lua"
  f = io.open(script, "r")
  if not f then return false
  t = f\read("*a") or ""
  f\close()
  return t\find("merge%-partiel", 1, false) != nil

compter_sections = (sections) ->
  n = 0
  for _, s in ipairs(sections)
    if s.id != "__tete__" then n = n + 1
  return n

n_max_auto = (n_coeurs, n_sections) ->
  n = n_coeurs
  if n_sections < n then n = n_sections
  mem = coeurs.max_par_memoire("/proc/meminfo")
  if mem and mem < n then n = mem
  if n < 1 then n = 1
  return n

planifier = (sections, sections_paralleles) ->
  n_sections = compter_sections(sections)
  if n_sections < 2 then return nil

  auto = (sections_paralleles == "auto")
  n_fixe = nil
  if not auto
    n_fixe = tonumber(sections_paralleles) or 0
    if n_fixe <= 1 then return nil

  permis = coeurs.permis()
  topo = coeurs.topologie("/sys/devices/system/cpu", permis)

  if not topo
    n = auto and 3 or n_fixe
    if n > n_sections then n = n_sections
    nproc = nombre_processeurs()
    disponible = nproc - 1
    if n > disponible then n = disponible
    if n < 2 then return nil
    return { n: n, cpus: nil, vitesses: nil }

  nmax = n_max_auto(#topo, n_sections)
  if not auto and n_fixe < nmax then nmax = n_fixe
  longueurs = {}
  for _, s in ipairs(sections)
    longueurs[#longueurs + 1] = s.len
  t0 = maintenant()
  mesures = coeurs.profiler(topo, nmax)
  duree = maintenant() - t0

  local n
  vitesses_n = nil
  if auto
    n = nil
    if mesures
      n = coeurs.choisir(mesures, longueurs)
      if n and mesures[n] then vitesses_n = mesures[n]
    if not n then n = math.min(3, nmax)
  else
    n = n_fixe
    if n > nmax then n = nmax
    if mesures and mesures[n]
      vitesses_n = mesures[n]
    elseif mesures
      meilleur = nil
      for k, _ in pairs(mesures)
        if type(k) == "number" and k <= n and (not meilleur or k > meilleur)
          meilleur = k
      if meilleur then vitesses_n = mesures[meilleur]

  if n > n_sections then n = n_sections
  if n < 2 then return nil
  cpus = {}
  for i = 1, n
    cpus[i] = topo[i]
  return { n: n, cpus: cpus, vitesses: vitesses_n, profilage_s: duree }

-- Amorçage parallèle des sections. Rend "ok", "interrompu" ou false.
-- reprise : { globale: ..., deja: {[id]: true}, n_deja: N } pour reprendre.
-- a_calculer : sous-ensemble à calculer (fusion partielle) ; nil = toutes.
amorce_sections = (ctx, passe, plan, sections, avancementSections, reprise, a_calculer) ->
  calc = a_calculer or sections
  partiel = (a_calculer != nil)
  if not plan or plan.n < 1 then return false
  if not partiel and plan.n < 2 then return false
  if ctx.partie then return false
  aux = chemin(ctx, AUX)
  if not existe(aux) then return false
  script = chemin_paquet(ctx) .. "/amorce_sections.lua"
  if lfs.attributes(script, "mode") != "file" then return false

  n_sections = compter_sections(calc)
  if not partiel and n_sections < 2 then return false
  if #calc < 1 then return false

  document = ctx.racine or assert(unix.getcwd())
  tmpbase = dossier_reprise_sections(ctx)
  globale = (reprise and reprise.globale) or empreinte_amorce_globale(ctx)
  deja = {}
  if reprise and reprise.deja
    for k, v in pairs(reprise.deja)
      deja[k] = v

  if not reprise
    supprimer_recursif(tmpbase)
    assert(unix.makedirs(tmpbase))
    ecrire_manifeste_reprise(ctx, globale)
  else
    assert(unix.makedirs(tmpbase))

  vit = {}
  for i = 1, plan.n
    vit[i] = (plan.vitesses and plan.vitesses[i]) or 1
  total_sections = #calc
  sections_faites = 0
  -- Valider les sections déjà faites ; nettoyer les incomplètes.
  for _, sec in ipairs(calc)
    if deja[sec.id] and section_ok(tmpbase, sec, globale)
      sections_faites = sections_faites + 1
    else
      if deja[sec.id] then deja[sec.id] = nil
      supprimer_recursif(tmpbase .. "/" .. sec.id)
      os.remove(chemin_ok_section(tmpbase, sec.id))

  restantes = {}
  for _, sec in ipairs(calc)
    if not deja[sec.id]
      restantes[#restantes + 1] = sec

  if reprise
    dire(("grave : reprise du calcul parallèle, %d sections sur %d déjà faites")\format(sections_faites, total_sections))
  else
    dire(("grave : amorçage parallèle (passe %d, %d sections, %d processus)")\format(passe, n_sections, plan.n))

  files = coeurs.repartir(restantes, vit)
  notifier_avancement = () ->
    if type(avancementSections) != "function"
      return
    pcall(avancementSections, sections_faites, total_sections)
  notifier_avancement()

  actifs = {} -- {pid, id, sdir, place}
  prochain = {}
  for i = 1, plan.n
    prochain[i] = 1
  en_echec = false

  recolter = () ->
    restants = {}
    for _, p in ipairs(actifs)
      fini, statut = unix.wait(p.pid, unix.WNOHANG)
      if fini == nil
        restants[#restants + 1] = p
      elseif fini == 0
        restants[#restants + 1] = p
      else
        processus.oublier(p.pid)
        reussi = unix.WIFEXITED(statut) and unix.WEXITSTATUS(statut) == 0
        if reussi
          marquer_section_ok(tmpbase, p.sec, globale)
          sections_faites = sections_faites + 1
          notifier_avancement()
        else
          dire("grave : amorçage parallèle : section " .. p.id .. " en échec")
          journal = lire(p.sdir .. "/livre-sile.log")
          if journal
            lignes = {}
            for l in journal\gmatch("[^\n]+")
              lignes[#lignes + 1] = l
            debut = math.max(1, #lignes - 19)
            for i = debut, #lignes
              io.stderr\write(lignes[i], "\n")
          supprimer_recursif(p.sdir)
          os.remove(chemin_ok_section(tmpbase, p.id))
          en_echec = true
          sections_faites = sections_faites + 1
          notifier_avancement()
    actifs = restants

  voler = () ->
    meilleur, meilleur_reste = nil, -1
    for i = 1, plan.n
      file = files[i]
      reste = 0
      for j = prochain[i], #file
        reste = reste + ((type(file[j]) == "table" and file[j].len) or 1)
      if reste > meilleur_reste and prochain[i] <= #file
        meilleur_reste = reste
        meilleur = i
    if not meilleur then return nil
    file = files[meilleur]
    idx = #file
    if idx < prochain[meilleur] then return nil
    return table.remove(file, idx)

  lancer_place = (place) ->
    file = files[place]
    idx = prochain[place]
    local sec
    if file and idx <= #file
      sec = file[idx]
      prochain[place] = idx + 1
    else
      sec = voler()
    return false unless sec
    sdir = tmpbase .. "/" .. sec.id
    preparer_sdir(document, sdir)
    env = environnement(sdir, { "SCRIPTORIUM_SYNC", "GRADUALE_SECTION_CIBLE", "GRADUALE_SECTION_FOLIO" })
    logfd = assert(unix.open(sdir .. "/livre-sile.log",
      unix.O_WRONLY | unix.O_CREAT | unix.O_TRUNC, 420))
    pid = assert(unix.fork())
    if pid == 0
      pcall(() ->
        if plan.cpus and plan.cpus[place]
          coeurs.fixer(0, { plan.cpus[place] })
      )
      unix.chdir(sdir)
      unix.dup(logfd, 1)
      unix.dup(logfd, 2)
      unix.close(logfd)
      e = [v for v in *env]
      e[#e + 1] = "GABC_ASYNC=0"
      e[#e + 1] = "GRADUALE_PASSE=" .. tostring(passe)
      e[#e + 1] = "GRADUALE_SECTION_CIBLE=" .. sec.id
      e[#e + 1] = "GRADUALE_SECTION_FOLIO=" .. tostring(math.floor(sec.folio))
      arguments = { SCRIPTORIUM_EXE, "sile" }
      modele = ctx.modele or (ctx.depot and ctx.depot.modele)
      if modele
        arguments[#arguments + 1] = "--modele"
        arguments[#arguments + 1] = modele
      arguments[#arguments + 1] = "-o"
      arguments[#arguments + 1] = "/dev/null"
      arguments[#arguments + 1] = ctx.sil
      _, err = unix.execve(SCRIPTORIUM_EXE, arguments, e)
      unix.write(2, "grave : execve sile : " .. tostring(err) .. "\n")
      unix.exit(127)
    unix.close(logfd)
    processus.suivre(pid)
    actifs[#actifs + 1] = { :pid, id: sec.id, :sdir, :place, :sec }
    return true

  ok_lancement = true
  if #restantes > 0
    ok_lancement = pcall(() ->
      -- amorcer une tâche par place
      for place = 1, plan.n
        if en_echec or processus.interruption() then break
        lancer_place(place)
      while #actifs > 0
        unix.nanosleep(0, 100000000)
        recolter()
        if (en_echec or processus.interruption()) and #actifs > 0
          for _, p in ipairs(actifs)
            unix.kill(p.pid, unix.SIGTERM)
        if not en_echec and not processus.interruption()
          -- relancer sur les places libres
          occupe = {}
          for _, p in ipairs(actifs)
            occupe[p.place] = true
          for place = 1, plan.n
            if not occupe[place]
              lancer_place(place)
    )

  if not ok_lancement
    en_echec = true
    dire("grave : amorçage parallèle : erreur interne")
  if #actifs > 0
    for _, p in ipairs(actifs)
      unix.kill(p.pid, unix.SIGTERM)
    for _, p in ipairs(actifs)
      processus.oublier(p.pid)
      local fini, statut
      while true
        fini, statut = unix.wait(p.pid)
        break if fini or (statut and statut\errno() != unix.EINTR)
    -- sections interrompues : incomplètes, ne pas les laisser comme faites
    for _, p in ipairs(actifs)
      supprimer_recursif(p.sdir)
      os.remove(chemin_ok_section(tmpbase, p.id))
    actifs = {}

  if processus.interruption()
    return "interrompu"
  reussi = ok_lancement and not en_echec
  if not reussi
    -- garder les sections terminées pour une reprise, mais signaler l'échec
    return false

  cmd_merge = partiel and "merge-partiel" or "merge"
  args_merge = { cmd_merge, document }
  for _, sec in ipairs(calc)
    args_merge[#args_merge + 1] = sec.id
    args_merge[#args_merge + 1] = tmpbase .. "/" .. sec.id
  ok_merge, res1_merge, res2_merge = lancer_script_lua(script, args_merge)
  if not ok_merge and partiel
    -- ancien amorce_sections.lua sans mode partiel : signaler au code appelant
    dire("grave : amorce_sections.lua sans fusion partielle, repli séquentiel")
  supprimer_reprise_sections(ctx)
  if not ok_merge
    dire("grave : amorçage parallèle : fusion échouée, repli séquentiel")
    return false
  return "ok"

tenter_reprise_sections = (ctx, sectionsParalleles) ->
  dir = dossier_reprise_sections(ctx)
  manifeste = lire_manifeste_reprise(ctx)
  if not manifeste then return nil
  globale = empreinte_amorce_globale(ctx)
  if manifeste != globale
    supprimer_reprise_sections(ctx)
    return nil
  aux = chemin(ctx, AUX)
  if not existe(aux)
    supprimer_reprise_sections(ctx)
    return nil
  sections = lister_sections(ctx, aux)
  if not sections
    supprimer_reprise_sections(ctx)
    return nil
  plan = planifier(sections, sectionsParalleles)
  if not plan
    supprimer_reprise_sections(ctx)
    return nil
  deja = {}
  n_deja = 0
  for _, sec in ipairs(sections)
    if section_ok(dir, sec, globale)
      deja[sec.id] = true
      n_deja = n_deja + 1
  if n_deja == 0
    supprimer_reprise_sections(ctx)
    return nil
  msg = ("grave : %d processus")\format(plan.n)
  if plan.cpus
    noms = {}
    for k = 1, plan.n
      noms[#noms + 1] = tostring(plan.cpus[k])
    msg = msg .. " sur les cœurs " .. table.concat(noms, ", ")
  if plan.profilage_s
    msg = msg .. (" (profilage %.1f s)")\format(plan.profilage_s)
  dire(msg)
  ok_appel, res = pcall(amorce_sections, ctx, 1, plan, sections, ctx.avancementSections,
    { globale: globale, deja: deja, n_deja: n_deja })
  if not ok_appel
    return nil
  return res

-- Décision pure (C) : rend la liste des ids de sections réelles modifiées,
-- ou nil si le chemin A (recalcul complet) s'impose.
sections_modifiees = (etat, ids_ordre, commun, empreintes) ->
  if type(etat) != "table" then return nil
  if commun != etat.common then return nil
  ancien = {}
  for _, s in ipairs(etat.sections or {})
    ancien[#ancien + 1] = tostring(s.id)
  if #ancien != #ids_ordre then return nil
  for i, id in ipairs(ancien)
    if ids_ordre[i] != id then return nil
  ancien_emp = {}
  for _, s in ipairs(etat.sections or {})
    ancien_emp[tostring(s.id)] = s.empreinte
  touchees = {}
  n_reelles = 0
  for _, id in ipairs(ids_ordre)
    if id != "__tete__"
      n_reelles = n_reelles + 1
      if empreintes[id] != ancien_emp[id] then touchees[#touchees + 1] = id
  if #touchees == 0 or #touchees >= n_reelles then return nil
  return touchees, n_reelles

-- Reprise C : ne recalculer que les sections modifiées depuis le dernier
-- point fixe. Rend "ok", "interrompu" ou nil (repli chemin A).
tenter_reprise_sections_modifiees = (ctx, sectionsParalleles) ->
  if not lire_pointfixe(ctx) then return nil
  aux = chemin(ctx, AUX)
  if not existe(aux) then return nil
  etat = lire_empreintes_sections(ctx)
  if not etat then return nil
  sections = lister_sections(ctx, aux)
  if not sections then return nil

  ids = {}
  for _, s in ipairs(sections)
    ids[#ids + 1] = tostring(s.id)
  ids_reels = {}
  for _, s in ipairs(sections)
    if s.id != "__tete__" then ids_reels[#ids_reels + 1] = s.id
  commun = empreinte_commune_sections(ctx, ids_reels)
  empreintes = {}
  for _, s in ipairs(sections)
    if s.id != "__tete__" then empreintes[tostring(s.id)] = empreinte_une_section(ctx, s.id)
  ids_touchees, n_reelles = sections_modifiees(etat, ids, commun, empreintes)
  if not ids_touchees then return nil

  parallele_demande = sectionsParalleles == "auto" or ((tonumber(sectionsParalleles) or 0) > 1)
  if not parallele_demande then return nil
  if not amorce_sections_supporte_partiel(ctx) then return nil

  plan = planifier(sections, sectionsParalleles)
  if not plan
    if #ids_touchees <= 2
      plan = { n: 1, cpus: nil, vitesses: nil }
    else
      return nil

  a_calculer = {}
  tete = nil
  for _, s in ipairs(sections)
    if s.id == "__tete__"
      tete = s
      break
  if tete then a_calculer[#a_calculer + 1] = tete
  set_touchees = {}
  for _, id in ipairs(ids_touchees)
    set_touchees[id] = true
  for _, s in ipairs(sections)
    if s.id != "__tete__" and set_touchees[tostring(s.id)] then a_calculer[#a_calculer + 1] = s

  dire(("grave : %d sections modifiées sur %d : %s")\format(#ids_touchees, n_reelles, table.concat(ids_touchees, ", ")))
  msg = ("grave : %d processus")\format(plan.n)
  if plan.cpus
    noms = {}
    for k = 1, plan.n
      noms[#noms + 1] = tostring(plan.cpus[k])
    msg = msg .. " sur les cœurs " .. table.concat(noms, ", ")
  if plan.profilage_s
    msg = msg .. (" (profilage %.1f s)")\format(plan.profilage_s)
  dire(msg)

  ok_appel, res = pcall(amorce_sections, ctx, 1, plan, sections, ctx.avancementSections, nil, a_calculer)
  if not ok_appel then return nil
  return res

boucle = (ctx, passesMax, sectionsParalleles, cache_chaud) ->
  duree_passe = nil
  cpus_chaud = nil
  sauter_premiere_passe = false
  cpus_passe = () ->
    return nil unless cache_chaud
    if cpus_chaud == nil
      ok, r = pcall(coeurs.coeur_rapide, "/sys/devices/system/cpu")
      cpus_chaud = (ok and r) or false
    return nil if cpus_chaud == false
    cpus_chaud

  if not ctx.partie
    parallele_demande = sectionsParalleles == "auto" or ((tonumber(sectionsParalleles) or 0) > 1)
    if parallele_demande
      rr = tenter_reprise_sections(ctx, sectionsParalleles)
      if rr == "interrompu" then return 128 + (processus.interruption() or 15)
      if rr == "ok"
        sauter_premiere_passe = true
        cache_chaud = not cacheVide()
      else
        rc = tenter_reprise_sections_modifiees(ctx, sectionsParalleles)
        if rc == "interrompu" then return 128 + (processus.interruption() or 15)
        if rc == "ok"
          sauter_premiere_passe = true
          cache_chaud = not cacheVide()

  debut_passe = 1
  if sauter_premiere_passe then debut_passe = 2
  for i = debut_passe, passesMax
    aux = chemin(ctx, AUX)
    ret = chemin(ctx, RET)
    copier(aux, aux .. ".avant")
    copier(ret, ret .. ".avant")
    t_passe = maintenant()
    reussie = passe(ctx, i, false, nil, cpus_passe())
    duree_passe = maintenant() - t_passe
    signal = processus.interruption()
    if signal or not reussie
      -- ne pas laisser un fichier de passe tronqué
      for _, nom in ipairs({ AUX, RET })
        f = chemin(ctx, nom)
        bak = f .. ".avant"
        if existe(bak)
          os.remove(f)
          systeme.renommer(bak, f)
      if signal
        return 128 + signal
      dire(("grave : SILE a échoué à la passe %d (%s)")\format(i, chemin(ctx, JOURNAL)))
      ctx.echec_gravure = true
      return 1
    cache_chaud = true
    noter_cache_ok(ctx)
    trace = os.getenv("SCRIPTORIUM_TRACE")
    if trace and trace != ""
      tracer(ctx, trace, i)
    if identiques(aux) and (identiques(ret) or (not existe(ret .. ".avant") and not existe(ret))) then
      oublier(ctx)
      return controler(ctx, i)

    -- Après la première passe séquentielle : amorces parallèles.
    parallele_demande = sectionsParalleles == "auto" or ((tonumber(sectionsParalleles) or 0) > 1)
    if i == 1 and parallele_demande and not ctx.partie and cache_chaud
      sections = lister_sections(ctx, aux)
      plan = nil
      if sections
        plan = planifier(sections, sectionsParalleles)
      if plan
        msg = ("grave : %d processus")\format(plan.n)
        if plan.cpus
          noms = {}
          for k = 1, plan.n
            noms[#noms + 1] = tostring(plan.cpus[k])
          msg = msg .. " sur les cœurs " .. table.concat(noms, ", ")
        if plan.profilage_s
          msg = msg .. (" (profilage %.1f s)")\format(plan.profilage_s)
        dire(msg)
        amorce_n = 0
        while amorce_n < passesMax
          amorce_n = amorce_n + 1
          for _, f in ipairs({ aux, chemin(ctx, "pieces-mesures.tsv"), ret, chemin(ctx, "pages.tsv") })
            copier(f, f .. ".amorce-avant")
          script = chemin_paquet(ctx) .. "/amorce_sections.lua"
          debuts_avant = {}
          ok_av, liste_av = pcall(lancer_script_lua, script, { "list", aux })
          if ok_av and liste_av
            debuts_avant = lire_sections(liste_av)
          t0 = maintenant()
          ok_appel, res_amorce = pcall(amorce_sections, ctx, i, plan, sections, ctx.avancementSections)
          duree_amorce = maintenant() - t0
          if not ok_appel
            res_amorce = false
          if res_amorce == "interrompu" or processus.interruption()
            for _, f in ipairs({ aux, chemin(ctx, "pieces-mesures.tsv"), ret, chemin(ctx, "pages.tsv") })
              os.remove(f .. ".amorce-avant")
            return 128 + (processus.interruption() or 15)
          if res_amorce == "ok"
            dire(("grave : amorce %d (%d s)")\format(amorce_n, math.floor(duree_amorce)))
            trace2 = os.getenv("SCRIPTORIUM_TRACE")
            if trace2 and trace2 != ""
              tracer(ctx, trace2, "amorce" .. amorce_n)
            for _, f in ipairs({ aux, chemin(ctx, "pieces-mesures.tsv"), ret, chemin(ctx, "pages.tsv") })
              os.remove(f .. ".amorce-avant")
            debuts_apres = {}
            ok_ap, liste_ap = pcall(lancer_script_lua, script, { "list", aux })
            if ok_ap and liste_ap
              debuts_apres = lire_sections(liste_ap)
            -- relister pour tenir compte des sections (longueurs stables, ids stables)
            if not amorce_encore_utile(debuts_avant, debuts_apres, duree_amorce, duree_passe)
              break
            -- mise à jour des sections pour la répartition suivante
            sections2 = lister_sections(ctx, aux)
            if sections2 then sections = sections2
          else
            for _, f in ipairs({ aux, chemin(ctx, "pieces-mesures.tsv"), ret, chemin(ctx, "pages.tsv") })
              bak = f .. ".amorce-avant"
              if existe(bak)
                systeme.renommer(bak, f)
              else
                os.remove(f)
              os.remove(bak)
            dire("grave : amorçage abandonné, repli séquentiel")
            break
  dire(("pas de point fixe après %d passes (livre.aux, retournements.tsv)")\format(passesMax))
  oublier(ctx)
  ctx.echec_gravure = true
  return 1

-- Nom d'une enveloppe temporaire libre à la racine.
nom_enveloppe = () ->
  base = ".partie-" .. tostring(unix.getpid())
  essai, rang = base .. ".sil", 1
  while lfs.attributes(essai, "mode")
    rang = rang + 1
    essai = base .. "-" .. rang .. ".sil"
  return essai

-- Grave options.sil (fichier existant), ou options.partie (fragment relatif à
-- la racine du document) et rend le code de sortie. options : sil, partie,
-- passesMax, async, progression(passe, pid) facultatif. Le processus se place
-- dans le dossier du document et intercepte les signaux : à appeler dans un
-- processus à lui ; SIGTERM l'arrête avec ses passes.
graver_run = (options) ->
  dossier, sil = options.sil\match("^(.*/)([^/]*)$")
  if dossier
    assert(unix.chdir(dossier))
  else
    sil = options.sil
  racine = assert(unix.getcwd())
  partie = options.partie
  if partie == ""
    partie = nil
  processus.intercepter()
  ctx = {
    sil: sil,
    depart: sil,
    sortie: "",
    pdf: "livre.pdf",
    options_sile: {},
    depot: options.depot,
    modele: options.modele,
    progression: options.progression or ->,
    avancementSections: options.avancementSections,
  }
  local enveloppe
  ok, code = pcall(() ->
    if partie
      if not inclusions.chemin_valide(racine, partie)
        error("chemin de fragment invalide : " .. tostring(partie), 0)
      contenu_maitre = assert(lire(sil), "maître introuvable : " .. tostring(sil))
      sous = inclusions.chemin_gravure(partie)
      sortie = "gravures/" .. sous .. "/"
      assert(unix.makedirs("gravures/" .. sous))
      nom = inclusions.nom_partie(partie)
      pdf = sortie .. nom .. ".pdf"
      preambule = inclusions.preamble(contenu_maitre)
      enveloppe = nom_enveloppe()
      ctx.racine = racine
      ecrire(enveloppe, inclusions.enveloppe(preambule, partie, "gravures/" .. sous,
        nil, module_paquet(ctx)))
      ctx.sil = enveloppe
      ctx.depart = partie
      ctx.sortie = sortie
      ctx.pdf = pdf
      ctx.options_sile = { "-o", pdf }
      ctx.preambule = preambule
    ctx.env = environnement(racine)
    ctx.racine = racine
    ctx.echec_gravure = false
    lancer = () ->
      ctx.echec_gravure = false
      _, depart_autre = preparerEtat(ctx)
      ctx.depart_autre_contenu = depart_autre
      -- Cache tenu pour chaud seulement si la dernière gravure réussie portait
      -- le même contenu et la même version du programme (voir docs/technique.md).
      cache_chaud = cache_chaud_marque(ctx) and not cacheVide()
      if options.async and not cache_chaud
        reussie = prechauffer(ctx)
        if processus.interruption()
          return 128 + processus.interruption()
        if not reussie
          return 1
        noter_cache_ok(ctx)
        cache_chaud = not cacheVide()
      sectionsParalleles = options.sectionsParalleles
      if sectionsParalleles == nil
        sectionsParalleles = "auto"
      return boucle(ctx, options.passesMax, sectionsParalleles, cache_chaud)
    r = lancer()
    if r == 1 and ctx.depart_autre_contenu and ctx.echec_gravure
      dire("grave : échec après reprise d'un contenu différent, nouvelle tentative à froid")
      sauvegardes = {}
      for _, f in ipairs({ chemin(ctx, AUX), chemin(ctx, "pieces-mesures.tsv"), chemin(ctx, RET), chemin(ctx, "pages.tsv") })
        bak = f .. ".sauvegarde"
        os.remove(bak)
        if existe(f)
          systeme.renommer(f, bak)
          sauvegardes[#sauvegardes + 1] = f
        os.remove(f .. ".avant")
      if not ctx.partie then supprimer_reprise_sections(ctx)
      r = lancer()
      if r == 0
        for _, f in ipairs(sauvegardes)
          os.remove(f .. ".sauvegarde")
      else
        for _, f in ipairs(sauvegardes)
          os.remove(f)
          bak = f .. ".sauvegarde"
          if existe(bak) then systeme.renommer(bak, f)
    return r
  )
  if enveloppe
    os.remove(enveloppe)
  if not ok
    error(code, 0)
  return code

graver = setmetatable({
  amorce_encore_utile: amorce_encore_utile,
  amorce_sections: amorce_sections,
  lire_sections: lire_sections,
  preparerEtat: preparerEtat,
  empreinte_amorce_globale: empreinte_amorce_globale,
  supprimer_reprise_sections: supprimer_reprise_sections,
  ecrire_manifeste_reprise: ecrire_manifeste_reprise,
  lire_manifeste_reprise: lire_manifeste_reprise,
  section_ok: section_ok,
  marquer_section_ok: marquer_section_ok,
  sections_modifiees: sections_modifiees,
  depot_de: depot_de,
  chemin_paquet: chemin_paquet,
  module_paquet: module_paquet,
  chemin_donnee: chemin_donnee,
  empreinte_paquets_profils: empreinte_paquets_profils,
  lister_sections: lister_sections,
  amorce_sections_supporte_partiel: amorce_sections_supporte_partiel,
}, {
  __call: (_, options) ->
    return graver_run(options)
  ,
})
return graver
