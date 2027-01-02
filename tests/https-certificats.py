#!/usr/bin/env python3
# Sert, sur 127.0.0.1, un serveur HTTPS par certificat donné : pour
# chaque préfixe, <préfixe>.pem et <préfixe>.key dans DOSSIER, et une
# réponse 404 à tout GET (le TLS est déjà prouvé si git répond alors
# « repository … not found »).
#
#   https-certificats.py FICHIER_PORTS DOSSIER PREFIXE...
#
# FICHIER_PORTS reçoit une ligne « préfixe port » par serveur, dans
# l'ordre des préfixes : le fichier est écrit en entier sous un nom
# temporaire, puis renommé d'un coup, pour n'être jamais lu à moitié.
import http.server
import os
import socketserver
import ssl
import sys
import threading


def main():
    if len(sys.argv) < 4:
        print("usage : https-certificats.py FICHIER_PORTS DOSSIER PREFIXE...", file=sys.stderr)
        return 2
    fichier_ports, dossier = sys.argv[1], sys.argv[2]
    prefixes = sys.argv[3:]

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            self.send_error(404)

        def log_message(self, *args):
            pass

    # Évite la résolution inverse du nom, très lente sur macOS et Windows.
    class Serveur(http.server.ThreadingHTTPServer):
        def server_bind(self):
            socketserver.TCPServer.server_bind(self)
            self.server_name = "127.0.0.1"
            self.server_port = self.server_address[1]

        def handle_error(self, requete, adresse):
            pass

    serveurs = []
    fils = []
    for prefixe in prefixes:
        serveur = Serveur(("127.0.0.1", 0), Handler)
        contexte = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        contexte.load_cert_chain(
            os.path.join(dossier, prefixe + ".pem"),
            os.path.join(dossier, prefixe + ".key"),
        )
        serveur.socket = contexte.wrap_socket(
            serveur.socket, server_side=True, do_handshake_on_connect=False
        )
        fil = threading.Thread(target=serveur.serve_forever, daemon=True)
        fil.start()
        serveurs.append(serveur)
        fils.append(fil)

    temporaire = fichier_ports + ".tmp"
    with open(temporaire, "w", encoding="ascii") as fichier:
        for prefixe, serveur in zip(prefixes, serveurs):
            fichier.write("%s %d\n" % (prefixe, serveur.server_port))
    os.replace(temporaire, fichier_ports)

    for fil in fils:
        fil.join()
    return 0


if __name__ == "__main__":
    sys.exit(main())
