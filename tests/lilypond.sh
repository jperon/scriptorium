#!/usr/bin/env bash
# sile-lilypond dans scriptorium.com, avec le LilyPond de l'hôte : même rendu que
# le SILE ordinaire, document mixte, « grave », erreurs.
#
#   lilypond.sh scriptorium.com SILE_LILYPOND SILE POLICES_LILYPOND.conf
#               POLICES_DEMO POLICES_LIBERTINE POLICES_GARAMOND SCORETK [SORTIE]
#
# SCORETK : le programme scoretk, pour le seul SILE ordinaire (et le cas d'un
# « converter » nommé) ; scriptorium.com tourne sans lui.
#
# POLICES_LILYPOND.conf : la configuration fontconfig « de l'hôte » (celle de
# LilyPond et du SILE ordinaire), sans EB Garamond. POLICES_DEMO : les polices
# par défaut de SILE (Gentium Plus, Hack). Demande lilypond et pdftoppm.
set -euo pipefail

exe=$(realpath "$1") paquet=$(realpath "$2") sile=$3 hote=$(realpath "$4")
demo=$5 libertine=$6 garamond=$7 scoretk=$(realpath "$8") sortie=${9:-}
! command -v scoretk > /dev/null || { echo "lilypond : scoretk est dans le PATH"; exit 1; }
ici=$(realpath "$(dirname "${BASH_SOURCE[0]}")")
export FONTCONFIG_FILE=$hote

travail=$(mktemp -d)
trap 'rm -rf "$travail"' EXIT

echouer () {
  cat "$travail/journal"
  echo "lilypond : $*"
  exit 1
}

# attendre CODE COMMANDE... : lance, vérifie le code de sortie.
attendre () {
  local code=$1 rc=0
  shift
  "$@" > "$travail/journal" 2>&1 || rc=$?
  [ "$rc" = "$code" ] || echouer "$* : code $rc (attendu $code)"
}
dire () { grep -q -- "$1" "$travail/journal" || echouer "message attendu : $1"; }
# Sans lilypond ni rien d'autre ; un APE se lance par le shell.
nu () { env PATH=/nulle-part /bin/sh "$exe" "$@"; }
scriptorium () { /bin/sh "$exe" "$@"; }
polices () { pdffonts "$1" | awk 'NR > 2 { sub(/^[A-Z]+\+/, "", $1); print $1 }' | sort; }

# 1. examples/demo.sil entier, « D'autres formats » compris.
ref=$travail/demo
mkdir -p "$ref/fonts"
cp -r --no-preserve=mode "$paquet/examples" "$paquet/packages" "$ref/"
cp --no-preserve=mode "$ref/examples/demo.sil" "$ref/demo.sil"
grep -q '^\\musicfile.*melodie\.musicxml' "$ref/demo.sil" ||
  { echo "lilypond : la démo n'a plus d'autres formats"; exit 1; }
find -L "$demo" -name '*.ttf' -exec cp --no-preserve=mode {} "$ref/fonts/" \;
cd "$ref"
attendre 0 env SILE_PATH="$ref" PATH="$(dirname "$scoretk"):$PATH" "$sile" -o ref.pdf demo.sil
rm -r tmp-ly
attendre 0 scriptorium sile -o com.pdf demo.sil
for f in ref com; do pdftoppm -r 100 "$f.pdf" "page-$f"; done
[ "$(ls page-ref*)" != "" ] && [ "$(ls page-ref* | wc -l)" = "$(ls page-com* | wc -l)" ] ||
  echouer "nombre de pages différent"
for p in page-ref*; do
  cmp "$p" "page-com${p#page-ref}" || echouer "rendu différent : $p"
done
[ "$(polices ref.pdf)" = "$(polices com.pdf)" ] || echouer "polices différentes"

# 2. Texte, \gabc, LilyPond en bloc, en ligne et en fichier.
doc=$travail/mixte
mkdir -p "$doc/fonts"
cp --no-preserve=mode "$ici/lilypond/mixte.sil" "$doc/"
cp --no-preserve=mode "$paquet/examples/air.ly" "$doc/"
find -L "$libertine" -name 'LinLibertine_R*.otf' -exec cp --no-preserve=mode {} "$doc/fonts/" \;
find -L "$garamond" -name 'EBGaramond12-Regular.otf' -exec cp --no-preserve=mode {} "$doc/fonts/" \;
cd "$doc"
attendre 0 scriptorium sile mixte.sil
polices mixte.pdf > noms
for p in GabcMusic LinLibertine Emmentaler TeXGyreSchola EBGaramond; do
  grep -q "$p" noms || echouer "police absente : $p"
done

# 3. « grave » : LilyPond ne reçoit pas la configuration de polices imposée au
# document, mais celle de l'hôte plus les polices du document.
mkdir "$travail/bin"
cat > "$travail/bin/lilypond" <<FIN
#!/bin/sh
echo "XDG_CONFIG_HOME=\${XDG_CONFIG_HOME-}" >> "$travail/environnement"
cat "\${FONTCONFIG_FILE-/dev/null}" >> "$travail/environnement"
exec "$(command -v lilypond)" "\$@"
FIN
chmod +x "$travail/bin/lilypond"
printf '<?xml version="1.0"?>\n<fontconfig><dir prefix="relative">fonts</dir></fontconfig>\n' > fonts.conf
rm -r tmp-ly mixte.pdf
# Sans le paquet scriptorium, « grave » n'atteint pas de point fixe (pas de
# livre.aux) : code 1, mais les passes ont lieu.
attendre 1 env PATH="$travail/bin:$PATH" /bin/sh "$exe" grave mixte.sil
dire 'pas de point fixe'
[ -s "$travail/environnement" ] || echouer "lilypond non relayé"
! grep -q "$doc/fonts.conf\|$doc/\.config" "$travail/environnement" ||
  echouer "environnement du document transmis à LilyPond"
# « grave » a remplacé la FONTCONFIG_FILE de l'hôte : sa configuration par
# défaut, absente du bac à sable, est la base des polices ajoutées.
[ ! -e /etc/fonts/fonts.conf ] ||
  grep -q "<dir>$doc/fonts</dir>" "$travail/environnement" || echouer "polices du document non ajoutées"
rm fonts.conf

# 4. Erreurs.
entete=('\use[module=packages.lilypond]' '\font[family=Linux Libertine O]')
# sil FICHIER LIGNE... : les lignes sont écrites telles quelles après l'en-tête.
sil () { printf '%s\n' "${entete[@]}" "${@:2}" > "$1"; }
sil faute.sil '\lilypond{\nimporte \{ c }'
attendre 1 scriptorium sile faute.sil
dire 'LilyPond compilation failed'
[ ! -e faute.pdf ] || echouer "PDF laissé après une faute LilyPond"

# Partitions en cache : aucun programme n'est nécessaire.
sil cache.sil '\lilypond{c d}'
attendre 0 scriptorium sile cache.sil
attendre 0 nu sile cache.sil

sil absent.sil 'Un.\par\eject' 'Deux.\par\eject' '\lilypond[showfailed=true]{e f}'
attendre 1 nu sile absent.sil
dire 'programme « lilypond » introuvable'
[ ! -e absent.pdf ] || echouer "PDF tronqué laissé"

# Conversion par la bibliothèque liée : sans scoretk, puis sans rien du tout
# jusqu'à la gravure.
sil abc.sil '\abc{C D E}'
attendre 1 nu sile abc.sil
dire 'programme « lilypond » introuvable'
attendre 0 scriptorium sile abc.sil

printf 'pas une partition\n' > casse.musicxml
sil casse.sil '\musicfile{casse.musicxml}'
attendre 1 scriptorium sile casse.sil
dire 'Music conversion failed'
dire 'scoretk : .*conv-.*\.musicxml : '
[ ! -e casse.pdf ] || echouer "PDF laissé après une conversion fautive"

# Un « converter » nommé reste un programme externe.
rm -rf tmp-ly
sil autre.sil '\abc[converter=scoretk-absent]{D E F}'
attendre 1 scriptorium sile autre.sil
dire 'programme « scoretk-absent » introuvable'
sil nomme.sil "\\abc[converter=$travail/bin/mon-scoretk]{D E F}"
printf '#!/bin/sh\necho "$@" >> "%s"\nexec "%s" "$@"\n' "$travail/appels" "$scoretk" \
  > "$travail/bin/mon-scoretk"
chmod +x "$travail/bin/mon-scoretk"
attendre 0 scriptorium sile nomme.sil
grep -q -- '--from abc --to ly' "$travail/appels" || echouer "programme nommé non lancé"

if [ -n "$sortie" ]; then
  mkdir -p "$sortie"
  cp "$ref/com.pdf" "$sortie/demo.pdf"
  cp "$doc/mixte.pdf" "$sortie/"
fi
echo "lilypond : réussi"
