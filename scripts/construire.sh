#!/usr/bin/env bash
# Itération rapide hors de « nix build », à lancer depuis « nix develop » :
# compile scriptorium.com dans un arbre cosmopolitan de travail
# (externe/cosmopolitan, ignoré par git), sans recompiler ce qui l'est déjà.
# Résultat : build/scriptorium.com (natif et contenu Lua de /zip).
# JOBS : compilations simultanées (2 par défaut).
set -euo pipefail

cd "$(dirname "$0")/.."
: "${SCRIPTORIUM_ARBRE:?à lancer depuis « nix develop »}"
: "${SCRIPTORIUM_COSMOCC:?}" "${SCRIPTORIUM_SOURCES:?}" "${SCRIPTORIUM_SCORETK:?}"
jobs=${JOBS:-2}
travail=${TRAVAIL:-externe/cosmopolitan}

if [ ! -d "$travail" ]; then
  mkdir -p "$(dirname "$travail")"
  # cp -a garde les dates : make ne recompile pas l'arbre copié du store.
  cp -a "$SCRIPTORIUM_ARBRE" "$travail"
  chmod -R u+w "$travail"
fi

bibliotheque=build/lib/libscriptorium.a
if [ ! -f "$bibliotheque" ] ||
  [ -n "$(find cosmo/config scripts/bibliotheques.sh -newer "$bibliotheque")" ]; then
  JOBS=$jobs bash scripts/bibliotheques.sh \
    "$travail" "$SCRIPTORIUM_COSMOCC" "$SCRIPTORIUM_SOURCES" build/lib
fi

# Arbre de travail préparé à la main : le Makefile doit inclure notre BUILD.mk.
grep -q '^-include tool/scriptorium/BUILD.mk$' "$travail/Makefile" ||
  sed -i 's|^include tool/net/BUILD.mk$|&\n-include tool/scriptorium/BUILD.mk|' "$travail/Makefile"

mkdir -p "$travail/tool/scriptorium.tmp/lib"
# -p : une date inchangée évite une recompilation.
cp -p cosmo/BUILD.mk cosmo/scriptorium.c cosmo/coeurs.c "$travail/tool/scriptorium.tmp/"
cp -p "$bibliotheque" "$travail/tool/scriptorium.tmp/lib/"
# Le module Lua de scoretk ; la bibliothèque Rust vient de Nix (le devShell la
# reconstruit quand cosmo/scoretk change).
cp -p cosmo/scoretk/module.c "$travail/tool/scriptorium.tmp/scoretk.c"
cp -p cosmo/scoretk/emutls.c "$travail/tool/scriptorium.tmp/"
cp -p "$SCRIPTORIUM_SCORETK/libscoretk.a" "$travail/tool/scriptorium.tmp/lib/"
rm -rf "$travail/tool/scriptorium"
mv "$travail/tool/scriptorium.tmp" "$travail/tool/scriptorium"

make -C "$travail" -j"$jobs" m= o//tool/scriptorium/scriptorium
rm -rf build/contenu
bash scripts/assembler.sh build/contenu lua \
  "$SCRIPTORIUM_SILE" "$SCRIPTORIUM_LUAENV" "$SCRIPTORIUM_SILE_GABC" "$SCRIPTORIUM_PAQUET" \
  "$SCRIPTORIUM_LICENCES" "$SCRIPTORIUM_SILE_VERSION" "$SCRIPTORIUM_SILE_GABC_REV" \
  "$SCRIPTORIUM_SILE_LILYPOND"
bash scripts/emballer.sh "$travail/o/tool/scriptorium/scriptorium" build/contenu build/scriptorium.com
ls -l build/scriptorium.com
