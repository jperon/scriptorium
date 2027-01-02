#!/usr/bin/env bash
# Fumée du suivi git : récupération d'un dépôt distant, gravure,
# confirmation, suivi d'un document existant, versions, erreurs.
#
#   suivi.sh scriptorium.com [DOSSIER_GIT]
set -euo pipefail
set -E
trap 'echo "suivi : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
  echo "suivi : usage : $0 scriptorium.com [DOSSIER_GIT]" >&2
  exit 2
fi
exe=$1
# Chemin absolu sans realpath (absent de certains macOS).
case "$exe" in
  /*) ;;
  */*) exe="$(cd "$(dirname "$exe")" && pwd)/$(basename "$exe")" ;;
  *) exe="$(pwd)/$exe" ;;
esac
[ -e "$exe" ] || { echo "suivi : exécutable introuvable : $exe" >&2; exit 2; }
racine=$(git rev-parse --show-toplevel 2>/dev/null) || {
  echo "suivi : racine du dépôt introuvable" >&2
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
  echo "suivi : python3/python absent" >&2
  exit 2
fi
export PYTHONUTF8=1

# Les chemins donnés au Python natif passent par cygpath -w sous Windows.
chemin_python() {
  if [ "$windows" = 1 ]; then
    cygpath -w "$1"
  else
    printf '%s\n' "$1"
  fi
}
# Chemin lisible par un curl natif sous Windows.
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
    printf '%s : requête lente : %s s, curl %s, %s\n' "suivi" "$duree" "$code" "$adresse" >&2
  fi
  if [ "$code" -eq 28 ] && [ -n "${travail:-}" ] && [ -f "$travail/serveur.log" ]; then
    tail -n 30 "$travail/serveur.log" >&2 || true
  fi
  return "$code"
}

git_http_backend=${GIT_HTTP_BACKEND:-}
if [ -z "$git_http_backend" ] && command -v git >/dev/null 2>&1; then
  exec_path=$(git --exec-path 2>/dev/null || true)
  if [ -n "$exec_path" ]; then
    for c in "$exec_path/git-http-backend" "$exec_path/git-http-backend.exe"; do
      [ -x "$c" ] || [ -f "$c" ] && { git_http_backend=$c; break; }
    done
  fi
fi
if [ -z "$git_http_backend" ]; then
  for c in /usr/lib/git-core/git-http-backend /usr/libexec/git-core/git-http-backend; do
    [ -x "$c" ] && { git_http_backend=$c; break; }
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
  if [ -f "$travail/reponse" ]; then
    echo "--- réponse ---" >&2
    awk '
      BEGIN { bloc = 0 }
      {
        l = tolower($0)
        if (l ~ /<script/) { bloc = 1 }
        if (l ~ /<style/) { bloc = 1 }
        if (bloc == 1) {
          if (l ~ /<\/script>/) { bloc = 0 }
          if (l ~ /<\/style>/) { bloc = 0 }
          next
        }
        print
      }
    ' "$travail/reponse" 2>/dev/null |
      sed 's/<[^>]*>//g' |
      tr -s ' \t\r\n' ' ' |
      cut -c 1-600 >&2 || true
    echo >&2
  fi
  if [ -f "$travail/serveur.log" ]; then
    echo "--- serveur ---" >&2
    tail -n 40 "$travail/serveur.log" >&2 || true
  fi
  if [ -f "$travail/git-http.log" ]; then
    echo "--- serveur git ---" >&2
    tail -n 40 "$travail/git-http.log" >&2 || true
  fi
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
$python "$(chemin_python "$racine/tests/git-http.py")" "$(chemin_python "$git_http_backend")" "$(chemin_python "$travail/serveur-git")" "$(chemin_python "$travail/port-git")" >"$travail/git-http.log" 2>&1 &
serveur_git=$!
for i in $(seq 100); do
  [ -s "$travail/port-git" ] && break
  kill -0 "$serveur_git" 2>/dev/null || echec "serveur git non démarré"
  sleep 0.1
done
port_git=$(cat "$travail/port-git" | tr -d '\r\n')
url_git="http://127.0.0.1:$port_git/depot.git"
url_vide="http://127.0.0.1:$port_git/vide.git"

mkdir "$travail/donnees"

# Sous MSYS/Git Bash, on lance une copie nommée .exe directement.
case "$(uname -s 2>/dev/null)" in
  MINGW*|MSYS*|CYGWIN*)
    exe_lance=$travail/scriptorium.exe
    cp "$exe" "$exe_lance"
    ;;
esac

demarrer () {
  local _essai i
  for _essai in 1 2 3 4 5; do
    port=$((20000 + (RANDOM % 20000)))
    url=http://127.0.0.1:$port
    set -m
    if [ "$exe_lance" = "$exe" ] && [ "$(head -c 2 "$exe" 2>/dev/null)" = "MZ" ]; then
      sh "$exe" web --sans-navigateur --donnees "$travail/donnees" --port "$port" > "$travail/serveur.log" 2>&1 &
    else
      "$exe_lance" web --sans-navigateur --donnees "$travail/donnees" --port "$port" > "$travail/serveur.log" 2>&1 &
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
  echec "serveur web non démarré"
}

obtenir () {
  local attendu=$1 chemin=$2 code
  shift 2
  code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' "$@" "$url$chemin")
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
"$python" -c "import sys; b=open(sys.argv[1],'rb').read(); assert b.startswith(b'%PDF'), b[:8]" "$(chemin_python "$travail/reponse")"

# Aucun fichier modifié après gravure.
obtenir 200 "/suivi/git?nom=$nom"
contient 'Aucun fichier modifié'

# La source est bien livre.sil (pas document.sil par défaut).
contient 'livre.sil'

# Duplication d'un document suivi : la copie n'a pas de .git et n'est pas suivie.
poster 303 "/dupliquer?nom=$nom" -d ''
copie=
for _d in "$travail/donnees/documents"/partage*; do
  [ -d "$_d" ] || continue
  _base=$(basename "$_d")
  [ "$_base" = "$nom" ] && continue
  copie=$_base
  break
done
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

# --- Étape 2 : modifications, versions, différences, annulation, retour ---

# Modifier le fichier principal (contenu avec <script> pour vérifier l'échappement).
cat > "$travail/donnees/documents/$nom/libre/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
\center{\font[size=16pt,weight=700]{Document partagé}}
\medskip

Texte partagé modifié. <script>alert("x")</script>
\end{document}
SIL

# Différences en cours : le contenu ajouté apparaît et le script est échappé.
obtenir 200 "/suivi/differences?nom=$nom"
contient 'Modifications en cours'
contient 'Texte partagé modifié'
contient '&lt;script&gt;'
absent '<script>alert("x")</script>'

# Enregistrer une version.
poster 303 "/suivi/enregistrer?nom=$nom" \
  --data-urlencode "chemin=livre.sil" \
  --data-urlencode "message=Ajout du texte" \
  --data-urlencode "detail=" \
  --data-urlencode "nom_auteur=Auteur Test" \
  --data-urlencode "courriel=auteur@example.com"

# Historique : la version apparaît, marquée pas encore envoyée.
obtenir 200 "/suivi/git?nom=$nom"
contient 'Ajout du texte'
contient 'pas encore envoyée'
contient 'Aucun fichier modifié'

# Récupérer l'identifiant de la version nouvellement créée.
id1=$(git -C "$travail/donnees/documents/$nom/libre" rev-parse HEAD)

# Page de la version.
obtenir 200 "/suivi/version?nom=$nom&id=$id1"
contient 'Ajout du texte'
contient 'Auteur Test'
contient 'Différences de cette version'
contient '&lt;script&gt;'

# Deux requêtes sur la même connexion (keep-alive) : la deuxième doit aussi marcher.
command curl -s --max-time 90 \
  -o "$travail/keep1" -w '%{http_code}\n' "$url/suivi/git?nom=$nom" \
  -o "$travail/keep2" -w '%{http_code}\n' "$url/suivi/version?nom=$nom&id=$id1" > "$travail/keepcodes"
codes_keep=$(tr -d '\r' < "$travail/keepcodes")
echo "$codes_keep" | grep -q '200' || echec "keep-alive : première réponse pas 200 ($codes_keep)"
[ "$(echo "$codes_keep" | grep -c '200')" -ge 2 ] || echec "keep-alive : deuxième réponse pas 200 ($codes_keep)"
grep -q 'Historique des versions' "$travail/keep1" || echec "keep-alive : première page invalide"
grep -q 'Différences de cette version' "$travail/keep2" || echec "keep-alive : deuxième page invalide (régression h écrasé ?)" 

# Modifier deux fichiers, n'en enregistrer qu'un.
cat > "$travail/donnees/documents/$nom/libre/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
\center{\font[size=16pt,weight=700]{Document partagé}}
\medskip

Texte partagé modifié. <script>alert("x")</script>

Ligne en plus.
\end{document}
SIL
cat > "$travail/donnees/documents/$nom/libre/README.txt" <<'TXT'
Document de test modifié.
TXT

poster 303 "/suivi/enregistrer?nom=$nom" \
  --data-urlencode "chemin=livre.sil" \
  --data-urlencode "message=Encore une ligne" \
  --data-urlencode "nom_auteur=Auteur Test" \
  --data-urlencode "courriel=auteur@example.com"
# README.txt doit rester modifié.
obtenir 200 "/suivi/git?nom=$nom"
contient 'README.txt'
contient 'Encore une ligne'

# Message vide refusé.
poster 400 "/suivi/enregistrer?nom=$nom" \
  --data-urlencode "chemin=README.txt" \
  --data-urlencode "message=   " \
  --data-urlencode "nom_auteur=Auteur Test" \
  --data-urlencode "courriel=auteur@example.com"
contient 'message'

# Nom/courriel manquant refusé.
poster 400 "/suivi/enregistrer?nom=$nom" \
  --data-urlencode "chemin=README.txt" \
  --data-urlencode "message=Test" \
  --data-urlencode "nom_auteur=" \
  --data-urlencode "courriel="

# Commiter README.txt séparément (le fichier décoché était resté modifié ci-dessus).
poster 303 "/suivi/enregistrer?nom=$nom" \
  --data-urlencode "chemin=README.txt" \
  --data-urlencode "message=Note README" \
  --data-urlencode "nom_auteur=Auteur Test" \
  --data-urlencode "courriel=auteur@example.com"
id_readme=$(git -C "$travail/donnees/documents/$nom/libre" rev-parse HEAD)
obtenir 200 "/suivi/git?nom=$nom"
contient 'Aucun fichier modifié'

# Abandon : modifier README puis abandonner.
cat > "$travail/donnees/documents/$nom/libre/README.txt" <<'TXT'
Brouillon à abandonner.
TXT
poster 200 "/suivi/abandonner-confirmer?nom=$nom" --data-urlencode "chemin=README.txt"
contient 'Abandonner'
poster 303 "/suivi/abandonner?nom=$nom" --data-urlencode "chemin=README.txt"
obtenir 200 "/suivi/git?nom=$nom"
contient 'Aucun fichier modifié'
grep -q 'Brouillon' "$travail/donnees/documents/$nom/libre/README.txt" && echec "l'abandon n'a pas restauré le fichier"
grep -q 'Document de test modifié' "$travail/donnees/documents/$nom/libre/README.txt" || echec "l'abandon a perdu le contenu attendu"

# Annulation d'une version (revert) : annuler la version README (propre, sans conflit).
poster 200 "/suivi/annuler?nom=$nom&id=$id_readme" \
  --data-urlencode "nom_auteur=Auteur Test" \
  --data-urlencode "courriel=auteur@example.com"
contient 'Annuler cette version'
poster 303 "/suivi/annuler?nom=$nom&id=$id_readme" \
  --data-urlencode "confirme=1" \
  --data-urlencode "nom_auteur=Auteur Test" \
  --data-urlencode "courriel=auteur@example.com"
grep -q 'Document de test modifié' "$travail/donnees/documents/$nom/libre/README.txt" && echec "le revert n'a pas annulé la version README"
# L'historique contient une version d'annulation
obtenir 200 "/suivi/git?nom=$nom"
contient 'Revert'

# Retour à une version non envoyée (reset). La dernière version (le revert) n'est pas envoyée.
id_revert=$(git -C "$travail/donnees/documents/$nom/libre" rev-parse HEAD)
# Créer une version non envoyée puis revenir à celle d'avant.
echo "nouvelle ligne" >> "$travail/donnees/documents/$nom/libre/README.txt"
poster 303 "/suivi/enregistrer?nom=$nom" \
  --data-urlencode "chemin=README.txt" \
  --data-urlencode "message=Version temporaire" \
  --data-urlencode "nom_auteur=Auteur Test" \
  --data-urlencode "courriel=auteur@example.com"
# revenir à id_revert (non envoyée)
poster 200 "/suivi/reculer-confirmer?nom=$nom&id=$id_revert" -d ''
contient 'définitif'
poster 303 "/suivi/reculer?nom=$nom&id=$id_revert" -d ''
id_head=$(git -C "$travail/donnees/documents/$nom/libre" rev-parse HEAD)
[ "$id_head" = "$id_revert" ] || echec "reculer n'a pas remis la bonne version ($id_head != $id_revert)"
# README.txt doit être revenu à son état d'avant
if grep -q 'nouvelle ligne' "$travail/donnees/documents/$nom/libre/README.txt"; then
  echec "reculer n'a pas restauré le fichier"
fi

# Refus du retour au-delà d'une version déjà envoyée.
# On marque id_revert comme connu du distant, puis on crée un commit au-dessus :
# reculer à id1 retirerait id_revert (déjà envoyée) et doit être refusé.
git -C "$travail/donnees/documents/$nom/libre" update-ref refs/remotes/origin/main "$id_revert"
echo "apres" >> "$travail/donnees/documents/$nom/libre/README.txt"
poster 303 "/suivi/enregistrer?nom=$nom" \
  --data-urlencode "chemin=README.txt" \
  --data-urlencode "message=Après poussé" \
  --data-urlencode "nom_auteur=Auteur Test" \
  --data-urlencode "courriel=auteur@example.com"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/reculer?nom=$nom&id=$id1" -d '')
[ "$code" = "400" ] || [ "$code" = "409" ] || echec "reculer au-delà d'une version envoyée : code $code attendu 400/409"
contient 'envoy'

# Identifiant invalide refusé.
obtenir 400 "/suivi/version?nom=$nom&id=../../etc/passwd"
obtenir 400 "/suivi/version?nom=$nom&id=ZZZZZZZZ"
obtenir 400 "/suivi/differences?nom=$nom&de=../etc&a=ZZZZZZZ"

# Différences entre deux versions.
obtenir 200 "/suivi/differences?nom=$nom&de=$id1&a=$id_revert"
contient 'Différences entre'
contient "$id1"

# Conflit d'annulation sans changement : créer une situation de conflit.
# On repart d'un état propre sur le revert.
git -C "$travail/donnees/documents/$nom/libre" reset --hard "$id_revert"
# commit A modifie une ligne
cat > "$travail/donnees/documents/$nom/libre/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
\center{\font[size=16pt,weight=700]{Document partagé}}
\medskip

Ligne version A.
\end{document}
SIL
poster 303 "/suivi/enregistrer?nom=$nom" \
  --data-urlencode "chemin=livre.sil" \
  --data-urlencode "message=Version A" \
  --data-urlencode "nom_auteur=Auteur Test" \
  --data-urlencode "courriel=auteur@example.com"
id_a=$(git -C "$travail/donnees/documents/$nom/libre" rev-parse HEAD)
# commit B modifie la même ligne différemment
cat > "$travail/donnees/documents/$nom/libre/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
\center{\font[size=16pt,weight=700]{Document partagé}}
\medskip

Ligne version B.
\end{document}
SIL
poster 303 "/suivi/enregistrer?nom=$nom" \
  --data-urlencode "chemin=livre.sil" \
  --data-urlencode "message=Version B" \
  --data-urlencode "nom_auteur=Auteur Test" \
  --data-urlencode "courriel=auteur@example.com"
# annuler A (qui a été remplacé par B sur la même ligne) => conflit
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/annuler?nom=$nom&id=$id_a" --data-urlencode "confirme=1" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com")
[ "$code" = "409" ] || echec "annulation en conflit : code $code attendu 409"
contient 'Conflit'
contient 'Aucun changement'
# le fichier doit être resté à la version B
grep -q 'Ligne version B' "$travail/donnees/documents/$nom/libre/livre.sil" || echec "le fichier a changé malgré le conflit"

# Point 2 : refus d'abandon d'un fichier nouveau (pas encore enregistré).
echo "nouveau fichier" > "$travail/donnees/documents/$nom/libre/nouveau.txt"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/abandonner-confirmer?nom=$nom" --data-urlencode "chemin=nouveau.txt")
[ "$code" = "400" ] || echec "abandon d'un fichier nouveau : code $code attendu 400"
contient 'nouveau.txt'
rm -f "$travail/donnees/documents/$nom/libre/nouveau.txt"

# Point 3 : empreinte périmée refusée (412), fichier inchangé ; bonne empreinte et sans empreinte acceptées.
emp_doc=$("$python" -c "import hashlib,sys; sys.stdout.write(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())" < "$travail/donnees/documents/$nom/libre/livre.sil")
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -H "X-Scriptorium: 1" -X POST "$url/doc?nom=$nom" --data-urlencode "source=PERDU" --data-urlencode "empreinte=0000mauvaise")
[ "$code" = "412" ] || echec "empreinte fausse : code $code attendu 412"
grep -q 'PERDU' "$travail/donnees/documents/$nom/libre/livre.sil" && echec "fichier écrasé malgré empreinte fausse"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -H "X-Scriptorium: 1" -X POST "$url/doc?nom=$nom" --data-urlencode "source@$(chemin_curl "$travail/donnees/documents/$nom/libre/livre.sil")" --data-urlencode "empreinte=$emp_doc")
[ "$code" = "204" ] || echec "bonne empreinte : code $code attendu 204"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -H "X-Scriptorium: 1" -X POST "$url/doc?nom=$nom" --data-urlencode "source@$(chemin_curl "$travail/donnees/documents/$nom/libre/livre.sil")")
[ "$code" = "204" ] || echec "sans empreinte : code $code attendu 204"

# Point 4 : message de 200 caractères accentués accepté (comptage en caractères).
echo "accent" >> "$travail/donnees/documents/$nom/libre/README.txt"
"$python" -c "import sys; open(sys.argv[1],'w',encoding='utf-8').write('é'*200)" "$(chemin_python "$travail/msg200.txt")"
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=README.txt" --data-urlencode "message@$(chemin_curl "$travail/msg200.txt")" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
obtenir 200 "/suivi/git?nom=$nom"
contient 'ééééé'

# Point 5 : retour à origin/main (version déjà envoyée) en retirant des versions locales non envoyées.
# HEAD est après origin/main ($id_revert) avec des versions locales au-dessus : le retour doit réussir.
poster 200 "/suivi/reculer-confirmer?nom=$nom&id=$id_revert" -d ''
contient 'Ne rien faire'
poster 303 "/suivi/reculer?nom=$nom&id=$id_revert" -d ''
id_head=$(git -C "$travail/donnees/documents/$nom/libre" rev-parse HEAD)
[ "$id_head" = "$id_revert" ] || echec "reculer vers origin/main n'a pas abouti ($id_head != $id_revert)"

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
