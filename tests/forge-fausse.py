#!/usr/bin/env python3
# Fausse forge (GitHub/GitLab/Gitea) pour les essais de publication.
#   forge-fausse.py GIT_HTTP_BACKEND RACINE FICHIER_PORT [FICHIER_JOURNAL]
import http.server, socketserver, json, os, subprocess, sys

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
    def _git(self):
        path = self.path.split("?")[0]
        env = dict(os.environ)
        env.pop("GIT_EXEC_PATH", None)
        env.pop("GIT_SSL_CAINFO", None)
        env.update(GIT_PROJECT_ROOT=root, GIT_HTTP_EXPORT_ALL="1",
                   PATH_INFO=path, QUERY_STRING=self.path.partition("?")[2],
                   REQUEST_METHOD=self.command,
                   CONTENT_TYPE=self.headers.get("Content-Type", ""),
                   REMOTE_USER="moi")
        ln = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(ln) if ln else b""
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
        if self.path.split("?")[0].endswith(".git") or ".git/" in self.path:
            self._git()
            return
        self._send(404, {"message": "not found"})
    def do_POST(self):
        path = self.path.split("?")[0]
        if path.endswith(".git") or ".git/" in path or path.endswith("git-upload-pack") or path.endswith("git-receive-pack"):
            self._git()
            return
        ln = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(ln).decode() if ln else ""
        auth = self.headers.get("Authorization", "")
        journaliser(self.command, path, body.replace(TOKEN, "***"))
        if path in ("/user/repos", "/api/v3/user/repos", "/api/v1/user/repos", "/api/v4/projects"):
            # auth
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
        http.server.HTTPServer.server_bind(self)
        self.server_name = "127.0.0.1"
        self.server_port = self.server_address[1]

httpd = Srv(("127.0.0.1", 0), H)
with open(portfile, "w") as f:
    f.write(str(httpd.server_address[1]) + "\n")
httpd.serve_forever()