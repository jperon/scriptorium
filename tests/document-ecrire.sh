#!/usr/bin/env bash
# « scriptorium.com document » sur les données du dépôt scriptorium, puis une passe
# SILE sur le dossier écrit ; cas d'erreur sans rien effacer.
#
#   document-ecrire.sh scriptorium.com DEPOT_SCRIPTORIUM LIBERTINE EB_GARAMOND [SORTIE]
set -euo pipefail

exe=$(realpath "$1") depot=$(realpath "$2") polices=$3 garamond=$4 sortie=${5:-}
racine=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)

travail=$(mktemp -d)
trap 'rm -rf "$travail"' EXIT
cd "$travail"
mkdir donnees
for d in cache ordo profils ressources; do
  cp -r --no-preserve=mode "$depot/$d" donnees/
done

# attendre CODE MOTIF ARGS... : lance « document », vérifie code et message.
attendre () {
  local code=$1 motif=$2 rc=0
  shift 2
  sh "$exe" document --modele "$racine/tests/fixtures/modele" "$@" > message 2>&1 || rc=$?
  if [ "$rc" != "$code" ] || ! grep -q -- "$motif" message; then
    cat message
    echo "document $* : code $rc (attendu $code, « $motif »)"
    exit 1
  fi
}

essai=(--profil lutrin --donnees donnees)
attendre 2 'requis' --profil lutrin
# Sans <données>/polices : les polices livrées par l'exécutable suffisent.
attendre 0 'dossier de document' "${essai[@]}" --jours Adv1 -o doc
test ! -e donnees/polices
for f in LinLibertine_R.otf LinLibertine_RI.otf LinLibertine_RB.otf \
  LinLibertine_RBI.otf EBGaramond-Regular.otf; do
  test -f "doc/fonts/$f" || { echo "police embarquée absente : $f"; exit 1; }
done
rm -r doc

mkdir donnees/polices
for f in LinLibertine_R LinLibertine_RI LinLibertine_RB LinLibertine_RBI; do
  find -L "$polices" -name "$f.otf" -exec cp --no-preserve=mode {} donnees/polices/ \; -quit
done
find -L "$garamond" -name EBGaramond12-Regular.otf -exec \
  cp --no-preserve=mode {} donnees/polices/EBGaramond-Regular.otf \; -quit

attendre 1 'profil absent' --profil inconnu --donnees donnees -o doc
attendre 1 'période inconnue' "${essai[@]}" --periode nulle -o doc
attendre 1 'données absentes' --profil lutrin -o doc
test ! -e doc
mkdir autre && echo precieux > autre/fichier
attendre 1 "n'est pas un document" "${essai[@]}" -o autre
test "$(ls -A autre)" = fichier

# Lettrine dont la gravure est incomplète (PNG sans PDF) : l'original reste dû.
printf 'original\n' > donnees/ressources/lettrines/sans-paire.png
printf 'gravure\n' > donnees/ressources/lettrines/gravure/sans-paire.png
# Illustration dont la version gravée (PDF seul) existe : originaux écartés.
printf 'original-png\n' > donnees/ressources/illustrations/avec-gravure.png
printf 'original-webp\n' > donnees/ressources/illustrations/avec-gravure.webp
printf 'gravure\n' > donnees/ressources/illustrations/gravure/avec-gravure.pdf
# Illustration sans version gravée : originaux copiés.
printf 'original-png\n' > donnees/ressources/illustrations/sans-gravure.png
printf 'original-webp\n' > donnees/ressources/illustrations/sans-gravure.webp
(cd donnees && find ressources -type f | sort | xargs sha256sum) > donnees-avant

attendre 0 'dossier de document' "${essai[@]}" --jours Adv1 -o doc
# Le maître n'a que des \include ; les chants sont dans le fichier du jour.
! grep -q '^\\cantus' doc/livre.sil ||
  { echo "chants dans le maître"; exit 1; }
chants=$(cat $(find doc/partes -name '*.sil') | grep -c '^\\cantus' || true)
test "$chants" = 5 || { echo "$chants chants dans doc/partes (attendu 5)"; exit 1; }
grep -q '^sile-gabc	' doc/VERSIONS
# Lettrines : l'original n'est pas copié quand la paire gravée (PNG et PDF)
# existe ; sans paire complète, il reste copié. Les données ne changent pas.
test ! -e doc/ressources/lettrines/LuxFulgebit.png
test -f doc/ressources/lettrines/gravure/LuxFulgebit.png
test -f doc/ressources/lettrines/gravure/LuxFulgebit.pdf
test -e donnees/ressources/lettrines/LuxFulgebit.png
test -f doc/ressources/lettrines/sans-paire.png
test -f doc/ressources/lettrines/gravure/sans-paire.png
# Illustrations : le PDF gravé suffit à écarter les originaux PNG et WebP ;
# sans lui, ils restent copiés. Les données ne changent pas.
test ! -e doc/ressources/illustrations/avec-gravure.png
test ! -e doc/ressources/illustrations/avec-gravure.webp
test -f doc/ressources/illustrations/gravure/avec-gravure.pdf
test -e donnees/ressources/illustrations/avec-gravure.png
test -e donnees/ressources/illustrations/avec-gravure.webp
test -f doc/ressources/illustrations/sans-gravure.png
test -f doc/ressources/illustrations/sans-gravure.webp
# Un document existant est réécrit à l'identique.
cp -r doc premier
attendre 0 'dossier de document' "${essai[@]}" --jours Adv1 -o doc
diff -r premier doc
(cd donnees && find ressources -type f | sort | xargs sha256sum) > donnees-apres
cmp donnees-avant donnees-apres

# Liens symboliques dans les données : contenu copié, aucun lien dans le document.
mv donnees/ressources res
ln -s "$travail/res" donnees/ressources
mkdir ailleurs && echo contenu > ailleurs/f
ln -s "$travail/ailleurs" res/dossier-lie
ln -s ../ailleurs/f res/fichier-lie
attendre 0 'dossier de document' "${essai[@]}" --jours Adv1 -o doc
test -z "$(find doc -type l)"
test "$(cat doc/ressources/dossier-lie/f)" = contenu
test "$(cat doc/ressources/fichier-lie)" = contenu
# Tout est copié à l'identique, sauf les originaux des lettrines qui ont leur
# paire gravée et des illustrations qui ont leur PDF gravé.
cp -rL res attendu
for f in attendu/lettrines/*.png; do
  nom=${f##*/}
  nom=${nom%.png}
  if [ -f "attendu/lettrines/gravure/$nom.png" ] &&
     [ -f "attendu/lettrines/gravure/$nom.pdf" ]; then
    rm "$f"
  fi
done
for f in attendu/illustrations/*.png attendu/illustrations/*.webp; do
  [ -e "$f" ] || continue
  nom=${f##*/}
  nom=${nom%.*}
  if [ -f "attendu/illustrations/gravure/$nom.pdf" ]; then
    rm "$f"
  fi
done
diff -r attendu doc/ressources
# Un lien cassé, en boucle ou vers la sortie : arrêt, document intact.
cp -r doc intact
ln -s nulle-part res/casse
attendre 1 'cassé' "${essai[@]}" -o doc
ln -sfn . res/casse
attendre 1 'boucle' "${essai[@]}" -o doc
ln -sfn "$travail/doc/ressources" res/casse
attendre 1 'dossier de sortie' "${essai[@]}" -o doc
diff -r intact doc
rm res/casse res/fichier-lie res/dossier-lie

sh "$exe" sile -q doc/livre.sil -o doc/livre.pdf
test -s doc/livre.pdf

# Lettrine image en rendu direct, sans aucun outil (PATH vide) : PNG embarqué,
# sans repli.
mkdir lettrine && cd lettrine
cp --no-preserve=mode "$depot/ressources/lettrines/puer-natus.png" .
cp -r ../doc/fonts .
cat > lettrine.sil <<'FIN'
\begin[papersize=a6,class=plain]{document}
\use[module=packages.gabc]
\font[family=Linux Libertine O,language=la]
\begin[renderer=direct,initial=3,initialimage=puer-natus.png]{gabc}
(c4) PU(g)er(d') na(h)tus(hiH'F) est(h') no(hjh)bis.(g.) (::)
\end{gabc}
\end{document}
FIN
env PATH=/nulle-part /bin/sh "$exe" sile -q lettrine.sil > journal 2>&1 ||
  { cat journal; exit 1; }
! grep -q 'falling back' journal || { cat journal; exit 1; }
pdfimages -list lettrine.pdf | grep -q ' image .* 713 *1033 ' ||
  { pdfimages -list lettrine.pdf; echo "lettrine absente du PDF"; exit 1; }
cd ..
if [ -n "$sortie" ]; then
  mkdir -p "$sortie"
  cp doc/livre.pdf doc/livre.sil "$sortie/"
fi
echo "document : réussi"
