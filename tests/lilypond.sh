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

# Gravure de secours quand le programme « lilypond » est introuvable.
repli=$travail/repli
mkdir -p "$repli/fonts"
cp -r --no-preserve=mode "$doc/fonts/." "$repli/fonts/"
cd "$repli"

cat > enligne.sil <<'FIN'
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt]
Ad te \lilypond{\relative c' { c4 d e f g a b c }}.
FIN

cat > bloc.sil <<'FIN'
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt]
\begin{lilypond}
\relative c' { c4 d e f g a b c | c4 d e f g a b c | \break
  c4 d e f g a b c | c4 d e f g a b c | }
\end{lilypond}
FIN

cat > ragged.sil <<'FIN'
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt]
\begin[ragged-right=true]{lilypond}
\relative c' { c4 d e f g a b c | c4 d e f g a b c | \break
  c4 d e f g a b c | c4 d e f g a b c | }
\end{lilypond}
FIN

cat > inclus.sil <<'FIN'
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt]
\lilypondfile{inclus.ly}
FIN
cat > inclus.ly <<'FIN'
\version "2.24.0"
\include "motif.ily"
\score { \new Staff \motif \layout { } }
FIN
cat > motif.ily <<'FIN'
motif = \relative c' { c4 d e f g a b c }
FIN

cat > abc.sil <<'FIN'
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt]
\abc{C D E F G A B c}
FIN

cat > full.sil <<'FIN'
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt]
\begin[fullpage=true,paperwidth=12cm,paperheight=8cm,extra-top-margin=0.5cm]{lilypond}
\relative c' { c4 d e f g a b c | c4 d e f g a b c | c4 d e f g a b c | c4 d e f g a b c |
  c4 d e f g a b c | c4 d e f g a b c | c4 d e f g a b c | c4 d e f g a b c |
  c4 d e f g a b c | c4 d e f g a b c | c4 d e f g a b c | c4 d e f g a b c |
  c4 d e f g a b c | c4 d e f g a b c | c4 d e f g a b c | c4 d e f g a b c }
\end{lilypond}
FIN

cat > titre.ly <<'FIN'
\version "2.24.0"
\header { title = "Petite mélodie" composer = "scriptorium" }
\score { \new Staff \relative c' { c4 d e f g a b c } \layout { } }
FIN
cat > titre.sil <<'FIN'
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt]
\lilypondfile{titre.ly}
FIN

cat > options.sil <<'FIN'
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt]
\begin[noclef=true,notimesig=true,nostaffsymbol=true,notiming=true,system-count=2]{lilypond}
\relative c' { c4 d e f g a b c }
\end{lilypond}
\lilypond[rmfamily=Linux Libertine O]{\relative c' { c4 d e f }}
FIN

cat > omis.sil <<'FIN'
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt]
\lilypond{\relative c' { \grace c8 d4 \trill e f }}
FIN

printf 'pas une partition\n' > invalide.ly
cat > refus.sil <<'FIN'
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt]
\lilypondfile{invalide.ly}
FIN
cat > refus-souple.sil <<'FIN'
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt]
Texte.
\lilypondfile[showfailed=true]{invalide.ly}
FIN

pdfs_cas () {
  find "$1/tmp-ly" -maxdepth 1 -type f -name '*-[0-9]*.pdf' 2>/dev/null | LC_ALL=C sort -V
}
largeur_pdf () { pdfinfo "$1" | awk '/^Page size:/ {print $3}'; }
hauteur_pdf () { pdfinfo "$1" | awk '/^Page size:/ {print $5}'; }
# Encre du cadre de titre sur l'image (300 ppp) : rend le centre du titre, le
# bord droit du compositeur et la largeur de l'image, en points. Le titre et le
# compositeur sont les deux bandes d'encre séparées verticalement.
mesurer_titre () {
  local pdf=$1 base=$2 w h entete
  pdftoppm -r 300 -gray -singlefile "$pdf" "$base"
  w=$(head -n 2 "$base.pgm" | tail -n 1 | awk '{print $1}')
  h=$(head -n 2 "$base.pgm" | tail -n 1 | awk '{print $2}')
  entete=$(head -n 3 "$base.pgm" | wc -c)
  tail -c +$((entete + 1)) "$base.pgm" | od -An -v -tu1 |
    awk -v w="$w" -v h="$h" '
      {
        for (i = 1; i <= NF; i++) {
          v = $i
          y = int(n / w); x = n % w; n++
          if (v < 250) {
            if (!(y in minx) || x < minx[y]) minx[y] = x
            if (!(y in maxx) || x > maxx[y]) maxx[y] = x
          }
        }
      }
      END {
        gap = int(h / 10); if (gap < 2) gap = 2
        bandes = 0; dernier = -1000
        for (y = 0; y < h; y++) if (y in minx) {
          if (bandes == 0 || y - dernier > gap) {
            bandes++
            bmin[bandes] = minx[y]; bmax[bandes] = maxx[y]
          } else {
            if (minx[y] < bmin[bandes]) bmin[bandes] = minx[y]
            if (maxx[y] > bmax[bandes]) bmax[bandes] = maxx[y]
          }
          dernier = y
        }
        if (bandes < 2) {
          print "moins de deux bandes d encre" > "/dev/stderr"
          exit 1
        }
        printf "%.4f %.4f %.4f\n",
          (bmin[1] + bmax[1]) / 2 * 72 / 300,
          bmax[bandes] * 72 / 300,
          w * 72 / 300
      }'
}
largeurs_cas () {
  local f
  for f in $(pdfs_cas "$1"); do largeur_pdf "$f"; done
}
preparer_cas () {
  local nom=$1
  shift
  rm -rf "$repli/$nom" "$repli/$nom-ref"
  for d in "$repli/$nom" "$repli/$nom-ref"; do
    mkdir -p "$d/fonts"
    cp -r --no-preserve=mode "$repli/fonts/." "$d/fonts/"
    cp "$@" "$d/"
  done
}
reference () {
  local nom=$1
  shift
  (cd "$repli/$nom-ref" && attendre 0 scriptorium sile "$@")
}
repli_cas () {
  local nom=$1 doc=$2
  (cd "$repli/$nom" && attendre 0 nu sile "$doc")
}
verifier_repli () {
  local nom=$1 dossier=$2
  grep -q 'LilyPond introuvable' "$travail/journal" ||
    echouer "$nom : avertissement LilyPond introuvable absent"
  grep -q 'gravées par scoretk' "$travail/journal" ||
    echouer "$nom : avertissement sans scoretk"
  [ "$(grep -c 'LilyPond introuvable' "$travail/journal")" = 1 ] ||
    echouer "$nom : avertissement LilyPond introuvable répété ou absent"
  [ "$(find "$dossier/tmp-ly" -maxdepth 1 -type f -name '*.files' | wc -l)" = 0 ] ||
    echouer "$nom : un manifeste .files a été écrit par scoretk"
}
verifier_largeur () {
  local nom=$1 r=$2 f=$3 tol=${4:-}
  if [ -z "$tol" ]; then
    tol=$(awk -v r="$r" 'BEGIN { t = r * 0.01; if (t < 1.8) t = 1.8; print t }')
  fi
  awk -v r="$r" -v f="$f" -v tol="$tol" 'BEGIN { d = r - f; if (d < 0) d = -d;
    exit !(d <= tol) }' ||
    echouer "$nom : largeur $f, référence LilyPond $r (tolérance $tol)"
}
verifier_hauteur () {
  awk -v r="$2" -v f="$3" 'BEGIN { d = r - f; if (d < 0) d = -d; exit !(d <= 0.5) }' ||
    echouer "$1 : hauteur $3, référence LilyPond $2"
}
comparer_pdfs () {
  local nom=$1 ref=$2 fb=$3 tol=${4:-} nref nfb i=1 lr lf
  nref=$(pdfs_cas "$ref" | wc -l)
  nfb=$(pdfs_cas "$fb" | wc -l)
  [ "$nref" = "$nfb" ] ||
    echouer "$nom : $nfb PDF système(s), référence LilyPond $nref"
  while IFS= read -r lr; do
    lf=$(largeurs_cas "$fb" | sed -n "${i}p")
    verifier_largeur "$nom" "$lr" "$lf" "$tol"
    i=$((i + 1))
  done < <(largeurs_cas "$ref")
}
verifier_largeur_ligne () {
  local nom=$1 dossier=$2 ligne w f
  ligne=$(awk '/line-width *=/ { gsub(/\\pt/, "", $3); print $3; exit }' "$dossier"/tmp-ly/*.ly)
  for f in $(pdfs_cas "$dossier"); do
    w=$(largeur_pdf "$f")
    awk -v l="$ligne" -v w="$w" 'BEGIN { d = w - l; if (d < 0) d = -d;
      exit !(d <= l * 0.005) }' ||
      echouer "$nom : largeur $w loin de la ligne $ligne"
  done
}

# 1. Partition en ligne : un système à sa largeur naturelle.
preparer_cas enligne enligne.sil
reference enligne enligne.sil
repli_cas enligne enligne.sil
verifier_repli enligne "$repli/enligne"
comparer_pdfs enligne "$repli/enligne-ref" "$repli/enligne"
[ -f "$repli/enligne/enligne.pdf" ] || echouer "en ligne : PDF absent"

# 2. Bloc de plusieurs systèmes : systèmes justifiés à la largeur de ligne.
preparer_cas bloc bloc.sil
reference bloc bloc.sil
repli_cas bloc bloc.sil
verifier_repli bloc "$repli/bloc"
comparer_pdfs bloc "$repli/bloc-ref" "$repli/bloc"
verifier_largeur_ligne bloc "$repli/bloc"
[ "$(pdfs_cas "$repli/bloc" | wc -l)" = 2 ] || echouer "bloc : nombre de systèmes"

# 2 bis. ragged-right : plusieurs systèmes, aucun justifié.
preparer_cas ragged ragged.sil
reference ragged ragged.sil
repli_cas ragged ragged.sil
verifier_repli ragged "$repli/ragged"
nref=$(pdfs_cas "$repli/ragged-ref" | wc -l)
nfb=$(pdfs_cas "$repli/ragged" | wc -l)
[ "$nfb" = "$nref" ] ||
  echouer "ragged-right : $nfb PDF système(s), référence LilyPond $nref"
[ "$nfb" -ge 2 ] || echouer "ragged-right : un seul système"
! grep -q 'ragged-right' "$travail/journal" ||
  echouer "ragged-right : avertissement encore présent"
ligne=$(awk '/line-width *=/ { gsub(/\\pt/, "", $3); print $3; exit }' "$repli/ragged"/tmp-ly/*.ly)
for f in $(pdfs_cas "$repli/ragged"); do
  w=$(largeur_pdf "$f")
  awk -v w="$w" -v l="$ligne" 'BEGIN { exit !(w < l * 0.75) }' ||
    echouer "ragged-right : système justifié ($w pour une ligne de $ligne)"
done

# 3. \lilypondfile avec \include.
preparer_cas inclus inclus.sil inclus.ly motif.ily
reference inclus inclus.sil
repli_cas inclus inclus.sil
verifier_repli inclus "$repli/inclus"
comparer_pdfs inclus "$repli/inclus-ref" "$repli/inclus" 0.5
[ -f "$repli/inclus/inclus.pdf" ] || echouer "include : PDF absent"

# 4. \abc, converti par scoretk puis gravé par le repli.
preparer_cas abc abc.sil
reference abc abc.sil
repli_cas abc abc.sil
verifier_repli abc "$repli/abc"
[ "$(pdfs_cas "$repli/abc" | wc -l)" = "$(pdfs_cas "$repli/abc-ref" | wc -l)" ] ||
  echouer "abc : nombre de systèmes"
[ -f "$repli/abc/abc.pdf" ] || echouer "abc : PDF absent"

# 5. fullpage : un PDF par page, à la géométrie demandée.
preparer_cas full full.sil
reference full full.sil
repli_cas full full.sil
verifier_repli full "$repli/full"
[ -f "$repli/full/full.pdf" ] || echouer "fullpage : PDF absent"
ref_largeur=$(largeurs_cas "$repli/full-ref" | awk 'NR == 1 { print }')
for f in $(pdfs_cas "$repli/full"); do
  verifier_largeur fullpage "$ref_largeur" "$(largeur_pdf "$f")" 0.5
done
[ "$(pdfs_cas "$repli/full" | wc -l)" -ge 1 ] || echouer "fullpage : aucun PDF"

# 6. Titre : un premier PDF serré sur l'encre du titre, puis le système.
preparer_cas titre titre.sil titre.ly
reference titre titre.sil
repli_cas titre titre.sil
verifier_repli titre "$repli/titre"
nref=$(pdfs_cas "$repli/titre-ref" | wc -l)
nfb=$(pdfs_cas "$repli/titre" | wc -l)
[ "$nref" = "$nfb" ] ||
  echouer "titre : $nfb PDF, référence LilyPond $nref"
[ "$nfb" = 2 ] || echouer "titre : nombre de PDF"
titre_ref=$(pdfs_cas "$repli/titre-ref" | awk 'NR == 1 { print }')
titre_pdf=$(pdfs_cas "$repli/titre" | awk 'NR == 1 { print }')
systeme_ref=$(pdfs_cas "$repli/titre-ref" | awk 'NR == 2 { print }')
systeme_pdf=$(pdfs_cas "$repli/titre" | awk 'NR == 2 { print }')
[ "$(stat -c %s "$titre_pdf")" -gt 500 ] || echouer "titre : dessin vide"
verifier_hauteur titre "$(hauteur_pdf "$titre_ref")" "$(hauteur_pdf "$titre_pdf")"
verifier_largeur titre "$(largeur_pdf "$titre_ref")" "$(largeur_pdf "$titre_pdf")" 0.5
verifier_largeur titre-systeme "$(largeur_pdf "$systeme_ref")" \
  "$(largeur_pdf "$systeme_pdf")" 0.5
read -r titre_centre titre_compositeur titre_largeur < <(
  mesurer_titre "$titre_pdf" "$travail/titre-mesure")
read -r ref_centre ref_compositeur ref_largeur < <(
  mesurer_titre "$titre_ref" "$travail/titre-ref-mesure")
awk -v c="$titre_centre" -v l="$titre_largeur" \
  'BEGIN { d = c - l / 2; if (d < 0) d = -d; exit !(d < 2) }' ||
  echouer "titre : centre $titre_centre pt loin du centre de la ligne $(awk -v l="$titre_largeur" 'BEGIN { print l / 2 }') pt"
awk -v f="$titre_compositeur" -v r="$ref_compositeur" \
  'BEGIN { d = f - r; if (d < 0) d = -d; exit !(d < 2) }' ||
  echouer "titre : compositeur à $titre_compositeur pt, LilyPond $ref_compositeur pt"

# 7. Options du paquet non suivies par scoretk : signalées.
preparer_cas options options.sil
repli_cas options options.sil
verifier_repli options "$repli/options"
for option in system-count noclef notimesig nostaffsymbol notiming pass-fonts; do
  dire "$option"
done
dire 'options que scoretk ne suit pas'
[ -f "$repli/options/options.pdf" ] || echouer "options : PDF absent"

# 8. Éléments lus mais non gravés : signalés.
preparer_cas omis omis.sil
repli_cas omis omis.sil
verifier_repli omis "$repli/omis"
dire 'éléments non gravés'
dire 'ornament'
[ -f "$repli/omis/omis.pdf" ] || echouer "omissions : PDF absent"

# 9. Source refusée par scoretk : échec propre, sans PDF tronqué.
preparer_cas refus refus.sil invalide.ly
(cd "$repli/refus" && attendre 1 nu sile refus.sil)
dire 'installer LilyPond pour la graver'
dire 'scoretk :'
grep -q 'aucune musique' "$travail/journal" || echouer "refus : message scoretk absent"
[ ! -e "$repli/refus/refus.pdf" ] || echouer "refus : PDF laissé"
[ "$(pdfs_cas "$repli/refus" | wc -l)" = 0 ] || echouer "refus : PDF de système laissé"
[ "$(find "$repli/refus/tmp-ly" -maxdepth 1 -type f -name '*.tmp' | wc -l)" = 0 ] ||
  echouer "refus : fichier temporaire laissé"
# Avec showfailed=true, le paquet avertit et continue sans la partition.
preparer_cas refus-souple refus-souple.sil invalide.ly
(cd "$repli/refus-souple" && attendre 0 nu sile refus-souple.sil)
dire 'LilyPond failed to compile the score'
dire 'installer LilyPond pour la graver'
[ -f "$repli/refus-souple/refus-souple.pdf" ] || echouer "showfailed : PDF absent"

# 10. Un dessin de scoretk n'est jamais réutilisé quand LilyPond revient.
mkdir -p "$travail/bin-repli"
cat > "$travail/bin-repli/lilypond" <<FIN
#!/bin/sh
echo "\$@" >> "$travail/appels-repli"
exec "$(command -v lilypond)" "\$@"
FIN
chmod +x "$travail/bin-repli/lilypond"
rm -f "$travail/appels-repli"
[ "$(find "$repli/bloc/tmp-ly" -maxdepth 1 -type f -name '*.files' | wc -l)" = 0 ] ||
  echouer "cache : manifeste de scoretk présent"
(cd "$repli/bloc" && attendre 0 env PATH="$travail/bin-repli:$PATH" /bin/sh "$exe" sile bloc.sil)
[ -s "$travail/appels-repli" ] || echouer "cache : LilyPond n'a pas été rappelé"
grep -q -- '-o ' "$travail/appels-repli" || echouer "cache : appel LilyPond inattendu"
# Une exécution encore sans LilyPond regrave (aucun manifeste écrit).
rm -rf "$repli/bloc/tmp-ly"
repli_cas bloc bloc.sil
verifier_repli bloc "$repli/bloc"

cd "$doc"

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

# Erreur dans une partition .ly gravée seule par l'interface : la ligne citée
# est celle du .ly, pas celle de l'extrait temporaire (scoretk, qui tolère les
# commandes inconnues, ne permet pas cet essai dans web.sh).
web=$travail/web libre=$travail/web/documents/faute/libre port=8791
mkdir -p "$libre/partitions" "$libre/fonts"
cp --no-preserve=mode "$doc"/fonts/* "$libre/fonts/"
printf '{"type":"libre","titre":"Faute"}\n' > "$web/documents/faute/reglages.json"
printf '%s\n' '\version "2.24"' '\score {' "  \\relative c' { c4 d e f }" '  \bidule {}' '}' \
  > "$libre/partitions/faute.ly"
printf '%s\n' '\begin[papersize=a5,class=plain]{document}' '\use[module=packages.lilypond]' \
  '\nofolios' '\lilypondfile{partitions/faute.ly}' '\end{document}' > "$libre/document.sil"
scriptorium web --sans-navigateur --donnees "$web" --port "$port" > "$travail/journal" 2>&1 &
url=http://127.0.0.1:$port cible='nom=faute&partie=partitions/faute.ly'
curl -s -o /dev/null --retry 40 --retry-delay 1 --retry-connrefused "$url/" || echouer "serveur absent"
curl -sf -o /dev/null -H "Origin: $url" -d '' "$url/graver?$cible" || echouer "gravure refusée"
for _ in $(seq 240); do
  curl -s -o "$travail/etat" "$url/etat?$cible"
  ! grep -q '"etat":"\(echec\|fini\)"' "$travail/etat" || break
  sleep 0.5
done
curl -s -o /dev/null -H "Origin: $url" -d '' "$url/quitter?confirme=1"
cat "$travail/etat" >> "$travail/journal"
dire '"etat":"echec"'
dire '"ligne":4'
dire '"fichier":"partitions\\\?/faute.ly"'
! grep -q '\.partie-' "$travail/etat" || echouer "extrait temporaire cité"

echo "lilypond : réussi"
