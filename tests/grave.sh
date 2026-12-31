#!/usr/bin/env bash
# « scriptorium.com grave » sur tests/grave : point fixe, plafond, reprise,
# contrôles et erreurs.
#
#   grave.sh scriptorium.com DOSSIER_DOCUMENT DOSSIER_POLICES [SORTIE]
set -euo pipefail

exe=$(realpath "$1") document=$(realpath "$2") polices=$3 sortie=${4:-}

travail=$(mktemp -d)
trap 'rm -rf "$travail"' EXIT
cp --no-preserve=mode "$document/livre.sil" "$travail/"
mkdir "$travail/fonts"
find -L "$polices" -name 'LinLibertine_R*.otf' -exec cp --no-preserve=mode {} "$travail/fonts/" \;

# attendre CODE MOTIF ARGS... : lance grave, vérifie son code et son message.
attendre () {
  local code=$1 motif=$2 rc=0
  shift 2
  sh "$exe" grave "$@" > "$travail/sortie" 2>&1 || rc=$?
  if [ "$rc" != "$code" ] || ! grep -q -- "$motif" "$travail/sortie"; then
    cat "$travail/sortie"
    echo "grave $* : code $rc (attendu $code, « $motif »)"
    exit 1
  fi
}

sil=$travail/livre.sil
attendre 2 'document introuvable' "$travail/absent.sil"
attendre 2 'option inconnue' --inconnue "$sil"
attendre 1 'pas de point fixe après 1 passes' "$sil" --passes-max 1
rm "$travail/livre.aux" "$travail/sil.etat"
attendre 0 'point fixe en 2 passe' "$sil"
grep -q "^controle	veuves-tourne		0$" "$travail/livre-rapport.tsv"
# Reprise d'une gravure terminée ; état d'un autre contenu : remise à zéro.
attendre 0 'point fixe en 1 passe' "$sil"
echo 'autre' > "$travail/sil.etat"
rm -f "$travail/sil.pointfixe"
attendre 0 'point fixe en 2 passe' "$sil"
# Préchauffage asynchrone à cache froid.
rm -r "$travail/tmp-gabc" "$travail/sil.etat" "$travail/sil.pointfixe"
attendre 0 'async pool: 1 pieces' "$sil" --async
grep -q 'point fixe en 2 passe' "$travail/sortie"

# --sections-paralleles : option acceptée ; 0/1 désactivent (pas d'amorce).
attendre 2 'sections-paralleles doit être un entier' "$sil" --sections-paralleles nope
attendre 0 'point fixe en 1 passe' "$sil" --sections-paralleles 0
! grep -q 'amorçage parallèle' "$travail/sortie" || { echo "sections-paralleles 0 : amorçage lancé à tort"; exit 1; }
attendre 0 'point fixe en 1 passe' "$sil" --sections-paralleles 1
! grep -q 'amorçage parallèle' "$travail/sortie" || { echo "sections-paralleles 1 : amorçage lancé à tort"; exit 1; }
attendre 0 'point fixe en 1 passe' "$sil" --sections-paralleles auto

# Ancien document sans amorce_sections.lua : repli séquentiel silencieux.
mkdir -p "$travail/ancien/packages/monmodele"
cp --no-preserve=mode "$sil" "$travail/ancien/livre.sil"
mkdir "$travail/ancien/fonts"
find -L "$polices" -name 'LinLibertine_R*.otf' -exec cp --no-preserve=mode {} "$travail/ancien/fonts/" \;
attendre 0 'point fixe en 2 passe' "$travail/ancien/livre.sil" --sections-paralleles 3
! grep -q 'amorçage parallèle' "$travail/sortie" || { echo "ancien document : amorçage lancé à tort"; exit 1; }
test ! -e "$travail/ancien/packages/monmodele/amorce_sections.lua"

# Texte d'état : phase sections.
cat > "$travail/test-etat.lua" <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local pages = require("scriptorium.web.pages")
local function eq(a, b)
  if a ~= b then error("attendu: " .. tostring(b) .. " obtenu: " .. tostring(a)) end
end
eq(pages.texte_etat({ etat = "en-cours", phase = "sections", sections_faites = 3, sections_total = 7, passe = 1 }),
  "Gravure en cours : calcul des sections, 3 sur 7…")
eq(pages.texte_etat({ etat = "en-cours", phase = "gravure", passe = 2, page = 5 }),
  "Gravure en cours : passe 2, page 5…")
local grave = require("scriptorium.grave")
local avant = { {id="__tete__", folio="1", len="2"}, {id="A", folio="3", len="4"} }
local apres = { {id="__tete__", folio="1", len="2"}, {id="A", folio="3", len="4"} }
eq(grave.amorce_encore_utile(avant, apres, 10, 100), false) -- stable
local bouge = { {id="__tete__", folio="1", len="2"}, {id="A", folio="5", len="4"} }
eq(grave.amorce_encore_utile(avant, bouge, 10, 100), true) -- débuts changés, amorce rapide
eq(grave.amorce_encore_utile(avant, bouge, 60, 100), false) -- amorce trop lente
eq(grave.amorce_encore_utile(avant, bouge, 50, 100), false) -- moitié: pas strictement inférieur
eq(grave.amorce_encore_utile(avant, avant, 1, 100), false) -- stable même si rapide
print("etat : ok")
FIN
(cd "$travail" && sh "$exe" -i test-etat.lua)

# Décision C (pure) : sections modifiées -> calcul partiel, sinon chemin A.
cat > "$travail/test-sections-modifiees.lua" <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local grave = require("scriptorium.grave")
local function eq(a,b) if a~=b then error(tostring(a).." ~= "..tostring(b)) end end
local function nul(a) if a ~= nil then error("attendu nil, obtenu "..type(a)) end end
local etat = {
  version = 1,
  common = "C",
  sections = {
    { id = "__tete__", empreinte = "__tete__" },
    { id = "s1", empreinte = "e1" },
    { id = "s2", empreinte = "e2" },
  },
}
local ids = { "__tete__", "s1", "s2" }
-- une section modifiée -> elle seule
local t, n = grave.sections_modifiees(etat, ids, "C", { s1 = "e1x", s2 = "e2" })
eq(type(t), "table")
eq(#t, 1); eq(t[1], "s1"); eq(n, 2)
-- commun changé -> chemin A
nul(grave.sections_modifiees(etat, ids, "C2", { s1 = "e1x", s2 = "e2" }))
-- section renommée -> chemin A
nul(grave.sections_modifiees(etat, { "__tete__", "s1", "s2b" }, "C", { s1 = "e1x", s2b = "e2" }))
-- toutes touchées -> chemin A
nul(grave.sections_modifiees(etat, ids, "C", { s1 = "e1x", s2 = "e2x" }))
-- aucune touchée -> chemin A
nul(grave.sections_modifiees(etat, ids, "C", { s1 = "e1", s2 = "e2" }))
print("sections-modifiees : ok")
FIN
(cd "$travail" && sh "$exe" -i test-sections-modifiees.lua)


# Cœurs : fixer/permis tolérants à l'échec, topologie sur faux sysfs, choisir.
cat > "$travail/test-coeurs.lua" <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local coeurs = require("scriptorium.coeurs")
local function eq(a, b, msg)
  if a ~= b then error((msg or "") .. " : attendu " .. tostring(b) .. " obtenu " .. tostring(a)) end
end
local function ok(cond, msg)
  if not cond then error(msg or "échec") end
end

-- permis/fixer : tolérants à l'échec (bac à sable).
local permis, err = coeurs.permis()
if permis then
  ok(type(permis) == "table", "permis rend une table")
  -- fixer pid 0 sur les CPU permis (no-op effectif) ne doit pas planter
  local r, e = coeurs.fixer(0, permis)
  ok(r == true or r == nil, "fixer rend true ou nil")
  if r == nil then ok(type(e) == "string", "fixer en échec rend un message") end
  -- fixer un pid impossible : nil, message (ou true selon le système)
  local r2, e2 = coeurs.fixer(999999999, {0})
  ok(r2 == nil or r2 == true, "fixer pid absent tolérant")
  if r2 == nil then ok(type(e2) == "string") end
end
-- fixer avec mauvais argument : nil, message
local r3, e3 = coeurs.fixer(0, {"x"})
ok(r3 == nil and type(e3) == "string", "fixer refuse un cpu non entier")

-- topologie sur un faux sysfs
local base = "fake-sys"
local function mkdirp(p) assert(unix.makedirs(p)) end
local function w(p, s) local f=io.open(p,"wb") f:write(s) f:close() end
mkdirp(base.."/cpu0/topology"); w(base.."/cpu0/topology/thread_siblings_list", "0,1\n")
mkdirp(base.."/cpu1/topology"); w(base.."/cpu1/topology/thread_siblings_list", "0,1\n")
mkdirp(base.."/cpu2/topology"); w(base.."/cpu2/topology/thread_siblings_list", "2\n")
mkdirp(base.."/cpu3/topology"); w(base.."/cpu3/topology/thread_siblings_list", "3\n")
mkdirp(base.."/cpu4/topology"); w(base.."/cpu4/topology/thread_siblings_list", "4\n")
mkdirp(base.."/cpu5/topology"); w(base.."/cpu5/topology/thread_siblings_list", "5\n")
mkdirp(base.."/cpu0/cpufreq"); w(base.."/cpu0/cpufreq/cpuinfo_max_freq", "4400000\n")
mkdirp(base.."/cpu1/cpufreq"); w(base.."/cpu1/cpufreq/cpuinfo_max_freq", "4400000\n")
mkdirp(base.."/cpu2/cpufreq"); w(base.."/cpu2/cpufreq/cpuinfo_max_freq", "3300000\n")
mkdirp(base.."/cpu3/cpufreq"); w(base.."/cpu3/cpufreq/cpuinfo_max_freq", "3300000\n")
mkdirp(base.."/cpu4/cpufreq"); w(base.."/cpu4/cpufreq/cpuinfo_max_freq", "3300000\n")
mkdirp(base.."/cpu5/cpufreq"); w(base.."/cpu5/cpufreq/cpuinfo_max_freq", "3300000\n")
local topo = coeurs.topologie(base, {0,1,2,3,4,5})
ok(type(topo) == "table", "topologie rend une table")
eq(#topo, 5, "un cpu par cœur physique")
eq(topo[1], 0, "cœur rapide en premier")
local vus = {}
for _, c in ipairs(topo) do vus[c] = true end
ok(vus[0] and vus[2] and vus[3] and vus[4] and vus[5], "un représentant par cœur")
ok(not vus[1], "hyperthread frère exclu")

local topo2 = coeurs.topologie(base, {2,3})
eq(#topo2, 2, "permis restreint")
eq(topo2[1], 2, "ordre stable")

eq(coeurs.topologie("inexistant", {0,1}), nil, "topologie illisible => nil")

-- choisir : cas purs (mesures U300, vitesses relatives, 1.0 = cpu0 seul)
local sections = {}
for i=1,8 do sections[i]=100 end
local v = {
  [1] = {14/14},
  [2] = {14/26, 14/26},        -- même cœur physique
  [3] = {14/28, 14/28, 14/28}, -- rapide + 2 économes, contention
}
eq(coeurs.choisir(v, sections), 3, "contention: 3 meilleur que 1 ou 2")

local v2 = {
  [1] = {1.0},
  [2] = {14/15.5, 14/25}, -- rapide + économe
}
eq(coeurs.choisir(v2, sections), 2, "rapide+économe")

-- à moins de 5 %, plus petit n
local v3 = {
  [1] = {1.0},
  [2] = {0.52, 0.52}, -- ~3.9 % d'écart
}
eq(coeurs.choisir(v3, sections), 1, "5% garde le plus petit")

local v4 = {
  [1] = {1.0},
  [2] = {0.60, 0.60}, -- net
}
eq(coeurs.choisir(v4, sections), 2, "écart net")

eq(coeurs.choisir(nil, sections), nil, "nil")
eq(coeurs.choisir({}, sections), nil, "vide")

-- max_par_memoire sur faux /proc/meminfo
local memf = "fake-meminfo"
w(memf, "MemTotal: 16000000 kB\nMemAvailable: 4900000 kB\n")
eq(coeurs.max_par_memoire(memf), 6, "memoire => 6")
w(memf, "MemAvailable: 700000 kB\n")
eq(coeurs.max_par_memoire(memf), 1, "memoire juste => 1")
w(memf, "MemAvailable: 100000 kB\n")
eq(coeurs.max_par_memoire(memf), 1, "memoire basse => 1")
eq(coeurs.max_par_memoire("absent"), nil, "meminfo absent")

print("coeurs : ok")
FIN
(cd "$travail" && sh "$exe" -i test-coeurs.lua)

# A : faute de saisie -> livre.aux conservé (pas de troncature)
cp "$travail/livre.aux" "$travail/livre.aux.bon"
cp "$travail/livre.sil" "$travail/livre.sil.bon"
sed -i 's/^\\end{document}/\\fauteDeSaisieXYZ\n&/' "$travail/livre.sil"
attendre 1 'SILE a échoué' "$sil"
diff -u "$travail/livre.aux.bon" "$travail/livre.aux" >/dev/null || { echo "aux modifié après faute de saisie"; exit 1; }
cp "$travail/livre.sil.bon" "$travail/livre.sil"

# Contrôle en échec, puis SILE en échec.
printf 'controle\ttitres-orphelins\t\t1\n' > "$travail/livre-rapport.tsv"
attendre 1 'titre(s) orphelin(s)' "$sil"
sed -i 's/^\\end{document}/\\inconnue\n&/' "$sil"
attendre 1 'SILE a échoué à la passe 1' "$sil"


# A/B : reprise de contenu modifié et reprise du calcul parallèle (fonctions pures).
cat > "$travail/test-reprise.lua" <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local grave = require("scriptorium.grave")
local function w(p,s) local f=io.open(p,"wb") f:write(s) f:close() end
local function r(p) local f=io.open(p,"rb") if not f then return nil end local s=f:read("a") f:close() return s end
local function ok(c,m) if not c then error(m or "echec") end end
local function eq(a,b,m) if a~=b then error((m or "").." attendu="..tostring(b).." obtenu="..tostring(a)) end end

-- A : document modifié -> fichiers gardés comme point de départ
assert(unix.makedirs("docA"))
w("docA/livre.sil", "\\begin{document}\nA\n\\end{document}\n")
local ctx = { depart = "docA/livre.sil", sortie = "docA/", preambule = nil }
local rep, autre = grave.preparerEtat(ctx)
eq(rep, false, "premier: reprise")
eq(autre, false, "premier: autre")
w("docA/livre.aux", "AUX1")
w("docA/pieces-mesures.tsv", "MES1")
w("docA/retournements.tsv", "RET1")
w("docA/sil.pointfixe", r("docA/sil.etat"))
local rep2, autre2 = grave.preparerEtat(ctx)
eq(rep2, true, "meme contenu: reprise")
eq(autre2, false, "meme contenu: autre")
eq(r("docA/livre.aux"), "AUX1", "aux garde")
w("docA/livre.sil", "\\begin{document}\nB modifié\n\\end{document}\n")
local rep3, autre3 = grave.preparerEtat(ctx)
eq(rep3, false, "modifie: reprise")
eq(autre3, true, "modifie: autre")
eq(r("docA/livre.aux"), "AUX1", "aux garde apres modif")
eq(r("docA/pieces-mesures.tsv"), "MES1", "mes garde apres modif")
eq(r("docA/retournements.tsv"), "RET1", "ret garde apres modif")

-- A : départ différent -> effacé
assert(unix.makedirs("docA2"))
w("docA2/livre.sil", "\\begin{document}\nX\n\\end{document}\n")
local ctx2 = { depart = "docA2/livre.sil", sortie = "docA2/", preambule = nil }
grave.preparerEtat(ctx2)
w("docA2/livre.aux","A") w("docA2/pieces-mesures.tsv","M") w("docA2/retournements.tsv","R")
w("docA2/autre.sil", "\\begin{document}\nX\n\\end{document}\n")
local ctx2b = { depart = "docA2/autre.sil", sortie = "docA2/", preambule = nil }
local rep4, autre4 = grave.preparerEtat(ctx2b)
eq(rep4, false, "depart change: reprise")
eq(autre4, false, "depart change: autre")
eq(r("docA2/livre.aux"), nil, "aux efface depart change")

-- A : état écrit par le lanceur shell (cksum) -> fichiers gardés
assert(unix.makedirs("docA4"))
w("docA4/livre.sil", "\\begin{document}\nZ\n\\end{document}\n")
local ctx4 = { depart = "docA4/livre.sil", sortie = "docA4/", preambule = nil }
w("docA4/sil.etat", "3856477085 868 docA4/livre.sil\n987697409 1072 docA4/partes/a.sil\n")
w("docA4/livre.aux", "AUX4") w("docA4/retournements.tsv", "RET4")
w("docA4/pieces-mesures.tsv", "MES4")
local rep6, autre6 = grave.preparerEtat(ctx4)
eq(rep6, false, "cksum: reprise")
eq(autre6, true, "cksum: autre")
eq(r("docA4/livre.aux"), "AUX4", "aux garde etat cksum")

-- A : fichiers vides/illisibles -> effacé
assert(unix.makedirs("docA3"))
w("docA3/livre.sil", "\\begin{document}\nY\n\\end{document}\n")
local ctx3 = { depart = "docA3/livre.sil", sortie = "docA3/", preambule = nil }
grave.preparerEtat(ctx3)
w("docA3/livre.aux", "")
w("docA3/pieces-mesures.tsv", "M")
w("docA3/retournements.tsv", "R")
w("docA3/livre.sil", "\\begin{document}\nY2\n\\end{document}\n")
local rep5, autre5 = grave.preparerEtat(ctx3)
eq(rep5, false, "vide: reprise")
eq(autre5, false, "vide: autre")
eq(r("docA3/livre.aux"), nil, "aux efface si vide")

-- B : empreinte différente -> rien de repris
assert(unix.makedirs("docB"))
local ctxB = { depart="docB/livre.sil", sortie="docB/", preambule=nil, racine="docB" }
w("docB/livre.sil","\\begin{document}\nB\n\\end{document}\n")
w("docB/livre.aux","aux") w("docB/pieces-mesures.tsv","mes") w("docB/retournements.tsv","ret")
grave.ecrire_manifeste_reprise(ctxB, "empreinte-bidon")
eq(grave.lire_manifeste_reprise(ctxB), "empreinte-bidon", "manifeste lu")
local globale = grave.empreinte_amorce_globale(ctxB)
ok(globale ~= "empreinte-bidon", "globale différente")
if grave.lire_manifeste_reprise(ctxB) ~= globale then
  grave.supprimer_reprise_sections(ctxB)
end
eq(grave.lire_manifeste_reprise(ctxB), nil, "manifeste supprimé si différent")

-- B : section incomplète -> refaite ; complète -> réutilisable
local dir = "docB2/.tmp/amorce-sections"
assert(unix.makedirs(dir .. "/sec1"))
assert(unix.makedirs("docB2"))
local ctxB2 = { depart="docB2/livre.sil", sortie="docB2/", preambule=nil, racine="docB2" }
w("docB2/livre.sil","\\begin{document}\nB2\n\\end{document}\n")
w("docB2/livre.aux","aux") w("docB2/pieces-mesures.tsv","mes") w("docB2/retournements.tsv","ret")
local globale2 = grave.empreinte_amorce_globale(ctxB2)
local sec = { id="sec1", folio=1, len=2 }
eq(grave.section_ok(dir, sec, globale2), false, "pas de .ok")
w(dir .. "/sec1/resultat.txt", "ok")
grave.marquer_section_ok(dir, sec, globale2)
eq(grave.section_ok(dir, sec, globale2), true, "section ok")
eq(grave.section_ok(dir, sec, "autre"), false, "globale différente")
local sec2b = { id="sec1", folio=2, len=2 }
eq(grave.section_ok(dir, sec2b, globale2), false, "folio différent")
assert(unix.makedirs(dir .. "/sec2"))
w(dir .. "/sec2/partial.txt", "x")
local sec3 = { id="sec2", folio=1, len=1 }
eq(grave.section_ok(dir, sec3, globale2), false, "incomplète")

-- arrêt puis relance après modification -> repli à froid encore possible
assert(unix.makedirs("docA4"))
w("docA4/livre.sil", "\\begin{document}\nV1\n\\end{document}\n")
local ctx4 = { depart = "docA4/livre.sil", sortie = "docA4/", preambule = nil }
grave.preparerEtat(ctx4)
w("docA4/livre.aux","A1") w("docA4/pieces-mesures.tsv","M1") w("docA4/retournements.tsv","R1")
w("docA4/sil.pointfixe", r("docA4/sil.etat"))
w("docA4/livre.sil", "\\begin{document}\nV2\n\\end{document}\n")
local r1,a1 = grave.preparerEtat(ctx4)
eq(r1,false,"modif1 reprise") eq(a1,true,"modif1 autre")
local r2,a2 = grave.preparerEtat(ctx4)
eq(r2,false,"modif2 reprise") eq(a2,true,"modif2 autre apres arret")
eq(r("docA4/livre.aux"),"A1","aux garde apres arret")

-- marque de cache indépendante du contenu
w("docA4/sil.cache-ok", "sile-gabc rev-test\n")
w("docA4/livre.sil", "\\begin{document}\nV3\n\\end{document}\n")
eq(r("docA4/sil.cache-ok"), "sile-gabc rev-test\n", "marque stable")
print("reprise : ok")
FIN
(cd "$travail" && sh "$exe" -i test-reprise.lua)

# A : échec après reprise d'un contenu différent -> une seule reprise à froid.
cat > "$travail/test-reprise-froid.lua" <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local grave = require("scriptorium.grave")
local function w(p,s) local f=io.open(p,"wb") f:write(s) f:close() end
local function r(p) local f=io.open(p,"rb") if not f then return nil end local s=f:read("a") f:close() return s end
local function ok(c,m) if not c then error(m or "echec") end end
local function eq(a,b,m) if a~=b then error((m or "").." attendu="..tostring(b).." obtenu="..tostring(a)) end end

local dir = unix.getcwd() .. "/doc-reprise"
assert(unix.makedirs(dir .. "/.home"))
assert(unix.makedirs(dir .. "/.cache"))
assert(unix.makedirs(dir .. "/.tmp"))
w(dir .. "/livre.sil", "\\begin[papersize=a5,class=plain]{document}\nA\n\\end{document}\n")
w(dir .. "/sil.etat", "sha256 " .. string.rep("0",64) .. " livre.sil\n")
w(dir .. "/livre.aux", "aux ancien\n")
w(dir .. "/pieces-mesures.tsv", "mes ancien\n")
w(dir .. "/retournements.tsv", "ret ancien\n")

local fake = dir .. "/fake.sh"
w(fake, "#!/bin/sh\necho FAIL >> " .. dir .. "/appels\necho '! erreur' >&2\nexit 1\n")
unix.chmod(fake, 493)

local cwd = unix.getcwd()
local old_exe = SCRIPTORIUM_EXE
SCRIPTORIUM_EXE = fake
local err_r, err_w = assert(unix.pipe())
local saved_err = unix.dup(2)
unix.dup(err_w, 2)
unix.close(err_w)

local pid = assert(unix.fork())
if pid == 0 then
  unix.close(err_r)
  local code = grave({ sil = dir .. "/livre.sil", passesMax = 2, async = false, sectionsParalleles = 0 })
  io.stderr:flush()
  unix.exit(code or 1)
end
unix.close(err_w)
local _, status = unix.wait(pid)
local code = unix.WIFEXITED(status) and unix.WEXITSTATUS(status) or -1
unix.dup(saved_err, 2)
unix.close(saved_err)
local chunks = {}
while true do
  local d = unix.read(err_r)
  if not d or d == "" then break end
  chunks[#chunks+1] = d
end
unix.close(err_r)
unix.chdir(cwd)
SCRIPTORIUM_EXE = old_exe

local err = table.concat(chunks)
eq(code, 1, "code")
ok(err:match("nouvelle tentative à froid"), "message reprise à froid: " .. err)
local _, n = err:gsub("nouvelle tentative à froid", "")
eq(n, 1, "une seule reprise")
local appels = r(dir .. "/appels") or ""
local _, na = appels:gsub("FAIL", "")
eq(na, 2, "deux appels sile")
print("reprise-froid : ok")
FIN
(cd "$travail" && sh "$exe" -i test-reprise-froid.lua)

# Amorçage parallèle : chaque processus reçoit, sous les noms que lit le paquet
# du document, sa section, son folio et la passe.
cat > "$travail/test-amorce-env.lua" <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local grave = require("scriptorium.grave")
local function w(p,s) local f=assert(io.open(p,"wb")) f:write(s) f:close() end
local function r(p) local f=io.open(p,"rb") if not f then return nil end local s=f:read("a") f:close() return s end
local function eq(a,b,m) if a~=b then error((m or "").." attendu="..tostring(b).." obtenu="..tostring(a)) end end

local dir = unix.getcwd() .. "/doc-amorce"
assert(unix.makedirs(dir .. "/paquet"))
w(dir .. "/livre.sil", "\\begin{document}\nA\n\\end{document}\n")
w(dir .. "/livre.aux", "return {}\n")
w(dir .. "/paquet/amorce_sections.lua", "-- fusion factice\n")
local faux = dir .. "/faux.sh"
w(faux, "#!/bin/sh\necho \"$GRADUALE_SECTION_CIBLE $GRADUALE_SECTION_FOLIO $GRADUALE_PASSE\" > "
  .. dir .. "/recu-$GRADUALE_SECTION_CIBLE\n")
unix.chmod(faux, 493)

local ancien = SCRIPTORIUM_EXE
SCRIPTORIUM_EXE = faux
local sections = { { id = "s1", folio = 3, len = 2 }, { id = "s2", folio = 17, len = 1 } }
local ctx = { depart = dir .. "/livre.sil", sil = "livre.sil", sortie = dir .. "/", racine = dir,
  depot = { paquet_sile = dir .. "/paquet" } }
local res = grave.amorce_sections(ctx, 2, { n = 2 }, sections)
SCRIPTORIUM_EXE = ancien
eq(res, "ok", "amorce")
eq(r(dir .. "/recu-s1"), "s1 3 2\n", "section 1")
eq(r(dir .. "/recu-s2"), "s2 17 2\n", "section 2")
print("amorce-env : ok")
FIN
(cd "$travail" && sh "$exe" -i test-amorce-env.lua)

# Inclusions : liste, commentaires, guillemets, options, cycle, manquant,
# préambule, enveloppe et chemins valides (dont lien symbolique sortant).
mkdir -p "$travail/incl/partes" "$travail/dehors"
printf 'x\n' > "$travail/incl/partes/a.sil"
printf 'secret\n' > "$travail/dehors/x.sil"
ln -s "$travail/dehors/x.sil" "$travail/incl/sortant.sil"
ln -s "$travail/incl/partes/a.sil" "$travail/incl/dedans.sil"
cat > "$travail/test-inclusions.lua" <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local I = require("scriptorium.inclusions")
local function eq (a, b, message)
  if a ~= b then
    error((message or "") .. " : " .. tostring(a) .. " ~= " .. tostring(b))
  end
end
local texte = table.concat({
  "% \\include[src=comment.sil]% ignoré",
  "\\include[src=partes/a.sil]% A",
  '  \\include[format=sil, src="partes/b.sil"] %  B espaces',
  "\\include[src='partes/c.sil']",
  "\\includegraphics{x.png}",
  "Texte % \\include[src=x.sil]",
  "\\include[src=partes/d.sil, autobreak=true]% D",
  "%{ commentaire",
  "\\include[src=bloc.sil]",
  "%}",
}, "\n")
local l = I.lister(texte)
eq(#l, 4, "nombre d'inclusions")
eq(l[1].chemin, "partes/a.sil"); eq(l[1].titre, "A"); eq(l[1].ligne, 2)
eq(l[2].chemin, "partes/b.sil"); eq(l[2].titre, "B espaces"); eq(l[2].ligne, 3)
eq(l[3].chemin, "partes/c.sil"); eq(l[3].titre, nil); eq(l[3].ligne, 4)
eq(l[4].chemin, "partes/d.sil"); eq(l[4].titre, "D"); eq(l[4].ligne, 7)
local fichiers = {
  ["livre.sil"] = '\\include[src=a.sil]% A\n\\include[src=b.sil]% B\n\\include[src=absent.sil]% Absent\n',
  ["a.sil"] = '\\include[src=commun.sil]\n\\include[src=livre.sil]% cycle\n',
  ["b.sil"] = '\\include[src=commun.sil]\n',
  ["commun.sil"] = 'x\n',
}
local r = I.parcourir("livre.sil", function (p) return fichiers[p] end)
eq(table.concat(r.ordre, ","), "livre.sil,a.sil,commun.sil,b.sil", "ordre du parcours")
eq(#r.manquants, 1, "nombre de manquants")
eq(r.manquants[1].chemin, "absent.sil"); eq(r.manquants[1].depuis, "livre.sil")
eq(r.manquants[1].ligne, 3)
eq(#r.cycles, 1, "nombre de cycles")
eq(r.cycles[1].chemin, "livre.sil"); eq(r.cycles[1].depuis, "a.sil")
eq(r.cycles[1].ligne, 2)
local maitre = "% commentaire\n\\begin[papersize=a5,class=plain]{document}\n"
  .. "\\use[module=packages.scriptorium, forma=profils/lutrin.lua]\n"
  .. "\\use[module=packages.color]\n\\tabula{}\n\\include[src=partes/a.sil]\n\\end{document}\n"
local pre = I.preamble(maitre)
eq(pre, "% commentaire\n\\begin[papersize=a5,class=plain]{document}\n"
  .. "\\use[module=packages.scriptorium, forma=profils/lutrin.lua]\n"
  .. "\\use[module=packages.color]\n", "préambule")
local env = I.enveloppe(pre, "partes/a.sil", "gravures/proprium-de-tempore/Adv1")
eq(env:find("\\use[module=packages.scriptorium, forma=profils/lutrin.lua, "
  .. "exitus=gravures/proprium-de-tempore/Adv1]", 1, true) ~= nil, true, "exitus ajouté")
eq(env:find("\\include[src=partes/a.sil]", 1, true) ~= nil, true, "include de l'enveloppe")
eq(env:match("\\end{document}\n$") ~= nil, true, "fin de l'enveloppe")
local env2 = I.enveloppe("\\begin{document}\n\\use[module=packages.gabc]\n", "x.sil", "g/x")
eq(env2:find("exitus", 1, true), nil, "pas d'exitus sans packages.scriptorium")
local env3 = I.enveloppe("\\begin{document}\n\\use[module=packages.monmodele, forma=profils/lutrin.lua]\n",
  "x.sil", "g/x", nil, "packages.monmodele")
eq(env3:find("\\use[module=packages.monmodele, forma=profils/lutrin.lua, exitus=g/x]", 1, true) ~= nil,
  true, "exitus sur un module de paquet personnalisé")
eq(I.nom_paquet_document("."), nil, "aucun paquet dans un dossier sans packages")
-- Détection du paquet d'un document (hors gabc)
local dossier_paquet = "doc-paquet"
assert(unix.makedirs(dossier_paquet .. "/packages/gabc"))
assert(unix.makedirs(dossier_paquet .. "/packages/monmodele"))
local f = assert(io.open(dossier_paquet .. "/packages/monmodele/init.lua", "w"))
f:write("return {}\n")
f:close()
eq(I.nom_paquet_document(dossier_paquet), "monmodele", "paquet détecté")
eq(I.module_paquet_document(dossier_paquet), "packages.monmodele", "module détecté")
eq(I.chemin_valide("incl", "partes/a.sil"), true, "chemin valide")
eq(I.chemin_valide("incl", "partes/absent.sil"), true, "absent mais dans le dossier")
eq(I.chemin_valide("incl", "dedans.sil"), true, "lien interne admis")
eq(I.chemin_valide("incl", "../x.sil"), false, ".. refusé")
eq(I.chemin_valide("incl", "partes/../x.sil"), false, ".. au milieu refusé")
eq(I.chemin_valide("incl", "/etc/x.sil"), false, "absolu refusé")
eq(I.chemin_valide("incl", ".cache/a.sil"), false, "point initial refusé")
eq(I.chemin_valide("incl", "partes/a.txt"), false, "extension refusée")
eq(I.chemin_valide("incl", "sortant.sil"), false, "lien sortant refusé")
local hacher = function (s) return s end
local h1 = I.empreinte("livre.sil", function (p) return fichiers[p] end, hacher)
fichiers["commun.sil"] = "y\n"
local h2 = I.empreinte("livre.sil", function (p) return fichiers[p] end, hacher)
if h1 == h2 then error("empreinte du maître inchangée après modification du fragment") end
eq(I.empreinte("commun.sil", function (p) return fichiers[p] end, hacher), "y\n",
  "empreinte simple")
fichiers["partes/chant.sil"] = "\\cantus{gabc/x.gabc}% Introitus : X\n"
fichiers["gabc/x.gabc"] = "(c4) Al(g)le(lu)ia.(g) (::)\n"
local cantus = I.cantus(fichiers["partes/chant.sil"])
eq(#cantus, 1, "un cantus")
eq(cantus[1].source, "gabc/x.gabc", "source du cantus")
local g1 = I.empreinte("partes/chant.sil", function (p) return fichiers[p] end, hacher)
fichiers["gabc/x.gabc"] = "(c4) Al(g)le(lu)ia.(g) (::)\n% modifié\n"
local g2 = I.empreinte("partes/chant.sil", function (p) return fichiers[p] end, hacher)
if g1 == g2 then error("empreinte inchangée après modification du GABC") end
io.write("inclusions : réussi\n")
FIN
(cd "$travail" && sh "$exe" -i test-inclusions.lua)

# Gravure d'un fragment : enveloppe temporaire à la racine, sorties dans
# gravures/jour/, état couvrant le fragment, sorties du maître intactes.
mkdir -p "$travail/partie/packages/monmodele" "$travail/partie/partes/jour" "$travail/partie/fonts"
cp -r --no-preserve=mode "$travail/fonts/." "$travail/partie/fonts/"
cat > "$travail/partie/livre.sil" <<'FIN'
\begin[papersize=a6,class=plain]{document}
\use[module=packages.gabc]
\include[src=partes/jour.sil]% Jour unique
\end{document}
FIN
cat > "$travail/partie/partes/jour.sil" <<'FIN'
Ad te levávi ánimam meam ℣.
\lua{ local f = assert(io.open("gravures/jour/livre.aux", "w")) f:write("return {}") f:close() }
FIN
printf 'maître aux\n' > "$travail/partie/livre.aux"
printf 'maître état\n' > "$travail/partie/sil.etat"
printf 'maître pdf\n' > "$travail/partie/livre.pdf"
printf 'maître journal\n' > "$travail/partie/livre-sile.log"
partie_grave () {
  local code=$1 motif=$2 rc=0
  shift 2
  (cd "$travail/partie" && sh "$exe" grave "$@") > "$travail/sortie-partie" 2>&1 || rc=$?
  if [ "$rc" != "$code" ] || ! grep -q -- "$motif" "$travail/sortie-partie"; then
    cat "$travail/sortie-partie"
    echo "grave partie $* : code $rc (attendu $code, « $motif »)"
    exit 1
  fi
}
partie_grave 0 'point fixe en 2 passe' partes/jour.sil
test -f "$travail/partie/gravures/jour/jour.pdf"
head -c 5 "$travail/partie/gravures/jour/jour.pdf" | grep -q '%PDF-'
grep -q '^sha256 ' "$travail/partie/gravures/jour/sil.etat"
test -f "$travail/partie/gravures/jour/livre.aux"
test -f "$travail/partie/gravures/jour/livre-sile.log"
[ -z "$(find "$travail/partie" -maxdepth 1 -name '.partie-*.sil')" ] ||
  { echo "grave partie : enveloppe temporaire laissée"; exit 1; }
grep -qx 'maître aux' "$travail/partie/livre.aux"
grep -qx 'maître état' "$travail/partie/sil.etat"
grep -qx 'maître pdf' "$travail/partie/livre.pdf"
grep -qx 'maître journal' "$travail/partie/livre-sile.log"
etat_partie=$(cat "$travail/partie/gravures/jour/sil.etat")
partie_grave 0 'point fixe en 1 passe' partes/jour.sil
printf '%% modification du fragment\n' >> "$travail/partie/partes/jour.sil"
partie_grave 0 'point fixe en 2 passe' partes/jour.sil
[ "$etat_partie" != "$(cat "$travail/partie/gravures/jour/sil.etat")" ] ||
  { echo "grave partie : sil.etat inchangé après modification du fragment"; exit 1; }
grep -qx 'maître aux' "$travail/partie/livre.aux"
grep -qx 'maître pdf' "$travail/partie/livre.pdf"

if [ -n "$sortie" ]; then
  mkdir -p "$sortie"
  cp "$travail/livre.pdf" "$sortie/"
fi
echo "grave : réussi"
