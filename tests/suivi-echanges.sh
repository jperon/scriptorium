#!/usr/bin/env bash
# Échanges git (étape 3) : envoi, réception, fourche, jeton en mémoire.
#
#   suivi-echanges.sh scriptorium.com [DOSSIER_GIT]
set -euo pipefail
set -E
trap 'echo "suivi-echanges : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
  echo "suivi-echanges : usage : $0 scriptorium.com [DOSSIER_GIT]" >&2
  exit 2
fi
exe=$1
case "$exe" in
  /*) ;;
  */*) exe="$(cd "$(dirname "$exe")" && pwd)/$(basename "$exe")" ;;
  *) exe="$(pwd)/$exe" ;;
esac
[ -e "$exe" ] || { echo "suivi-echanges : exécutable introuvable : $exe" >&2; exit 2; }
racine=$(git rev-parse --show-toplevel 2>/dev/null) || {
  echo "suivi-echanges : racine du dépôt introuvable" >&2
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
  echo "suivi-echanges : python3/python absent" >&2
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
    printf '%s : requête lente : %s s, curl %s, %s\n' "suivi-echanges" "$duree" "$code" "$adresse" >&2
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
[ -n "$git_http_backend" ] || { echo "suivi-echanges : git-http-backend introuvable" >&2; exit 2; }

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
  echo "suivi-echanges : $*" >&2
  if [ -f "$travail/reponse" ]; then
    cp "$travail/reponse" /tmp/last_resp.html 2>/dev/null || true
    echo "--- réponse (début) ---" >&2
    head -c 800 "$travail/reponse" >&2 || true
    echo >&2
  fi
  if [ -f "$travail/serveur.log" ]; then
    echo "--- serveur ---" >&2
    tail -n 60 "$travail/serveur.log" >&2 || true
  fi
  if [ -f "$travail/git-http.log" ]; then
    echo "--- serveur git ---" >&2
    tail -n 60 "$travail/git-http.log" >&2 || true
  fi
  exit 1
}
# Dépôt source puis dépôts nus servis.
mkdir -p "$travail/src"
cat > "$travail/src/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
Texte partagé.
\end{document}
SIL
cat > "$travail/src/README.txt" <<'TXT'
Document de test.
TXT
git -C "$travail/src" init -q -b main
git -C "$travail/src" config core.autocrlf false
git -C "$travail/src" config user.name Test
git -C "$travail/src" config user.email test@example.com
git -C "$travail/src" add livre.sil README.txt
git -C "$travail/src" commit -q -m initial

mkdir -p "$travail/serveur-git"
git clone -q --bare "$travail/src" "$travail/serveur-git/depot.git"
# la fourche reçoit la même base
git clone -q --bare "$travail/src" "$travail/serveur-git/fourche.git"
git --git-dir="$travail/serveur-git/fourche.git" symbolic-ref HEAD refs/heads/main >/dev/null 2>&1 || true
# le serveur git doit accepter les push
git --git-dir="$travail/serveur-git/depot.git" config http.receivepack true
git --git-dir="$travail/serveur-git/fourche.git" config http.receivepack true

# Serveur git HTTP avec auth.
export GIT_HTTP_UTILISATEUR=moi
export GIT_HTTP_JETON=JETON_SECRET_TEST_9f3a
"$python" "$(chemin_python "$racine/tests/git-http.py")" "$(chemin_python "$git_http_backend")" "$(chemin_python "$travail/serveur-git")" "$(chemin_python "$travail/port-git")" >"$travail/git-http.log" 2>&1 &
serveur_git=$!
for i in $(seq 100); do
  [ -s "$travail/port-git" ] && break
  kill -0 "$serveur_git" 2>/dev/null || echec "serveur git non démarré"
  sleep 0.1
done
port_git=$(cat "$travail/port-git" | tr -d '\r\n')
url_git="http://127.0.0.1:$port_git/depot.git"
url_fourche="http://127.0.0.1:$port_git/fourche.git"

collab() {
  GIT_TERMINAL_PROMPT=0 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.extraHeader \
    GIT_CONFIG_VALUE_0="Authorization: Basic $(printf '%s' 'moi:JETON_SECRET_TEST_9f3a' | base64 | tr -d '\r\n')" \
    git -c core.autocrlf=false "$@"
}

mkdir "$travail/donnees"
collab_dir="$travail/collab"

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

obtenir() {
  local attendu=$1 chemin=$2 code
  shift 2
  code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' "$@" "$url$chemin")
  [ "$code" = "$attendu" ] || echec "$chemin $* : code $code (attendu $attendu)"
}
poster() {
  local attendu=$1 chemin=$2
  shift 2
  obtenir "$attendu" "$chemin" -H "Origin: $url" "$@"
}
contient() {
  grep -q -- "$1" "$travail/reponse" || echec "« $1 » absent de la réponse"
}
absent() {
  grep -q -- "$1" "$travail/reponse" && echec "« $1 » présent alors qu’il ne devrait pas" || true
}

demarrer
# --- Récupération initiale ---
poster 303 /suivi/recuperer --data-urlencode "adresse=$url_git" --data "titre=Partage" --data "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "nom_auteur=Auteur Test" --data "courriel=auteur@example.com" --data "confirmer=0" --data "retenir=1" -D "$travail/entetes"
grep -qi '^location: /doc?nom=' "$travail/entetes" || echec "redirection après récupération absente"
nom=$(grep -i '^location:' "$travail/entetes" | tr -d '\r' | sed 's/.*nom=//')
[ -n "$nom" ] || echec "nom du document absent"

# Page suivi : section échanges visible
obtenir 200 "/suivi/git?nom=$nom"
contient 'Échanges'
contient 'Envoyer mes versions'
contient 'Recevoir les nouveautés'

# --- Envoi réussi et lien ---
# créer une version locale à envoyer
cat > "$travail/donnees/documents/$nom/libre/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
Texte partagé modifié.
\end{document}
SIL
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=livre.sil" --data-urlencode "message=Version locale" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
poster 200 "/suivi/envoyer?nom=$nom" -d "retenir=1"
contient 'envoy'
contient 'Terminer la proposition'
# lien https?:// présent
grep -q 'href="http' "$travail/reponse" || echec "lien de proposition absent"

# --- Jeton retenu puis réutilisé sans le ressaisir ---
# modifier et renvoyer sans jeton (retenu)
cat > "$travail/donnees/documents/$nom/libre/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
Texte partagé modifié deux fois.
\end{document}
SIL
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=livre.sil" --data-urlencode "message=Version locale 2" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
# pas de champ jeton fourni, mais retenir=1 et jeton déjà retenu
poster 200 "/suivi/envoyer?nom=$nom" -d "retenir=1"
contient 'envoy'

# --- Fourche (cas simple) ---
poster 303 "/suivi/fourche?nom=$nom" --data-urlencode "adresse=$url_fourche"
obtenir 200 "/suivi/git?nom=$nom"
contient 'fourche.git'
poster 200 "/suivi/envoyer?nom=$nom" -d "retenir=1"
contient 'envoy'
poster 303 "/suivi/fourche-retirer?nom=$nom" -d ''
obtenir 200 "/suivi/git?nom=$nom"
# --- Oublier le jeton ---
poster 303 "/suivi/jeton-oublier?nom=$nom" --data-urlencode "adresse=$url_git"
obtenir 200 "/suivi/git?nom=$nom"
contient "Jeton d"

# --- Refus d'envoyer la branche principale ---
branche_travail=$(git -C "$travail/donnees/documents/$nom/libre" branch --show-current)
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/envoyer?nom=$nom" -d "retenir=1")
[ "$code" = "409" ] || echec "envoi de la principale : code $code attendu 409"
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=$branche_travail"

# --- Mauvais jeton refusé puis redemandé (point 8) ---
cat > "$travail/donnees/documents/$nom/libre/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
Texte partagé modifié trois fois.
\end{document}
SIL
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=livre.sil" --data-urlencode "message=Version locale 3" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/envoyer?nom=$nom" --data-urlencode "jeton=MAUVAIS" --data-urlencode "utilisateur=moi" --data "retenir=1")
[ "$code" = "403" ] || [ "$code" = "400" ] || echec "mauvais jeton : code $code attendu 403/400"
contient 'refus'
contient 'jeton'
contient 'Réessayer'
# après refus d'accès le jeton ne doit plus être retenu
obtenir 200 "/suivi/git?nom=$nom"
contient "Jeton d"

# --- Deuxième collaborateur (git ordinaire) envoie sur la branche principale, puis réception ---
collab clone "$url_git" "$collab_dir" >/dev/null 2>&1 || echec "clone collaborateur échoué"
git -C "$collab_dir" config user.name Collab
git -C "$collab_dir" config user.email collab@example.com
cat > "$collab_dir/README.txt" <<'TXT'
Document de test modifié par un collaborateur.
TXT
git -C "$collab_dir" add README.txt
git -C "$collab_dir" commit -q -m "changement collaborateur"
collab -C "$collab_dir" push -q origin main || echec "push collaborateur échoué"

# réception (avec bon jeton)
poster 200 "/suivi/recevoir?nom=$nom" --data-urlencode "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "retenir=1"
contient 'reçu'
# le fichier doit être mis à jour
grep -q 'collaborateur' "$travail/donnees/documents/$nom/libre/README.txt" || echec "la réception n'a pas mis à jour le fichier"

# --- Réception refusée avec modifications non enregistrées ---
echo "local pas enregistre" >> "$travail/donnees/documents/$nom/libre/README.txt"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/recevoir?nom=$nom" -d "retenir=1")
[ "$code" = "409" ] || echec "réception avec modifs non enregistrées : code $code attendu 409"
contient 'enregistr'
# annuler la modif locale
git -C "$travail/donnees/documents/$nom/libre" checkout -- README.txt

# --- Conflit sans aucun changement ---
# Le collaborateur modifie la même ligne que nous allons modifier localement
collab -C "$collab_dir" pull -q origin main >/dev/null 2>&1 || true
cat > "$collab_dir/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
Texte du collaborateur.
\end{document}
SIL
git -C "$collab_dir" add livre.sil
git -C "$collab_dir" commit -q -m "conflit collaborateur"
collab -C "$collab_dir" push -q origin main || echec "push conflit collaborateur échoué"

# modification locale de la même zone
cat > "$travail/donnees/documents/$nom/libre/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
Texte local différent.
\end{document}
SIL
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=livre.sil" --data-urlencode "message=Version locale conflit" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"

# recevoir => conflit
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/recevoir?nom=$nom" -d "retenir=1")
[ "$code" = "409" ] || echec "réception en conflit : code $code attendu 409"
contient 'Conflit'
# le fichier local ne doit pas avoir changé
grep -q 'Texte local différent' "$travail/donnees/documents/$nom/libre/livre.sil" || echec "le fichier local a changé malgré le conflit"
grep -q 'Texte du collaborateur' "$travail/donnees/documents/$nom/libre/livre.sil" && echec "le fichier contient le texte distant après conflit"
# --- Envoi refusé quand la branche distante a avancé ---
branche=$(git -C "$travail/donnees/documents/$nom/libre" branch --show-current)
# le collaborateur pousse sur la même branche de travail
collab -C "$collab_dir" fetch -q origin || true
collab -C "$collab_dir" checkout -q -b "$branche" "origin/$branche" 2>/dev/null || collab -C "$collab_dir" checkout -q "$branche"
echo "concurrent" >> "$collab_dir/README.txt"
git -C "$collab_dir" add README.txt
git -C "$collab_dir" commit -q -m "avance distante"
collab -C "$collab_dir" push -q origin "$branche" || echec "push branche concurrente échoué"
# notre envoi doit être refusé (branche distante a avancé)
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/envoyer?nom=$nom" -d "retenir=1")
[ "$code" = "409" ] || [ "$code" = "400" ] || echec "envoi refusé (branche avancée) : code $code attendu 409/400"
contient 'Recev'


# --- Scénario points 3 et 7 (document séparé) ---
# Nouveau document pour ne pas dépendre de l'état précédent.
poster 303 /suivi/recuperer --data-urlencode "adresse=$url_git" --data "titre=Partage2" --data "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "nom_auteur=Auteur Test" --data "courriel=auteur@example.com" --data "confirmer=0" --data "retenir=1" -D "$travail/entetes2"
grep -qi '^location: /doc?nom=' "$travail/entetes2" || echec "récupération doc2 échouée"
nom2=$(grep -i '^location:' "$travail/entetes2" | tr -d '\r' | sed 's/.*nom=//')
[ -n "$nom2" ] || echec "nom2 absent"

# envoyer une version sur origin pour créer la branche de travail
echo "base" >> "$travail/donnees/documents/$nom2/libre/README.txt"
poster 303 "/suivi/enregistrer?nom=$nom2" --data-urlencode "chemin=README.txt" --data-urlencode "message=base2" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
poster 200 "/suivi/envoyer?nom=$nom2" -d "retenir=1"
contient 'envoy'

# point 7 : la fourche avance, recevoir doit la prendre
poster 303 "/suivi/fourche?nom=$nom2" --data-urlencode "adresse=$url_fourche"
poster 200 "/suivi/envoyer?nom=$nom2" --data-urlencode "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "retenir=1" || true
branche2=$(git -C "$travail/donnees/documents/$nom2/libre" branch --show-current)
collab_dir4="$travail/collab4"
collab clone "$url_fourche" "$collab_dir4" >/dev/null 2>&1 || echec "clone collab4 échoué"
git -C "$collab_dir4" config user.name Collab4
git -C "$collab_dir4" config user.email collab4@example.com
collab -C "$collab_dir4" fetch -q origin || true
collab -C "$collab_dir4" checkout -q -b "$branche2" "origin/$branche2" 2>/dev/null || collab -C "$collab_dir4" checkout -q -b "$branche2" origin/main
echo "depuis fourche 2" >> "$collab_dir4/README.txt"
git -C "$collab_dir4" add README.txt
git -C "$collab_dir4" commit -q -m "avance fourche"
collab -C "$collab_dir4" push -q origin "$branche2" || echec "push fourche collab4 échoué"
# recevoir : doit récupérer aussi la fourche
poster 200 "/suivi/recevoir?nom=$nom2" --data-urlencode "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "retenir=1"
contient 'reçu'
grep -q 'depuis fourche 2' "$travail/donnees/documents/$nom2/libre/README.txt" || echec "point 7: version de la fourche non reçue"

# point 3 : avance fourche puis conflit origin/main
collab_dir5="$travail/collab5"
collab clone "$url_fourche" "$collab_dir5" >/dev/null 2>&1 || echec "clone collab5 échoué"
git -C "$collab_dir5" config user.name Collab5
git -C "$collab_dir5" config user.email collab5@example.com
collab -C "$collab_dir5" fetch -q origin || true
collab -C "$collab_dir5" checkout -q "$branche2" 2>/dev/null || collab -C "$collab_dir5" checkout -q -b "$branche2" "origin/$branche2"
echo "ok fourche" > "$collab_dir5/note_ok.txt"
git -C "$collab_dir5" add note_ok.txt
git -C "$collab_dir5" commit -q -m "note ok"
collab -C "$collab_dir5" push -q origin "$branche2" || echec "push note ok échoué"
# conflit sur main
collab_dir6="$travail/collab6"
collab clone "$url_git" "$collab_dir6" >/dev/null 2>&1 || echec "clone collab6 échoué"
git -C "$collab_dir6" config user.name Collab6
git -C "$collab_dir6" config user.email collab6@example.com
cat > "$collab_dir6/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
Conflit main.
\end{document}
SIL
git -C "$collab_dir6" add livre.sil
git -C "$collab_dir6" commit -q -m "conflit main"
collab -C "$collab_dir6" push -q origin main || echec "push conflit main échoué"
# conflit local
cat > "$travail/donnees/documents/$nom2/libre/livre.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
Conflit local.
\end{document}
SIL
poster 303 "/suivi/enregistrer?nom=$nom2" --data-urlencode "chemin=livre.sil" --data-urlencode "message=conflit local" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/recevoir?nom=$nom2" --data-urlencode "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "retenir=1")
[ "$code" = "409" ] || echec "point 3 : code $code attendu 409"
contient 'Conflit'
contient 'déjà été reçues'
[ -f "$travail/donnees/documents/$nom2/libre/note_ok.txt" ] || echec "point 3: la première fusion (fourche) n'a pas été conservée"
poster 303 "/suivi/fourche-retirer?nom=$nom2" -d ''

# --- Réception même site, jeton saisi, « retenir » décochée ---
poster 303 /suivi/recuperer --data-urlencode "adresse=$url_git" --data "titre=Partage3" --data "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "nom_auteur=Auteur Test" --data "courriel=auteur@example.com" --data "confirmer=0" --data "retenir=1" -D "$travail/entetes3"
grep -qi '^location: /doc?nom=' "$travail/entetes3" || echec "récupération doc3 échouée"
nom3=$(grep -i '^location:' "$travail/entetes3" | tr -d '\r' | sed 's/.*nom=//')
[ -n "$nom3" ] || echec "nom3 absent"
poster 303 "/suivi/fourche?nom=$nom3" --data-urlencode "adresse=$url_fourche"
collab_dir_b="$travail/collab_b"
collab clone "$url_fourche" "$collab_dir_b" >/dev/null 2>&1 || echec "clone collab_b échoué"
git -C "$collab_dir_b" config user.name CollabB
git -C "$collab_dir_b" config user.email collabb@example.com
collab -C "$collab_dir_b" fetch -q origin || true
branche_b=$(git -C "$travail/donnees/documents/$nom3/libre" branch --show-current)
collab -C "$collab_dir_b" checkout -q -b "$branche_b" "origin/$branche_b" 2>/dev/null || collab -C "$collab_dir_b" checkout -q -b "$branche_b" origin/main
echo "nouveaute fourche seule" >> "$collab_dir_b/livre.sil"
git -C "$collab_dir_b" add livre.sil
git -C "$collab_dir_b" commit -q -m "nouveaute fourche seule"
collab -C "$collab_dir_b" push -q origin "$branche_b" || echec "push fourche seule échoué"
poster 303 "/suivi/jeton-oublier?nom=$nom3" --data-urlencode "adresse=$url_git"
poster 200 "/suivi/recevoir?nom=$nom3" --data-urlencode "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi"
contient 'reçu'
grep -q 'nouveaute fourche seule' "$travail/donnees/documents/$nom3/libre/livre.sil" || echec "la nouveauté de la copie personnelle n'a pas été reçue"
poster 303 "/suivi/fourche-retirer?nom=$nom3" -d ''

# --- Jeton absent des fichiers, journal, pages et /proc/*/cmdline ---
# Le jeton a été utilisé plusieurs fois. Vérifier qu'il n'a fuité nulle part.
jeton_b64=$("$python" -c "import base64; print(base64.b64encode(b'moi:JETON_SECRET_TEST_9f3a').decode())")
for secret in "JETON_SECRET_TEST_9f3a" "$jeton_b64"; do
  # fichiers de données
  if grep -R -l -F -- "$secret" "$travail/donnees" 2>/dev/null | grep -q .; then
    grep -R -n -F -- "$secret" "$travail/donnees" 2>/dev/null >&2 || true
    echec "le jeton a fuité dans les données ($secret)"
  fi
  # journal serveur
  if [ -f "$travail/serveur.log" ] && grep -F -q -- "$secret" "$travail/serveur.log"; then
    grep -n -F -- "$secret" "$travail/serveur.log" >&2 || true
    echec "le jeton a fuité dans le journal serveur ($secret)"
  fi
  # journal git http
  if [ -f "$travail/git-http.log" ] && grep -F -q -- "$secret" "$travail/git-http.log"; then
    grep -n -F -- "$secret" "$travail/git-http.log" >&2 || true
    echec "le jeton a fuité dans le journal git ($secret)"
  fi
  # pages HTML (réponse courante + pages clés)
  obtenir 200 "/suivi/git?nom=$nom"
  if grep -F -q -- "$secret" "$travail/reponse"; then
    echec "le jeton a fuité dans la page suivi ($secret)"
  fi
  obtenir 200 "/"
  if grep -F -q -- "$secret" "$travail/reponse"; then
    echec "le jeton a fuité dans l'accueil ($secret)"
  fi
done

# /proc/*/cmdline : vérifier qu'aucun processus ne porte le jeton en argument.
# (vérification best-effort ; /proc absent sur macOS/Windows)
if [ -d /proc ]; then
  printf '%s' "JETON_SECRET_TEST_9f3a" > "$travail/.secret"
  if grep -l -F -f "$travail/.secret" /proc/[0-9]*/cmdline 2>/dev/null | grep -q .; then
    grep -l -F -f "$travail/.secret" /proc/[0-9]*/cmdline 2>/dev/null >&2 || true
    echec "le jeton apparaît dans /proc/*/cmdline"
  fi
  rm -f "$travail/.secret"
else
  echo "suivi-echanges : contrôle /proc/cmdline sauté (/proc absent)" >&2
fi
# --- Origin étrangère refusée ---
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: http://exemple.invalid" -X POST "$url/suivi/envoyer?nom=$nom" -d '')
[ "$code" = "403" ] || echec "Origin étrangère envoyer : code $code attendu 403"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: http://exemple.invalid" -X POST "$url/suivi/recevoir?nom=$nom" -d '')
[ "$code" = "403" ] || echec "Origin étrangère recevoir : code $code attendu 403"

# --- Point a : refus serveur (pre-receive) affiche le message ---
# document propre pour éviter les effets des scénarios précédents
poster 303 /suivi/recuperer --data-urlencode "adresse=$url_git" --data "titre=Doc hook" --data "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "nom_auteur=Auteur Test" --data "courriel=auteur@example.com" --data "confirmer=0" --data "retenir=1" -D "$travail/entetesh"
grep -qi '^location: /doc?nom=' "$travail/entetesh" || echec "récupération doc hook échouée"
nomh=$(grep -i '^location:' "$travail/entetesh" | tr -d '\r' | sed 's/.*nom=//')
mkdir -p "$travail/serveur-git/depot.git/hooks"
cat > "$travail/serveur-git/depot.git/hooks/pre-receive" <<'HOOK'
#!/bin/sh
echo "refus: branche protégée par le serveur" 1>&2
exit 1
HOOK
chmod +x "$travail/serveur-git/depot.git/hooks/pre-receive"
echo "hook test" >> "$travail/donnees/documents/$nomh/libre/README.txt"
poster 303 "/suivi/enregistrer?nom=$nomh" --data-urlencode "chemin=README.txt" --data-urlencode "message=test hook" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/envoyer?nom=$nomh" --data-urlencode "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "retenir=1")
[ "$code" = "409" ] || [ "$code" = "400" ] || echec "hook pre-receive : code $code attendu 409/400"
contient 'refus'
contient 'protégée'
rm -f "$travail/serveur-git/depot.git/hooks/pre-receive"

# --- Autre origine ne reçoit jamais le jeton ---
# On retient un jeton pour une adresse A, puis on règle une autre adresse B (autre origine) :
# le jeton de A ne doit pas apparaître comme retenu pour B.
poster 303 "/suivi/origine?nom=$nom" --data-urlencode "adresse=$url_git"
# s'assurer qu'un jeton est retenu pour url_git
curl -s --max-time 90 -o "$travail/reponse" -H "Origin: $url" -X POST "$url/suivi/envoyer?nom=$nom" --data-urlencode "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "retenir=1" >/dev/null || true
# régler une autre origine (port différent)
poster 303 "/suivi/origine?nom=$nom" --data-urlencode "adresse=http://127.0.0.1:1/autre.git"
obtenir 200 "/suivi/git?nom=$nom"
# le formulaire doit redemander le jeton (pas "jeton retenu")
contient "Jeton d"
# et la page ne doit contenir aucun secret
absent 'JETON_SECRET_TEST_9f3a'

echo "suivi-echanges : réussi (port $port)"
