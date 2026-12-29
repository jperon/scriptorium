#!/usr/bin/env python3
"""Refait les captures d'écran et les exemples gravés du guide d'aide.

    python3 scripts/captures-aide.py EXECUTABLE PORT DONNEES_MODELE

Lance EXECUTABLE (scriptorium.com) sur un dossier de données temporaire, copie
des seules données du modèle (cache/, ordo/, profils/, ressources/, polices/)
depuis DONNEES_MODELE, grave tous les exemples de
lua/scriptorium/web/aide/exemples.moon et refait les captures d'écran dans
web/aide/. Le serveur est arrêté par POST /quitter et le dossier temporaire
est supprimé.
"""

import http.client
import json
import os
import pathlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import urllib.parse

CHROMIUM = "/run/current-system/sw/bin/chromium"
RACINE = pathlib.Path(__file__).resolve().parent.parent
DEST = RACINE / "web" / "aide"

MAGICK = shutil.which("magick") or shutil.which("convert")
if not MAGICK:
    sys.exit("captures-aide : magick ou convert est nécessaire")


def executer(args, **kwargs):
    return subprocess.run([str(a) for a in args], check=True, **kwargs)


def magick(*args):
    executer([MAGICK, *args])


class Serveur:
    def __init__(self, exe, port, donnees_source, temporaire):
        self.exe = exe
        self.port = port
        self.base = "http://127.0.0.1:%d" % port
        self.tmp = temporaire
        self.donnees = temporaire / "donnees"
        self.donnees.mkdir()
        for nom in ("cache", "ordo", "profils", "ressources", "polices"):
            source = donnees_source / nom
            if source.exists():
                shutil.copytree(source, self.donnees / nom, symlinks=False)
        self.home = temporaire / "accueil"
        self.home.mkdir()
        self.log = open(temporaire / "serveur.log", "w")
        env = os.environ.copy()
        env["HOME"] = str(self.home)
        self.proc = subprocess.Popen(
            ["sh", str(exe), "web", "--sans-navigateur",
             "--donnees", str(self.donnees), "--port", str(port)],
            stdout=self.log, stderr=subprocess.STDOUT, start_new_session=True,
            env=env, cwd=temporaire)

    def attendre_demarrage(self, limite=30):
        fin = time.time() + limite
        while time.time() < fin:
            if self.proc.poll() is not None:
                self.log.flush()
                raise RuntimeError("serveur arrêté au démarrage :\n" +
                                   (self.tmp / "serveur.log").read_text())
            try:
                code, _, _ = self.requete("GET", "/")
                if code == 200:
                    return
            except OSError:
                pass
            time.sleep(0.1)
        raise RuntimeError("serveur non démarré")

    def requete(self, methode, chemin, corps=None, entetes=None):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=120)
        en_tete = {"Host": "127.0.0.1:%d" % self.port}
        if entetes:
            en_tete.update(entetes)
        if methode == "POST":
            en_tete["Origin"] = self.base
            if "Content-Type" not in en_tete:
                en_tete["Content-Type"] = "application/x-www-form-urlencoded"
        if corps is not None and "Content-Length" not in en_tete:
            en_tete["Content-Length"] = str(len(corps))
        conn.request(methode, chemin, body=corps, headers=en_tete)
        reponse = conn.getresponse()
        donnees = reponse.read()
        entetes_lus = {k.lower(): v for k, v in reponse.getheaders()}
        code = reponse.status
        conn.close()
        return code, entetes_lus, donnees

    def poster(self, chemin, champs, fichier=None, attendu=(303,)):
        if fichier:
            nom_fichier, contenu, type_contenu = fichier
            frontiere = "----captures-aide"
            corps = (
                ("--%s\r\nContent-Disposition: form-data; name=\"fichier\"; "
                 "filename=\"%s\"\r\nContent-Type: %s\r\n\r\n" %
                 (frontiere, nom_fichier, type_contenu)).encode() +
                contenu + ("\r\n--%s--\r\n" % frontiere).encode())
            code, entetes, donnees = self.requete(
                "POST", chemin, corps,
                {"Content-Type": "multipart/form-data; boundary=" + frontiere})
        else:
            corps = urllib.parse.urlencode(champs).encode()
            code, entetes, donnees = self.requete("POST", chemin, corps)
        if code not in attendu:
            raise RuntimeError("POST %s : code %d\n%s" %
                               (chemin, code, donnees[:500].decode("utf-8", "replace")))
        return entetes, donnees

    def creer(self, titre, modele, **extra):
        champs = {"titre": titre, "modele": modele}
        champs.update(extra)
        entetes, _ = self.poster("/documents", champs)
        location = entetes.get("location", "")
        query = urllib.parse.urlparse(location).query
        nom = urllib.parse.parse_qs(query).get("nom", [""])[0]
        if not nom:
            raise RuntimeError("création sans identifiant : " + location)
        return nom

    def etat(self, nom, partie=None):
        chemin = "/etat?nom=" + urllib.parse.quote(nom)
        if partie:
            chemin += "&partie=" + urllib.parse.quote(partie)
        code, _, donnees = self.requete("GET", chemin)
        if code != 200:
            raise RuntimeError("GET /etat : code %d" % code)
        return json.loads(donnees.decode("utf-8"))

    def attendre_fin(self, nom, partie=None, limite=180):
        fin = time.time() + limite
        while time.time() < fin:
            e = self.etat(nom, partie)
            if e.get("etat") in ("fini", "echec", "arrete", "interrompu"):
                if e.get("etat") != "fini":
                    raise RuntimeError("gravure de %s : %s\n%s" %
                                       (nom, e.get("etat"), e.get("journal", "")[-1500:]))
                return e
            time.sleep(0.2)
        raise RuntimeError("gravure de %s : délai dépassé" % nom)

    def graver_exemple(self, nom, source, pdf_cible):
        corps = urllib.parse.urlencode({"source": source, "graver": "1"}).encode()
        code, _, donnees = self.requete(
            "POST", "/doc?nom=" + urllib.parse.quote(nom), corps)
        if code != 303:
            raise RuntimeError("exemple %s : code %d\n%s" %
                               (nom, code, donnees[:500].decode("utf-8", "replace")))
        self.attendre_fin(nom)
        pdf = self.donnees / "documents" / nom / "libre" / "document.pdf"
        shutil.copyfile(pdf, pdf_cible)

    def arreter(self):
        try:
            self.requete("POST", "/quitter", b"",
                         {"Content-Length": "0"})
            self.proc.wait(timeout=15)
        except Exception:
            try:
                os.killpg(self.proc.pid, signal.SIGTERM)
            except Exception:
                pass
            try:
                self.proc.wait(timeout=5)
            except Exception:
                try:
                    os.killpg(self.proc.pid, signal.SIGKILL)
                except Exception:
                    pass
        finally:
            self.log.close()


def generer_image_png(destination):
    """Petite image bleue pour l'exemple « Image jointe »."""
    magick("-size", "320x180", "xc:#eef3fb",
           "-fill", "#2a4d8f", "-stroke", "#1b3059", "-strokewidth", "4",
           "-draw", "roundrectangle 14,14 306,166 18,18",
           "-fill", "#ffffff", "-stroke", "none",
           "-draw", "circle 160,90 160,42",
           "-fill", "#2a4d8f",
           "-draw", "circle 160,90 160,72",
           "-fill", "#ffffff",
           "-draw", "circle 132,62 132,54",
           "-draw", "circle 188,62 188,54",
           destination)


def pdf_vers_webp(pdf, sortie, mode="", pleine_page=False):
    tmp_png = sortie.with_suffix(".source.png")
    if mode == "deux-pages":
        prefixe = sortie.with_suffix("")
        executer(["pdftoppm", "-r", "150", "-png", pdf, prefixe])
        pages = sorted(pathlib.Path(str(prefixe) + "-" + str(i) + ".png")
                       for i in range(1, 10)
                       if pathlib.Path(str(prefixe) + "-" + str(i) + ".png").exists())
        if len(pages) < 2:
            raise RuntimeError("exemple à deux pages : %s" % pdf)
        cadrees = []
        for rang, page in enumerate(pages[:2]):
            cadre = pathlib.Path(str(prefixe) + "-cadre-" + str(rang + 1) + ".png")
            magick(page, "-resize", "x290",
                   "-bordercolor", "#666666", "-border", "2",
                   "-bordercolor", "white", "-border", "4", cadre)
            cadrees.append(cadre)
        magick(cadrees[0], cadrees[1], "-background", "white", "-gravity", "center",
               "+append", "-quality", "82", sortie)
        for page in pages:
            page.unlink(missing_ok=True)
        for cadre in cadrees:
            cadre.unlink(missing_ok=True)
        return
    executer(["pdftoppm", "-r", "180", "-f", "1", "-l", "1",
              "-singlefile", "-png", pdf, str(tmp_png.with_suffix(""))])
    source = tmp_png.with_suffix(".png")
    if source != tmp_png:
        source.replace(tmp_png)
    if pleine_page:
        magick(tmp_png, "-resize", "560x", "-bordercolor", "#cccccc",
               "-border", "1", "-quality", "80", sortie)
    else:
        magick(tmp_png, "-fuzz", "2%", "-trim", "+repage",
               "-bordercolor", "white", "-border", "12",
               "-resize", "1200x>", "-quality", "82", sortie)
    tmp_png.unlink(missing_ok=True)


def png_vers_webp(png, sortie, trim=False):
    arguments = [png]
    if trim:
        arguments += ["-fuzz", "1%", "-trim", "+repage",
                      "-bordercolor", "white", "-border", "10"]
    arguments += ["-resize", "1200x>", "-quality", "78",
                  "-define", "webp:method=6", sortie]
    magick(*arguments)


def extraire_exemples(exe, dossier):
    script = dossier / "extraire.lua"
    script.write_text('''package.path = "/zip/.lua/?.lua;/zip/.lua/?/init.lua;" .. package.path
local ex = require("scriptorium.web.aide.exemples")
local dossier = arg[1]
for _, e in ipairs(ex.liste) do
  local f = assert(io.open(dossier .. "/" .. e.id .. ".sil", "wb"))
  f:write(e.source)
  f:close()
  io.write(e.id, "\\t", e.image or "", "\\t", e.mode or "", "\\t",
    e.pleine_page and "1" or "0", "\\n")
end
''')
    sources = dossier / "exemples"
    sources.mkdir()
    resultat = subprocess.run(
        ["sh", str(exe), "-i", str(script), str(sources)],
        check=True, capture_output=True, text=True)
    liste = []
    for ligne in resultat.stdout.splitlines():
        morceaux = ligne.split("\t")
        if len(morceaux) != 4:
            continue
        ident, image, mode, pleine = morceaux
        liste.append((ident, image, mode, pleine == "1"))
    if not liste:
        raise RuntimeError("aucun exemple lu :\n" + resultat.stderr)
    return liste, sources


def ecrire_dimensions(dims):
    """Écrit la table lue par lua/scriptorium/web/aide.moon."""
    fichier = RACINE / "lua" / "scriptorium" / "web" / "aide" / "dimensions.moon"
    lignes = [
        "-- Généré par scripts/captures-aide.py : ne pas modifier à la main.",
        "{",
    ]
    for nom in sorted(dims):
        largeur, hauteur = dims[nom]
        lignes.append('  "%s": { %d, %d }' % (nom, largeur, hauteur))
    lignes.append("}")
    lignes.append("")
    fichier.write_text("\n".join(lignes))


def dimensions_images():
    sortie = {}
    for image in sorted(DEST.glob("*.webp")):
        description = subprocess.check_output(
            [MAGICK, "identify", "-format", "%w %h", str(image)], text=True)
        largeur, hauteur = description.split()
        sortie[image.name] = (int(largeur), int(hauteur))
    return sortie


def capturer(base, serveur, temp_path):
    from playwright.sync_api import sync_playwright

    def attendre_etat(page, cible, limite=180):
        fin = time.time() + limite
        dernier = None
        while time.time() < fin:
            dernier = page.get_attribute("#etat", "data-etat")
            if dernier == cible:
                return dernier
            if cible == "fini" and dernier in ("echec", "arrete", "interrompu"):
                raise RuntimeError("état inattendu : " + str(dernier))
            time.sleep(0.2)
        raise RuntimeError("état %s non atteint (dernier : %s)" % (cible, dernier))

    with sync_playwright() as p:
        navigateur = p.chromium.launch(
            executable_path=CHROMIUM, headless=True,
            args=["--no-sandbox", "--disable-dev-shm-usage"])
        contexte = navigateur.new_context(
            viewport={"width": 1200, "height": 800},
            color_scheme="light", locale="fr-FR", device_scale_factor=1)
        page = contexte.new_page()

        # Deux documents sur l'accueil, pour montrer le bouton « Nouveau document ».
        nom_vepres = serveur.creer("Vêpres de Noël", "chants")
        serveur.creer("Messe du dimanche", "messe")
        page.goto(base + "/", wait_until="load")
        page.wait_for_selector(".document")
        page.wait_for_selector("#titre")
        page.screenshot(path=str(temp_path / "accueil.png"), full_page=True)
        png_vers_webp(temp_path / "accueil.png", DEST / "accueil.webp", trim=True)

        # Page d'un document libre : graver depuis le navigateur et attendre
        # l'état par data-etat, sans wait_for_function.
        page.goto(base + "/doc?nom=" + urllib.parse.quote(nom_vepres),
                  wait_until="load")
        page.wait_for_selector(".cm-editor")
        page.click("button[name='graver']")
        attendre_etat(page, "fini")
        page.wait_for_selector("#apercu-message", state="hidden", timeout=60000)
        page.wait_for_selector("#apercu-pages canvas", timeout=60000)
        page.wait_for_timeout(600)
        page.screenshot(path=str(temp_path / "document-libre.png"))
        png_vers_webp(temp_path / "document-libre.png",
                      DEST / "document-libre.webp")

        # Document à modèle : page de réglages, puis page des pièces d'un jour.
        nom_avent = serveur.creer("Avent", "modele-jours", profil="manuel")
        page.goto(base + "/doc?nom=" + urllib.parse.quote(nom_avent),
                  wait_until="load")
        page.wait_for_selector("form.modele")
        page.screenshot(path=str(temp_path / "modele-document.png"), full_page=True)
        png_vers_webp(temp_path / "modele-document.png", DEST / "modele-document.webp")

        page.goto(base + "/pieces?nom=" + urllib.parse.quote(nom_avent) +
                  "&jour=Adv1", wait_until="load")
        page.wait_for_selector("form")
        page.screenshot(path=str(temp_path / "pieces.png"), full_page=True)
        png_vers_webp(temp_path / "pieces.png", DEST / "pieces.webp", trim=True)

        # Un document à modèle d'un jour, gravé : le plan et l'édition d'un chant.
        serveur.poster("/doc?nom=" + urllib.parse.quote(nom_avent),
                       {"profil": "manuel", "mode": "jours", "jour": "Adv1",
                        "creer": "1"})
        code, _, corps = serveur.requete(
            "GET", "/arbre?nom=" + urllib.parse.quote(nom_avent))
        if code != 200:
            raise RuntimeError("GET /arbre : code %d" % code)
        arbre = json.loads(corps.decode("utf-8"))

        def premier_jour(noeud):
            enfants = noeud.get("enfants") or []
            if noeud.get("partie") and not enfants:
                return noeud["partie"]
            for enfant in enfants:
                trouve = premier_jour(enfant)
                if trouve:
                    return trouve
            return None

        jour = premier_jour(arbre["arbre"])
        if not jour:
            raise RuntimeError("aucun jour dans le modèle des captures")
        serveur.poster("/graver?nom=" + urllib.parse.quote(nom_avent) +
                       "&partie=" + urllib.parse.quote(jour), {})
        serveur.attendre_fin(nom_avent, jour, limite=240)
        code, _, corps = serveur.requete(
            "GET", "/arbre?nom=" + urllib.parse.quote(nom_avent) +
            "&partie=" + urllib.parse.quote(jour))
        if code != 200:
            raise RuntimeError("GET /arbre?partie : code %d" % code)
        pieces = json.loads(corps.decode("utf-8"))
        source_chant = next((p.get("source") for p in pieces if p.get("source")),
                            None)
        page.goto(base + "/doc?nom=" + urllib.parse.quote(nom_avent) +
                  "&partie=" + urllib.parse.quote(jour), wait_until="load")
        page.wait_for_selector(".cm-editor")
        page.wait_for_selector("#plan-arbre [role=treeitem]")
        page.wait_for_selector("#plan-arbre .plan-piece", timeout=60000)
        page.wait_for_selector("#apercu-pages canvas", timeout=60000)
        page.wait_for_timeout(600)
        page.screenshot(path=str(temp_path / "plan.png"))
        png_vers_webp(temp_path / "plan.png", DEST / "plan.webp")
        if not source_chant:
            raise RuntimeError("aucun chant dans le jour des captures")
        page.goto(base + "/doc?nom=" + urllib.parse.quote(nom_avent) +
                  "&partie=" + urllib.parse.quote(jour) +
                  "&fichier=" + urllib.parse.quote(source_chant),
                  wait_until="load")
        page.wait_for_selector(".cm-editor")
        page.wait_for_selector("#plan-arbre .plan-piece[aria-current=page]",
                               timeout=60000)
        page.wait_for_selector("#apercu-pages canvas", timeout=60000)
        page.wait_for_timeout(600)
        page.screenshot(path=str(temp_path / "chant.png"))
        png_vers_webp(temp_path / "chant.png", DEST / "chant.webp")

        # Menu des autres actions sur l'accueil.
        page.goto(base + "/", wait_until="load")
        page.wait_for_selector(".document .menu summary")
        page.locator(".document .menu summary").first.click()
        page.wait_for_selector(".document .menu[open]")
        page.wait_for_timeout(200)
        page.locator(".document").first.screenshot(
            path=str(temp_path / "ranger.png"))
        png_vers_webp(temp_path / "ranger.png", DEST / "ranger.webp",
                      trim=True)

        # Encadré d'erreur de gravure.
        nom_erreur = serveur.creer("Essai d’erreur", "vide")
        source = ("\\begin[papersize=a5,class=plain]{document}\n"
                  "Un {texte mal fermé.\n\\end{document}\n")
        corps = urllib.parse.urlencode(
            {"source": source, "graver": "1"}).encode()
        serveur.requete("POST", "/doc?nom=" + urllib.parse.quote(nom_erreur),
                        corps)
        # Attendre la fin de l'échec par l'endpoint d'état.
        fin = time.time() + 60
        while time.time() < fin:
            e = serveur.etat(nom_erreur)
            if e.get("etat") == "echec":
                break
            time.sleep(0.2)
        page.goto(base + "/doc?nom=" + urllib.parse.quote(nom_erreur),
                  wait_until="load")
        attendre_etat(page, "echec")
        page.wait_for_selector("#etat-erreur:not([hidden])")
        page.locator(".etat-gravure").screenshot(
            path=str(temp_path / "erreur.png"))
        png_vers_webp(temp_path / "erreur.png", DEST / "erreur.webp",
                      trim=True)

        contexte.close()
        navigateur.close()


def principal():
    if len(sys.argv) != 4:
        sys.exit("usage : captures-aide.py EXECUTABLE PORT DONNEES_MODELE")
    exe = pathlib.Path(sys.argv[1]).resolve()
    port = int(sys.argv[2])
    donnees_source = pathlib.Path(sys.argv[3]).resolve()
    if not exe.exists():
        sys.exit("exécutable introuvable : %s" % exe)
    if not donnees_source.is_dir():
        sys.exit("dossier de données introuvable : %s" % donnees_source)
    DEST.mkdir(parents=True, exist_ok=True)
    for ancienne in DEST.glob("*.webp"):
        ancienne.unlink()
    temporaire = pathlib.Path(tempfile.mkdtemp(prefix="captures-aide-"))
    serveur = None
    try:
        serveur = Serveur(exe, port, donnees_source, temporaire)
        serveur.attendre_demarrage()

        # Exemples gravés.
        exemples, sources = extraire_exemples(exe, temporaire)
        nom_exemples = serveur.creer("Exemples du guide", "vide")
        image_png = temporaire / "mon-image.png"
        generer_image_png(image_png)
        serveur.poster(
            "/fichier?nom=" + urllib.parse.quote(nom_exemples),
            {}, (image_png.name, image_png.read_bytes(), "image/png"))
        for ident, image, mode, pleine in exemples:
            pdf = temporaire / (ident + ".pdf")
            source = (sources / (ident + ".sil")).read_text()
            serveur.graver_exemple(nom_exemples, source, pdf)
            if not image:
                continue
            pdf_vers_webp(pdf, DEST / image, mode=mode, pleine_page=pleine)

        # Le document d'essai des exemples ne doit pas figurer sur l'accueil.
        shutil.rmtree(serveur.donnees / "documents" / nom_exemples, ignore_errors=True)

        # Captures d'écran.
        capturer(serveur.base, serveur, temporaire)

        dims = dimensions_images()
        ecrire_dimensions(dims)
        total = sum(p.stat().st_size for p in DEST.glob("*.webp"))
        for nom in sorted(dims):
            print("%s\t%d\t%d" % (nom, dims[nom][0], dims[nom][1]))
        print("total : %d octets" % total)
        if total > 800 * 1024:
            raise RuntimeError("images du guide : %d octets (limite 800 Ko)" % total)
    finally:
        if serveur:
            serveur.arreter()
        shutil.rmtree(temporaire, ignore_errors=True)


if __name__ == "__main__":
    principal()
