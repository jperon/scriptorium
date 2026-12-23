-- Point d'entrée de « scriptorium.com grave ».

local aide = [[
Lanceur de passes d'un document scriptorium autonome.

  scriptorium.com grave [chemin/]livre.sil [--passes-max N] [--async]

Se place dans le dossier du document et grave jusqu'au point fixe :
  - livre.aux stable (pages des renvois, Index, table) ;
  - retournements.tsv stable (décisions de tourne).
Le .sil n'est jamais réécrit : le paquet relit lui-même ses fichiers de
passe, un document peut donc être édité à la main entre deux gravures.

SCRIPTORIUM_TRACE=<dossier> : copie livre.aux et retournements.tsv dans
<dossier>/p<N> après chaque passe (diagnostic d'une oscillation).

--async : une passe de préchauffage du cache de gravure sile-gabc
(GABC_ASYNC=1) dont les fichiers de passe sont jetés ; seulement à cache
froid (tmp-gabc vide, gravure non reprise), sans écrire son PDF. Les passes
de la boucle restent synchrones, donc exactes.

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

local passes, async, sil = "6", false, nil
local i = 1
while arg[i] do
  local a = arg[i]
  if a == "--passes-max" then
    passes = arg[i + 1] or echec("--passes-max attend un nombre")
    i = i + 1
  elseif a:match("^%-%-passes%-max=") then
    passes = a:match("=(.*)$")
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
if not sil or sil == "" then
  echec("document .sil requis : grave livre.sil [--passes-max N]")
end
if require("lfs").attributes(sil, "mode") ~= "file" then
  echec("document introuvable : " .. sil)
end

os.exit(require("scriptorium.grave")({ sil = sil, passesMax = math.tointeger(tonumber(passes)) or math.maxinteger, async = async }))
