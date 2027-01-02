#!/usr/bin/env bash
# Assemble le contenu de /zip : code Scriptorium, SILE, sile-gabc,
# gabc-engine, scripts web et polices des documents (aucune donnée, aucun
# profil). Le modèle de document externe n'est pas embarqué : il est lu au
# runtime.
#
#   assembler.sh DEST LUA SILE LUAENV SILE_GABC LICENCES VERSION REV SILE_LILYPOND EDITEUR APERCU WORKER CONFORT [AIDE] [POLICES] [GIT]
#
# Demande moonc. VERSION : version de SILE ; REV : révision de sile-gabc
# (consignées dans les documents écrits). LUA : dossier lua/ de ce dépôt ;
# SILE : share/sile du paquet sile ; LUAENV : share/lua/5.1 de son
# environnement Lua ; SILE_GABC : sources de sile-gabc ; LICENCES : dossier des
# licences embarquées ; SILE_LILYPOND : sources de sile-lilypond ; EDITEUR :
# editeur.js minifié (CodeMirror empaqueté par la dérivation editeur), servi à
# /editeur.js ; APERCU, WORKER : apercu.js et pdf.worker.js (PDF.js) servis à
# /apercu.js et /pdf.worker.js ; CONFORT : confort.js (page d'un document à
# modèle), servi à /confort.js ; AIDE : images du guide d'aide, servies à
# /aide/ ; POLICES : les cinq fichiers de polices livrés dans
# /zip/sile/polices/ ; GIT : dossier de la dérivation git, facultatif ;
# s'il est donné, git et git-remote-http sont installés dans /zip/git/
# (sans git-remote-https, que depot_git recopie depuis git-remote-http),
# avec share/ca-bundle.crt, et ses licences dans /zip/LICENCES/git/.
set -euo pipefail

dest=$1 notre=$2 sile=$3 luaenv=$4 gabc=$5 licences=$6
version_sile=$7 rev_gabc=$8 lilypond=${9} editeur=${10} apercu=${11} worker=${12} confort=${13}
aide=${14:-}
polices=${15:-}
git=${16:-}

mkdir -p "$dest/.lua" "$dest/sile/packages/gabc" "$dest/sile/vendor/gabc"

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

# Versions consignées dans les documents écrits.
printf 'return { sile = "%s", sile_gabc_rev = "%s" }\n' "$version_sile" "$rev_gabc" \
  >"$dest/.lua/scriptorium/versions.lua"

cp -r --no-preserve=mode "$licences" "$dest/LICENCES"

# git portable embarqué dans /zip/git/ (voir lua/scriptorium/depot_git.moon).
if [ -n "$git" ] && [ -d "$git" ]; then
  install -D -m755 "$git/libexec/git-core/git" "$dest/git/libexec/git-core/git"
  install -D -m755 "$git/libexec/git-core/git-remote-http" \
    "$dest/git/libexec/git-core/git-remote-http"
  install -D -m644 "$git/share/ca-bundle.crt" "$dest/git/share/ca-bundle.crt"
  mkdir -p "$dest/LICENCES/git"
  cp -r --no-preserve=mode "$git/licences/." "$dest/LICENCES/git/"
fi
