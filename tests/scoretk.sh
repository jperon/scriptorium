#!/usr/bin/env bash
# Le module scoretk de scriptorium.com contre le programme scoretk des mêmes
# sources : mêmes sorties, messages et codes sur le corpus de scoretk.
#
#   scoretk.sh scriptorium.com SCORETK_PROGRAMME CORPUS [SORTIE]
set -euo pipefail
export LC_ALL=C

exe=$(realpath "$1") programme=$(realpath "$2") corpus=$(realpath "$3") sortie=${4:-}
ici=$(realpath "$(dirname "${BASH_SOURCE[0]}")")
travail=$(mktemp -d)
trap 'rm -rf "$travail"' EXIT
mkdir "$travail/module" "$travail/programme"

# Les formats que sile-lilypond fait convertir ; vers « ly », son seul usage,
# et vers MusicXML, pour l'écrivain le plus long.
# S'y ajoutent des entrées refusées : vides, et du texte sans rapport.
mkdir "$travail/abimees"
for e in abc mei mid mscx mscz musicxml mxl; do
  : > "$travail/abimees/vide.$e"
  echo '<a>pas une partition' > "$travail/abimees/autre.$e"
done

n=0
while IFS= read -r f; do
  case ${f##*.} in
    abc) de=abc ;;
    mei) de=mei ;;
    mid | midi) de=midi ;;
    mscx) de=mscx ;;
    mscz) de=mscz ;;
    musicxml | xml) de=musicxml ;;
    mxl) de=mxl ;;
    *) continue ;;
  esac
  for vers in ly musicxml; do
    n=$((n + 1))
    echo "$n $de $vers $f"
  done
done < <(find "$corpus" "$travail/abimees" -type f | sort) > "$travail/liste"
[ "$n" -gt 0 ]

scoretk_lua="$ici/scoretk.lua"
if [ -f "$ici/scoretk.moon" ]; then
  moonc -o "$travail/scoretk.lua" "$ici/scoretk.moon"
  scoretk_lua="$travail/scoretk.lua"
fi
/bin/sh "$exe" -i "$scoretk_lua" "$travail/liste" "$travail/module"

echecs=0
while read -r i de vers f; do
  base=$travail/programme/$i
  code=0
  "$programme" "$f" --from "$de" --to "$vers" -o "$base.sortie" 2> "$base.message" || code=$?
  printf %s "$code" > "$base.code"
  [ -e "$base.sortie" ] || : > "$base.sortie"
  [ "$code" = 0 ] || echecs=$((echecs + 1))
done < "$travail/liste"

diff -rq "$travail/programme" "$travail/module" || {
  echo "scoretk : le module diffère du programme (voir la liste des cas)"
  exit 1
}
bilan="scoretk : $n conversions identiques, dont $echecs échecs"
echo "$bilan"
if [ -n "$sortie" ]; then
  mkdir -p "$sortie"
  echo "$bilan" > "$sortie/bilan"
fi
