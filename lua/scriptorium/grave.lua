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
local coeurs = require("scriptorium.coeurs")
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

local function lisible_non_vide (chemin)
  local d = lire(chemin)
  return d ~= nil and d ~= ""
end

-- retournements.tsv peut être absent quand il n'y a pas de tourne.
local function fichier_passe_ok (nom, chemin_f)
  if nom == RET then
    local d = lire(chemin_f)
    if d == nil then return true end
    return d ~= ""
  end
  return lisible_non_vide(chemin_f)
end

local function ecrire (chemin, donnees, mode)
  local f = assert(io.open(chemin, mode or "wb"))
  assert(f:write(donnees))
  assert(f:close())
end

local maintenant = coeurs.maintenant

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

local function sha256_texte (texte)
  if type(texte) ~= "string" then texte = "" end
  return EncodeHex(Sha256(texte))
end

local function revision_gabc ()
  local ok, v = pcall(require, "scriptorium.versions")
  if ok and type(v) == "table" and type(v.sile_gabc_rev) == "string" then
    return v.sile_gabc_rev
  end
  return "inconnue"
end

local function empreinte_arbre (dir, motif)
  if lfs.attributes(dir, "mode") ~= "directory" then return dir .. "=absent" end
  local noms = {}
  for nom in lfs.dir(dir) do
    if nom ~= "." and nom ~= ".." and (not motif or nom:match(motif)) then
      noms[#noms + 1] = nom
    end
  end
  table.sort(noms)
  local h = {}
  for _, nom in ipairs(noms) do
    local p = dir .. "/" .. nom
    local a = lfs.symlinkattributes(p)
    if a and a.mode == "directory" then
      h[#h + 1] = empreinte_arbre(p, motif)
    elseif a then
      h[#h + 1] = p .. ":" .. tostring(a.size or 0) .. ":" .. tostring(a.modification or 0)
    end
  end
  return table.concat(h, ",")
end

local function empreinte_paquets_profils ()
  return empreinte_arbre("packages/scriptorium", "%.lua$") .. "\n"
    .. empreinte_arbre("profils", "%.lua$") .. "\n"
    .. empreinte_arbre("ressources", nil)
end

local function empreinte_contenu (ctx)
  return "sha256 " .. inclusions.empreinte(ctx.depart, lire, nil, ctx.preambule)
    .. " " .. ctx.depart .. "\n"
end

local CACHE_OK = "sil.cache-ok"
local POINTFIXE = "sil.pointfixe"

local function noter_pointfixe (ctx)
  ecrire(chemin(ctx, POINTFIXE), empreinte_contenu(ctx))
end

local function lire_pointfixe (ctx)
  return lire(chemin(ctx, POINTFIXE))
end

local function empreinte_cache ()
  return "sile-gabc " .. revision_gabc() .. "\n"
end

local function noter_cache_ok (ctx)
  if ctx.partie then return end
  ecrire((ctx.racine or ".") .. "/" .. CACHE_OK, empreinte_cache())
end

local function cache_chaud_marque (ctx)
  local base = (ctx and ctx.racine) or "."
  return lire(base .. "/" .. CACHE_OK) == empreinte_cache()
end

-- État des passes lié au contenu du document et de tous ses fragments
-- atteints : un contenu modifié garde les fichiers de passe comme point de
-- départ (mais pas comme reprise du même contenu). Le dernier point fixe
-- (sil.pointfixe) sert à reconnaître ce cas, même après arrêt puis relance.
-- Rend (reprise, depart_autre_contenu).
local function preparerEtat (ctx)
  local somme = empreinte_contenu(ctx)
  local fichier_etat = chemin(ctx, ETAT)
  local ancien = lire(fichier_etat)
  local aux = chemin(ctx, AUX)
  local ret = chemin(ctx, RET)
  local mes = chemin(ctx, "pieces-mesures.tsv")
  local pointfixe = lire_pointfixe(ctx)
  local reprise = (pointfixe == somme) and existe(aux)
  local depart_autre = false
  if not reprise and (ancien ~= nil or pointfixe ~= nil or existe(aux) or existe(ret) or existe(mes)) then
    local ancien_depart = nil
    if ancien then
      ancien_depart = ancien:match("^sha256 %S+ (.-)\n?$")
    end
    local depart_change = ancien_depart ~= nil and ancien_depart ~= ctx.depart
    local etat_inconnu = ancien == nil or ancien_depart == nil
    local fichiers = { [AUX] = aux, [RET] = ret, ["pieces-mesures.tsv"] = mes }
    local fichiers_ok = true
    for nom, f in pairs(fichiers) do
      if not fichier_passe_ok(nom, f) then
        fichiers_ok = false
        break
      end
    end
    if depart_change or etat_inconnu or not fichiers_ok then
      for _, f in ipairs({ aux, mes, ret }) do
        os.remove(f)
      end
    else
      -- Contenu modifié, mêmes maître/fragment et fichiers lisibles.
      if pointfixe ~= nil then
        depart_autre = (pointfixe ~= somme)
      else
        depart_autre = (ancien ~= somme)
      end
    end
  end
  ecrire(fichier_etat, somme)
  return reprise, depart_autre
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

local function ecrire_atomique (chemin, donnees)
  local tmp = chemin .. ".tmp-" .. tostring(unix.getpid())
  ecrire(tmp, donnees)
  assert(os.rename(tmp, chemin))
end

local function dossier_reprise_sections (ctx)
  return (ctx.racine or assert(unix.getcwd())) .. "/.tmp/amorce-sections"
end

local function empreinte_amorce_globale (ctx)
  local aux = lire(chemin(ctx, AUX)) or ""
  local ret = lire(chemin(ctx, RET)) or ""
  local mes = lire(chemin(ctx, "pieces-mesures.tsv")) or ""
  return table.concat({
    "contenu=" .. inclusions.empreinte(ctx.depart, lire, nil, ctx.preambule),
    "gabc=" .. revision_gabc(),
    "paquets=" .. empreinte_paquets_profils(),
    "aux=" .. sha256_texte(aux),
    "ret=" .. sha256_texte(ret),
    "mes=" .. sha256_texte(mes),
  }, "\n") .. "\n"
end

local function empreinte_amorce_section (globale, section)
  return globale .. "id=" .. tostring(section.id)
    .. "\nfolio=" .. tostring(section.folio)
    .. "\nlen=" .. tostring(section.len) .. "\n"
end

local function supprimer_reprise_sections (ctx)
  supprimer_recursif(dossier_reprise_sections(ctx))
end

local function ecrire_manifeste_reprise (ctx, globale)
  local dir = dossier_reprise_sections(ctx)
  assert(unix.makedirs(dir))
  ecrire_atomique(dir .. "/manifeste", globale)
end

local function lire_manifeste_reprise (ctx)
  return lire(dossier_reprise_sections(ctx) .. "/manifeste")
end

local function chemin_ok_section (dir, id)
  return dir .. "/" .. id .. ".ok"
end

local function marquer_section_ok (dir, section, globale)
  ecrire_atomique(chemin_ok_section(dir, section.id), empreinte_amorce_section(globale, section))
end

local function section_ok (dir, section, globale)
  return lire(chemin_ok_section(dir, section.id)) == empreinte_amorce_section(globale, section)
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
local function passe (ctx, numero, asynchrone, options, cpus)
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
  end, asynchrone, cpus)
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

local ecrire_empreintes_sections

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
    noter_cache_ok(ctx)
    noter_pointfixe(ctx)
    if not ctx.partie then ecrire_empreintes_sections(ctx) end
  end
  return reussi and 0 or 1
end

-- Découpe la sortie « list » d'amorce_sections.lua.
local function lire_sections (liste)
  local sections = {}
  if type(liste) ~= "string" then
    return sections
  end
  for ligne in (liste .. "\n"):gmatch("([^\n]*)\n") do
    local id, folio, len = ligne:match("^(.-)\t(.-)\t(.*)$")
    if id and id ~= "" then
      sections[#sections + 1] = { id = id, folio = tonumber(folio) or 1, len = tonumber(len) or 1 }
    end
  end
  return sections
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

local function lister_sections (aux)
  local script = "packages/scriptorium/amorce_sections.lua"
  if lfs.attributes(script, "mode") ~= "file" then return nil end
  local ok_call, res1, res2 = pcall(lancer_script_lua, script, { "list", aux })
  if not ok_call or not res1 or type(res2) ~= "string" or res2 == "" then
    return nil
  end
  local sections = lire_sections(res2)
  if #sections == 0 then return nil end
  return sections
end

local EMPREINTES_SECTIONS = "sil.empreintes"

local function empreinte_commune_sections (ctx, ids)
  local set = {}
  for _, id in ipairs(ids) do set[id] = true end
  local function lire_sans_sections (chemin)
    local idsec = chemin:match("^partes/(.+)%.sil$")
    if idsec and set[idsec] then
      return ""
    end
    return lire(chemin)
  end
  local maitre = inclusions.empreinte(ctx.depart, lire_sans_sections, nil, ctx.preambule)
  local versions = (type(scriptorium) == "table" and type(scriptorium.versions) == "table")
    and scriptorium.versions or {}
  local texte = table.concat({
    "v1",
    "maitre=" .. tostring(maitre),
    "paquets=" .. empreinte_paquets_profils(),
    "programme=" .. tostring(versions.sile_gabc_rev or "") .. "|" .. tostring(versions.sile or ""),
    "sile_path=" .. (os.getenv("SILE_PATH") or ""),
    "luafont_path=" .. (os.getenv("LUAFONT_PATH") or ""),
  }, "\n")
  if EncodeHex and Sha256 then
    return "sha256 " .. EncodeHex(Sha256(texte))
  end
  return texte
end

local function empreinte_une_section (ctx, id)
  if id == "__tete__" then
    return "__tete__"
  end
  local chemin_section = "partes/" .. id .. ".sil"
  if not existe(chemin_section) then
    return "absent:" .. tostring(id)
  end
  return inclusions.empreinte(chemin_section, lire, nil, ctx.preambule)
end

ecrire_empreintes_sections = function (ctx)
  local aux = chemin(ctx, AUX)
  local sections = lister_sections(aux)
  if not sections then return end
  local ids = {}
  for _, s in ipairs(sections) do
    if s.id ~= "__tete__" then ids[#ids + 1] = s.id end
  end
  local commun = empreinte_commune_sections(ctx, ids)
  local lignes = { "return {", "  version = 1,", "  common = " .. string.format("%q", commun) .. ",", "  sections = {" }
  for _, s in ipairs(sections) do
    local emp = empreinte_une_section(ctx, s.id)
    lignes[#lignes + 1] = "    { id = " .. string.format("%q", tostring(s.id)) .. ", empreinte = " .. string.format("%q", tostring(emp)) .. " },"
  end
  lignes[#lignes + 1] = "  },"
  lignes[#lignes + 1] = "}"
  ecrire(chemin(ctx, EMPREINTES_SECTIONS), table.concat(lignes, "\n") .. "\n")
end

local function lire_empreintes_sections (ctx)
  local nom = chemin(ctx, EMPREINTES_SECTIONS)
  local chunk = loadfile(nom)
  if not chunk then return nil end
  local ok, t = pcall(chunk)
  if not ok or type(t) ~= "table" then return nil end
  if t.version ~= 1 then return nil end
  if type(t.common) ~= "string" or type(t.sections) ~= "table" then return nil end
  return t
end

local function amorce_sections_supporte_partiel ()
  local script = "packages/scriptorium/amorce_sections.lua"
  local f = io.open(script, "r")
  if not f then return false end
  local t = f:read("*a") or ""
  f:close()
  return t:find("merge%-partiel", 1, false) ~= nil
end

local function compter_sections (sections)
  local n = 0
  for _, s in ipairs(sections) do
    if s.id ~= "__tete__" then n = n + 1 end
  end
  return n
end

local function n_max_auto (n_coeurs, n_sections)
  local n = n_coeurs
  if n_sections < n then n = n_sections end
  local mem = coeurs.max_par_memoire("/proc/meminfo")
  if mem and mem < n then n = mem end
  if n < 1 then n = 1 end
  return n
end

local function planifier (sections, sections_paralleles)
  local n_sections = compter_sections(sections)
  if n_sections < 2 then return nil end

  local auto = (sections_paralleles == "auto")
  local n_fixe = nil
  if not auto then
    n_fixe = tonumber(sections_paralleles) or 0
    if n_fixe <= 1 then return nil end
  end

  local permis = coeurs.permis()
  local topo = coeurs.topologie("/sys/devices/system/cpu", permis)

  if not topo then
    local n = auto and 3 or n_fixe
    if n > n_sections then n = n_sections end
    local nproc = nombre_processeurs()
    local disponible = nproc - 1
    if n > disponible then n = disponible end
    if n < 2 then return nil end
    return { n = n, cpus = nil, vitesses = nil }
  end

  local nmax = n_max_auto(#topo, n_sections)
  if not auto and n_fixe < nmax then nmax = n_fixe end
  local longueurs = {}
  for _, s in ipairs(sections) do longueurs[#longueurs + 1] = s.len end
  local t0 = maintenant()
  local mesures = coeurs.profiler(topo, nmax)
  local duree = maintenant() - t0

  local n
  local vitesses_n = nil
  if auto then
    n = nil
    if mesures then
      n = coeurs.choisir(mesures, longueurs)
      if n and mesures[n] then vitesses_n = mesures[n] end
    end
    if not n then n = math.min(3, nmax) end
  else
    n = n_fixe
    if n > nmax then n = nmax end
    if mesures and mesures[n] then
      vitesses_n = mesures[n]
    elseif mesures then
      local meilleur = nil
      for k, _ in pairs(mesures) do
        if type(k) == "number" and k <= n and (not meilleur or k > meilleur) then
          meilleur = k
        end
      end
      if meilleur then vitesses_n = mesures[meilleur] end
    end
  end

  if n > n_sections then n = n_sections end
  if n < 2 then return nil end
  local cpus = {}
  for i = 1, n do cpus[i] = topo[i] end
  return { n = n, cpus = cpus, vitesses = vitesses_n, profilage_s = duree }
end

-- Amorçage parallèle des sections. Rend "ok", "interrompu" ou false.
-- reprise : { globale=..., deja={[id]=true}, n_deja=N } pour reprendre.
-- a_calculer : sous-ensemble à calculer (fusion partielle) ; nil = toutes.
local function amorce_sections (ctx, passe, plan, sections, avancementSections, reprise, a_calculer)
  local calc = a_calculer or sections
  local partiel = (a_calculer ~= nil)
  if not plan or plan.n < 1 then return false end
  if not partiel and plan.n < 2 then return false end
  if ctx.partie then return false end
  local aux = chemin(ctx, AUX)
  if not existe(aux) then return false end
  local script = "packages/scriptorium/amorce_sections.lua"
  if lfs.attributes(script, "mode") ~= "file" then return false end

  local n_sections = compter_sections(calc)
  if not partiel and n_sections < 2 then return false end
  if #calc < 1 then return false end

  local document = ctx.racine or assert(unix.getcwd())
  local tmpbase = dossier_reprise_sections(ctx)
  local globale = (reprise and reprise.globale) or empreinte_amorce_globale(ctx)
  local deja = {}
  if reprise and reprise.deja then
    for k, v in pairs(reprise.deja) do deja[k] = v end
  end

  if not reprise then
    supprimer_recursif(tmpbase)
    assert(unix.makedirs(tmpbase))
    ecrire_manifeste_reprise(ctx, globale)
  else
    assert(unix.makedirs(tmpbase))
  end

  local vit = {}
  for i = 1, plan.n do vit[i] = (plan.vitesses and plan.vitesses[i]) or 1 end
  local total_sections = #calc
  local sections_faites = 0
  -- Valider les sections déjà faites ; nettoyer les incomplètes.
  for _, sec in ipairs(calc) do
    if deja[sec.id] and section_ok(tmpbase, sec, globale) then
      sections_faites = sections_faites + 1
    else
      if deja[sec.id] then deja[sec.id] = nil end
      supprimer_recursif(tmpbase .. "/" .. sec.id)
      os.remove(chemin_ok_section(tmpbase, sec.id))
    end
  end

  local restantes = {}
  for _, sec in ipairs(calc) do
    if not deja[sec.id] then
      restantes[#restantes + 1] = sec
    end
  end

  if reprise then
    dire(("grave : reprise du calcul parallèle, %d sections sur %d déjà faites"):format(sections_faites, total_sections))
  else
    dire(("grave : amorçage parallèle (passe %d, %d sections, %d processus)"):format(passe, n_sections, plan.n))
  end

  local files = coeurs.repartir(restantes, vit)
  local function notifier_avancement ()
    if type(avancementSections) ~= "function" then
      return
    end
    pcall(avancementSections, sections_faites, total_sections)
  end
  notifier_avancement()

  local actifs = {} -- {pid, id, sdir, place}
  local prochain = {}
  for i = 1, plan.n do prochain[i] = 1 end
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
        if reussi then
          marquer_section_ok(tmpbase, p.sec, globale)
          sections_faites = sections_faites + 1
          notifier_avancement()
        else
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
          supprimer_recursif(p.sdir)
          os.remove(chemin_ok_section(tmpbase, p.id))
          en_echec = true
          sections_faites = sections_faites + 1
          notifier_avancement()
        end
      end
    end
    actifs = restants
  end

  local function voler ()
    local meilleur, meilleur_reste = nil, -1
    for i = 1, plan.n do
      local file = files[i]
      local reste = 0
      for j = prochain[i], #file do
        reste = reste + ((type(file[j]) == "table" and file[j].len) or 1)
      end
      if reste > meilleur_reste and prochain[i] <= #file then
        meilleur_reste = reste
        meilleur = i
      end
    end
    if not meilleur then return nil end
    local file = files[meilleur]
    local idx = #file
    if idx < prochain[meilleur] then return nil end
    return table.remove(file, idx)
  end

  local function lancer_place (place)
    local file = files[place]
    local idx = prochain[place]
    local sec
    if file and idx <= #file then
      sec = file[idx]
      prochain[place] = idx + 1
    else
      sec = voler()
    end
    if not sec then return false end
    local sdir = tmpbase .. "/" .. sec.id
    preparer_sdir(document, sdir)
    local env = environnement(sdir, { "SCRIPTORIUM_SYNC", "SCRIPTORIUM_SECTION_CIBLE", "SCRIPTORIUM_SECTION_FOLIO" })
    local logfd = assert(unix.open(sdir .. "/livre-sile.log",
      unix.O_WRONLY | unix.O_CREAT | unix.O_TRUNC, 420))
    local pid = assert(unix.fork())
    if pid == 0 then
      pcall(function ()
        if plan.cpus and plan.cpus[place] then
          coeurs.fixer(0, { plan.cpus[place] })
        end
      end)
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
    actifs[#actifs + 1] = { pid = pid, id = sec.id, sdir = sdir, place = place, sec = sec }
    return true
  end

  local ok_lancement = true
  if #restantes > 0 then
    ok_lancement = pcall(function ()
      -- amorcer une tâche par place
      for place = 1, plan.n do
        if en_echec or processus.interruption() then break end
        lancer_place(place)
      end
      while #actifs > 0 do
        unix.nanosleep(0, 100000000)
        recolter()
        if (en_echec or processus.interruption()) and #actifs > 0 then
          for _, p in ipairs(actifs) do unix.kill(p.pid, unix.SIGTERM) end
        end
        if not en_echec and not processus.interruption() then
          -- relancer sur les places libres
          local occupe = {}
          for _, p in ipairs(actifs) do occupe[p.place] = true end
          for place = 1, plan.n do
            if not occupe[place] then
              lancer_place(place)
            end
          end
        end
      end
    end)
  end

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
    -- sections interrompues : incomplètes, ne pas les laisser comme faites
    for _, p in ipairs(actifs) do
      supprimer_recursif(p.sdir)
      os.remove(chemin_ok_section(tmpbase, p.id))
    end
    actifs = {}
  end

  if processus.interruption() then
    return "interrompu"
  end
  local reussi = ok_lancement and not en_echec
  if not reussi then
    -- garder les sections terminées pour une reprise, mais signaler l'échec
    return false
  end

  local cmd_merge = partiel and "merge-partiel" or "merge"
  local args_merge = { cmd_merge, document }
  for _, sec in ipairs(calc) do
    args_merge[#args_merge + 1] = sec.id
    args_merge[#args_merge + 1] = tmpbase .. "/" .. sec.id
  end
  local ok_merge, res1_merge, res2_merge = lancer_script_lua(script, args_merge)
  if not ok_merge and partiel then
    -- ancien amorce_sections.lua sans mode partiel : signaler au code appelant
    dire("grave : amorce_sections.lua sans fusion partielle, repli séquentiel")
  end
  supprimer_reprise_sections(ctx)
  if not ok_merge then
    dire("grave : amorçage parallèle : fusion échouée, repli séquentiel")
    return false
  end
  return "ok"
end

local function tenter_reprise_sections (ctx, sectionsParalleles)
  local dir = dossier_reprise_sections(ctx)
  local manifeste = lire_manifeste_reprise(ctx)
  if not manifeste then return nil end
  local globale = empreinte_amorce_globale(ctx)
  if manifeste ~= globale then
    supprimer_reprise_sections(ctx)
    return nil
  end
  local aux = chemin(ctx, AUX)
  if not existe(aux) then
    supprimer_reprise_sections(ctx)
    return nil
  end
  local sections = lister_sections(aux)
  if not sections then
    supprimer_reprise_sections(ctx)
    return nil
  end
  local plan = planifier(sections, sectionsParalleles)
  if not plan then
    supprimer_reprise_sections(ctx)
    return nil
  end
  local deja = {}
  local n_deja = 0
  for _, sec in ipairs(sections) do
    if section_ok(dir, sec, globale) then
      deja[sec.id] = true
      n_deja = n_deja + 1
    end
  end
  if n_deja == 0 then
    supprimer_reprise_sections(ctx)
    return nil
  end
  local msg = ("grave : %d processus"):format(plan.n)
  if plan.cpus then
    local noms = {}
    for k = 1, plan.n do noms[#noms + 1] = tostring(plan.cpus[k]) end
    msg = msg .. " sur les cœurs " .. table.concat(noms, ", ")
  end
  if plan.profilage_s then
    msg = msg .. (" (profilage %.1f s)"):format(plan.profilage_s)
  end
  dire(msg)
  local ok_appel, res = pcall(amorce_sections, ctx, 1, plan, sections, ctx.avancementSections,
    { globale = globale, deja = deja, n_deja = n_deja })
  if not ok_appel then
    return nil
  end
  return res
end

-- Décision pure (C) : rend la liste des ids de sections réelles modifiées,
-- ou nil si le chemin A (recalcul complet) s'impose.
local function sections_modifiees (etat, ids_ordre, commun, empreintes)
  if type(etat) ~= "table" then return nil end
  if commun ~= etat.common then return nil end
  local ancien = {}
  for _, s in ipairs(etat.sections or {}) do ancien[#ancien + 1] = tostring(s.id) end
  if #ancien ~= #ids_ordre then return nil end
  for i, id in ipairs(ancien) do if ids_ordre[i] ~= id then return nil end end
  local ancien_emp = {}
  for _, s in ipairs(etat.sections or {}) do ancien_emp[tostring(s.id)] = s.empreinte end
  local touchees = {}
  local n_reelles = 0
  for _, id in ipairs(ids_ordre) do
    if id ~= "__tete__" then
      n_reelles = n_reelles + 1
      if empreintes[id] ~= ancien_emp[id] then touchees[#touchees + 1] = id end
    end
  end
  if #touchees == 0 or #touchees >= n_reelles then return nil end
  return touchees, n_reelles
end

-- Reprise C : ne recalculer que les sections modifiées depuis le dernier
-- point fixe. Rend "ok", "interrompu" ou nil (repli chemin A).
local function tenter_reprise_sections_modifiees (ctx, sectionsParalleles)
  if not lire_pointfixe(ctx) then return nil end
  local aux = chemin(ctx, AUX)
  if not existe(aux) then return nil end
  local etat = lire_empreintes_sections(ctx)
  if not etat then return nil end
  local sections = lister_sections(aux)
  if not sections then return nil end

  local ids = {}
  for _, s in ipairs(sections) do ids[#ids + 1] = tostring(s.id) end
  local ids_reels = {}
  for _, s in ipairs(sections) do if s.id ~= "__tete__" then ids_reels[#ids_reels + 1] = s.id end end
  local commun = empreinte_commune_sections(ctx, ids_reels)
  local empreintes = {}
  for _, s in ipairs(sections) do
    if s.id ~= "__tete__" then empreintes[tostring(s.id)] = empreinte_une_section(ctx, s.id) end
  end
  local ids_touchees, n_reelles = sections_modifiees(etat, ids, commun, empreintes)
  if not ids_touchees then return nil end

  local parallele_demande = sectionsParalleles == "auto"
    or ((tonumber(sectionsParalleles) or 0) > 1)
  if not parallele_demande then return nil end
  if not amorce_sections_supporte_partiel() then return nil end

  local plan = planifier(sections, sectionsParalleles)
  if not plan then
    if #ids_touchees <= 2 then
      plan = { n = 1, cpus = nil, vitesses = nil }
    else
      return nil
    end
  end

  local a_calculer = {}
  local tete = nil
  for _, s in ipairs(sections) do if s.id == "__tete__" then tete = s break end end
  if tete then a_calculer[#a_calculer + 1] = tete end
  local set_touchees = {}
  for _, id in ipairs(ids_touchees) do set_touchees[id] = true end
  for _, s in ipairs(sections) do
    if s.id ~= "__tete__" and set_touchees[tostring(s.id)] then a_calculer[#a_calculer + 1] = s end
  end

  dire(("grave : %d sections modifiées sur %d : %s"):format(#ids_touchees, n_reelles, table.concat(ids_touchees, ", ")))
  local msg = ("grave : %d processus"):format(plan.n)
  if plan.cpus then
    local noms = {}
    for k = 1, plan.n do noms[#noms + 1] = tostring(plan.cpus[k]) end
    msg = msg .. " sur les cœurs " .. table.concat(noms, ", ")
  end
  if plan.profilage_s then
    msg = msg .. (" (profilage %.1f s)"):format(plan.profilage_s)
  end
  dire(msg)

  local ok_appel, res = pcall(amorce_sections, ctx, 1, plan, sections, ctx.avancementSections, nil, a_calculer)
  if not ok_appel then return nil end
  return res
end

local function boucle (ctx, passesMax, sectionsParalleles, cache_chaud)
  local duree_passe = nil
  local cpus_chaud = nil
  local sauter_premiere_passe = false
  local function cpus_passe ()
    if not cache_chaud then return nil end
    if cpus_chaud == nil then
      local ok, r = pcall(coeurs.coeur_rapide, "/sys/devices/system/cpu")
      if ok and r then
        cpus_chaud = r
      else
        cpus_chaud = false
      end
    end
    if cpus_chaud == false then return nil end
    return cpus_chaud
  end

  if not ctx.partie then
    local parallele_demande = sectionsParalleles == "auto"
      or ((tonumber(sectionsParalleles) or 0) > 1)
    if parallele_demande then
      local rr = tenter_reprise_sections(ctx, sectionsParalleles)
      if rr == "interrompu" then return 128 + (processus.interruption() or 15) end
      if rr == "ok" then
        sauter_premiere_passe = true
        cache_chaud = not cacheVide()
      else
        local rc = tenter_reprise_sections_modifiees(ctx, sectionsParalleles)
        if rc == "interrompu" then return 128 + (processus.interruption() or 15) end
        if rc == "ok" then
          sauter_premiere_passe = true
          cache_chaud = not cacheVide()
        end
      end
    end
  end

  local debut_passe = 1
  if sauter_premiere_passe then debut_passe = 2 end
  for i = debut_passe, passesMax do
    local aux = chemin(ctx, AUX)
    local ret = chemin(ctx, RET)
    copier(aux, aux .. ".avant")
    copier(ret, ret .. ".avant")
    local t_passe = maintenant()
    local reussie = passe(ctx, i, false, nil, cpus_passe())
    duree_passe = maintenant() - t_passe
    local signal = processus.interruption()
    if signal or not reussie then
      -- ne pas laisser un fichier de passe tronqué
      for _, nom in ipairs({ AUX, RET }) do
        local f = chemin(ctx, nom)
        local bak = f .. ".avant"
        if existe(bak) then
          os.remove(f)
          os.rename(bak, f)
        end
      end
      if signal then
        return 128 + signal
      end
      dire(("grave : SILE a échoué à la passe %d (%s)"):format(i, chemin(ctx, JOURNAL)))
      ctx.echec_gravure = true
      return 1
    end
    cache_chaud = true
    noter_cache_ok(ctx)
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
    local parallele_demande = sectionsParalleles == "auto"
      or ((tonumber(sectionsParalleles) or 0) > 1)
    if i == 1 and parallele_demande and not ctx.partie and cache_chaud then
      local sections = lister_sections(aux)
      local plan = nil
      if sections then
        plan = planifier(sections, sectionsParalleles)
      end
      if plan then
        local msg = ("grave : %d processus"):format(plan.n)
        if plan.cpus then
          local noms = {}
          for k = 1, plan.n do noms[#noms + 1] = tostring(plan.cpus[k]) end
          msg = msg .. " sur les cœurs " .. table.concat(noms, ", ")
        end
        if plan.profilage_s then
          msg = msg .. (" (profilage %.1f s)"):format(plan.profilage_s)
        end
        dire(msg)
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
            debuts_avant = lire_sections(liste_av)
          end
          local t0 = maintenant()
          local ok_appel, res_amorce = pcall(amorce_sections, ctx, i, plan, sections, ctx.avancementSections)
          local duree_amorce = maintenant() - t0
          if not ok_appel then
            res_amorce = false
          end
          if res_amorce == "interrompu" or processus.interruption() then
            for _, f in ipairs({ aux, chemin(ctx, "pieces-mesures.tsv"), ret, chemin(ctx, "pages.tsv") }) do
              os.remove(f .. ".amorce-avant")
            end
            return 128 + (processus.interruption() or 15)
          end
          if res_amorce == "ok" then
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
              debuts_apres = lire_sections(liste_ap)
            end
            -- relister pour tenir compte des sections (longueurs stables, ids stables)
            if not amorce_encore_utile(debuts_avant, debuts_apres, duree_amorce, duree_passe) then
              break
            end
            -- mise à jour des sections pour la répartition suivante
            local sections2 = lister_sections(aux)
            if sections2 then sections = sections2 end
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
  end
  dire(("pas de point fixe après %d passes (livre.aux, retournements.tsv)"):format(passesMax))
  oublier(ctx)
  ctx.echec_gravure = true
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
    ctx.racine = racine
    ctx.echec_gravure = false
    local function lancer ()
      ctx.echec_gravure = false
      local _, depart_autre = preparerEtat(ctx)
      ctx.depart_autre_contenu = depart_autre
      -- Cache tenu pour chaud seulement si la dernière gravure réussie portait
      -- le même contenu et la même version du programme (voir docs/technique.md).
      local cache_chaud = cache_chaud_marque(ctx) and not cacheVide()
      if options.async and not cache_chaud then
        local reussie = prechauffer(ctx)
        if processus.interruption() then
          return 128 + processus.interruption()
        end
        if not reussie then
          return 1
        end
        noter_cache_ok(ctx)
        cache_chaud = not cacheVide()
      end
      local sectionsParalleles = options.sectionsParalleles
      if sectionsParalleles == nil then
        sectionsParalleles = "auto"
      end
      return boucle(ctx, options.passesMax, sectionsParalleles, cache_chaud)
    end
    local r = lancer()
    if r == 1 and ctx.depart_autre_contenu and ctx.echec_gravure then
      dire("grave : échec après reprise d'un contenu différent, nouvelle tentative à froid")
      local sauvegardes = {}
      for _, f in ipairs({ chemin(ctx, AUX), chemin(ctx, "pieces-mesures.tsv"), chemin(ctx, RET), chemin(ctx, "pages.tsv") }) do
        local bak = f .. ".sauvegarde"
        os.remove(bak)
        if existe(f) then
          os.rename(f, bak)
          sauvegardes[#sauvegardes + 1] = f
        end
        os.remove(f .. ".avant")
      end
      if not ctx.partie then supprimer_reprise_sections(ctx) end
      r = lancer()
      if r == 0 then
        for _, f in ipairs(sauvegardes) do os.remove(f .. ".sauvegarde") end
      else
        for _, f in ipairs(sauvegardes) do
          os.remove(f)
          local bak = f .. ".sauvegarde"
          if existe(bak) then os.rename(bak, f) end
        end
      end
    end
    return r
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
  lire_sections = lire_sections,
  preparerEtat = preparerEtat,
  empreinte_amorce_globale = empreinte_amorce_globale,
  supprimer_reprise_sections = supprimer_reprise_sections,
  ecrire_manifeste_reprise = ecrire_manifeste_reprise,
  lire_manifeste_reprise = lire_manifeste_reprise,
  section_ok = section_ok,
  marquer_section_ok = marquer_section_ok,
  sections_modifiees = sections_modifiees,
}, {
  __call = function (_, options)
    return graver_run(options)
  end,
})
return graver
