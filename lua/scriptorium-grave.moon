require("scriptorium.systeme").garder_detache()
-- Point d'entrée de « scriptorium.com grave ».

aide = [[
Lanceur de passes d'un document scriptorium autonome.

  scriptorium.com grave [chemin/]livre.sil [--modele CHEMIN] [--passes-max N]
      [--async] [--sections-paralleles N|auto]
  scriptorium.com grave [chemin/]partes/…/Adv1.sil [--maitre MAÎTRE]
      [--modele CHEMIN] [--passes-max N] [--async]

Se place dans le dossier du document et grave jusqu'au point fixe :
  - livre.aux stable (pages des renvois, Index, table) ;
  - retournements.tsv stable (décisions de tourne).
Le .sil n'est jamais réécrit : le paquet relit lui-même ses fichiers de
passe, un document peut donc être édité à la main entre deux gravures.

Un fragment (fichier sans \begin{document}) est gravé seul : la racine est le
premier dossier ascendant qui contient packages/<paquet>, le maître son
livre.sil (ou --maitre) ; une enveloppe temporaire est écrite à la racine et
effacée à la fin. Sorties, auxiliaires, journal, état et PDF <nom>.pdf vont
dans gravures/<chemin sous partes/ sans .sil>/ ; les sorties du maître ne
sont jamais touchées et tmp-gabc reste commun.

SCRIPTORIUM_TRACE=<dossier> : copie livre.aux et retournements.tsv dans
<dossier>/p<N> après chaque passe (diagnostic d'une oscillation).

--modele CHEMIN : dossier d'un modèle de document externe (manifeste.json,
générateur, paquet SILE et données requises) ; les données sont cherchées
d'abord dans la racine du document, puis dans le dossier du modèle.

--async : une passe de préchauffage du cache de gravure sile-gabc
(GABC_ASYNC=1) dont les fichiers de passe sont jetés ; seulement quand le
cache n'est pas tenu pour chaud (même révision de sile-gabc), sans écrire son
PDF. Les passes de la boucle restent synchrones, donc exactes.

--sections-paralleles N|auto : nombre maximal de sections gravées en parallèle
pour amorcer les passes (défaut auto : profilage bref des cœurs). Un nombre N
l'impose au plus ; 0 ou 1 désactive. La première passe reste séquentielle ;
sans effet sur un fragment ou un document sans sections.

Contrôles de fin : débordements SILE, glyphes manquants, « ?? »/« ⁇ » (PDF si
pdftotext est disponible, plus renvois non résolus du rapport), orphelines,
veuves, veuves à la tourne, titres (calculés par le paquet dans
livre-rapport.tsv), pièces de l'ordo, Overfull. Code de sortie non nul si l'un
d'eux échoue.
]]

echec = (message) ->
  io.stderr\write "grave : ", message, "\n"
  os.exit 2

lire = (chemin) ->
  f = io.open chemin, "rb"
  unless f
    return nil
  contenu = f\read "a"
  f\close!
  contenu

dirname = (chemin) ->
  chemin\match("^(.*)/[^/]*$") or "."

-- Vrai si « dossier » contient un dossier de document : packages/<paquet>,
-- avec <paquet> différent de gabc.
paquet_dans = (dossier) ->
  ok, repertoire = pcall(unix.opendir, dossier .. "/packages")
  if not ok or not repertoire
    return false
  for nom in repertoire
    if nom != "." and nom != ".." and nom != "gabc"
      etat = unix.stat dossier .. "/packages/" .. nom
      if etat and unix.S_ISDIR etat\mode!
        return true
  false

racine_document = (fichier) ->
  dossier = dirname fichier
  while true
    if paquet_dans dossier
      return dossier
    if dossier == "/"
      return nil
    parent = dirname dossier
    if parent == dossier or parent == "."
      if dossier != "/"
        absolu = (require("lfs").currentdir! or ".") .. "/" .. dossier
        if paquet_dans absolu
          return absolu
      return nil
    dossier = parent

local inclusions

verifier_jours_vides = (racine, depart) ->
  vides = inclusions.jours_sans_contenu depart, (rel) ->
    unless inclusions.chemin_valide racine, rel
      return nil
    lire racine .. "/" .. rel
  if #vides == 0
    return
  noms = {}
  for _, vide in ipairs vides
    noms[#noms + 1] = "« " .. vide.titre .. " »"
  if #vides == 1
    echec "Le jour " .. noms[1] .. " n’a encore aucun chant : ajoutez-en un depuis le plan (menu ⋯), puis gravez."
  echec "Les jours " .. table.concat(noms, ", ") .. " n’ont encore aucun chant : ajoutez-en un depuis le plan (menu ⋯), puis gravez."

systeme = require "scriptorium.systeme"

passes, async, sil, maitre, modele, sections_paralleles = "6", false, nil, nil, nil, "auto"
i = 1
while arg[i]
  a = arg[i]
  if a == "--passes-max"
    passes = arg[i + 1] or echec "--passes-max attend un nombre"
    i += 1
  elseif a\match "^%-%-passes%-max="
    passes = a\match "=(.*)$"
  elseif a == "--maitre" or a == "--maître"
    maitre = systeme.chemin(arg[i + 1] or echec "--maitre attend un chemin")
    i += 1
  elseif a\match "^%-%-ma[iî]tre="
    maitre = systeme.chemin(a\match "=(.*)$")
  elseif a == "--modele"
    modele = systeme.chemin(arg[i + 1] or echec "--modele attend un chemin")
    i += 1
  elseif a\match "^%-%-modele="
    modele = systeme.chemin(a\match "=(.*)$")
  elseif a == "--sections-paralleles"
    sections_paralleles = arg[i + 1] or echec "--sections-paralleles attend un nombre ou auto"
    i += 1
  elseif a\match "^%-%-sections%-paralleles="
    sections_paralleles = a\match "=(.*)$"
  elseif a == "--async"
    async = true
  elseif a == "-h" or a == "--help"
    io.write aide
    os.exit 0
  elseif a\sub(1, 1) == "-"
    echec "option inconnue : " .. a .. " (voir --help)"
  elseif sil
    echec "un seul document à la fois : " .. sil .. " et " .. a
  else
    sil = systeme.chemin(a)
  i += 1

if not passes\match "^%d+$"
  echec "--passes-max doit être un entier positif"
if tonumber(passes) < 1
  echec "--passes-max doit être au moins 1"
if sections_paralleles != "auto" and not sections_paralleles\match "^%d+$"
  echec "--sections-paralleles doit être un entier >= 0 ou auto"
if not sil or sil == ""
  echec "document .sil requis : grave livre.sil [--passes-max N]"
if require("lfs").attributes(sil, "mode") != "file"
  echec "document introuvable : " .. sil

inclusions = require "scriptorium.inclusions"
contenu = assert lire sil
options = { passesMax: math.tointeger(tonumber(passes)) or math.maxinteger, async: async,
  sectionsParalleles: (sections_paralleles == "auto") and "auto" or (math.tointeger(tonumber(sections_paralleles)) or 0) }

local racine
if inclusions.est_document contenu
  if maitre
    echec "--maitre ne s'emploie qu'avec un fragment"
  racine = dirname sil
  depart = sil\match "([^/]+)$"
  verifier_jours_vides racine, depart
  options.sil = sil
else
  if inclusions.jour_sans_contenu contenu
    echec "Ce jour n’a encore aucun chant : ajoutez-en un depuis le plan (menu ⋯), puis gravez."
  fragment = unix.realpath(sil) or echec "fragment introuvable : " .. sil
  racine = racine_document(fragment) or echec "racine du document introuvable (aucun dossier packages/<paquet> au-dessus de " .. sil .. ")"
  relatif = fragment\sub #racine + 2
  unless inclusions.chemin_valide racine, relatif
    echec "chemin de fragment invalide : " .. sil
  local fichier_maitre
  if maitre
    essai = require("lfs").attributes(maitre, "mode") == "file" and unix.realpath maitre
    unless essai
      essai = unix.realpath racine .. "/" .. maitre
    fichier_maitre = essai or echec "maître introuvable : " .. maitre
  else
    fichier_maitre = racine .. "/livre.sil"
  if require("lfs").attributes(fichier_maitre, "mode") != "file"
    echec "maître introuvable : " .. fichier_maitre
  options.sil = fichier_maitre
  options.partie = relatif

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
  racine_donnees = (racine\gsub "/*$", "") .. "/"
  ok, depot = pcall -> require("scriptorium.depot") racine_donnees, modele,
    { tolerer_donnees_absentes: true }
  unless ok
    echec tostring depot
  options.modele = modele
  options.depot = depot

os.exit require("scriptorium.grave") options
