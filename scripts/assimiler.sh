#!/usr/bin/env bash
# Assimile l'APE universel en binaires dédiés par plateforme.
#
#   assimiler.sh <scriptorium.com> <dossier>
#
# ASSIMILATE désigne l'exécutable assimilate de cosmocc 3.9.2.
set -euo pipefail
set -E
trap 'echo "assimiler : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -ne 2 ]; then
  echo "assimiler : usage : $0 <scriptorium.com> <dossier>" >&2
  exit 2
fi

exe=$1
out=$2

[ -e "$exe" ] || { echo "assimiler : exécutable introuvable : $exe" >&2; exit 2; }
: "${ASSIMILATE:?assimiler : variable ASSIMILATE requise (chemin de assimilate de cosmocc 3.9.2)}"
[ -e "$ASSIMILATE" ] || { echo "assimiler : assimilate introuvable : $ASSIMILATE" >&2; exit 2; }

mkdir -p "$out"

magique4() {
  od -An -N4 -tx1 "$1" | tr -d ' \n'
}

verifier_magique() {
  local fichier=$1 attendu=$2 obtenu
  obtenu=$(magique4 "$fichier")
  case "$attendu" in
    MZ) [ "${obtenu:0:4}" = "4d5a" ] ;;
    ELF) [ "$obtenu" = "7f454c46" ] ;;
    MACHO) [ "$obtenu" = "cffaedfe" ] ;;
    *) echo "assimiler : magique inconnu : $attendu" >&2; return 1 ;;
  esac || { echo "assimiler : nombre magique inattendu pour $fichier (obtenu $obtenu, attendu $attendu)" >&2; return 1; }
}

verifier_zip() {
  python3 -I - "$1" <<'PY'
import sys, zipfile
chemin = sys.argv[1]
archive = zipfile.ZipFile(chemin)
mauvais = archive.testzip()
if mauvais is not None:
    raise SystemExit("zip corrompu : " + str(mauvais))
if not archive.namelist():
    raise SystemExit("zip vide")
PY
}

# Copie à l'identique pour Windows (lu directement ; émulation x86_64 sous Windows ARM).
cp -f "$exe" "$out/scriptorium-windows-x86_64.exe"
chmod +x "$out/scriptorium-windows-x86_64.exe"

# Copie du binaire universel.
cp -f "$exe" "$out/scriptorium.com"
chmod +x "$out/scriptorium.com"

# Assimilations.
"$ASSIMILATE" -e -x -o "$out/scriptorium-linux-x86_64" "$exe"
"$ASSIMILATE" -e -a -o "$out/scriptorium-linux-arm64" "$exe"
"$ASSIMILATE" -m -x -o "$out/scriptorium-macos-x86_64" "$exe"
chmod +x "$out/scriptorium-linux-x86_64" "$out/scriptorium-linux-arm64" "$out/scriptorium-macos-x86_64"

# Contrôles.
verifier_magique "$out/scriptorium.com" MZ
verifier_magique "$out/scriptorium-windows-x86_64.exe" MZ
verifier_magique "$out/scriptorium-linux-x86_64" ELF
verifier_magique "$out/scriptorium-linux-arm64" ELF
verifier_magique "$out/scriptorium-macos-x86_64" MACHO

for f in "$out/scriptorium.com" "$out/scriptorium-windows-x86_64.exe" \
         "$out/scriptorium-linux-x86_64" "$out/scriptorium-linux-arm64" \
         "$out/scriptorium-macos-x86_64"; do
  verifier_zip "$f"
done

echo "assimiler : variantes produites dans $out"