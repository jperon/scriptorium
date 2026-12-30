#!/usr/bin/env bash
# « scriptorium.com document » sur les fixtures neutres du modèle de document,
# erreurs de manifeste et de données, priorité de --donnees, puis une passe
# SILE et la boucle grave sur le dossier écrit ; cas d'erreur sans rien effacer.
#
#   document-ecrire.sh scriptorium.com [FIXTURES | MODELE] [LIBERTINE [EB_GARAMOND [SORTIE]]]
#
# Sans second argument, les fixtures viennent de tests/fixtures du dépôt. Le
# second argument peut être le dossier des fixtures (contenant modele/ et
# donnees/), un dossier de modèle (avec son manifeste.json et, à défaut de
# donnees/ voisin, ses propres données), ou directement le dossier des polices
# d'essai.
set -euo pipefail

exe=$(realpath "$1")
racine=$(cd "$(dirname "$0")/.." && pwd)
modele="$racine/tests/fixtures/modele"
donnees_base="$racine/tests/fixtures/donnees"
polices=
garamond=
sortie=
if [ $# -ge 2 ] && [ -d "$2" ]; then
  if [ -f "$2/manifeste.json" ]; then
    modele=$(realpath "$2")
    donnees_base=$(dirname "$modele")/donnees
    if [ ! -d "$donnees_base/cache" ] && [ -d "$modele/cache" ]; then
      donnees_base="$modele"
    fi
    polices=${3:-}
    garamond=${4:-}
    sortie=${5:-}
  elif [ -f "$2/modele/manifeste.json" ]; then
    modele=$(realpath "$2/modele")
    donnees_base=$(realpath "$2/donnees")
    polices=${3:-}
    garamond=${4:-}
    sortie=${5:-}
  else
    polices=$2
    garamond=${3:-}
    sortie=${4:-}
  fi
fi
if [ ! -d "$donnees_base/cache" ]; then
  donnees_base="$racine/tests/fixtures/donnees"
fi

travail=$(mktemp -d)
trap 'rm -rf "$travail"' EXIT
cd "$travail"
mkdir donnees
for d in cache ordo profils ressources; do
  cp -r --no-preserve=mode "$donnees_base/$d" donnees/
done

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

essai=(--profil neutre --modele "$modele" --donnees donnees)

# Options obligatoires.
attendre 2 'requis' --profil neutre --modele "$modele"
attendre 2 '--modele' --profil neutre --donnees donnees -o doc
attendre 2 'modèle absent' --profil neutre --modele "$travail/absent" -o doc
test ! -e doc

# Erreurs de manifeste : absent, JSON invalide, chemin sortant, cible absente,
# générateur ou paquet introuvable, donnée requise absente.
cp -r --no-preserve=mode "$modele" modele-erreur
rm modele-erreur/manifeste.json
attendre 2 'manifeste du modèle absent' --profil neutre \
  --modele modele-erreur --donnees donnees -o doc
printf '{\n' > modele-erreur/manifeste.json
attendre 2 'JSON invalide' --profil neutre --modele modele-erreur \
  --donnees donnees -o doc
cat > modele-erreur/manifeste.json <<'FIN'
{
  "generateur": "../generateur.lua",
  "paquet_sile": "paquet-sile",
  "donnees_requises": ["ressources"]
}
FIN
attendre 2 'chemin relatif sans' --profil neutre --modele modele-erreur \
  --donnees donnees -o doc
cat > modele-erreur/manifeste.json <<'FIN'
{
  "generateur": "absent.lua",
  "paquet_sile": "paquet-sile",
  "donnees_requises": ["ressources"]
}
FIN
attendre 2 'générateur du modèle introuvable' --profil neutre \
  --modele modele-erreur --donnees donnees -o doc
cat > modele-erreur/manifeste.json <<'FIN'
{
  "generateur": "generateur.lua",
  "paquet_sile": "absent",
  "donnees_requises": ["ressources"]
}
FIN
attendre 2 'paquet SILE du modèle introuvable' --profil neutre \
  --modele modele-erreur --donnees donnees -o doc
cat > modele-erreur/manifeste.json <<'FIN'
{
  "generateur": "generateur.lua",
  "paquet_sile": "paquet-sile",
  "module_sile": "pas-un-module",
  "donnees_requises": ["ressources"]
}
FIN
attendre 2 'module_sile' --profil neutre \
  --modele modele-erreur --donnees donnees -o doc
cat > modele-erreur/manifeste.json <<'FIN'
{
  "generateur": "generateur.lua",
  "paquet_sile": "paquet-sile",
  "donnees_requises": ["donnee-absente"]
}
FIN
attendre 2 'données requises absentes' --profil neutre \
  --modele modele-erreur --donnees donnees -o doc
rm -rf modele-erreur
test ! -e doc

# Modèle sans manifeste : disposition conventionnelle reconnue (générateur Lua
# sous src/, paquet SILE sous sile/packages/<nom>, données dans le modèle).
mkdir -p modele-implicite/src modele-implicite/sile/packages/scriptorium
cp --no-preserve=mode "$modele/generateur.lua" modele-implicite/src/livre.lua
cp --no-preserve=mode "$modele/paquet-sile/init.lua" \
  modele-implicite/sile/packages/scriptorium/init.lua
cp -r --no-preserve=mode "$modele/cache" "$modele/ordo" "$modele/profils" \
  "$modele/ressources" modele-implicite/
attendre 0 'dossier de document' --profil neutre --modele modele-implicite \
  --jours jour-neutre -o doc-implicite
grep -q 'Texte neutre du document\.' doc-implicite/livre.sil
test -f doc-implicite/packages/scriptorium/init.lua
rm -rf modele-implicite doc-implicite

# Sans <données>/polices : les polices livrées par l'exécutable suffisent.
attendre 0 'dossier de document' "${essai[@]}" --jours jour-neutre -o doc
test ! -e donnees/polices
for f in LinLibertine_R.otf LinLibertine_RI.otf LinLibertine_RB.otf \
  LinLibertine_RBI.otf EBGaramond-Regular.otf; do
  test -f "doc/fonts/$f" || { echo "police embarquée absente : $f"; exit 1; }
done
test -x doc/grave
test -f doc/packages/scriptorium/init.lua
grep -qx '# Versions des fichiers copiés dans ce document' <(head -n 1 doc/VERSIONS)
grep -q '^sile-gabc	' doc/VERSIONS
grep -q 'Texte neutre du document\.' doc/livre.sil
test -f doc/ressources/texte.txt
test -f doc/ordo/ordo.lua
test -f doc/profils/neutre.lua
rm -r doc

# Priorité de --donnees (partiel) sur le modèle, et repli sur le modèle seul.
mkdir -p partiel/ressources
printf 'Texte prioritaire du dossier de donnees.\n' > partiel/ressources/texte.txt
attendre 0 'dossier de document' --profil neutre --modele "$modele" \
  --donnees partiel --jours jour-neutre -o doc-priorite
grep -q 'Texte prioritaire du dossier de donnees\.' doc-priorite/livre.sil
grep -q 'Texte prioritaire du dossier de donnees\.' doc-priorite/ressources/texte.txt
grep -q "Jour : Jour neutre" doc-priorite/livre.sil
test -f doc-priorite/ordo/ordo.lua
test -f doc-priorite/profils/neutre.lua
rm -rf doc-priorite
attendre 0 'dossier de document' --profil neutre --modele "$modele" \
  --jours jour-neutre -o doc-modele
grep -q 'Texte neutre du document\.' doc-modele/livre.sil
grep -q 'Texte neutre du document\.' doc-modele/ressources/texte.txt
grep -q "Jour : Jour neutre" doc-modele/livre.sil
rm -rf doc-modele
attendre 0 'dossier de document' --profil neutre --modele "$modele" \
  --periode neutre -o doc-periode
grep -q "Période : Période neutre" doc-periode/livre.sil
rm -rf doc-periode

# Polices du dossier de données : elles l'emportent sur celles de l'exécutable.
if [ -n "$polices" ] && [ -n "$garamond" ]; then
  mkdir donnees/polices
  for f in LinLibertine_R LinLibertine_RI LinLibertine_RB LinLibertine_RBI; do
    find -L "$polices" -name "$f.otf" -exec cp --no-preserve=mode {} donnees/polices/ \; -quit
  done
  find -L "$garamond" -name EBGaramond12-Regular.otf -exec \
    cp --no-preserve=mode {} donnees/polices/EBGaramond-Regular.otf \; -quit
  test -f donnees/polices/EBGaramond-Regular.otf
else
  echo "document-ecrire : polices d'essai non fournies, polices embarquées seules"
fi

# Erreurs du générateur : profil, période ou jour inconnus ; sortie protégée.
attendre 1 'profil absent' "${essai[@]}" --profil inconnu -o doc
attendre 1 'période inconnue' "${essai[@]}" --periode nulle -o doc
attendre 1 'jour inconnu' "${essai[@]}" --jours Nulle -o doc
test ! -e doc
mkdir autre && echo precieux > autre/fichier
attendre 1 "n'est pas un document" "${essai[@]}" -o autre
test "$(ls -A autre)" = fichier
rm -rf autre

# Lettrine dont la gravure est incomplète (PNG sans PDF) : l'original reste dû.
printf 'original\n' > donnees/ressources/lettrines/sans-paire.png
printf 'gravure\n' > donnees/ressources/lettrines/gravure/sans-paire.png
# Lettrine avec paire complète : l'original est écarté.
mkdir -p donnees/ressources/lettrines/gravure donnees/ressources/illustrations/gravure
printf 'original\n' > donnees/ressources/lettrines/avec-paire.png
printf 'gravure\n' > donnees/ressources/lettrines/gravure/avec-paire.png
printf 'gravure\n' > donnees/ressources/lettrines/gravure/avec-paire.pdf
# Illustration dont la version gravée (PDF seul) existe : originaux écartés.
printf 'original-png\n' > donnees/ressources/illustrations/avec-gravure.png
printf 'original-webp\n' > donnees/ressources/illustrations/avec-gravure.webp
printf 'gravure\n' > donnees/ressources/illustrations/gravure/avec-gravure.pdf
# Illustration sans version gravée : originaux copiés.
printf 'original-png\n' > donnees/ressources/illustrations/sans-gravure.png
printf 'original-webp\n' > donnees/ressources/illustrations/sans-gravure.webp
(cd donnees && find ressources -type f | sort | xargs sha256sum) > donnees-avant

attendre 0 'dossier de document' "${essai[@]}" --jours jour-neutre -o doc
grep -q 'Texte neutre du document\.' doc/livre.sil
if [ -f donnees/polices/EBGaramond-Regular.otf ]; then
  cmp donnees/polices/EBGaramond-Regular.otf doc/fonts/EBGaramond-Regular.otf
fi
# Lettrines : l'original n'est pas copié quand la paire gravée (PNG et PDF)
# existe ; sans paire complète, il reste copié. Les données ne changent pas.
test ! -e doc/ressources/lettrines/avec-paire.png
test -f doc/ressources/lettrines/gravure/avec-paire.png
test -f doc/ressources/lettrines/gravure/avec-paire.pdf
test -e donnees/ressources/lettrines/avec-paire.png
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
attendre 0 'dossier de document' "${essai[@]}" --jours jour-neutre -o doc
diff -r premier doc
(cd donnees && find ressources -type f | sort | xargs sha256sum) > donnees-apres
cmp donnees-avant donnees-apres

# Liens symboliques dans les données : contenu copié, aucun lien dans le document.
mv donnees/ressources res
ln -s "$travail/res" donnees/ressources
mkdir ailleurs && echo contenu > ailleurs/f
ln -s "$travail/ailleurs" res/dossier-lie
ln -s ../ailleurs/f res/fichier-lie
attendre 0 'dossier de document' "${essai[@]}" --jours jour-neutre -o doc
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

# Chaîne complète : une passe SILE, puis la boucle grave du document écrit.
rm -f doc/livre.pdf doc/livre.aux doc/sil.etat doc/sil.pointfixe doc/sil.cache-ok doc/sil.empreintes
rm -rf doc/.tmp doc/tmp-gabc
(cd doc && sh "$exe" sile -q livre.sil -o livre.pdf)
test -s doc/livre.pdf
pdftotext doc/livre.pdf - | grep -q 'Texte neutre du document\.'
rm -f doc/livre.pdf doc/livre.aux
sh "$exe" grave doc/livre.sil --modele "$modele" > grave.log 2>&1 ||
  { cat grave.log; exit 1; }
grep -q 'point fixe en 2 passe' grave.log
test -s doc/livre.pdf
pdftotext doc/livre.pdf - | grep -q 'Texte neutre du document\.'

if [ -n "$sortie" ]; then
  mkdir -p "$sortie"
  cp doc/livre.pdf doc/livre.sil "$sortie/"
fi
echo "document : réussi"
