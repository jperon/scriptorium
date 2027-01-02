#!/usr/bin/env python3
# Fausse forge (GitHub/GitLab/Gitea) pour les essais de publication.
#   forge-fausse.py GIT_HTTP_BACKEND RACINE FICHIER_PORT [FICHIER_JOURNAL]
import http.server, socketserver, json, os, subprocess, sys, base64

if len(sys.argv) < 4:
    print("usage : forge-fausse.py GIT_HTTP_BACKEND RACINE FICHIER_PORT [FICHIER_JOURNAL]", file=sys.stderr)
    sys.exit(2)
backend = sys.argv[1]
root = sys.argv[2]
portfile = sys.argv[3]
logfile = sys.argv[4] if len(sys.argv) > 4 else None
os.makedirs(root, exist_ok=True)
TOKEN = os.environ.get("FORGE_JETON", "TOKEN123")

GIT_BACKEND = backend

def journaliser(methode, chemin, corps):
    if not logfile:
        return
    try:
        with open(logfile, "a", encoding="utf-8") as f:
            f.write(methode + " " + chemin + "\n")
            f.write("corps=" + corps + "\n")
    except Exception:
        pass

class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass
    def _send(self, code, obj):
        data = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
    def _lire_corps(self):
        te = (self.headers.get("Transfer-Encoding") or "").lower()
        if te == "chunked":
            morceaux = []
            while True:
                ligne = self.rfile.readline().strip()
                try:
                    taille = int(ligne.split(b";")[0], 16)
                except Exception:
                    break
                if taille == 0:
                    while True:
                        t = self.rfile.readline()
                        if t in (b"\r\n", b"\n", b""):
                            break
                    break
                morceaux.append(self.rfile.read(taille))
                self.rfile.readline()
            return b"".join(morceaux)
        ln = int(self.headers.get("Content-Length", "0") or "0")
        return self.rfile.read(ln) if ln else b""

    def _git(self):
        auth = self.headers.get("Authorization", "")
        if not auth.startswith("Basic "):
            self.send_response(401)
            self.send_header("WWW-Authenticate", 'Basic realm="essai"')
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        try:
            dec = base64.b64decode(auth[6:]).decode("utf-8", "replace")
        except Exception:
            dec = ""
        if ":" not in dec or dec.split(":", 1)[1] != TOKEN:
            self.send_response(401)
            self.send_header("WWW-Authenticate", 'Basic realm="essai"')
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        path = self.path.split("?")[0]
        env = dict(os.environ)
        env.pop("GIT_EXEC_PATH", None)
        env.pop("GIT_SSL_CAINFO", None)
        env.update(GIT_PROJECT_ROOT=root, GIT_HTTP_EXPORT_ALL="1",
                   PATH_INFO=path, QUERY_STRING=self.path.partition("?")[2],
                   REQUEST_METHOD=self.command,
                   CONTENT_TYPE=self.headers.get("Content-Type", ""),
                   REMOTE_USER="moi")
        body = self._lire_corps()
        env["CONTENT_LENGTH"] = str(len(body))
        proc = subprocess.run([GIT_BACKEND], input=body, env=env, stdout=subprocess.PIPE)
        out = proc.stdout
        head, sep, resp = out.partition(b"\r\n\r\n")
        if not sep:
            head, sep, resp = out.partition(b"\n\n")
        status = 200
        others = []
        for line in head.decode("iso-8859-1").splitlines():
            n, _, v = line.partition(": ")
            if n.lower() == "status":
                status = int(v.split()[0])
            elif n and n.lower() != "content-length":
                others.append((n, v))
        self.send_response(status)
        for n, v in others:
            self.send_header(n, v)
        self.send_header("Content-Length", str(len(resp)))
        self.end_headers()
        if resp:
            self.wfile.write(resp)
    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/other":
            journaliser("GET", path, "")
        if path.endswith(".git") or ".git/" in path:
            self._git()
            return
        self._send(404, {"message": "not found"})
    def do_POST(self):
        path = self.path.split("?")[0]
        if path.endswith(".git") or ".git/" in path or path.endswith("git-upload-pack") or path.endswith("git-receive-pack"):
            self._git()
            return
        body_bytes = self._lire_corps()
        body = body_bytes.decode("utf-8", "replace")
        auth = self.headers.get("Authorization", "")
        journaliser(self.command, path, body)
        if path in ("/api/v3/user/repos", "/api/v1/user/repos", "/api/v4/projects"):
            # auth
            if path == "/api/v3/user/repos":
                if self.headers.get("Accept", "") != "application/vnd.github+json":
                    self._send(400, {"message": "bad accept"}); return
                if self.headers.get("X-GitHub-Api-Version", "") != "2022-11-28":
                    self._send(400, {"message": "bad api version"}); return
            if path == "/api/v4/projects":
                if self.headers.get("PRIVATE-TOKEN", "") != TOKEN:
                    if self.headers.get("PRIVATE-TOKEN", "") == "sans-droit":
                        self._send(403, {"message": "forbidden"}); return
                    self._send(401, {"message": "unauthorized"}); return
            else:
                expected = "token " + TOKEN if path.startswith("/api/v1") else "Bearer " + TOKEN
                if auth != expected:
                    if auth in ("Bearer sans-droit", "token sans-droit"):
                        self._send(403, {"message": "forbidden"}); return
                    self._send(401, {"message": "bad creds"}); return
            data = json.loads(body) if body else {}
            name = data.get("name") or data.get("path")
            if name == "absent":
                self._send(404, {"message": "not found"}); return
            if name == "pris":
                if path.startswith("/api/v4"):
                    self._send(400, {"message": "has already been taken"}); return
                if path.startswith("/api/v1"):
                    self._send(409, {"message": "already exists"}); return
                self._send(422, {"message": "validation failed"}); return
            if name == "ailleurs":
                if path.startswith("/api/v4"):
                    self._send(201, {"http_url_to_repo": "http://other.example.com/foo.git", "web_url": "http://other.example.com/foo"}); return
                self._send(201, {"clone_url": "http://other.example.com/foo.git", "html_url": "http://other.example.com/foo"}); return
            if name == "redirige":
                self.send_response(302)
                self.send_header("Location", "/other")
                self.end_headers()
                return
            repo = os.path.join(root, name + ".git")
            if not os.path.exists(repo):
                subprocess.run(["git", "init", "--bare", repo], check=True, capture_output=True)
                subprocess.run(["git", "--git-dir", repo, "config", "http.receivepack", "true"], check=True, capture_output=True)
            clone = "http://127.0.0.1:%d/%s.git" % (self.server.server_port, name)
            page = "http://127.0.0.1:%d/%s" % (self.server.server_port, name)
            if path.startswith("/api/v4"):
                self._send(201, {"http_url_to_repo": clone, "web_url": page}); return
            self._send(201, {"clone_url": clone, "html_url": page}); return
        self._send(404, {"message": "not found"})

class Srv(http.server.ThreadingHTTPServer):
    def server_bind(self):
        # Évite la résolution inverse du nom, très lente sur macOS et Windows.
        socketserver.TCPServer.server_bind(self)
        self.server_name = "127.0.0.1"
        self.server_port = self.server_address[1]

httpd = Srv(("127.0.0.1", 0), H)
with open(portfile, "w") as f:
    f.write(str(httpd.server_address[1]) + "\n")
httpd.serve_forever()