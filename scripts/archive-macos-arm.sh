#!/usr/bin/env bash
# Fabrique l'archive macOS ARM à partir du binaire universel et de ape-m1.c.
#
#   archive-macos-arm.sh <scriptorium.com> <ape-m1.c> <sortie.tar.gz>
set -euo pipefail
set -E
trap 'echo "archive-macos-arm : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -ne 3 ]; then
  echo "archive-macos-arm : usage : $0 <scriptorium.com> <ape-m1.c> <sortie.tar.gz>" >&2
  exit 2
fi

universal=$1
ape_source=$2
output=$3

[ -e "$universal" ] || { echo "archive-macos-arm : binaire introuvable : $universal" >&2; exit 2; }
[ -e "$ape_source" ] || { echo "archive-macos-arm : source ape introuvable : $ape_source" >&2; exit 2; }

ape_version=$(python3 -I -c 'import re,sys; d=open(sys.argv[1],"rb").read(8192); m=re.search(rb"\.ape-[0-9]+\.[0-9]+", d); print(m.group().decode())' "$universal")
[ -n "$ape_version" ] || { echo "archive-macos-arm : version ape introuvable" >&2; exit 2; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/scriptorium-macos-arm64"
cp "$universal" "$work/scriptorium-macos-arm64/scriptorium.com"
cc -O -o "$work/scriptorium-macos-arm64/ape" "$ape_source"

cat > "$work/scriptorium-macos-arm64/scriptorium" <<'SCRIPTORIUM_LAUNCHER'
#!/bin/sh
dir=$(CDPATH= cd -- "$(dirname -- "$(readlink -f -- "$0")")" && pwd)
loader="${TMPDIR:-${HOME:-.}}/__APE_VERSION__"
if [ ! -x "$loader" ]; then
  tmp="${loader}.tmp.$$"
  if ! cat "$dir/ape" > "$tmp"; then
    echo "scriptorium : impossible d'installer le chargeur." >&2
    rm -f "$tmp"
    exit 1
  fi
  if ! chmod +x "$tmp"; then
    echo "scriptorium : impossible de rendre le chargeur exécutable." >&2
    rm -f "$tmp"
    exit 1
  fi
  if ! mv "$tmp" "$loader"; then
    echo "scriptorium : impossible d'installer le chargeur." >&2
    rm -f "$tmp"
    exit 1
  fi
fi
exec "$loader" "$dir/scriptorium.com" "$@"
SCRIPTORIUM_LAUNCHER

sed "s/__APE_VERSION__/${ape_version}/" "$work/scriptorium-macos-arm64/scriptorium" > "$work/scriptorium-macos-arm64/scriptorium.nouveau"
mv "$work/scriptorium-macos-arm64/scriptorium.nouveau" "$work/scriptorium-macos-arm64/scriptorium"
chmod +x "$work/scriptorium-macos-arm64/scriptorium" "$work/scriptorium-macos-arm64/ape"

mkdir -p "$(dirname "$output")"
tar -czf "$output" -C "$work" scriptorium-macos-arm64

echo "archive-macos-arm : archive produite : $output"
