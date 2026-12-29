#!/usr/bin/env bash
# Assemble le contenu de /zip : code Lua, scripts web et polices des
# documents (aucune donnée, aucun profil).
#
#   assembler.sh DEST LUA SILE LUAENV SILE_GABC SCRIPTORIUM LICENCES VERSION REV SILE_LILYPOND EDITEUR APERCU WORKER CONFORT [AIDE] [POLICES]
#
# Demande moonc (générateur de document de scriptorium). VERSION : version de
# SILE ; REV : révision de sile-gabc (consignées dans les documents écrits).
# LUA : dossier lua/ de ce dépôt ; SILE : share/sile du paquet sile ;
# LUAENV : share/lua/5.1 de son environnement Lua ; SILE_GABC, SCRIPTORIUM :
# sources de ces deux dépôts ; LICENCES : dossier des licences embarquées ;
# SILE_LILYPOND : sources de sile-lilypond ; EDITEUR : editeur.js minifié
# (CodeMirror empaqueté par la dérivation editeur), servi à /editeur.js ;
# APERCU, WORKER : apercu.js et pdf.worker.js (PDF.js) servis à /apercu.js et
# /pdf.worker.js ; CONFORT : confort.js (page d'un document à modèle), servi à /confort.js ;
# AIDE : images du guide d'aide, servies à /aide/ ; POLICES : les cinq
# fichiers de polices livrés dans /zip/sile/polices/.
set -euo pipefail

dest=$1 notre=$2 sile=$3 luaenv=$4 gabc=$5 scriptorium=$6 licences=$7
version_sile=$8 rev_gabc=$9 lilypond=${10} editeur=${11} apercu=${12} worker=${13} confort=${14}
aide=${15:-}
polices=${16:-}

mkdir -p "$dest/.lua" "$dest/sile/packages/gabc" "$dest/sile/vendor/gabc" "$dest/sile/packages/scriptorium"

# Nos cales.
cp -r --no-preserve=mode "$notre/." "$dest/.lua/"

# Modules MoonScript : compilés en place, le .moon ne va pas dans /zip.
while IFS= read -r src; do
  moonc -o "${src%.moon}.lua" "$src"
  rm "$src"
done < <(find "$dest/.lua" -name '*.moon' | sort)

# Fermeture Lua de SILE (relevée par package.loaded sur une gravure).
for m in pl cassowary cldr fluent vstruct lxp; do
  cp -rL --no-preserve=mode "$luaenv/$m" "$dest/.lua/"
done
cp -L --no-preserve=mode "$luaenv/loadkit.lua" "$luaenv/epnf.lua" "$luaenv/re.lua" "$dest/.lua/"

for d in classes core inputters languages lua-libraries outputters packages pagebuilders shapers types typesetters; do
  cp -rL --no-preserve=mode "$sile/$d" "$dest/sile/"
done

# sile-gabc, comme l'installPhase de son flake.
cp -r --no-preserve=mode "$gabc/packages/gabc/." "$dest/sile/packages/gabc/"
(cd "$gabc/vendor/gabc" && find . -maxdepth 1 -name '*.lua' && find ./exsurge -name '*.lua') |
  while read -r f; do
    install -D -m644 "$gabc/vendor/gabc/$f" "$dest/sile/vendor/gabc/$f"
  done
install -m644 "$gabc/vendor/gabc/LICENSE" "$gabc/vendor/gabc/LICENSE-OFL.txt" \
  "$gabc/vendor/gabc/README.md" "$dest/sile/vendor/gabc/"

cp --no-preserve=mode "$scriptorium"/sile/packages/scriptorium/*.lua \
  "$scriptorium"/sile/packages/scriptorium/grave "$dest/sile/packages/scriptorium/"

# /.init.lua à la racine (le serveur web).
mv "$dest/.lua/web-init.lua" "$dest/.init.lua"

# sile-lilypond (LilyPond lui-même reste un programme de l'hôte).
install -D -m644 "$lilypond/packages/lilypond/init.lua" "$dest/sile/packages/lilypond/init.lua"

# Éditeur de la page d'un document libre et afficheur PDF (sans accès réseau).
install -m644 "$editeur" "$dest/editeur.js"
install -m644 "$apercu" "$dest/apercu.js"
install -m644 "$worker" "$dest/pdf.worker.js"
install -m644 "$confort" "$dest/confort.js"

# Images du guide d'aide (liste blanche dans lua/scriptorium/web/aide.moon).
if [ -n "$aide" ] && [ -d "$aide" ]; then
  mkdir -p "$dest/aide"
  cp -r --no-preserve=mode "$aide/." "$dest/aide/"
fi

# Polices des documents, livrées dans /zip/sile/polices/.
if [ -n "$polices" ] && [ -d "$polices" ]; then
  mkdir -p "$dest/sile/polices"
  cp -r --no-preserve=mode "$polices/." "$dest/sile/polices/"
fi

# Générateur de document : les modules MoonScript de scriptorium.
for m in livre liturgie psaume latin-psaume gabc_cache contexte; do
  moonc -o "$dest/.lua/$m.lua" "$scriptorium/src/$m.moon"
done
printf 'return { sile = "%s", sile_gabc_rev = "%s" }\n' "$version_sile" "$rev_gabc" \
  >"$dest/.lua/scriptorium/versions.lua"

cp -r --no-preserve=mode "$licences" "$dest/LICENCES"
