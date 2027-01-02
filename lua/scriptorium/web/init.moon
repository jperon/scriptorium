-- « scriptorium.com web » et « scriptorium.com » sans argument : contexte.serveur redbean de
-- l'interface.
--
-- N'écoute que 127.0.0.1 sans --adresse. Tout ce qui écrit ou lance est un
-- POST ; les en-têtes Host (toujours) et Origin (POST) doivent désigner ce
-- contexte.serveur, pour qu'aucune autre page du navigateur ne puisse s'en servir.

systeme = require("scriptorium.systeme")
contexte = require("scriptorium.web.contexte")
requete = require("scriptorium.web.requete")
acces = require("scriptorium.web.cible")
plan = require("scriptorium.web.routes.plan")
routes_documents = require("scriptorium.web.routes.documents")
accueil = routes_documents.accueil
enregistrer = routes_documents.enregistrer
page_document = routes_documents.page_document
routes_gravure = require("scriptorium.web.routes.gravure")
graver_document = routes_gravure.graver_document
completer_arbre = plan.completer_arbre
titre_element_plan = plan.titre_element_plan
clavis_du_document = plan.clavis_du_document
module_liturgie = plan.module_liturgie
commentaire_cantus_web = plan.commentaire_cantus_web
dossier_gabc = plan.dossier_gabc
sans_caractere_genant = plan.sans_caractere_genant
ajouter_chant_plan = plan.ajouter_chant_plan
ajouter_jour_plan = plan.ajouter_jour_plan
jour_demande = plan.jour_demande
sur_boucle_locale = acces.sur_boucle_locale
partie_demandee = acces.partie_demandee
valider_partie = acces.valider_partie
cible_de = acces.cible_de
adresse = acces.adresse
pdf_present = acces.pdf_present
mode_apercu = acces.mode_apercu
partie_apercu = acces.partie_apercu
chemin_apercu = acces.chemin_apercu
chemin_sync = acces.chemin_sync
apercu_est_perime = acces.apercu_est_perime
exiger_libre = acces.exiger_libre
exiger_editable = acces.exiger_editable
html = requete.html
rediriger = requete.rediriger
succes_ou_redirection = requete.succes_ou_redirection
parametres = requete.parametres
televersement = requete.televersement
reponse_json = requete.reponse_json
servir_script = requete.servir_script
ecrire_plage = requete.ecrire_plage
servir_pdf = requete.servir_pdf
servir_image_aide = requete.servir_image_aide
contenu_modele = require("scriptorium.web.contenu")
documents = require("scriptorium.web.documents")
donnees = require("scriptorium.web.donnees")
modeles = require("scriptorium.web.modeles")
page_accueil = require("scriptorium.web.accueil")
gravure = require("scriptorium.web.gravure")
inclusions = require("scriptorium.inclusions")
repartir_module = require("scriptorium.repartir")
pages = require("scriptorium.web.pages")
pages_aide = require("scriptorium.web.aide")
versions = require("scriptorium.web.versions")
jetons = require("scriptorium.web.jetons")

M = {}

aide = [[
Interface web de scriptorium.com.

  scriptorium.com web [--donnees DOSSIER] [--modele CHEMIN] [--port N] [--gravures N] [--adresse ADRESSE] [--sans-navigateur]
  scriptorium.com

Sans argument, scriptorium.com lance l'interface et ouvre le navigateur.
--donnees (défaut : dossier « donnees » du dossier courant s'il existe, sinon
à côté de l'exécutable, créé au besoin)
contient cache/, ordo/, profils/ et ressources/ ; polices/ est facultatif (un
fichier du même nom y remplace celui de l'exécutable). Les documents composés
vont dans documents/. --modele CHEMIN : dossier d'un modèle de document externe
(manifeste.json, générateur, paquet SILE et données requises) ; à défaut, la clé
« modele » de <donnees>/scriptorium.json est lue s'il existe. --modele l'emporte
sur ce fichier. Sans --port, le premier port libre de 8080 à 8099 est
pris. --gravures : nombre maximal de gravures simultanées (3 par défaut,
entier ≥ 1) ; plusieurs fragments d'un même document et le maître peuvent
tourner en parallèle. --adresse : 127.0.0.1 par défaut ; toute autre adresse
ouvre l'interface, sans mot de passe, à qui peut la joindre.
--sans-navigateur : ne pas ouvrir le navigateur.
]]

echec = (message) ->
  io.stderr\write("web : ", message, "\n")
  unix.exit(2)

lire_arguments = (args) ->
  reglages = { ["--adresse"]: "127.0.0.1" }
  i = 1
  while args[i]
    a = args[i]
    if a == "-h" or a == "--help"
      io.write(aide)
      io.stdout\flush()
      unix.exit(0)
    if a == "--sans-navigateur"
      reglages[a] = true
      i = i + 1
    else
      nom, valeur = a\match("^(%-%-%a+)=(.*)$")
      nom = nom or a
      if nom != "--port" and nom != "--adresse" and nom != "--donnees" and nom != "--gravures" and nom != "--modele"
        echec("option inconnue : " .. a .. " (voir --help)")
      if not valeur
        i = i + 1
        valeur = args[i] or echec("valeur manquante pour " .. a)
      if nom == "--donnees" or nom == "--modele"
        valeur = systeme.chemin(valeur)
      if nom == "--gravures"
        n = valeur\match("^[0-9]+$") and math.tointeger(valeur)
        if not n or n < 1
          echec("--gravures attend un entier supérieur ou égal à 1")
        reglages[nom] = n
      else
        reglages[nom] = valeur
      i = i + 1
  return reglages

-- Vrai si le port est libre sur l'adresse (essai par unix.bind, socket
-- refermée aussitôt).
port_libre = (ip, p) ->
  fd = unix.socket(unix.AF_INET, unix.SOCK_STREAM, 0)
  if not fd
    return false
  libre = unix.bind(fd, ip, p)
  unix.close(fd)
  return libre and true or false

choisir_port = (ip) ->
  for p = 8080, 8099
    if port_libre(ip, p)
      return p
  echec("aucun port libre de 8080 à 8099")

-- Lit la clé « modele » de <racine>/scriptorium.json s'il existe. Un fichier
-- de configuration illisible ou invalide est une erreur explicite.
lire_modele_configuration = (racine) ->
  chemin = racine .. "/scriptorium.json"
  etat = unix.stat(chemin)
  if not etat
    return nil
  if unix.S_ISDIR(etat\mode())
    echec("configuration illisible : " .. chemin .. " est un dossier")
  fichier, erreur = io.open(chemin, "rb")
  if not fichier
    echec("lecture impossible de la configuration " .. chemin .. " : " .. tostring(erreur))
  texte = fichier\read("*a") or ""
  fichier\close()
  config, erreur = DecodeJson(texte)
  if erreur
    echec("configuration invalide dans " .. chemin .. " (JSON illisible : " .. tostring(erreur) .. ")")
  if type(config) != "table"
    echec("configuration invalide dans " .. chemin .. " : un objet JSON est attendu")
  for cle in pairs(config)
    if type(cle) != "string"
      echec("configuration invalide dans " .. chemin .. " : un objet JSON est attendu")
  if config.modele == nil
    return nil
  if type(config.modele) != "string"
    echec("configuration invalide dans " .. chemin .. " : « modele » doit être un chemin (chaîne)")
  if config.modele == ""
    echec("configuration invalide dans " .. chemin .. " : « modele » ne peut pas être vide")
  return systeme.chemin(config.modele)

-- Valide le dossier du modèle, l'ouvre par depot et l'expose dans le contexte.
configurer_modele = (modele) ->
  if modele == ""
    echec("--modele attend un chemin")
  etat = unix.stat(modele)
  if not etat
    echec("modèle absent : " .. modele)
  if not unix.S_ISDIR(etat\mode())
    echec("le modèle n'est pas un dossier : " .. modele)
  if not unix.access(modele, unix.R_OK)
    echec("modèle illisible : " .. modele)
  reel = unix.realpath(modele)
  if not reel
    echec("modèle illisible : " .. modele)
  modele = (reel\gsub("(.)/+$", "%1"))
  ok, depot = pcall -> require("scriptorium.depot") contexte.racine, modele,
    { tolerer_donnees_absentes: true }
  if not ok
    echec(tostring(depot))
  -- Les modules Lua du générateur (par exemple la lecture du cache des chants)
  -- sont chargeables par le serveur.
  ok_chemins, erreur_chemins = pcall(depot.ajouter_chemins)
  if not ok_chemins
    echec(tostring(erreur_chemins))
  contexte.modele = modele
  contexte.depot = depot

M.demarrer = (args) ->
  r = lire_arguments(args)
  contexte.gravures = r["--gravures"] or 3
  contexte.adresse_ecoute = r["--adresse"]
  pages.quitter = sur_boucle_locale()
  ip = ParseIp and ParseIp(contexte.adresse_ecoute)
  if not ip or ip == -1
    echec("--adresse attend une adresse IPv4")
  if r["--port"]
    contexte.port = math.tointeger(tonumber(r["--port"]))
    if not contexte.port or contexte.port < 1 or contexte.port > 65535
      echec("--port attend un nombre de 1 à 65535")
  else
    contexte.port = choisir_port(ip)
  dossier = r["--donnees"]
  if not dossier
    etat_courant = unix.stat("donnees")
    if etat_courant and unix.S_ISDIR(etat_courant\mode())
      dossier = "donnees"
    else
      dossier = (SCRIPTORIUM_EXE\match("^(.*)/") or ".") .. "/donnees"
      if not unix.stat(dossier)
        fait, erreur = unix.makedirs(dossier, 493) -- 0755
        if not fait
          echec("création impossible du dossier de données " .. dossier .. " : " ..
            tostring(erreur) ..
            " (créez « donnees/ » dans le dossier courant ou passez --donnees DOSSIER)")
  contexte.racine = unix.realpath(dossier) or echec("dossier de données absent : " .. dossier)
  etat_racine = unix.stat(contexte.racine)
  if not etat_racine or not unix.S_ISDIR(etat_racine\mode())
    echec("dossier de données absent : " .. dossier)
  modele = r["--modele"]
  if modele == nil
    modele = lire_modele_configuration(contexte.racine)
  if modele != nil
    configurer_modele(modele)
  contexte.serveur = unix.getpid()
  jetons.demarrer()
  ProgramAddr(contexte.adresse_ecoute)
  ProgramPort(contexte.port)
  if not r["--sans-navigateur"]
    LaunchBrowser("/")
  ProgramMaxPayloadSize(donnees.TAILLE_FICHIER_MAX + 4 * 1024 * 1024)
  -- Une connexion inactive est fermée au bout de 5 s (au lieu de 60 s).
  ProgramTimeout(5000)
  ProgramBrand("scriptorium")
  _G.OnServerStart = () ->
    io.write("scriptorium : http://", contexte.adresse_ecoute == "0.0.0.0" and "127.0.0.1" or contexte.adresse_ecoute, ":", contexte.port,
      "/ (données : ", contexte.racine, ")\n")
    io.stdout\flush()
    return
  _G.OnHttpRequest = () ->
    M.requete()

-- L'en-tête Host désigne-t-il ce contexte.serveur ? Un nom quelconque est refusé (un
-- domaine étranger peut se résoudre en 127.0.0.1).
hote_admis = (hote) ->
  nom, p = (hote or "")\match("^([^:]+):(%d+)$")
  if not nom
    nom, p = hote, "80"
  if tonumber(p) != contexte.port
    return false
  if nom == contexte.adresse_ecoute or (nom == "localhost" and (contexte.adresse_ecoute == "127.0.0.1" or contexte.adresse_ecoute == "0.0.0.0"))
    return true
  return contexte.adresse_ecoute == "0.0.0.0" and nom\match("^%d+%.%d+%.%d+%.%d+$") != nil


routes = {
  GET: {
    ["/"]: (_, p) -> accueil(p.corbeille[1], p.adresse[1]),
    -- Pas d'icône : sans cela, chaque navigateur reçoit un refus.
    ["/favicon.ico"]: () -> SetStatus(204),
    ["/aide"]: (_, p) ->
      corps, code = pages_aide.page(p.page[1])
      html(corps, code)
    ,
    ["/editeur.js"]: () -> servir_script("editeur.js"),
    ["/apercu.js"]: () -> servir_script("apercu.js"),
    ["/confort.js"]: () -> servir_script("confort.js"),
    ["/pdf.worker.js"]: () -> servir_script("pdf.worker.js"),
    ,
  },
  POST: {
    ,
    ["/quitter"]: (_, p) ->
      if not sur_boucle_locale()
        donnees.refus("Scriptorium ne s’arrête que depuis l’ordinateur où il tourne " .. "(boucle locale).", 403)
      en_cours, concernes = {}, {}
      for _, nom in ipairs(donnees.documents(contexte.racine))
        cibles = gravure.gravures_actives(contexte.racine, nom)
        if #cibles > 0
          en_cours[#en_cours + 1] = nom
          concernes[#concernes + 1] = {
            titre: documents.titre(donnees.reglages(contexte.racine, nom), nom),
            nombre: #cibles,
          }
      if #en_cours > 0 and not p.confirme[1]
        html(pages.confirmer_quitter(concernes))
        return
      for _, nom in ipairs(en_cours)
        gravure.arreter_tout(contexte.racine, nom)
      html(pages.arrete())
      unix.kill(contexte.serveur, unix.SIGINT)
    ,
  },
}

-- Réunion des tables de routes rendues par les modules.
for _, module_route in ipairs({ (require("scriptorium.web.routes.partition")),
    (require("scriptorium.web.routes.plan")),
    (require("scriptorium.web.routes.gravure")),
    (require("scriptorium.web.routes.gregobase")),
    (require("scriptorium.web.routes.documents")),
    (require("scriptorium.web.routes.suivi")) }) do
  for methode, r in pairs(module_route.routes()) do
    for chemin, handler in pairs(r) do
      if routes[methode] == nil
        routes[methode] = {}
      if routes[methode][chemin] != nil
        error("route définie deux fois : " .. methode .. " " .. chemin)
      routes[methode][chemin] = handler

SANS_DOCUMENT = {}
for chemin in ("/ /documents /favicon.ico /quitter /editeur.js /apercu.js /confort.js " .. "/pdf.worker.js /suivi/recuperer")\gmatch("%S+") do
  SANS_DOCUMENT[chemin] = true

traiter = () ->
  methode, chemin = GetMethod(), GetPath()
  if methode == "HEAD"
    methode = "GET"
  hote = GetHeader("Host")
  if not hote_admis(hote)
    donnees.refus("en-tête Host étranger à ce contexte.serveur.", 403)
  if methode == "POST" and GetHeader("Origin") != "http://" .. hote
    donnees.refus("requête d'une autre origine refusée.", 403)
  if methode != "GET" and methode != "POST"
    donnees.refus("méthode refusée.", 405)
  if methode == "GET"
    nom_image = chemin\match("^/aide/(.+)$")
    if nom_image
      servir_image_aide(nom_image)
      return
  route = routes[methode][chemin]
  if not route
    donnees.refus("Cette page n’existe pas : revenez à l’accueil.", 404)
  p = parametres()
  nom = p.nom[1]
  est_aide = chemin == "/aide" or chemin\match("^/aide/") != nil
  -- Le nom est vérifié avant tout usage dans un chemin ou une redirection.
  if not SANS_DOCUMENT[chemin] and not est_aide
    dossier = donnees.dossier(contexte.racine, nom)
    if unix.stat(dossier .. "/reglages.json") and donnees.editable(donnees.reglages(contexte.racine, nom)) then
      exiger_libre()
  route(nom, p)

M.requete = () ->
  -- Chaque réponse ferme sa connexion : aucun ouvrier keep-alive ne retient
  -- l'arrêt, et les pages sont autonomes (style et script en ligne).
  SetHeader("Connection", "close")
  ok, erreur = pcall(traiter)
  if ok
    return
  if type(erreur) != "table"
    Log(kLogError, tostring(erreur))
    erreur = { message: "Une erreur inattendue s’est produite : rechargez la page ; si elle " .. "se répète, fermez Scriptorium et relancez-le.", code: 500 }
  html(pages.page("Action impossible", { pages.erreur(erreur.message) }), erreur.code)

return M
