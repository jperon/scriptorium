#!/usr/bin/env bash
# Fumée de l'interface web : démarrage avec le modèle et les données des
# fixtures neutres, quelques pages en 200, arrêt du seul serveur lancé ici.
# Le test complet reste tests/web.sh, qui demande un modèle de document entier.
#
#   web-fumee.sh scriptorium.com
set -euo pipefail
set -E
trap 'echo "web-fumee : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -ne 1 ]; then
  echo "web-fumee : usage : $0 scriptorium.com" >&2
  exit 2
fi
exe=$(realpath "$1")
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
finir () {
  # Seul le PID démarré par ce test est arrêté, jamais un autre processus.
  if [ -n "$serveur" ]; then
    kill "$serveur" 2>/dev/null || true
    wait "$serveur" 2>/dev/null || true
    serveur=
  fi
  rm -rf "$travail"
}
trap finir EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Les données sont copiées : le serveur y écrit documents/ et les fixtures du
# dépôt ne changent jamais.
mkdir "$travail/donnees"
cp -r --no-preserve=mode "$donnees_source/." "$travail/donnees"

echec () {
  echo "web-fumee : $*" >&2
  if [ -f "$travail/serveur.log" ]; then tail -n 20 "$travail/serveur.log" >&2; fi
  exit 1
}

# Démarre le serveur sur un port local libre ; un port occupé fait essayer le
# suivant.
demarrer () {
  local essai i
  for essai in 1 2 3 4 5; do
    port=$((20000 + RANDOM % 20000))
    url=http://127.0.0.1:$port
    # Dans son propre groupe : à l'arrêt, redbean signale tout son groupe, et
    # le test ne doit pas recevoir ce signal.
    set -m
    sh "$exe" web --sans-navigateur --donnees "$travail/donnees" \
      --modele "$modele" --port "$port" > "$travail/serveur.log" 2>&1 &
    serveur=$!
    set +m
    for i in $(seq 100); do
      if grep -q "^scriptorium : $url/" "$travail/serveur.log"; then return 0; fi
      kill -0 "$serveur" 2>/dev/null || break
      sleep 0.1
    done
    kill "$serveur" 2>/dev/null || true
    wait "$serveur" 2>/dev/null || true
    serveur=
  done
  echec "serveur non démarré"
}

# obtenir CODE CHEMIN [CURL...] : réponse dans $travail/reponse.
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
# Tout bouton (hors boutons-liens) porte une icône, un title et un aria-label.
verifier_boutons () {
  local tags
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

# Page de document : préparation d'un document à modèle, sans gravure.
poster 303 /documents -d nom=fumee -d profil=neutre
obtenir 200 '/doc?nom=fumee'
contient 'Nouveau document à modèle : fumee'
contient 'id="formulaire-doc"'
verifier_boutons

echo "web-fumee : réussi (port $port)"
