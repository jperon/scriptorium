#!/usr/bin/env bash
# Test de la récupération GregoBase (serveur factice local, aucun Internet).
#   web-gregobase.sh scriptorium.com
set -euo pipefail
set -E
trap 'echo "web-gregobase : ligne $LINENO : $BASH_COMMAND" >&2' ERR

if [ $# -ne 1 ]; then
  echo "web-gregobase : usage : $0 scriptorium.com" >&2
  exit 2
fi
exe=$(realpath "$1")
racine=$(git rev-parse --show-toplevel 2>/dev/null) || {
  echo "web-gregobase : racine du dépôt introuvable (git rev-parse)" >&2
  exit 2
}
modele=$racine/tests/fixtures/modele
donnees_source=$racine/tests/fixtures/donnees
[ -d "$modele" ] || { echo "web-gregobase : modèle absent : $modele" >&2; exit 2; }
[ -d "$donnees_source" ] || { echo "web-gregobase : données absentes : $donnees_source" >&2; exit 2; }

travail=$(mktemp -d)
serveur=
grego=
port=
url=
finir () {
  if [ -n "$serveur" ]; then
    kill "$serveur" 2>/dev/null || true
    wait "$serveur" 2>/dev/null || true
    serveur=
  fi
  if [ -n "$grego" ]; then
    kill "$grego" 2>/dev/null || true
    wait "$grego" 2>/dev/null || true
    grego=
  fi
  rm -rf "$travail"
}
trap finir EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir "$travail/donnees"
cp -r --no-preserve=mode "$donnees_source/." "$travail/donnees"

echec () {
  echo "web-gregobase : $*" >&2
  if [ -f "$travail/serveur.log" ]; then tail -n 20 "$travail/serveur.log" >&2; fi
  if [ -f "$travail/grego.log" ]; then tail -n 20 "$travail/grego.log" >&2; fi
  exit 1
}

# Serveur GregoBase factice.
port_grego=$((30000 + RANDOM % 20000))
cat > "$travail/grego.py" <<'PY'
import http.server, sys
port = int(sys.argv[1])
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass
    def do_GET(self):
        if self.path == '/chant/356/gabc':
            corps = b"name:Test;\n% https://gregobase.net/chant/356\n%%\n(c4) A(g)men(g.) (::)\n"
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain')
            self.end_headers()
            self.wfile.write(corps)
            return
        if self.path == '/chant/259/gabc':
            corps = b'This chant has 2 GABC elements: choose one with &elem=1 to 2'
            self.send_response(400)
            self.send_header('Content-Type', 'text/plain')
            self.end_headers()
            self.wfile.write(corps)
            return
        if self.path == '/chant/259/gabc?elem=1':
            corps = b"name:Kyrie I;\n% https://gregobase.net/chant/259\n%%\n(c4) Ky(f)ri(g)e(h.) (::)\n"
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain')
            self.end_headers()
            self.wfile.write(corps)
            return
        if self.path == '/chant/259/gabc?elem=2':
            corps = b"name:Kyrie I;\n% https://gregobase.net/chant/259\n%%\n(c4) Chri(h)ste(g.) (::)\n"
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain')
            self.end_headers()
            self.wfile.write(corps)
            return
        if self.path == '/chant/358/gabc':
            # Etoile dans le texte chante : doit devenir <c>✳</c>.
            corps = b"name:Star;\n%%\n(c4) A(g)men(g) *(::)\n"
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain')
            self.end_headers()
            self.wfile.write(corps)
            return
        if self.path == '/chant/260/gabc':
            corps = b'This chant has 2 GABC elements: choose one with &elem=1 to 2'
            self.send_response(400)
            self.send_header('Content-Type', 'text/plain')
            self.end_headers()
            self.wfile.write(corps)
            return
        if self.path == '/chant/260/gabc?elem=1':
            corps = b"name:Sanctus;\n%%\n(c4) SAn(g)ctus(g.) (::)\n"
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain')
            self.end_headers()
            self.wfile.write(corps)
            return
        if self.path == '/chant/260/gabc?elem=2':
            corps = b"name:Sanctus;\n%%\n(c4) BE(g)ne(g)dic(g.) (::)\n"
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain')
            self.end_headers()
            self.wfile.write(corps)
            return
        if self.path == '/chant/777/gabc':
            corps = b"pas de separateur"
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain')
            self.end_headers()
            self.wfile.write(corps)
            return
        if self.path.startswith('/chant/') and self.path.endswith('/gabc'):
            corps = b'Wrong id'
            self.send_response(404)
            self.send_header('Content-Type', 'text/plain')
            self.end_headers()
            self.wfile.write(corps)
            return
        self.send_response(404)
        self.end_headers()
http.server.HTTPServer(('127.0.0.1', port), H).serve_forever()
PY
python3 "$travail/grego.py" "$port_grego" >"$travail/grego.log" 2>&1 &
grego=$!

demarrer () {
  local essai i
  for essai in 1 2 3 4 5; do
    port=$((20000 + RANDOM % 20000))
    url=http://127.0.0.1:$port
    set -m
    SCRIPTORIUM_GREGOBASE="http://127.0.0.1:$port_grego" \
      sh "$exe" web --sans-navigateur --donnees "$travail/donnees" \
      --modele "$modele" --port "$port" > "$travail/serveur.log" 2>&1 &
    serveur=$!
    set +m
    for i in $(seq 100); do
      if grep -q "^scriptorium : $url/" "$travail/serveur.log"; then return 0; fi
      kill -0 "$serveur" 2>/dev/null || break
      sleep 0.1
    done
    kill "$serveur" 2>/dev/null || true
    wait "$serveur" 2>/dev/null || true
    serveur=
  done
  echec "serveur non démarré"
}

obtenir () {
  local attendu=$1 chemin=$2 code
  shift 2
  code=$(curl -s --max-time 10 -o "$travail/reponse" -w '%{http_code}' "$@" "$url$chemin")
  [ "$code" = "$attendu" ] || echec "$chemin $* : code $code (attendu $attendu)"
}
poster () {
  local attendu=$1 chemin=$2
  shift 2
  obtenir "$attendu" "$chemin" -H "Origin: $url" "$@"
}
contient () {
  grep -q -- "$1" "$travail/reponse" || echec "« $1 » absent de la réponse"
}
absent () {
  if grep -q -- "$1" "$travail/reponse"; then echec "« $1 » présent alors qu’il ne devrait pas"; fi
}

demarrer

# Document libre avec un chant GABC cité.
mkdir -p "$travail/donnees/documents/grego/libre/gabc"
cat > "$travail/donnees/documents/grego/reglages.json" <<'JSON'
{"type":"libre","titre":"grego"}
JSON
cat > "$travail/donnees/documents/grego/libre/gabc/chant.gabc" <<'GABC'
name:Ancien;
%%
(c4) An(f)ci(g)en(h.) (::)
GABC
cat > "$travail/donnees/documents/grego/libre/document.sil" <<'SIL'
\begin[papersize=a5]{document}
\use[module=packages.gabc]
\cantus{gabc/chant.gabc}
\end{document}
SIL

# Page d'édition du GABC : champ et bouton présents.
obtenir 200 '/doc?nom=grego&fichier=gabc/chant.gabc'
contient 'id="id-gregobase"'
contient 'id="recuperer-gregobase"'
contient 'Récupérer depuis GregoBase'

# Récupération réussie.
avant=$(sha256sum "$travail/donnees/documents/grego/libre/gabc/chant.gabc" | awk '{print $1}')
poster 200 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d fichier=gabc/chant.gabc -d id=356
contient '"id":356'
contient 'A(g)men'

# Le fichier sur disque est inchangé.
apres=$(sha256sum "$travail/donnees/documents/grego/libre/gabc/chant.gabc" | awk '{print $1}')
[ "$avant" = "$apres" ] || echec "le fichier GABC a changé sur disque"

# Identifiant mémorisé : rechargement de /doc.
obtenir 200 '/doc?nom=grego&fichier=gabc/chant.gabc'
contient 'value="356"'
contient 'corriger-gregobase'

# Id inexistant (GregoBase renvoie 404).
poster 404 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d fichier=gabc/chant.gabc -d id=99999
contient 'GregoBase n’a pas de chant 99999'

# Id invalides.
poster 400 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d fichier=gabc/chant.gabc -d id=0
poster 400 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d fichier=gabc/chant.gabc -d id=12a
poster 400 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d fichier=gabc/chant.gabc -d 'id=../1'

# Réponse sans %%.
poster 502 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d fichier=gabc/chant.gabc -d id=777

# Récupération d'un chant à deux éléments (assemblage).
poster 200 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d fichier=gabc/chant.gabc -d id=259
contient '"id":259'
contient 'Ky(f)ri(g)e'
contient 'Chri(h)ste'

# Etoile du texte chanté remplacée (remplacer_etoiles_paroles).
poster 200 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d fichier=gabc/chant.gabc -d id=358
contient '<c>✳</c>'

# Assemblage multi-éléments : seconde majuscule des éléments suivants abaissée.
poster 200 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d fichier=gabc/chant.gabc -d id=260
contient 'SAn(g)ctus'
contient 'Be(g)ne(g)dic'

echo "web-gregobase : réussi"
