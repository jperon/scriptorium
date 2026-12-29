#!/usr/bin/env bash
# « scriptorium.com document » sur le modèle neutre de tests/fixtures/modele,
# puis une passe SILE sur le dossier écrit ; cas d'erreur sans rien effacer.
#
#   document-ecrire.sh scriptorium.com DEPOT_SCRIPTORIUM LIBERTINE EB_GARAMOND [SORTIE]
#
# DEPOT_SCRIPTORIUM garde sa place pour l'interface, mais le test n'en lit plus
# rien : les données viennent des fixtures neutres du dépôt.
set -euo pipefail

exe=$(realpath "$1") polices=$3 garamond=$4 sortie=${5:-}
racine=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
modele=$racine/tests/fixtures/modele
donnees=$racine/tests/fixtures/donnees

travail=$(mktemp -d)
trap 'rm -rf "$travail"' EXIT
cd "$travail"

# attendre CODE MOTIF ARGS... : lance « document », vérifie code et message.
attendre () {
  local code=$1 motif=$2 rc=0
  shift 2
  sh "$exe" document "$@" > message 2>&1 || rc=$?
  if [ "$rc" != "$code" ] || ! grep -q -- "$motif" message; then
    cat message
    echo "document $* : code $rc (attendu $code, « $motif »)"
    exit 1
  fi
}

# reussir ARGS... : lance « document » et exige un succès.
reussir () {
  if ! sh "$exe" document "$@" > message 2>&1; then
    cat message
    echo "document $* : échec inattendu"
    exit 1
  fi
}

# Analyse des options et validation des chemins, avant toute écriture.
attendre 2 'requis' --profil neutre
attendre 2 'requis' --modele "$modele" --profil neutre
attendre 2 'option inconnue' --modele "$modele" --profil neutre --inconnue -o doc
attendre 2 'données absentes' --modele "$modele" --profil neutre --donnees absentes -o doc
attendre 2 'modèle absent' --modele absent --profil neutre -o doc
attendre 2 'pas un dossier' --modele "$modele/manifeste.json" --profil neutre -o doc
attendre 2 'exclusifs' --modele "$modele" --profil neutre \
  --jours Adv1 --periode Adv1,Adv2 -o doc
test ! -e doc

# Modèle sans manifeste : le refus vient de la validation du modèle.
mkdir vide
attendre 2 'manifeste' --modele vide --profil neutre -o doc
test ! -e doc

# Écriture du document : generateur.lua n'écrit que livre.sil, avec un contenu
# neutre. Les données de fixtures ne sont pas modifiées.
reussir --modele "$modele" --donnees "$donnees" --profil neutre --jours Adv1 -o doc
grep -q 'Fixture neutre' doc/livre.sil
test "$(ls -A doc)" = livre.sil
test ! -e "$donnees/polices"
# Un document existant est réécrit à l'identique.
cp -r doc premier
reussir --modele "$modele" --donnees "$donnees" --profil neutre --jours Adv1 -o doc
diff -r premier doc
rm -r premier
# Sans --donnees : donnees.json vient du modèle ; --periode est accepté.
reussir --modele "$modele" --profil neutre --periode Adv1,Adv2 -o doc2
grep -q 'Fixture neutre' doc2/livre.sil

# Passe SILE sur le document écrit : les polices viennent des arguments.
mkdir doc/fonts
for f in LinLibertine_R LinLibertine_RI LinLibertine_RB LinLibertine_RBI; do
  find -L "$polices" -name "$f.otf" -exec cp --no-preserve=mode {} doc/fonts/ \; -quit
done
find -L "$garamond" -name EBGaramond12-Regular.otf -exec \
  cp --no-preserve=mode {} doc/fonts/EBGaramond-Regular.otf \; -quit
for f in LinLibertine_R.otf LinLibertine_RI.otf LinLibertine_RB.otf \
  LinLibertine_RBI.otf EBGaramond-Regular.otf; do
  test -f "doc/fonts/$f" || { echo "police absente : $f"; exit 1; }
done
sh "$exe" sile -q doc/livre.sil -o doc/livre.pdf
test -s doc/livre.pdf

if [ -n "$sortie" ]; then
  mkdir -p "$sortie"
  cp doc/livre.pdf doc/livre.sil "$sortie/"
fi
echo "document : réussi"
