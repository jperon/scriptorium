#!/usr/bin/env bash
# Fumée de l'interface web : démarrage avec le modèle et les données des
# fixtures neutres, quelques pages en 200, création et gravure d'un document
# libre, contrôle du PDF, arrêt du seul serveur lancé ici.
#
#   web-fumee.sh scriptorium.com
set -euo pipefail
set -E
trap 'echo "web-fumee : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -ne 1 ]; then
  echo "web-fumee : usage : $0 scriptorium.com" >&2
  exit 2
fi
exe=$1
# Rendre le chemin absolu (realpath absent de certains macOS).
case "$exe" in
  /*) ;;
  */*) exe="$(cd "$(dirname "$exe")" && pwd)/$(basename "$exe")" ;;
  *) exe="$(pwd)/$exe" ;;
esac
[ -e "$exe" ] || { echo "web-fumee : exécutable introuvable : $exe" >&2; exit 2; }
racine=$(git rev-parse --show-toplevel 2>/dev/null) || {
  echo "web-fumee : racine du dépôt introuvable (git rev-parse)" >&2
  exit 2
}
modele=$racine/tests/fixtures/modele
donnees_source=$racine/tests/fixtures/donnees
[ -d "$modele" ] || { echo "web-fumee : modèle absent : $modele" >&2; exit 2; }
[ -d "$donnees_source" ] || { echo "web-fumee : données absentes : $donnees_source" >&2; exit 2; }

travail=$(mktemp -d)
serveur=
port=
url=
exe_lance=$exe

finir () {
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

mkdir "$travail/donnees"
cp -r "$donnees_source/." "$travail/donnees"
chmod -R u+w "$travail/donnees"

echec () {
  echo "web-fumee : $*" >&2
  if [ -f "$travail/serveur.log" ]; then tail -n 30 "$travail/serveur.log" >&2; fi
  exit 1
}

diagnostic_gravure () {
  if [ -f "$travail/reponse" ]; then
    echo "--- /etat ---" >&2
    cat "$travail/reponse" >&2
  fi
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    echo "--- $f (30 dernières lignes) ---" >&2
    tail -n 30 "$f" >&2
  done < <(find "$travail/donnees/documents/libre1" -name '*.log' 2>/dev/null)
}

# Sous MSYS/Git Bash, on lance une copie nommée .exe directement.
case "$(uname -s 2>/dev/null)" in
  MINGW*|MSYS*|CYGWIN*)
    exe_lance=$travail/scriptorium.exe
    cp "$exe" "$exe_lance"
    ;;
esac

demarrer () {
  local essai i
  for essai in 1 2 3 4 5; do
    port=$((20000 + (RANDOM % 20000)))
    url=http://127.0.0.1:$port
    set -m
    if [ "$exe_lance" != "$exe" ]; then
      "$exe_lance" web --sans-navigateur --donnees "$travail/donnees" \
        --modele "$modele" --port "$port" > "$travail/serveur.log" 2>&1 &
    else
      case "$(uname -s 2>/dev/null)" in
        MINGW*|MSYS*|CYGWIN*) "$exe" web --sans-navigateur --donnees "$travail/donnees" \
          --modele "$modele" --port "$port" > "$travail/serveur.log" 2>&1 & ;;
        *)
          if [ "$(head -c 2 "$exe" 2>/dev/null)" = "MZ" ]; then
            sh "$exe" web --sans-navigateur --donnees "$travail/donnees" \
              --modele "$modele" --port "$port" > "$travail/serveur.log" 2>&1 &
          else
            "$exe" web --sans-navigateur --donnees "$travail/donnees" \
              --modele "$modele" --port "$port" > "$travail/serveur.log" 2>&1 &
          fi
          ;;
      esac
    fi
    serveur=$!
    set +m
    i=0
    while [ "$i" -lt 100 ]; do
      if grep -q "^scriptorium : $url/" "$travail/serveur.log" 2>/dev/null; then return 0; fi
      if ! kill -0 "$serveur" 2>/dev/null; then break; fi
      sleep 0.1
      i=$((i + 1))
    done
    kill "$serveur" 2>/dev/null || true
    wait "$serveur" 2>/dev/null || true
    serveur=
  done
  echec "serveur non démarré"
}

obtenir () {
  local attendu=$1 chemin=$2 code
  shift 2
  code=$(curl -s --max-time 10 -o "$travail/reponse" -w '%{http_code}' "$@" "$url$chemin")
  [ "$code" = "$attendu" ] || echec "$chemin $* : code $code (attendu $attendu)"
}
poster () {
  local attendu=$1 chemin=$2
  shift 2
  obtenir "$attendu" "$chemin" -H "Origin: $url" "$@"
}
contient () {
  grep -q -- "$1" "$travail/reponse" || echec "« $1 » absent de la réponse"
}
verifier_boutons () {
  local tags tag
  tags=$(grep -o '<button [^>]*>' "$travail/reponse" | grep -v 'class="lien"' || true)
  while IFS= read -r tag; do
    [ -n "$tag" ] || continue
    echo "$tag" | grep -q 'title="' || echec "bouton sans title : $tag"
    echo "$tag" | grep -q 'aria-label="' || echec "bouton sans aria-label : $tag"
  done <<< "$tags"
}

demarrer

obtenir 200 /
contient 'Aucun document'
contient 'href="/aide"'
verifier_boutons

obtenir 200 /aide
contient 'href="/aide?page=premier"'

obtenir 404 /inconnue

poster 303 /documents -d nom=fumee -d profil=neutre
obtenir 200 '/doc?nom=fumee'
contient 'Nouveau document à modèle : fumee'
contient 'id="formulaire-doc"'
verifier_boutons

# Vraie gravure d'un document libre.
printf '%s\n' '\begin[papersize=a5]{document}Bonjour\end{document}' > "$travail/libre.sil"
poster 303 /documents -d nom=libre1 -d type=libre
poster 303 "/doc?nom=libre1" --data-urlencode "source@-" < "$travail/libre.sil"
poster 303 "/graver?nom=libre1" -d ''

i=0
while [ "$i" -lt 60 ]; do
  obtenir 200 "/etat?nom=libre1"
  if grep -q '"etat"[[:space:]]*:[[:space:]]*"fini"' "$travail/reponse"; then
    break
  fi
  if grep -q '"etat"[[:space:]]*:[[:space:]]*"echec"' "$travail/reponse"; then
    cat "$travail/reponse" >&2
    diagnostic_gravure
    echec "gravure échouée"
  fi
  sleep 1
  i=$((i + 1))
done
obtenir 200 "/etat?nom=libre1"
grep -q '"etat"[[:space:]]*:[[:space:]]*"fini"' "$travail/reponse" || { diagnostic_gravure; echec "gravure non terminée"; }

curl -s --max-time 10 -o "$travail/pdf" "$url/pdf?nom=libre1"
head -c 4 "$travail/pdf" | grep -q '^%PDF' || echec "PDF invalide"

# Arrêt d'une gravure : document libre qui dure, arrêt, puis verrous rendus.
cat > "$travail/lent.sil" <<'SIL'
\begin[papersize=a5]{document}
\begin{script}
local fin = os.time() + 60
while os.time() < fin do end
\end{script}
Lent
\end{document}
SIL
poster 303 /documents -d nom=lent -d type=libre
poster 303 "/doc?nom=lent" --data-urlencode "source@-" < "$travail/lent.sil"
debut=$(date +%s)
poster 303 "/graver?nom=lent" -d ''
duree=$(($(date +%s) - debut))
[ "$duree" -lt 10 ] || echec "/graver (lent) a pris ${duree}s (attendu < 10 s)"

i=0
while [ "$i" -lt 30 ]; do
  obtenir 200 "/etat?nom=lent"
  if grep -q '"etat"[[:space:]]*:[[:space:]]*"en-cours"' "$travail/reponse"; then
    break
  fi
  if grep -q '"etat"[[:space:]]*:[[:space:]]*"echec"' "$travail/reponse"; then
    cat "$travail/reponse" >&2
    echec "gravure lente en échec au lieu d'être en cours"
  fi
  sleep 1
  i=$((i + 1))
done
obtenir 200 "/etat?nom=lent"
grep -q '"etat"[[:space:]]*:[[:space:]]*"en-cours"' "$travail/reponse" || echec "gravure lente pas en cours"

debut=$(date +%s)
poster 303 "/arreter?nom=lent" -d ''
i=0
while [ "$i" -lt 20 ]; do
  obtenir 200 "/etat?nom=lent"
  if grep -q '"etat"[[:space:]]*:[[:space:]]*"arrete"' "$travail/reponse"; then
    break
  fi
  sleep 1
  i=$((i + 1))
done
duree=$(($(date +%s) - debut))
obtenir 200 "/etat?nom=lent"
grep -q '"etat"[[:space:]]*:[[:space:]]*"arrete"' "$travail/reponse" || echec "gravure lente non arrêtée (état : $(cat "$travail/reponse"))"
# Au-delà de 10 s, c'est le SIGKILL de secours qui a agi, pas l'arrêt normal.
[ "$duree" -lt 10 ] || echec "arrêt a pris ${duree}s (attendu < 10 s)"

# Les verrous sont rendus : une nouvelle gravure réussit.
poster 303 "/graver?nom=libre1" -d ''
i=0
while [ "$i" -lt 60 ]; do
  obtenir 200 "/etat?nom=libre1"
  if grep -q '"etat"[[:space:]]*:[[:space:]]*"fini"' "$travail/reponse"; then
    break
  fi
  if grep -q '"etat"[[:space:]]*:[[:space:]]*"echec"' "$travail/reponse"; then
    cat "$travail/reponse" >&2
    diagnostic_gravure
    echec "gravure après arrêt échouée (verrous non rendus ?)"
  fi
  sleep 1
  i=$((i + 1))
done
obtenir 200 "/etat?nom=libre1"
grep -q '"etat"[[:space:]]*:[[:space:]]*"fini"' "$travail/reponse" || { diagnostic_gravure; echec "gravure après arrêt non terminée"; }

echo "web-fumee : réussi (port $port)"