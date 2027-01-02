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
case "$exe" in /*) ;; */*) exe="$(cd "$(dirname "$exe")" && pwd)/$(basename "$exe")" ;; *) exe="$(pwd)/$exe" ;; esac
[ -e "$exe" ] || { echo "suivi-publier : exécutable introuvable : $exe" >&2; exit 2; }
racine=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "suivi-publier : racine introuvable" >&2; exit 2; }
git_source=${2:-${SCRIPTORIUM_GIT:-}}
if [ -n "$git_source" ]; then
  case "$git_source" in /*) ;; */*) git_source="$(cd "$(dirname "$git_source")" && pwd)/$(basename "$git_source")" ;; *) git_source="$(pwd)/$git_source" ;; esac
  export SCRIPTORIUM_GIT=$git_source
fi
python=python3
command -v "$python" >/dev/null 2>&1 || python=python
export PYTHONUTF8=1
travail=$(mktemp -d)
serveur=; forge=; port=; port_forge=; url=
finir() {
  [ -n "$serveur" ] && { curl -s --max-time 5 -X POST -H "Origin: $url" -d '' "$url/quitter" >/dev/null 2>&1 || true; kill "$serveur" 2>/dev/null || true; wait "$serveur" 2>/dev/null || true; serveur=; }
  [ -n "$forge" ] && { kill "$forge" 2>/dev/null || true; wait "$forge" 2>/dev/null || true; forge=; }
  rm -rf "$travail"
}
trap finir EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
echec() { echo "suivi-publier : $*" >&2; if [ -f "$travail/reponse" ]; then head -c 400 "$travail/reponse" >&2 || true; echo >&2; fi; exit 1; }
mkdir "$travail/donnees" "$travail/gitroot"
git_http_backend=$(git --exec-path)/git-http-backend
[ -x "$git_http_backend" ] || git_http_backend=/usr/lib/git-core/git-http-backend
export GIT_HTTP_UTILISATEUR=moi GIT_HTTP_JETON=TOKEN123 FORGE_JETON=TOKEN123
"$python" "$racine/tests/git-http.py" "$git_http_backend" "$travail/gitroot" "$travail/port-git" >"$travail/git.log" 2>&1 &
serveur_git=$!
for i in $(seq 100); do [ -s "$travail/port-git" ] && break; sleep 0.1; done
port_git=$(cat "$travail/port-git" | tr -d '\r\n')
# forge
"$python" "$racine/tests/forge-fausse.py" "$git_http_backend" "$travail/gitroot" "$travail/port-forge" "$travail/forge.log" >"$travail/forge-launch.log" 2>&1 &
forge=$!
for i in $(seq 100); do [ -s "$travail/port-forge" ] && break; sleep 0.1; done
port_forge=$(cat "$travail/port-forge" | tr -d '\r\n')
# serveur web
port=$((20000 + (RANDOM % 20000))); url=http://127.0.0.1:$port
"$exe" web --sans-navigateur --donnees "$travail/donnees" --port "$port" >"$travail/srv.log" 2>&1 &
serveur=$!
for i in $(seq 100); do grep -q "^scriptorium : $url/" "$travail/srv.log" 2>/dev/null && break; sleep 0.1; done
grep -q "^scriptorium : $url/" "$travail/srv.log" || echec "serveur non démarré"

curl() { command curl "$@"; }
obtenir() { local attendu=$1 chemin=$2; shift 2; local c; c=$(command curl -s --max-time 20 -o "$travail/reponse" -w '%{http_code}' "$@" "$url$chemin"); [ "$c" = "$attendu" ] || echec "$chemin : code $c (attendu $attendu)"; }
poster() { local attendu=$1 chemin=$2; shift 2; local c; c=$(command curl -s --max-time 20 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" "$@" "$url$chemin"); [ "$c" = "$attendu" ] || echec "$chemin : code $c (attendu $attendu)"; }

# créer un document suivi
poster 303 /documents -d 'modele=vide' -d 'titre=Doc pub' -d 'suivre=1' -d 'nom_auteur=Auteur Test' -d 'courriel=auteur@example.com' -D "$travail/h.txt"
nom=$(grep -i '^location:' "$travail/h.txt" | tr -d '\r' | sed 's/.*nom=//')
[ -n "$nom" ] || echec "nom absent"
# créer le dépôt partagé
poster 200 "/suivi/creer-distant?nom=$nom" \
  -d "type=github" -d "site=http://127.0.0.1:$port_forge" -d "nom_depot=mondepot" -d "visibilite=prive" -d "jeton=TOKEN123" -d "utilisateur=alice" -d "retenir=1"
grep -q 'a été créé et publié' "$travail/reponse" || echec "publication non confirmée"
# vérifier deux branches sur le dépôt nu
branches=$(git --git-dir="$travail/gitroot/mondepot.git" branch 2>/dev/null | tr -d ' *')
echo "$branches" | grep -qx 'main' || echec "branche principale absente"
echo "$branches" | grep -q 'scriptorium/' || echec "branche de travail absente"
# upstream des deux branches
cd "$travail/donnees/documents/$nom/libre"
[ "$(git config branch.main.remote)" = "origin" ] || echec "upstream main.remote"
[ "$(git config branch.main.merge)" = "refs/heads/main" ] || echec "upstream main.merge"
wb=$(git branch --show-current)
[ "$(git config branch.$wb.remote)" = "origin" ] || echec "upstream travail.remote"
# origin/HEAD = principale
[ "$(git symbolic-ref refs/remotes/origin/HEAD)" = "refs/remotes/origin/main" ] || echec "origin/HEAD"
# nom pris -> 409 (sur un document sans origine)
poster 303 /documents -d 'modele=vide' -d 'titre=Doc pris' -d 'suivre=1' -d 'nom_auteur=Auteur Test' -d 'courriel=auteur@example.com' -D "$travail/hp.txt"
nom_pris=$(grep -i '^location:' "$travail/hp.txt" | tr -d '\r' | sed 's/.*nom=//')
code=$(curl -s -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/creer-distant?nom=$nom_pris" \
  -d "type=github" -d "site=http://127.0.0.1:$port_forge" -d "nom_depot=pris" -d "visibilite=prive" -d "jeton=TOKEN123" -d "utilisateur=alice" -d "retenir=1")
[ "$code" = "409" ] || echec "nom pris : code $code (attendu 409)"
# jeton n'apparaît pas dans les données
if grep -R -q 'TOKEN123' "$travail/donnees" 2>/dev/null; then echec "jeton dans les données"; fi
echo "suivi-publier : réussi (port $port)"