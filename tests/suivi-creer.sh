#!/usr/bin/env bash
# Création d'un document avec suivi git (création et commencer).
#   suivi-creer.sh scriptorium.com [DOSSIER_GIT]
set -euo pipefail
set -E
trap 'echo "suivi-creer : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
  echo "suivi-creer : usage : $0 scriptorium.com [DOSSIER_GIT]" >&2
  exit 2
fi
exe=$1
case "$exe" in
  /*) ;;
  */*) exe="$(cd "$(dirname "$exe")" && pwd)/$(basename "$exe")" ;;
  *) exe="$(pwd)/$exe" ;;
esac
[ -e "$exe" ] || { echo "suivi-creer : exécutable introuvable : $exe" >&2; exit 2; }
racine=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "suivi-creer : racine introuvable" >&2; exit 2; }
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
case "$(uname -s 2>/dev/null)" in MINGW*|MSYS*|CYGWIN*) windows=1 ;; esac
python=python3
if [ "$windows" = 1 ] && ! command -v python3 >/dev/null 2>&1; then python=python; fi
command -v "$python" >/dev/null 2>&1 || { echo "suivi-creer : python absent" >&2; exit 2; }
export PYTHONUTF8=1
chemin_python() { if [ "$windows" = 1 ]; then cygpath -w "$1"; else printf '%s\n' "$1"; fi; }
chemin_curl() { if [ "$windows" = 1 ]; then cygpath -m "$1"; else printf '%s\n' "$1"; fi; }
curl() {
  local -a args=(); local prev="" arg champ valeur fichier nonascii
  for arg in "$@"; do
    if [ "$prev" = "--data-urlencode" ]; then
      case "$arg" in
        *=*) champ=${arg%%=*}; valeur=${arg#*=}; nonascii=$(printf '%s' "$valeur" | LC_ALL=C tr -d '\000-\177')
          case "$valeur" in *$'\n'*) nonascii="x" ;; esac
          if [ -n "$nonascii" ]; then fichier=$(mktemp "${travail}/curl.XXXXXX"); printf '%s' "$valeur" > "$fichier"; args+=("$champ@$(chemin_curl "$fichier")"); prev=""; continue; fi ;;
      esac
    fi
    args+=("$arg"); prev="$arg"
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
    printf '%s : requête lente : %s s, curl %s, %s\n' "suivi-creer" "$duree" "$code" "$adresse" >&2
  fi
  if [ "$code" -eq 28 ] && [ -n "${travail:-}" ] && [ -f "$travail/serveur.log" ]; then
    tail -n 30 "$travail/serveur.log" >&2 || true
  fi
  return "$code"
}
travail=$(mktemp -d)
serveur=; port=; url=; exe_lance=$exe; serveur_git2=
finir() {
  if [ -n "${serveur_git2:-}" ]; then
    kill "$serveur_git2" 2>/dev/null || true
    wait "$serveur_git2" 2>/dev/null || true
    serveur_git2=
  fi
  if [ -n "$serveur" ]; then
    curl -s --max-time 5 -X POST -H "Origin: $url" -d '' "$url/quitter" >/dev/null 2>&1 || true
    i=0; while [ "$i" -lt 25 ] && kill -0 "$serveur" 2>/dev/null; do sleep 0.2; i=$((i+1)); done
    if kill -0 "$serveur" 2>/dev/null; then kill "$serveur" 2>/dev/null || true; wait "$serveur" 2>/dev/null || true; fi
    serveur=
  fi
  rm -rf "$travail"
}
trap finir EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
echec() { echo "suivi-creer : $*" >&2; if [ -f "$travail/reponse" ]; then echo "--- réponse ---" >&2; head -c 800 "$travail/reponse" >&2 || true; echo >&2; fi; if [ -f "$travail/serveur.log" ]; then echo "--- serveur ---" >&2; tail -n 40 "$travail/serveur.log" >&2 || true; fi; exit 1; }
mkdir "$travail/donnees"
case "$(uname -s 2>/dev/null)" in MINGW*|MSYS*|CYGWIN*) exe_lance=$travail/scriptorium.exe; cp "$exe" "$exe_lance" ;; esac
demarrer() {
  local _essai i
  for _essai in 1 2 3 4 5; do
    port=$((20000 + (RANDOM % 20000))); url=http://127.0.0.1:$port
    set -m
    if [ "$exe_lance" = "$exe" ] && [ "$(head -c 2 "$exe" 2>/dev/null)" = "MZ" ]; then
      sh "$exe" web --sans-navigateur --donnees "$travail/donnees" --port "$port" > "$travail/serveur.log" 2>&1 &
    else
      "$exe_lance" web --sans-navigateur --donnees "$travail/donnees" --port "$port" > "$travail/serveur.log" 2>&1 &
    fi
    serveur=$!; set +m
    i=0; while [ "$i" -lt 100 ]; do if grep -q "^scriptorium : $url/" "$travail/serveur.log" 2>/dev/null; then return 0; fi; if ! kill -0 "$serveur" 2>/dev/null; then break; fi; sleep 0.1; i=$((i+1)); done
    kill "$serveur" 2>/dev/null || true; wait "$serveur" 2>/dev/null || true; serveur=
  done
  echec "serveur non démarré"
}
obtenir() { local attendu=$1 chemin=$2 code; shift 2; code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' "$@" "$url$chemin"); [ "$code" = "$attendu" ] || echec "$chemin : code $code (attendu $attendu)"; }
poster() { local attendu=$1 chemin=$2; shift 2; obtenir "$attendu" "$chemin" -H "Origin: $url" "$@"; }
contient() { grep -q -- "$1" "$travail/reponse" || echec "« $1 » absent"; }
absent() { grep -q -- "$1" "$travail/reponse" && echec "« $1 » présent" || true; }

demarrer

# 1. création avec suivi
poster 303 /documents -d 'modele=vide' -d 'titre=Doc suivi' -d 'suivre=1' -d 'nom_auteur=Auteur Test' -d 'courriel=auteur@example.com' -D "$travail/entetes"
grep -qi '^location: /doc?nom=' "$travail/entetes" || echec "création doc suivi échouée"
nom=$(grep -i '^location:' "$travail/entetes" | tr -d '\r' | sed 's/.*nom=//')
[ -d "$travail/donnees/documents/$nom/libre/.git" ] || echec "pas de .git"
count=$(git -C "$travail/donnees/documents/$nom/libre" rev-list --count HEAD 2>/dev/null || echo 0)
[ "$count" = "1" ] || echec "commits : $count (attendu 1)"
branche=$(git -C "$travail/donnees/documents/$nom/libre" branch --show-current)
case "$branche" in scriptorium/*) ;; *) echec "branche de travail attendue, obtenu : $branche" ;; esac
status=$(git -C "$travail/donnees/documents/$nom/libre" status --porcelain)
[ -z "$status" ] || echec "arbre non propre"
msg=$(git -C "$travail/donnees/documents/$nom/libre" log -1 --format=%s)
[ "$msg" = "Première version" ] || echec "message du commit incorrect : $msg"

# 2. création avec principale "principale"
poster 303 /documents -d 'modele=vide' -d 'titre=Doc principal' -d 'suivre=1' -d 'principale=principale' -d 'nom_auteur=Auteur Test' -d 'courriel=auteur@example.com' -D "$travail/entetes2"
grep -qi '^location: /doc?nom=' "$travail/entetes2" || echec "création doc principal échouée"
nom2=$(grep -i '^location:' "$travail/entetes2" | tr -d '\r' | sed 's/.*nom=//')
count2=$(git -C "$travail/donnees/documents/$nom2/libre" rev-list --count principale 2>/dev/null || echo 0)
[ "$count2" = "1" ] || echec "commits sur principale : $count2 (attendu 1)"
# passer sur la principale puis tenter d'enregistrer : 409
poster 303 "/suivi/branche-changer?nom=$nom2" --data-urlencode "branche=principale"
printf 'x\n' >> "$travail/donnees/documents/$nom2/libre/document.sil"
poster 409 "/suivi/enregistrer?nom=$nom2" --data-urlencode "chemin=document.sil" --data-urlencode "message=test" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
contient 'branche principale'

# 3. création sans la case : pas de .git
poster 303 /documents -d 'modele=vide' -d 'titre=Doc nosuivi' -D "$travail/entetes3"
grep -qi '^location: /doc?nom=' "$travail/entetes3" || echec "création doc nosuivi échouée"
nom3=$(grep -i '^location:' "$travail/entetes3" | tr -d '\r' | sed 's/.*nom=//')
[ ! -d "$travail/donnees/documents/$nom3/libre/.git" ] || echec ".git ne doit pas exister"

# (b) /suivi/commencer avec principale invalide : 400, pas de .git laissé
poster 303 /documents -d 'modele=vide' -d 'titre=Doc badcommencer' -D "$travail/entetesbc"
grep -qi '^location: /doc?nom=' "$travail/entetesbc" || echec "création doc badcommencer échouée"
nom_bc=$(grep -i '^location:' "$travail/entetesbc" | tr -d '\r' | sed 's/.*nom=//')
code_bc=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/commencer?nom=$nom_bc" -d 'principale=a..b' -d 'nom_auteur=Auteur Test' -d 'courriel=auteur@example.com')
[ "$code_bc" = "400" ] || echec "commencer principale invalide : code $code_bc (attendu 400)"
[ ! -e "$travail/donnees/documents/$nom_bc/libre/.git" ] || echec ".git ne doit pas être laissé"

# 4. document existant puis /suivi/commencer
poster 303 /documents -d 'modele=vide' -d 'titre=Doc existant' -D "$travail/entetes4"
grep -qi '^location: /doc?nom=' "$travail/entetes4" || echec "création doc existant échouée"
nom4=$(grep -i '^location:' "$travail/entetes4" | tr -d '\r' | sed 's/.*nom=//')
printf 'note\n' > "$travail/donnees/documents/$nom4/libre/notes.txt"
printf 'fauxpdf\n' > "$travail/donnees/documents/$nom4/libre/document.pdf"
poster 303 "/suivi/commencer?nom=$nom4" -d 'nom_auteur=Auteur Test' -d 'courriel=auteur@example.com' -D "$travail/entetes4b"
grep -qi '^location: /suivi/git' "$travail/entetes4b" || echec "commencer échoué"
fichiers=$(git -C "$travail/donnees/documents/$nom4/libre" show --name-only --pretty=format: HEAD 2>/dev/null)
printf '%s\n' "$fichiers" | grep -qx 'document.sil' || echec "document.sil absent du commit"
printf '%s\n' "$fichiers" | grep -qx 'notes.txt' || echec "notes.txt absent du commit"
if printf '%s\n' "$fichiers" | grep -q 'document.pdf'; then echec "document.pdf ne doit pas être dans le commit"; fi

# 5. principale invalide -> 400 et aucun document créé
before=$(find "$travail/donnees/documents" -maxdepth 1 -mindepth 1 -type d | wc -l | tr -d ' ')
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/documents" -d 'modele=vide' -d 'titre=Doc bad' -d 'suivre=1' -d 'principale=a..b' -d 'nom_auteur=Auteur Test' -d 'courriel=auteur@example.com')
[ "$code" = "400" ] || echec "principale invalide : code $code (attendu 400)"
after=$(find "$travail/donnees/documents" -maxdepth 1 -mindepth 1 -type d | wc -l | tr -d ' ')
[ "$before" = "$after" ] || echec "un document a été créé malgré principale invalide"

# (a) principale=scriptorium/x refusée, aucun document créé
before_a=$(find "$travail/donnees/documents" -maxdepth 1 -mindepth 1 -type d | wc -l | tr -d ' ')
code_a=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/documents" -d 'modele=vide' -d 'titre=Doc scriptorium' -d 'suivre=1' -d 'principale=scriptorium/x' -d 'nom_auteur=Auteur Test' -d 'courriel=auteur@example.com')
[ "$code_a" = "400" ] || echec "principale scriptorium : code $code_a (attendu 400)"
after_a=$(find "$travail/donnees/documents" -maxdepth 1 -mindepth 1 -type d | wc -l | tr -d ' ')
[ "$before_a" = "$after_a" ] || echec "un document a été créé malgré principale scriptorium"

# 6. /suivi/commencer sur dépôt existant avec commit : nombre de commits inchangé
before6=$(git -C "$travail/donnees/documents/$nom4/libre" rev-list --count HEAD 2>/dev/null || echo 0)
poster 303 "/suivi/commencer?nom=$nom4" -d ''
after6=$(git -C "$travail/donnees/documents/$nom4/libre" rev-list --count HEAD 2>/dev/null || echo 0)
[ "$before6" = "$after6" ] || echec "commits changés : $before6 -> $after6"

# 7. auteur correct dans git log
auteur_log=$(git -C "$travail/donnees/documents/$nom/libre" log -1 --format='%an <%ae>')
[ "$auteur_log" = "Auteur Test <auteur@example.com>" ] || echec "auteur incorrect : $auteur_log"

echo "suivi-creer : réussi (port $port)"