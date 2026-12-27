#!/usr/bin/env bash
# Un execve impossible doit être visible par l'API, pas seulement dans le journal.
#   web-execve.sh scriptorium.com
set -euo pipefail
set -E
trap 'echo "web-execve : ligne $LINENO : $BASH_COMMAND" >&2' ERR

exe=$(realpath "$1")
travail=$(mktemp -d)
serveur=
finir () {
  if [ -n "$serveur" ]; then
    kill "$serveur" 2>/dev/null || true
    wait "$serveur" 2>/dev/null || true
  fi
  rm -rf "$travail"
}
trap finir EXIT

copie=$travail/scriptorium.com
cp "$exe" "$copie"
chmod +x "$copie"
mkdir "$travail/donnees"

demarrer () {
  for _ in 1 2 3 4 5; do
    port=$((20000 + RANDOM % 20000))
    url=http://127.0.0.1:$port
    set -m
    sh "$copie" web --sans-navigateur --donnees "$travail/donnees" --port "$port" \
      > "$travail/serveur.log" 2>&1 &
    serveur=$!
    set +m
    for _ in $(seq 100); do
      grep -q "^scriptorium : $url/" "$travail/serveur.log" && return
      kill -0 "$serveur" 2>/dev/null || break
      sleep 0.1
    done
    kill "$serveur" 2>/dev/null || true
    wait "$serveur" 2>/dev/null || true
    serveur=
  done
  echo "web-execve : serveur non démarré" >&2
  exit 1
}

demarrer
code=$(curl -s --max-time 5 -o "$travail/creation" -w '%{http_code}' \
  -H "Origin: $url" -d nom=execve-test -d type=libre "$url/documents")
[ "$code" = 303 ] || { cat "$travail/creation"; exit 1; }

# Le serveur est déjà chargé : seul son prochain execve échoue (EACCES).
chmod -x "$copie"
code=$(curl -s --max-time 5 -o "$travail/reponse" -w '%{http_code}' \
  -H "Origin: $url" -d '' "$url/graver?nom=execve-test")
[ "$code" = 500 ] || { cat "$travail/reponse"; exit 1; }
grep -q 'La gravure n’a pas pu démarrer' "$travail/reponse" || {
  cat "$travail/reponse"; exit 1;
}
! grep -q 'Gravure terminée' "$travail/reponse" || exit 1
grep -q 'execve' "$travail/donnees/documents/execve-test/gravure.log" || {
  cat "$travail/donnees/documents/execve-test/gravure.log"; exit 1;
}

echo "web-execve : réussi"
