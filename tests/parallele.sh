#!/usr/bin/env bash
# Gravures simultanées du serveur web : jusqu'à N (3 par défaut), y compris
# plusieurs fragments et le maître d'un même document, refus au-delà, arrêt
# ciblé et arrêt de tout par /quitter.
#
#   parallele.sh scriptorium.com MODELE LIBERTINE EB_GARAMOND
set -euo pipefail
set -E
trap 'echo "parallele : ligne $LINENO : $BASH_COMMAND" >&2' ERR

exe=$(realpath "$1") depot=$(realpath "$2") polices=$3 garamond=$4

travail=$(mktemp -d)
serveur=
finir () {
  if [ -n "$serveur" ]; then kill "$serveur" 2>/dev/null || true; fi
  if [ -n "$serveur" ]; then wait "$serveur" 2>/dev/null || true; fi
  rm -rf "$travail"
}
trap finir EXIT
cd "$travail"
# Dossier du modèle : si la source n'est pas déjà un modèle avec manifeste, on
# assemble ici un modèle sans données à partir de son paquet SILE et de son
# générateur Lua compilé (build/ ou src/) ; les données sont copiées à part
# dans donnees/.
if [ -f "$depot/manifeste.json" ]; then
  dossier_modele=$depot
else
  dossier_modele="$travail/modele"
  mkdir -p "$dossier_modele/src" "$dossier_modele/sile/packages"
  paquet=
  for d in "$depot"/sile/packages/*; do
    [ -d "$d" ] || continue
    [ "${d##*/}" = gabc ] && continue
    paquet=${d##*/}
    break
  done
  [ -n "$paquet" ] || { echo "parallele : paquet SILE du modèle introuvable sous $depot/sile/packages" >&2; exit 1; }
  cp -r --no-preserve=mode "$depot/sile/packages/$paquet" "$dossier_modele/sile/packages/$paquet"
  for f in "$depot"/build/*.lua "$depot"/src/*.lua; do
    [ -f "$f" ] || continue
    cp --no-preserve=mode "$f" "$dossier_modele/src/${f##*/}"
  done
  [ -f "$dossier_modele/src/livre.lua" ] || { echo "parallele : générateur Lua du modèle introuvable (build/livre.lua ou src/livre.lua)" >&2; exit 1; }
  cat > "$dossier_modele/manifeste.json" <<FIN
{"generateur":"src/livre.lua","paquet_sile":"sile/packages/$paquet","module_sile":"packages.$paquet","donnees_requises":["cache","ordo","profils","ressources"]}
FIN
fi
mkdir donnees donnees/polices
for d in cache ordo profils ressources; do
  cp -rL --no-preserve=mode "$depot/$d" donnees/
done
for f in LinLibertine_R LinLibertine_RI LinLibertine_RB LinLibertine_RBI; do
  find -L "$polices" -name "$f.otf" -exec cp --no-preserve=mode {} donnees/polices/ \; -quit
done
find -L "$garamond" -name EBGaramond12-Regular.otf -exec \
  cp --no-preserve=mode {} donnees/polices/EBGaramond-Regular.otf \; -quit
if [ -d "$depot/polices" ]; then
  cp -rL --no-preserve=mode "$depot/polices/." donnees/polices/
fi

echec () {
  echo "parallele : $*"
  cat serveur.log message 2>/dev/null | tail -n 40
  exit 1
}

donnees_web=donnees
demarrer () {
  local i
  for _ in 1 2 3 4 5; do
    port=$((30000 + RANDOM % 20000))
    # Dans son propre groupe : à l'arrêt, redbean signale tout son groupe.
    set -m
    sh "$exe" web --sans-navigateur --donnees "$donnees_web" --modele "$dossier_modele" --port "$port" "$@" > serveur.log 2>&1 &
    serveur=$!
    set +m
    for i in $(seq 100); do
      url=http://127.0.0.1:$port
      if grep -q "^scriptorium : $url/" serveur.log; then return; fi
      kill -0 "$serveur" 2>/dev/null || break
      sleep 0.1
    done
  done
  echec "serveur non démarré"
}

arreter_serveur () {
  kill "$serveur"
  wait "$serveur" 2>/dev/null || true
  serveur=
}

obtenir () {
  local attendu=$1 chemin=$2 code
  shift 2
  code=$(curl -s --max-time 30 -o message -w '%{http_code}' "$@" "$url$chemin")
  [ "$code" = "$attendu" ] || echec "$chemin $* : code $code (attendu $attendu)"
}
poster () {
  local attendu=$1 chemin=$2
  shift 2
  obtenir "$attendu" "$chemin" -H "Origin: $url" "$@"
}
contient () {
  grep -q -- "$1" message || echec "« $1 » absent de la réponse"
}

dossier_etat () {
  local nom=$1 partie=${2:-}
  if [ -n "$partie" ]; then
    local rel=${partie#partes/}
    rel=${rel%.sil}
    echo "$donnees_web/documents/$nom/livre/gravures/$rel"
  else
    echo "$donnees_web/documents/$nom"
  fi
}
etat_de () {
  sed -n 's/.*"etat":"\([^"]*\)".*/\1/p' "$(dossier_etat "$1" "${2:-}")/etat.json" 2>/dev/null || true
}
attendre_etat () {
  local nom=$1 partie attendu i etat
  if [ $# -ge 3 ]; then partie=$2; attendu=$3; else partie=""; attendu=$2; fi
  for i in $(seq 1200); do
    etat=$(etat_de "$nom" "$partie")
    [ "$etat" = "$attendu" ] && return 0
    [ "$etat" = "en-cours" ] || [ "$etat" = "$attendu" ] ||
      { tail -n 20 "$(dossier_etat "$nom" "$partie")/gravure.log" 2>/dev/null || true
        echec "$nom ${partie:-maître} : état $etat, attendu $attendu"; }
    sleep 0.2
  done
  echec "$nom ${partie:-maître} : état $(etat_de "$nom" "$partie"), attendu $attendu"
}
attendre_en_cours () {
  local nom=$1 partie=${2:-} i
  for i in $(seq 150); do
    [ "$(etat_de "$nom" "$partie")" = "en-cours" ] &&
      [ -f "$(dossier_etat "$nom" "$partie")/.verrou-gravure" ] && return 0
    sleep 0.1
  done
  echec "$nom ${partie:-maître} : gravure non démarrée (état $(etat_de "$nom" "$partie"))"
}
attendre_trois_en_cours () {
  local i
  for i in $(seq 150); do
    if [ "$(etat_de lent "$frag1")" = en-cours ] &&
       [ "$(etat_de lent "$frag2")" = en-cours ] &&
       [ "$(etat_de lent)" = en-cours ]; then
      return 0
    fi
    sleep 0.1
  done
  echec "les trois gravures de lent ne tournent pas en parallèle : " \
    "$(etat_de lent "$frag1") / $(etat_de lent "$frag2") / $(etat_de lent)"
}
aucune_gravure () {
  local i
  for i in $(seq 100); do
    grep -al "$travail" /proc/[0-9]*/cmdline 2>/dev/null |
      xargs -r grep -al -e web-gravure -e livre.sil 2>/dev/null | grep -q . || return 0
    sleep 0.2
  done
  echec "processus de gravure restants"
}

# Un document à modèle long : deux jours de cinq chants chacun, répétés 150 fois.
cat > grossir.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local contenu = f:read("a")
f:close()
local lignes = {}
for l in contenu:gmatch("[^\n]+") do lignes[#lignes + 1] = l end
local cantus, premier, dernier
for i, l in ipairs(lignes) do
  if l:match("^\\cantus") then
    cantus = cantus or {}
    cantus[#cantus + 1] = l
    premier = premier or i
    dernier = i
  end
end
assert(premier, "aucun cantus dans " .. arg[1])
local r = {}
for i = 1, premier - 1 do r[#r + 1] = lignes[i] end
for tour = 1, (tonumber(arg[3]) or 150) do
  for _, c in ipairs(cantus) do r[#r + 1] = c end
end
for i = dernier + 1, #lignes do r[#r + 1] = lignes[i] end
local out = assert(io.open(arg[2], "wb"))
out:write(table.concat(r, "\n"), "\n")
out:close()
FIN

demarrer

poster 303 /documents -d nom=lent -d profil=manuel
poster 303 '/doc?nom=lent' -d profil=manuel -d mode=jours -d jour=Adv1 -d jour=Adv2 -d creer=1
frag1=partes/proprium-de-tempore/tempus-adventus/Adv1.sil
frag2=partes/proprium-de-tempore/tempus-adventus/Adv2.sil
base=$donnees_web/documents/lent/livre
for frag in "$frag1" "$frag2"; do
  sh "$exe" -i grossir.lua "$base/$frag" "$base/$frag" 150
done
poster 303 '/dupliquer?nom=lent' -d ''
poster 303 '/dupliquer?nom=lent' -d ''
for copie in lent-copie lent-copie-2; do
  [ -d "$donnees_web/documents/$copie/livre" ] || echec "copie $copie absente"
done
poster 303 '/renommer?nom=lent-copie-2' --data-urlencode 'titre=Lent trois'

# Option et validation.
sh "$exe" web --help | grep -q -- '--gravures N' || echec "--gravures absent de l'aide"
for mauvais in 0 -1 abc 1.5 ''; do
  if sh "$exe" web --gravures="$mauvais" --sans-navigateur --port 1 \
      --donnees "$donnees_web" > option.log 2>&1; then
    echec "--gravures=$mauvais accepté"
  fi
  grep -q -- '--gravures attend un entier' option.log ||
    echec "message d'erreur absent pour --gravures=$mauvais"
done

# Places globales : les fichiers .verrou-1…N sont ignorés comme contenu.
mkdir -p "$travail/verrou-seul"
touch "$travail/verrou-seul/.verrou-1"
cat > verifier-depot.lua <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local depot = require("scriptorium.depot")(arg[1] .. "/")
local ok, err = pcall(function ()
  return depot.verifier({ racine = arg[1] .. "/", sortie = arg[2] })
end)
assert(ok and err == nil, tostring(err))
FIN
sh "$exe" -i verifier-depot.lua "$donnees_web" "$travail/verrou-seul"

# Deux fragments du même document, puis son maître : trois gravures en parallèle.
poster 303 "/graver?nom=lent&partie=$frag1" -d ''
poster 303 "/graver?nom=lent&partie=$frag2" -d ''
attendre_en_cours lent "$frag1"
attendre_en_cours lent "$frag2"
poster 303 '/graver?nom=lent' -d ''
attendre_trois_en_cours
[ "$(ls "$donnees_web/documents/.verrou-"* 2>/dev/null | wc -l)" = 3 ] ||
  echec "places globales .verrou-1…3 absentes"

# Quatrième gravure refusée, avec le message attendu.
poster 409 '/graver?nom=lent-copie' -d ''
contient 'Trois gravures sont déjà en cours'
# Un POST /doc avec gravure pendant ce temps enregistre quand même le texte.
cp "$donnees_web/documents/lent-copie/livre/livre.sil" pendant-plein.sil
poster 409 '/doc?nom=lent-copie' --data-urlencode 'source@pendant-plein.sil' -d graver=1
contient 'Texte enregistré'
contient 'Trois gravures sont déjà en cours'
cmp pendant-plein.sil "$donnees_web/documents/lent-copie/livre/livre.sil" ||
  echec "texte modifié pendant une autre gravure"

# /quitter non confirmé : liste les gravures concernées, sans rien arrêter.
poster 200 /quitter -d ''
contient '« lent » (3 gravures)'
contient 'Arrêter la gravure et quitter'
[ "$(etat_de lent "$frag1")" = en-cours ] &&
[ "$(etat_de lent "$frag2")" = en-cours ] &&
[ "$(etat_de lent)" = en-cours ] || echec "gravures arrêtées sans confirmation"

# /arreter ciblé : seul le fragment demandé s'arrête.
poster 303 "/arreter?nom=lent&partie=$frag1" -d ''
attendre_etat lent "$frag1" arrete
sleep 0.5
[ "$(etat_de lent "$frag2")" = en-cours ] || echec "l'autre fragment a été arrêté"
[ "$(etat_de lent)" = en-cours ] || echec "le maître a été arrêté"
attendre_etat lent "$frag2" fini
attendre_etat lent fini
aucune_gravure

# Trois documents en parallèle ; /quitter toutes les arrête.
poster 303 '/graver?nom=lent' -d ''
poster 303 '/graver?nom=lent-copie' -d ''
poster 303 '/graver?nom=lent-copie-2' -d ''
for i in $(seq 150); do
  if [ "$(etat_de lent)" = en-cours ] &&
     [ "$(etat_de lent-copie)" = en-cours ] &&
     [ "$(etat_de lent-copie-2)" = en-cours ]; then break; fi
  sleep 0.1
done
[ "$(etat_de lent)" = en-cours ] &&
[ "$(etat_de lent-copie)" = en-cours ] &&
[ "$(etat_de lent-copie-2)" = en-cours ] || echec "trois documents non parallèles"
poster 409 "/graver?nom=lent&partie=$frag1" -d ''
contient 'Trois gravures sont déjà en cours'
poster 200 /quitter -d ''
contient '« lent »'
contient '« lent (copie) »'
contient '« Lent trois »'
contient 'Arrêter la gravure et quitter'
poster 200 /quitter -d confirme=1
attendre_etat lent arrete
attendre_etat lent-copie arrete
attendre_etat lent-copie-2 arrete
aucune_gravure
[ ! -e /proc/$serveur/stat ] || echec "serveur encore vivant après /quitter"
serveur=

# Option --gravures=2 : deux gravures, refus à la troisième.
demarrer --gravures=2
poster 303 '/graver?nom=lent' -d ''
poster 303 '/graver?nom=lent-copie' -d ''
for i in $(seq 150); do
  [ "$(etat_de lent)" = en-cours ] && [ "$(etat_de lent-copie)" = en-cours ] && break
  sleep 0.1
done
[ "$(etat_de lent)" = en-cours ] && [ "$(etat_de lent-copie)" = en-cours ] ||
  echec "deux gravures non parallèles avec --gravures=2"
poster 409 '/graver?nom=lent-copie-2' -d ''
contient 'Deux gravures sont déjà en cours'
poster 200 /quitter -d confirme=1
attendre_etat lent arrete
attendre_etat lent-copie arrete
aucune_gravure

echo "parallele : toutes les vérifications ont réussi"
