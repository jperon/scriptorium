#!/bin/sh
# Contrôle permanent des noms globaux dans le code MoonScript.
# Usage : globales.sh RACINE_DU_DEPOT
racine=${1:-.}
cd "$racine" || exit 1

if ! command -v moonc >/dev/null 2>&1; then
  echo "moonc introuvable" >&2
  exit 1
fi
if ! command -v luacheck >/dev/null 2>&1; then
  echo "luacheck introuvable" >&2
  exit 1
fi

t=$(mktemp -d); r=0
for f in $(find lua -name '*.moon'); do
  mkdir -p "$t/$(dirname "$f")"
  moonc -o "$t/${f%.moon}.lua" "$f" >/dev/null 2>"$t/err" || { echo "COMPILATION $f"; cat "$t/err"; r=1; }
done

sortie=$(cd "$t" && luacheck --no-color --std lua54 --codes lua 2>&1)
code=$?
printf '%s\n' "$sortie" >&2
if ! printf '%s\n' "$sortie" | grep -q "Total:"; then
  echo "luacheck n'a pas produit de total" >&2
  r=1
fi
fichiers=$(printf '%s\n' "$sortie" | sed -n 's/.*in \([0-9][0-9]*\) files.*/\1/p')
if [ -z "$fichiers" ] || [ "$fichiers" = "0" ]; then
  echo "luacheck n'a annoncé aucun fichier" >&2
  r=1
fi

# Noms globaux autorisés (sortie de luacheck, vérifiés légitimes).
blanche="DecodeJson EncodeBase64 EncodeHex EncodeJson EncodeLua EscapeHtml EscapeParam Fetch GetBody GetHeader GetHostOs GetMethod GetParams GetPath SCRIPTORIUM_EXE SCRIPTORIUM_WEB LaunchBrowser Log ParseIp ProgramAddr ProgramBrand ProgramMaxPayloadSize ProgramPort ProgramTimeout SU SILE SetHeader SetStatus Sha1 Sha256 Write kLogError kLogWarn lfs loadstring unix unpack"

noms=$(printf '%s\n' "$sortie" | grep -E 'W1' | grep "variable '" | sed "s/.*variable '//;s/'.*//" | sort -u)
inconnus=""
for n in $noms; do
  case " $blanche " in
    *" $n "*) ;;
    *) inconnus="$inconnus $n" ;;
  esac
done
if [ -n "$inconnus" ]; then
  echo "NOMS GLOBAUX NON AUTORISÉS :$inconnus" >&2
  r=1
fi

rm -rf "$t"
exit $r
