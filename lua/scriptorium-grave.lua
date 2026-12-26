-- Point d'entrée de « scriptorium.com grave ».

local aide = [[
Lanceur de passes d'un document scriptorium autonome.

  scriptorium.com grave [chemin/]livre.sil [--passes-max N] [--async]
      [--sections-paralleles N|auto]
  scriptorium.com grave [chemin/]partes/…/Adv1.sil [--maitre MAÎTRE]
      [--passes-max N] [--async]

Se place dans le dossier du document et grave jusqu'au point fixe :
  - livre.aux stable (pages des renvois, Index, table) ;
  - retournements.tsv stable (décisions de tourne).
Le .sil n'est jamais réécrit : le paquet relit lui-même ses fichiers de
passe, un document peut donc être édité à la main entre deux gravures.

Un fragment (fichier sans \begin{document}) est gravé seul : la racine est le
premier dossier ascendant qui contient packages/scriptorium, le maître son
livre.sil (ou --maitre) ; une enveloppe temporaire est écrite à la racine et
effacée à la fin. Sorties, auxiliaires, journal, état et PDF <nom>.pdf vont
dans gravures/<chemin sous partes/ sans .sil>/ ; les sorties du maître ne
sont jamais touchées et tmp-gabc reste commun.

SCRIPTORIUM_TRACE=<dossier> : copie livre.aux et retournements.tsv dans
<dossier>/p<N> après chaque passe (diagnostic d'une oscillation).

--async : une passe de préchauffage du cache de gravure sile-gabc
(GABC_ASYNC=1) dont les fichiers de passe sont jetés ; seulement quand le
cache n'est pas tenu pour chaud (dernière gravure réussie sur le même contenu
et la même version du programme), sans écrire son PDF. Les passes de la
boucle restent synchrones, donc exactes.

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

local function echec (message)
  io.stderr:write("grave : ", message, "\n")
  os.exit(2)
end

local function lire (chemin)
  local f = io.open(chemin, "rb")
  if not f then
    return nil
  end
  local contenu = f:read("a")
  f:close()
  return contenu
end

local function dirname (chemin)
  return chemin:match("^(.*)/[^/]*$") or "."
end

local function racine_document (fichier)
  local dossier = dirname(fichier)
  while true do
    local etat = unix.stat(dossier .. "/packages/scriptorium")
    if etat and unix.S_ISDIR(etat:mode()) then
      return dossier
    end
    if dossier == "/" then
      return nil
    end
    local parent = dirname(dossier)
    if parent == dossier or parent == "." then
      if dossier ~= "/" then
        local absolu = (require("lfs").currentdir() or ".") .. "/" .. dossier
        local etat_absolu = unix.stat(absolu .. "/packages/scriptorium")
        if etat_absolu and unix.S_ISDIR(etat_absolu:mode()) then
          return absolu
        end
      end
      return nil
    end
    dossier = parent
  end
end

local passes, async, sil, maitre, sections_paralleles = "6", false, nil, nil, "auto"
local i = 1
while arg[i] do
  local a = arg[i]
  if a == "--passes-max" then
    passes = arg[i + 1] or echec("--passes-max attend un nombre")
    i = i + 1
  elseif a:match("^%-%-passes%-max=") then
    passes = a:match("=(.*)$")
  elseif a == "--maitre" or a == "--maître" then
    maitre = arg[i + 1] or echec("--maitre attend un chemin")
    i = i + 1
  elseif a:match("^%-%-ma[iî]tre=") then
    maitre = a:match("=(.*)$")
  elseif a == "--sections-paralleles" then
    sections_paralleles = arg[i + 1] or echec("--sections-paralleles attend un nombre ou auto")
    i = i + 1
  elseif a:match("^%-%-sections%-paralleles=") then
    sections_paralleles = a:match("=(.*)$")
  elseif a == "--async" then
    async = true
  elseif a == "-h" or a == "--help" then
    io.write(aide)
    os.exit(0)
  elseif a:sub(1, 1) == "-" then
    echec("option inconnue : " .. a .. " (voir --help)")
  elseif sil then
    echec("un seul document à la fois : " .. sil .. " et " .. a)
  else
    sil = a
  end
  i = i + 1
end
if not passes:match("^%d+$") then
  echec("--passes-max doit être un entier positif")
end
if tonumber(passes) < 1 then
  echec("--passes-max doit être au moins 1")
end
if sections_paralleles ~= "auto" and not sections_paralleles:match("^%d+$") then
  echec("--sections-paralleles doit être un entier >= 0 ou auto")
end
if not sil or sil == "" then
  echec("document .sil requis : grave livre.sil [--passes-max N]")
end
if require("lfs").attributes(sil, "mode") ~= "file" then
  echec("document introuvable : " .. sil)
end

local inclusions = require("scriptorium.inclusions")
local contenu = assert(lire(sil))
local options = { passesMax = math.tointeger(tonumber(passes)) or math.maxinteger, async = async,
  sectionsParalleles = (sections_paralleles == "auto") and "auto"
    or (math.tointeger(tonumber(sections_paralleles)) or 0) }
local function verifier_jours_vides (racine, depart)
  local vides = inclusions.jours_sans_contenu(depart, function (rel)
    if not inclusions.chemin_valide(racine, rel) then
      return nil
    end
    return lire(racine .. "/" .. rel)
  end)
  if #vides == 0 then
    return
  end
  local noms = {}
  for _, vide in ipairs(vides) do
    noms[#noms + 1] = "« " .. vide.titre .. " »"
  end
  if #vides == 1 then
    echec("Le jour " .. noms[1] .. " n’a encore aucun chant : ajoutez-en un "
      .. "depuis le plan (menu ⋯), puis gravez.")
  end
  echec("Les jours " .. table.concat(noms, ", ") .. " n’ont encore aucun chant : "
    .. "ajoutez-en un depuis le plan (menu ⋯), puis gravez.")
end
if inclusions.est_document(contenu) then
  if maitre then
    echec("--maitre ne s'emploie qu'avec un fragment")
  end
  local racine = dirname(sil)
  local depart = sil:match("([^/]+)$")
  verifier_jours_vides(racine, depart)
  options.sil = sil
else
  if inclusions.jour_sans_contenu(contenu) then
    echec("Ce jour n’a encore aucun chant : ajoutez-en un depuis le plan "
      .. "(menu ⋯), puis gravez.")
  end
  local fragment = unix.realpath(sil) or echec("fragment introuvable : " .. sil)
  local racine = racine_document(fragment)
    or echec("racine du document introuvable (aucun dossier packages/scriptorium au-dessus de "
      .. sil .. ")")
  local relatif = fragment:sub(#racine + 2)
  if not inclusions.chemin_valide(racine, relatif) then
    echec("chemin de fragment invalide : " .. sil)
  end
  local fichier_maitre
  if maitre then
    local essai = require("lfs").attributes(maitre, "mode") == "file" and unix.realpath(maitre)
    if not essai then
      essai = unix.realpath(racine .. "/" .. maitre)
    end
    fichier_maitre = essai or echec("maître introuvable : " .. maitre)
  else
    fichier_maitre = racine .. "/livre.sil"
  end
  if require("lfs").attributes(fichier_maitre, "mode") ~= "file" then
    echec("maître introuvable : " .. fichier_maitre)
  end
  options.sil = fichier_maitre
  options.partie = relatif
end

os.exit(require("scriptorium.grave")(options))
