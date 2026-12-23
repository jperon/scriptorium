#!/usr/bin/env bash
# « scriptorium.com grave » sur tests/grave : point fixe, plafond, reprise,
# contrôles et erreurs.
#
#   grave.sh scriptorium.com DOSSIER_DOCUMENT DOSSIER_POLICES [SORTIE]
set -euo pipefail

exe=$(realpath "$1") document=$(realpath "$2") polices=$3 sortie=${4:-}

travail=$(mktemp -d)
trap 'rm -rf "$travail"' EXIT
cp --no-preserve=mode "$document/livre.sil" "$travail/"
mkdir "$travail/fonts"
find -L "$polices" -name 'LinLibertine_R*.otf' -exec cp --no-preserve=mode {} "$travail/fonts/" \;

# attendre CODE MOTIF ARGS... : lance grave, vérifie son code et son message.
attendre () {
  local code=$1 motif=$2 rc=0
  shift 2
  sh "$exe" grave "$@" > "$travail/sortie" 2>&1 || rc=$?
  if [ "$rc" != "$code" ] || ! grep -q -- "$motif" "$travail/sortie"; then
    cat "$travail/sortie"
    echo "grave $* : code $rc (attendu $code, « $motif »)"
    exit 1
  fi
}

sil=$travail/livre.sil
attendre 2 'document introuvable' "$travail/absent.sil"
attendre 2 'option inconnue' --inconnue "$sil"
attendre 1 'pas de point fixe après 1 passes' "$sil" --passes-max 1
rm "$travail/livre.aux" "$travail/sil.etat"
attendre 0 'point fixe en 2 passe' "$sil"
grep -q "^controle	veuves-tourne		0$" "$travail/livre-rapport.tsv"
# Reprise d'une gravure terminée ; état d'un autre contenu : remise à zéro.
attendre 0 'point fixe en 1 passe' "$sil"
echo 'autre' > "$travail/sil.etat"
attendre 0 'point fixe en 2 passe' "$sil"
# Préchauffage asynchrone à cache froid.
rm -r "$travail/tmp-gabc" "$travail/sil.etat"
attendre 0 'async pool: 1 pieces' "$sil" --async
grep -q 'point fixe en 2 passe' "$travail/sortie"
# Contrôle en échec, puis SILE en échec.
printf 'controle\ttitres-orphelins\t\t1\n' > "$travail/livre-rapport.tsv"
attendre 1 'titre(s) orphelin(s)' "$sil"
sed -i 's/^\\end{document}/\\inconnue\n&/' "$sil"
attendre 1 'SILE a échoué à la passe 1' "$sil"

if [ -n "$sortie" ]; then
  mkdir -p "$sortie"
  cp "$travail/livre.pdf" "$sortie/"
fi
echo "grave : réussi"
