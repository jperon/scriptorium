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
import http.server, sys, os
port = int(sys.argv[1])
export_path = sys.argv[2] if len(sys.argv) > 2 else None
compteur_path = sys.argv[3] if len(sys.argv) > 3 else None
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass
    def do_GET(self):
        if self.path == '/downloads/gregobase.json.gz' and export_path:
            with open(export_path, 'rb') as f:
                corps = f.read()
            if compteur_path:
                n = 0
                if os.path.exists(compteur_path):
                    n = int(open(compteur_path).read().strip() or '0')
                open(compteur_path, 'w').write(str(n + 1))
            self.send_response(200)
            self.send_header('Content-Type', 'application/gzip')
            self.end_headers()
            self.wfile.write(corps)
            return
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
python3 "$travail/grego.py" "$port_grego" "$travail/export.json.gz" "$travail/export.count" >"$travail/grego.log" 2>&1 &
grego=$!
for _ in $(seq 100); do
  (exec 3<>"/dev/tcp/127.0.0.1/$port_grego") 2>/dev/null && break
  sleep 0.05
done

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
contient 'href="https://gregobase.net/chant/356/edit"'

# Chant ouvert seul (partie, sans fichier).
obtenir 200 '/doc?nom=grego&partie=gabc/chant.gabc'
contient 'value="356"'
poster 200 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d partie=gabc/chant.gabc -d fichier= -d id=356
contient '"id":356'
poster 400 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d fichier= -d id=356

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
contient '\\u2733'

# Assemblage multi-éléments : seconde majuscule des éléments suivants abaissée.
poster 200 /gregobase/recuperer -H 'X-Scriptorium: 1' \
  -d nom=grego -d fichier=gabc/chant.gabc -d id=260
contient 'SAn(g)ctus'
contient 'Be(g)ne(g)dic'


# --- Actualisation en lot ---------------------------------------------------

# Prépare un document avec plusieurs chants.
mkdir -p "$travail/donnees/documents/lot/libre/gabc"
cat > "$travail/donnees/documents/lot/reglages.json" <<'JSON'
{"type":"libre","titre":"lot"}
JSON
# Chant 100 : différence seulement de casse/accents sur le premier mot.
cat > "$travail/donnees/documents/lot/libre/gabc/100.gabc" <<'GABC'
name:Populus;
%%
(c4) PO(g)pu(g)lus(g) Do(h)mi(i)nus(j) *(::)
GABC
# Chant 200 : différence réelle (note changée), avec empreinte mémorisée.
cat > "$travail/donnees/documents/lot/libre/gabc/200.gabc" <<'GABC'
name:Ancien;
%%
(c4) An(f)ci(g)en(h.) (::)
GABC
# Chant 300 : différence réelle mais non coché / modifié ici.
cat > "$travail/donnees/documents/lot/libre/gabc/300.gabc" <<'GABC'
name:Autre;
%%
(c4) Au(f)tre(g) chant(h.) (::)
GABC
cat > "$travail/donnees/documents/lot/libre/document.sil" <<'SIL'
\begin[papersize=a5]{document}
\use[module=packages.gabc]
\cantus{gabc/100.gabc}
\include[src=partes/a.sil]
\cantus{gabc/300.gabc}
\end{document}
SIL

# Le chant 200 est cité par une sous-partie, pas par le maître.
mkdir -p "$travail/donnees/documents/lot/libre/partes"
printf '%s\n' '\begin{document}' '\cantus{gabc/200.gabc}' '\end{document}' \
  > "$travail/donnees/documents/lot/libre/partes/a.sil"

# Mémorise l'empreinte de 200 (comme récupéré précédemment) pour qu'il soit coché.
emp200=$(python3 -c "import hashlib; t=open('$travail/donnees/documents/lot/libre/gabc/200.gabc','rb').read(); print(hashlib.sha256(t).hexdigest())")
cat > "$travail/donnees/documents/lot/libre/gregobase.json" <<JSON
{"chants":{"gabc/200.gabc":{"id":200,"empreinte":"$emp200"},"gabc/300.gabc":{"id":300,"empreinte":"empreinte-ancienne"}}}
JSON

# Fabrique l'export gzip.
python3 - "$travail" <<'PY2'
import gzip, json, os, sys
travail = sys.argv[1]
export = {"chants":[
  {"id":100,"incipit":"Populus","gabc":{"elements":[
    {"type":"gabc","content":"name:Populus;\n%%\n(c4) Pó(g)pu(g)lus(g) Do(h)mi(i)nus(j) *(::)\n"}
  ]}},
  {"id":200,"incipit":"Ancien","gabc":{"elements":[
    # Comme dans l'export réel : ni en-tête ni « %% », et plusieurs éléments.
    {"type":"tex","content":"ignoré"},
    {"type":"gabc","content":"(c4) An(f)ci(g)en(g.) (::)\r\n"},
    {"type":"gabc","content":"(c4) 2. Se(f)cún(g)dus(g.) (::)"}
  ]}},
  {"id":300,"incipit":"Autre","gabc":{"elements":[
    {"type":"gabc","content":"name:Autre;\n%%\n(c4) Au(f)tre(g) chant(g.) (::)\n"}
  ]}},
]}
with gzip.open(os.path.join(travail, 'export.json.gz'), 'wb') as f:
    f.write(json.dumps(export).encode('utf-8'))
PY2

# La page d'actualisation n'accède pas au réseau et liste les chants.
obtenir 200 '/gregobase/actualiser?nom=lot'
contient 'Comparer avec GregoBase'
contient '3 chant(s) GABC'

# Comparaison : seule la différence réelle apparaît (pas la casse seule).
poster 200 /gregobase/comparer -H 'X-Scriptorium: 1' -d nom=lot
contient 'Ancien'
contient 'gabc/200.gabc'
contient 'gabc/300.gabc'
# Le chant 100 (casse seule) ne doit pas être proposé.
if grep -q 'gabc/100.gabc' "$travail/reponse"; then echec "casse seule proposée"; fi
# 200 a une empreinte connue identique -> coché ; 300 modifié ici -> mention.
contient 'modifié ici'

# Export servi une seule fois jusqu'ici.
[ "$(cat "$travail/export.count")" = "1" ] || echec "export pas servi 1 fois"

# Deuxième comparaison : l'export en cache n'est pas re-téléchargé.
poster 200 /gregobase/comparer -H 'X-Scriptorium: 1' -d nom=lot
[ "$(cat "$travail/export.count")" = "1" ] || echec "export re-téléchargé"

# Récupère les empreintes vues pour l'application.
emp200_vu=$(python3 -c "import hashlib; t=open('$travail/donnees/documents/lot/libre/gabc/200.gabc','rb').read(); print(hashlib.sha256(t).hexdigest())")
emp300_vu=$(python3 -c "import hashlib; t=open('$travail/donnees/documents/lot/libre/gabc/300.gabc','rb').read(); print(hashlib.sha256(t).hexdigest())")

# Application : coche 200 seulement, pas 300.
poster 200 /gregobase/appliquer -H 'X-Scriptorium: 1' \
  -d nom=lot \
  -d "fichier=gabc/200.gabc" \
  --data-urlencode "vu=gabc/200.gabc|$emp200_vu" \
  --data-urlencode "vu=gabc/300.gabc|$emp300_vu"
contient '1 chant(s) actualisé(s)'
contient '0 ignoré(s)'

# 200 a été mis à jour.
grep -q 'An(f)ci(g)en(g.)' "$travail/donnees/documents/lot/libre/gabc/200.gabc" || echec "200 non mis à jour"
grep -q '2. Se(f)cún(g)dus(g.)' "$travail/donnees/documents/lot/libre/gabc/200.gabc" || echec "second élément de 200 perdu"
grep -q '^name:Ancien;' "$travail/donnees/documents/lot/libre/gabc/200.gabc" || echec "en-tête de 200 perdu"
# 300 inchangé.
grep -q 'Au(f)tre(g) chant(h.)' "$travail/donnees/documents/lot/libre/gabc/300.gabc" || echec "300 modifié alors que non coché"

# Version précédente conservée pour 200.
python3 - "$travail" <<'PY2'
import os, sys
travail = sys.argv[1]
base = os.path.join(travail, 'donnees/documents/lot/libre/versions')
trouve = False
for root, dirs, files in os.walk(base):
    for fn in files:
        p = os.path.join(root, fn)
        t = open(p,'rb').read()
        if b'An(f)ci(g)en(h.)' in t:
            trouve = True
if not trouve:
    raise SystemExit('version precedente de 200 absente')
PY2

# Chemin ../x refusé.
poster 200 /gregobase/appliquer -H 'X-Scriptorium: 1' \
  -d nom=lot \
  -d "fichier=../x.gabc" \
  --data-urlencode "vu=../x.gabc|0000"
contient '0 chant(s) actualisé(s)'
contient 'non autorisé'

echo "web-gregobase : réussi"
