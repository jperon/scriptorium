#!/usr/bin/env bash
# « scriptorium.com web » : serveur sur un port libre, document d'un seul jour
# gravé jusqu'au bout, pièces exclues, arrêt, interruption, refus ; les données
# d'origine ne changent pas.
#
#   web.sh scriptorium.com MODELE LIBERTINE EB_GARAMOND
set -euo pipefail
set -E
trap 'echo "web : ligne $LINENO : $BASH_COMMAND" >&2' ERR

exe=$(realpath "$1") depot=$(realpath "$2") polices=$3 garamond=$4
ici=$(cd "$(dirname "$0")" && pwd)

travail=$(mktemp -d)
serveur=
serveur_precedent=
temoin=
finir () {
  if [ -n "$serveur" ]; then kill "$serveur" 2>/dev/null || true; fi
  if [ -n "$serveur_precedent" ]; then kill "$serveur_precedent" 2>/dev/null || true; fi
  if [ -n "$temoin" ]; then kill "$temoin" 2>/dev/null || true; fi
  if [ -n "$serveur" ] || [ -n "$serveur_precedent" ] || [ -n "$temoin" ]; then
    wait 2>/dev/null || true
  fi
  rm -rf "$travail"
}
trap finir EXIT
cd "$travail"
# Dossier du modèle sans données : si la source est un modèle avec manifeste,
# on en reprend le paquet SILE et le générateur Lua ; sinon on assemble le
# paquet SILE et le générateur Lua compilé (build/ ou src/). Les données sont
# copiées à part dans donnees/, ce qui permet aussi d'essayer l'interface sans
# données.
dossier_modele="$travail/modele"
mkdir -p "$dossier_modele"
if [ -f "$depot/manifeste.json" ]; then
  paquet_rel=$(sed -n 's/.*"paquet_sile"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$depot/manifeste.json" | head -n 1)
  generateur_rel=$(sed -n 's/.*"generateur"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$depot/manifeste.json" | head -n 1)
  module_sile_modele=$(sed -n 's/.*"module_sile"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$depot/manifeste.json" | head -n 1)
  [ -n "$module_sile_modele" ] || module_sile_modele=packages.scriptorium
  [ -n "$paquet_rel" ] && [ -n "$generateur_rel" ] || {
    echo "web : manifeste du modèle incomplet sous $depot" >&2; exit 1; }
  mkdir -p "$dossier_modele/$(dirname "$paquet_rel")" "$dossier_modele/$(dirname "$generateur_rel")"
  cp -r --no-preserve=mode "$depot/$paquet_rel" "$dossier_modele/$paquet_rel"
  for f in "$(dirname "$depot/$generateur_rel")"/*.lua; do
    [ -f "$f" ] || continue
    cp --no-preserve=mode "$f" "$dossier_modele/$(dirname "$generateur_rel")/${f##*/}"
  done
  cat > "$dossier_modele/manifeste.json" <<FIN
{"generateur":"$generateur_rel","paquet_sile":"$paquet_rel","module_sile":"$module_sile_modele","donnees_requises":["cache","ordo","profils","ressources"]}
FIN
  src_generateur="$dossier_modele/$(dirname "$generateur_rel")"
else
  mkdir -p "$dossier_modele/src" "$dossier_modele/sile/packages"
  paquet=
  for d in "$depot"/sile/packages/*; do
    [ -d "$d" ] || continue
    [ "${d##*/}" = gabc ] && continue
    paquet=${d##*/}
    break
  done
  [ -n "$paquet" ] || { echo "web : paquet SILE du modèle introuvable sous $depot/sile/packages" >&2; exit 1; }
  cp -r --no-preserve=mode "$depot/sile/packages/$paquet" "$dossier_modele/sile/packages/$paquet"
  generateur=
  for c in "$depot/build/livre.lua" "$depot/src/livre.lua"; do
    if [ -f "$c" ]; then generateur=$c; break; fi
  done
  [ -n "$generateur" ] || { echo "web : générateur Lua du modèle introuvable (build/livre.lua ou src/livre.lua)" >&2; exit 1; }
  for f in "$depot"/build/*.lua "$depot"/src/*.lua; do
    [ -f "$f" ] || continue
    cp --no-preserve=mode "$f" "$dossier_modele/src/${f##*/}"
  done
  cat > "$dossier_modele/manifeste.json" <<FIN
{"generateur":"src/livre.lua","paquet_sile":"sile/packages/$paquet","module_sile":"packages.$paquet","donnees_requises":["cache","ordo","profils","ressources"]}
FIN
  module_sile_modele="packages.$paquet"
  src_generateur="$dossier_modele/src"
fi
donnees_source=$depot
if [ ! -d "$donnees_source/cache" ] && [ -d "$(dirname "$depot")/donnees/cache" ]; then
  donnees_source=$(dirname "$depot")/donnees
fi
mkdir donnees donnees/polices
for d in cache ordo profils ressources; do
  cp -rL --no-preserve=mode "$donnees_source/$d" donnees/
done
for f in LinLibertine_R LinLibertine_RI LinLibertine_RB LinLibertine_RBI; do
  find -L "$polices" -name "$f.otf" -exec cp --no-preserve=mode {} donnees/polices/ \; -quit
done
find -L "$garamond" -name EBGaramond12-Regular.otf -exec \
  cp --no-preserve=mode {} donnees/polices/EBGaramond-Regular.otf \; -quit
if [ -d "$donnees_source/polices" ]; then
  cp -rL --no-preserve=mode "$donnees_source/polices/." donnees/polices/
fi
# Un texte venu des données, à échapper.
sed -i '0,/titre = "[^"]*"/s//titre = "<script>alert(1)<\/script>"/' donnees/ordo/periodes.lua
grep -q '<script>' donnees/ordo/periodes.lua

empreintes () {
  find donnees/cache donnees/ordo donnees/profils donnees/ressources donnees/polices -type f |
    sort | xargs sha256sum
}
empreintes > avant

# Message de police introuvable : sans aucune police, pas de liste vide.
mkdir polices-vides
cat > police-vide.lua <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local fontes = require("scriptorium.fontes")
fontes.dossier("polices-vides")
local fontconfig = require("justenoughfontconfig")
local ok, message = pcall(function ()
  return fontconfig._face({ family = "Absente" })
end)
assert(not ok, "police absente acceptée")
message = tostring(message)
assert(message:find("^police introuvable"), message)
assert(not message:find("Polices disponibles", 1, true), message)
FIN
sh "$exe" -i police-vide.lua

echec () {
  echo "web : $*"
  cat serveur.log message 2>/dev/null | tail -n 40
  exit 1
}

donnees_web=donnees
option_modele=$dossier_modele
demarrer () {
  local i source=$donnees_web options=()
  if [ -n "$option_modele" ]; then options=(--modele "$option_modele"); fi
  for _ in 1 2 3 4 5; do
    port=$((20000 + RANDOM % 20000))
    # Dans son propre groupe : à l'arrêt, redbean signale tout son groupe.
    set -m
    sh "$exe" web --sans-navigateur --donnees "$source" "${options[@]}" --port "$port" "$@" > serveur.log 2>&1 &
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

pgrp_de () {
  sed 's/^.*) //' "/proc/$1/stat" 2>/dev/null | cut -d' ' -f3
}

# Attend la fin du serveur (mort par SIGINT), vérifie son code et sa durée.
attendre_fin_serveur () {
  local limite=$1 debut=$2 etat
  while :; do
    etat=$(sed 's/^.*) //' "/proc/$serveur/stat" 2>/dev/null | cut -d' ' -f1 || true)
    if [ -z "$etat" ] || [ "$etat" = Z ]; then break; fi
    if [ $(( ($(date +%s%N) - debut) / 1000000 )) -ge "$limite" ]; then
      echec "serveur toujours vivant après $limite ms"
    fi
    sleep 0.05
  done
  duree_serveur=$(( ($(date +%s%N) - debut) / 1000000 ))
  if wait "$serveur"; then code_serveur=0; else code_serveur=$?; fi
  serveur=
}

# obtenir CODE CHEMIN ARGS... : requête, code attendu, corps dans « message ».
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
contient_quitter () {
  contient 'action="/quitter"'
  contient 'title="Quitter"'
}
# Requête de plage : 206, en-têtes et octets comparés au fichier.
verifier_plage () {
  local requete=$1 debut=$2 fin=$3 fichier=$4 code taille
  taille=$(stat -c %s "$fichier")
  code=$(curl -s --max-time 30 -D entetes -H "Range: bytes=$debut-$fin" \
    -o morceau -w '%{http_code}' "$url/pdf?$requete")
  [ "$code" = 206 ] || echec "Range $debut-$fin : code $code (attendu 206)"
  grep -qi '^accept-ranges: bytes' entetes ||
    echec "Accept-Ranges absent pour une plage"
  grep -qi "^content-range: bytes $debut-$fin/$taille" entetes ||
    echec "Content-Range incorrect pour $debut-$fin"
  head -c $((fin + 1)) "$fichier" | tail -c +$((debut + 1)) > attendu
  cmp morceau attendu || echec "Range $debut-$fin : contenu différent"
}
verifier_plage_invalide () {
  local requete=$1 plage=$2 taille=$3 code
  code=$(curl -s --max-time 30 -D entetes -H "Range: $plage" -o morceau \
    -w '%{http_code}' "$url/pdf?$requete")
  [ "$code" = 416 ] || echec "Range invalide $plage : code $code (attendu 416)"
  grep -qi "^content-range: bytes \*/$taille" entetes ||
    echec "Content-Range 416 incorrect pour $plage"
}
etat_de () {
  sed -n 's/.*"etat":"\([^"]*\)".*/\1/p' "$donnees_web/documents/$1/etat.json"
}
attendre () {
  local i
  for i in $(seq 1200); do
    [ "$(etat_de "$1")" = en-cours ] || break
    sleep 0.5
  done
  [ "$(etat_de "$1")" = "$2" ] ||
    { tail -n 20 "$donnees_web/documents/$1/gravure.log"; echec "$1 : état $(etat_de "$1"), attendu $2"; }
}
attendre_etat () {
  local i
  for i in $(seq 1200); do
    [ "$(etat_de "$1")" = "$2" ] && return 0
    sleep 0.5
  done
  tail -n 20 "$donnees_web/documents/$1/gravure.log"
  echec "$1 : état $(etat_de "$1"), attendu $2"
}
etat_partie_de () {
  local nom=$1 partie=$2
  local rel=${partie#partes/}
  rel=${rel%.sil}
  sed -n 's/.*"etat":"\([^"]*\)".*/\1/p' \
    "$donnees_web/documents/$nom/libre/gravures/$rel/etat.json"
}
attendre_partie () {
  local nom=$1 partie=$2 attendu=$3 i
  local rel=${partie#partes/}
  rel=${rel%.sil}
  for i in $(seq 1200); do
    [ "$(etat_partie_de "$nom" "$partie")" = "$attendu" ] && return 0
    sleep 0.5
  done
  tail -n 20 "$donnees_web/documents/$nom/libre/gravures/$rel/gravure.log" 2>/dev/null || true
  echec "$nom $partie : état $(etat_partie_de "$nom" "$partie"), attendu $attendu"
}
# Attend l'état d'un fragment de document libre ou à modèle (livre/ ou libre/).
attendre_partie_doc () {
  local nom=$1 partie=$2 attendu=$3 i base rel
  rel=${partie#partes/}
  rel=${rel%.sil}
  if [ -d "$donnees_web/documents/$nom/livre" ]; then
    base="$donnees_web/documents/$nom/livre/gravures/$rel"
  else
    base="$donnees_web/documents/$nom/libre/gravures/$rel"
  fi
  for i in $(seq 1200); do
    [ "$(sed -n 's/.*"etat":"\([^"]*\)".*/\1/p' "$base/etat.json" 2>/dev/null)" = "$attendu" ] && return 0
    sleep 0.5
  done
  tail -n 20 "$base/gravure.log" 2>/dev/null || true
  echec "$nom $partie : état attendu $attendu"
}

# Aucun processus de gravure ne reste (les nôtres portent le dossier de travail).
aucune_gravure () {
  local i
  for i in $(seq 100); do
    grep -al "$travail" /proc/[0-9]*/cmdline 2>/dev/null |
      xargs -r grep -al -e web-gravure -e livre.sil 2>/dev/null | grep -q . || return 0
    sleep 0.2
  done
  echec "processus de gravure restants"
}

# types : tous les « type= » de la réponse sont ceux que les pages emploient
# (un champ au type inconnu est pour le navigateur un champ texte, toujours envoyé).
types () {
  local intrus
  intrus=$(grep -o ' type="[^"]*"' message | sort -u |
    grep -vE '^ type="(checkbox|radio|number|text|submit|button|file|hidden|search)"$' || true)
  [ -z "$intrus" ] || echec "types inattendus :" $intrus
}
# Aucune balise HTML non vide ne doit être autofermée (le navigateur avalerait
# alors la suite de la page).
pas_autofermants () {
  if grep -Eq '<(a|button|div|fieldset|form|label|legend|li|ol|p|select|span|summary|details|textarea|ul|option|h1|h2|nav|section)\b[^>]*/>' message; then
    echec "balise non vide autofermée"
  fi
}
cat > compter.lua <<'FIN'
local n = 0
for _, section in ipairs(dofile("donnees/ordo/ordo.lua").sections) do
  n = n + #(section.days or {})
end
io.write(n, "\n")
FIN
jours=$(sh "$exe" -i compter.lua)
[ "$jours" -gt 100 ] || echec "jours de l'ordo : $jours"

demarrer
obtenir 200 /
contient 'Aucun document'
contient_quitter
! grep -q 'href="#nouveau-document"' message ||
  echec "lien Nouveau document affiché sans document"
obtenir 404 /inconnue
contient_quitter

# Guide d'aide : sommaire et pages accessibles sans script, lien Aide partout.
obtenir 200 /
contient 'href="/aide"'
contient 'target="_blank"'
contient 'rel="noopener"'
cat > verifier-aide.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local html = f:read("a")
f:close()
html = html:gsub("<pre[^>]*>.-</pre>", "")
html = html:gsub("<code[^>]*>.-</code>", "")
html = html:gsub("<[^>]*>", "")
if html:find("« ", 1, true) then
  os.exit(1)
end
FIN
obtenir 200 /aide
contient 'href="/aide?page=premier"'
contient '@media print'
cp message page-aide.html
sh "$exe" -i verifier-aide.lua page-aide.html ||
  echec "espace simple après « hors code dans /aide"
pages_aide=$(grep -o 'href="/aide?page=[a-z-]*"' page-aide.html |
  sed 's/.*page=//;s/"$//' | sort -u)
[ "$(printf '%s\n' "$pages_aide" | grep -c .)" = 8 ] ||
  echec "pages d'aide trouvées : $(printf '%s' "$pages_aide")"
for page_aide in $pages_aide; do
  obtenir 200 "/aide?page=$page_aide"
  grep -q '@media print' message || echec "impression absente de /aide?page=$page_aide"
  ! grep -q '&lt;code' message ||
    echec "balise code échappée dans /aide?page=$page_aide"
  ! grep -q '&lt;a ' message ||
    echec "lien échappé dans /aide?page=$page_aide"
  cp message page-aide.html
  sh "$exe" -i verifier-aide.lua page-aide.html ||
    echec "espace simple après « hors code dans /aide?page=$page_aide"
  grep -oE '(href|src)="[^"]*"' page-aide.html |
    sed 's/^[a-z]*="//;s/"$//' | sort -u > liens-aide
  while IFS= read -r lien_aide; do
    case "$lien_aide" in
      \#*)
        ancre=${lien_aide#\#}
        grep -q "id=\"$ancre\"" page-aide.html ||
          echec "ancre $lien_aide absente de /aide?page=$page_aide"
        ;;
      /*)
        lien_aide=$(printf '%s' "$lien_aide" | sed 's/&amp;/\&/g')
        code=$(curl -s --max-time 30 -o /dev/null -w '%{http_code}' "$url$lien_aide")
        [ "$code" = 200 ] ||
          echec "lien $lien_aide de /aide?page=$page_aide : code $code"
        ;;
    esac
  done < liens-aide
done
obtenir 404 '/aide?page=inconnue'
contient 'href="/aide"'
obtenir 404 /aide/inconnue.webp
for chemin_aide in '/aide/../reglages.json' '/aide/..%2F..%2Freglages.json'; do
  code=$(curl -s --max-time 30 --path-as-is -o /dev/null -w '%{http_code}' \
    "$url$chemin_aide")
  [ "$code" = 400 ] || [ "$code" = 404 ] ||
    echec "$chemin_aide : code $code (attendu 400 ou 404)"
done

# Quitter : jamais en GET, POST sans Origin refusé, sans effet sur le serveur.
obtenir 404 /quitter
obtenir 200 /
obtenir 403 /quitter -d ''
contient 'origine'
obtenir 200 /
contient 'Aucun document'

# Refus : origine étrangère ou absente, hôte étranger, noms, valeurs.
obtenir 403 /documents -H 'Origin: http://exemple.invalid' -d nom=essai -d profil=manuel
obtenir 403 /documents -d nom=essai -d profil=manuel
obtenir 403 / -H "Host: exemple.invalid:$port"
poster 400 /documents -d nom=../x -d profil=manuel
contient 'nom de document refusé'
obtenir 400 '/doc?nom=..%2Fx'
poster 400 /documents -d nom=essai -d profil=../manuel
test ! -e donnees/documents/essai
test ! -e donnees/x

poster 303 /documents -d nom=essai -d profil=manuel
poster 409 /documents -d nom=essai -d profil=manuel
obtenir 200 /doc?nom=essai
contient_quitter
contient 'href="/aide?page=modele-document"'
contient 'target="_blank"'
contient 'rel="noopener"'
contient 'Nouveau document à modèle : essai'
contient 'id="formulaire-doc"'
contient 'id="resume-gravure"'
contient 'Le livre contiendra tout le modèle (première gravure : plusieurs heures).'
contient 'class="modele"'
contient 'title="Créer le document"'
contient 'title="Enregistrer les choix"'
contient 'src="/confort.js"'
! grep -q 'id="panneau-apercu"' message || echec "aperçu présent sur la page de préparation"
! grep -q 'id="panneau-saisie"' message || echec "panneau de saisie présent sur la page de préparation"
! grep -q 'role="separator"' message || echec "séparateur présent sur la page de préparation"
! grep -q 'src="/apercu.js"' message || echec "apercu.js chargé sur la page de préparation"
! grep -q 'href="/suivi' message || echec "lien Suivi présent sur la page de préparation"
! grep -q 'id="etat"' message || echec "état de gravure présent sur la page de préparation"
types
pas_autofermants
cases=$(grep -o '<input [^>]*>' message | grep 'name="jour"' | grep -c 'type="checkbox"' || true)
[ "$cases" = "$jours" ] || echec "cases « jour » : $cases, jours de l'ordo : $jours"
contient '&lt;script&gt;alert(1)&lt;/script&gt;'
! grep -q '<script>alert' message || echec "texte des données non échappé"
choix=(-d profil=manuel -d mode=jours --data-urlencode 'jour=Credo I')
poster 400 '/doc?nom=essai' "${choix[@]}" -d largeur=10 -d format=libre
contient 'nombre de 90 à 420'
poster 400 '/doc?nom=essai' "${choix[@]}" -d 'corps=10);os.exit()'
poster 400 '/doc?nom=essai' "${choix[@]}" --data-urlencode 'section=<script>alert(2)</script>'
contient '&lt;script&gt;alert(2)'
! grep -q '<script>alert' message || echec "texte reçu non échappé"
# Créer refuse un choix vide, réaffiche la préparation avec le message en tête.
poster 400 '/doc?nom=essai' -d profil=manuel -d mode=jours -d creer=1
contient 'aucun jour choisi'
contient 'Nouveau document à modèle : essai'
contient 'id="formulaire-doc"'
contient 'class="erreur"'
! grep -q 'Action impossible' message || echec "page Action impossible pour un choix vide"
grep -o '<input [^>]*>' message | grep 'name="mode"' | grep 'value="jours"' | grep -q 'checked' ||
  echec "choix mode=jours perdu sur la page de préparation"
! grep -q '"cree"' donnees/documents/essai/reglages.json || echec "document à modèle créé malgré un choix vide"
test ! -e donnees/documents/essai/livre || echec "dossier livre créé malgré un choix vide"
# Un autre refus pendant la création réaffiche aussi la préparation.
poster 400 '/doc?nom=essai' "${choix[@]}" -d largeur=10 -d format=libre -d creer=1
contient 'nombre de 90 à 420'
contient 'Nouveau document à modèle : essai'
contient 'id="formulaire-doc"'
! grep -q 'Action impossible' message || echec "page Action impossible pour un refus de création"
test ! -e donnees/documents/essai/livre || echec "dossier livre créé malgré un refus"
# Enregistrer les choix sans créer.
poster 303 '/doc?nom=essai' "${choix[@]}"
grep -q '"Credo I"' donnees/documents/essai/reglages.json || echec "choix non enregistrés"
! grep -q '"cree"' donnees/documents/essai/reglages.json || echec "document à modèle créé par Enregistrer les choix"
test ! -e donnees/documents/essai/livre || echec "dossier livre créé par Enregistrer les choix"
# Graver un document à modèle en préparation est refusé.
poster 400 '/doc?nom=essai' "${choix[@]}" -d graver=1
contient 'préparation'

# Un jour d'une pièce : créer le document puis le graver.
poster 303 '/doc?nom=essai' "${choix[@]}" -d corps=11 -d creer=1
grep -q '"cree":true' donnees/documents/essai/reglages.json || echec "document à modèle non marqué créé"
grep -q '^profil.font.size = 11$' donnees/documents/essai/donnees/profils/manuel-web.lua
test -f donnees/documents/essai/livre/livre.sil || echec "livre.sil absent après création"
! grep -q '\\lua{' donnees/documents/essai/livre/livre.sil || echec "ligne \\lua dans le livre.sil créé"
grep -rq '^\\cantus.*}% [^:]* : ' donnees/documents/essai/livre/partes ||
  echec "commentaire de chant absent des fragments"
test -f donnees/documents/essai/livre/fonts/EBGaramond-Regular.otf || echec "police du document à modèle absente"
test -f donnees/documents/essai/livre/fonts/MinionPro-Regular.otf || echec "police Minion Pro du modèle absente"
obtenir 200 '/doc?nom=essai'
contient '<h1>essai</h1>'
contient_quitter
contient 'href="/aide?page=modele-document"'
contient 'data-source="livre.sil"'
contient 'data-modele="1"'
contient 'name="source"'
contient '<textarea'
contient 'src="/editeur.js"'
contient 'src="/apercu.js"'
contient 'name="graver_auto"'
contient 'Graver automatiquement'
contient 'name="fichier"'
contient 'id="panneau-apercu"'
contient 'role="separator"'
contient 'aria-valuenow="50"'
contient 'form="formulaire-doc"'
contient 'id="formulaire-doc"'
contient 'Nouveau document à modèle avec les mêmes choix'
contient 'La grandeur et la mise en page se choisissent à la création et ne changent plus ensuite.'
! grep -q 'action="/graver' message || echec "bouton « Graver » en double sur la page d'un document à modèle créé"
! (grep -o '<form [^>]*>' message | grep -q 'class="modele"') || echec "formulaire de préparation sur un document à modèle créé"
types
pas_autofermants
poster 303 '/graver?nom=essai' -d ''
attendre essai fini
obtenir 200 /suivi?nom=essai
contient 'Gravure terminée'
contient_quitter
curl -s --max-time 30 -D entetes -o message "$url/etat?nom=essai"
grep -qi '^content-type: application/json; charset=utf-8' entetes ||
  echec "type de /etat incorrect"
grep -q '"etat":"fini"' message || echec "/etat sans état fini"
grep -q '"texte":"Gravure termin' message || echec "/etat sans texte"
grep -q '"pdf":true' message || echec "/etat sans PDF"
grep -q '"apercu":true' message || echec "/etat sans aperçu"
obtenir 200 /pdf?nom=essai
head -c 5 message | grep -q '%PDF-' || echec "pas un PDF"
curl -s --max-time 30 -D entetes -o /dev/null "$url/pdf?nom=essai&telecharger=1"
grep -qi 'content-disposition: attachment; filename="essai.pdf"' entetes
cp donnees/documents/essai/livre/livre.pdf essai-avant.pdf
cmp essai-avant.pdf donnees/documents/essai/dernier.pdf ||
  echec "copie du dernier PDF d'essai différente"

# Pièces exclues : la séquence de Sep15, visée par un renvoi du temporal, n'y
# est plus ; le temporal la grave alors lui-même.
poster 303 /documents -d nom=pieces -d profil=manuel
obtenir 200 '/pieces?nom=pieces&jour=Sep15'
contient 'sequentia — Stabat Mater'
contient_quitter
types
poster 400 '/pieces?nom=pieces&jour=Sep15' -d ''
contient 'au moins une pièce'
poster 303 '/pieces?nom=pieces&jour=Sep15' -d piece=1 -d piece=2 -d piece=3 -d piece=5 -d piece=6
grep -q '"exclues":{"Sep15":\[4\]}' donnees/documents/pieces/reglages.json
poster 303 '/doc?nom=pieces' -d profil=manuel -d mode=jours -d jour=Quad5f_sd -d jour=Sep15 -d creer=1
poster 303 '/graver?nom=pieces' -d ''
attendre pieces fini
! grep -q 'renvoi = "Sep15"' donnees/documents/pieces/donnees/ordo/ordo.lua
test "$(grep -rh '^\\cantus.*gabc/681\.gabc' donnees/documents/pieces/livre/partes | wc -l)" = 1
grep -q '^resume	renvois-non-resolus		0$' donnees/documents/pieces/livre/livre-rapport.tsv
grep -q '^resume	pieces-manquantes		0$' donnees/documents/pieces/livre/livre-rapport.tsv

# Empreinte du texte gravé et aperçu antérieur aux modifications.
cat > empreinte-editable.lua <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local D = require("scriptorium.web.donnees")
local racine, nom = arg[1], arg[2]
io.write(D.empreinte_editable(racine, nom, D.reglages(racine, nom)))
FIN
src_pieces=donnees/documents/pieces/livre/livre.sil
empreinte=$(sed -n 's/.*"texte_sha256":"\([0-9a-f]*\)".*/\1/p' donnees/documents/pieces/etat.json)
[ -n "$empreinte" ] || echec "empreinte absente de etat.json"
[ "$empreinte" = "$(sh "$exe" -i empreinte-editable.lua donnees pieces)" ] ||
  echec "empreinte différente du texte gravé"
cat > modifier-pieces.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
s = s:gsub("\\end{document}", "%% modification de l'aperçu\n\\end{document}")
local out = assert(io.open(arg[2], "wb"))
out:write(s)
out:close()
FIN
sh "$exe" -i modifier-pieces.lua "$src_pieces" pieces-modifie.sil
poster 303 '/doc?nom=pieces' --data-urlencode 'source@pieces-modifie.sil'
[ "$(sh "$exe" -i empreinte-editable.lua donnees pieces)" = "$(sed -n 's/^\([0-9a-f]*\).*/\1/p' donnees/documents/pieces/texte.sha256)" ] ||
  echec "empreinte du texte enregistré incorrecte"
[ "$(sed -n 's/^\([0-9a-f]*\).*/\1/p' donnees/documents/pieces/texte.sha256)" != "$empreinte" ] ||
  echec "empreinte du texte inchangée après modification"
obtenir 200 '/etat?nom=pieces'
grep -q '"apercu_perime":true' message || echec "aperçu non signalé périmé"
obtenir 200 '/doc?nom=pieces'
contient 'id="apercu-mention"'
contient 'Aperçu antérieur à vos dernières modifications'
obtenir 200 '/doc?nom=pieces'
contient 'Aperçu antérieur à vos dernières modifications'
poster 303 '/graver?nom=pieces' -d ''
attendre pieces fini
obtenir 200 '/etat?nom=pieces'
grep -q '"apercu_perime":false' message || echec "aperçu encore signalé périmé"
obtenir 200 '/doc?nom=pieces'
! grep -q 'Aperçu antérieur à vos dernières modifications' message ||
  echec "mention d'aperçu périmé encore présente"
cmp pieces-modifie.sil "$src_pieces" || echec "texte modifié réécrit"

# Arrêt demandé, puis serveur arrêté pendant une gravure : un long texte
# reproduit le même jour choisi (une seule journée dans l'ordo).
cat > allonger.lua <<'FIN'
local function lire (chemin)
  local f = assert(io.open(chemin, "rb"))
  local s = f:read("a")
  f:close()
  return s
end
local maitre = lire(arg[1])
local jour = lire(arg[2])
local lignes_jour = {}
for l in jour:gmatch("[^\n]+") do lignes_jour[#lignes_jour + 1] = l end
local debut, fin
for i, l in ipairs(lignes_jour) do
  if not debut and l:match("^\\dies") then debut = i end
  if l:match("^\\cantus") then fin = i end
end
local r = {}
for l in maitre:gmatch("[^\n]+") do
  if l:match("^\\end{document}") then
    for tour = 1, 80 do
      for i = debut, fin do
        r[#r + 1] = lignes_jour[i]
      end
      r[#r + 1] = ""
    end
  end
  r[#r + 1] = l
end
local out = assert(io.open(arg[3], "wb"))
out:write(table.concat(r, "\n"), "\n")
out:close()
FIN
jour_essai=$(grep -rl '^\\dies' donnees/documents/essai/livre/partes | head -n 1)
[ -n "$jour_essai" ] || echec "fragment du jour d'essai introuvable"
sh "$exe" -i allonger.lua donnees/documents/essai/livre/livre.sil "$jour_essai" long.sil
poster 303 '/doc?nom=essai' --data-urlencode 'source@long.sil' -d graver=1
# Pendant la gravure : l'ancien PDF reste servi par l'aperçu, pas par /pdf.
obtenir 200 '/etat?nom=essai'
grep -q '"etat":"en-cours"' message || echec "/etat ne dit pas en-cours"
grep -q '"apercu":true' message || echec "/etat sans aperçu pendant la gravure"
grep -q '"apercu_precedent":true' message || echec "/etat sans aperçu précédent"
get_code=$(curl -s --max-time 30 -o morceau -w '%{http_code}' "$url/pdf?nom=essai&apercu=1")
[ "$get_code" = 200 ] || echec "aperçu pendant la gravure : code $get_code"
cmp morceau essai-avant.pdf || echec "aperçu modifié pendant la gravure"
obtenir 404 '/pdf?nom=essai'
obtenir 200 /suivi?nom=essai
contient 'Arrêter'
# Quitter pendant une gravure : page de confirmation, sans rien arrêter.
poster 200 /quitter -d ''
contient 'Une gravure est en cours'
contient 'essai'
contient 'Arrêter la gravure et quitter'
contient 'href="/"'
obtenir 200 /
test "$(etat_de essai)" = en-cours || echec "gravure essai arrêtée sans confirmation"
poster 303 /arreter?nom=essai -d ''
attendre essai arrete
aucune_gravure
obtenir 404 /pdf?nom=essai
get_code=$(curl -s --max-time 30 -o morceau -w '%{http_code}' "$url/pdf?nom=essai&apercu=1")
[ "$get_code" = 200 ] || echec "aperçu après arrêt : code $get_code"
cmp morceau essai-avant.pdf || echec "aperçu perdu après arrêt"
poster 303 /graver?nom=essai -d ''
arreter_serveur
attendre essai interrompu
aucune_gravure
demarrer
obtenir 200 /suivi?nom=essai
contient 'Gravure interrompue'
obtenir 200 /
contient '>pieces</a>'

# Document libre : création, modèle gravé, fichiers joints, erreurs.
poster 303 /documents -d nom=libre -d type=libre
test -f donnees/documents/libre/libre/document.sil
grep -q '"type":"libre"' donnees/documents/libre/reglages.json
obtenir 200 '/doc?nom=libre'
contient '<h1>libre</h1>'
contient 'href="/aide?page=ecrire"'
contient 'target="_blank"'
contient 'rel="noopener"'
contient 'name="source"'
contient '<textarea'
contient 'src="/editeur.js"'
contient 'src="/apercu.js"'
contient 'name="fichier"'
contient 'role="separator"'
contient 'aria-valuenow="50"'
contient 'id="panneau-apercu"'
contient 'form="formulaire-doc"'
contient 'id="aide-saisie"'
contient 'aria-describedby="explication-auto"'
! grep -q 'peut exécuter du Lua' message || echec "avertissement Lua affiché dans la page"
! grep -q 'action="/graver' message || echec "bouton « Graver » en double sur la page d'un document libre"
contient '.cm-panels label{display:inline-flex'
contient '.disposition-document .barre-apercu button{font-size:.85rem'
contient 'name="graver_auto"'
contient 'Graver automatiquement'
contient_quitter
types
pas_autofermants
# Gravure automatique : décochée par défaut, mémorisée par document, et
# enregistrement sans redirection pour une requête de script.
! grep -q '"graver_auto"' donnees/documents/libre/reglages.json ||
  echec "graver_auto présent par défaut"
code=$(curl -s --max-time 30 -o /dev/null -w '%{http_code}' -H "Origin: $url" \
  -H 'X-Scriptorium: 1' --data-urlencode 'source@donnees/documents/libre/libre/document.sil' \
  -d graver_auto=1 "$url/doc?nom=libre")
[ "$code" = 204 ] || echec "POST /doc de script : code $code (attendu 204)"
grep -q '"graver_auto":true' donnees/documents/libre/reglages.json ||
  echec "graver_auto non enregistré"
obtenir 200 '/doc?nom=libre'
grep -o '<input [^>]*>' message | grep 'name="graver_auto"' | grep -q 'checked' ||
  echec "case graver_auto non cochée"
poster 303 '/doc?nom=libre' --data-urlencode 'source@donnees/documents/libre/libre/document.sil'
grep -q '"graver_auto":false' donnees/documents/libre/reglages.json ||
  echec "graver_auto non décoché"
obtenir 200 '/doc?nom=libre'
! (grep -o '<input [^>]*>' message | grep 'name="graver_auto"' | grep -q 'checked') ||
  echec "case graver_auto encore cochée"
# L'éditeur CodeMirror embarqué, sans nom de document, avec revalidation ETag.
code=$(curl -s --max-time 30 -D entetes -o editeur-servi.js -w '%{http_code}' "$url/editeur.js")
[ "$code" = 200 ] || echec "/editeur.js : code $code (attendu 200)"
grep -qi '^content-type: text/javascript; charset=utf-8' entetes ||
  echec "type de /editeur.js incorrect"
grep -qi '^x-content-type-options: nosniff' entetes ||
  echec "nosniff absent de /editeur.js"
grep -qi '^etag: "' entetes || echec "ETag absent de /editeur.js"
[ -s editeur-servi.js ] || echec "/editeur.js vide"
etag=$(sed -n 's/^[Ee][Tt]ag: //p' entetes | tr -d '\r')
code=$(curl -s --max-time 30 -H "If-None-Match: $etag" -o /dev/null -w '%{http_code}' "$url/editeur.js")
[ "$code" = 304 ] || echec "revalidation ETag de /editeur.js : code $code (attendu 304)"
# Afficheur PDF.js et son worker, servis comme /editeur.js.
for fichier in apercu confort pdf.worker; do
  code=$(curl -s --max-time 30 -D entetes -o "$fichier-servi.js" -w '%{http_code}' "$url/$fichier.js")
  [ "$code" = 200 ] || echec "/$fichier.js : code $code (attendu 200)"
  grep -qi '^content-type: text/javascript; charset=utf-8' entetes ||
    echec "type de /$fichier.js incorrect"
  grep -qi '^x-content-type-options: nosniff' entetes ||
    echec "nosniff absent de /$fichier.js"
  grep -qi '^etag: "' entetes || echec "ETag absent de /$fichier.js"
  [ -s "$fichier-servi.js" ] || echec "/$fichier.js vide"
  etag=$(sed -n 's/^[Ee][Tt]ag: //p' entetes | tr -d '\r')
  code=$(curl -s --max-time 30 -H "If-None-Match: $etag" -o /dev/null -w '%{http_code}' "$url/$fichier.js")
  [ "$code" = 304 ] || echec "revalidation ETag de /$fichier.js : code $code (attendu 304)"
done
grep -q 'pdf.worker.js' apercu-servi.js || echec "worker PDF.js absent de /apercu.js"
grep -q 'isEvalSupported' apercu-servi.js || echec "isEvalSupported absent de /apercu.js"
grep -q 'Aucun fichier joint' editeur-servi.js || echec "module arbre absent de /editeur.js"
grep -q 'Ctrl+clic' editeur-servi.js || echec "aide Ctrl+clic absente de /editeur.js"
grep -qF '"aria-current","page"' editeur-servi.js ||
  echec "aria-current=page absent de /editeur.js"
grep -q 'Modifier ce chant' editeur-servi.js ||
  echec "lien crayon absent de /editeur.js"
grep -q 'Chant GABC' editeur-servi.js ||
  echec "mode GABC absent de /editeur.js"
grep -q 'cm-chemin-chant' editeur-servi.js ||
  echec "chemin de chant absent de /editeur.js"
grep -q 'plan-niveau-courant' editeur-servi.js ||
  echec "marque du jour courant absente de /editeur.js"
for morceau in 'plan-menu-bouton' 'plan-menu-haut' 'plan-confirmation' \
  'plan-annuler' 'plan-ajout-jour' 'plan-ajout-chant' \
  'plan-recherche-chant' 'Retirer du livre' 'Retirer du jour' \
  'Actions pour' 'avec les versets qui le suivent' 'Ajouter un jour apr' \
  'Ajouter un chant apr' 'ajouter-jour' 'ajouter-chant' 'genre_chant' \
  'Un chant' 'replaceState' 'ajouter-chant=1' 'plan-genres-chant' \
  'Offertorium'; do
  grep -qF "$morceau" editeur-servi.js ||
    echec "menu du plan incomplet dans /editeur.js ($morceau)"
done
curl -s --max-time 30 -D entetes -o /dev/null "$url/doc?nom=libre"
grep -qi "^content-security-policy:.*worker-src 'self'" entetes ||
  echec "worker-src 'self' absent de la politique de sécurité"
! grep -qi 'unsafe-eval' entetes || echec "unsafe-eval dans la politique de sécurité"
grep -qF '\use[module=packages.gabc]' message || echec "modèle sans sile-gabc"
grep -qF '\begin[type=lilypond]{raw}' message || echec "modèle sans LilyPond"
types
poster 303 '/doc?nom=libre' --data-urlencode 'source@donnees/documents/libre/libre/document.sil' -d graver=1
test "$(etat_de libre)" = en-cours || echec "gravure libre pas en cours"
debut=$(date +%s%N)
poster 200 /quitter -d confirme=1
contient 'Scriptorium est arrêté'
attendre_fin_serveur 10000 "$debut"
[ "$code_serveur" = 0 ] || echec "quitter pendant gravure : code $code_serveur"
# Sur une machine rapide, la gravure peut être finie avant /quitter : l'état
# est alors « fini » ; sinon l'arrêt demandé donne « arrete ».
for i in $(seq 60); do
  case "$(etat_de libre)" in
    arrete|fini) break ;;
  esac
  sleep 0.5
done
case "$(etat_de libre)" in
  arrete|fini) ;;
  *) echec "libre : état $(etat_de libre), attendu arrete ou fini" ;;
esac
aucune_gravure
demarrer
poster 303 '/doc?nom=libre' --data-urlencode 'source@donnees/documents/libre/libre/document.sil' -d graver=1
attendre libre fini
obtenir 200 '/suivi?nom=libre'
contient 'Gravure terminée'
contient_quitter
obtenir 200 '/pdf?nom=libre'
head -c 5 message | grep -q '%PDF-' || echec "pas un PDF libre"
[ "$(stat -c %s message)" -gt 5000 ] || echec "PDF libre vide"
pdftotext message - | grep -q 'Document libre' || echec "titre absent du PDF libre"
pdftotext message - | grep -q 'paragraphe' || echec "texte absent du PDF libre"
pdffonts message | grep -q 'GabcMusic' || echec "notation grégorienne absente du PDF libre"
obtenir 200 '/doc?nom=libre'
contient 'Voir le PDF'
# PDF par plages : début, milieu, fin, suffixe et plages invalides.
pdf_libre=donnees/documents/libre/libre/document.pdf
pdf_apercu=donnees/documents/libre/dernier.pdf
[ -f "$pdf_apercu" ] || echec "copie du dernier PDF libre absente"
cmp "$pdf_libre" "$pdf_apercu" || echec "copie du dernier PDF libre différente"
taille=$(stat -c %s "$pdf_libre")
[ "$taille" -gt 2000 ] || echec "PDF libre trop petit pour les plages"
verifier_plage 'nom=libre' 0 99 "$pdf_libre"
verifier_plage 'nom=libre&apercu=1' 1000 1999 "$pdf_apercu"
verifier_plage 'nom=libre' $((taille - 100)) $((taille - 1)) "$pdf_libre"
code=$(curl -s --max-time 30 -D entetes -H 'Range: bytes=-500' -o morceau \
  -w '%{http_code}' "$url/pdf?nom=libre")
[ "$code" = 206 ] || echec "Range suffixe -500 : code $code"
grep -qi "^content-range: bytes $((taille - 500))-$((taille - 1))/$taille" entetes ||
  echec "Content-Range du suffixe -500 incorrect"
tail -c 500 "$pdf_libre" > attendu
cmp morceau attendu || echec "Range suffixe -500 : contenu différent"
verifier_plage_invalide 'nom=libre' "bytes=$((taille + 10))-" "$taille"
verifier_plage_invalide 'nom=libre&apercu=1' 'bytes=abc' "$taille"
verifier_plage_invalide 'nom=libre' 'bytes=10-5' "$taille"
code=$(curl -s --max-time 30 -D entetes -o morceau -w '%{http_code}' "$url/pdf?nom=libre")
[ "$code" = 200 ] || echec "PDF entier : code $code"
grep -qi '^accept-ranges: bytes' entetes || echec "Accept-Ranges absent du PDF entier"
cmp morceau "$pdf_libre" || echec "PDF entier différent"

# Ni « \font » ni « renderer » : une police du dossier et le rendu direct.
cat > nu.sil <<'FIN'
\begin[papersize=a6,class=plain]{document}
\use[module=packages.gabc]
Sans police nommée.
\begin{gabc}
(c4) Al(g)le(gh)lú(hg)ia.(g) (::)
\end{gabc}
\end{document}
FIN
poster 303 '/doc?nom=libre' --data-urlencode 'source@nu.sil' -d graver=1
attendre libre fini
pdffonts donnees/documents/libre/libre/document.pdf > polices-nu
grep -q LinLibertine polices-nu || echec "police par défaut absente du PDF"
grep -q GabcMusic polices-nu || echec "gabc sans renderer non gravé"

# Source fautive : erreur utile affichée dans la page.
cp "$pdf_libre" libre-avant.pdf
# Erreurs fréquentes : message en français et ligne de document.sil.
fautive() { # corps, ligne attendue, extrait du message
  printf '\\begin[papersize=a6]{document}\n\\use[module=packages.gabc]\n%b\n\\end{document}\n' "$1" > fautif.sil
  poster 303 '/doc?nom=libre' --data-urlencode 'source@fautif.sil' -d graver=1
  attendre_etat libre echec
  obtenir 200 '/etat?nom=libre'
  grep -q "\"ligne\":$2[,}]" message || { cat message >&2; echo >&2; echec "ligne $2 attendue : $1"; }
  obtenir 200 '/suivi?nom=libre'
  contient "$3"
  contient 'href="/aide?page=problemes"'
  contient '>Que faire ?<'
}
fautive 'Un \\em{texte.' 4 'Une accolade « { »'
fautive '\\begin{center}\nTexte.' 5 'ne correspond pas'
fautive 'Un.\n\n\\font[family=Absente]{deux}' 5 'Polices disponibles'
fautive '\\gabcfile{absent.gabc}' 3 'Fichier introuvable : « absent.gabc »'
fautive '\\use[module=packages.image]\n\\img[src=absent.png]' 4 'Fichier introuvable : « absent.png »'
fautive '\\gabc{abc}' 3 'Erreur dans un chant grégorien'
fautive '\\use[module=packages.lilypond]\n\\begin[type=lilypond]{raw}\n\\relative { \\zorglub }\n\\end{raw}' 4 'La partition LilyPond est refusée'
! grep -q 'La partition LilyPond est refusée : Erreur' message || echec "double « Erreur » dans le message LilyPond"
! grep -q 'La partition LilyPond est refusée : error' message || echec "double « error » dans le message LilyPond"
printf 'Un {texte.\n' > inclus.sil
poster 303 '/fichier?nom=libre' -F 'fichier=@inclus.sil;filename=inclus.sil'
fautive '\include[src=inclus.sil]' 3 'Une accolade « { »'
poster 303 '/fichier/supprimer?nom=libre' -d fichier=inclus.sil

printf '\\begin{document}\n\\inconnue\n\\end{document}\n' > fautif.sil
poster 303 '/doc?nom=libre' --data-urlencode 'source@fautif.sil' -d graver=1
attendre_etat libre echec
obtenir 200 '/doc?nom=libre'
contient 'Commande inconnue : « .inconnue »'
contient 'Unknown command inconnue'
contient 'Aller à la ligne 2'
contient 'document.sil:2'
obtenir 200 '/suivi?nom=libre'
contient 'Unknown command inconnue'
# Après un échec, le dernier PDF réussi reste servi par l'aperçu seulement.
obtenir 404 '/pdf?nom=libre'
get_code=$(curl -s --max-time 30 -o morceau -w '%{http_code}' "$url/pdf?nom=libre&apercu=1")
[ "$get_code" = 200 ] || echec "aperçu après échec : code $get_code"
cmp morceau libre-avant.pdf || echec "aperçu modifié après échec"
obtenir 200 '/etat?nom=libre'
grep -q '"etat":"echec"' message || echec "/etat sans échec"
grep -q '"pdf":false' message || echec "/etat avec PDF courant après échec"
grep -q '"apercu":true' message || echec "/etat sans aperçu après échec"

# Fichier joint : envoi, liste, sous-dossier, téléchargement, suppression,
# noms/chemins refusés, taille refusée.
printf '(c4) Al(g)le(lu)ia.(g) (::)\n' > joint.gabc
poster 303 '/fichier?nom=libre' -F 'fichier=@joint.gabc;filename=joint.gabc'
test -f donnees/documents/libre/libre/joint.gabc
obtenir 200 '/doc?nom=libre'
contient 'joint.gabc'
# L'état lu juste après l'enregistrement d'une partition ne doit pas annoncer une
# gravure interrompue : le verrou doit survivre au lancement. La perte du verrou
# dépend du moment où passe le ramasse-miettes : ce contrôle ne la voit pas à coup sûr.
cp donnees/documents/libre/libre/document.sil avant-partition.sil
sed 's/^\\end{document}/\\gabcfile{joint.gabc}\n&/' avant-partition.sil > cite.sil
grep -q 'gabcfile{joint' cite.sil || echec "citation d’essai non insérée"
poster 303 '/doc?nom=libre' --data-urlencode 'source@cite.sil'
for i in 1 2 3; do
  poster 303 '/doc?nom=libre&fichier=joint.gabc' --data-urlencode 'source@joint.gabc' -d graver=1
  obtenir 200 '/etat?nom=libre&fichier=joint.gabc'
  ! grep -q '"etat":"interrompu"' message || echec "partition : gravure annoncée interrompue dès son lancement"
  attendre_partie_doc libre joint.gabc fini
done
poster 303 '/doc?nom=libre' --data-urlencode 'source@avant-partition.sil'
poster 303 '/fichier/supprimer?nom=libre' -d fichier=joint.gabc
test ! -e donnees/documents/libre/libre/joint.gabc
obtenir 200 '/doc?nom=libre'
! grep -q 'joint.gabc' message || echec "fichier joint encore listé"
# Sous-dossier via champ chemin ; le nom navigateur est ignoré.
poster 303 '/fichier?nom=libre' -F 'fichier=@joint.gabc;filename=nimporte.gabc' -F 'chemin=illustrations/lettrines/joint.gabc'
test -f donnees/documents/libre/libre/illustrations/lettrines/joint.gabc
obtenir 200 '/doc?nom=libre'
# EncodeJson échappe « / » en « \/ » dans data-fichiers.
grep -Eq 'illustrations\\?/lettrines\\?/joint\.gabc' message ||
  echec "« illustrations/lettrines/joint.gabc » absent de la réponse"
get_code=$(curl -s --max-time 30 -o joint-servi -w '%{http_code}' "$url/joint?nom=libre&fichier=illustrations/lettrines/joint.gabc")
[ "$get_code" = 200 ] || echec "/joint : code $get_code"
cmp joint.gabc joint-servi || echec "/joint altéré"
poster 303 '/fichier/supprimer?nom=libre' -d 'fichier=illustrations/lettrines/joint.gabc'
test ! -e donnees/documents/libre/libre/illustrations/lettrines/joint.gabc
test ! -d donnees/documents/libre/libre/illustrations/lettrines || echec "dossier joint vide conservé"
test ! -d donnees/documents/libre/libre/illustrations || echec "dossier joint vide conservé (racine)"
for mauvais in '../x.gabc' '/abs/x.gabc' '.cache.gabc' 'document.sil' 'x.exe' 'a/../b.gabc'; do
  poster 400 '/fichier?nom=libre' -F "fichier=@joint.gabc;filename=$mauvais"
  contient 'nom de fichier joint refusé'
done
# Chemins invalides via champ chemin (réservés, traversée, absolu).
for mauvais in '../x.gabc' '/abs/x.gabc' 'versions/x.gabc' 'tmp-gabc/x.gabc' 'a/../b.gabc' '.cache/x.gabc' 'document.sil'; do
  poster 400 '/fichier?nom=libre' -F 'fichier=@joint.gabc;filename=joint.gabc' -F "chemin=$mauvais"
  contient 'nom de fichier joint refusé'
done
grep -q 'inconnue' donnees/documents/libre/libre/document.sil ||
  echec "document.sil écrasé"
dd if=/dev/urandom bs=1M count=10 of=joint10.gabc status=none
poster 303 '/fichier?nom=libre' -F 'fichier=@joint10.gabc;filename=joint10.gabc'
cmp joint10.gabc donnees/documents/libre/libre/joint10.gabc ||
  echec "fichier de 10 Mo altéré"
poster 303 '/fichier/supprimer?nom=libre' -d fichier=joint10.gabc
test ! -e donnees/documents/libre/libre/joint10.gabc
head -c $((16 * 1024 * 1024 + 1)) /dev/zero > gros.gabc
poster 400 '/fichier?nom=libre' -F 'fichier=@gros.gabc;filename=gros.gabc'
contient 'trop volumineux'

# Les fins de ligne CRLF d'un formulaire sont normalisées en LF.
printf '\\begin{document}\r\nTexte CRLF.\r\n\\end{document}\r\n' > crlf.sil
poster 303 '/doc?nom=libre' --data-urlencode 'source@crlf.sil'
! grep -q $'\r' donnees/documents/libre/libre/document.sil ||
  echec "retour chariot conservé dans document.sil"
grep -q 'Texte CRLF.' donnees/documents/libre/libre/document.sil

# Le source affiché est échappé.
printf '\\begin{document}\n</textarea><script>alert(3)</script>\n\\end{document}\n' > echo.sil
poster 303 '/doc?nom=libre' --data-urlencode 'source@echo.sil'
obtenir 200 '/doc?nom=libre'
contient '&lt;/textarea&gt;&lt;script&gt;alert(3)&lt;/script&gt;'
! grep -q '<script>alert' message || echec "source non échappée"

# Un POST sans champ source n'écrit jamais le texte.
cp donnees/documents/libre/libre/document.sil libre-avant-perte.sil
poster 303 '/doc?nom=libre' -D entetes -d profil=manuel -d mode=jours
grep -qi '^location: /doc?nom=libre' entetes || echec "ancien formulaire libre : redirection"
cmp libre-avant-perte.sil donnees/documents/libre/libre/document.sil ||
  echec "document libre modifié sans champ source (formulaire)"
poster 400 '/doc?nom=libre' -d ''
contient 'reçu'
cmp libre-avant-perte.sil donnees/documents/libre/libre/document.sil ||
  echec "document libre modifié sans champ source (refus)"

# Versions précédentes : conservation côté serveur, texte identique, tranche de
# 5 minutes (version vieillie en renommant le fichier), liste, diff par lignes,
# rétablissement, chemin invalide, absence de l'arbre et de la copie, ni gravé
# ni compté.
vdoc=donnees/documents/document-versions
vbase=$vdoc/libre
vsrc=$vbase/document.sil
vdir=$vbase/versions/document.sil
mkdir -p "$vbase"
printf '{"type":"libre","titre":"Document versions"}\n' > "$vdoc/reglages.json"
printf '\\begin[papersize=a6,class=plain]{document}\nAncien texte gardé.\n\\end{document}\n' > v0.sil
cp v0.sil "$vsrc"
printf '\\begin[papersize=a6,class=plain]{document}\nPremière modification.\n\\end{document}\n' > v1.sil
poster 303 '/doc?nom=document-versions' --data-urlencode 'source@v1.sil'
test -d "$vdir" || echec "dossier versions absent après enregistrement différent"
[ "$(find "$vdir" -maxdepth 1 -name '*.txt' | wc -l)" = 1 ] ||
  echec "une version attendue après le premier enregistrement"
vid1=$(find "$vdir" -maxdepth 1 -name '*.txt' -printf '%f\n' | sed 's/\.txt$//')
printf '%s\n' "$vid1" | grep -Eq '^[0-9]{8}T[0-9]{6}Z$' ||
  echec "identifiant de version non horodaté : $vid1"
cmp v0.sil "$vdir/$vid1.txt" || echec "ancien texte non conservé dans la version"
[ "$(sha256sum "$vsrc" | cut -d' ' -f1)" = \
  "$(sed -n 's/^\([0-9a-f]*\).*/\1/p' "$vdoc/texte.sha256")" ] ||
  echec "versions comptées dans l'empreinte du texte"
# Texte identique : aucune nouvelle version.
poster 303 '/doc?nom=document-versions' --data-urlencode 'source@v1.sil'
[ "$(find "$vdir" -maxdepth 1 -name '*.txt' | wc -l)" = 1 ] ||
  echec "texte identique a créé une version"
# Moins de 5 minutes depuis la dernière : pas de nouvelle version.
printf '\\begin[papersize=a6,class=plain]{document}\nDeuxième modification.\n\\end{document}\n' > v2.sil
poster 303 '/doc?nom=document-versions' --data-urlencode 'source@v2.sil'
[ "$(find "$vdir" -maxdepth 1 -name '*.txt' | wc -l)" = 1 ] ||
  echec "tranche de 5 minutes non respectée"
# Horodatage manipulé : la dernière version est vieillie en renommant son
# fichier de plus de 5 minutes.
mv "$vdir/$vid1.txt" "$vdir/20190101T120000Z.txt"
vid1=20190101T120000Z
printf '\\begin[papersize=a6,class=plain]{document}\nTroisième modification.\n\\end{document}\n' > v3.sil
poster 303 '/doc?nom=document-versions' --data-urlencode 'source@v3.sil'
[ "$(find "$vdir" -maxdepth 1 -name '*.txt' | wc -l)" = 2 ] ||
  echec "version attendue après 5 minutes"
grep -l 'Deuxième modification' "$vdir"/*.txt >/dev/null ||
  echec "texte de la version précédée par la tranche de 5 minutes absent"
vid2=$(basename "$(grep -l 'Deuxième modification' "$vdir"/*.txt | head -n 1)" .txt)
# Liste : la plus récente d'abord, dates en français, lien vers chaque version.
obtenir 200 '/versions?nom=document-versions'
contient 'Versions précédentes'
contient 'aujourd’hui à '
[ "$(grep -o 'version=[0-9]*T[0-9]*Z' message | head -n 2)" = \
  "version=$vid2
version=$vid1" ] || echec "versions non listées de la plus récente à la plus ancienne"
# Choisir une version : lecture seule et lignes changées mises en évidence.
obtenir 200 "/versions?nom=document-versions&version=$vid1"
contient 'Ancien texte gardé.'
contient 'Les lignes sur fond coloré diffèrent du texte actuel.'
contient '<mark class="ligne-changee">'
contient 'Revenir à cette version'
contient 'method="post"'
! grep -q 'name="source"' message || echec "éditeur présent sur la page des versions"
! grep -q 'Troisième modification' message || echec "texte actuel montré à la place de la version"
cat > verifier-page-version.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
local legende = s:find("Les lignes sur fond coloré diffèrent du texte actuel.", 1, true)
local bouton = s:find("Revenir à cette version", 1, true)
local texte = s:find('class="version-texte"', 1, true)
assert(legende and bouton and texte, "légende, bouton ou texte absent de la page")
assert(legende < texte, "légende sous le texte")
assert(bouton < texte, "bouton sous le texte")
FIN
sh "$exe" -i verifier-page-version.lua message
# Ni gravé : la version ancienne n'apparaît pas dans le PDF et le dossier ne
# change pas.
(cd "$vdir" && sha256sum *.txt) > versions-avant-gravure
poster 303 '/graver?nom=document-versions' -d ''
attendre document-versions fini
pdftotext "$vdoc/libre/document.pdf" - > texte-pdf-versions
grep -q 'Troisième' texte-pdf-versions ||
  echec "texte courant absent du PDF"
! grep -q 'Ancien texte gardé' texte-pdf-versions ||
  echec "version ancienne gravée dans le PDF"
(cd "$vdir" && sha256sum *.txt) > versions-apres-gravure
diff versions-avant-gravure versions-apres-gravure ||
  echec "dossier versions modifié par la gravure"
# Rétablissement : le texte actuel devient une version même sous 5 minutes.
poster 303 '/versions?nom=document-versions' -D entetes -d "version=$vid1"
grep -qi "^location: /doc?nom=document-versions&retablie=$vid1" entetes ||
  echec "redirection de rétablissement incorrecte"
cmp v0.sil "$vsrc" || echec "version non rétablie dans le document"
[ "$(find "$vdir" -maxdepth 1 -name '*.txt' | wc -l)" = 3 ] ||
  echec "texte actuel non gardé comme version au rétablissement"
grep -l 'Troisième modification' "$vdir"/*.txt >/dev/null ||
  echec "texte actuel absent des versions après rétablissement"
obtenir 200 "/doc?nom=document-versions&retablie=$vid1"
contient 'Version du '
contient 'rétablie.'
contient 'Ancien texte gardé.'
# Version identique au texte actuel : pas de bouton pour rétablir.
obtenir 200 "/versions?nom=document-versions&version=$vid1"
contient 'Identique au texte actuel.'
! grep -q 'Revenir à cette version' message ||
  echec "bouton de rétablissement sur une version identique"
# Seul le paramètre version choisit une version, jamais id.
obtenir 200 "/versions?nom=document-versions&id=$vid1"
! grep -q 'Revenir à cette version' message ||
  echec "paramètre id encore accepté en GET"
poster 400 '/versions?nom=document-versions&id=20190101T120000Z' -d ''
contient 'version'
# Chemin ou identifiant invalide : 400, jamais un chemin.
obtenir 400 '/versions?nom=document-versions&partie=..%2Fx.sil'
contient 'invalide'
# Repères de synchronisation : tableau JSON, chemin interdit refusé.
obtenir 200 '/sync?nom=document-versions'
grep -q '^\[' message || echec "sync devrait renvoyer un tableau JSON"
obtenir 400 '/sync?nom=document-versions&partie=..%2Fx.sil'
contient 'invalide'
obtenir 404 '/sync?nom=absent-du-tout'

obtenir 400 '/versions?nom=document-versions&fichier=..%2Fx.gabc'
contient 'chant'
obtenir 400 '/versions?nom=document-versions&version=..%2F..%2Fx'
contient 'version'
poster 400 '/versions?nom=document-versions' -d 'version=../../x'
contient 'version'
obtenir 404 '/versions?nom=document-versions&version=20200101T000000Z'
contient 'plus'
# Lien dans le bloc sous l'éditeur, pas dans la barre du haut.
obtenir 200 '/doc?nom=document-versions'
contient '>Versions précédentes<'
contient 'href="/versions?nom=document-versions"'
cat > verifier-lien-versions.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
local entete = s:match('<header class="barre%-vue">(.-)</header>')
assert(entete, "barre du haut absente")
assert(not entete:find("Versions précédentes", 1, true),
  "lien Versions précédentes dans la barre du haut")
local complements = s:match('<details class="complements">(.-)</details>')
assert(complements, "bloc Versions précédentes, aide absent")
assert(complements:find('<summary>Versions précédentes, aide</summary>', 1, true),
  "résumé du bloc sans versions précédentes")
assert(complements:find('href="/versions?nom=document-versions"', 1, true),
  "lien Versions précédentes absent du bloc Versions précédentes, aide")
local plan = s:match('<section[^>]*id="panneau%-plan".-</section>')
assert(plan and plan:find('id="plan%-autres"', 1, false), "rubrique Fichiers joints absente du plan")
FIN
sh "$exe" -i verifier-lien-versions.lua message
# Ni listé dans « Fichiers joints ».
obtenir 200 '/arbre?nom=document-versions'
! grep -qF '"versions"' message || echec "dossier versions listé dans l'arbre"
# Ni copié par « Dupliquer ».
poster 303 '/dupliquer?nom=document-versions' -d ''
copie_versions=donnees/documents/document-versions-copie
test -d "$copie_versions/libre" || echec "copie du document versions absente"
test ! -e "$copie_versions/libre/versions" ||
  echec "dossier versions copié par Dupliquer"
cmp v0.sil "$copie_versions/libre/document.sil" || echec "source copiée différente"
# Borne de 30 versions par fichier : les plus anciennes sont effacées.
# Les versions présentes sont vieillies en renommant leur fichier.
i=0
for f in "$vdir"/*.txt; do
  i=$((i + 1))
  mv "$f" "$vdir/20180101T0000$(printf '%02d' "$i")Z.txt"
done
for i in $(seq -w 0 29); do
  printf 'ancienne version %s\n' "$i" > "$vdir/20000101T0000${i}Z.txt"
done
printf '\\begin[papersize=a6,class=plain]{document}\nQuatrième modification.\n\\end{document}\n' > v4.sil
poster 303 '/doc?nom=document-versions' --data-urlencode 'source@v4.sil'
[ "$(find "$vdir" -maxdepth 1 -name '*.txt' | wc -l)" = 30 ] ||
  echec "borne de 30 versions non respectée : $(find "$vdir" -maxdepth 1 -name '*.txt' | wc -l)"
for i in 00 01 02 03; do
  test ! -e "$vdir/20000101T0000${i}Z.txt" ||
    echec "version ancienne 20000101T0000${i}Z non effacée"
done
test -f "$vdir/20000101T000004Z.txt" ||
  echec "version 20000101T000004Z effacée à tort"
grep -l 'Ancien texte gardé' "$vdir"/*.txt >/dev/null ||
  echec "version du texte précédant la borne absente"

# Version dont aucune ligne n'est nouvelle : le texte actuel en a en plus.
ddoc=donnees/documents/document-diff
mkdir -p "$ddoc/libre"
printf '{"type":"libre","titre":"Document diff"}\n' > "$ddoc/reglages.json"
printf '\\begin{document}\nLigne A.\nLigne B.\n\\end{document}\n' > diff0.sil
cp diff0.sil "$ddoc/libre/document.sil"
printf '\\begin{document}\nLigne A.\nLigne B.\nLigne C ajoutée.\n\\end{document}\n' > diff1.sil
poster 303 '/doc?nom=document-diff' --data-urlencode 'source@diff1.sil'
ddir=$ddoc/libre/versions/document.sil
did=$(find "$ddir" -maxdepth 1 -name '*.txt' -printf '%f\n' | sed 's/\.txt$//')
obtenir 200 "/versions?nom=document-diff&version=$did"
contient 'Cette version ne contient aucune ligne nouvelle ; le texte actuel en a seulement en plus.'
contient 'Revenir à cette version'
! grep -q '<mark class="ligne-changee">' message ||
  echec "lignes marquées sans ligne nouvelle"

# Au-delà de la borne de diff : le texte seul et le message, sans marque.
ldoc=donnees/documents/document-long
mkdir -p "$ldoc/libre/versions/document.sil"
printf '{"type":"libre","titre":"Document long"}\n' > "$ldoc/reglages.json"
{
  printf '\\begin{document}\n'
  head -c 70000 /dev/zero | tr '\0' 'a'
  printf '\n\\end{document}\n'
} > "$ldoc/libre/document.sil"
printf 'ancien texte\n' > "$ldoc/libre/versions/document.sil/20190101T120000Z.txt"
obtenir 200 '/versions?nom=document-long&version=20190101T120000Z'
contient 'Texte trop long pour montrer les différences.'
contient 'Revenir à cette version'
! grep -q '<mark class="ligne-changee">' message ||
  echec "diff marqué au-delà de la borne"

# Identifiant dans le futur (horloge reculée) : la conservation continue.
fdoc=donnees/documents/document-futur
mkdir -p "$fdoc/libre/versions/document.sil"
printf '{"type":"libre","titre":"Document futur"}\n' > "$fdoc/reglages.json"
printf '\\begin{document}\nTexte futur initial.\n\\end{document}\n' > "$fdoc/libre/document.sil"
printf 'version future\n' > "$fdoc/libre/versions/document.sil/20991231T235959Z.txt"
printf '\\begin{document}\nTexte futur modifié.\n\\end{document}\n' > futur-modifie.sil
poster 303 '/doc?nom=document-futur' --data-urlencode 'source@futur-modifie.sil'
[ "$(find "$fdoc/libre/versions/document.sil" -maxdepth 1 -name '*.txt' | wc -l)" = 2 ] ||
  echec "identifiant futur a bloqué la conservation"
grep -l 'Texte futur initial' "$fdoc/libre/versions/document.sil"/*.txt >/dev/null ||
  echec "ancien texte non conservé malgré un identifiant futur"

# Accueil : titre libre, identifiant de dossier, collision, refus.
docs=donnees/documents
creer_modele () {
  poster 303 /documents -D entetes --data-urlencode "titre=$1" -d "modele=$2" "${@:3}"
  cree=$(sed -n 's/^[Ll]ocation: \/doc?nom=\([a-z0-9-]*\).*/\1/p' entetes | tr -d '\r')
  [ -n "$cree" ] || echec "création « $1 » sans redirection vers le document"
}
creer_modele '  Messe de Noël ' vide
[ "$cree" = messe-de-noel ] || echec "identifiant : $cree"
obtenir 200 /
contient '>Messe de Noël</a>'
contient 'href="#nouveau-document"'
creer_modele 'Messe de Noël' vide
[ "$cree" = messe-de-noel-2 ] || echec "collision : $cree"
creer_modele 'MESSE DE NOËL' vide
[ "$cree" = messe-de-noel-3 ] || echec "seconde collision : $cree"
creer_modele '…!?' vide
[ "$cree" = document ] || echec "identifiant sans lettre : $cree"
poster 400 /documents --data-urlencode "titre=$(printf 'é%.0s' $(seq 101))" -d modele=vide
contient 'trop long'
poster 400 /documents --data-urlencode $'titre=deux\nlignes' -d modele=vide
contient 'seule ligne'
poster 400 /documents --data-urlencode 'titre=   ' -d modele=vide
contient 'Il manque un titre'
poster 400 /documents -d titre=essai -d modele=inconnu
contient 'Choisissez un modèle'

# Un titre hostile est échappé partout.
creer_modele '<b>&"'"'" vide
hostile=$cree
for chemin in / "/doc?nom=$hostile" "/suivi?nom=$hostile"; do
  obtenir 200 "$chemin"
  contient '&lt;b&gt;&amp;&quot;&#39;'
  ! grep -qF '<b>&' message || echec "titre non échappé : $chemin"
done
poster 200 "/corbeille?nom=$hostile" -d ''
! grep -qF '<b>&' message || echec "titre non échappé à la confirmation"

# Renommer (l'identifiant reste), dupliquer (sans PDF).
poster 303 '/renommer?nom=messe-de-noel' --data-urlencode 'titre=Veillée'
obtenir 200 /
contient '>Veillée</a>'
printf '(c4) Al(g)le(g) (::)\n' > joint-accueil.gabc
poster 303 '/fichier?nom=messe-de-noel' -F 'fichier=@joint-accueil.gabc;filename=joint.gabc'
poster 303 '/graver?nom=messe-de-noel' -d ''
attendre messe-de-noel fini
obtenir 200 /
contient 'href="/pdf?nom=messe-de-noel&amp;apercu=1"'
poster 303 '/dupliquer?nom=messe-de-noel' -d ''
copie=$docs/veillee-copie
obtenir 200 /
contient '>Veillée (copie)</a>'
cmp "$docs/messe-de-noel/libre/document.sil" "$copie/libre/document.sil" || echec "source non copiée"
cmp joint-accueil.gabc "$copie/libre/joint.gabc" || echec "fichier joint non copié"
[ -z "$(find "$copie" -name '*.pdf' -o -name etat.json -o -name gravure.log)" ] ||
  echec "PDF ou gravure copiés"

# Corbeille : confirmation, puis déplacement sans rien effacer.
poster 200 '/corbeille?nom=veillee-copie' -d ''
contient 'name="confirme"'
test -d "$copie" || echec "jeté sans confirmation"
obtenir 404 '/corbeille?nom=veillee-copie'
(cd "$copie" && find . -type f ! -name .verrou | sort | xargs sha256sum) > avant-jeter
poster 303 '/corbeille?nom=veillee-copie' -D entetes -d confirme=1
test ! -e "$copie" || echec "document toujours présent"
jete=$(sed -n 's/^[Ll]ocation: \/?corbeille=//p' entetes | tr -d '\r')
(cd "donnees/corbeille/$jete" && find . -type f ! -name .verrou | sort | xargs sha256sum) > apres-jeter
diff avant-jeter apres-jeter || echec "contenu modifié par la corbeille"
obtenir 200 "/?corbeille=$jete"
contient "corbeille/$jete"
obtenir 200 '/?corbeille=..%2F..'
! grep -q 'mis à la corbeille' message || echec "message de corbeille forgé"

# Chaque modèle de document libre se grave sans erreur ni avertissement.
for modele in vide chants partition messe; do
  creer_modele "Modèle $modele" "$modele"
  poster 303 "/graver?nom=$cree" -d ''
  if [ "$modele" = messe ]; then
    # Pendant une gravure, pas de corbeille.
    poster 409 "/corbeille?nom=$cree" -d confirme=1
    contient 'en cours de gravure'
    test -d "$docs/$cree" || echec "document jeté pendant sa gravure"
  fi
  attendre "$cree" fini
  ! grep -qiE 'warning|overfull|underfull|^!' "$docs/$cree/gravure.log" ||
    { cat "$docs/$cree/gravure.log"; echec "modèle $modele : avertissements"; }
done

# Chaque exemple de source du guide d'aide se grave sans erreur ni avertissement.
mkdir exemples-aide
cat > extraire-aide.lua <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local ex = require("scriptorium.web.aide.exemples")
for _, e in ipairs(ex.liste) do
  local f = assert(io.open("exemples-aide/" .. e.id .. ".sil", "wb"))
  f:write(e.source)
  f:close()
  io.write(e.id, "\n")
end
FIN
exemples_aide=$(sh "$exe" -i extraire-aide.lua)
[ -n "$exemples_aide" ] || echec "aucun exemple d'aide extrait"
poster 303 /documents -d nom=aide-exemples -d type=libre
base64 -d > mon-image.png <<'FIN'
iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAGUlEQVR4nGPU8u1nIAUwkaR6VMOohiGlAQBULAEmSMWwvwAAAABJRU5ErkJggg==
FIN
poster 303 '/fichier?nom=aide-exemples' -F 'fichier=@mon-image.png;filename=mon-image.png'
for example_aide in $exemples_aide; do
  test -s "exemples-aide/$example_aide.sil" ||
    echec "exemple d'aide $example_aide : source vide"
  poster 303 '/doc?nom=aide-exemples' \
    --data-urlencode "source@exemples-aide/$example_aide.sil" -d graver=1
  attendre aide-exemples fini
  ! grep -qiE 'warning|overfull|underfull|^!' "$docs/aide-exemples/gravure.log" ||
    { cat "$docs/aide-exemples/gravure.log";
      echec "exemple d'aide $example_aide : avertissements"; }
done
poster 303 '/corbeille?nom=aide-exemples' -d confirme=1

# Le titre choisi remplace celui du modèle ; les caractères spéciaux de SILE
# sont échappés et s'affichent tels quels dans le PDF.
creer_modele 'Titre \ { } %' chants
titre_hostile=$cree
grep -qF 'Titre \\ \{ \} \%' "$docs/$titre_hostile/libre/document.sil" ||
  echec "titre du modèle non remplacé ou mal échappé"
! grep -qF 'Feuille de chants' "$docs/$titre_hostile/libre/document.sil" ||
  echec "ancien titre du modèle encore présent"
poster 303 "/graver?nom=$titre_hostile" -d ''
attendre "$titre_hostile" fini
pdftotext "$docs/$titre_hostile/libre/document.pdf" - | grep -qF 'Titre \ { } %' ||
  echec "titre hostile absent du PDF gravé"

# Modèles de document : trois modèles ouvrent la page de préparation.
creer_modele 'Mes jours' modele-jours -d profil=manuel
grep -q '"mode":"jours"' "$docs/mes-jours/reglages.json" || echec "mode jours"
! grep -q '"cree"' "$docs/mes-jours/reglages.json" || echec "document à modèle créé dès le modèle"
obtenir 200 '/doc?nom=mes-jours'
contient 'Nouveau document à modèle : Mes jours'
contient 'id="resume-gravure"'
contient 'Aucun jour choisi pour l’instant.'
contient 'src="/confort.js"'
contient 'title="Créer le document"'
contient 'title="Enregistrer les choix"'
! grep -q 'id="panneau-apercu"' message || echec "aperçu sur la page de préparation"
! grep -q 'role="separator"' message || echec "séparateur sur la page de préparation"
! grep -q 'href="/suivi' message || echec "lien Suivi sur la page de préparation"
grep -o '<button [^>]*>' message | grep 'name="pieces"' | grep 'value="Sep15"' >/dev/null || echec "bouton « pièces » absent"
types
pas_autofermants
poster 303 '/doc?nom=mes-jours' -D entetes -d profil=manuel -d mode=jours -d jour=Sep15 -d pieces=Sep15
grep -qi '^location: /pieces?nom=mes-jours&jour=Sep15' entetes || echec "pièces : redirection"
grep -q '"Sep15"' "$docs/mes-jours/reglages.json" || echec "choix non enregistré avant les pièces"
# Enregistrer les choix sans créer, puis créer depuis le modèle jours.
poster 303 '/doc?nom=mes-jours' -d profil=manuel -d mode=jours -d jour=Sep15 -d corps=11
! grep -q '"cree"' "$docs/mes-jours/reglages.json" || echec "Enregistrer les choix a créé le document"
test ! -e "$docs/mes-jours/livre" || echec "livre créé sans Créer le document"
obtenir 200 '/doc?nom=mes-jours'
contient 'Le livre contiendra 1 jour.'
poster 303 '/doc?nom=mes-jours' -d profil=manuel -d mode=jours -d jour=Sep15 -d corps=11 -d creer=1
grep -q '"cree":true' "$docs/mes-jours/reglages.json" || echec "création depuis modele-jours"
test -f "$docs/mes-jours/livre/livre.sil" || echec "livre.sil absent (modèle jours)"
sh "$exe" document --modele "$dossier_modele" --donnees "$docs/mes-jours/donnees" --profil manuel-web \
  --sections proprium-sanctorum --jours Sep15 -o direct-mes-jours >/dev/null 2>&1 ||
  echec "commande document directe"
cmp direct-mes-jours/livre.sil "$docs/mes-jours/livre/livre.sil" ||
  echec "livre.sil créé différent de la commande document"
# Modèle période : préparation, choix vide refusé, puis création.
creer_modele 'Une période' modele-periodes -d profil=manuel
grep -q '"mode":"periodes"' "$docs/une-periode/reglages.json" || echec "mode périodes"
obtenir 200 '/doc?nom=une-periode'
contient 'Nouveau document à modèle : Une période'
contient 'Aucune période choisie pour l’instant.'
poster 400 '/doc?nom=une-periode' -d profil=manuel -d mode=periodes -d creer=1
contient 'aucune période choisie'
! grep -q '"cree"' "$docs/une-periode/reglages.json" || echec "période créée sans choix"
poster 303 '/doc?nom=une-periode' -d profil=manuel -d mode=periodes -d periode=avent -d creer=1
grep -q '"cree":true' "$docs/une-periode/reglages.json" || echec "création depuis modele-periodes"
test -f "$docs/une-periode/livre/livre.sil" || echec "livre.sil absent (modèle périodes)"
# Modèle livre entier : préparation, puis création.
creer_modele 'Tout' modele-livre -d profil=lutrin
grep -q '"mode":"sections"' "$docs/tout/reglages.json" || echec "mode sections"
obtenir 200 '/doc?nom=tout'
contient 'Nouveau document à modèle : Tout'
contient 'Le livre contiendra tout le modèle'
contient 'lutrin — A3, 297 × 420 mm'
poster 303 '/doc?nom=tout' -d profil=lutrin -d mode=sections \
  -d section=proprium-de-tempore -d section=commune-sanctorum \
  -d section=proprium-sanctorum -d section=missae-votivae -d section=kyriale \
  -d section=toni-gloria-patri -d section=toni-communes \
  -d section=missae-pro-aliquibus-locis -d creer=1
grep -q '"cree":true' "$docs/tout/reglages.json" || echec "création depuis modele-livre"
test -f "$docs/tout/livre/livre.sil" || echec "livre.sil absent (modèle livre entier)"

# Modifier le texte d'un document à modèle créé : enregistré, gravé, toujours là ;
# chant joint et police jointe.
src_mes=donnees/documents/mes-jours/livre/livre.sil
jour_mes=$(grep -rl '^\\dies' donnees/documents/mes-jours/livre/partes | head -n 1)
[ -n "$jour_mes" ] || echec "fragment du jour de mes-jours introuvable"
rel_jour=${jour_mes#"$docs/mes-jours/livre/"}
printf '(c4) Al(g)le(lu)ia.(g) (::)\n' > monchant.gabc
cp donnees/polices/EBGaramond-Regular.otf ma-police.otf
poster 303 '/fichier?nom=mes-jours' -F 'fichier=@monchant.gabc;filename=monchant.gabc'
poster 303 '/fichier?nom=mes-jours' -F 'fichier=@ma-police.otf;filename=ma-police.otf'
obtenir 200 '/doc?nom=mes-jours'
contient 'monchant.gabc'
contient 'ma-police.otf'
cat > modifier.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
s = s:gsub("{Septem Dolorum B%. Mariae V%.}", "{Titre changé}")
s = s:gsub("(\n\\cantus{gabc/149%.gabc}[^\n]*)", "%1\n\\cantus{monchant.gabc}")
local out = assert(io.open(arg[2], "wb"))
out:write(s)
out:close()
FIN
sh "$exe" -i modifier.lua "$jour_mes" jour-modifie.sil
grep -q 'Titre changé' jour-modifie.sil
grep -q '\\cantus{monchant.gabc}' jour-modifie.sil
poster 303 "/doc?nom=mes-jours&partie=$rel_jour" --data-urlencode 'source@jour-modifie.sil'
cmp jour-modifie.sil "$jour_mes" || echec "fragment du jour non enregistré"
sh "$exe" -i modifier-pieces.lua "$src_mes" modifie.sil
poster 303 '/doc?nom=mes-jours' --data-urlencode 'source@modifie.sil'
cmp modifie.sil "$src_mes" || echec "source modifiée non enregistrée"
poster 303 '/graver?nom=mes-jours' -d ''
attendre mes-jours fini
cmp modifie.sil "$src_mes" || echec "texte réécrit par la gravure"
cmp jour-modifie.sil "$jour_mes" || echec "fragment du jour réécrit par la gravure"
pdftotext "$docs/mes-jours/livre/livre.pdf" - | grep -qF 'Titre changé' ||
  echec "titre changé absent du PDF du document à modèle créé"
test -f "$docs/mes-jours/livre/fonts/ma-police.otf" || echec "police jointe absente de fonts/"
test -f "$docs/mes-jours/livre/fonts/EBGaramond-Regular.otf" || echec "police du document à modèle retirée"
test -f "$docs/mes-jours/livre/fonts/MinionPro-Regular.otf" || echec "Minion Pro du modèle retirée"

# Un ancien formulaire de préparation renvoyé après création n'écrit rien.
cp "$src_mes" grad-avant-perte.sil
poster 303 '/doc?nom=mes-jours' -D entetes -d creer=1
grep -qi '^location: /doc?nom=mes-jours' entetes || echec "double création : redirection"
cmp grad-avant-perte.sil "$src_mes" || echec "texte modifié par un double clic sur Créer"
poster 303 '/doc?nom=mes-jours' -D entetes -d profil=manuel -d mode=jours --data-urlencode 'jour=Sep15'
grep -qi '^location: /doc?nom=mes-jours' entetes || echec "ancien formulaire de document à modèle : redirection"
cmp grad-avant-perte.sil "$src_mes" || echec "texte modifié par un ancien formulaire"
poster 400 '/doc?nom=mes-jours' -d ''
contient 'reçu'
cmp grad-avant-perte.sil "$src_mes" || echec "texte modifié sans champ source"

# Dupliquer un document à modèle créé : livre/ copié sans PDF, journal ni tmp-gabc.
poster 303 '/dupliquer?nom=mes-jours' -d ''
copie_grad=$docs/mes-jours-copie
test -d "$copie_grad/livre" || echec "livre non copié à la duplication"
cmp modifie.sil "$copie_grad/livre/livre.sil" || echec "texte du document à modèle non copié"
cmp jour-modifie.sil "$copie_grad/livre/$rel_jour" || echec "fragment du document à modèle non copié"
cmp monchant.gabc "$copie_grad/livre/monchant.gabc" || echec "chant joint non copié"
test -f "$copie_grad/livre/gabc/149.gabc" || echec "chants du livre non copiés"
[ -z "$(find "$copie_grad" -name 'livre.pdf' -o -name 'dernier.pdf' -o -name 'livre-sile.log' -o -name tmp-gabc)" ] ||
  echec "PDF, journal ou tmp-gabc copiés"
test ! -e "$copie_grad/livre/versions" ||
  echec "dossier versions copié par la duplication d'un document à modèle"
grep -q '"cree":true' "$copie_grad/reglages.json" || echec "copie du document à modèle sans cree"

# Refaire avec les mêmes choix : autre document en préparation, titre (copie).
obtenir 200 '/doc?nom=mes-jours'
contient 'Nouveau document à modèle avec les mêmes choix'
contient 'La grandeur et la mise en page se choisissent à la création et ne changent plus ensuite.'
poster 303 '/refaire?nom=mes-jours' -D entetes -d ''
refait=$(sed -n 's/^[Ll]ocation: \/doc?nom=\([a-z0-9-]*\).*/\1/p' entetes | tr -d '\r')
[ -n "$refait" ] || echec "refaire sans redirection vers le document"
[ "$refait" != mes-jours ] || echec "refaire réutilise le document en cours"
grep -q '"titre":"Mes jours (copie)"' "$docs/$refait/reglages.json" || echec "titre (copie) absent"
! grep -q '"cree"' "$docs/$refait/reglages.json" || echec "nouveau document à modèle déjà créé"
! grep -q '"graver_auto"' "$docs/$refait/reglages.json" || echec "graver_auto recopié"
test ! -e "$docs/$refait/livre" || echec "livre copié par refaire"
grep -q '"profil":"manuel"' "$docs/$refait/reglages.json" || echec "profil non recopié"
grep -q '"corps":11' "$docs/$refait/reglages.json" || echec "mise en page non recopiée"
grep -q '"Sep15"' "$docs/$refait/reglages.json" || echec "jours non recopiés"
obtenir 200 "/doc?nom=$refait"
contient "Nouveau document à modèle : Mes jours (copie)"
! grep -q 'id="panneau-apercu"' message || echec "aperçu sur le nouveau document à modèle en préparation"
cmp modifie.sil "$docs/mes-jours/livre/livre.sil" || echec "document en cours modifié par refaire"
poster 303 "/doc?nom=$refait" -d profil=manuel -d mode=jours -d jour=Sep15 -d corps=11 -d creer=1
grep -q '"cree":true' "$docs/$refait/reglages.json" || echec "création du document à modèle refait"
cmp modifie.sil "$docs/mes-jours/livre/livre.sil" || echec "document en cours écrasé"

# Noms réservés parmi les fichiers joints d'un document à modèle créé.
obtenir 200 '/doc?nom=mes-jours'
! grep -q 'value="livre.sil"' message || echec "livre.sil listé comme fichier joint"
! grep -q 'value="livre.pdf"' message || echec "livre.pdf listé comme fichier joint"
! grep -q 'value="grave"' message || echec "grave listé comme fichier joint"
! grep -q 'value="fonts.conf"' message || echec "fonts.conf listé comme fichier joint"
for mauvais in '../x.gabc' 'livre.sil' 'livre.pdf' 'LIVRE.SIL' 'livre.aux'; do
  poster 400 '/fichier?nom=mes-jours' -F "fichier=@monchant.gabc;filename=$mauvais"
  contient 'nom de fichier joint refusé'
done
poster 400 '/fichier/supprimer?nom=mes-jours' -d fichier=livre.sil
contient 'nom de fichier joint refusé'
test -f "$docs/mes-jours/livre/livre.sil" || echec "livre.sil supprimé par les fichiers joints"

# Ancien document à modèle sans cree : en préparation, ancien dernier.pdf accessible.
poster 303 /documents -d nom=ancien -d profil=manuel
cp essai-avant.pdf "$docs/ancien/dernier.pdf"
obtenir 200 '/doc?nom=ancien'
contient 'Nouveau document à modèle : ancien'
! grep -q 'name="source"' message || echec "ancien document à modèle ouvert dans l'éditeur"
poster 400 '/graver?nom=ancien' -d ''
contient 'préparation'
test ! -e "$docs/ancien/livre" || echec "ancien document à modèle modifié par /graver"
obtenir 200 /
contient 'Document à modèle (à créer)'
contient 'title="Continuer"'
contient 'title="Ouvrir"'
contient 'href="/pdf?nom=ancien&amp;apercu=1"'
get_code=$(curl -s --max-time 30 -o morceau -w '%{http_code}' "$url/pdf?nom=ancien&apercu=1")
[ "$get_code" = 200 ] || echec "ancien PDF du document à modèle : code $get_code"
cmp morceau essai-avant.pdf || echec "ancien PDF du document à modèle différent"

# Ancien document sans empreinte : aucune mention d'aperçu périmé.
mkdir -p donnees/documents/ancien-libre/libre
printf '\\begin{document}\nAncien texte.\n\\end{document}\n' > donnees/documents/ancien-libre/libre/document.sil
printf '{"type":"libre","titre":"Ancien libre"}\n' > donnees/documents/ancien-libre/reglages.json
printf '{"etat":"fini"}\n' > donnees/documents/ancien-libre/etat.json
cp essai-avant.pdf donnees/documents/ancien-libre/dernier.pdf
obtenir 200 '/doc?nom=ancien-libre'
! grep -q 'Aperçu antérieur à vos dernières modifications' message ||
  echec "mention d'aperçu périmé sur un ancien document"
# Le plan est disponible pour tout document, même sans \include.
grep -q 'id="panneau-plan"' message ||
  echec "panneau Plan absent sur un document sans \\include"
grep -q 'id="bascule-plan"' message ||
  echec "bouton Plan absent sur un document sans \\include"
grep -q 'Fichiers joints' message ||
  echec "rubrique Fichiers joints absente sur un document sans \\include"
obtenir 200 '/etat?nom=ancien-libre'
grep -q '"apercu_perime":false' message || echec "ancien document signalé périmé"

# Remplacer un ancien livre/ conserve son cache tmp-gabc.
creer_modele 'Reprise' modele-jours -d profil=manuel
poster 303 '/doc?nom=reprise' -d profil=manuel -d mode=jours -d jour=Sep15
mkdir -p "$docs/reprise/livre/tmp-gabc"
printf 'cache conservé\n' > "$docs/reprise/livre/tmp-gabc/temoin"
poster 303 '/doc?nom=reprise' -d profil=manuel -d mode=jours -d jour=Sep15 -d creer=1
grep -q '"cree":true' "$docs/reprise/reglages.json" || echec "reprise non créée"
test -f "$docs/reprise/livre/tmp-gabc/temoin" || echec "cache tmp-gabc perdu au remplacement"
test -f "$docs/reprise/livre/livre.sil" || echec "livre.sil absent à la reprise"

# Taille du texte : 1 Mo accepté, au-delà refusé.
head -c $((1024 * 1024)) /dev/zero | tr '\0' 'a' > texte1m.sil
poster 303 '/doc?nom=mes-jours' --data-urlencode 'source@texte1m.sil'
[ "$(stat -c %s "$src_mes")" = $((1024 * 1024)) ] || echec "texte de 1 Mo non enregistré"
head -c $((1024 * 1024 + 1)) /dev/zero | tr '\0' 'a' > texte-trop.sil
poster 400 '/doc?nom=mes-jours' --data-urlencode 'source@texte-trop.sil'
contient '1 Mo'
poster 303 '/doc?nom=mes-jours' --data-urlencode 'source@modifie.sil'

# Erreurs d'un document à modèle créé : ligne et « Aller à la ligne N ».
cat > erreur-dies.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
s = s:gsub("\\end{document}", "\\dies{\n\\end{document}")
local out = assert(io.open(arg[2], "wb"))
out:write(s)
out:close()
FIN
sh "$exe" -i erreur-dies.lua modifie.sil erreur-dies.sil
# SILE signale la ligne où l'accolade ouverte reste en attente (\(\end{document}\)).
ligne_dies=$(grep -n '^\\end{document}' erreur-dies.sil | tail -n 1 | cut -d: -f1)
poster 303 '/doc?nom=mes-jours' --data-urlencode 'source@erreur-dies.sil' -d graver=1
attendre_etat mes-jours echec
obtenir 200 '/etat?nom=mes-jours'
grep -q "\"ligne\":$ligne_dies[,}]" message || echec "ligne $ligne_dies attendue (\\dies{ non fermé)"
obtenir 200 '/suivi?nom=mes-jours'
contient 'Une accolade'
contient "Aller à la ligne $ligne_dies"
cat > erreur-cantus.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
local remplace = false
s = s:gsub("\\cantus{gabc/[^}]+}", function ()
  if remplace then return nil end
  remplace = true
  return "\\cantus{absent.gabc}"
end, 1)
if not remplace then
  s = s:gsub("\\end{document}", "\\cantus{absent.gabc}\n\\end{document}")
end
local out = assert(io.open(arg[2], "wb"))
out:write(s)
out:close()
FIN
sh "$exe" -i erreur-cantus.lua modifie.sil erreur-cantus.sil
ligne_cantus=$(grep -n '\\cantus{absent.gabc}' erreur-cantus.sil | cut -d: -f1)
poster 303 '/doc?nom=mes-jours' --data-urlencode 'source@erreur-cantus.sil' -d graver=1
attendre_etat mes-jours echec
obtenir 200 '/etat?nom=mes-jours'
grep -q "\"ligne\":$ligne_cantus[,}]" message || echec "ligne $ligne_cantus attendue (\\cantus{absent.gabc})"
obtenir 200 '/suivi?nom=mes-jours'
contient 'Fichier introuvable : « absent.gabc »'
contient "Aller à la ligne $ligne_cantus"
poster 303 '/doc?nom=mes-jours' --data-urlencode 'source@modifie.sil'

# Arbre du document : titres (commentaire ou nom court), ordre, fichier
# manquant, cycle qui s'arrête, fichiers joints, pièces d'un niveau.
arbre=$docs/arbre/libre
mkdir -p "$arbre/partes"
printf '{"type":"libre","titre":"Arbre"}\n' > "$docs/arbre/reglages.json"
cat > "$arbre/document.sil" <<'FIN'
\begin[papersize=a5,class=plain]{document}
\use[module=packages.color]
\include[src=partes/section.sil]% Section un
\include[src=partes/sans-titre.sil]
\include[src=partes/absent.sil]% Absent
\include[src=partes/cycle-a.sil]% Cycle A
\end{document}
FIN
cat > "$arbre/partes/section.sil" <<'FIN'
\include[src=partes/jour.sil]% Jour un
\include[src=partes/jour-deux.sil]% Jour deux
FIN
cat > "$arbre/partes/jour.sil" <<'FIN'
% Jour un
\cantus{gabc/149.gabc}% Introitus : Lux fulgebit
\cantus[hic=true]{gabc/12-2.gabc}% Graduate
\cantus{monchant.gabc}
FIN
printf 'Rien.\n' > "$arbre/partes/jour-deux.sil"
printf 'Sans titre.\n' > "$arbre/partes/sans-titre.sil"
printf '\include[src=partes/cycle-b.sil]%% Cycle B\n' > "$arbre/partes/cycle-a.sil"
printf '\include[src=partes/cycle-a.sil]%% Cycle A encore\n' > "$arbre/partes/cycle-b.sil"
printf '(c4) Al(g)le(g) (::)\n' > "$arbre/joint.gabc"
mkdir -p "$arbre/gabc"
printf 'name: Lux fulgebit;\n(c4) Lux(g) ful(gh)ge(hi)bit.(i) (::)\n' > "$arbre/gabc/149.gabc"
printf 'name: Graduate;\n(c4) Gra(g)du(gh)a(hi)le.(i) (::)\n' > "$arbre/gabc/12-2.gabc"
printf 'name: Autre;\n(c4) Au(g)tre.(g) (::)\n' > "$arbre/gabc/autre.gabc"
printf 'secret\n' > "$travail/dehors-gabc.gabc"
ln -s "$travail/dehors-gabc.gabc" "$arbre/gabc/sortant.gabc"
obtenir 200 '/arbre?nom=arbre'
cat > verifier-arbre.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
local d = assert(DecodeJson(s))
local a = d.arbre
local function e (x, y, m)
  if x ~= y then error((m or "") .. " : " .. tostring(x) .. " ~= " .. tostring(y)) end
end
e(a.titre, "Arbre", "titre racine")
e(a.partie, nil, "racine sans partie")
e(#a.enfants, 4, "nombre d'enfants")
local s1 = a.enfants[1]
e(s1.titre, "Section un", "titre 1")
e(s1.partie, "partes/section.sil", "partie 1")
e(#s1.enfants, 2, "sous-niveaux")
e(s1.enfants[1].titre, "Jour un", "jour 1")
e(s1.enfants[1].partie, "partes/jour.sil", "partie jour 1")
e(s1.enfants[2].titre, "Jour deux", "jour 2")
e(a.enfants[2].titre, "sans-titre", "nom court par défaut")
e(a.enfants[3].titre, "Absent", "titre absent")
e(a.enfants[3].manquant, true, "absent manquant")
e(#a.enfants[3].enfants, 0, "absent sans enfants")
e(a.enfants[4].titre, "Cycle A", "cycle A")
e(a.enfants[4].enfants[1].titre, "Cycle B", "cycle B")
e(#a.enfants[4].enfants[1].enfants, 1, "cycle s'arrête")
e(a.enfants[4].enfants[1].enfants[1].titre, "Cycle A encore", "fin du cycle")
e(#a.enfants[4].enfants[1].enfants[1].enfants, 0, "extrémité du cycle")
-- /arbre expose la liste récursive des fichiers joints (comme le panneau /doc).
local attendus = {
  "gabc/12-2.gabc", "gabc/149.gabc", "gabc/autre.gabc",
  "joint.gabc",
  "partes/cycle-a.sil", "partes/cycle-b.sil",
  "partes/jour-deux.sil", "partes/jour.sil",
  "partes/sans-titre.sil", "partes/section.sil",
}
e(#d.autres, #attendus, "autres fichiers")
for i, chemin in ipairs(attendus) do
  e(d.autres[i], chemin, "fichier joint " .. i)
end
for _, n in ipairs(a.enfants) do
  e(n.apercu, "absent", "apercu absent")
end
FIN
sh "$exe" -i verifier-arbre.lua message
obtenir 200 '/arbre?nom=arbre&partie=partes/jour.sil'
cat > verifier-pieces.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
local p = assert(DecodeJson(s))
local function e (x, y, m)
  if x ~= y then error((m or "") .. " : " .. tostring(x) .. " ~= " .. tostring(y)) end
end
e(#p, 3, "nombre de pièces")
e(p[1].id, "149", "id 1")
e(p[1].genre, "Introitus", "genre 1")
e(p[1].titre, "Lux fulgebit", "titre 1")
e(p[1].ligne, 2, "ligne 1")
e(p[1].source, "gabc/149.gabc", "source 1")
e(p[1].chemin, nil, "pas de champ chemin")
e(p[2].id, "12", "id 2")
e(p[2].genre, "Graduate", "genre 2")
e(p[2].titre, nil, "titre 2")
e(p[2].ligne, 3, "ligne 2")
e(p[2].source, "gabc/12-2.gabc", "source 2")
e(p[3].id, "monchant", "id 3")
e(p[3].genre, nil, "genre 3")
e(p[3].ligne, 4, "ligne 3")
e(p[3].source, "monchant.gabc", "source 3")
FIN
sh "$exe" -i verifier-pieces.lua message
obtenir 200 '/arbre?nom=arbre&partie=partes/jour-deux.sil'
[ "$(cat message)" = "[]" ] || echec "pièces d'un niveau vide : $(cat message)"
obtenir 200 '/doc?nom=arbre'
contient 'id="panneau-plan"'
contient 'id="bascule-plan"'
contient 'id="plan-message"'
contient 'role="tree"'
contient 'Fichiers joints'
contient 'class="panneaux-edition"'
contient '.plan-ligne:focus-within .plan-menu-bouton'
contient '@media (hover:none),(pointer:coarse){.plan-menu-bouton{opacity:1}}'
contient 'dialog.plan-confirmation'
contient '.plan-ajout-jour input'
contient '.plan-resultat-chant'
contient '.plan-menu.plan-menu-haut{top:auto;bottom:100%}'
grep -qF '[role=treeitem][aria-current=page]>.plan-ligne' message ||
  echec "CSS du plan ne cible pas aria-current=page"
! grep -q 'aria-current=true' message ||
  echec "CSS du plan cherche encore aria-current=true"
contient '.plan-niveau-courant>.plan-ligne .plan-titre{font-weight:bold}'
grep -qF '[role=treeitem][aria-current=page]>.plan-ligne .plan-marque{color:inherit;opacity:1}' message ||
  echec "marque du plan non lisible sur la ligne courante"

# Maître sans \include mais avec pièces référencées (gabc/ly en sous-dossier) :
# l'arborescence racine expose les pièces, et les autres fichiers listent les
# joints récursivement.
maitre_pieces=$docs/maitre-pieces/libre
mkdir -p "$maitre_pieces/gabc" "$maitre_pieces/partitions"
printf '{"type":"libre","titre":"Test"}\n' > "$docs/maitre-pieces/reglages.json"
cat > "$maitre_pieces/document.sil" <<'FIN'
\begin[papersize=a5,class=plain]{document}
\gabcfile{gabc/ave.gabc}
\lilypondfile{partitions/ave.ly}
\end{document}
FIN
printf 'name: Ave;\n(c4) A(g)ve.(g) (::)\n' > "$maitre_pieces/gabc/ave.gabc"
printf "{ c' }" > "$maitre_pieces/partitions/ave.ly"
obtenir 200 '/arbre?nom=maitre-pieces'
cat > verifier-maitre-pieces.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local d = assert(DecodeJson(f:read("a")))
f:close()
local function e (x, y, m)
  if x ~= y then error((m or "") .. " : " .. tostring(x) .. " ~= " .. tostring(y)) end
end
local a = d.arbre
e(a.titre, "Test", "titre racine")
e(#a.enfants, 0, "racine sans include")
local p = d.pieces
e(#p, 2, "pièces du maître")
e(p[1].source, "gabc/ave.gabc", "source gabc")
e(p[1].genre, "GABC", "genre gabc")
e(p[1].type, "gabc", "type gabc")
e(p[2].source, "partitions/ave.ly", "source ly")
e(p[2].genre, "LilyPond", "genre ly")
e(p[2].type, "ly", "type ly")
e(#d.autres, 2, "autres fichiers")
e(d.autres[1], "gabc/ave.gabc", "joint gabc")
e(d.autres[2], "partitions/ave.ly", "joint ly")
FIN
sh "$exe" -i verifier-maitre-pieces.lua message

# Chaîne sans choix : un seul enfant à chaque niveau jusqu'au jour.
chaine=$docs/chaine/libre
mkdir -p "$chaine/partes"
printf '{"type":"libre","titre":"Chaîne"}\n' > "$docs/chaine/reglages.json"
cat > "$chaine/document.sil" <<'FIN'
\begin[papersize=a5,class=plain]{document}
\include[src=partes/unique.sil]% Unique
\end{document}
FIN
cat > "$chaine/partes/unique.sil" <<'FIN'
\include[src=partes/jour.sil]% Jour unique
FIN
cat > "$chaine/partes/jour.sil" <<'FIN'
\dies[feria=II]{Jour unique}
\cantus{gabc/1.gabc}% Introit
FIN
obtenir 200 '/arbre?nom=chaine'
cat > verifier-chaine.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local d = assert(DecodeJson(f:read("a")))
f:close()
local a = d.arbre
if #a.enfants ~= 1 then error("racine : 1 enfant attendu") end
local u = a.enfants[1]
if u.titre ~= "Unique" then error("titre unique : " .. tostring(u.titre)) end
if #u.enfants ~= 1 then error("unique : 1 enfant attendu") end
local j = u.enfants[1]
if j.titre ~= "Jour unique" then error("titre jour : " .. tostring(j.titre)) end
if j.jour ~= true then error("jour attendu") end
if #(j.enfants or {}) ~= 0 then error("jour sans enfant") end
FIN
sh "$exe" -i verifier-chaine.lua message
types
pas_autofermants

# Édition d'un chant GABC : page, fil d'Ariane, refus de chemins, accès.
obtenir 200 '/doc?nom=arbre&partie=partes/jour.sil&fichier=gabc/149.gabc'
contient 'id="panneau-plan"'
contient 'id="bascule-plan"'
contient 'data-gabc="1"'
contient 'data-fichier="gabc/149.gabc"'
contient 'action="/doc?nom=arbre&amp;partie=partes/jour.sil&amp;fichier=gabc/149.gabc"'
contient 'Chant GABC'
! grep -q 'class="barre-insertion"' message ||
  echec "barre d'insertion sur la page d'un chant"
contient 'href="/doc?nom=arbre&amp;partie=partes/jour.sil"'
grep -qF '>Introitus : Lux fulgebit</h1>' message ||
  echec "titre du chant en h1 absent"
! grep -qF '>Introitus : Lux fulgebit</a>' message ||
  echec "chant courant encore en lien"
types
pas_autofermants
# Lien « Corriger sur GregoBase » : pièce de GregoBase seulement.
obtenir 200 '/doc?nom=arbre&partie=partes/jour.sil&fichier=gabc/149.gabc'
contient 'id="corriger-gregobase"'
grep -qF 'href="https://gregobase.net/chant/149/edit"' message ||
  echec "lien GregoBase mal ciblé"
grep -qF 'target="_blank"' message ||
  echec "lien GregoBase sans nouvel onglet"
grep -qF 'rel="noopener noreferrer"' message ||
  echec "lien GregoBase sans rel"
grep -qF 'title="Corriger sur GregoBase — Copie la partition et ouvre sa page de modification sur GregoBase. La connexion se fait sur le site."' message ||
  echec "bulle du lien GregoBase absente"
grep -qF 'aria-label="Corriger sur GregoBase"' message ||
  echec "libellé du lien GregoBase absent"
types
pas_autofermants
# Pièces sans page GregoBase : pas de lien.
obtenir 200 '/doc?nom=arbre&partie=partes/jour.sil&fichier=gabc/12-2.gabc'
! grep -q 'href="https://gregobase.net/chant/' message ||
  echec "lien GregoBase pour gabc/12-2.gabc"
obtenir 200 '/doc?nom=arbre&partie=partes/jour.sil'
! grep -q 'href="https://gregobase.net/chant/' message ||
  echec "lien GregoBase pour un fragment .sil"
obtenir 200 '/doc?nom=arbre'
! grep -q 'href="https://gregobase.net/chant/' message ||
  echec "lien GregoBase pour le maître .sil"
types
pas_autofermants
# Identifiants : zéro initial refusé, limite 900000 avant les pièces locales.
grego=$docs/grego-lien/libre
mkdir -p "$grego/gabc"
printf '{"type":"libre","titre":"GregoBase"}\n' > "$docs/grego-lien/reglages.json"
cat > "$grego/document.sil" <<'FIN'
\begin{document}
\cantus{gabc/149.gabc}% Introitus
\cantus{gabc/autre.gabc}% Lettres
\cantus{gabc/0123.gabc}% Zéro initial
\cantus{gabc/899999.gabc}% Avant les locales
\cantus{gabc/900000.gabc}% Locale
\cantus{gabc/900001.gabc}% Locale bis
\end{document}
FIN
for id in 149 autre 0123 899999 900000 900001; do
  printf 'name:%s;\n%%%%\n(c4) A(g) (::)\n' "$id" > "$grego/gabc/$id.gabc"
done
verifier_lien () {
  local attendu=$1 id=$2
  obtenir 200 "/doc?nom=grego-lien&fichier=gabc/$id.gabc"
  if [ "$attendu" = present ]; then
    grep -qF "href=\"https://gregobase.net/chant/$id/edit\"" message ||
      echec "lien GregoBase absent ou mal ciblé pour $id"
  else
    ! grep -q 'href="https://gregobase.net/chant/' message ||
      echec "lien GregoBase présent pour $id"
  fi
}
# Chant ouvert seul, depuis l'arborescence.
obtenir 200 '/doc?nom=grego-lien&partie=gabc/149.gabc'
grep -qF 'href="https://gregobase.net/chant/149/edit"' message ||
  echec "lien GregoBase absent pour un chant ouvert seul"
verifier_lien present 149
verifier_lien absent autre
verifier_lien absent 0123
verifier_lien present 899999
verifier_lien absent 900000
verifier_lien absent 900001
obtenir 200 '/doc?nom=grego-lien'
! grep -q 'href="https://gregobase.net/chant/' message ||
  echec "lien GregoBase pour le maître .sil"
types
pas_autofermants
for mauvais in '..%2Fx.gabc' '%2Fetc%2Fx.gabc' 'gabc%2F..%2Fsecret.gabc' \
  'gabc%2Fsortant.gabc' 'gabc%2F149.txt' 'gabc%2Fautre.gabc'; do
  obtenir 400 "/doc?nom=arbre&partie=partes/jour.sil&fichier=$mauvais"
  contient 'chant'
  poster 400 "/doc?nom=arbre&partie=partes/jour.sil&fichier=$mauvais" \
    --data-urlencode 'source=refusé'
done
obtenir 404 '/doc?nom=arbre&partie=partes/jour.sil&fichier=monchant.gabc'
contient 'existe plus'
poster 404 '/doc?nom=arbre&partie=partes/jour.sil&fichier=monchant.gabc' \
  --data-urlencode 'source=absent'
printf 'name: Lux fulgebit;\r\n(c4) Lux(g) ful(gh)ge(hi)bit.(i) (::)\r\n' > gabc-149-modifie.gabc
poster 303 '/doc?nom=arbre&partie=partes/jour.sil&fichier=gabc/149.gabc' -D entetes \
  --data-urlencode 'source@gabc-149-modifie.gabc'
grep -qi '^location: /doc?nom=arbre&partie=partes/jour.sil&fichier=gabc/149.gabc' entetes ||
  echec "redirection d'enregistrement de chant incorrecte"
printf 'name: Lux fulgebit;\n(c4) Lux(g) ful(gh)ge(hi)bit.(i) (::)\n' > gabc-149-attendu.gabc
cmp gabc-149-attendu.gabc "$arbre/gabc/149.gabc" ||
  echec "chant GABC non enregistré ou fins de ligne non normalisées"
obtenir 200 '/doc?nom=arbre&partie=partes/jour.sil&fichier=gabc/149.gabc'
contient 'Lux fulgebit;'
# Version d'un chant GABC : l'ancien texte est conservé et consultable.
printf 'name: Lux fulgebit;\n(c4) Lux(g) ful(gh)ge(hi)bit.(i) (::)\nAl(g)le(lu)ia.(g) (::)\n' \
  > gabc-149-deux.gabc
poster 303 '/doc?nom=arbre&partie=partes/jour.sil&fichier=gabc/149.gabc' \
  --data-urlencode 'source@gabc-149-deux.gabc'
vgabc_dir=$arbre/versions/gabc/149.gabc
[ "$(find "$vgabc_dir" -maxdepth 1 -name '*.txt' | wc -l)" = 1 ] ||
  echec "version absente après modification d'un chant GABC"
vgabc=$(find "$vgabc_dir" -maxdepth 1 -name '*.txt' -printf '%f\n' | sed 's/\.txt$//')
cmp gabc-149-attendu.gabc "$vgabc_dir/$vgabc.txt" ||
  echec "ancien texte du chant GABC non conservé"
obtenir 200 "/versions?nom=arbre&partie=partes/jour.sil&fichier=gabc/149.gabc&version=$vgabc"
contient 'Lux(g) ful(gh)ge(hi)bit.(i)'
contient 'Revenir à cette version'
# Erreur de gravure située dans le chant : le lien ouvre le chant à la ligne.
mkdir -p "$arbre/gravures/gabc/149.gabc"
printf '{"etat":"echec","ligne":2,"fichier":"gabc/149.gabc","message":"Erreur dans un chant grégorien."}\n' \
  > "$arbre/gravures/gabc/149.gabc/etat.json"
obtenir 200 '/doc?nom=arbre&partie=partes/jour.sil&fichier=gabc/149.gabc'
grep -qF 'href="/doc?nom=arbre&amp;partie=partes/jour.sil&amp;fichier=gabc/149.gabc#ligne-2"' message ||
  echec "lien vers le chant et sa ligne absent"
contient 'Aller à la ligne 2'
# Plan : déplacer, retirer et annuler une ligne de niveau ou de chant par la
# route POST /plan : empreinte du parent, versions et refus.
cat > verifier-echange.lua <<'FIN'
local function lire (chemin)
  local f = assert(io.open(chemin, "rb"))
  local s = f:read("a")
  f:close()
  return s
end
local function lignes (s)
  local r, pos = {}, 1
  while pos <= #s do
    local fin = s:find("\n", pos, true)
    if fin then
      r[#r + 1] = s:sub(pos, fin)
      pos = fin + 1
    else
      r[#r + 1] = s:sub(pos)
      pos = #s + 1
    end
  end
  return r
end
local a, b = lignes(lire(arg[1])), lignes(lire(arg[2]))
local i, j = tonumber(arg[3]), tonumber(arg[4])
assert(#a == #b, "nombre de lignes différent")
for k = 1, #a do
  local attendu
  if k == i then attendu = a[j]
  elseif k == j then attendu = a[i]
  else attendu = a[k]
  end
  assert(b[k] == attendu, "ligne " .. k .. " différente")
end
FIN
cat > verifier-suppression.lua <<'FIN'
local function lire (chemin)
  local f = assert(io.open(chemin, "rb"))
  local s = f:read("a")
  f:close()
  return s
end
local function lignes (s)
  local r, pos = {}, 1
  while pos <= #s do
    local fin = s:find("\n", pos, true)
    if fin then
      r[#r + 1] = s:sub(pos, fin)
      pos = fin + 1
    else
      r[#r + 1] = s:sub(pos)
      pos = #s + 1
    end
  end
  return r
end
local a, b = lignes(lire(arg[1])), lignes(lire(arg[2]))
table.remove(a, tonumber(arg[3]))
assert(#a == #b, "nombre de lignes différent")
for k = 1, #a do
  assert(b[k] == a[k], "ligne " .. k .. " différente")
end
FIN
cat > verifier-bloc-echange.lua <<'FIN'
local function lire (chemin)
  local f = assert(io.open(chemin, "rb"))
  local s = f:read("a")
  f:close()
  return s
end
local function lignes (s)
  local r, pos = {}, 1
  while pos <= #s do
    local fin = s:find("\n", pos, true)
    if fin then
      r[#r + 1] = s:sub(pos, fin)
      pos = fin + 1
    else
      r[#r + 1] = s:sub(pos)
      pos = #s + 1
    end
  end
  return r
end
local a, b = lignes(lire(arg[1])), lignes(lire(arg[2]))
local a1, a2, b1, b2 = tonumber(arg[3]), tonumber(arg[4]),
  tonumber(arg[5]), tonumber(arg[6])
local attendu = {}
local function ajouter (debut, fin)
  for i = debut, fin do attendu[#attendu + 1] = a[i] end
end
ajouter(1, a1 - 1)
ajouter(b1, b2)
ajouter(a2 + 1, b1 - 1)
ajouter(a1, a2)
ajouter(b2 + 1, #a)
assert(#attendu == #b, "nombre de lignes différent")
for k = 1, #attendu do
  assert(b[k] == attendu[k], "ligne " .. k .. " différente")
end
FIN
cat > verifier-bloc-suppression.lua <<'FIN'
local function lire (chemin)
  local f = assert(io.open(chemin, "rb"))
  local s = f:read("a")
  f:close()
  return s
end
local function lignes (s)
  local r, pos = {}, 1
  while pos <= #s do
    local fin = s:find("\n", pos, true)
    if fin then
      r[#r + 1] = s:sub(pos, fin)
      pos = fin + 1
    else
      r[#r + 1] = s:sub(pos)
      pos = #s + 1
    end
  end
  return r
end
local a, b = lignes(lire(arg[1])), lignes(lire(arg[2]))
local debut, fin = tonumber(arg[3]), tonumber(arg[4])
local attendu = {}
for i = 1, debut - 1 do attendu[#attendu + 1] = a[i] end
for i = fin + 1, #a do attendu[#attendu + 1] = a[i] end
assert(#attendu == #b, "nombre de lignes différent")
for k = 1, #attendu do
  assert(b[k] == attendu[k], "ligne " .. k .. " différente")
end
FIN
cat > verifier-message-plan.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
local d = assert(DecodeJson(s))
assert(type(d.message) == "string", "message du plan absent")
for i = 2, #arg do
  assert(d.message:find(arg[i], 1, true),
    "message du plan sans « " .. arg[i] .. " » : " .. d.message)
end
FIN
message_plan () {
  sh "$exe" -i verifier-message-plan.lua message "$@"
}
empreinte_locale () {
  sha256sum "$1" | cut -d' ' -f1
}
plan=$docs/plan/libre
mkdir -p "$plan/partes" "$plan/gabc"
printf '{"type":"libre","titre":"Plan"}\n' > "$docs/plan/reglages.json"
cat > "$plan/document.sil" <<'FIN'
\begin{document}
% avant les inclusions
\include[src=partes/a.sil]% A
% au milieu
\include[src=partes/b.sil]% B avec espaces   
\include[src=partes/c.sil]% C
% \include[src=partes/fantome.sil]% Commentee
%{
\include[src=partes/fantome.sil]% Bloc
%}
\end{document}
FIN
cat > "$plan/partes/a.sil" <<'FIN'
\dies[clavis=a]{Jour A}
% commentaire
\cantus{gabc/1.gabc}% Introitus : Premier
% ligne entre
\cantus{gabc/2.gabc}% Graduate : Deuxieme
%{
\cantus{gabc/fantome.gabc}% Dans bloc
%}
\cantus{gabc/3.gabc}% Alleluia : Trois
% \cantus{gabc/commente.gabc}% Commentee
FIN
printf '\\dies[clavis=b]{Jour B}\n\\cantus{gabc/1.gabc}%% Introitus : Premier\n' \
  > "$plan/partes/b.sil"
printf '\\dies[clavis=c]{Jour C}\n' > "$plan/partes/c.sil"
printf '(c4) Al(g)le(lu)ia.(g) (::)\n' > "$plan/gabc/1.gabc"
printf '(c4) De(g)ux (::)\n' > "$plan/gabc/2.gabc"
printf '(c4) Trois(g) (::)\n' > "$plan/gabc/3.gabc"
cp "$plan/document.sil" plan-doc-orig.sil
cp "$plan/partes/a.sil" plan-a-orig.sil
sha_doc=$(empreinte_locale "$plan/document.sil")
sha_a=$(empreinte_locale "$plan/partes/a.sil")

# Arbre : ligne de l'include dans le parent et empreinte du fichier.
obtenir 200 '/arbre?nom=plan'
contient '"ligne":3'
contient '"ligne":5'
contient "\"empreinte\":\"$sha_doc\""
obtenir 200 '/arbre?nom=plan&partie=partes/a.sil'
contient '"ligne":3'
contient '"ligne":5'
contient '"ligne":9'
! grep -q 'fantome' message || echec "cantus d'un bloc de commentaire listé"
! grep -q 'commente' message || echec "cantus commenté listé"

# Route unique en POST, refus d'origine, d'hôte, de genre, de ligne, d'empreinte.
obtenir 404 '/plan?nom=plan'
obtenir 403 '/plan?nom=plan' -H 'Origin: http://exemple.invalid' \
  -d operation=monter -d genre=include -d ligne=5 -d "empreinte=$sha_doc"
obtenir 403 '/plan?nom=plan' -d operation=monter -d genre=include -d ligne=5 \
  -d "empreinte=$sha_doc"
obtenir 403 '/plan?nom=plan' -H "Host: exemple.invalid:$port" -H "Origin: $url" \
  -d operation=monter -d genre=include -d ligne=5 -d "empreinte=$sha_doc"
poster 400 '/plan?nom=plan' -d operation=inconnue -d genre=include -d ligne=5 \
  -d "empreinte=$sha_doc"
poster 400 '/plan?nom=plan' -d operation=monter -d genre=autre -d ligne=5 \
  -d "empreinte=$sha_doc"
poster 400 '/plan?nom=plan' -d operation=monter -d genre=include -d ligne=abc \
  -d "empreinte=$sha_doc"
poster 400 '/plan?nom=plan' -d operation=monter -d genre=include -d ligne=0 \
  -d "empreinte=$sha_doc"
poster 400 '/plan?nom=plan' -d operation=monter -d genre=include -d ligne=5
contient 'empreinte'
poster 409 '/plan?nom=plan' -d operation=monter -d genre=include -d ligne=5 \
  -d "empreinte=0000"
contient 'Le texte a changé entre-temps : rechargez la page.'
cmp plan-doc-orig.sil "$plan/document.sil" || echec "refus ayant modifié le maître"
poster 400 '/plan?nom=plan&partie=..%2Fx.sil' -d operation=monter \
  -d genre=include -d ligne=1 -d "empreinte=$sha_doc"
poster 404 '/plan?nom=plan&partie=partes/absent.sil' -d operation=monter \
  -d genre=include -d ligne=1 -d "empreinte=$sha_doc"

# Monter et descendre un niveau : échange des lignes, commentaires compris,
# reste du fichier intact, version précédente gardée.
poster 200 '/plan?nom=plan' -d operation=monter -d genre=include -d ligne=5 \
  -d "empreinte=$sha_doc"
message_plan 'Jour B' 'monté'
sh "$exe" -i verifier-echange.lua plan-doc-orig.sil "$plan/document.sil" 3 5
vdir=$plan/versions/document.sil
[ "$(find "$vdir" -maxdepth 1 -name '*.txt' | wc -l)" = 1 ] ||
  echec "version précédente absente après déplacement"
vfichier=$(find "$vdir" -maxdepth 1 -name '*.txt' | head -n 1)
cmp plan-doc-orig.sil "$vfichier" || echec "version précédente différente"
sha_doc2=$(empreinte_locale "$plan/document.sil")
poster 200 '/plan?nom=plan' -d operation=descendre -d genre=include -d ligne=3 \
  -d "empreinte=$sha_doc2"
message_plan 'Jour B' 'descendu'
cmp plan-doc-orig.sil "$plan/document.sil" || echec "aller-retour non fidèle"
poster 400 '/plan?nom=plan' -d operation=monter -d genre=include -d ligne=3 \
  -d "empreinte=$sha_doc"
contient 'déjà le premier'
poster 400 '/plan?nom=plan' -d operation=descendre -d genre=include -d ligne=6 \
  -d "empreinte=$sha_doc"
contient 'déjà le dernier'
for ligne in 2 7 9; do
  poster 400 '/plan?nom=plan' -d operation=monter -d genre=include -d ligne="$ligne" \
    -d "empreinte=$sha_doc"
  contient 'plus un élément'
  poster 400 '/plan?nom=plan' -d operation=retirer -d genre=include -d ligne="$ligne" \
    -d "empreinte=$sha_doc"
  contient 'plus un élément'
done
cmp plan-doc-orig.sil "$plan/document.sil" || echec "ligne de commentaire touchée"

# Retirer un niveau : seule la ligne part, le fichier reste, puis annuler.
poster 200 '/plan?nom=plan' -d operation=retirer -d genre=include -d ligne=5 \
  -d "empreinte=$sha_doc"
message_plan 'Jour B' 'a été retiré.'
sh "$exe" -i verifier-suppression.lua plan-doc-orig.sil "$plan/document.sil" 5
test -f "$plan/partes/b.sil" || echec "fichier du jour effacé du disque"
cmp plan-a-orig.sil "$plan/partes/a.sil" || echec "autre fichier modifié"
sha_apres=$(empreinte_locale "$plan/document.sil")
poster 200 '/plan?nom=plan' -d operation=annuler \
  --data-urlencode 'source@plan-doc-orig.sil' -d "empreinte=$sha_apres"
message_plan 'Texte précédent rétabli.'
cmp plan-doc-orig.sil "$plan/document.sil" || echec "annuler n'a pas rétabli"
poster 400 '/plan?nom=plan' -d operation=annuler -d "empreinte=$sha_doc"
contient 'texte précédent'
# Annuler refusé si le fichier a changé entre-temps.
poster 200 '/plan?nom=plan' -d operation=retirer -d genre=include -d ligne=5 \
  -d "empreinte=$sha_doc"
sha_retrait=$(empreinte_locale "$plan/document.sil")
printf '\n%% modifié entre-temps\n' >> "$plan/document.sil"
poster 409 '/plan?nom=plan' -d operation=annuler \
  --data-urlencode 'source@plan-doc-orig.sil' -d "empreinte=$sha_retrait"
contient 'Le texte a changé entre-temps : rechargez la page.'
grep -q 'modifié entre-temps' "$plan/document.sil" ||
  echec "annuler refusé a modifié le fichier"
cp plan-doc-orig.sil "$plan/document.sil"

# Chants : monter, descendre, retirer, annuler ; commentaires et blocs ignorés.
poster 400 '/plan?nom=plan&partie=partes/a.sil' -d operation=monter \
  -d genre=cantus -d ligne=7 -d "empreinte=$sha_a"
contient 'plus un élément'
poster 400 '/plan?nom=plan&partie=partes/a.sil' -d operation=retirer \
  -d genre=cantus -d ligne=10 -d "empreinte=$sha_a"
contient 'plus un élément'
poster 200 '/plan?nom=plan&partie=partes/a.sil' -d operation=monter \
  -d genre=cantus -d ligne=5 -d "empreinte=$sha_a"
message_plan 'Graduate : Deuxieme' 'monté'
sh "$exe" -i verifier-bloc-echange.lua plan-a-orig.sil "$plan/partes/a.sil" 3 4 5 8
vdir_a=$plan/versions/partes/a.sil
[ "$(find "$vdir_a" -maxdepth 1 -name '*.txt' | wc -l)" = 1 ] ||
  echec "version précédente du jour absente"
sha_a2=$(empreinte_locale "$plan/partes/a.sil")
poster 200 '/plan?nom=plan&partie=partes/a.sil' -d operation=descendre \
  -d genre=cantus -d ligne=3 -d "empreinte=$sha_a2"
cmp plan-a-orig.sil "$plan/partes/a.sil" || echec "aller-retour du chant non fidèle"
poster 400 '/plan?nom=plan&partie=partes/a.sil' -d operation=monter \
  -d genre=cantus -d ligne=3 -d "empreinte=$sha_a"
contient 'déjà le premier'
poster 400 '/plan?nom=plan&partie=partes/a.sil' -d operation=descendre \
  -d genre=cantus -d ligne=9 -d "empreinte=$sha_a"
contient 'déjà le dernier'
poster 200 '/plan?nom=plan&partie=partes/a.sil' -d operation=retirer \
  -d genre=cantus -d ligne=5 -d "empreinte=$sha_a"
message_plan 'Graduate : Deuxieme' 'a été retiré.'
sh "$exe" -i verifier-bloc-suppression.lua plan-a-orig.sil "$plan/partes/a.sil" 5 8
test -f "$plan/gabc/2.gabc" || echec "fichier GABC effacé par le retrait"
sha_a_apres=$(empreinte_locale "$plan/partes/a.sil")
poster 200 '/plan?nom=plan&partie=partes/a.sil' -d operation=annuler \
  --data-urlencode 'source@plan-a-orig.sil' -d "empreinte=$sha_a_apres"
cmp plan-a-orig.sil "$plan/partes/a.sil" || echec "annuler le chant non fidèle"

# Fins de ligne CRLF conservées octet pour octet lors d'un échange.
plan_crlf=$docs/plan-crlf/libre
mkdir -p "$plan_crlf/partes"
printf '{"type":"libre","titre":"Plan CRLF"}\n' > "$docs/plan-crlf/reglages.json"
printf '\\begin{document}\r\n\\include[src=partes/x.sil]%% X\r\n%% entre\r\n\\include[src=partes/y.sil]%% Y\r\n\\end{document}\r\n' \
  > "$plan_crlf/document.sil"
printf 'X\r\n' > "$plan_crlf/partes/x.sil"
printf 'Y\r\n' > "$plan_crlf/partes/y.sil"
cp "$plan_crlf/document.sil" plan-crlf-orig.sil
sha_crlf=$(empreinte_locale "$plan_crlf/document.sil")
poster 200 '/plan?nom=plan-crlf' -d operation=monter -d genre=include -d ligne=4 \
  -d "empreinte=$sha_crlf"
sh "$exe" -i verifier-echange.lua plan-crlf-orig.sil "$plan_crlf/document.sil" 2 4

# Blocs de chant : versets et invocations déplacés et retirés avec leur
# chant, ligne fautive refusée, dernière ligne sans saut de ligne.
cat > verifier-blocs.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
local p = assert(DecodeJson(s))
assert(#p == 4, "quatre chants attendus")
assert(p[1].lignes == 3, "bloc du chant 1 : " .. tostring(p[1].lignes))
assert(p[2].lignes == 2, "bloc du chant 2 : " .. tostring(p[2].lignes))
assert(p[3].lignes == 5, "bloc du chant 3 : " .. tostring(p[3].lignes))
assert(p[4].lignes == 1, "bloc du chant 4 : " .. tostring(p[4].lignes))
FIN
blocs=$docs/plan-blocs/libre
mkdir -p "$blocs/partes" "$blocs/gabc"
printf '{"type":"libre","titre":"Plan blocs"}\n' > "$docs/plan-blocs/reglages.json"
printf '\\begin{document}\n\\include[src=partes/jour.sil]%% Jour\n\\end{document}\n' \
  > "$blocs/document.sil"
cat > "$blocs/partes/jour.sil" <<'FIN'
\dies[clavis=j]{Jour}
\cantus{gabc/1.gabc}% Introitus : Avec versets
\versus{1. Premier verset}
\versus{2. Deuxieme verset}

\cantus{gabc/2.gabc}% Graduate : Deux lignes
\versus{Reponse}
\cantus{gabc/3.gabc}% Supplicatio : Avec invocations
\invocationes{
\invocatio{Une}
\invocatio{Deux}
}
\cantus{gabc/4.gabc}% Alleluia : Dernier
FIN
for i in 1 2 3 4; do
  printf '(c4) Al(g)le(lu)ia.(g) (::)\n' > "$blocs/gabc/$i.gabc"
done
cp "$blocs/partes/jour.sil" blocs-jour-orig.sil
sha_blocs=$(empreinte_locale "$blocs/partes/jour.sil")
obtenir 200 '/arbre?nom=plan-blocs&partie=partes/jour.sil'
sh "$exe" -i verifier-blocs.lua message
# Chant avec versets déplacé (descendre) puis remis.
poster 200 '/plan?nom=plan-blocs&partie=partes/jour.sil' -d operation=descendre \
  -d genre=cantus -d ligne=2 -d "empreinte=$sha_blocs"
message_plan 'Avec versets' 'descendu'
sh "$exe" -i verifier-bloc-echange.lua blocs-jour-orig.sil \
  "$blocs/partes/jour.sil" 2 4 6 7
# Chant avec invocations déplacé (monter).
cp blocs-jour-orig.sil "$blocs/partes/jour.sil"
poster 200 '/plan?nom=plan-blocs&partie=partes/jour.sil' -d operation=monter \
  -d genre=cantus -d ligne=8 -d "empreinte=$sha_blocs"
message_plan 'Avec invocations' 'monté'
sh "$exe" -i verifier-bloc-echange.lua blocs-jour-orig.sil \
  "$blocs/partes/jour.sil" 6 7 8 12
# Chant avec versets retiré (le bloc entier, pas la ligne vide finale).
cp blocs-jour-orig.sil "$blocs/partes/jour.sil"
poster 200 '/plan?nom=plan-blocs&partie=partes/jour.sil' -d operation=retirer \
  -d genre=cantus -d ligne=2 -d "empreinte=$sha_blocs"
message_plan 'Avec versets' 'a été retiré.'
sh "$exe" -i verifier-bloc-suppression.lua blocs-jour-orig.sil \
  "$blocs/partes/jour.sil" 2 4
# Chant avec invocations retiré, puis annulé : le bloc entier revient.
cp blocs-jour-orig.sil "$blocs/partes/jour.sil"
poster 200 '/plan?nom=plan-blocs&partie=partes/jour.sil' -d operation=retirer \
  -d genre=cantus -d ligne=8 -d "empreinte=$sha_blocs"
message_plan 'Avec invocations' 'a été retiré.'
sh "$exe" -i verifier-bloc-suppression.lua blocs-jour-orig.sil \
  "$blocs/partes/jour.sil" 8 12
sha_invoc=$(empreinte_locale "$blocs/partes/jour.sil")
poster 200 '/plan?nom=plan-blocs&partie=partes/jour.sil' -d operation=annuler \
  --data-urlencode 'source@blocs-jour-orig.sil' -d "empreinte=$sha_invoc"
cmp blocs-jour-orig.sil "$blocs/partes/jour.sil" ||
  echec "annuler n'a pas rétabli le bloc d'invocations"

# Dernière ligne sans saut de ligne : échange et retraits de blocs.
fin=$docs/plan-fin/libre
mkdir -p "$fin/partes"
printf '{"type":"libre","titre":"Plan fin"}\n' > "$docs/plan-fin/reglages.json"
printf '\\begin{document}\n\\include[src=partes/jour.sil]%% Jour\n\\end{document}\n' \
  > "$fin/document.sil"
printf '\\cantus{gabc/1.gabc}%% Un\n\\versus{A}\n\\cantus{gabc/2.gabc}%% Deux\n\\versus{B}' \
  > "$fin/partes/jour.sil"
cp "$fin/partes/jour.sil" fin-orig.sil
sha_fin=$(empreinte_locale "$fin/partes/jour.sil")
poster 200 '/plan?nom=plan-fin&partie=partes/jour.sil' -d operation=monter \
  -d genre=cantus -d ligne=3 -d "empreinte=$sha_fin"
printf '\\cantus{gabc/2.gabc}%% Deux\n\\versus{B}\n\\cantus{gabc/1.gabc}%% Un\n\\versus{A}' \
  > fin-attendu.sil
cmp fin-attendu.sil "$fin/partes/jour.sil" ||
  echec "échange des blocs sans saut de ligne final incorrect"
cp fin-orig.sil "$fin/partes/jour.sil"
poster 200 '/plan?nom=plan-fin&partie=partes/jour.sil' -d operation=retirer \
  -d genre=cantus -d ligne=1 -d "empreinte=$sha_fin"
printf '\\cantus{gabc/2.gabc}%% Deux\n\\versus{B}' > fin-attendu.sil
cmp fin-attendu.sil "$fin/partes/jour.sil" ||
  echec "retrait du premier bloc sans saut de ligne final incorrect"
cp fin-orig.sil "$fin/partes/jour.sil"
poster 200 '/plan?nom=plan-fin&partie=partes/jour.sil' -d operation=retirer \
  -d genre=cantus -d ligne=3 -d "empreinte=$sha_fin"
printf '\\cantus{gabc/1.gabc}%% Un\n\\versus{A}\n' > fin-attendu.sil
cmp fin-attendu.sil "$fin/partes/jour.sil" ||
  echec "retrait du dernier bloc sans saut de ligne final incorrect"

# Ligne portant deux éléments ou un autre texte que l'élément et son
# commentaire : refus pour déplacer comme pour retirer.
refus=$docs/plan-refus/libre
mkdir -p "$refus/partes"
printf '{"type":"libre","titre":"Plan refus"}\n' > "$docs/plan-refus/reglages.json"
printf '\\begin{document}\n\\include[src=partes/jour.sil]%% Jour\n\\end{document}\n' \
  > "$refus/document.sil"
cat > "$refus/partes/jour.sil" <<'FIN'
\dies{Refus}
\cantus{gabc/1.gabc} \cantus{gabc/2.gabc}% Deux chants
\cantus{gabc/3.gabc} % commentaire valide
texte \cantus{gabc/4.gabc}% Texte avant
\cantus{gabc/5.gabc} \tabula{}% Texte apres
\include[src=a.sil] \include[src=b.sil]% Deux inclusions
\include[src=c.sil] \tabula{}% Texte apres inclusion
FIN
cp "$refus/partes/jour.sil" refus-jour-orig.sil
sha_refus=$(empreinte_locale "$refus/partes/jour.sil")
for cas in 'cantus:2' 'cantus:4' 'cantus:5' 'include:6' 'include:7'; do
  genre=${cas%%:*}
  ligne=${cas##*:}
  for operation in monter descendre retirer; do
    poster 400 '/plan?nom=plan-refus&partie=partes/jour.sil' \
      -d operation="$operation" -d genre="$genre" -d ligne="$ligne" \
      -d "empreinte=$sha_refus"
    contient 'Cette ligne contient autre chose : modifiez-la dans le texte.'
  done
done
cmp refus-jour-orig.sil "$refus/partes/jour.sil" ||
  echec "un refus de ligne modifiée a touché le fichier"

# Ajouter un jour : dialogue de titre, fichier libre dans le dossier du jour
# voisin, inclusion dans le parent, refus et nettoyage en cas d'échec.
cat > verifier-partie-jour.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
local d = assert(DecodeJson(s))
assert(d.partie == arg[2], "partie du jour ajoutée : " .. tostring(d.partie))
FIN
jours=$docs/plan-jours/libre
mkdir -p "$jours/partes/periode"
printf '{"type":"libre","titre":"Plan jours"}\n' > "$docs/plan-jours/reglages.json"
printf '\\begin{document}\n\\include[src=partes/periode.sil]%% Periode\n\\end{document}\n' \
  > "$jours/document.sil"
cat > "$jours/partes/periode.sil" <<'FIN'
% Periode
\include[src=partes/periode/a.sil]% Jour A
\include[src=partes/periode/b.sil]% Jour B
FIN
printf '\\dies[clavis=a]{Jour A}\n' > "$jours/partes/periode/a.sil"
printf '\\dies[clavis=jour]{Jour B}\n' > "$jours/partes/periode/b.sil"
cp "$jours/partes/periode.sil" periode-orig.sil
sha_periode=$(empreinte_locale "$jours/partes/periode.sil")
obtenir 200 '/arbre?nom=plan-jours'
[ "$(grep -o '"jour":true' message | wc -l)" = 2 ] ||
  echec "deux jours attendus dans l'arbre"
grep -q '"partie":"partes\\/periode.sil"' message ||
  echec "periode absente de l'arbre"
# Refus de titre et d'empreinte, sans fichier créé ni parent modifié.
for mauvais in '' '   '; do
  poster 400 '/plan?nom=plan-jours&partie=partes/periode.sil' \
    -d operation=ajouter-jour -d genre=include -d ligne=2 \
    -d "empreinte=$sha_periode" --data-urlencode "titre=$mauvais"
  contient 'titre'
done
for mauvais in 'a\b' 'a{b' 'a}b' 'a%b' $'a\nb'; do
  poster 400 '/plan?nom=plan-jours&partie=partes/periode.sil' \
    -d operation=ajouter-jour -d genre=include -d ligne=2 \
    -d "empreinte=$sha_periode" --data-urlencode "titre=$mauvais"
  contient 'Le titre ne peut pas contenir'
done
poster 409 '/plan?nom=plan-jours&partie=partes/periode.sil' \
  -d operation=ajouter-jour -d genre=include -d ligne=2 \
  -d "empreinte=0000" --data-urlencode 'titre=Refus'
contient 'Le texte a changé entre-temps : rechargez la page.'
poster 400 '/plan?nom=plan-jours&partie=..%2Fx.sil' \
  -d operation=ajouter-jour -d genre=include -d ligne=2 \
  -d "empreinte=$sha_periode" --data-urlencode 'titre=Refus'
cmp periode-orig.sil "$jours/partes/periode.sil" ||
  echec "refus d'ajout de jour ayant modifié le parent"
test ! -e "$jours/partes/periode/jour.sil" ||
  echec "fichier de jour créé après un refus"
# Ajout après le jour A : clavis jour déjà pris par B, nom jour-2 libre.
poster 200 '/plan?nom=plan-jours&partie=partes/periode.sil' \
  -d operation=ajouter-jour -d genre=include -d ligne=2 \
  -d "empreinte=$sha_periode" --data-urlencode 'titre=Fête des anges'
message_plan 'Fête des anges' 'ajouté'
sh "$exe" -i verifier-partie-jour.lua message partes/periode/jour-2.sil
printf '\\dies[clavis=jour-2]{Fête des anges}\n' > jour-attendu.sil
cmp jour-attendu.sil "$jours/partes/periode/jour-2.sil" ||
  echec "contenu du nouveau jour incorrect"
cat > periode-attendu.sil <<'FIN'
% Periode
\include[src=partes/periode/a.sil]% Jour A
\include[src=partes/periode/jour-2.sil]% Fête des anges
\include[src=partes/periode/b.sil]% Jour B
FIN
cmp periode-attendu.sil "$jours/partes/periode.sil" ||
  echec "inclusion du nouveau jour mal placée"
vper=$jours/versions/partes/periode.sil
[ "$(find "$vper" -maxdepth 1 -name '*.txt' | wc -l)" = 1 ] ||
  echec "version précédente du parent absente après ajout"
cmp periode-orig.sil "$(find "$vper" -maxdepth 1 -name '*.txt' | head -n 1)" ||
  echec "version précédente du parent différente"
# Ajout à la fin de la période (sans ligne) : après la dernière inclusion.
sha_periode2=$(empreinte_locale "$jours/partes/periode.sil")
poster 200 '/plan?nom=plan-jours&partie=partes/periode.sil' \
  -d operation=ajouter-jour -d genre=include \
  -d "empreinte=$sha_periode2" --data-urlencode 'titre=Dernier jour'
message_plan 'Dernier jour' 'ajouté'
sh "$exe" -i verifier-partie-jour.lua message partes/periode/jour-3.sil
printf '\\dies[clavis=jour-3]{Dernier jour}\n' > jour-attendu.sil
cmp jour-attendu.sil "$jours/partes/periode/jour-3.sil" ||
  echec "contenu du jour ajouté à la fin incorrect"
cat > periode-attendu.sil <<'FIN'
% Periode
\include[src=partes/periode/a.sil]% Jour A
\include[src=partes/periode/jour-2.sil]% Fête des anges
\include[src=partes/periode/b.sil]% Jour B
\include[src=partes/periode/jour-3.sil]% Dernier jour
FIN
cmp periode-attendu.sil "$jours/partes/periode.sil" ||
  echec "jour de fin mal inclus"
# Un fichier existant n'est jamais écrasé : jour-4.sil présent, jour-5 créé.
printf 'sentinel\n' > "$jours/partes/periode/jour-4.sil"
sha_periode3=$(empreinte_locale "$jours/partes/periode.sil")
poster 200 '/plan?nom=plan-jours&partie=partes/periode.sil' \
  -d operation=ajouter-jour -d genre=include -d ligne=2 \
  -d "empreinte=$sha_periode3" --data-urlencode 'titre=Encadre'
sh "$exe" -i verifier-partie-jour.lua message partes/periode/jour-5.sil
printf 'sentinel\n' > jour-attendu.sil
cmp jour-attendu.sil "$jours/partes/periode/jour-4.sil" ||
  echec "fichier existant écrasé par l'ajout d'un jour"
printf '\\dies[clavis=jour-5]{Encadre}\n' > jour-attendu.sil
cmp jour-attendu.sil "$jours/partes/periode/jour-5.sil" ||
  echec "nom libre non choisi après un fichier existant"
# Seconde écriture en échec : aucun fichier orphelin ne reste.
echec_jour=$docs/plan-echec/libre
mkdir -p "$echec_jour/partes/periode"
printf '{"type":"libre","titre":"Plan echec"}\n' > "$docs/plan-echec/reglages.json"
printf '\\begin{document}\n\\include[src=partes/periode.sil]%% Periode\n\\end{document}\n' \
  > "$echec_jour/document.sil"
{
  printf '%% Periode\n\\include[src=partes/periode/a.sil]%% A\n'
  head -c 1048576 /dev/zero | tr '\0' 'a'
  printf '\n'
} > "$echec_jour/partes/periode.sil"
printf '\\dies[clavis=a]{A}\n' > "$echec_jour/partes/periode/a.sil"
sha_echec=$(empreinte_locale "$echec_jour/partes/periode.sil")
cp "$echec_jour/partes/periode.sil" periode-echec-orig.sil
poster 400 '/plan?nom=plan-echec&partie=partes/periode.sil' \
  -d operation=ajouter-jour -d genre=include -d ligne=2 \
  -d "empreinte=$sha_echec" --data-urlencode 'titre=Trop long'
contient '1 Mo'
test ! -e "$echec_jour/partes/periode/jour.sil" ||
  echec "fichier orphelin laissé après l'échec du parent"
cmp periode-echec-orig.sil "$echec_jour/partes/periode.sil" ||
  echec "parent modifié malgré l'échec de l'ajout"

# Chants : recherche serveur sur le cache, ajout après un bloc ou à la fin,
# correction du cache, fichier existant jamais écrasé, chant à saisir.
cat > verifier-ouvrir-chant.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
local d = assert(DecodeJson(s))
assert(d.ouvrir == arg[2], "fichier à ouvrir : " .. tostring(d.ouvrir))
FIN
chants_doc=$docs/plan-chants/libre
mkdir -p "$chants_doc/partes" "$chants_doc/gabc"
printf '{"type":"libre","titre":"Plan chants"}\n' > "$docs/plan-chants/reglages.json"
printf '\\begin{document}\n\\include[src=partes/jour.sil]%% Jour\n\\end{document}\n' \
  > "$chants_doc/document.sil"
cat > "$chants_doc/partes/jour.sil" <<'FIN'
\dies[clavis=j]{Jour}
\cantus{gabc/1.gabc}% Introitus : Premier
\versus{1. Verset}
\cantus{gabc/2.gabc}% Graduate : Deuxieme
\invocationes{
\invocatio{Une}
}
\cantus{gabc/3.gabc}% Alleluia : Trois
FIN
for i in 1 2 3; do
  printf '(c4) Al(g) (::)\n' > "$chants_doc/gabc/$i.gabc"
done
cp "$chants_doc/partes/jour.sil" chants-jour-orig.sil
sha_chants=$(empreinte_locale "$chants_doc/partes/jour.sil")

# Recherche : casse, accents, æ = ae, genre affiché, bornée à 50.
obtenir 200 '/chants?nom=plan-chants&requete=LUX%20%C3%86TERNA'
contient '"disponibles":true'
contient '"id":"241"'
contient '"titre":"Lux aeterna"'
contient '"genre":"Communio"'
obtenir 200 '/chants?nom=plan-chants&requete=CAELO'
contient '"id":"19928"'
obtenir 200 '/chants?nom=plan-chants&requete=c%C3%A6lo'
contient '"id":"19928"'
obtenir 200 '/chants?nom=plan-chants&requete=a'
[ "$(grep -o '"id":' message | wc -l)" -le 50 ] ||
  echec "recherche de chants : plus de 50 résultats"
obtenir 200 '/chants?nom=plan-chants&requete=zzzzintrouvable'
grep -qF '"chants":[]' message || echec '"chants":[] absent de la réponse'

# Ajout après un chant avec versets : la correction locale du cache (447) est
# écrite dans gabc/447.gabc et la ligne a la forme du générateur.
poster 200 '/plan?nom=plan-chants&partie=partes/jour.sil' \
  -d operation=ajouter-chant -d genre=cantus -d ligne=2 -d id=447 \
  -d "empreinte=$sha_chants"
message_plan 'Psalmus' 'ajouté'
cat > chants-jour-attendu.sil <<'FIN'
\dies[clavis=j]{Jour}
\cantus{gabc/1.gabc}% Introitus : Premier
\versus{1. Verset}
\cantus{gabc/447.gabc}% Psalmus : Deus Deus meus (Ps. 21 - Textus antiquus)
\cantus{gabc/2.gabc}% Graduate : Deuxieme
\invocationes{
\invocatio{Une}
}
\cantus{gabc/3.gabc}% Alleluia : Trois
FIN
cmp chants-jour-attendu.sil "$chants_doc/partes/jour.sil" ||
  echec "ajout après un chant avec versets mal placé ou mal commenté"
cat > lire-correction.lua <<'FIN'
package.path = arg[1] .. "/?.lua;" .. arg[1] .. "/../?.lua;" .. package.path
local sqlite = require("lsqlite3")
local cache = require("gabc_cache")
local db = assert(sqlite.open(arg[2] .. "/cache/gregobase.sqlite", sqlite.OPEN_READONLY))
local gabc = cache.read_gabc(db, tonumber(arg[3]), arg[2] .. "/")
io.write(gabc)
FIN
if [ -n "$src_generateur" ] && [ -f "$src_generateur/gabc_cache.lua" ]; then
  sh "$exe" -i lire-correction.lua "$src_generateur" donnees 447 > attendu-447.gabc
  cmp attendu-447.gabc "$chants_doc/gabc/447.gabc" ||
    echec "correction du cache non écrite dans gabc/447.gabc"
else
  grep -q '^name:' "$chants_doc/gabc/447.gabc" ||
    echec "correction du cache non écrite dans gabc/447.gabc"
fi

# Ajout après un chant avec invocations : après le bloc entier.
cp chants-jour-orig.sil "$chants_doc/partes/jour.sil"
poster 200 '/plan?nom=plan-chants&partie=partes/jour.sil' \
  -d operation=ajouter-chant -d genre=cantus -d ligne=4 -d id=132 \
  -d "empreinte=$sha_chants"
message_plan 'Introitus : Ad te levavi' 'ajouté'
cat > chants-jour-attendu.sil <<'FIN'
\dies[clavis=j]{Jour}
\cantus{gabc/1.gabc}% Introitus : Premier
\versus{1. Verset}
\cantus{gabc/2.gabc}% Graduate : Deuxieme
\invocationes{
\invocatio{Une}
}
\cantus{gabc/132.gabc}% Introitus : Ad te levavi
\cantus{gabc/3.gabc}% Alleluia : Trois
FIN
cmp chants-jour-attendu.sil "$chants_doc/partes/jour.sil" ||
  echec "ajout après un chant avec invocations mal placé"
test -f "$chants_doc/gabc/132.gabc" || echec "gabc/132.gabc absent"

# Ajout à la fin du jour : un gabc/917.gabc existant n'est jamais écrasé.
cp chants-jour-orig.sil "$chants_doc/partes/jour.sil"
printf 'correction utilisateur\n' > "$chants_doc/gabc/917.gabc"
poster 200 '/plan?nom=plan-chants&partie=partes/jour.sil' \
  -d operation=ajouter-chant -d genre=cantus -d id=917 \
  -d "empreinte=$sha_chants"
message_plan 'Introitus : Lux fulgebit' 'ajouté'
cat > chants-jour-attendu.sil <<'FIN'
\dies[clavis=j]{Jour}
\cantus{gabc/1.gabc}% Introitus : Premier
\versus{1. Verset}
\cantus{gabc/2.gabc}% Graduate : Deuxieme
\invocationes{
\invocatio{Une}
}
\cantus{gabc/3.gabc}% Alleluia : Trois
\cantus{gabc/917.gabc}% Introitus : Lux fulgebit
FIN
cmp chants-jour-attendu.sil "$chants_doc/partes/jour.sil" ||
  echec "ajout à la fin du jour incorrect"
printf 'correction utilisateur\n' > chants-gabc-attendu.gabc
cmp chants-gabc-attendu.gabc "$chants_doc/gabc/917.gabc" ||
  echec "gabc/917.gabc existant écrasé"
test ! -e "$chants_doc/versions/gabc/917.gabc" ||
  echec "version créée pour un gabc existant non modifié"

# Chant à saisir : GABC minimal valide, nom libre, ligne ajoutée, ouverture.
cp chants-jour-orig.sil "$chants_doc/partes/jour.sil"
printf 'sentinel manuel\n' > "$chants_doc/gabc/chant.gabc"
poster 200 '/plan?nom=plan-chants&partie=partes/jour.sil' \
  -d operation=ajouter-chant -d genre=cantus \
  --data-urlencode 'titre=Mon chant' -d genre_chant=Antiphona \
  -d "empreinte=$sha_chants"
sh "$exe" -i verifier-ouvrir-chant.lua message gabc/chant-2.gabc
message_plan 'Antiphona : Mon chant' 'ajouté'
cat > chant-minimal-attendu.gabc <<'FIN'
name:Mon chant;
office-part:Antiphona;
%%
(c4) A(g) (::)
FIN
cmp chant-minimal-attendu.gabc "$chants_doc/gabc/chant-2.gabc" ||
  echec "gabc minimal du chant à saisir incorrect"
printf 'sentinel manuel\n' > chants-gabc-attendu.gabc
cmp chants-gabc-attendu.gabc "$chants_doc/gabc/chant.gabc" ||
  echec "fichier gabc existant écrasé par la saisie"
cat > chants-jour-attendu.sil <<'FIN'
\dies[clavis=j]{Jour}
\cantus{gabc/1.gabc}% Introitus : Premier
\versus{1. Verset}
\cantus{gabc/2.gabc}% Graduate : Deuxieme
\invocationes{
\invocatio{Une}
}
\cantus{gabc/3.gabc}% Alleluia : Trois
\cantus{gabc/chant-2.gabc}% Antiphona : Mon chant
FIN
cmp chants-jour-attendu.sil "$chants_doc/partes/jour.sil" ||
  echec "chant à saisir non ajouté à la fin du jour"
# Refus de saisie incomplète ou avec point-virgule.
cp chants-jour-orig.sil "$chants_doc/partes/jour.sil"
poster 400 '/plan?nom=plan-chants&partie=partes/jour.sil' \
  -d operation=ajouter-chant -d genre=cantus -d genre_chant=Antiphona \
  -d "empreinte=$sha_chants"
contient 'titre'
poster 400 '/plan?nom=plan-chants&partie=partes/jour.sil' \
  -d operation=ajouter-chant -d genre=cantus --data-urlencode 'titre=Mon chant' \
  -d "empreinte=$sha_chants"
contient 'genre'
poster 400 '/plan?nom=plan-chants&partie=partes/jour.sil' \
  -d operation=ajouter-chant -d genre=cantus --data-urlencode 'titre=a;b' \
  -d genre_chant=Antiphona -d "empreinte=$sha_chants"
contient 'ne peuvent pas contenir'
cmp chants-jour-orig.sil "$chants_doc/partes/jour.sil" ||
  echec "un refus de chant à saisir a modifié le jour"
poster 404 '/plan?nom=plan-chants&partie=partes/jour.sil' \
  -d operation=ajouter-chant -d genre=cantus -d id=999999 \
  -d "empreinte=$sha_chants"
contient 'cache du modèle'

# Jour sans chant : détection dans inclusions.lua, refus de gravure, message clair.
cat > verifier-jours-vides.lua <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local I = require("scriptorium.inclusions")
local function e (texte, attendu, message)
  local r = I.jour_sans_contenu(texte)
  assert(r == attendu, message .. " : " .. tostring(r))
end
e("\\dies[clavis=a]{A}\n% commentaire\n", true, "jour vide")
e("\\dies[clavis=a]{A}\n\n", true, "jour vide lignes")
e("%{\ncommentaire\n%}\n\\dies[clavis=a]{A}\n", true, "jour vide bloc")
e("\\dies[clavis=a]{A}\n\\versus{x}\n", false, "versus")
e("\\dies[clavis=a]{A}\n\\cantus{gabc/x.gabc}\n", false, "cantus")
e("\\dies[clavis=a]{A}\n\\include[src=x.sil]\n", false, "include")
e("\\dies[clavis=a]{A} \\tabula{}\n", false, "meme ligne")
e("\\sectio[id=s]{S}\n", false, "section")
print("inclusions : jours vides reconnus")
FIN
sh "$exe" -i verifier-jours-vides.lua
cat > verifier-diagnostic-titres.lua <<'FIN'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local diagnostiquer = require("scriptorium.web.diagnostic")
local message = "grave : titre(s) orphelin(s), césurable(s) ou avec point final (titres.tsv)"
local traduction = diagnostiquer(message, "livre.sil")
assert(traduction, "traduction absente")
assert(traduction ~= message, "message non traduit")
assert(traduction:find("titre", 1, true) and traduction:find("seul", 1, true),
  "traduction incompréhensible : " .. traduction)
-- LilyPond en français met une espace insécable avant le deux-points.
for _, espace in ipairs { "", " ", "\194\160", "\226\128\175" } do
  local bloc = "! LilyPond compilation failed\na.ly:1:13: Erreur" .. espace .. ": commande inconnue"
  local t = diagnostiquer(bloc, "a.ly")
  assert(t == "La partition LilyPond est refusée : commande inconnue",
    "préfixe « Erreur » mal retiré : " .. tostring(t))
end
print("diagnostic : titres orphelins expliqué")
FIN
sh "$exe" -i verifier-diagnostic-titres.lua
vide=$docs/plan-vide/libre
mkdir -p "$vide/partes/periode"
printf '{"type":"libre","titre":"Plan vide"}\n' > "$docs/plan-vide/reglages.json"
printf '\\begin{document}\n\\include[src=partes/periode.sil]%% Periode\n\\end{document}\n' \
  > "$vide/document.sil"
cat > "$vide/partes/periode.sil" <<'FIN'
% Periode
\include[src=partes/periode/vide1.sil]% Jour vide un
\include[src=partes/periode/vide2.sil]% Jour vide deux
FIN
printf '\\dies[clavis=vide1]{Jour vide un}\n%% commentaire\n' > "$vide/partes/periode/vide1.sil"
printf '\\dies[clavis=vide2]{Jour vide deux}\n\n' > "$vide/partes/periode/vide2.sil"
poster 400 '/graver?nom=plan-vide&partie=partes/periode/vide1.sil' -d ''
contient 'aucun chant'
contient 'menu'
poster 400 '/graver?nom=plan-vide' -d ''
contient 'Jour vide un'
contient 'Jour vide deux'
contient 'aucun chant'
test ! -e "$docs/plan-vide/.verrou" || echec "gravure lancée pour un jour vide"
test ! -e "$docs/plan-vide/etat.json" || echec "état écrit pour un jour vide"

# Sans partie, le chant du maître s'ouvre avec l'aperçu du maître.
mkdir -p "$docs/gabc-maitre/libre/gabc"
printf '{"type":"libre","titre":"Chant maître"}\n' > "$docs/gabc-maitre/reglages.json"
cat > "$docs/gabc-maitre/libre/document.sil" <<'FIN'
\begin{document}
\cantus{gabc/149.gabc}% Introitus : Lux fulgebit
\end{document}
FIN
printf '(c4) Al(g)le(lu)ia.(g) (::)\n' > "$docs/gabc-maitre/libre/gabc/149.gabc"
obtenir 200 '/doc?nom=gabc-maitre&fichier=gabc/149.gabc'
contient 'data-gabc="1"'
grep -qF '>Introitus : Lux fulgebit</h1>' message ||
  echec "fil du chant du maître sans titre courant"
grep -qF '>Chant maître</a>' message ||
  echec "titre du document absent du fil du maître"
# Un même chant cité ailleurs : message sur le nombre d'autres jours.
partage=$docs/gabc-partage/libre
mkdir -p "$partage/partes" "$partage/gabc"
printf '{"type":"libre","titre":"Chants partagés"}\n' > "$docs/gabc-partage/reglages.json"
cat > "$partage/document.sil" <<'FIN'
\begin{document}
\include[src=partes/j1.sil]% Jour 1
\include[src=partes/j2.sil]% Jour 2
\include[src=partes/j3.sil]% Jour 3
\include[src=partes/j4.sil]% Jour 4
\include[src=partes/j5.sil]% Jour 5
\include[src=partes/j6.sil]% Jour 6
\end{document}
FIN
printf '\cantus{gabc/149.gabc}%% Introitus : Un\n\cantus{gabc/149.gabc}%% Introitus : Un bis\n' > "$partage/partes/j1.sil"
printf '\cantus{gabc/149.gabc}%% Introitus : Un\n' > "$partage/partes/j2.sil"
printf '\cantus{gabc/150.gabc}%% Graduate : Deux\n' > "$partage/partes/j3.sil"
printf '\cantus{gabc/150.gabc}%% Graduate : Deux\n' > "$partage/partes/j4.sil"
printf '\cantus{gabc/150.gabc}%% Graduate : Deux\n' > "$partage/partes/j5.sil"
printf '\cantus{gabc/151.gabc}%% Alleluia : Seul\n' > "$partage/partes/j6.sil"
printf '(c4) Un(g) (::)\n' > "$partage/gabc/149.gabc"
printf '(c4) De(g)ux (::)\n' > "$partage/gabc/150.gabc"
printf '(c4) Seul(g) (::)\n' > "$partage/gabc/151.gabc"
obtenir 200 '/doc?nom=gabc-partage&partie=partes/j1.sil&fichier=gabc/149.gabc'
contient 'Ce chant figure aussi dans un autre jour : la correction y vaudra aussi.'
! grep -q 'dans 2 autres jours' message || echec "singulier attendu pour un autre jour"
obtenir 200 '/doc?nom=gabc-partage&partie=partes/j3.sil&fichier=gabc/150.gabc'
contient 'Ce chant figure aussi dans 2 autres jours : la correction y vaudra aussi.'
obtenir 200 '/doc?nom=gabc-partage&partie=partes/j6.sil&fichier=gabc/151.gabc'
! grep -q 'Ce chant figure aussi' message ||
  echec "message d'autres jours affiché sans autre jour"
# Titre d'un niveau : titre déclaré dans son fichier, sinon commentaire.
titres=$docs/titres/libre
mkdir -p "$titres/partes" "$titres/gabc"
printf '{"type":"libre","titre":"Titres"}\n' > "$docs/titres/reglages.json"
cat > "$titres/document.sil" <<'FIN'
\begin{document}
\include[src=partes/periode.sil]% Periode commentaire
\end{document}
FIN
cat > "$titres/partes/periode.sil" <<'FIN'
% Periode sans titre declare
\include[src=partes/jour.sil]% Jour commentaire
FIN
cat > "$titres/partes/jour.sil" <<'FIN'
\dies[clavis=titre]{Titre declare}
\cantus{gabc/149.gabc}% Introitus : Titre
FIN
printf '(c4) Al(g)le(lu)ia.(g) (::)\n' > "$titres/gabc/149.gabc"
obtenir 200 '/arbre?nom=titres'
contient '"titre":"Periode commentaire"'
contient '"titre":"Titre declare"'
obtenir 200 '/doc?nom=titres&partie=partes/jour.sil'
grep -qF '>Titre declare</h1>' message ||
  echec "fil d'Ariane sans titre déclaré"
grep -qF '<title>Titre declare — Titres — Scriptorium</title>' message ||
  echec "titre de page sans titre déclaré"
obtenir 200 '/doc?nom=titres&partie=partes/periode.sil'
grep -qF '>Periode commentaire</h1>' message ||
  echec "période sans titre déclaré ne garde pas le commentaire"
cat > titre-jour-modifie.sil <<'FIN'
\dies[clavis=titre]{Nouveau titre}
\cantus{gabc/149.gabc}% Introitus : Titre
FIN
poster 303 '/doc?nom=titres&partie=partes/jour.sil' --data-urlencode 'source@titre-jour-modifie.sil'
obtenir 200 '/arbre?nom=titres'
contient '"titre":"Nouveau titre"'
! grep -q '"titre":"Titre declare"' message || echec "ancien titre encore dans le plan"
obtenir 200 '/doc?nom=titres&partie=partes/jour.sil'
grep -qF '>Nouveau titre</h1>' message ||
  echec "fil d'Ariane non mis à jour après enregistrement"
grep -qF '<title>Nouveau titre — Titres — Scriptorium</title>' message ||
  echec "titre de page non mis à jour après enregistrement"
cat > periode-titre.sil <<'FIN'
\sectio[id=periode]{Section declaree}
\include[src=partes/jour.sil]% Jour commentaire
FIN
poster 303 '/doc?nom=titres&partie=partes/periode.sil' --data-urlencode 'source@periode-titre.sil'
obtenir 200 '/arbre?nom=titres'
contient '"titre":"Section declaree"'
cat > titre-jour-commande.sil <<'FIN'
\dies[clavis=titre]{Titre \em{modifie}}
\cantus{gabc/149.gabc}% Introitus : Titre
FIN
poster 303 '/doc?nom=titres&partie=partes/jour.sil' --data-urlencode 'source@titre-jour-commande.sil'
obtenir 200 '/arbre?nom=titres'
contient '"titre":"Jour commentaire"'
! grep -q 'Titre .em' message || echec "titre avec commande SILE accepté"
obtenir 200 '/doc?nom=titres&partie=partes/jour.sil'
grep -qF '>Jour commentaire</h1>' message ||
  echec "titre avec commande SILE ne garde pas le commentaire"
cat > titre-jour-vide.sil <<'FIN'
\dies[clavis=titre]{   }
\cantus{gabc/149.gabc}% Introitus : Titre
FIN
poster 303 '/doc?nom=titres&partie=partes/jour.sil' --data-urlencode 'source@titre-jour-vide.sil'
obtenir 200 '/arbre?nom=titres'
contient '"titre":"Jour commentaire"'
obtenir 200 '/doc?nom=titres&partie=partes/jour.sil'
grep -qF '<title>Jour commentaire — Titres — Scriptorium</title>' message ||
  echec "titre vide ne garde pas le commentaire"

# Document découpé en fragments : page d'un niveau, fil d'Ariane, chemins
# refusés (400) et absent (404), enregistrement, gravure séparée, empreinte
# d'un niveau et aperçu périmé de ses ancêtres seulement.
split=$docs/niveaux/libre
mkdir -p "$split/partes/proprium-de-tempore"
printf '{"type":"libre","titre":"Niveaux"}\n' > "$docs/niveaux/reglages.json"
cat > "$split/document.sil" <<'FIN'
\begin[papersize=a5,class=plain]{document}
\use[module=packages.color]
\include[src=partes/proprium-de-tempore.sil]% Proprium de Tempore
\end{document}
FIN
cat > "$split/partes/proprium-de-tempore.sil" <<'FIN'
Section.
\include[src=partes/proprium-de-tempore/tempus-adventus.sil]% Tempus Adventus
FIN
cat > "$split/partes/proprium-de-tempore/tempus-adventus.sil" <<'FIN'
Temps.
\include[src=partes/proprium-de-tempore/Adv1.sil]% Dominica Prima Adventus
\include[src=partes/proprium-de-tempore/Adv2.sil]% Dominica Secunda Adventus
FIN
printf 'Jour un.\n' > "$split/partes/proprium-de-tempore/Adv1.sil"
printf 'Jour deux.\n' > "$split/partes/proprium-de-tempore/Adv2.sil"
cp "$split/document.sil" niveau-maitre-avant.sil
printf '\\begin{document}\nsecret\n\\end{document}\n' > "$travail/dehors-split.sil"
ln -s "$travail/dehors-split.sil" "$split/sortant.sil"
obtenir 200 '/doc?nom=niveaux&partie=partes/proprium-de-tempore/Adv1.sil'
contient 'Dominica Prima Adventus — Niveaux'
contient 'id="panneau-plan"'
contient 'id="bascule-plan"'
contient 'class="fil-ariane"'
contient 'href="/doc?nom=niveaux"'
contient 'href="/doc?nom=niveaux&amp;partie=partes/proprium-de-tempore.sil"'
contient 'href="/doc?nom=niveaux&amp;partie=partes/proprium-de-tempore/tempus-adventus.sil"'
contient 'action="/doc?nom=niveaux&amp;partie=partes/proprium-de-tempore/Adv1.sil"'
cat > verifier-fil.lua <<'FIN'
local f = assert(io.open(arg[1], "rb"))
local s = f:read("a")
f:close()
local entete = s:match('<header class="barre%-vue">(.-)</header>')
assert(entete, "barre du haut absente")
local _, n = entete:gsub(">Dominica Prima Adventus<", "")
assert(n == 1, "titre courant présent " .. n .. " fois dans la barre")
assert(entete:find("Dominica Prima Adventus</h1>", 1, true),
  "le h1 n'est pas le dernier élément du fil")
assert(entete:find(">Niveaux</a>", 1, true),
  "titre du document absent du fil")
assert(not entete:find(">Livre<", 1, true), "Livre encore dans le fil")
assert(not entete:find(
  'href="/doc?nom=niveaux&amp;partie=partes/proprium-de-tempore/Adv1.sil"', 1, true),
  "le niveau courant est encore un lien")
FIN
sh "$exe" -i verifier-fil.lua message
contient 'data-source="partes/proprium-de-tempore/Adv1.sil"'
contient 'data-partie="partes/proprium-de-tempore/Adv1.sil"'
contient 'id="apercu"'
contient 'data-nom="niveaux"'
types
pas_autofermants
for mauvais in '..%2Fx.sil' '%2Fetc%2Fx.sil' '.cache%2Fx.sil' 'sortant.sil' \
  'partes%2Fa.txt'; do
  obtenir 400 "/doc?nom=niveaux&partie=$mauvais"
  contient 'invalide'
  obtenir 400 "/arbre?nom=niveaux&partie=$mauvais"
  obtenir 400 "/etat?nom=niveaux&partie=$mauvais"
  obtenir 400 "/pdf?nom=niveaux&partie=$mauvais"
  obtenir 400 "/suivi?nom=niveaux&partie=$mauvais"
  poster 400 "/graver?nom=niveaux&partie=$mauvais" -d ''
  poster 400 "/arreter?nom=niveaux&partie=$mauvais" -d ''
  poster 400 "/doc?nom=niveaux&partie=$mauvais" --data-urlencode 'source=refusé'
done
absent=partes/proprium-de-tempore/absent.sil
for chemin_doc in /doc /etat /pdf /suivi /arbre; do
  obtenir 404 "$chemin_doc?nom=niveaux&partie=$absent"
  contient 'fragment'
  contient 'Revenez au livre'
done
poster 404 "/graver?nom=niveaux&partie=$absent" -d ''
poster 404 "/arreter?nom=niveaux&partie=$absent" -d ''
poster 404 "/doc?nom=niveaux&partie=$absent" --data-urlencode 'source=absent'
test ! -e "$split/$absent" || echec "fragment absent créé par un POST /doc"
levels=(
  'partes/proprium-de-tempore/Adv1.sil'
  'partes/proprium-de-tempore/Adv2.sil'
  'partes/proprium-de-tempore/tempus-adventus.sil'
  'partes/proprium-de-tempore.sil'
)
poster 303 '/graver?nom=niveaux&partie=partes/proprium-de-tempore/Adv1.sil' -d ''
attendre_partie niveaux partes/proprium-de-tempore/Adv1.sil fini
poster 303 '/graver?nom=niveaux&partie=partes/proprium-de-tempore/Adv2.sil' -d ''
attendre_partie niveaux partes/proprium-de-tempore/Adv2.sil fini
poster 303 '/graver?nom=niveaux&partie=partes/proprium-de-tempore/tempus-adventus.sil' -d ''
attendre_partie niveaux partes/proprium-de-tempore/tempus-adventus.sil fini
poster 303 '/graver?nom=niveaux&partie=partes/proprium-de-tempore.sil' -d ''
attendre_partie niveaux partes/proprium-de-tempore.sil fini
poster 303 '/graver?nom=niveaux' -d ''
attendre niveaux fini
for niveau in "${levels[@]}"; do
  obtenir 200 "/etat?nom=niveaux&partie=$niveau"
  grep -q '"etat":"fini"' message || echec "niveau $niveau non fini"
  grep -q '"apercu_perime":false' message || echec "niveau $niveau signalé périmé"
done
obtenir 200 '/etat?nom=niveaux'
grep -q '"etat":"fini"' message || echec "maître niveaux non fini"
grep -q '"apercu_perime":false' message || echec "maître niveaux signalé périmé"
obtenir 200 '/arbre?nom=niveaux'
contient '"titre":"Niveaux"'
contient '"titre":"Proprium de Tempore"'
grep -qF '"partie":"partes\/proprium-de-tempore.sil"' message ||
  echec "partie du proprium absente de /arbre"
[ "$(grep -o '"apercu":"a-jour"' message | wc -l)" = 5 ] ||
  echec "arbre niveaux : états à jour attendus"
obtenir 200 '/pdf?nom=niveaux&partie=partes/proprium-de-tempore/Adv1.sil'
head -c 5 message | grep -q '%PDF-' || echec "PDF du niveau Adv1 absent"
curl -s --max-time 30 -D entetes -o /dev/null \
  "$url/pdf?nom=niveaux&partie=partes/proprium-de-tempore/Adv1.sil&telecharger=1"
grep -qi 'content-disposition: attachment; filename="Adv1.pdf"' entetes ||
  echec "nom du PDF de niveau incorrect"
printf 'Jour un modifié.\n' > modif-adv1.sil
poster 303 '/doc?nom=niveaux&partie=partes/proprium-de-tempore/Adv1.sil' -D entetes \
  --data-urlencode 'source@modif-adv1.sil'
grep -qi '^location: /doc?nom=niveaux&partie=partes/proprium-de-tempore/Adv1.sil' entetes ||
  echec "redirection d'enregistrement de fragment sans partie"
cmp modif-adv1.sil "$split/partes/proprium-de-tempore/Adv1.sil" ||
  echec "fragment Adv1 non enregistré"
cmp niveau-maitre-avant.sil "$split/document.sil" ||
  echec "maître modifié par l'enregistrement d'un fragment"
for niveau in \
  'partes/proprium-de-tempore/Adv1.sil' \
  'partes/proprium-de-tempore/tempus-adventus.sil' \
  'partes/proprium-de-tempore.sil'; do
  obtenir 200 "/etat?nom=niveaux&partie=$niveau"
  grep -q '"apercu_perime":true' message || echec "niveau $niveau non signalé périmé"
done
obtenir 200 '/etat?nom=niveaux'
grep -q '"apercu_perime":true' message || echec "maître non signalé périmé"
obtenir 200 '/etat?nom=niveaux&partie=partes/proprium-de-tempore/Adv2.sil'
grep -q '"apercu_perime":false' message || echec "Adv2 signalé périmé par Adv1"
obtenir 200 '/doc?nom=niveaux&partie=partes/proprium-de-tempore/Adv1.sil'
contient 'Aperçu antérieur à vos dernières modifications'
obtenir 200 '/doc?nom=niveaux&partie=partes/proprium-de-tempore/Adv2.sil'
! grep -q 'Aperçu antérieur à vos dernières modifications' message ||
  echec "mention d'aperçu périmé sur Adv2"
obtenir 200 '/arbre?nom=niveaux'
[ "$(grep -o '"apercu":"en-retard"' message | wc -l)" = 4 ] ||
  echec "arbre niveaux : quatre niveaux en retard attendus"
[ "$(grep -o '"apercu":"a-jour"' message | wc -l)" = 1 ] ||
  echec "arbre niveaux : Adv2 doit rester à jour"
# Le corps du maître ne change rien pour une partie ; son préambule, si.
cp "$split/document.sil" maitre-avant.sil
sh "$exe" -i modifier-pieces.lua "$split/document.sil" maitre-corps.sil
cp maitre-corps.sil "$split/document.sil"
obtenir 200 '/etat?nom=niveaux&partie=partes/proprium-de-tempore/Adv2.sil'
grep -q '"apercu_perime":false' message ||
  echec "corps du maître : l'aperçu d'une partie ne doit pas vieillir"
sed -i '1i % préambule modifié' "$split/document.sil"
obtenir 200 '/etat?nom=niveaux&partie=partes/proprium-de-tempore/Adv2.sil'
grep -q '"apercu_perime":true' message ||
  echec "préambule du maître non pris en compte pour une partie"
cp maitre-avant.sil "$split/document.sil"

# Aperçu d'une partie : mode d'office et lancement automatique.
bauto=$docs/bauto/libre
mkdir -p "$bauto/partes/section"
printf '{"type":"libre","titre":"Bauto"}\n' > "$docs/bauto/reglages.json"
cat > "$bauto/document.sil" <<'FIN'
\begin[papersize=a5,class=plain]{document}
\include[src=partes/jour.sil]% Jour
\include[src=partes/section.sil]% Section
\end{document}
FIN
printf 'Texte du jour.\n' > "$bauto/partes/jour.sil"
cat > "$bauto/partes/section.sil" <<'FIN'
\include[src=partes/section/j1.sil]% J1
FIN
printf 'Texte j1.\n' > "$bauto/partes/section/j1.sil"
# Grave le maître pour avoir un PDF du livre.
poster 303 '/graver?nom=bauto' -d ''
attendre bauto fini
# Feuille sans PDF propre : maître affiché d'office, choix proposé, lancement auto.
obtenir 200 '/doc?nom=bauto&partie=partes/jour.sil'
contient 'data-apercu-mode="maitre"'
contient 'data-auto-graver="1"'
contient 'Document entier'
contient 'Cette partie'
# Partie avec includes, sans PDF propre : maître d'office, pas de lancement auto.
obtenir 200 '/doc?nom=bauto&partie=partes/section.sil'
contient 'data-apercu-mode="maitre"'
! grep -q 'data-auto-graver="1"' message || echec "auto-gravure sur une partie avec includes"
contient 'Document entier'
# Choix explicite maître : pas de lancement auto.
obtenir 200 '/doc?nom=bauto&partie=partes/jour.sil&apercu=maitre'
contient 'data-apercu-mode="maitre"'
! grep -q 'data-auto-graver="1"' message || echec "auto-gravure alors que le maître est demandé"
# Grave la feuille : PDF propre à jour => pas de lancement, mode partie.
poster 303 '/graver?nom=bauto&partie=partes/jour.sil' -d ''
attendre_partie bauto partes/jour.sil fini
obtenir 200 '/doc?nom=bauto&partie=partes/jour.sil'
contient 'data-apercu-mode="partie"'
! grep -q 'data-auto-graver="1"' message || echec "auto-gravure alors que le PDF est à jour"
# Échec sur le même texte : pas de lancement (pas de boucle).
printf '\\commandeQuiNExistePas\n' > "$bauto/partes/jour.sil"
poster 303 '/graver?nom=bauto&partie=partes/jour.sil' -d ''
attendre_partie bauto partes/jour.sil echec
obtenir 200 '/doc?nom=bauto&partie=partes/jour.sil'
! grep -q 'data-auto-graver="1"' message || echec "auto-gravure après échec sur le même texte"
# Après correction (texte différent), le lancement redevient possible.
printf 'Texte corrigé.\n' > "$bauto/partes/jour.sil"
obtenir 200 '/doc?nom=bauto&partie=partes/jour.sil'
contient 'data-auto-graver="1"'

# Erreur de SILE dans un autre fichier du document : le lien « Aller à la
# ligne » ouvre ce fichier.
mkdir -p "$docs/erreur-niveau/libre/partes"
printf '{"type":"libre","titre":"Erreur de niveau"}\n' > "$docs/erreur-niveau/reglages.json"
cat > "$docs/erreur-niveau/libre/document.sil" <<'FIN'
\begin[papersize=a5,class=plain]{document}
\include[src=partes/mauvais.sil]% Mauvais
\end{document}
FIN
printf 'Ligne un.\n\\inconnue\n' > "$docs/erreur-niveau/libre/partes/mauvais.sil"
poster 303 '/graver?nom=erreur-niveau' -d ''
attendre_etat erreur-niveau echec
obtenir 200 '/etat?nom=erreur-niveau'
grep -q '"ligne":2' message || echec "ligne de l'erreur dans le fragment absente"
grep -q 'mauvais.sil' message || echec "fichier de l'erreur dans le fragment absent"
obtenir 200 '/doc?nom=erreur-niveau'
contient 'href="/doc?nom=erreur-niveau&amp;partie=partes/mauvais.sil#ligne-2"'
contient 'data-fichier="partes/mauvais.sil"'
contient 'Aller à la ligne 2'
contient 'Commande inconnue'
obtenir 200 '/doc?nom=erreur-niveau&partie=partes/mauvais.sil'
contient '\\inconnue'

# Chant d'un document à modèle : enregistrer marque le jour, ses ancêtres et le livre en
# retard ; « Enregistrer et graver » grave le niveau et son PDF change.
poster 303 /documents -d nom=gabc-essai -d profil=manuel
poster 303 '/doc?nom=gabc-essai' -d profil=manuel -d mode=jours \
  --data-urlencode 'jour=Sep15' -d creer=1
poster 303 '/graver?nom=gabc-essai' -d ''
attendre gabc-essai fini
jour_gabc=$(grep -rl '^\\dies' "$docs/gabc-essai/livre/partes" | head -n 1)
[ -n "$jour_gabc" ] || echec "fragment du jour de gabc-essai introuvable"
rel_gabc=${jour_gabc#"$docs/gabc-essai/livre/"}
gabc_rel=$(grep -o '\\cantus[^}]*}' "$jour_gabc" | head -n 1 | sed 's/^[^{]*{//;s/}$//')
[ -n "$gabc_rel" ] || echec "cantus de gabc-essai introuvable"
test -f "$docs/gabc-essai/livre/$gabc_rel" || echec "fichier GABC de gabc-essai absent"
poster 303 "/graver?nom=gabc-essai&partie=$rel_gabc" -d ''
attendre_partie_doc gabc-essai "$rel_gabc" fini
rel_grav=${rel_gabc#partes/}
rel_grav=${rel_grav%.sil}
nom_jour=${rel_gabc##*/}
nom_jour=${nom_jour%.sil}
part_pdf="$docs/gabc-essai/livre/gravures/$rel_grav/$nom_jour.pdf"
test -f "$part_pdf" || echec "PDF du niveau de gabc-essai absent"
cp "$part_pdf" gabc-partie-avant.pdf
printf '(c4) Al(g)le(lu)ia.(g) (::)\n' > gabc-nouveau.gabc
poster 303 "/doc?nom=gabc-essai&partie=$rel_gabc&fichier=$gabc_rel" \
  --data-urlencode 'source@gabc-nouveau.gabc'
cmp gabc-nouveau.gabc "$docs/gabc-essai/livre/$gabc_rel" ||
  echec "chant GABC de gabc-essai non enregistré"
obtenir 200 "/etat?nom=gabc-essai&partie=$rel_gabc"
grep -q '"apercu_perime":true' message ||
  echec "jour non signalé en retard après modification du chant"
obtenir 200 '/etat?nom=gabc-essai'
grep -q '"apercu_perime":true' message ||
  echec "livre non signalé en retard après modification du chant"
parent_gabc=${rel_gabc%/*}
anc1="$parent_gabc.sil"
dossier_sec=${parent_gabc%/*}
anc2="$dossier_sec.sil"
for anc in "$anc1" "$anc2"; do
  rel=${anc#partes/}
  rel=${rel%.sil}
  mkdir -p "$docs/gabc-essai/livre/gravures/$rel"
  cp "$part_pdf" "$docs/gabc-essai/livre/gravures/$rel/dernier.pdf"
  printf '{"etat":"fini","texte_sha256":"ancien"}\n' \
    > "$docs/gabc-essai/livre/gravures/$rel/etat.json"
done
obtenir 200 "/etat?nom=gabc-essai&partie=$anc1"
grep -q '"apercu_perime":true' message ||
  echec "ancêtre non signalé en retard après modification du chant"
obtenir 200 '/arbre?nom=gabc-essai'
[ "$(grep -o '"apercu":"en-retard"' message | wc -l)" = 4 ] ||
  echec "arbre : jour, ancêtres et livre non marqués en retard"
poster 303 "/doc?nom=gabc-essai&partie=$rel_gabc&fichier=$gabc_rel" -D entetes \
  --data-urlencode 'source@gabc-nouveau.gabc' -d graver=1
grep -qi "^location: /suivi?nom=gabc-essai" entetes ||
  echec "Enregistrer et graver d'un chant ne redirige pas vers le suivi"
grep -qi 'fichier=' entetes || echec "fichier= absent de la redirection de gravure d'un chant"
attendre_partie_doc gabc-essai "$gabc_rel" fini
cmp -s gabc-partie-avant.pdf "$part_pdf" ||
  echec "PDF du niveau regravé alors que seule la partition devait l'être"
obtenir 200 "/etat?nom=gabc-essai&fichier=$gabc_rel"
grep -q '"etat":"fini"' message ||
  echec "partition non gravée après Enregistrer et graver"


# Aperçu/gravure d'une partition .gabc (fragment réutilisé).
obtenir 200 "/doc?nom=gabc-essai&partie=$rel_gabc&fichier=$gabc_rel"
contient 'Cette partition'
contient 'data-partie="'"$gabc_rel"'"'
contient 'data-citations="'
grep -Fq "$rel_gabc" message || echec "citations du document absentes sur la page partition"
poster 303 "/graver?nom=gabc-essai&partie=$gabc_rel" -d ''
attendre_partie_doc gabc-essai "$gabc_rel" fini
gabc_pdf="$docs/gabc-essai/livre/gravures/${gabc_rel}/$(basename "${gabc_rel%.gabc}").pdf"
test -f "$gabc_pdf" || echec "PDF de partition GABC absent"
obtenir 200 "/arbre?nom=gabc-essai&partie=$rel_gabc"
grep -q "$(basename "$gabc_rel")" message || echec "GABC absent de l'arbre du niveau"

# Partition LilyPond : création, arbre, aperçu/gravure.
mkdir -p donnees/documents/lydoc/libre
printf '{"type":"libre","titre":"Ly"}\n' > donnees/documents/lydoc/reglages.json
cat > donnees/documents/lydoc/libre/document.sil <<'SILLY'
\begin[papersize=a5,class=plain]{document}
\script[src=packages/lilypond]
\lilypondfile{partitions/extrait.ly}
\end{document}
SILLY
mkdir -p donnees/documents/lydoc/libre/partitions
cat > donnees/documents/lydoc/libre/partitions/extrait.ly <<'LY'
\version "2.24.0"
\relative c' { c4 d e f | g2 g | }
LY
poster 200 '/partition?nom=lydoc' --data-urlencode 'source@donnees/documents/lydoc/libre/document.sil' -d type=ly -d titre='Mon Test' -d ligne=4
grep -q '"url"' message || echec "création partition LY sans url"
# fichier créé (nom tiré du titre)
test -f donnees/documents/lydoc/libre/partitions/mon-test.ly || echec "partition LY nommée d'après le titre absente"
grep -qF '\header { title = "Mon Test" }' donnees/documents/lydoc/libre/partitions/mon-test.ly || echec "en-tête LilyPond absent de la partition créée"
# la partition créée s'ouvre
url_part=$(sed -n 's/.*"url":"\([^"]*\)".*/\1/p' message | sed 's/\\u0026/\&/g;s/\\u003d/=/g;s/\\\//\//g')
obtenir 200 "$url_part"
contient 'mon-test.ly'
# Partition LilyPond citée : gravure et PDF.
obtenir 200 '/doc?nom=lydoc&fichier=partitions/extrait.ly'
contient 'data-partie="partitions/extrait.ly"'
poster 303 "/graver?nom=lydoc&partie=partitions/extrait.ly" -d ''
attendre_partie_doc lydoc 'partitions/extrait.ly' fini
ly_pdf="$docs/lydoc/libre/gravures/partitions/extrait.ly/extrait.pdf"
test -f "$ly_pdf" || echec "PDF de partition LilyPond absent"

# Erreur de partition .gabc gravée seule -> pas de ligne d'extrait.
mkdir -p donnees/documents/gabcerr/libre/partitions
printf '{"type":"libre","titre":"GabcErr"}\n' > donnees/documents/gabcerr/reglages.json
cat > donnees/documents/gabcerr/libre/document.sil <<'SILGE'
\begin[papersize=a5,class=plain]{document}
\use[module=packages.gabc]
\nofolios
\cantus{partitions/bad.gabc}
\end{document}
SILGE
cat > donnees/documents/gabcerr/libre/partitions/bad.gabc <<'GABCBAD'
name:Bad;
%%
(c4) A(f zzz
GABCBAD
poster 303 "/graver?nom=gabcerr&fichier=partitions/bad.gabc" -d ''
attendre_partie_doc gabcerr 'partitions/bad.gabc' echec
obtenir 200 "/etat?nom=gabcerr&fichier=partitions/bad.gabc"
grep -q '"etat":"echec"' message || echec "erreur .gabc : échec attendu"
grep -q '"fichier":"partitions\\\?/bad.gabc"' message || echec "erreur .gabc : fichier source attendu"
! grep -q '"ligne":' message || echec "erreur .gabc : ligne de l'extrait .sil exposée"

# Régression diagnostic : erreur dans un .gabc cité par un .sil -> lien vers le .gabc.
cat > diagnostic-regression.lua <<'DIAG'
package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local diagnostic = require("scriptorium.web.diagnostic")
local bloc = "! Erreur\n  at partitions/bad.gabc:3:5: syntaxe\n"
local trad, ligne, colonne, fichier = diagnostic(bloc, "document.sil")
assert(ligne == 3, "ligne attendue 3, obtenu " .. tostring(ligne))
assert(fichier == "partitions/bad.gabc", "fichier attendu partitions/bad.gabc, obtenu " .. tostring(fichier))
DIAG
sh "$exe" -i diagnostic-regression.lua

# Partition d'un seul système gravée seule depuis un document à modèle : une seule page.
mkdir -p donnees/documents/gp1/livre/gabc donnees/documents/gp1/livre/partes donnees/documents/gp1/livre/profils
cp donnees/profils/manuel.lua donnees/documents/gp1/livre/profils/manuel.lua
cp -r --no-preserve=mode donnees/documents/mes-jours/livre/packages donnees/documents/gp1/livre/
printf '{"type":"modele","titre":"GP1","mode":"jours","jours":["Adv1"],"cree":true,"profil":"manuel"}\n' > donnees/documents/gp1/reglages.json
cat > donnees/documents/gp1/livre/livre.sil <<SILGP
\begin[class=plain]{document}
\use[module=$module_sile_modele, forma=profils/manuel.lua]
\use[module=packages.leaders]
\use[module=packages.color]
\use[module=packages.pdf]
\end{document}
SILGP
cat > donnees/documents/gp1/livre/gabc/tiny.gabc <<'GABCTINY'
name:Tiny;
%%
(c4) A(f)men.(g.) (::)
GABCTINY
cat > donnees/documents/gp1/livre/partes/jour.sil <<'SILPJ'
\cantus{gabc/tiny.gabc}
SILPJ
poster 303 "/graver?nom=gp1&fichier=gabc/tiny.gabc&partie=partes/jour.sil" -d ''
attendre_partie_doc gp1 'gabc/tiny.gabc' fini
tiny_pdf="$docs/gp1/livre/gravures/gabc/tiny.gabc/tiny.pdf"
test -s "$tiny_pdf" || echec "PDF de partition du modèle absent"
pages=$(pdfinfo "$tiny_pdf" | sed -n 's/^Pages: *//p')
[ "$pages" = "1" ] || echec "partition du modèle : 1 page attendue, obtenu $pages"
# Double-clic dans l'aperçu : repères rapportés à la partition, pas à l'enveloppe.
obtenir 200 "/sync?nom=gp1&partie=gabc/tiny.gabc"
contient '"f":"gabc/tiny.gabc","l":3'
grep -q '\.partie-' message && echec "repère visant l'enveloppe temporaire"

# Aperçu du document entier depuis une partie : PDF, repères et liens.
cmp -s "$docs/gabc-essai/dernier.pdf" "$part_pdf" &&
  echec "le livre et la partie devraient différer"
obtenir 200 "/pdf?nom=gabc-essai&partie=$rel_gabc&apercu=1"
cmp message "$part_pdf" || echec "apercu=1 ne sert pas le PDF de la partie"
obtenir 200 "/pdf?nom=gabc-essai&partie=$rel_gabc&apercu=maitre"
cmp message "$docs/gabc-essai/dernier.pdf" ||
  echec "apercu=maitre ne sert pas le PDF du document entier"
obtenir 200 "/sync?nom=gabc-essai&partie=$rel_gabc&apercu=maitre"
cmp message "$docs/gabc-essai/dernier.pdf.sync.json" ||
  echec "apercu=maitre ne sert pas les repères du document entier"
obtenir 200 "/doc?nom=gabc-essai&partie=$rel_gabc&apercu=maitre"
contient 'data-apercu-mode="maitre"'
contient 'href="/doc?nom=gabc-essai"'
obtenir 200 "/doc?nom=gabc-essai&partie=$rel_gabc"
contient 'data-apercu-mode="partie"'
obtenir 400 '/doc?nom=gabc-essai&apercu=maitre'

# Quitter sans gravure : réponse complète, arrêt sous 10 s même avec une
# connexion keep-alive inactive, et le groupe du serveur n'est pas signalé.
pgid=$(pgrp_de "$serveur")
cat > temoin.lua <<FIN
unix.setpgid(0, $pgid)
for i = 1, 3000 do unix.nanosleep(1, 0) end
FIN
sh "$exe" -i temoin.lua > /dev/null 2>&1 &
temoin=$!
for i in $(seq 100); do
  [ "$(pgrp_de "$temoin")" = "$pgid" ] && break
  sleep 0.05
done
[ "$(pgrp_de "$temoin")" = "$pgid" ] || echec "témoin hors du groupe du serveur"
exec 8<>"/dev/tcp/127.0.0.1/$port"
printf 'GET / HTTP/1.1\r\nHost: 127.0.0.1:%s\r\nConnection: keep-alive\r\n\r\n' "$port" >&8
exec 9<>"/dev/tcp/127.0.0.1/$port"
sleep 0.2
debut=$(date +%s%N)
code=$(curl -s --max-time 30 -D entetes -o message -w '%{http_code}' \
  -H "Origin: $url" -d '' "$url/quitter")
[ "$code" = 200 ] || echec "/quitter : code $code (attendu 200)"
contient 'Scriptorium est arrêté'
contient 'Vous pouvez fermer cet onglet'
grep -qi '^connection: close' entetes || echec "en-tête Connection: close absent"
! grep -q '<nav' message || echec "nav présente sur la page d'arrêt"
attendre_fin_serveur 10000 "$debut"
[ "$code_serveur" = 0 ] || echec "quitter sans gravure : code $code_serveur"
[ "$duree_serveur" -lt 10000 ] || echec "arrêt trop long : $duree_serveur ms"
kill -0 "$temoin" 2>/dev/null || echec "témoin du même groupe tué"
exec 8>&- 9>&-
kill "$temoin" 2>/dev/null || true
wait "$temoin" 2>/dev/null || true
temoin=

# Hors de la boucle locale, tout ce qui concerne un document éditable (libre ou
# document à modèle créé) est refusé ; la préparation d'un document à modèle reste permise.
demarrer --adresse 0.0.0.0
obtenir 200 /
obtenir 200 /aide
contient 'href="/aide?page=premier"'
obtenir 200 '/aide?page=lexique'
! grep -q 'action="/quitter"' message || echec "bouton Quitter visible hors boucle locale"
! grep -q 'title="Quitter"' message || echec "bouton Quitter visible hors boucle locale"
poster 403 /quitter -d ''
contient 'boucle locale'
obtenir 200 /
poster 403 /documents -d nom=libre-reseau -d type=libre
contient 'boucle locale'
poster 403 /documents -d titre=reseau -d modele=vide
test ! -e donnees/documents/reseau
! grep -q 'value="vide"' message || echec "modèle libre proposé hors boucle locale"
poster 403 '/renommer?nom=libre' -d titre=autre
poster 403 '/dupliquer?nom=libre' -d ''
poster 403 '/corbeille?nom=libre' -d confirme=1
test -d donnees/documents/libre
test ! -e donnees/documents/libre-reseau
obtenir 403 '/doc?nom=libre'
contient 'boucle locale'
obtenir 403 '/arbre?nom=libre'
contient 'boucle locale'
obtenir 403 '/etat?nom=libre'
contient 'boucle locale'
obtenir 403 '/pdf?nom=libre&apercu=1'
contient 'boucle locale'
obtenir 403 '/versions?nom=libre'
contient 'boucle locale'
poster 403 '/versions?nom=libre&version=20260101T000000Z' -d ''
poster 403 '/plan?nom=libre' -d operation=monter -d genre=include -d ligne=1 \
  -d empreinte=x
contient 'boucle locale'
obtenir 403 '/chants?nom=libre&requete=ad'
contient 'boucle locale'
poster 403 '/doc?nom=libre' --data-urlencode 'source@echo.sil'
poster 403 '/fichier?nom=libre' -F 'fichier=@joint.gabc;filename=joint.gabc'
poster 403 '/graver?nom=libre' -d ''
# La préparation d'un document à modèle est permise ; sa création et le document créé
# sont refusés.
poster 303 /documents -d titre=reseau-grad -d modele=modele-jours -d profil=manuel
obtenir 200 '/doc?nom=reseau-grad'
contient 'Nouveau document à modèle : reseau-grad'
poster 403 '/doc?nom=reseau-grad' -d profil=manuel -d mode=jours \
  -d jour=Sep15 -d creer=1
contient 'boucle locale'
test ! -e donnees/documents/reseau-grad/livre || echec "document à modèle créé hors boucle locale"
obtenir 200 /
! grep -q 'href="/doc?nom=mes-jours"' message ||
  echec "lien vers un document à modèle créé hors boucle locale"
grep -q 'href="/doc?nom=reseau-grad"' message ||
  echec "lien d'un document à modèle en préparation absent hors boucle locale"
obtenir 403 '/doc?nom=mes-jours'
contient 'boucle locale'
obtenir 403 '/arbre?nom=mes-jours'
contient 'boucle locale'
obtenir 403 '/etat?nom=mes-jours'
contient 'boucle locale'
obtenir 403 '/pdf?nom=mes-jours&apercu=1'
contient 'boucle locale'
obtenir 403 '/versions?nom=mes-jours'
contient 'boucle locale'
poster 403 '/versions?nom=mes-jours&version=20260101T000000Z' -d ''
poster 403 '/plan?nom=mes-jours' -d operation=monter -d genre=include -d ligne=1 \
  -d empreinte=x
contient 'boucle locale'
obtenir 403 '/chants?nom=mes-jours&requete=ad'
contient 'boucle locale'
poster 403 '/doc?nom=mes-jours' --data-urlencode 'source@echo.sil'
poster 403 '/fichier?nom=mes-jours' -F 'fichier=@joint.gabc;filename=joint.gabc'
poster 403 '/fichier/supprimer?nom=mes-jours' -d fichier=monchant.gabc
poster 403 '/graver?nom=mes-jours' -d ''
poster 403 '/refaire?nom=mes-jours' -d ''
poster 403 '/dupliquer?nom=mes-jours' -d ''
poster 403 '/corbeille?nom=mes-jours' -d confirme=1
test -d donnees/documents/mes-jours
arreter_serveur

# Un document libre se crée sans l'ordo ni le cache du modèle.
mkdir donnees-sans
cp -r --no-preserve=mode donnees/polices donnees-sans/polices
donnees_web=donnees-sans
demarrer
obtenir 200 /
contient 'value="vide"'
contient 'Les données du modèle n'
contient 'title="Créer"'
pas_autofermants
! grep -q '<select' message || echec "sélecteur proposé sans données du modèle"
poster 303 /documents -d nom=sans -d type=libre
test -f donnees-sans/documents/sans/libre/document.sil
obtenir 200 '/chants?nom=sans&requete=ad'
contient '"disponibles":false'
grep -qF '"chants":[]' message || echec '"chants":[] absent de la réponse'
poster 400 /documents -d nom=modele-sans -d profil=manuel
contient 'données absentes'
test ! -e donnees-sans/documents/modele-sans
obtenir 200 '/doc?nom=sans'
contient '<h1>sans</h1>'
poster 303 '/doc?nom=sans' --data-urlencode 'source@donnees-sans/documents/sans/libre/document.sil' -d graver=1
attendre sans fini
obtenir 200 '/pdf?nom=sans'
head -c 5 message | grep -q '%PDF-' || echec "pas de PDF libre sans ordo"
arreter_serveur
donnees_web=donnees

# Données vides (premier lancement) : « Feuille de chants » se crée et se grave
# avec les polices livrées par l'exécutable.
mkdir donnees-vide
donnees_web=donnees-vide
demarrer
creer_modele 'Feuille de chants' chants
test ! -e donnees-vide/polices || echec "dossier polices/ créé dans les données"
poster 303 "/graver?nom=$cree" -d ''
attendre "$cree" fini
pdf_vide="donnees-vide/documents/$cree/libre/document.pdf"
[ -s "$pdf_vide" ] || echec "PDF du modèle chants sans polices dans les données"
pdffonts "$pdf_vide" | grep -q LinLibertine ||
  echec "police Linux Libertine de l'exécutable absente du PDF"
for f in LinLibertine_R.otf LinLibertine_RI.otf LinLibertine_RB.otf \
  LinLibertine_RBI.otf EBGaramond-Regular.otf; do
  test -f "donnees-vide/documents/$cree/libre/fonts/$f" ||
    echec "police embarquée absente de fonts/ : $f"
done
! grep -qiE 'warning|overfull|underfull|^!' \
  "donnees-vide/documents/$cree/gravure.log" ||
  { cat "donnees-vide/documents/$cree/gravure.log";
    echec "modèle chants sans polices dans les données : avertissements"; }
arreter_serveur

# Police des données prioritaire : un fichier de même nom dans <données>/polices/
# remplace celui de l'exécutable.
mkdir -p donnees-priorite/polices
cp donnees/polices/LinLibertine_RI.otf donnees-priorite/polices/EBGaramond-Regular.otf
donnees_web=donnees-priorite
demarrer
creer_modele 'Priorité des polices' chants
poster 303 "/graver?nom=$cree" -d ''
attendre "$cree" fini
cmp donnees-priorite/polices/EBGaramond-Regular.otf \
  "donnees-priorite/documents/$cree/libre/fonts/EBGaramond-Regular.otf" ||
  echec "police de <données>/polices/ non prioritaire"
obtenir 200 "/doc?nom=$cree"
! grep -q 'EB Garamond' message ||
  echec "famille EB Garamond de l'exécutable encore proposée"
arreter_serveur
donnees_web=donnees

# Configuration du modèle par <donnees>/scriptorium.json, lue à défaut de
# --modele ; --modele l'emporte sur ce fichier.
mkdir -p donnees-config/polices
for d in cache ordo profils ressources; do
  ln -s "$travail/donnees/$d" donnees-config/$d
done
cp -r --no-preserve=mode donnees/polices/. donnees-config/polices/
printf '{"modele":"%s"}\n' "$dossier_modele" > donnees-config/scriptorium.json
option_modele=
donnees_web=donnees-config
demarrer
obtenir 200 /
contient 'value="modele-jours"'
! grep -q 'Les données du modèle n' message ||
  echec "modèle ignoré depuis scriptorium.json"
arreter_serveur
option_modele=$dossier_modele
# Configuration invalide : erreur explicite avant tout démarrage.
mkdir -p donnees-config-invalide
printf '{\n' > donnees-config-invalide/scriptorium.json
rc=0
sh "$exe" web --sans-navigateur --donnees donnees-config-invalide --port 1 > config.log 2>&1 || rc=$?
[ "$rc" = 2 ] && grep -q 'configuration invalide' config.log ||
  echec "configuration invalide non refusée"
# --modele l'emporte sur la configuration (un modèle présent et valide passe).
option_modele=
rc=0
sh "$exe" web --sans-navigateur --donnees donnees-config --port 1 --modele "$travail/absent" > config.log 2>&1 || rc=$?
[ "$rc" = 2 ] && grep -q 'modèle absent' config.log ||
  echec "--modele ne l'emporte pas sur scriptorium.json"
option_modele=$dossier_modele
donnees_web=donnees

# Sans argument : le programme copié dans un dossier temporaire ouvre
# l'interface et le navigateur (faux xdg-open), choisit un port libre de 8080
# à 8099. Le cas 2 prend donnees/ du dossier courant (lien symbolique suivi) ;
# le cas 3, sans donnees/ dans le dossier courant, crée donnees/ à côté de
# l'exécutable.
mkdir -p defaut faux-bin courant-lien vide
cp "$exe" defaut/scriptorium.com
chmod +x defaut/scriptorium.com
cat > faux-bin/xdg-open <<'FIN'
#!/bin/sh
printf '%s\n' "$1" > "$XDG_OPEN_SORTIE"
FIN
chmod +x faux-bin/xdg-open
adresse_ouverte="$travail/adresse-ouverte"
export XDG_OPEN_SORTIE="$adresse_ouverte"
demarrer_sans_donnees () {
  local dossier=$1 i
  rm -f "$adresse_ouverte" serveur.log
  port=
  set -m
  (
    cd "$dossier" || exit 1
    PATH="$travail/faux-bin:$PATH" exec sh "$travail/defaut/scriptorium.com"
  ) > serveur.log 2>&1 &
  serveur=$!
  set +m
  for i in $(seq 100); do
    port=$(sed -n 's/^scriptorium : http:\/\/127\.0\.0\.1:\([0-9][0-9]*\)\/ .*/\1/p' serveur.log | head -n 1)
    [ -n "$port" ] && break
    kill -0 "$serveur" 2>/dev/null || break
    sleep 0.1
  done
  [ -n "$port" ] || echec "serveur sans argument non démarré"
  url=http://127.0.0.1:$port
  for i in $(seq 100); do
    [ -s "$adresse_ouverte" ] && break
    sleep 0.1
  done
  [ "$(cat "$adresse_ouverte" 2>/dev/null)" = "$url/" ] ||
    echec "adresse ouverte : $(cat "$adresse_ouverte" 2>/dev/null) (attendu $url/)"
}


# Répartition en parties (document en un fichier, ligne modifiée à la main).
demarrer
mkdir -p donnees/documents/monolivre/libre
cat > donnees/documents/monolivre/libre/document.sil <<'SIL'
\begin[papersize=6in x 9in,class=book]{document}
\use[module=packages.retrograde,target=v0.15.13]
\nofolios
\neverindent
\language[main=fr]
\font[family=Libertinus Serif,size=11pt]

Avant le premier chapitre.

\chapter{Premier chapitre}

Texte du premier chapitre.
LIGNE MODIFIEE A LA MAIN

\chapter{Second chapitre}

Texte du second chapitre.

\end{document}
SIL
printf '{"type":"libre","titre":"Monolivre"}\n' > donnees/documents/monolivre/reglages.json

obtenir 200 '/doc?nom=monolivre'
contient 'id="panneau-plan"'
contient 'Fichiers joints'
contient 'Répartir en parties'
contient 'Ce fichier contient 2 divisions.'
empreinte_mono=$(sed -n '/name="empreinte"/{s/.*name="empreinte"[^>]*value="\([^"]*\)".*/\1/p;t;s/.*value="\([^"]*\)"[^>]*name="empreinte".*/\1/p;}' message | head -n 1)
[ -n "$empreinte_mono" ] || echec "empreinte de répartition absente"

# Cas d'échec : empreinte périmée, document intact.
poster 409 '/repartir?nom=monolivre' -d empreinte=perimee
contient 'Le texte a changé entre-temps'
test ! -e donnees/documents/monolivre/libre/partes || echec "partes créées malgré empreinte périmée"
grep -q 'LIGNE MODIFIEE A LA MAIN' donnees/documents/monolivre/libre/document.sil ||
  echec "document modifié malgré empreinte périmée"

# Répartition réussie.
poster 200 '/repartir?nom=monolivre' -d "empreinte=$empreinte_mono" \
  -H 'X-Scriptorium: 1' -H 'Accept: application/json'
contient '"parties":2'
contient 'parti en 2 parties'
test -f donnees/documents/monolivre/libre/partes/premier-chapitre.sil ||
  echec "partie premier-chapitre absente"
test -f donnees/documents/monolivre/libre/partes/second-chapitre.sil ||
  echec "partie second-chapitre absente"
grep -q 'LIGNE MODIFIEE A LA MAIN' donnees/documents/monolivre/libre/partes/premier-chapitre.sil ||
  echec "ligne modifiée perdue après répartition"
grep -Fq '\include[src=partes/premier-chapitre.sil]' donnees/documents/monolivre/libre/document.sil ||
  echec "include du premier chapitre absent du maître"
grep -Fq '\include[src=partes/second-chapitre.sil]' donnees/documents/monolivre/libre/document.sil ||
  echec "include du second chapitre absent du maître"
grep -q 'Avant le premier chapitre' donnees/documents/monolivre/libre/document.sil ||
  echec "texte avant la première division perdu"
# Version précédente du maître conservée.
test -d donnees/documents/monolivre/libre/versions/document.sil ||
  echec "version précédente du maître absente après répartition"
nb_versions=$(ls donnees/documents/monolivre/libre/versions/document.sil | wc -l)
[ "$nb_versions" -ge 1 ] || echec "aucune version précédente conservée"
grep -q 'LIGNE MODIFIEE A LA MAIN' donnees/documents/monolivre/libre/versions/document.sil/*.txt ||
  echec "version précédente sans la ligne modifiée"

# Recomposition : le texte d'origine (lignes non vides) se retrouve
# octet pour octet en développant les \include du maître.
cat > recompose.lua <<'FIN'
local base = "donnees/documents/monolivre/libre"
local function lire(p) local f=assert(io.open(p,"rb")); local c=f:read("a"); f:close(); return c end
local p = io.popen('ls "'..base..'/versions/document.sil/"*.txt 2>/dev/null')
local nom = p:read("*l"); p:close(); assert(nom, "version absente")
local original = lire(nom)
local maitre = lire(base .. "/document.sil")
local function lignes_non_vides(t)
  local r = {}
  for l in (t:gsub("\r\n","\n") .. "\n"):gmatch("(.-)\n") do
    if l:match("%S") then r[#r+1] = l end
  end
  return r
end
local function expand(texte, vu)
  vu = vu or {}
  local out = {}
  for l in (texte:gsub("\r\n","\n") .. "\n"):gmatch("(.-)\n") do
    local code = l:gsub("%%.*$","")
    local src = code:match("^%s*\\include%s*%[src=([^%]]+)%]%s*$")
    if src and not vu[src] then
      local ok, c = pcall(lire, base .. "/" .. src)
      if ok then vu[src]=true; for _,x in ipairs(expand(c, vu)) do out[#out+1]=x end; vu[src]=nil
      else out[#out+1]=l end
    else out[#out+1]=l end
  end
  return out
end
local orig = lignes_non_vides(original)
local got = {}
for _,l in ipairs(expand(maitre)) do if l:match("%S") then got[#got+1]=l end end
if #orig ~= #got then error("taille "..#orig.."~="..#got) end
for i=1,#orig do if orig[i]~=got[i] then error("ligne "..i..": "..tostring(orig[i]).." ~= "..tostring(got[i])) end end
print("recompose-ok")
FIN
sh "$exe" -i recompose.lua | grep -q 'recompose-ok' || echec "recomposition du monolivre différente de l'original"


# Retour sur la page avec message.
obtenir 200 '/doc?nom=monolivre&reparti=2'
contient 'parti en 2 parties'
contient 'id="panneau-plan"'

# Document sans division : pas de bouton de répartition.
mkdir -p donnees/documents/sansdiv/libre
printf '\\begin{document}\nJuste un texte.\n\\end{document}\n' > donnees/documents/sansdiv/libre/document.sil
printf '{"type":"libre","titre":"Sans division"}\n' > donnees/documents/sansdiv/reglages.json
obtenir 200 '/doc?nom=sansdiv'
contient 'id="panneau-plan"'
! grep -q 'Répartir en parties' message || echec "bouton Répartir affiché sans division"

# Un document libre à chapitres/sections se répartit aussi.
mkdir -p donnees/documents/livre2/libre
cat > donnees/documents/livre2/libre/document.sil <<'SIL2'
\begin[papersize=6in x 9in,class=book]{document}
\use[module=packages.retrograde,target=v0.15.13]
\nofolios
\neverindent
\begin{document}
\chapter{Un}
Texte un.
\section{Section A}
Texte A.
\section{Section A}
Texte A bis.
\chapter{Deux}
Texte deux.
\end{document}
SIL2
printf '{"type":"libre","titre":"Livre 2"}\n' > donnees/documents/livre2/reglages.json
obtenir 200 '/doc?nom=livre2'
contient 'Répartir en parties'
empreinte2=$(sed -n '/name="empreinte"/{s/.*name="empreinte"[^>]*value="\([^"]*\)".*/\1/p;t;s/.*value="\([^"]*\)"[^>]*name="empreinte".*/\1/p;}' message | head -n 1)
poster 200 '/repartir?nom=livre2' -d "empreinte=$empreinte2" -H 'X-Scriptorium: 1' -H 'Accept: application/json'
contient '"parties":2'
test -f donnees/documents/livre2/libre/partes/un.sil || echec "chapitre Un absent"
test -f donnees/documents/livre2/libre/partes/deux.sil || echec "chapitre Deux absent"
# Les sections (même niveau, mais sous le chapitre) sont dans le fichier du chapitre, pas au niveau racine.
grep -q '\\section' donnees/documents/livre2/libre/partes/un.sil || echec "section absente du chapitre réparti"

# Trois sections sans rien avant : les trois sont réparties (A n'est pas un titre propre).
mkdir -p donnees/documents/trois/libre
cat > donnees/documents/trois/libre/document.sil <<'SIL3'
\begin{document}
\section{A}
Texte A.
\section{B}
Texte B.
\section{C}
Texte C.
\end{document}
SIL3
printf '{"type":"libre","titre":"Trois"}\n' > donnees/documents/trois/reglages.json
obtenir 200 '/doc?nom=trois'
contient 'Répartir en parties'
empreinte3=$(sed -n '/name="empreinte"/{s/.*name="empreinte"[^>]*value="\([^"]*\)".*/\1/p;t;s/.*value="\([^"]*\)"[^>]*name="empreinte".*/\1/p;}' message | head -n 1)
poster 200 '/repartir?nom=trois' -d "empreinte=$empreinte3" -H 'X-Scriptorium: 1' -H 'Accept: application/json'
contient '"parties":3'
test -f donnees/documents/trois/libre/partes/a.sil || echec "section A non répartie"
test -f donnees/documents/trois/libre/partes/b.sil || echec "section B non répartie"
test -f donnees/documents/trois/libre/partes/c.sil || echec "section C non répartie"

# Deux sections sans rien avant : les deux sont réparties.
mkdir -p donnees/documents/deux/libre
cat > donnees/documents/deux/libre/document.sil <<'SIL4'
\begin{document}
\section{A}
Texte A.
\section{B}
Texte B.
\end{document}
SIL4
printf '{"type":"libre","titre":"Deux"}\n' > donnees/documents/deux/reglages.json
obtenir 200 '/doc?nom=deux'
contient 'Répartir en parties'
empreinte4=$(sed -n '/name="empreinte"/{s/.*name="empreinte"[^>]*value="\([^"]*\)".*/\1/p;t;s/.*value="\([^"]*\)"[^>]*name="empreinte".*/\1/p;}' message | head -n 1)
poster 200 '/repartir?nom=deux' -d "empreinte=$empreinte4" -H 'X-Scriptorium: 1' -H 'Accept: application/json'
contient '"parties":2'
test -f donnees/documents/deux/libre/partes/a.sil || echec "section A absente (deux)"
test -f donnees/documents/deux/libre/partes/b.sil || echec "section B absente (deux)"

# Clôture : \index reste dans le maître, pas dans la dernière partie.
mkdir -p donnees/documents/cloture/libre
cat > donnees/documents/cloture/libre/document.sil <<'SILC'
\begin[papersize=a5,class=book]{document}
\chapter{Un}
Texte un.
\chapter{Deux}
Texte deux.
\index[genus=generalis]{Index}
\end{document}
SILC
printf '{"type":"libre","titre":"Cloture"}\n' > donnees/documents/cloture/reglages.json
obtenir 200 '/doc?nom=cloture'
empreintec=$(sed -n '/name="empreinte"/{s/.*name="empreinte"[^>]*value="\([^"]*\)".*/\1/p;t;s/.*value="\([^"]*\)"[^>]*name="empreinte".*/\1/p;}' message | head -n 1)
poster 200 '/repartir?nom=cloture' -d "empreinte=$empreintec" -H 'X-Scriptorium: 1' -H 'Accept: application/json'
contient '"parties":2'
grep -q '\\index' donnees/documents/cloture/libre/document.sil || echec "index perdu du maître"
! grep -q '\\index' donnees/documents/cloture/libre/partes/deux.sil || echec "index parti dans la dernière section"

# Commande de titre avec suffixe (\section-x) : pas reconnue comme division.
mkdir -p donnees/documents/suffixe/libre
cat > donnees/documents/suffixe/libre/document.sil <<'SILX'
\begin[papersize=a5,class=book]{document}
\section-x{A}
A
\section-x{B}
B
\end{document}
SILX
printf '{"type":"libre","titre":"Suffixe"}\n' > donnees/documents/suffixe/reglages.json
obtenir 200 '/doc?nom=suffixe'
! grep -q 'Répartir en parties' message || echec "bouton Répartir affiché pour section-x"

# Cas 1 : \part seul avec deux \chapter => les chapitres sont répartis.
mkdir -p donnees/documents/partseule/libre
cat > donnees/documents/partseule/libre/document.sil <<'SILP'
\begin{document}
\part{Partie}
\chapter{Alpha}
Texte alpha.
\chapter{Beta}
Texte beta.
\end{document}
SILP
printf '{"type":"libre","titre":"Part seule"}\n' > donnees/documents/partseule/reglages.json
obtenir 200 '/doc?nom=partseule'
contient 'Répartir en parties'
empreintep=$(sed -n '/name="empreinte"/{s/.*name="empreinte"[^>]*value="\([^"]*\)".*/\1/p;t;s/.*value="\([^"]*\)"[^>]*name="empreinte".*/\1/p;}' message | head -n 1)
poster 200 '/repartir?nom=partseule' -d "empreinte=$empreintep" -H 'X-Scriptorium: 1' -H 'Accept: application/json'
contient '"parties":2'
test -f donnees/documents/partseule/libre/partes/alpha.sil || echec "chapitre alpha absent (part seule)"
test -f donnees/documents/partseule/libre/partes/beta.sil || echec "chapitre beta absent (part seule)"
grep -Fq '\part{Partie}' donnees/documents/partseule/libre/document.sil || echec "part perdue du maître"

# Cas 2 : fichier commençant par \chapter avec deux \section => sections réparties.
mkdir -p donnees/documents/chapitre/libre
cat > donnees/documents/chapitre/libre/document.sil <<'SILCH'
\chapter{Introduction}
\section{Un}
Texte un.
\section{Deux}
Texte deux.
SILCH
printf '{"type":"libre","titre":"Chapitre"}\n' > donnees/documents/chapitre/reglages.json
obtenir 200 '/doc?nom=chapitre'
contient 'Répartir en parties'
empreinteh=$(sed -n '/name="empreinte"/{s/.*name="empreinte"[^>]*value="\([^"]*\)".*/\1/p;t;s/.*value="\([^"]*\)"[^>]*name="empreinte".*/\1/p;}' message | head -n 1)
poster 200 '/repartir?nom=chapitre' -d "empreinte=$empreinteh" -H 'X-Scriptorium: 1' -H 'Accept: application/json'
contient '"parties":2'
test -f donnees/documents/chapitre/libre/partes/un.sil || echec "section un absente (fichier chapitre)"
test -f donnees/documents/chapitre/libre/partes/deux.sil || echec "section deux absente (fichier chapitre)"

# Cas 3 : \part + \chapter + \section => un fichier par chapitre, sections gardées.
mkdir -p donnees/documents/partchap/libre
cat > donnees/documents/partchap/libre/document.sil <<'SILPC'
\begin{document}
\part{P1}
\chapter{C1}
\section{S1}
S1
\section{S2}
S2
\chapter{C2}
\section{S3}
S3
\end{document}
SILPC
printf '{"type":"libre","titre":"Part chap"}\n' > donnees/documents/partchap/reglages.json
obtenir 200 '/doc?nom=partchap'
contient 'Répartir en parties'
empreintepc=$(sed -n '/name="empreinte"/{s/.*name="empreinte"[^>]*value="\([^"]*\)".*/\1/p;t;s/.*value="\([^"]*\)"[^>]*name="empreinte".*/\1/p;}' message | head -n 1)
poster 200 '/repartir?nom=partchap' -d "empreinte=$empreintepc" -H 'X-Scriptorium: 1' -H 'Accept: application/json'
contient '"parties":2'
test -f donnees/documents/partchap/libre/partes/c1.sil || echec "chapitre C1 absent (part/chapitre)"
test -f donnees/documents/partchap/libre/partes/c2.sil || echec "chapitre C2 absent (part/chapitre)"
grep -q '\\section' donnees/documents/partchap/libre/partes/c1.sil || echec "sections perdues du chapitre C1"
grep -Fq '\part{P1}' donnees/documents/partchap/libre/document.sil || echec "part perdue du maître (part/chapitre)"

# Cas 4 : une seule division => pas de bouton (invariant compter < 2).
mkdir -p donnees/documents/unseul/libre
cat > donnees/documents/unseul/libre/document.sil <<'SIL1'
\begin{document}
\chapter{Unique}
Texte.
\end{document}
SIL1
printf '{"type":"libre","titre":"Un seul"}\n' > donnees/documents/unseul/reglages.json
obtenir 200 '/doc?nom=unseul'
! grep -q 'Répartir en parties' message || echec "bouton Répartir affiché pour une seule division"

# Titre accentué : nom de fichier normalisé.
mkdir -p donnees/documents/accentdoc/libre
printf '{"type":"libre","titre":"Accent"}\n' > donnees/documents/accentdoc/reglages.json
cat > donnees/documents/accentdoc/libre/document.sil <<'SIL'
\begin[papersize=a5,class=plain]{document}
\use[module=packages.gabc]
\begin{document}
Bonjour
\end{document}
SIL
poster 200 '/partition?nom=accentdoc' --data-urlencode 'source@donnees/documents/accentdoc/libre/document.sil' -d type=gabc -d titre="Élévation du Très-Saint" -d ligne=4
grep -q '"url"' message || echec "création partition accentuée sans url"
test -f "donnees/documents/accentdoc/libre/gabc/elevation-du-tres-saint.gabc" || echec "nom de partition accentué mal normalisé"

# Insertion après \dies (curseur ligne 1), pas avant.
mkdir -p donnees/documents/diesdoc/libre
printf '{"type":"libre","titre":"Dies"}\n' > donnees/documents/diesdoc/reglages.json
cat > donnees/documents/diesdoc/libre/document.sil <<'SIL'
\dies[titre=Test]{Jour de test}
\cantus{gabc/existant.gabc}
SIL
mkdir -p donnees/documents/diesdoc/libre/gabc
printf 'name:Exist;\n%%%%\n(c4) A(g) (::)\n' > donnees/documents/diesdoc/libre/gabc/existant.gabc
poster 200 '/partition?nom=diesdoc' --data-urlencode 'source@donnees/documents/diesdoc/libre/document.sil' -d type=gabc -d titre='Nouveau' -d ligne=1
grep -q '"url"' message || echec "création partition après dies sans url"
grep -qF '\gabcfile{gabc/nouveau.gabc}' donnees/documents/diesdoc/libre/document.sil || echec "commande partition absente après dies"
l_dies=$(grep -nF '\dies' donnees/documents/diesdoc/libre/document.sil | head -n1 | cut -d: -f1)
l_gabc=$(grep -nF '\gabcfile{gabc/nouveau.gabc}' donnees/documents/diesdoc/libre/document.sil | head -n1 | cut -d: -f1)
[ "$l_dies" -lt "$l_gabc" ] || echec "partition insérée avant \\dies"

# La partition créée s'ouvre aussitôt : sa citation \gabcfile est reconnue
# dans la source enregistrée, dont le texte est conservé.
page_creee=$(sed -n 's/.*"url":"\([^"]*\)".*/\1/p' message | sed 's#\\/#/#g; s#\\u0026#\&#g; s#\\u003d#=#g')
obtenir 200 "$page_creee"
! grep -qF "n’est pas cité" message || echec "partition créée non reconnue comme citée"
grep -qF '\cantus{gabc/existant.gabc}' donnees/documents/diesdoc/libre/document.sil || echec "texte perdu à la création d'une partition"

# Curseur dans un bloc brut : la citation est placée après lui.
mkdir -p donnees/documents/brutdoc/libre
printf '{"type":"libre","titre":"Brut"}\n' > donnees/documents/brutdoc/reglages.json
cat > donnees/documents/brutdoc/libre/document.sil <<'SIL'
\begin[papersize=a5,class=plain]{document}
\begin[type=texte]{raw}
abc
\end{raw}
fin
\end{document}
SIL
poster 200 '/partition?nom=brutdoc' --data-urlencode 'source@donnees/documents/brutdoc/libre/document.sil' -d type=gabc -d titre='Apres' -d ligne=3
cat > attendu <<'SIL'
\begin[papersize=a5,class=plain]{document}
\use[module=packages.gabc]
\begin[type=texte]{raw}
abc
\end{raw}
\gabcfile{gabc/apres.gabc}
fin
\end{document}
SIL
cmp attendu donnees/documents/brutdoc/libre/document.sil || echec "citation mal placée autour d'un bloc brut"

# Module LilyPond ajouté une seule fois si absent du maître.
mkdir -p donnees/documents/ly2doc/libre
printf '{"type":"libre","titre":"Ly2"}\n' > donnees/documents/ly2doc/reglages.json
cat > donnees/documents/ly2doc/libre/document.sil <<'SIL'
\begin[papersize=a5,class=plain]{document}
Bonjour
\end{document}
SIL
poster 200 '/partition?nom=ly2doc' --data-urlencode 'source@donnees/documents/ly2doc/libre/document.sil' -d type=ly -d titre='A' -d ligne=2
grep -q '"url"' message || echec "création partition ly sans module : pas d'url"
grep -qF '\use[module=packages.lilypond]' donnees/documents/ly2doc/libre/document.sil || echec "module lilypond non ajouté"
n_ly=$(grep -cF '\use[module=packages.lilypond]' donnees/documents/ly2doc/libre/document.sil)
[ "$n_ly" = "1" ] || echec "module lilypond ajouté $n_ly fois (attendu 1)"
poster 200 '/partition?nom=ly2doc' --data-urlencode 'source@donnees/documents/ly2doc/libre/document.sil' -d type=ly -d titre='B' -d ligne=2
grep -q '"url"' message || echec "2e création partition ly sans url"
n_ly=$(grep -cF '\use[module=packages.lilypond]' donnees/documents/ly2doc/libre/document.sil)
[ "$n_ly" = "1" ] || echec "module lilypond dupliqué ($n_ly fois)"

# 409 si l'empreinte ne correspond pas.
poster 409 '/partition?nom=ly2doc' --data-urlencode 'source@donnees/documents/ly2doc/libre/document.sil' -d type=ly -d titre='C' -d ligne=2 -d empreinte=0000


arreter_serveur

# Cas 2 : donnees/ dans le dossier courant, lien symbolique suivi.
ln -s ../donnees courant-lien/donnees
cible=$(realpath courant-lien/donnees)
demarrer_sans_donnees "$travail/courant-lien"
grep -qF "(données : $cible)" serveur.log ||
  echec "dossier résolu non annoncé : $(head -n 1 serveur.log)"
obtenir 200 /
contient '>pieces</a>'
test ! -e defaut/donnees || echec "donnees/ créé à côté de l'exécutable"
arreter_serveur

# Cas 3 : du dossier courant vide, donnees/ est créé à côté de l'exécutable.
demarrer_sans_donnees "$travail/vide"
test -d "$travail/defaut/donnees" || echec "donnees/ non créé"
obtenir 200 /
contient 'Aucun document'
arreter_serveur

# Cas 4 : 8080 (ou le port pris par la première) déjà occupé, une seconde
# instance sans argument prend un autre port et répond ; les deux s'arrêtent.
demarrer_sans_donnees "$travail/courant-lien"
serveur_precedent=$serveur
premier_port=$port premier_url=$url
demarrer_sans_donnees "$travail/vide"
[ "$port" != "$premier_port" ] ||
  echec "seconde instance sur le même port que la première ($port)"
obtenir 200 /
contient 'Aucun document'
url=$premier_url
obtenir 200 /
contient '>pieces</a>'
arreter_serveur
serveur=$serveur_precedent
port=$premier_port url=$premier_url
arreter_serveur
serveur_precedent=

# Point A2 : citation de partition au 3e niveau (options conservées).
cat > "$travail/cita.lua" <<'LUA'
local inc = require('scriptorium.inclusions')
local fichiers = {
  ["maitre.sil"] = '\\begin{document}\n\\include[src=chap.sil]\n\\end{document}\n',
  ["chap.sil"] = '\\include[src=jour.sil]\n',
  ["jour.sil"] = '\\cantus[extra=1]{gabc/x.gabc}\n',
}
local cmd = inc.trouver_commande_partition('maitre.sil', 'gabc/x.gabc', function(r) return fichiers[r] end, 'modele')
assert(cmd == '\\cantus[extra=1]{gabc/x.gabc}', cmd)
local cmd2 = inc.trouver_commande_partition('maitre.sil', 'gabc/autre.gabc', function(r) return fichiers[r] end, 'modele')
assert(cmd2 == '\\cantus{gabc/autre.gabc}', cmd2)
print('ok')
LUA
"$exe" -i "$travail/cita.lua" | grep -q ok || echec "citation partition 3e niveau"

# Point A5 : sortie des partitions garde l'extension (.gabc/.ly), pas .sil.
cat > "$travail/chemin.lua" <<'LUA'
local inc = require('scriptorium.inclusions')
assert(inc.chemin_gravure('partes/x.sil') == 'x', inc.chemin_gravure('partes/x.sil'))
assert(inc.chemin_gravure('partes/x.gabc') == 'x.gabc', inc.chemin_gravure('partes/x.gabc'))
assert(inc.chemin_gravure('partes/x.ly') == 'x.ly', inc.chemin_gravure('partes/x.ly'))
assert(inc.est_partition_source('a.gabc') == true)
assert(inc.est_partition_source('a.ly') == true)
assert(inc.est_partition_source('a.ily') == false)
assert(inc.est_partition_source('a.sil') == false)
print('ok')
LUA
"$exe" -i "$travail/chemin.lua" | grep -q ok || echec "chemin_gravure partitions"

# Point 8 : \font[...] sans argument = réglage, \font[...]{texte} = contenu.
cat > "$travail/preambule.lua" <<'LUA'
local inc = require('scriptorium.inclusions')
local p = inc.preamble([[\begin[class=plain]{document}
\use[module=packages.scriptorium]
\font[family=Libertinus Serif,size=11pt]
\font[size=20pt]{Texte en grand}
\begin{document}
Bonjour
\end{document}
]])
assert(p:match("\\font%[family=Libertinus Serif"), "font sans arg manquant du préambule")
assert(not p:match("Texte en grand"), "font avec texte copié dans le préambule")
assert(not p:match("Bonjour"), "contenu copié dans le préambule")
print('ok')
LUA
"$exe" -i "$travail/preambule.lua" | grep -q ok || echec "preamble font contenu"

# Un échec d'execve pendant le lancement doit répondre 500, sans faux succès.
bash "$ici/web-execve.sh" "$exe"

empreintes > apres
diff avant apres || echec "données d'origine modifiées"
echo "web : réussi"
