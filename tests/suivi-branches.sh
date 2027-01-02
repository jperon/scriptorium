#!/usr/bin/env bash
# Branches manuelles (étape 4).
#   suivi-branches.sh scriptorium.com [DOSSIER_GIT]
set -euo pipefail
set -E
trap 'echo "suivi-branches : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
  echo "suivi-branches : usage : $0 scriptorium.com [DOSSIER_GIT]" >&2
  exit 2
fi
exe=$1
case "$exe" in
  /*) ;;
  */*) exe="$(cd "$(dirname "$exe")" && pwd)/$(basename "$exe")" ;;
  *) exe="$(pwd)/$exe" ;;
esac
[ -e "$exe" ] || { echo "suivi-branches : exécutable introuvable : $exe" >&2; exit 2; }
racine=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "suivi-branches : racine introuvable" >&2; exit 2; }
git_source=${2:-${SCRIPTORIUM_GIT:-}}
if [ -n "$git_source" ]; then
  case "$git_source" in
    /*) ;;
    */*) git_source="$(cd "$(dirname "$git_source")" && pwd)/$(basename "$git_source")" ;;
    *) git_source="$(pwd)/$git_source" ;;
  esac
  export SCRIPTORIUM_GIT=$git_source
fi
windows=0
case "$(uname -s 2>/dev/null)" in MINGW*|MSYS*|CYGWIN*) windows=1 ;; esac
python=python3
if [ "$windows" = 1 ] && ! command -v python3 >/dev/null 2>&1; then python=python; fi
command -v "$python" >/dev/null 2>&1 || { echo "suivi-branches : python absent" >&2; exit 2; }
export PYTHONUTF8=1
chemin_python() { if [ "$windows" = 1 ]; then cygpath -w "$1"; else printf '%s\n' "$1"; fi; }
chemin_curl() { if [ "$windows" = 1 ]; then cygpath -m "$1"; else printf '%s\n' "$1"; fi; }
curl() {
  local -a args=(); local prev="" arg champ valeur fichier nonascii
  for arg in "$@"; do
    if [ "$prev" = "--data-urlencode" ]; then
      case "$arg" in
        *=*) champ=${arg%%=*}; valeur=${arg#*=}; nonascii=$(printf '%s' "$valeur" | LC_ALL=C tr -d '\000-\177')
          case "$valeur" in *$'\n'*) nonascii="x" ;; esac
          if [ -n "$nonascii" ]; then fichier=$(mktemp "${travail}/curl.XXXXXX"); printf '%s' "$valeur" > "$fichier"; args+=("$champ@$(chemin_curl "$fichier")"); prev=""; continue; fi ;;
      esac
    fi
    args+=("$arg"); prev="$arg"
  done
  local code=0 debut duree adresse="" a
  if [ "${#args[@]}" -gt 0 ]; then
    for a in "${args[@]}"; do
      case "$a" in
        http://*|https://*) adresse=$a; break ;;
      esac
    done
  fi
  debut=$SECONDS
  if [ "${#args[@]}" -gt 0 ]; then
    command curl "${args[@]}" || code=$?
  else
    command curl || code=$?
  fi
  duree=$((SECONDS - debut))
  if [ "$duree" -ge 10 ] || [ "$code" -eq 28 ]; then
    printf '%s : requête lente : %s s, curl %s, %s\n' "suivi-branches" "$duree" "$code" "$adresse" >&2
  fi
  if [ "$code" -eq 28 ] && [ -n "${travail:-}" ] && [ -f "$travail/serveur.log" ]; then
    tail -n 30 "$travail/serveur.log" >&2 || true
  fi
  return "$code"
}
travail=$(mktemp -d)
serveur=; port=; url=; exe_lance=$exe; serveur_git2=
finir() {
  if [ -n "${serveur_git2:-}" ]; then
    kill "$serveur_git2" 2>/dev/null || true
    wait "$serveur_git2" 2>/dev/null || true
    serveur_git2=
  fi
  if [ -n "$serveur" ]; then
    curl -s --max-time 5 -X POST -H "Origin: $url" -d '' "$url/quitter" >/dev/null 2>&1 || true
    i=0; while [ "$i" -lt 25 ] && kill -0 "$serveur" 2>/dev/null; do sleep 0.2; i=$((i+1)); done
    if kill -0 "$serveur" 2>/dev/null; then kill "$serveur" 2>/dev/null || true; wait "$serveur" 2>/dev/null || true; fi
    serveur=
  fi
  rm -rf "$travail"
}
trap finir EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
echec() { echo "suivi-branches : $*" >&2; if [ -f "$travail/reponse" ]; then echo "--- réponse ---" >&2; head -c 800 "$travail/reponse" >&2 || true; echo >&2; fi; if [ -f "$travail/serveur.log" ]; then echo "--- serveur ---" >&2; tail -n 40 "$travail/serveur.log" >&2 || true; fi; exit 1; }
mkdir "$travail/donnees"
case "$(uname -s 2>/dev/null)" in MINGW*|MSYS*|CYGWIN*) exe_lance=$travail/scriptorium.exe; cp "$exe" "$exe_lance" ;; esac
demarrer() {
  local _essai i
  for _essai in 1 2 3 4 5; do
    port=$((20000 + (RANDOM % 20000))); url=http://127.0.0.1:$port
    set -m
    if [ "$exe_lance" = "$exe" ] && [ "$(head -c 2 "$exe" 2>/dev/null)" = "MZ" ]; then
      sh "$exe" web --sans-navigateur --donnees "$travail/donnees" --port "$port" > "$travail/serveur.log" 2>&1 &
    else
      "$exe_lance" web --sans-navigateur --donnees "$travail/donnees" --port "$port" > "$travail/serveur.log" 2>&1 &
    fi
    serveur=$!; set +m
    i=0; while [ "$i" -lt 100 ]; do if grep -q "^scriptorium : $url/" "$travail/serveur.log" 2>/dev/null; then return 0; fi; if ! kill -0 "$serveur" 2>/dev/null; then break; fi; sleep 0.1; i=$((i+1)); done
    kill "$serveur" 2>/dev/null || true; wait "$serveur" 2>/dev/null || true; serveur=
  done
  echec "serveur non démarré"
}
obtenir() { local attendu=$1 chemin=$2 code; shift 2; code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' "$@" "$url$chemin"); [ "$code" = "$attendu" ] || echec "$chemin : code $code (attendu $attendu)"; }
poster() { local attendu=$1 chemin=$2; shift 2; obtenir "$attendu" "$chemin" -H "Origin: $url" "$@"; }
contient() { grep -q -- "$1" "$travail/reponse" || echec "« $1 » absent"; }
absent() { grep -q -- "$1" "$travail/reponse" && echec "« $1 » présent" || true; }

demarrer
# créer un document libre et commencer le suivi
poster 303 /documents -d 'modele=vide' -d 'titre=Doc branches' -D "$travail/entetes"
grep -qi '^location: /doc?nom=' "$travail/entetes" || echec "création doc échouée"
nom=$(grep -i '^location:' "$travail/entetes" | tr -d '\r' | sed 's/.*nom=//')
poster 303 "/suivi/commencer?nom=$nom" -d ''
obtenir 200 "/suivi/git?nom=$nom"
contient 'Branches'
contient 'variante du document'

# première version sur main (pour avoir un historique) : le document initial
# est déjà enregistré par le suivi à la création, on modifie donc le texte.
printf 'Texte initial.\n' >> "$travail/donnees/documents/$nom/libre/document.sil"
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=document.sil" --data-urlencode "message=version initiale" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"

# création depuis la principale avec une modification en cours
cat > "$travail/donnees/documents/$nom/libre/document.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
Texte modifié avant création.
\end{document}
SIL
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=Modif"
obtenir 200 "/suivi/git?nom=$nom"
contient 'branche courante'
grep -q 'Texte modifié avant création' "$travail/donnees/documents/$nom/libre/document.sil" || echec "la modification n'est pas emportée"
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=document.sil" --data-urlencode "message=version creee avec modif" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
obtenir 200 "/suivi/git?nom=$nom"
contient 'version creee avec modif'
# revenir sur main
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"
git -C "$travail/donnees/documents/$nom/libre" checkout -- document.sil 2>/dev/null || true

# créer une branche
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=Essai accentué"
obtenir 200 "/suivi/git?nom=$nom"
contient 'essai-accentue'
contient 'branche courante'

# enregistrer sur la branche (autorisé)
cat > "$travail/donnees/documents/$nom/libre/document.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
Texte sur la branche.
\end{document}
SIL
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=document.sil" --data-urlencode "message=sur branche" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
obtenir 200 "/suivi/git?nom=$nom"
contient 'sur branche'

# passer sur main
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"
obtenir 200 "/suivi/git?nom=$nom"
# le texte doit être celui de main (pas "Texte sur la branche")
grep -q 'Texte sur la branche' "$travail/donnees/documents/$nom/libre/document.sil" && echec "le texte de la branche est resté après changement vers main"

# enregistrer sur la branche principale refusé
cat > "$travail/donnees/documents/$nom/libre/document.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
Tentative sur main.
\end{document}
SIL
poster 409 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=document.sil" --data-urlencode "message=non" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
contient 'branche principale'

# revenir proprement (abandonner la modif)
poster 200 "/suivi/abandonner-confirmer?nom=$nom" --data-urlencode "chemin=document.sil"
poster 303 "/suivi/abandonner?nom=$nom" --data-urlencode "chemin=document.sil"

# repasser sur la branche essai
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=essai-accentue"
grep -q 'Texte sur la branche' "$travail/donnees/documents/$nom/libre/document.sil" || echec "le texte de la branche n'est pas revenu"

# refus changement avec modifs non enregistrées
echo "sale" >> "$travail/donnees/documents/$nom/libre/document.sil"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main")
[ "$code" = "409" ] || echec "changement avec modifs : code $code attendu 409"
contient 'enregistr'
# nettoyer
git -C "$travail/donnees/documents/$nom/libre" checkout -- document.sil

# comparer
obtenir 200 "/suivi/comparer?nom=$nom&de=main&a=essai-accentue"
contient 'Comparaison'
contient 'Texte sur la branche'

# inverser
obtenir 200 "/suivi/comparer?nom=$nom&de=essai-accentue&a=main"
contient 'Comparaison'

# supprimer branche courante refusé
poster 400 "/suivi/branche-supprimer?nom=$nom" --data-urlencode "branche=essai-accentue"

# revenir sur main puis supprimer
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"

# suppression sans tete : réaffiche la confirmation (409)
poster 409 "/suivi/branche-supprimer?nom=$nom" --data-urlencode "branche=essai-accentue"
contient 'Supprimer la branche'

# confirmation : compte et tete
poster 200 "/suivi/branche-supprimer-confirmer?nom=$nom" --data-urlencode "branche=essai-accentue"
contient 'version'
tete_sup=$("$python" -c "import re,sys; h=open(sys.argv[1]).read().replace(chr(13),''); m=re.search(r'<input[^>]*name=\"tete\"[^>]*>', h); tag=m.group(0) if m else ''; v=re.search(r'value=\"([^\"]*)\"', tag); print(v.group(1) if v else '')" "$travail/reponse")
[ -n "$tete_sup" ] || echec "tete absente"

# tete perimee : réaffiche la confirmation (409)
poster 409 "/suivi/branche-supprimer?nom=$nom" --data-urlencode "branche=essai-accentue" --data-urlencode "tete=0000000000000000000000000000000000000000"
obtenir 200 "/suivi/git?nom=$nom"
contient 'essai-accentue' 

# bonne tete : suppression
poster 303 "/suivi/branche-supprimer?nom=$nom" --data-urlencode "branche=essai-accentue" --data-urlencode "tete=$tete_sup"
obtenir 200 "/suivi/git?nom=$nom"
absent 'essai-accentue'

# suppression branche principale refusée
poster 400 "/suivi/branche-supprimer-confirmer?nom=$nom" --data-urlencode "branche=main"

# collision de nom : « Essai 2 » alors que « essai » existe
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=essai"
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=Essai 2"
obtenir 200 "/suivi/git?nom=$nom"
contient 'essai-2'

# nom pris
branche_avant_pris=$(git -C "$travail/donnees/documents/$nom/libre" branch --show-current)
poster 409 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=essai"
branche_apres_pris=$(git -C "$travail/donnees/documents/$nom/libre" branch --show-current)
[ "$branche_avant_pris" = "$branche_apres_pris" ] || echec "la branche courante a change lors d'un nom pris"

# --- Essais supplémentaires (branches) ---

# a. passer sur une branche pendant une gravure : 409
cp "$travail/donnees/documents/$nom/libre/document.sil" "$travail/document.sil.avant-a"
cat > "$travail/donnees/documents/$nom/libre/document.sil" <<'SIL'
\begin[papersize=a5]{document}
\begin{script}
local fin = os.time() + 60
while os.time() < fin do end
\end{script}
Lent
\end{document}
SIL
poster 204 "/graver?nom=$nom" -d '' -H 'X-Scriptorium: 1'
for _i in $(seq 60); do
  obtenir 200 "/etat?nom=$nom"
  if grep -q '"etat":"en-cours"' "$travail/reponse"; then break; fi
  if grep -q '"etat":"echec"' "$travail/reponse"; then break; fi
  sleep 0.5
done
obtenir 200 "/etat?nom=$nom"
grep -q '"etat":"en-cours"' "$travail/reponse" || echec "gravure non en cours pour l'essai a"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -X POST "$url/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main")
[ "$code" = "409" ] || echec "passage de branche pendant gravure : code $code attendu 409"
poster 303 "/arreter?nom=$nom" -d ''
for _i in $(seq 60); do
  obtenir 200 "/etat?nom=$nom"
  grep -q '"etat":"en-cours"' "$travail/reponse" || break
  sleep 0.5
done
cp "$travail/document.sil.avant-a" "$travail/donnees/documents/$nom/libre/document.sil"

# préparer une branche avec un contenu distinct
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=variante"
cat > "$travail/donnees/documents/$nom/libre/document.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
Texte de la variante.
\end{document}
SIL
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=document.sil" --data-urlencode "message=variante" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"

# b. page ouverte avant le passage, puis enregistrée avec l'ancienne empreinte : 412
emp_avant=$("$python" -c "import hashlib,sys; sys.stdout.write(hashlib.sha256(open(sys.argv[1],'rb').read()).hexdigest())" "$(chemin_python "$travail/donnees/documents/$nom/libre/document.sil")" | tr -d '\r')
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=variante"
code=$(curl -s --max-time 90 -o "$travail/reponse" -w '%{http_code}' -H "Origin: $url" -H "X-Scriptorium: 1" -X POST "$url/doc?nom=$nom" --data-urlencode "source=TEXTE PERDU" --data-urlencode "empreinte=$emp_avant")
[ "$code" = "412" ] || echec "ancienne empreinte après passage : code $code attendu 412"
grep -q 'TEXTE PERDU' "$travail/donnees/documents/$nom/libre/document.sil" && echec "fichier écrasé malgré empreinte périmée"
# retour sur main pour la suite
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"

# c. après une gravure puis un passage de branche : /etat et la page ne présentent
# pas l'ancien PDF comme à jour.
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=variante"
poster 204 "/graver?nom=$nom" -d '' -H 'X-Scriptorium: 1'
for _i in $(seq 120); do
  obtenir 200 "/etat?nom=$nom"
  if grep -q '"etat":"fini"' "$travail/reponse"; then break; fi
  if grep -q '"etat":"echec"' "$travail/reponse"; then break; fi
  sleep 0.5
done
obtenir 200 "/etat?nom=$nom"
grep -q '"etat":"fini"' "$travail/reponse" || echec "gravure variante non finie"
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"
obtenir 200 "/etat?nom=$nom"
# l'aperçu doit être marqué périmé (ancien PDF non à jour)
grep -q '"apercu_perime":true' "$travail/reponse" || echec "apercu_perime pas true après passage de branche"
obtenir 200 "/doc?nom=$nom"
contient 'Aperçu antérieur'

# d. source gravée absente de la branche : page suivi utilisable, message clair, retour possible
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=sanssource"
# supprimer la source sur cette branche et valider
git -C "$travail/donnees/documents/$nom/libre" rm -q document.sil
git -C "$travail/donnees/documents/$nom/libre" -c user.name="Auteur Test" -c user.email="auteur@example.com" commit -q -m "suppression source"
obtenir 200 "/suivi/git?nom=$nom"
# page du document : message clair
obtenir 200 "/doc?nom=$nom"
contient 'introuvable'
contient 'Ouvrir la page de suivi'
# retour sur main
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"
obtenir 200 "/suivi/git?nom=$nom"

# f. suppression : branche envoyée => 0 version perdue ; non envoyée => nombre exact
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=compteenvoi"
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=compteenvoi"
# une version non envoyée
cat > "$travail/donnees/documents/$nom/libre/document.sil" <<'SIL'
x
SIL
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=document.sil" --data-urlencode "message=version non envoyee" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
# marquer la branche comme envoyée
tip=$(git -C "$travail/donnees/documents/$nom/libre" rev-parse HEAD)
git -C "$travail/donnees/documents/$nom/libre" update-ref "refs/remotes/origin/compteenvoi" "$tip"
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"
poster 200 "/suivi/branche-supprimer-confirmer?nom=$nom" --data-urlencode "branche=compteenvoi"
contient 'ne contient pas de version propre'
# non envoyée : recréer une branche avec une version non envoyée (sans remote ref)
poster 303 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=comptenonenvoi"
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=comptenonenvoi"
cat > "$travail/donnees/documents/$nom/libre/document.sil" <<'SIL'
y
SIL
poster 303 "/suivi/enregistrer?nom=$nom" --data-urlencode "chemin=document.sil" --data-urlencode "message=non envoyee 2" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
poster 303 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=main"
poster 200 "/suivi/branche-supprimer-confirmer?nom=$nom" --data-urlencode "branche=comptenonenvoi"
contient '1 version'

# g. branche inconnue, vide, ou --all : refus propre dans chaque route branche-* et comparer
branche_avant=$(git -C "$travail/donnees/documents/$nom/libre" branch --show-current)
status_avant=$(git -C "$travail/donnees/documents/$nom/libre" status --porcelain)
refs_avant=$(git -C "$travail/donnees/documents/$nom/libre" for-each-ref | sha256sum)
# branche-creer : seuls vide et --all sont refusés (un nom inconnu est un nouveau nom)
poster 400 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche="
poster 400 "/suivi/branche-creer?nom=$nom" --data-urlencode "branche=--all"
# routes sur une branche existante : vide, inconnue, --all refusés
for valeur in "" "branche-inconnue-xyz" "--all"; do
  poster 400 "/suivi/branche-changer?nom=$nom" --data-urlencode "branche=$valeur"
done
for valeur in "" "branche-inconnue-xyz" "--all"; do
  poster 200 "/suivi/branche-supprimer-confirmer?nom=$nom" --data-urlencode "branche=$valeur"
  contient 'erreur' 2>/dev/null || true
done
for valeur in "" "branche-inconnue-xyz" "--all"; do
  poster 400 "/suivi/branche-supprimer?nom=$nom" --data-urlencode "branche=$valeur"
done
# comparer avec mauvaises branches : 200, message d'erreur, pas de diff
for de in "" "inconnue" "--all"; do
  for a in "" "inconnue" "--all"; do
    obtenir 200 "/suivi/comparer?nom=$nom&de=$de&a=$a"
    grep -q -E 'inconnue|Choisissez' "$travail/reponse" || echec "comparer de='$de' a='$a' : message d'erreur absent"
    grep -q 'diff --git' "$travail/reponse" && echec "comparer de='$de' a='$a' : diff présent alors qu'attendu absent"
  done
done
refs_apres=$(git -C "$travail/donnees/documents/$nom/libre" for-each-ref | sha256sum)
[ "$refs_avant" = "$refs_apres" ] || echec "les refs ont change lors des refus"
branche_apres=$(git -C "$travail/donnees/documents/$nom/libre" branch --show-current)
status_apres=$(git -C "$travail/donnees/documents/$nom/libre" status --porcelain)
[ "$branche_avant" = "$branche_apres" ] || echec "la branche courante a change lors des refus"
[ "$status_avant" = "$status_apres" ] || echec "le statut git a change lors des refus"

# h. comparer puis inverser : la ligne ajoutée devient retirée
obtenir 200 "/suivi/comparer?nom=$nom&de=main&a=variante"
grep -q 'Texte de la variante' "$travail/reponse" || echec "comparaison manquante"
obtenir 200 "/suivi/comparer?nom=$nom&de=variante&a=main"
grep -q -- '-Texte de la variante.' "$travail/reponse" || echec "inversion : ligne non retiree"

git_http_backend=${GIT_HTTP_BACKEND:-}
if [ -z "$git_http_backend" ] && command -v git >/dev/null 2>&1; then
  exec_path=$(git --exec-path 2>/dev/null || true)
  if [ -n "$exec_path" ]; then
    for c in "$exec_path/git-http-backend" "$exec_path/git-http-backend.exe"; do
      [ -x "$c" ] || [ -f "$c" ] && { git_http_backend=$c; break; }
    done
  fi
fi
if [ -z "$git_http_backend" ]; then
  for c in /usr/lib/git-core/git-http-backend /usr/libexec/git-core/git-http-backend; do
    [ -x "$c" ] && { git_http_backend=$c; break; }
  done
fi
if [ -z "$git_http_backend" ]; then
  git_http_backend=$(find /nix/store -maxdepth 4 -name git-http-backend -type f 2>/dev/null | head -1 || true)
fi
[ -n "$git_http_backend" ] || { echo "git-http-backend introuvable" >&2; exit 2; }

# e. dépôt réellement cloné dont la principale s'appelle tronc
mkdir -p "$travail/src-tronc"
cat > "$travail/src-tronc/document.sil" <<'SIL'
\begin[papersize=a5,class=plain]{document}
\nofolios
tronc.
\end{document}
SIL
git -C "$travail/src-tronc" init -q -b tronc
git -C "$travail/src-tronc" config user.name Test
git -C "$travail/src-tronc" config user.email test@example.com
git -C "$travail/src-tronc" add document.sil
git -C "$travail/src-tronc" -c user.name="Test" -c user.email="test@example.com" commit -q -m initial
mkdir -p "$travail/serveur-git-tronc"
git clone -q --bare "$travail/src-tronc" "$travail/serveur-git-tronc/depot.git"
git --git-dir="$travail/serveur-git-tronc/depot.git" config http.receivepack true
# servir ce dépôt sur un port git
# réutiliser le serveur git existant n'est pas possible (un seul dépôt racine) ;
# on lance un second serveur git avec sa propre racine.
mkdir -p "$travail/serveur-git2"
cp -r "$travail/serveur-git-tronc/." "$travail/serveur-git2/"
GIT_HTTP_UTILISATEUR=moi GIT_HTTP_JETON=JETON_SECRET_TEST_9f3a \
  "$python" "$(chemin_python "$racine/tests/git-http.py")" "$(chemin_python "$git_http_backend")" "$(chemin_python "$travail/serveur-git2")" "$(chemin_python "$travail/port-git2")" >"$travail/git-http2.log" 2>&1 &
serveur_git2=$!
for _i in $(seq 100); do [ -s "$travail/port-git2" ] && break; sleep 0.1; done
port_git2=$(cat "$travail/port-git2" | tr -d '\r\n')
url_git2="http://127.0.0.1:$port_git2/depot.git"
poster 303 /suivi/recuperer --data-urlencode "adresse=$url_git2" --data "titre=Tronc" --data "jeton=JETON_SECRET_TEST_9f3a" --data "utilisateur=moi" --data "nom_auteur=Auteur Test" --data "courriel=auteur@example.com" --data "confirmer=0" -D "$travail/entetes-tronc"
grep -qi '^location: /doc?nom=' "$travail/entetes-tronc" || echec "récupération dépôt tronc échouée"
nomt=$(grep -i '^location:' "$travail/entetes-tronc" | tr -d '\r' | sed 's/.*nom=//')
obtenir 200 "/suivi/git?nom=$nomt"
contient 'tronc'
contient 'branche principale'
# pas supprimable
poster 400 "/suivi/branche-supprimer-confirmer?nom=$nomt" --data-urlencode "branche=tronc"
# enregistrement refusé sur la principale
poster 303 "/suivi/branche-changer?nom=$nomt" --data-urlencode "branche=tronc"
echo "modif" >> "$travail/donnees/documents/$nomt/libre/document.sil"
poster 409 "/suivi/enregistrer?nom=$nomt" --data-urlencode "chemin=document.sil" --data-urlencode "message=test" --data-urlencode "nom_auteur=Auteur Test" --data-urlencode "courriel=auteur@example.com"
# nettoyage du serveur git auxiliaire
kill "$serveur_git2" 2>/dev/null || true
wait "$serveur_git2" 2>/dev/null || true

echo "suivi-branches : réussi (port $port)"
