#!/bin/sh
# Contrôle permanent des noms globaux dans le code MoonScript.
# Usage : globales.sh RACINE_DU_DEPOT
racine=${1:-.}
cd "$racine/lua/scriptorium" || exit 1
t=$(mktemp -d); r=0
for f in $(find . -name '*.moon'); do
  mkdir -p "$t/$(dirname "$f")"
  moonc -o "$t/${f%.moon}.lua" "$f" >/dev/null 2>"$t/err" || { echo "COMPILATION $f"; cat "$t/err"; r=1; }
done
# Noms globaux autorisés (sortie de luacheck, vérifiés légitimes).
blanche="DecodeJson EncodeHex EncodeJson EncodeLua EscapeHtml EscapeParam GetBody GetHeader GetMethod GetParams GetPath SCRIPTORIUM_EXE LaunchBrowser Log ParseIp ProgramAddr ProgramBrand ProgramMaxPayloadSize ProgramPort ProgramTimeout SU SILE SetHeader SetStatus Sha1 Sha256 Write scriptorium kLogError lfs loadstring unix unpack"
noms=$(cd "$t" && luacheck --no-color --std lua54 --codes . 2>&1 | grep -E 'W1' | grep "variable '" | sed "s/.*variable '//;s/'.*//" | sort -u)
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