#!/usr/bin/env bash
# Branches manuelles (étape 4).
#   suivi-branches.sh scriptorium.com [DOSSIER_GIT]
set -euo pipefail
set -E
trap 'echo "suivi-branches : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
  echo "suivi-branches : usage : $0 scriptorium.com [DOSSIER_GIT]" >&2
  exit 2
fi
exe=$1
case "$exe" in
  /*) ;;
  */*) exe="$(cd "$(dirname "$exe")" && pwd)/$(basename "$exe")" ;;
  *) exe="$(pwd)/$exe" ;;
esac
[ -e "$exe" ] || { echo "suivi-branches : exécutable introuvable : $exe" >&2; exit 2; }
racine=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "suivi-branches : racine introuvable" >&2; exit 2; }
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
command -v "$python" >/dev/null 2>&1 || { echo "suivi-branches : python absent" >&2; exit 2; }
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
  if [ "${#args[@]}" -gt 0 ]; then command curl "${args[@]}"; else command curl; fi
}
travail=$(mktemp -d)
serveur=; port=; url=; exe_lance=$exe
finir() {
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
echec() { echo "suivi-branches : $*" >&2; if [ -f "$travail/reponse" ]; then echo "--- réponse ---" >&2; head -c 800 "$travail/reponse" >&2 || true; echo >&2; fi; if [ -f "$travail/serveur.log" ]; then echo "--- serveur ---" >&2; tail -n 40 "$travail/serveur.log" >&2 || true; fi; exit 1; }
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
obtenir() { local attendu=$1 chemin=$2 code; shift 2; code=$(curl -s --max-time 20 -o "$travail/reponse" -w '%{http_code}' "$@" "$url$chemin"); [ "$code" = "$attendu" ] || echec "$chemin : code $code (attendu $attendu)"; }
poster() { local attendu=$1 chemin=$2; shift 2; obtenir "$attendu" "$chemin" -H "Origin: $url" "$@"; }
contient() { grep -q -- "$1" "$travail/reponse" || echec "« $1 » absent"; }
absent() { grep -q -- "$1" "$travail/reponse" && echec "« $1 » présent" || true; }

demarrer
# créer un document libre et commencer le suivi
poster 303 /documents -d 'modele=vide' -d 'titre=Doc branches' -D "$travail/entetes"
grep -qi '^location: /doc?nom=' "$travail/entetes" || echec "création doc échouée"
nom=$(grep -i '^location:' "$travail/entetes" | tr -d '\r' | sed 's/.*nom=//')
poster 303 "/suivi/commencer?nom=$nom" -d ''
obtenir 200 "/suivi/git?nom=$nom"
contient 'Branches'
contient 'variante du document'

# première version sur main (pour avoir un historique)
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=document.sil" --data-urlencode "message=version initiale" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"

# création depuis la principale avec une modification en cours
cat > "$travail/donnees/documents/$nom/libre/document.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
Texte modifié avant création.
\end{document}
SIL
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=Modif"
obtenir 200 "/suivi/git?nom=$nom"
contient 'branche courante'
grep -q 'Texte modifié avant création' "$travail/donnees/documents/$nom/libre/document.sil" || echec "la modification n'est pas emportée"
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=document.sil" --data-urlencode "message=version creee avec modif" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
obtenir 200 "/suivi/git?nom=$nom"
contient 'version creee avec modif'
# revenir sur main
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main" || poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=master"
git -C "$travail/donnees/documents/$nom/libre" checkout -- document.sil 2>/dev/null || true

# créer une branche
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=Essai accentué"
obtenir 200 "/suivi/git?nom=$nom"
contient 'essai-accentue'
contient 'branche courante'

# enregistrer sur la branche (autorisé)
cat > "$travail/donnees/documents/$nom/libre/document.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
Texte sur la branche.
\end{document}
SIL
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=document.sil" --data-urlencode "message=sur branche" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
obtenir 200 "/suivi/git?nom=$nom"
contient 'sur branche'

# passer sur main
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main" || poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=master"
obtenir 200 "/suivi/git?nom=$nom"
# le texte doit être celui de main (pas "Texte sur la branche")
grep -q 'Texte sur la branche' "$travail/donnees/documents/$nom/libre/document.sil" && echec "le texte de la branche est resté après changement vers main"

# enregistrer sur la branche principale refusé
cat > "$travail/donnees/documents/$nom/libre/document.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
Tentative sur main.
\end{document}
SIL
code=$(curl -s --max-time 20 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=document.sil" --data-urlencode "message=non" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com")
[ "$code" = "409" ] || [ "$code" = "400" ] || echec "enregistrement sur main : code $code attendu 409/400"
contient 'branche principale'

# revenir proprement (abandonner la modif)
poster 200 "/suivi/abandonner-confirmer?nom=$nom" --data-urlencode "chemin=document.sil"
poster 303 "/suivi/abandonner?nom=$nom" --data-urlencode "chemin=document.sil"

# repasser sur la branche essai
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=essai-accentue"
grep -q 'Texte sur la branche' "$travail/donnees/documents/$nom/libre/document.sil" || echec "le texte de la branche n'est pas revenu"

# refus changement avec modifs non enregistrées
echo "sale" >> "$travail/donnees/documents/$nom/libre/document.sil"
code=$(curl -s --max-time 20 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main")
[ "$code" = "409" ] || echec "changement avec modifs : code $code attendu 409"
contient 'enregistr'
# nettoyer
git -C "$travail/donnees/documents/$nom/libre" checkout -- document.sil

# comparer
obtenir 200 "/suivi/comparer?nom=$nom&de=main&a=essai-accentue"
contient 'Comparaison'
contient 'Texte sur la branche'

# inverser
obtenir 200 "/suivi/comparer?nom=$nom&de=essai-accentue&a=main"
contient 'Comparaison'

# supprimer branche courante refusé
code=$(curl -s --max-time 20 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/branche-supprimer?nom=$nom" --data-urlencode "branche=essai-accentue")
[ "$code" = "400" ] || [ "$code" = "409" ] || echec "suppression branche courante : code $code attendu 400/409"

# revenir sur main puis supprimer
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"

# suppression sans tete : réaffiche la confirmation (409)
poster 409 "/suivi/branche-supprimer?nom=$nom" --data-urlencode "branche=essai-accentue"
contient 'Supprimer la branche'

# confirmation : compte et tete
poster 200 "/suivi/branche-supprimer-confirmer?nom=$nom" --data-urlencode "branche=essai-accentue"
contient 'version'
tete_sup=$("$python" -c "import re,sys; h=open(sys.argv[1]).read(); m=re.search(r'name=\"tete\" value=\"([^\"]+)\"',h); print(m.group(1) if m else '')" "$travail/reponse")
[ -n "$tete_sup" ] || echec "tete absente"

# tete perimee : réaffiche la confirmation (409)
poster 409 "/suivi/branche-supprimer?nom=$nom" --data-urlencode "branche=essai-accentue" --data-urlencode "tete=0000000000000000000000000000000000000000"

# bonne tete : suppression
poster 303 "/suivi/branche-supprimer?nom=$nom" --data-urlencode "branche=essai-accentue" --data-urlencode "tete=$tete_sup"
obtenir 200 "/suivi/git?nom=$nom"
absent 'essai-accentue'

# suppression branche principale refusée
code=$(curl -s --max-time 20 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/branche-supprimer-confirmer?nom=$nom" --data-urlencode "branche=main")
[ "$code" = "400" ] || [ "$code" = "409" ] || echec "suppression main : code $code attendu 400/409"

# collision de nom : « Essai 2 » alors que « essai » existe
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=essai"
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=Essai 2"
obtenir 200 "/suivi/git?nom=$nom"
contient 'essai-2'

# nom pris
code=$(curl -s --max-time 20 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/branche-creer?nom=$nom" --data-urlencode "branche=essai")
[ "$code" = "409" ] || [ "$code" = "400" ] || echec "nom pris : code $code attendu 409/400"

echo "suivi-branches : réussi (port $port)"
