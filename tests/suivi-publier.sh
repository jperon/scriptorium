#!/usr/bin/env bash
# Publication d'un document suivi sur une forge (création + premier envoi).
#   suivi-publier.sh scriptorium.com [DOSSIER_GIT]
set -euo pipefail
set -E
trap 'echo "suivi-publier : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
  echo "suivi-publier : usage : $0 scriptorium.com [DOSSIER_GIT]" >&2
  exit 2
fi
exe=$1
case "$exe" in
  /*) ;;
  */*) exe="$(cd "$(dirname "$exe")" && pwd)/$(basename "$exe")" ;;
  *) exe="$(pwd)/$exe" ;;
esac
[ -e "$exe" ] || { echo "suivi-publier : exécutable introuvable : $exe" >&2; exit 2; }
racine=$(git rev-parse --show-toplevel 2>/dev/null) || {
  echo "suivi-publier : racine du dépôt introuvable" >&2
  exit 2
}

git_source=${2:-${SCRIPTORIUM_GIT:-}}
if [ -n "$git_source" ]; then
  case "$git_source" in
    /*) ;;
    */*) git_source="$(cd "$(dirname "$git_source")" && pwd)/$(basename "$git_source")" ;;
    *) git_source="$(pwd)/$git_source" ;;
  esac
  export SCRIPTORIUM_GIT=$git_source
fi

windows=0
case "$(uname -s 2>/dev/null)" in
  MINGW*|MSYS*|CYGWIN*) windows=1 ;;
esac

python=python3
if [ "$windows" = 1 ] && ! command -v python3 >/dev/null 2>&1; then
  python=python
fi
if ! command -v "$python" >/dev/null 2>&1; then
  echo "suivi-publier : python3/python absent" >&2
  exit 2
fi
export PYTHONUTF8=1

chemin_python() {
  if [ "$windows" = 1 ]; then
    cygpath -w "$1"
  else
    printf '%s\n' "$1"
  fi
}
chemin_curl() {
  if [ "$windows" = 1 ]; then
    cygpath -m "$1"
  else
    printf '%s\n' "$1"
  fi
}

# curl enveloppé : transforme les --data-urlencode "champ=valeur" dont la valeur
# contient un octet non ASCII ou un retour à la ligne, en "champ@fichier"
# (fichier temporaire, sans retour ajouté), pour que curl natif sous Windows
# reçoive l'UTF-8 via un fichier plutôt que dans la ligne de commande.
curl() {
  local -a args=()
  local prev="" arg champ valeur fichier nonascii
  for arg in "$@"; do
    if [ "$prev" = "--data-urlencode" ]; then
      case "$arg" in
        *=*)
          champ=${arg%%=*}
          valeur=${arg#*=}
          nonascii=$(printf '%s' "$valeur" | LC_ALL=C tr -d '\000-\177')
          case "$valeur" in
            *$'\n'*) nonascii="x" ;;
          esac
          if [ -n "$nonascii" ]; then
            fichier=$(mktemp "${travail}/curl.XXXXXX")
            printf '%s' "$valeur" > "$fichier"
            args+=("$champ@$(chemin_curl "$fichier")")
            prev=""
            continue
          fi
          ;;
      esac
    fi
    args+=("$arg")
    prev="$arg"
  done
  local code=0 debut duree adresse="" a
  if [ "${#args[@]}" -gt 0 ]; then
    for a in "${args[@]}"; do
      case "$a" in
        http://*|https://*) adresse=$a; break ;;
      esac
    done
  fi
  debut=$SECONDS
  if [ "${#args[@]}" -gt 0 ]; then
    command curl "${args[@]}" || code=$?
  else
    command curl || code=$?
  fi
  duree=$((SECONDS - debut))
  if [ "$duree" -ge 10 ] || [ "$code" -eq 28 ]; then
    printf '%s : requête lente : %s s, curl %s, %s\n' "suivi-publier" "$duree" "$code" "$adresse" >&2
  fi
  if [ "$code" -eq 28 ] && [ -n "${travail:-}" ] && [ -f "$travail/serveur.log" ]; then
    tail -n 30 "$travail/serveur.log" >&2 || true
  fi
  if [ "$code" -eq 28 ] && [ -n "${travail:-}" ] && [ -f "$travail/srv.log" ]; then
    tail -n 30 "$travail/srv.log" >&2 || true
  fi
  return "$code"
}

git_http_backend=${GIT_HTTP_BACKEND:-}
if [ -z "$git_http_backend" ] && command -v git >/dev/null 2>&1; then
  exec_path=$(git --exec-path)
  if [ -n "$exec_path" ]; then
    for c in "$exec_path/git-http-backend" "$exec_path/git-http-backend.exe"; do
      if [ -x "$c" ] || [ -f "$c" ]; then
        git_http_backend=$c
        break
      fi
    done
  fi
fi
if [ -z "$git_http_backend" ]; then
  for c in /usr/lib/git-core/git-http-backend /usr/libexec/git-core/git-http-backend; do
    if [ -x "$c" ]; then
      git_http_backend=$c
      break
    fi
  done
fi
if [ -z "$git_http_backend" ] && [ -d /nix/store ]; then
  git_http_backend=$(find /nix/store -maxdepth 4 -name git-http-backend -type f 2>/dev/null | head -1)
fi
[ -n "$git_http_backend" ] || { echo "suivi-publier : git-http-backend introuvable" >&2; exit 2; }

jeton_secret=TOKEN123
export FORGE_JETON=$jeton_secret

travail=$(mktemp -d)
mkdir -p "$travail/donnees" "$travail/reponses" "$travail/forge-root"
: > "$travail/forge.log"
serveur=
forge=
port=
port_forge=
url=
url_forge=
exe_lance=$exe
finir() {
  if [ -n "$forge" ]; then
    kill "$forge" 2>/dev/null || true
    wait "$forge" 2>/dev/null || true
    forge=
  fi
  if [ -n "$serveur" ]; then
    curl -s --max-time 5 -X POST -H "Origin: $url" -d '' "$url/quitter" >/dev/null 2>&1 || true
    i=0
    while [ "$i" -lt 25 ] && kill -0 "$serveur" 2>/dev/null; do
      sleep 0.2
      i=$((i + 1))
    done
    if kill -0 "$serveur" 2>/dev/null; then
      kill "$serveur" 2>/dev/null || true
      wait "$serveur" 2>/dev/null || true
    fi
    serveur=
  fi
  rm -rf "$travail"
}
trap finir EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echec() {
  echo "suivi-publier : $*" >&2
  if [ -f "$travail/reponse" ]; then
    echo "--- réponse (début) ---" >&2
    head -c 800 "$travail/reponse" >&2
    echo >&2
  fi
  if [ -f "$travail/srv.log" ]; then
    echo "--- serveur web ---" >&2
    tail -n 60 "$travail/srv.log" >&2
  fi
  if [ -f "$travail/forge-serveur.log" ]; then
    echo "--- forge ---" >&2
    tail -n 60 "$travail/forge-serveur.log" >&2
  fi
  exit 1
}

case "$(uname -s 2>/dev/null)" in
  MINGW*|MSYS*|CYGWIN*)
    exe_lance=$travail/scriptorium.exe
    cp "$exe" "$exe_lance"
    ;;
esac

demarrer() {
  local _essai i
  for _essai in 1 2 3 4 5; do
    port=$((20000 + (RANDOM % 20000)))
    url=http://127.0.0.1:$port
    set -m
    if [ "$exe_lance" = "$exe" ] && [ "$(head -c 2 "$exe" 2>/dev/null)" = "MZ" ]; then
      sh "$exe" web --sans-navigateur --donnees "$travail/donnees" --port "$port" > "$travail/srv.log" 2>&1 &
    else
      "$exe_lance" web --sans-navigateur --donnees "$travail/donnees" --port "$port" > "$travail/srv.log" 2>&1 &
    fi
    serveur=$!
    set +m
    i=0
    while [ "$i" -lt 100 ]; do
      if grep -q "^scriptorium : $url/" "$travail/srv.log" 2>/dev/null; then
        return 0
      fi
      if ! kill -0 "$serveur" 2>/dev/null; then
        break
      fi
      sleep 0.1
      i=$((i + 1))
    done
    if kill -0 "$serveur" 2>/dev/null; then
      if ! kill "$serveur" 2>/dev/null; then
        :
      fi
      if ! wait "$serveur" 2>/dev/null; then
        :
      fi
    fi
    serveur=
  done
  echec "serveur web non démarré"
}

compteur_reponses=0
requete() {
  local attendu=$1 chemin=$2
  shift 2
  local code
  code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' "$@")
  compteur_reponses=$((compteur_reponses + 1))
  cp "$travail/reponse" "$travail/reponses/$(printf '%03d' "$compteur_reponses").html"
  if [ "$code" != "$attendu" ]; then
    echec "$chemin : code $code (attendu $attendu)"
  fi
}
obtenir() {
  local attendu=$1 chemin=$2
  shift 2
  requete "$attendu" "$chemin" "$@" "$url$chemin"
}
poster() {
  local attendu=$1 chemin=$2
  shift 2
  requete "$attendu" "$chemin" -H "Origin: $url" "$@" "$url$chemin"
}
contient() {
  if ! grep -q -- "$1" "$travail/reponse"; then
    echec "« $1 » absent de la réponse"
  fi
}
absent() {
  if grep -q -- "$1" "$travail/reponse"; then
    echec "« $1 » présent alors qu’il ne devrait pas"
  fi
}

doc_nom=
doc_libre=
creer_document() {
  local titre=$1 principale=${2:-}
  if [ -n "$principale" ]; then
    poster 303 /documents -d 'modele=vide' -d "titre=$titre" -d 'suivre=1' -d "principale=$principale" -d 'nom_auteur=Auteur Test' -d 'courriel=auteur@example.com' -D "$travail/entetes-doc"
  else
    poster 303 /documents -d 'modele=vide' -d "titre=$titre" -d 'suivre=1' -d 'nom_auteur=Auteur Test' -d 'courriel=auteur@example.com' -D "$travail/entetes-doc"
  fi
  if ! grep -qi '^location: /doc?nom=' "$travail/entetes-doc"; then
    echec "création du document « $titre » échouée"
  fi
  doc_nom=$(grep -i '^location:' "$travail/entetes-doc" | tr -d '\r' | sed 's/.*nom=//')
  if [ -z "$doc_nom" ]; then
    echec "nom du document « $titre » absent"
  fi
  doc_libre="$travail/donnees/documents/$doc_nom/libre"
  if [ ! -d "$doc_libre/.git" ]; then
    echec "pas de dépôt git pour le document « $titre »"
  fi
}

commit_local() {
  git -C "$1" rev-parse "refs/heads/$2"
}
commit_distant() {
  git --git-dir="$travail/forge-root/$1" rev-parse "refs/heads/$2"
}
verifier_sans_origine() {
  local remotes
  remotes=$(git -C "$1" remote)
  if [ -n "$remotes" ]; then
    echec "$2 : remote non vide : $remotes"
  fi
}
verifier_amont() {
  local libre=$1 branche=$2 valeur
  valeur=$(git -C "$libre" config "branch.$branche.remote") || echec "amont remote absent pour $branche"
  if [ "$valeur" != "origin" ]; then
    echec "amont remote de $branche : $valeur (attendu origin)"
  fi
  valeur=$(git -C "$libre" config "branch.$branche.merge") || echec "amont merge absent pour $branche"
  if [ "$valeur" != "refs/heads/$branche" ]; then
    echec "amont merge de $branche : $valeur (attendu refs/heads/$branche)"
  fi
}
journal_depuis() {
  awk -v n="$1" 'NR > n' "$travail/forge.log"
}
creer_depot_nu() {
  local nom=$1
  git init --bare -q -b main "$travail/forge-root/$nom"
  git --git-dir="$travail/forge-root/$nom" config http.receivepack true
}
collab() {
  GIT_TERMINAL_PROMPT=0 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.extraHeader \
    GIT_CONFIG_VALUE_0="Authorization: Basic $(printf '%s' "moi:$jeton_secret" | base64 | tr -d '\r\n')" \
    git -c core.autocrlf=false "$@"
}
lister_branches_distantes() {
  git --git-dir="$travail/forge-root/$1" for-each-ref --format='%(refname:short)' refs/heads > "$travail/branches-dist.txt"
  wc -l < "$travail/branches-dist.txt" | tr -d ' '
}

"$python" "$(chemin_python "$racine/tests/forge-fausse.py")" "$(chemin_python "$git_http_backend")" "$(chemin_python "$travail/forge-root")" "$(chemin_python "$travail/port-forge")" "$(chemin_python "$travail/forge.log")" > "$travail/forge-serveur.log" 2>&1 &
forge=$!
for i in $(seq 100); do
  if [ -s "$travail/port-forge" ]; then
    break
  fi
  if ! kill -0 "$forge" 2>/dev/null; then
    echec "forge non démarrée"
  fi
  sleep 0.1
done
if [ ! -s "$travail/port-forge" ]; then
  echec "forge non démarrée (port absent)"
fi
port_forge=$(cat "$travail/port-forge" | tr -d '\r\n')
url_forge=http://127.0.0.1:$port_forge

demarrer

# a. boucle github, gitlab, gitea : 200 ; le dépôt nu a exactement deux branches,
# chacune au même commit que la branche locale ; corps JSON journalisé privé
# et sans auto-initialisation ; remote et merge des deux branches ;
# origin/HEAD = branche principale.
nom_a_github=
for type_forge in github gitlab gitea; do
  depot="depot-$type_forge"
  creer_document "Doc pub $type_forge"
  nom_cas=$doc_nom
  libre_cas=$doc_libre
  if [ "$type_forge" = "github" ]; then
    nom_a_github=$nom_cas
  fi
  wb=$(git -C "$libre_cas" branch --show-current)
  avant_journal=$(wc -l < "$travail/forge.log" | tr -d ' ')
  poster 200 "/suivi/creer-distant?nom=$nom_cas" -d "type=$type_forge" -d "site=$url_forge" -d "nom_depot=$depot" -d 'visibilite=prive' -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
  contient 'a été créé et publié'
  journal_cas=$(journal_depuis "$avant_journal")
  if [ "$type_forge" = "gitlab" ]; then
    if ! printf '%s\n' "$journal_cas" | grep -E -q '"visibility": *"private"'; then
      echec "a gitlab : corps journalisé non privé"
    fi
    if ! printf '%s\n' "$journal_cas" | grep -E -q '"initialize_with_readme": *false'; then
      echec "a gitlab : initialize_with_readme absent ou faux dans le corps journalisé"
    fi
    if printf '%s\n' "$journal_cas" | grep -E -q '"initialize_with_readme": *true'; then
      echec "a gitlab : auto-initialisation demandée dans le corps journalisé"
    fi
  else
    if ! printf '%s\n' "$journal_cas" | grep -E -q '"private": *true'; then
      echec "a $type_forge : corps journalisé non privé"
    fi
    if ! printf '%s\n' "$journal_cas" | grep -E -q '"auto_init": *false'; then
      echec "a $type_forge : auto_init absent ou faux dans le corps journalisé"
    fi
    if printf '%s\n' "$journal_cas" | grep -E -q '"auto_init": *true'; then
      echec "a $type_forge : auto-initialisation demandée dans le corps journalisé"
    fi
  fi
  nb=$(lister_branches_distantes "$depot.git")
  if [ "$nb" != "2" ]; then
    echec "a $type_forge : $nb branches distantes (attendu 2)"
  fi
  if ! grep -F -x -q 'main' "$travail/branches-dist.txt"; then
    echec "a $type_forge : branche principale distante absente"
  fi
  if ! grep -F -x -q -- "$wb" "$travail/branches-dist.txt"; then
    echec "a $type_forge : branche de travail distante absente"
  fi
  local_main=$(commit_local "$libre_cas" main)
  dist_main=$(commit_distant "$depot.git" main)
  if [ "$local_main" != "$dist_main" ]; then
    echec "a $type_forge : principale distante différente de la locale"
  fi
  local_travail=$(commit_local "$libre_cas" "$wb")
  dist_travail=$(commit_distant "$depot.git" "$wb")
  if [ "$local_travail" != "$dist_travail" ]; then
    echec "a $type_forge : branche de travail distante différente de la locale"
  fi
  verifier_amont "$libre_cas" main
  verifier_amont "$libre_cas" "$wb"
  tete_origine=$(git -C "$libre_cas" symbolic-ref refs/remotes/origin/HEAD) || echec "a $type_forge : origin/HEAD illisible"
  if [ "$tete_origine" != "refs/remotes/origin/main" ]; then
    echec "a $type_forge : origin/HEAD = $tete_origine (attendu refs/remotes/origin/main)"
  fi
done

# b. document créé avec principale=tronc : la branche distante principale est
# tronc, HEAD du dépôt suivi aussi dans origin/HEAD.
creer_document "Doc pub tronc" tronc
nom_b=$doc_nom
libre_b=$doc_libre
poster 200 "/suivi/creer-distant?nom=$nom_b" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=depot-b' -d 'visibilite=prive' -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
contient 'a été créé et publié'
nb=$(lister_branches_distantes "depot-b.git")
if [ "$nb" != "2" ]; then
  echec "b : $nb branches distantes (attendu 2)"
fi
if ! grep -F -x -q 'tronc' "$travail/branches-dist.txt"; then
  echec "b : branche distante tronc absente"
fi
local_tronc=$(commit_local "$libre_b" tronc)
dist_tronc=$(commit_distant "depot-b.git" tronc)
if [ "$local_tronc" != "$dist_tronc" ]; then
  echec "b : tronc distant différent du local"
fi
tete_origine=$(git -C "$libre_b" symbolic-ref refs/remotes/origin/HEAD) || echec "b : origin/HEAD illisible"
if [ "$tete_origine" != "refs/remotes/origin/tronc" ]; then
  echec "b : origin/HEAD = $tete_origine (attendu refs/remotes/origin/tronc)"
fi
origin_tronc=$(git -C "$libre_b" rev-parse refs/remotes/origin/tronc)
if [ "$origin_tronc" != "$local_tronc" ]; then
  echec "b : origin/tronc différent du tronc local"
fi

# c. visibilite=public donne un corps public ; visibilite=autre donne 400 et
# le journal de la forge est inchangé.
creer_document "Doc pub public"
avant_journal=$(wc -l < "$travail/forge.log" | tr -d ' ')
poster 200 "/suivi/creer-distant?nom=$doc_nom" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=depot-c-public' -d 'visibilite=public' -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
contient 'a été créé et publié'
journal_cas=$(journal_depuis "$avant_journal")
if ! printf '%s\n' "$journal_cas" | grep -E -q '"private": *false'; then
  echec "c : corps journalisé non public pour visibilite=public"
fi
creer_document "Doc pub autre"
nom_c=$doc_nom
libre_c=$doc_libre
cp "$travail/forge.log" "$travail/forge.log.avant-c"
poster 400 "/suivi/creer-distant?nom=$nom_c" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=depot-c-autre' -d 'visibilite=autre' -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
if ! cmp -s "$travail/forge.log.avant-c" "$travail/forge.log"; then
  echec "c : journal de la forge changé pour visibilite=autre"
fi
verifier_sans_origine "$libre_c" "c visibilite=autre"

# d. nom « pris » : 409 pour chacun des trois types, aucune origine.
for type_forge in github gitlab gitea; do
  creer_document "Doc pris $type_forge"
  poster 409 "/suivi/creer-distant?nom=$doc_nom" -d "type=$type_forge" -d "site=$url_forge" -d 'nom_depot=pris' -d 'visibilite=prive' -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
  verifier_sans_origine "$doc_libre" "d $type_forge nom pris"
done

# e. jeton mauvais : 403 ; « sans-droit » : 403 ; jeton vide : 400.
creer_document "Doc jeton refuse"
nom_e=$doc_nom
poster 403 "/suivi/creer-distant?nom=$nom_e" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=depot-e' -d 'visibilite=prive' -d 'jeton=MAUVAIS' -d 'utilisateur=moi' -d 'retenir=1'
contient 'Le jeton a été refusé par le site'
poster 403 "/suivi/creer-distant?nom=$nom_e" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=depot-e' -d 'visibilite=prive' -d 'jeton=sans-droit' -d 'utilisateur=moi' -d 'retenir=1'
contient 'n’a pas les droits'
poster 400 "/suivi/creer-distant?nom=$nom_e" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=depot-e' -d 'visibilite=prive' -d 'jeton=' -d 'utilisateur=moi' -d 'retenir=1'
contient 'Le jeton est nécessaire'
poster 200 "/suivi/creer-distant?nom=$nom_e" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=depot-e' -d 'visibilite=prive' --data-urlencode "jeton= $jeton_secret " --data-urlencode 'utilisateur= moi ' -d 'retenir=1'
contient 'a été créé et publié'

# f. nom « ailleurs » : 400, aucune origine ; « redirige » : 502, et /other
# absent du journal.
creer_document "Doc ailleurs"
poster 400 "/suivi/creer-distant?nom=$doc_nom" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=ailleurs' -d 'visibilite=prive' -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
verifier_sans_origine "$doc_libre" "f ailleurs"
creer_document "Doc redirige"
poster 502 "/suivi/creer-distant?nom=$doc_nom" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=redirige' -d 'visibilite=prive' -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
if grep -q '/other' "$travail/forge.log"; then
  echec "f : /other présent dans le journal de la forge"
fi

# g. site d’un mauvais type (404, nom « absent ») : 400 et aucune origine.
creer_document "Doc absent"
poster 400 "/suivi/creer-distant?nom=$doc_nom" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=absent' -d 'visibilite=prive' -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
contient 'Ce site ne répond pas comme prévu : vérifiez son type et son adresse.'
verifier_sans_origine "$doc_libre" "g absent"

# h. origine déjà réglée : 409 et journal inchangé.
cp "$travail/forge.log" "$travail/forge.log.avant-h"
poster 409 "/suivi/creer-distant?nom=$nom_a_github" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=depot-h' -d 'visibilite=prive' -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
if ! cmp -s "$travail/forge.log.avant-h" "$travail/forge.log"; then
  echec "h : journal de la forge changé alors que l’origine était déjà réglée"
fi

# i. dépôt nu vide fait par l’essai, adresse collée par /suivi/origine, puis
# /suivi/publier avec jeton mauvais : 403 (et la page vise /suivi/publier),
# puis bon jeton : 200.
creer_depot_nu "depot-i-vide.git"
creer_document "Doc pub i"
nom_i=$doc_nom
poster 303 "/suivi/origine?nom=$nom_i" --data-urlencode "adresse=$url_forge/depot-i-vide.git"
poster 403 "/suivi/publier?nom=$nom_i" -d 'jeton=MAUVAIS' -d 'utilisateur=moi' -d 'retenir=1'
contient '/suivi/publier?nom='
contient 'Publier le document'
absent 'copie personnelle'
poster 200 "/suivi/publier?nom=$nom_i" --data-urlencode "jeton= $jeton_secret " -d 'utilisateur=moi' -d 'retenir=1'
contient 'Le document est publié'
nb=$(lister_branches_distantes "depot-i-vide.git")
if [ "$nb" != "2" ]; then
  echec "i : $nb branches distantes après publication (attendu 2)"
fi

# j. dépôt distant non vide, d’une autre histoire, adresse collée puis
# /suivi/publier : 409, et les références distantes sont strictement identiques.
mkdir -p "$travail/src-j"
printf 'autre histoire\n' > "$travail/src-j/fichier.txt"
git init -q -b main "$travail/src-j"
git -C "$travail/src-j" config user.name "Auteur Test"
git -C "$travail/src-j" config user.email "auteur@example.com"
git -C "$travail/src-j" add fichier.txt
git -C "$travail/src-j" commit -q -m "autre histoire"
creer_depot_nu "depot-j-occupe.git"
git -C "$travail/src-j" push -q "$travail/forge-root/depot-j-occupe.git" main:main
creer_document "Doc pub j"
nom_j=$doc_nom
poster 303 "/suivi/origine?nom=$nom_j" --data-urlencode "adresse=$url_forge/depot-j-occupe.git"
git --git-dir="$travail/forge-root/depot-j-occupe.git" for-each-ref > "$travail/refs-j-avant.txt"
poster 409 "/suivi/publier?nom=$nom_j" -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
git --git-dir="$travail/forge-root/depot-j-occupe.git" for-each-ref > "$travail/refs-j-apres.txt"
if ! cmp -s "$travail/refs-j-avant.txt" "$travail/refs-j-apres.txt"; then
  echec "j : références distantes changées par une publication refusée"
fi

# k. reprise : dépôt où seule la branche principale est déjà poussée au même
# commit, puis /suivi/publier : 200, deux branches.
creer_depot_nu "depot-k-reprise.git"
creer_document "Doc pub k"
nom_k=$doc_nom
libre_k=$doc_libre
wb_k=$(git -C "$libre_k" branch --show-current)
poster 303 "/suivi/origine?nom=$nom_k" --data-urlencode "adresse=$url_forge/depot-k-reprise.git"
collab -C "$libre_k" push -q origin main
nb=$(lister_branches_distantes "depot-k-reprise.git")
if [ "$nb" != "1" ]; then
  echec "k : $nb branches distantes avant la reprise (attendu 1)"
fi
poster 200 "/suivi/publier?nom=$nom_k" -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
contient 'Le document est publié'
nb=$(lister_branches_distantes "depot-k-reprise.git")
if [ "$nb" != "2" ]; then
  echec "k : $nb branches distantes après la reprise (attendu 2)"
fi
local_main=$(commit_local "$libre_k" main)
dist_main=$(commit_distant "depot-k-reprise.git" main)
if [ "$local_main" != "$dist_main" ]; then
  echec "k : principale distante différente de la locale après la reprise"
fi
local_travail=$(commit_local "$libre_k" "$wb_k")
dist_travail=$(commit_distant "depot-k-reprise.git" "$wb_k")
if [ "$local_travail" != "$dist_travail" ]; then
  echec "k : branche de travail distante différente de la locale après la reprise"
fi

# l. ensuite texte modifié, nouvelle version, /suivi/envoyer : 200 ; la
# principale distante n’a pas bougé, la branche de travail distante est la locale.
dist_principale_avant=$(commit_distant "depot-k-reprise.git" main)
printf 'modification supplémentaire\n' >> "$libre_k/document.sil"
poster 303 "/suivi/enregistrer?nom=$nom_k" --data-urlencode 'chemin=document.sil' --data-urlencode 'message=Version modifiée' --data-urlencode 'nom_auteur=Auteur Test' --data-urlencode 'courriel=auteur@example.com'
poster 200 "/suivi/envoyer?nom=$nom_k" -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
dist_principale_apres=$(commit_distant "depot-k-reprise.git" main)
if [ "$dist_principale_avant" != "$dist_principale_apres" ]; then
  echec "l : la principale distante a bougé lors de l’envoi"
fi
local_main=$(commit_local "$libre_k" main)
if [ "$dist_principale_apres" != "$local_main" ]; then
  echec "l : la principale distante a divergé de la principale locale"
fi
local_travail=$(commit_local "$libre_k" "$wb_k")
dist_travail=$(commit_distant "depot-k-reprise.git" "$wb_k")
if [ "$local_travail" != "$dist_travail" ]; then
  echec "l : la branche de travail distante n’est pas la locale"
fi

# m. page /suivi/git : contient l’action /suivi/creer-distant avant, et ni
# /suivi/creer-distant ni /suivi/publier après.
creer_document "Doc pub m"
nom_m=$doc_nom
obtenir 200 "/suivi/git?nom=$nom_m"
contient '/suivi/creer-distant'
poster 200 "/suivi/creer-distant?nom=$nom_m" -d 'type=github' -d "site=$url_forge" -d 'nom_depot=depot-m' -d 'visibilite=prive' -d "jeton=$jeton_secret" -d 'utilisateur=moi' -d 'retenir=1'
obtenir 200 "/suivi/git?nom=$nom_m"
absent '/suivi/creer-distant'
absent '/suivi/publier'

# n. le jeton n’est ni sous donnees/, ni dans srv.log, ni dans aucune réponse
# gardée, ni dans le journal de la forge.
jeton_b64=$(printf '%s' "moi:$jeton_secret" | base64 | tr -d '\r\n')
for secret in "$jeton_secret" "$jeton_b64"; do
  if grep -R -q -F -- "$secret" "$travail/donnees" 2>/dev/null; then
    echec "n : le jeton est présent sous donnees/"
  fi
  if grep -q -F -- "$secret" "$travail/srv.log"; then
    echec "n : le jeton est présent dans srv.log"
  fi
  if grep -R -q -F -- "$secret" "$travail/reponses" 2>/dev/null; then
    echec "n : le jeton est présent dans une réponse gardée"
  fi
  if grep -q -F -- "$secret" "$travail/forge.log"; then
    echec "n : le jeton est présent dans le journal de la forge"
  fi
done

echo "suivi-publier : réussi (port $port)"
