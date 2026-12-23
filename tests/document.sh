#!/usr/bin/env bash
# Une passe de « scriptorium.com sile » sur tests/document. Le moteur de rendu
# « direct » évite rsvg-convert : le test ne dépend d'aucun outil externe.
#
#   document.sh scriptorium.com DOSSIER_DOCUMENT DOSSIER_POLICES [SORTIE]
set -euo pipefail

exe=$(realpath "$1") document=$(realpath "$2") polices=$3 sortie=${4:-}

travail=$(mktemp -d)
trap 'rm -rf "$travail"' EXIT
cp --no-preserve=mode "$document/livre.sil" "$travail/"
mkdir "$travail/fonts"
find -L "$polices" -name 'LinLibertine_R*.otf' -exec cp --no-preserve=mode {} "$travail/fonts/" \;

# Un APE se lance par le shell.
(cd "$travail" && sh "$exe" sile livre.sil)

pdftotext "$travail/livre.pdf" - | grep -q 'ánimam meam'
pdffonts "$travail/livre.pdf" | grep -q 'LinLibertineO.*yes yes yes'
pdffonts "$travail/livre.pdf" | grep -q 'GabcMusic'

if [ -n "$sortie" ]; then
  mkdir -p "$sortie"
  cp "$travail/livre.pdf" "$sortie/"
fi
echo "document : réussi"
