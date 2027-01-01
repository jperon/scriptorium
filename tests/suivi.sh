#!/usr/bin/env bash
# Fumée du suivi git (étape 1) : récupération d'un dépôt distant, gravure,
# confirmation, suivi d'un document existant, erreurs.
#
#   suivi.sh scriptorium.com [DOSSIER_GIT]
set -euo pipefail
set -E
trap 'echo "suivi : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
  echo "suivi : usage : $0 scriptorium.com [DOSSIER_GIT]" >&2
  exit 2
fi
exe=$(realpath "$1")
racine=$(git rev-parse --show-toplevel 2>/dev/null) || {
  echo "suivi : racine du dépôt introuvable" >&2
  exit 2
}
git_source=${2:-${SCRIPTORIUM_GIT:-}}
if [ -n "$git_source" ]; then
  git_source=$(realpath "$git_source")
  export SCRIPTORIUM_GIT=$git_source
fi
git_http_backend=${GIT_HTTP_BACKEND:-}
if [ -z "$git_http_backend" ]; then
  for c in /usr/lib/git-core/git-http-backend /usr/libexec/git-core/git-http-backend; do
    [ -x "$c" ] && git_http_backend=$c && break
  done
fi
if [ -z "$git_http_backend" ]; then
  git_http_backend=$(find /nix/store -maxdepth 4 -name git-http-backend -type f 2>/dev/null | head -1 || true)
fi
[ -n "$git_http_backend" ] || { echo "suivi : git-http-backend introuvable" >&2; exit 2; }

travail=$(mktemp -d)
serveur=
serveur_git=
port=
port_git=
url=
finir () {
  if [ -n "$serveur" ]; then
    kill "$serveur" 2>/dev/null || true
    wait "$serveur" 2>/dev/null || true
    serveur=
  fi
  if [ -n "$serveur_git" ]; then
    kill "$serveur_git" 2>/dev/null || true
    wait "$serveur_git" 2>/dev/null || true
    serveur_git=
  fi
  rm -rf "$travail"
}
trap finir EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echec () {
  echo "suivi : $*" >&2
  if [ -f "$travail/serveur.log" ]; then tail -n 40 "$travail/serveur.log" >&2; fi
  exit 1
}

# Dépôt source puis dépôt nu servi.
mkdir -p "$travail/src"
cat > "$travail/src/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
\center{\font[size=16pt,weight=700]{Document partagé}}
\medskip

Texte partagé.
\end{document}
SIL
mkdir -p "$travail/src/chants"
cat > "$travail/src/chants/alleluia.gabc" <<'GABC'
name:Alleluia;
%%
(c4) Al(g)le(gh)lú(hg)ia.(g) (::)
GABC
cat > "$travail/src/README.txt" <<'TXT'
Document de test.
TXT
git -C "$travail/src" init -q -b main
git -C "$travail/src" config user.name Test
git -C "$travail/src" config user.email test@example.com
git -C "$travail/src" add livre.sil chants/alleluia.gabc README.txt
git -C "$travail/src" commit -q -m initial

mkdir -p "$travail/serveur-git"
git clone -q --bare "$travail/src" "$travail/serveur-git/depot.git"

# Dépôt vide.
git init -q --bare "$travail/serveur-git/vide.git"

# Serveur git HTTP avec auth (jeton propre à l'essai).
export GIT_HTTP_UTILISATEUR=moi
export GIT_HTTP_JETON=JETON_SECRET_TEST_9f3a
python3 "$racine/tests/git-http.py" "$git_http_backend" "$travail/serveur-git" "$travail/port-git" >"$travail/git-http.log" 2>&1 &
serveur_git=$!
for i in $(seq 100); do
  [ -s "$travail/port-git" ] && break
  kill -0 "$serveur_git" 2>/dev/null || echec "serveur git non démarré"
  sleep 0.1
done
port_git=$(cat "$travail/port-git")
url_git="http://127.0.0.1:$port_git/depot.git"
url_vide="http://127.0.0.1:$port_git/vide.git"

mkdir "$travail/donnees"

demarrer () {
  local essai i
  for essai in 1 2 3 4 5; do
    port=$((20000 + RANDOM % 20000))
    url=http://127.0.0.1:$port
    set -m
    sh "$exe" web --sans-navigateur --donnees "$travail/donnees" --port "$port" > "$travail/serveur.log" 2>&1 &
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
  echec "serveur web non démarré"
}

obtenir () {
  local attendu=$1 chemin=$2 code
  shift 2
  code=$(curl -s --max-time 20 -o "$travail/reponse" -w '%{http_code}' "$@" "$url$chemin")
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
absent () {
  grep -q -- "$1" "$travail/reponse" && echec "« $1 » présent alors qu’il ne devrait pas" || true
}

demarrer

# Accueil : section récupération visible.
obtenir 200 /
contient 'Récupérer un document partagé (dépôt git)'

# Mauvaise adresse.
poster 400 /suivi/recuperer --data-urlencode "adresse=ftp://mauvais" --data "titre=" --data "nom_auteur=Auteur" --data "courriel=auteur@example.com"
contient 'adresse'

# Récupération avec confirmation demandée.
poster 303 /suivi/recuperer --data-urlencode "adresse=$url_git" --data "titre=Partage" --data "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "nom_auteur=Auteur" --data "courriel=auteur@example.com" --data "confirmer=1" -D "$travail/entetes"
grep -qi '^location: /doc?nom=' "$travail/entetes" || echec "redirection après récupération absente"
nom=$(grep -i '^location:' "$travail/entetes" | tr -d '\r' | sed 's/.*nom=//')
[ -n "$nom" ] || echec "nom du document absent"

# Page du document : source affichée.
obtenir 200 "/doc?nom=$nom"
contient 'livre.sil'
contient 'Suivi'
contient "J’ai confiance : graver"

# Gravure refusée tant que non confirmé (document entier et partie).
poster 403 "/graver?nom=$nom" -d ''
contient 'confirm'
poster 403 "/graver?nom=$nom" -d 'partie=chants/alleluia.gabc'
contient 'confirm'

# Confirmation puis gravure.
poster 303 "/suivi/confirmer?nom=$nom" -d ''
obtenir 200 "/doc?nom=$nom"
absent "J’ai confiance : graver"

poster 204 "/graver?nom=$nom" -d '' -H 'X-Scriptorium: 1'
# attendre la fin
for i in $(seq 120); do
  obtenir 200 "/etat?nom=$nom"
  if grep -q '"etat":"fini"' "$travail/reponse"; then break; fi
  if grep -q '"etat":"echec"' "$travail/reponse"; then
    cat "$travail/reponse" >&2
    echec "gravure en échec"
  fi
  sleep 0.5
done
grep -q '"etat":"fini"' "$travail/reponse" || echec "gravure non terminée"

# PDF valide.
obtenir 200 "/pdf?nom=$nom&apercu=1"
python3 -c "b=open('$travail/reponse','rb').read(); assert b.startswith(b'%PDF'), b[:8]"

# Aucun fichier modifié après gravure.
obtenir 200 "/suivi/git?nom=$nom"
contient 'Aucun fichier modifié'

# La source est bien livre.sil (pas document.sil par défaut).
contient 'livre.sil'

# Duplication d'un document suivi : la copie n'a pas de .git et n'est pas suivie.
poster 303 "/dupliquer?nom=$nom" -d ''
copie=$(ls "$travail/donnees/documents" | grep '^partage' | grep -v "^${nom}$" | head -1)
[ -n "$copie" ] || echec "copie du document suivi introuvable"
[ ! -e "$travail/donnees/documents/$copie/libre/.git" ] || echec "la copie d'un suivi ne doit pas contenir .git"
obtenir 200 "/suivi/git?nom=$copie"
contient 'pas encore suivi'

# Suivre un document libre ordinaire.
poster 303 /documents -d 'modele=vide' -d 'titre=Libre suivi' -D "$travail/entetes2"
grep -qi '^location: /doc?nom=' "$travail/entetes2" || echec "création libre échouée"
nom2=$(grep -i '^location:' "$travail/entetes2" | tr -d '\r' | sed 's/.*nom=//')
obtenir 200 "/suivi/git?nom=$nom2"
contient 'pas encore suivi'
poster 303 "/suivi/commencer?nom=$nom2" -d ''
obtenir 200 "/suivi/git?nom=$nom2"
contient 'Fichier principal'
# le dossier est un dépôt
[ -d "$travail/donnees/documents/$nom2/libre/.git" ] || echec "pas de .git après commencer le suivi"

# Mauvais jeton.
poster 400 /suivi/recuperer --data-urlencode "adresse=$url_git" --data "titre=Refus" --data "jeton=mauvais" --data "utilisateur=moi" --data "nom_auteur=Auteur" --data "courriel=auteur@example.com"
contient 'acc'

# Dépôt vide.
poster 303 /suivi/recuperer --data-urlencode "adresse=$url_vide" --data "titre=Vide" --data "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "nom_auteur=Auteur" --data "courriel=auteur@example.com" -D "$travail/entetes3"
grep -qi '^location: /doc?nom=' "$travail/entetes3" || echec "récupération dépôt vide échouée"
nom3=$(grep -i '^location:' "$travail/entetes3" | tr -d '\r' | sed 's/.*nom=//')
obtenir 200 "/doc?nom=$nom3"
contient 'document.sil'

# Routes /suivi/* refusées si Host ou Origin étrangers.
obtenir 403 "/suivi/git?nom=$nom" -H "Host: exemple.invalid:$port"
poster 403 "/suivi/confirmer?nom=$nom" -H 'Origin: http://exemple.invalid' -d ''
poster 403 "/suivi/commencer?nom=$nom2" -H 'Origin: http://exemple.invalid' -d ''
poster 403 /suivi/recuperer -H 'Origin: http://exemple.invalid' --data-urlencode "adresse=$url_git" --data "titre=X" --data "nom_auteur=A" --data "courriel=a@example.com"

# Le jeton ne doit jamais apparaître (ni sa forme Base64) dans les données,
# .outils, .git ou le journal du serveur, y compris après une récupération réussie.
jeton_b64=$(printf '%s' "moi:JETON_SECRET_TEST_9f3a" | base64 | tr -d '\n')
for secret in "JETON_SECRET_TEST_9f3a" "$jeton_b64"; do
  if grep -R -l -F -- "$secret" "$travail/donnees" "$travail/serveur.log" 2>/dev/null | grep -q .; then
    grep -R -n -F -- "$secret" "$travail/donnees" "$travail/serveur.log" 2>/dev/null >&2 || true
    echec "le jeton a fuité (valeur ou base64) : $secret"
  fi
done

echo "suivi : réussi (port $port)"
