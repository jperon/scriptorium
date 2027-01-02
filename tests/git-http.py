#!/usr/bin/env python3
# Sert un dépôt nu par HTTP via le git-http-backend de l'hôte, sur
# 127.0.0.1, avec authentification Basic (« moi » / « jeton »).
#
#   git-http.py GIT_HTTP_BACKEND RACINE FICHIER_PORT
#
# RACINE est le dossier qui contient le dépôt nu (par exemple depot.git) ;
# FICHIER_PORT reçoit le port choisi par le système dès le serveur prêt.
# Repris de l'essai mis au point à la main, avec port système et lecture
# des corps en douceur (transferts chunked compris, Python ≥ 3.7).
import base64
import http.server
import os
import socketserver
import subprocess
import sys


def main():
    if len(sys.argv) != 4:
        print("usage : git-http.py GIT_HTTP_BACKEND RACINE FICHIER_PORT", file=sys.stderr)
        return 2
    backend, racine, fichier_port = sys.argv[1:4]
    utilisateur = os.environ.get("GIT_HTTP_UTILISATEUR", "moi")
    jeton = os.environ.get("GIT_HTTP_JETON", "jeton")
    attendu = "Basic " + base64.b64encode((utilisateur + ":" + jeton).encode()).decode("ascii")

    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def _corps(self):
            if (self.headers.get("Transfer-Encoding") or "").lower() == "chunked":
                morceaux = []
                while True:
                    ligne = self.rfile.readline().strip()
                    taille = int(ligne.split(b";")[0], 16)
                    if taille == 0:
                        # Éventuels en-têtes finaux, jusqu'à la ligne vide.
                        while True:
                            trailer = self.rfile.readline()
                            if trailer in (b"\r\n", b"\n", b""):
                                break
                        break
                    morceaux.append(self.rfile.read(taille))
                    self.rfile.readline()  # CRLF après le morceau
                return b"".join(morceaux)
            return self.rfile.read(int(self.headers.get("Content-Length") or 0))

        def _go(self):
            if self.headers.get("Authorization") != attendu:
                self.send_response(401)
                self.send_header("WWW-Authenticate", 'Basic realm="essai"')
                self.send_header("Content-Length", "0")
                self.end_headers()
                return
            chemin, _, requete = self.path.partition("?")
            corps = self._corps()
            # Le backend est celui de l'hôte : sans GIT_EXEC_PATH ni
            # GIT_SSL_CAINFO du git portable (exportés par git.sh),
            # sinon il chercherait ses programmes au mauvais endroit.
            env = dict(os.environ)
            env.pop("GIT_EXEC_PATH", None)
            env.pop("GIT_SSL_CAINFO", None)
            env.update(
                GIT_PROJECT_ROOT=racine,
                GIT_HTTP_EXPORT_ALL="1",
                PATH_INFO=chemin,
                QUERY_STRING=requete,
                REQUEST_METHOD=self.command,
                CONTENT_TYPE=self.headers.get("Content-Type", ""),
                REMOTE_USER="moi",
                CONTENT_LENGTH=str(len(corps)),
                HTTP_CONTENT_ENCODING=self.headers.get("Content-Encoding", ""),
            )
            sortie = subprocess.run([backend], input=corps, env=env,
                                    stdout=subprocess.PIPE).stdout
            entetes, separateur, corps_reponse = sortie.partition(b"\r\n\r\n")
            if not separateur:
                entetes, _, corps_reponse = sortie.partition(b"\n\n")
            statut = 200
            autres = []
            for ligne in entetes.decode("iso-8859-1").splitlines():
                nom, _, valeur = ligne.partition(": ")
                if nom.lower() == "status":
                    statut = int(valeur.split()[0])
                elif nom and nom.lower() != "content-length":
                    autres.append((nom, valeur))
            self.send_response(statut)
            for nom, valeur in autres:
                self.send_header(nom, valeur)
            self.send_header("Content-Length", str(len(corps_reponse)))
            self.end_headers()
            if corps_reponse:
                self.wfile.write(corps_reponse)

        do_GET = _go
        do_POST = _go

    # Évite la résolution inverse du nom, très lente sur macOS et Windows.
    class ServeurSansResolutionInverse(http.server.ThreadingHTTPServer):
        def server_bind(self):
            socketserver.TCPServer.server_bind(self)
            self.server_name = "127.0.0.1"
            self.server_port = self.server_address[1]

    serveur = ServeurSansResolutionInverse(("127.0.0.1", 0), Handler)
    with open(fichier_port, "w", encoding="ascii") as fichier:
        fichier.write("%d\n" % serveur.server_address[1])
    serveur.serve_forever()


if __name__ == "__main__":
    sys.exit(main())
