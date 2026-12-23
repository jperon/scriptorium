#!/usr/bin/env bash
# Ajoute le contenu de /zip à l'exécutable, de façon reproductible (ordre et
# dates fixes, sans attributs de fichiers).
#
#   emballer.sh NATIF CONTENU SORTIE
set -euo pipefail

natif=$1 contenu=$2 sortie=$(realpath -m "$3")
travail=$(mktemp -d)
trap 'rm -rf "$travail"' EXIT

cp -r --no-preserve=mode "$contenu/." "$travail/contenu"
TZ=UTC find "$travail/contenu" -exec touch -h -d '1980-01-02 00:00:00' {} +
install -D -m755 "$natif" "$sortie"
(cd "$travail/contenu" && find . -mindepth 1 | LC_ALL=C sort | TZ=UTC zip -q -X -9 "$sortie" -@)
