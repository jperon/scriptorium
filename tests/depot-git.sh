#!/usr/bin/env bash
# Essaie le module depot_git avec le git portable DOSSIER_GIT s'il est
# donné, sinon avec le git embarqué dans SCRIPTORIUM.com (/zip/git,
# SCRIPTORIUM_GIT désarmé) : compilation du module et du test, serveur
# HTTP git local (tests/git-http.py, utilisateur « moi », jeton « jeton »)
# sur deux dépôts nus, exécution du test Lua, nettoyage.
#
#   depot-git.sh SCRIPTORIUM.com [DOSSIER_GIT]
set -u

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
  echo "usage : depot-git.sh SCRIPTORIUM.com [DOSSIER_GIT]" >&2
  exit 2
fi
scriptorium_com=$1
embarque=0
if [ $# -eq 2 ]; then
  dossier_git=$2
else
  dossier_git=/zip/git
  embarque=1
fi
case "$scriptorium_com" in
  /*) ;;
  *) scriptorium_com=$PWD/$scriptorium_com ;;
esac
case "$dossier_git" in
  /*) ;;
  *) dossier_git=$PWD/$dossier_git ;;
esac
script_dir=$(dirname "$0")
case "$script_dir" in
  /*) ;;
  *) script_dir=$PWD/$script_dir ;;
esac
racine=$(dirname "$script_dir")

echec_sh() {
  printf 'depot-git : %s : échec\n' "$1" >&2
  exit 1
}

windows=0
case "$(uname -s 2>/dev/null)" in
  MINGW*|MSYS*|CYGWIN*) windows=1 ;;
esac
python=python3
if [ "$windows" = 1 ] && ! command -v python3 >/dev/null 2>&1; then
  python=python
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

if [ ! -f "$scriptorium_com" ]; then
  echec_sh "scriptorium.com absent ($scriptorium_com)"
fi
if [ "$embarque" = 0 ]; then
  for n in git git-remote-http git-remote-https; do
    if [ ! -f "$dossier_git/libexec/git-core/$n" ]; then
      echec_sh "programme git absent ($dossier_git/libexec/git-core/$n)"
    fi
  done
fi
if ! command -v "$python" >/dev/null 2>&1; then
  echec_sh "python3/python absent pour le serveur HTTP local"
fi
if ! command -v git >/dev/null 2>&1; then
  echec_sh "git de l'hôte absent pour le dépôt nu du serveur"
fi
if [ ! -f "$script_dir/git-http.py" ]; then
  echec_sh "git-http.py absent à côté du script"
fi

# Le git de l'hôte tourne sans les variables du git portable.
hote() { env -u GIT_EXEC_PATH -u GIT_SSL_CAINFO -u GIT_CONFIG_COUNT -u GIT_CONFIG_KEY_0 -u GIT_CONFIG_VALUE_0 git "$@"; }
chemin_exec=$(hote --exec-path 2>/dev/null) || echec_sh "git de l'hôte sans --exec-path"
backend=""
if [ -n "$chemin_exec" ] && [ -x "$chemin_exec/git-http-backend" ]; then
  backend="$chemin_exec/git-http-backend"
elif [ -n "$chemin_exec" ] && [ -f "$chemin_exec/git-http-backend.exe" ]; then
  backend="$chemin_exec/git-http-backend.exe"
else
  echec_sh "git-http-backend absent du git de l'hôte"
fi

travail=$(mktemp -d) || echec_sh "mktemp impossible"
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

mkdir -p "$travail/home" "$travail/srv" "$travail/compile/scriptorium" || echec_sh "dossiers d'essai impossibles"
export HOME="$travail/home"

# Sous MSYS/Git Bash, on lance une copie nommée .exe directement.
exe_lance=$scriptorium_com
case "$(uname -s 2>/dev/null)" in
  MINGW*|MSYS*|CYGWIN*)
    exe_lance=$travail/scriptorium.exe
    cp "$scriptorium_com" "$exe_lance" || echec_sh "copie de l'exécutable"
    ;;
esac

for depot_nu in depot.git fork.git; do
  if ! hote init --bare -b main "$travail/srv/$depot_nu" >/dev/null 2>&1; then
    if ! hote init --bare "$travail/srv/$depot_nu" >/dev/null 2>&1 ||
      ! hote -C "$travail/srv/$depot_nu" symbolic-ref HEAD refs/heads/main >/dev/null 2>&1; then
      echec_sh "dépôt nu $depot_nu"
    fi
  fi
  if ! hote -C "$travail/srv/$depot_nu" config http.receivepack true >/dev/null 2>&1; then
    echec_sh "configuration du dépôt nu $depot_nu"
  fi
done
printf 'depot-git : dépôts nus du serveur : réussi\n'

fichier_port="$travail/port"
"$python" "$(chemin_python "$script_dir/git-http.py")" "$(chemin_python "$backend")" "$(chemin_python "$travail/srv")" "$(chemin_python "$fichier_port")" \
  >"$travail/serveur.log" 2>&1 &
serveur_pid=$!
port=""
attente=0
while [ "$attente" -lt 30 ]; do
  if [ -s "$fichier_port" ]; then
    port=$(cat "$fichier_port" | tr -d '\r\n')
    break
  fi
  if ! kill -0 "$serveur_pid" 2>/dev/null; then
    break
  fi
  attente=$((attente + 1))
  sleep 1
done
if [ -z "$port" ]; then
  cat "$travail/serveur.log" >&2
  echec_sh "démarrage du serveur HTTP local"
fi
case "$port" in
  *[!0-9]*)
    cat "$travail/serveur.log" >&2
    echec_sh "port du serveur HTTP local inattendu ($port)"
    ;;
esac
printf 'depot-git : serveur HTTP local (port %s) : réussi\n' "$port"

compile_moon() {
  if command -v moonc >/dev/null 2>&1; then
    moonc "$@"
  else
    (cd "$racine" && nix develop --command moonc "$@")
  fi
}
if ! compile_moon -o "$travail/compile/scriptorium/depot_git.lua" "$racine/lua/scriptorium/depot_git.moon"; then
  echec_sh "compilation de depot_git.moon"
fi
if ! compile_moon -o "$travail/compile/depot_git_test.lua" "$racine/tests/depot-git.moon"; then
  echec_sh "compilation de tests/depot-git.moon"
fi
printf 'depot-git : compilation MoonScript : réussi\n'

if [ "$embarque" = 1 ]; then
  unset SCRIPTORIUM_GIT
else
  export SCRIPTORIUM_GIT="$dossier_git"
fi
if ! "$exe_lance" -i "$travail/compile/depot_git_test.lua" \
    "$dossier_git" "$travail" "$port" "$travail/compile"; then
  if [ -s "$travail/serveur.log" ]; then
    printf '%s\n' "--- journal du serveur git ---" >&2
    cat "$travail/serveur.log" >&2
  fi
  echec_sh "test Lua depot-git"
fi

if ! kill -0 "$serveur_pid" 2>/dev/null; then
  cat "$travail/serveur.log" >&2
  echec_sh "serveur HTTP local mort pendant le test"
fi
printf 'depot-git : terminé\n'
exit 0
