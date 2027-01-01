#!/usr/bin/env bash
# Compile les bibliothèques et les modules C de SILE en une archive unique.
#
# usage : bibliotheques.sh ARBRE COSMOCC SOURCES SORTIE
#   ARBRE    sources cosmopolitan (en-têtes, tlscc, fixupobj) ; rien n'y est écrit
#   COSMOCC  chaîne cosmocc 3.9.2
#   SOURCES  sources tierces dépliées (voir flake.nix)
#   SORTIE   reçoit obj/ et libscriptorium.a
# JOBS : compilations simultanées (défaut 2).
#
# Les objets sont compilés comme ceux de l'arbre (mêmes en-têtes, options
# d'ABI de build/config.mk, puis fixupobj) pour se lier à sa libc.
set -euo pipefail

racine="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
arbre="$(realpath "$1")"
cosmocc="$(realpath "$2")"
sources="$(realpath "$3")"
mkdir -p "$4/obj"
sortie="$(realpath "$4")"
rm -f "$sortie"/obj/*.o "$sortie/libscriptorium.a"
install -m644 "$sources/libpng/scripts/pnglibconf.h.prebuilt" "$sortie/obj/pnglibconf.h"

cd "$arbre"

arch=${ARCH:-x86_64}
# x18/x28 sont réservés par cosmopolitan en aarch64 ; tlscc est propre à
# x86_64 ; PNG_ARM_NEON_OPT=0 car les sources NEON de libpng ne sont pas compilées.
case "$arch" in
  x86_64) abi=(-mno-red-zone -mno-tls-direct-seg-refs) tlscc=(build/bootstrap/tlscc) ;;
  aarch64) abi=(-ffixed-x18 -ffixed-x28 -fsigned-char
    -DPNG_ARM_NEON_OPT=0) tlscc=() ;;
esac
base=(-O2 -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer "${abi[@]}"
  -fno-ident -fno-common -fno-gnu-unique
  -fno-semantic-interposition -ffunction-sections -fdata-sections
  -D_COSMO_SOURCE '-DMODE=""' -Wno-prio-ctor-dtor -nostdinc -iquote.
  -include libc/integral/normalize.inc)
c=(-std=gnu17)
cxx=(-std=gnu++17 -fno-exceptions -fno-rtti -isystem third_party/libcxx)
isystem=(-isystem libc/isystem)

: >"$sortie/obj/commandes"
# compiler NOM.o LANGAGE SOURCE [options…]
compiler() {
  local obj="$sortie/obj/$1" langage="$2" source="$3"
  shift 3
  local cmd
  if [ "$langage" = c ]; then
    cmd=("$cosmocc/bin/$arch-linux-cosmo-gcc" "${base[@]}" "${c[@]}")
  else
    cmd=("$cosmocc/bin/$arch-linux-cosmo-g++" "${base[@]}" "${cxx[@]}")
  fi
  printf '%q ' sh -c 'echo "  $1"; shift; "$@" && build/bootstrap/fixupobj "$0"' \
    "$obj" "$(basename "$obj")" "${tlscc[@]}" "${cmd[@]}" "$@" \
    "${isystem[@]}" -c -o "$obj" "$source" >>"$sortie/obj/commandes"
  printf '\n' >>"$sortie/obj/commandes"
}

lua=(-isystem third_party/lua)
zlib=(-isystem third_party/zlib)

# HarfBuzz : l'amalgamation du sous-ensembleur (qui instancie les polices
# variables) contient aussi tout le cœur de harfbuzz.cc.
compiler harfbuzz.o c++ "$sources/harfbuzz/src/harfbuzz-subset.cc" \
  -include cmath -DHB_NO_MT

texpdf="$sources/sile/libtexpdf"
opts_texpdf=(-I"$racine/cosmo/config/texpdf" -I"$texpdf" -I"$sources/libpng"
  -I"$sortie/obj" "${zlib[@]}")
for f in "$texpdf"/*.c; do
  # Options de libtexpdf/Makefile.am
  compiler "texpdf-$(basename "$f" .c).o" c "$f" \
    -DHAVE_CONFIG_H -DXETEX -DBUILDING_LIBTEXPDF "${opts_texpdf[@]}"
done

for n in png pngerror pngget pngmem pngpread pngread pngrio pngrtran pngrutil \
  pngset pngtrans pngwio pngwrite pngwtran pngwutil; do
  compiler "$n.o" c "$sources/libpng/$n.c" -I"$sources/libpng" \
    -I"$sortie/obj" "${zlib[@]}"
done

for n in xmlparse xmlrole xmltok random_getrandom xcs; do
  compiler "expat-$n.o" c "$sources/expat/lib/$n.c" \
    -I"$racine/cosmo/config/expat" -I"$sources/expat/lib"
done

# Modules C de SILE (justenough/Makefile.am). HAVE_HARFBUZZ_SUBSET : le
# configure le définit, les variations de polices n'étant pas désactivées.
je="$sources/sile/justenough"
for n in justenoughharfbuzz justenoughlibtexpdf imagebbox fontmetrics \
  hb-utils svg compat-5.3; do
  compiler "je-$n.o" c "$je/$n.c" -DHAVE_HARFBUZZ_SUBSET -I"$je" \
    -I"$sources/harfbuzz/src" "${opts_texpdf[@]}" "${lua[@]}"
done

for n in lpcap lpcode lpcset lpprint lptree lpvm; do
  compiler "lpeg-$n.o" c "$sources/lpeg/$n.c" "${lua[@]}"
done
# luaopen_utf8 est déjà la bibliothèque utf8 standard de Lua : on renomme.
compiler lutf8lib.o c "$sources/luautf8/lutf8lib.c" "${lua[@]}" \
  -Dluaopen_utf8=luaopen_luautf8
compiler lfs.o c "$sources/luafilesystem/src/lfs.c" "${lua[@]}"
compiler lxplib.o c "$sources/luaexpat/src/lxplib.c" "${lua[@]}" \
  -I"$racine/cosmo/config/expat" -I"$sources/expat/lib"
# Le zlib de l'arbre a remplacé z_off_t par int64_t dans ses prototypes.
# lua-zlib ouvre son luaL_Buffer puis empile des valeurs : sous Lua 5.4, le
# tampon doit rester au sommet, et une sortie plus longue que lui fait avorter
# l'exécutable (assertion de lauxlib.c). Ouvrir le tampon juste avant la boucle.
sed '/^static int lz_filter_impl/,/^}/{
  /^    luaL_buffinit(L, &buff);$/d
  s/^    do {$/    luaL_buffinit(L, \&buff);\n&/
}' "$sources/lua-zlib/lua_zlib.c" >"$sortie/obj/lua_zlib.c"
[ "$(grep -A1 '^    luaL_buffinit(L, &buff);$' "$sortie/obj/lua_zlib.c" | tail -1)" = '    do {' ]
compiler lua_zlib.o c "$sortie/obj/lua_zlib.c" "${lua[@]}" "${zlib[@]}" \
  -I"$sources/lua-zlib" -Dz_off_t=int64_t

xargs -d '\n' -P "${JOBS:-2}" -I{} bash -c '{}' <"$sortie/obj/commandes"
"$cosmocc/bin/$arch-linux-cosmo-ar" rcsD "$sortie/libscriptorium.a" "$sortie"/obj/*.o
