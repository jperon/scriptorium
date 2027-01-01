#!/usr/bin/env bash
# Compile git, curl, mbedtls et zlib avec cosmocc pour une architecture, et
# dépose git et git-remote-http ainsi que les licences dans SORTIE.
#
#   git.sh ARCH COSMOCC ZLIB MBEDTLS CURL GIT CORRECTIF SORTIE
#     ARCH      x86_64 ou aarch64
#     COSMOCC   dossier de la chaîne cosmocc 3.9.2
#     ZLIB      archive des sources de zlib
#     MBEDTLS   dossier des sources dépliées de mbedtls
#     CURL      archive des sources de curl
#     GIT       archive des sources de git 2.98.0
#     CORRECTIF correctif minimal appliqué à git avec « patch -p1 »
#     SORTIE    dossier recevant git, git-remote-http et licences/
#
# NIX_BUILD_CORES fixe le parallélisme de make (défaut 2).
set -euo pipefail

arch=$1 cosmocc=$2 zlib_archive=$3 mbedtls_sources=$4 curl_archive=$5
git_archive=$6 correctif=$7 sortie=$8

case "$arch" in
  x86_64 | aarch64) ;;
  *)
    echo "git.sh : architecture inconnue : $arch" >&2
    exit 2
    ;;
esac

emplois=${NIX_BUILD_CORES:-2}
ici=$(cd "$(dirname "$0")" && pwd)

# Comme la recette mise au point à la main : cosmocc en tête du PATH, pour
# <arch>-unknown-cosmo-cc, -ar et -strip. Il n'existe pas de ranlib par
# architecture : RANLIB=true.
export PATH="$cosmocc/bin:$PATH"
export CC="$arch-unknown-cosmo-cc"
export AR="$arch-unknown-cosmo-ar"
export STRIP="$arch-unknown-cosmo-strip"
export RANLIB=true

travail=$(mktemp -d)
trap 'rm -rf "$travail"' EXIT
pre="$travail/pre"
mkdir -p "$travail/src" "$pre/include" "$pre/lib"

# zlib.
mkdir "$travail/src/zlib"
tar -xf "$zlib_archive" -C "$travail/src/zlib" --strip-components=1
(
  cd "$travail/src/zlib"
  ./configure --static --prefix="$pre"
  make -j"$emplois" libz.a
  make install
)

# mbedtls.
mkdir "$travail/src/mbedtls"
cp -r --no-preserve=mode "$mbedtls_sources/." "$travail/src/mbedtls/"
make -C "$travail/src/mbedtls/library" -j"$emplois" CFLAGS=-Os static
cp -r "$travail/src/mbedtls/include/mbedtls" "$travail/src/mbedtls/include/psa" \
  "$pre/include/"
cp "$travail/src/mbedtls/library"/*.a "$pre/lib/"

# curl.
mkdir "$travail/src/curl"
tar -xf "$curl_archive" -C "$travail/src/curl" --strip-components=1
(
  cd "$travail/src/curl"
  # cosmocc 3.9.2 : PF_INET vaut 0 sous Windows au lieu de 2, tandis que
  # AF_INET vaut bien 2. curl compare la famille des adresses à PF_INET, ce
  # qui fait échouer toute seconde connexion au même hôte ; on utilise AF_INET.
  sed -i 's/\bPF_INET\b/AF_INET/g' \
    lib/vdns/dnscache.c lib/vdns/hostip4.c lib/vdns/hostip6.c lib/vdns/asyn-thrdd.c
  grep -q 'dns->addr, AF_INET)' lib/vdns/dnscache.c
  # --disable-threaded-resolver : pas de fil pour la résolution des noms.
  CFLAGS=-Os CPPFLAGS="-I$pre/include" LDFLAGS="-L$pre/lib" ./configure \
    --host="$arch-linux" --prefix="$pre" \
    --disable-shared --enable-static \
    --with-mbedtls="$pre" --with-zlib="$pre" \
    --without-libpsl --without-brotli --without-zstd --without-nghttp2 \
    --without-libidn2 --without-libssh2 \
    --without-ca-bundle --without-ca-path \
    --disable-ldap --disable-ldaps --disable-ftp --disable-file \
    --disable-dict --disable-telnet --disable-tftp --disable-pop3 \
    --disable-imap --disable-smb --disable-smtp --disable-gopher \
    --disable-mqtt --disable-rtsp --disable-ipfs --disable-docs \
    --disable-manual --disable-unix-sockets --disable-threaded-resolver
  make -C lib -j"$emplois"
  make -C lib install
  make -C include install
  make install-binSCRIPTS
)

# git : le préfixe /zip est celui qu'git utilisera dans l'APE, jamais le
# chemin du préfixe de travail.
mkdir "$travail/src/git"
tar -xf "$git_archive" -C "$travail/src/git" --strip-components=1
(
  cd "$travail/src/git"
  patch -p1 <"$correctif"
  # Sous Windows, fork() recopie le processus et échoue quand une adresse est
  # déjà prise ; posix_spawn() lance directement le programme.
  patch -p1 <"$ici/git-windows.patch"
  # Pas de NO_POLL : compat/poll/poll.c de git définirait un symbole global
  # poll avec les constantes de Linux, que curl, lié au même programme,
  # appellerait avec celles de Windows : attente sans fin.
  cat >config.mak <<EOF
CC = $arch-unknown-cosmo-cc
AR = $arch-unknown-cosmo-ar
CFLAGS = -Os -I$pre/include
LDFLAGS = -L$pre/lib
prefix = /zip
NO_RUST = 1
NO_PERL = 1
NO_PYTHON = 1
NO_TCLTK = 1
NO_GETTEXT = 1
NO_OPENSSL = 1
NO_EXPAT = 1
NO_ICONV = 1
NO_REGEX = 1
NO_PRECOMPILED_HEADER = 1
NO_INSTALL_HARDLINKS = 1
CSPRNG_METHOD = getrandom
SHELL_PATH = /bin/sh
FSMONITOR_DAEMON_BACKEND =
FSMONITOR_OS_SETTINGS =
CURL_CONFIG = $pre/bin/curl-config
HAVE_SYNC_FILE_RANGE =
CURL_LDFLAGS = -lcurl -lmbedtls -lmbedx509 -lmbedcrypto -lz
EOF
  # NO_PTHREADS en aarch64 seulement : corrige macOS ARM.
  if [ "$arch" = aarch64 ]; then echo "NO_PTHREADS = 1" >>config.mak; fi
  make -j"$emplois" git git-remote-http
)

mkdir -p "$sortie"
install -m755 "$travail/src/git/git" "$sortie/git"
install -m755 "$travail/src/git/git-remote-http" "$sortie/git-remote-http"

# Licences, prises dans les sources de chaque bibliothèque.
for n in git curl mbedtls zlib; do
  mkdir -p "$sortie/licences/$n"
done
install -m644 "$travail/src/git/COPYING" "$sortie/licences/git/COPYING"
install -m644 "$travail/src/curl/COPYING" "$sortie/licences/curl/COPYING"
install -m644 "$travail/src/mbedtls/LICENSE" "$sortie/licences/mbedtls/LICENSE"
install -m644 "$travail/src/zlib/LICENSE" "$sortie/licences/zlib/LICENSE"
