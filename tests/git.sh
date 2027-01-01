#!/usr/bin/env bash
# Essaie le git portable d'un dossier de dérivation : contrôles locaux,
# HTTP local (si python3 ou, sous Windows, python et git-http-backend de
# l'hôte sont là, ou à défaut d'échouer avec --http), réseau seulement
# avec --reseau.
#
#   git.sh DOSSIER_GIT [--reseau] [--http]
#
# Doit tourner sous Linux, macOS (bash 3.2, outils BSD : aucun appel
# propre à GNU, aucun tableau associatif) et Windows (Git Bash, où les
# trois programmes sont copiés en .exe et lancés par git-lance.py).
#
# protocol.version=0 est obligatoire : en v2, git se bloque (la libc de
# cosmopolitan prend read(fd, NULL, 0) pour une fin de fichier).
set -u

if [ $# -lt 1 ]; then
  echo "usage : git.sh DOSSIER_GIT [--reseau] [--http]" >&2
  exit 2
fi
dossier=$1
shift
reseau=0
http=0
for arg in "$@"; do
  case "$arg" in
    --reseau) reseau=1 ;;
    --http) http=1 ;;
    *)
      echo "usage : git.sh DOSSIER_GIT [--reseau] [--http]" >&2
      exit 2
      ;;
  esac
done
case "$dossier" in
  /*) ;;
  *) dossier=$PWD/$dossier ;;
esac

windows=0
case "$(uname -s)" in
  MINGW* | MSYS*) windows=1 ;;
esac

travail=$(mktemp -d) || exit 1
journal="$travail/journal"
serveur_pid=""
nettoyage() {
  if [ -n "$serveur_pid" ]; then
    kill "$serveur_pid" 2>/dev/null
    wait "$serveur_pid" 2>/dev/null
    serveur_pid=""
  fi
  rm -rf "$travail"
}
trap nettoyage EXIT

if [ "$windows" = 1 ]; then
  # cygpath -u rend /tmp/… car /tmp est un point de montage MSYS ; git (cosmopolitan) attend /C/Users/…
  m=$(cygpath -m -l "$travail") || exit 1
  case "$m" in
    [A-Za-z]:/*) ;;
    *)
      printf 'git : chemin de travail inattendu sous Windows : %s\n' "$m" >&2
      exit 1
      ;;
  esac
  lettre=${m%%:*}
  reste=${m#*:}
  travail=/${lettre}${reste}
  journal="$travail/journal"
  # Les chemins /c/… doivent arriver tels quels à git (cosmopolitan les
  # comprend), sans conversion de MSYS.
  export MSYS2_ARG_CONV_EXCL='*'
  export MSYS2_ENV_CONV_EXCL='*'
fi

mkdir -p "$travail/home"
export HOME="$travail/home"
export XDG_CONFIG_HOME="$travail/home/.config"
export GIT_CONFIG_NOSYSTEM=1
export GIT_TERMINAL_PROMPT=0
unset GIT_DIR GIT_WORK_TREE GIT_ASKPASS

script_dir=$(dirname "$0")
case "$script_dir" in
  /*) ;;
  *) script_dir=$PWD/$script_dir ;;
esac

python=python3
if [ "$windows" = 1 ] && ! command -v python3 >/dev/null 2>&1; then
  python=python
fi

# Les chemins donnés au Python natif passent par cygpath -w sous Windows.
chemin_python() {
  if [ "$windows" = 1 ]; then
    cygpath -w "$1"
  else
    printf '%s\n' "$1"
  fi
}

for n in git git-remote-http git-remote-https; do
  if [ ! -f "$dossier/libexec/git-core/$n" ]; then
    echo "git : programmes : échec ($dossier/libexec/git-core/$n absent)" >&2
    exit 1
  fi
done

if [ "$windows" = 1 ]; then
  exec_path="$travail/exec"
  mkdir -p "$exec_path"
  for n in git git-remote-http git-remote-https; do
    # Sous Windows, git lance ses sous-commandes en cherchant le nom exact
    # `git` (sans `.exe`) dans GIT_EXEC_PATH (« cannot run refs: No such
    # file or directory » pendant fsck, poussée ou récupération) ; on copie
    # donc chaque programme sous les deux noms.
    cp "$dossier/libexec/git-core/$n" "$exec_path/$n" || exit 1
    chmod +x "$exec_path/$n" || exit 1
    cp "$dossier/libexec/git-core/$n" "$exec_path/$n.exe" || exit 1
    chmod +x "$exec_path/$n.exe" || exit 1
  done
  git_prog="$exec_path/git.exe"
else
  exec_path="$dossier/libexec/git-core"
  git_prog="$exec_path/git"
fi
export GIT_EXEC_PATH="$exec_path"
export GIT_SSL_CAINFO="$dossier/share/ca-bundle.crt"

# Lance le git portable sous les options communes. Sous Windows, le .exe
# passe par git-lance.py, qui rend le vrai code de sortie (cosmopolitan le
# multiplie par 256, que Git Bash tronque à 0) ; ailleurs, `sh "$git"` (un
# APE se lance par le shell).
g() {
  if [ "$windows" = 1 ]; then
    "$python" "$(chemin_python "$script_dir/git-lance.py")" \
      "$(chemin_python "$git_prog")" -c protocol.version=0 \
      -c core.trustctime=false -c gc.auto=0 -c maintenance.auto=false \
      -c core.hooksPath=/dev/null \
      -c user.name=Essai -c user.email=essai@example.invalid "$@"
  else
    sh "$git_prog" -c protocol.version=0 \
      -c gc.auto=0 -c maintenance.auto=false \
      -c core.hooksPath=/dev/null \
      -c user.name=Essai -c user.email=essai@example.invalid "$@"
  fi
}

# Le git de l'hôte tourne sans les variables du git portable exportées
# ci-dessus (sinon `git --exec-path` rend notre dossier et
# git-http-backend semble absent). Sous Windows, il a besoin de la
# conversion de MSYS : on retire aussi les variables qui l'excluent.
hote() {
  env -u GIT_EXEC_PATH -u GIT_SSL_CAINFO \
    -u MSYS2_ARG_CONV_EXCL -u MSYS2_ENV_CONV_EXCL git "$@"
}

reussi() {
  printf 'git : %s : réussi\n' "$1"
}

echec() {
  printf 'git : %s : échec\n' "$1" >&2
  if [ -s "$journal" ]; then
    cat "$journal" >&2
  fi
  exit 1
}

contient() {
  case "$1" in
    *"$2"*) return 0 ;;
    *) return 1 ;;
  esac
}

# --- Version exacte -------------------------------------------------------
version=$(g --version 2>"$journal") || echec "version 2.98.0"
if [ "$version" != "git version 2.98.0" ]; then
  printf 'version inattendue : %s\n' "$version" >"$journal"
  echec "version 2.98.0"
fi
reussi "version 2.98.0"

# --- Dépôt local ----------------------------------------------------------
depot="$travail/depot"
if ! g init -b main "$depot" >"$journal" 2>&1; then
  echec "init -b main"
fi
branche=$(g -C "$depot" symbolic-ref --short HEAD 2>"$journal") || echec "init -b main"
if [ "$branche" != "main" ]; then
  printf 'branche inattendue : %s\n' "$branche" >"$journal"
  echec "init -b main"
fi
reussi "init -b main"

fichier='café.sil'
contenu_attendu='café accentué'
printf '%s\n' "$contenu_attendu" >"$depot/$fichier"
if ! g -C "$depot" add -- "$fichier" >"$journal" 2>&1; then
  echec "commit accentué"
fi
if ! g -C "$depot" commit -m 'premier commit' >"$journal" 2>&1; then
  echec "commit accentué"
fi
reussi "commit accentué"

if ! g -C "$depot" switch -c essai >"$journal" 2>&1; then
  echec "branche et diff --stat"
fi
printf '%s\n' 'deuxième ligne accentuée' >>"$depot/$fichier"
if ! g -C "$depot" commit -a -m 'deuxième commit' >"$journal" 2>&1; then
  echec "branche et diff --stat"
fi
statistique=$(g -C "$depot" diff --stat main essai 2>"$journal") || echec "branche et diff --stat"
difference=$(g -C "$depot" diff main essai 2>"$journal") || echec "branche et diff --stat"
if ! contient "$statistique" "| 1 +" || ! contient "$statistique" "1 file changed" ||
  ! contient "$statistique" "1 insertion(+)" || ! contient "$difference" 'deuxième ligne accentuée'; then
  printf 'diff --stat :\n%s\ndiff :\n%s\n' "$statistique" "$difference" >"$journal"
  echec "branche et diff --stat"
fi
reussi "branche et diff --stat"

if ! g -C "$depot" revert --no-edit HEAD >"$journal" 2>&1; then
  echec "revert"
fi
contenu=$(cat "$depot/$fichier")
if [ "$contenu" != "$contenu_attendu" ]; then
  printf 'contenu après revert : %s (attendu : %s)\n' "$contenu" "$contenu_attendu" >"$journal"
  echec "revert"
fi
reussi "revert"

statut=$(g -C "$depot" status --porcelain 2>"$journal") || echec "statut propre"
if [ -n "$statut" ]; then
  printf '%s\n' "$statut" >"$journal"
  echec "statut propre"
fi
reussi "statut propre"

if [ "$windows" = 1 ]; then
  printf 'git : clone local : ignoré (sous Windows, git demande /bin/sh, absent)\n'
else
  clone_local="$travail/clone-local"
  if ! g clone -q "$depot" "$clone_local" >"$journal" 2>&1; then
    echec "clone local"
  fi
  if [ ! -f "$clone_local/$fichier" ] || [ "$(cat "$clone_local/$fichier")" != "$contenu_attendu" ]; then
    echo "fichier accentué absent ou différent dans le clone local" >"$journal"
    echec "clone local"
  fi
  reussi "clone local"
fi

if ! g -C "$depot" fsck >"$journal" 2>&1; then
  echec "fsck"
fi
reussi "fsck"

# --- HTTP local -----------------------------------------------------------
raison=""
backend=""
if ! command -v "$python" >/dev/null 2>&1; then
  raison="$python absent"
elif [ ! -f "$script_dir/git-http.py" ]; then
  raison="git-http.py absent à côté du script"
elif ! command -v git >/dev/null 2>&1; then
  raison="git de l'hôte absent"
else
  chemin_exec=$(hote --exec-path 2>/dev/null)
  if [ -z "$chemin_exec" ]; then
    raison="git --exec-path vide"
  elif [ -x "$chemin_exec/git-http-backend" ]; then
    backend="$chemin_exec/git-http-backend"
  elif [ -f "$chemin_exec/git-http-backend.exe" ]; then
    backend="$chemin_exec/git-http-backend.exe"
  else
    raison="git-http-backend absent"
  fi
fi

if [ -n "$raison" ]; then
  if [ "$http" = 1 ]; then
    printf '%s\n' "$raison" >"$journal"
    echec "HTTP local"
  fi
  printf 'git : HTTP local : ignoré (%s)\n' "$raison"
else
  srv="$travail/srv"
  mkdir -p "$srv"
  if ! hote init --bare -b main "$srv/depot.git" >"$journal" 2>&1; then
    if ! hote init --bare "$srv/depot.git" >"$journal" 2>&1 ||
      ! hote -C "$srv/depot.git" symbolic-ref HEAD refs/heads/main >"$journal" 2>&1; then
      echec "HTTP local, dépôt nu"
    fi
  fi
  if ! hote -C "$srv/depot.git" config http.receivepack true >"$journal" 2>&1; then
    echec "HTTP local, dépôt nu"
  fi

  fichier_port="$travail/port"
  "$python" "$(chemin_python "$script_dir/git-http.py")" \
    "$(chemin_python "$backend")" "$(chemin_python "$srv")" \
    "$(chemin_python "$fichier_port")" \
    >"$travail/serveur.log" 2>&1 &
  serveur_pid=$!
  port=""
  attente=0
  while [ "$attente" -lt 30 ]; do
    if [ -s "$fichier_port" ]; then
      port=$(cat "$fichier_port")
      break
    fi
    if ! kill -0 "$serveur_pid" 2>/dev/null; then
      break
    fi
    attente=$((attente + 1))
    sleep 1
  done
  if [ -z "$port" ]; then
    cat "$travail/serveur.log" >"$journal"
    echec "HTTP local, démarrage du serveur"
  fi
  case "$port" in
    *[!0-9]*)
      printf 'port inattendu : %s\n' "$port" >"$journal"
      echec "HTTP local, démarrage du serveur"
      ;;
  esac

  if ! g -C "$depot" remote add origin "http://127.0.0.1:$port/depot.git" >"$journal" 2>&1; then
    echec "HTTP local, configuration"
  fi

  jeton_faux=$(printf '%s' 'moi:faux' | base64 | tr -d '\r\n')
  jeton_bon=$(printf '%s' 'moi:jeton' | base64 | tr -d '\r\n')
  export GIT_CONFIG_COUNT=1
  export GIT_CONFIG_KEY_0="http.http://127.0.0.1:$port/.extraHeader"
  export GIT_CONFIG_VALUE_0="Authorization: Basic $jeton_faux"
  if g -C "$depot" push origin main >"$journal" 2>&1; then
    echo "la poussée avec un mauvais jeton a réussi" >"$journal"
    echec "HTTP local, poussée refusée avec un mauvais jeton"
  fi
  if ! grep -q "could not read Username" "$journal"; then
    echec "HTTP local, poussée refusée avec un mauvais jeton"
  fi
  if hote -C "$srv/depot.git" rev-parse --verify -q refs/heads/main >/dev/null 2>&1; then
    echo "la branche main existe dans le dépôt nu après le refus" >>"$journal"
    echec "HTTP local, poussée refusée avec un mauvais jeton"
  fi
  reussi "HTTP local, poussée refusée avec un mauvais jeton"

  export GIT_CONFIG_VALUE_0="Authorization: Basic $jeton_bon"
  if ! g -C "$depot" push origin main essai >"$journal" 2>&1; then
    echec "HTTP local, poussée d'une branche"
  fi
  commit_local=$(g -C "$depot" rev-parse essai 2>"$journal") || echec "HTTP local, poussée d'une branche"
  commit_nu=$(hote -C "$srv/depot.git" rev-parse essai 2>"$journal") || echec "HTTP local, poussée d'une branche"
  if [ -z "$commit_local" ] || [ "$commit_local" != "$commit_nu" ]; then
    printf 'branche essai : local %s, dépôt nu %s\n' "$commit_local" "$commit_nu" >"$journal"
    echec "HTTP local, poussée d'une branche"
  fi
  reussi "HTTP local, poussée d'une branche et son commit dans le dépôt nu"

  if ! g -C "$depot" fetch origin >"$journal" 2>&1; then
    echec "HTTP local, fetch"
  fi
  branches=$(g -C "$depot" branch -r 2>"$journal") || echec "HTTP local, fetch"
  if ! contient "$branches" "origin/main" || ! contient "$branches" "origin/essai"; then
    printf '%s\n' "$branches" >"$journal"
    echec "HTTP local, fetch"
  fi
  reussi "HTTP local, fetch"

  if ! g clone "http://127.0.0.1:$port/depot.git" "$travail/clone-http" >"$journal" 2>&1; then
    echec "HTTP local, clone"
  fi
  if [ ! -f "$travail/clone-http/$fichier" ] ||
    [ "$(cat "$travail/clone-http/$fichier")" != "$contenu_attendu" ]; then
    echo "fichier accentué absent ou différent dans le clone HTTP" >"$journal"
    echec "HTTP local, clone"
  fi
  reussi "HTTP local, clone"

  unset GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0
  kill "$serveur_pid" 2>/dev/null
  wait "$serveur_pid" 2>/dev/null
  serveur_pid=""
fi

# --- Réseau (seulement avec --reseau) -------------------------------------
if [ "$reseau" = 1 ]; then
  github="https://github.com/octocat/Hello-World"
  distant=$(g ls-remote "$github" 2>"$journal") || echec "réseau, ls-remote de GitHub"
  if ! contient "$distant" "refs/heads/"; then
    printf '%s\n' "$distant" >"$journal"
    echec "réseau, ls-remote de GitHub"
  fi
  reussi "réseau, ls-remote de GitHub"

  if ! g clone -q "$github" "$travail/clone-github" >"$journal" 2>&1; then
    echec "réseau, clone de GitHub"
  fi
  if ! ls "$travail/clone-github"/README* >/dev/null 2>&1; then
    echo "README absent du clone de GitHub" >"$journal"
    echec "réseau, clone de GitHub"
  fi
  reussi "réseau, clone de GitHub"

  certificat_refuse() {
    if g ls-remote "$2" >"$journal" 2>&1; then
      printf '%s a été acceptée à tort\n' "$2" >>"$journal"
      echec "$1"
    fi
    if ! grep -qi 'certificate' "$journal"; then
      echec "$1"
    fi
    reussi "$1"
  }

  certificat_refuse "réseau, certificat auto-signé refusé" "https://self-signed.badssl.com/x"
  certificat_refuse "réseau, certificat pour le mauvais hôte refusé" "https://wrong.host.badssl.com/x"
  certificat_refuse "réseau, certificat expiré refusé" "https://expired.badssl.com/x"
fi

exit 0
