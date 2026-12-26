-- « scriptorium.com web » et « scriptorium.com » sans argument : serveur redbean de
-- l'interface.
--
-- N'écoute que 127.0.0.1 sans --adresse. Tout ce qui écrit ou lance est un
-- POST ; les en-têtes Host (toujours) et Origin (POST) doivent désigner ce
-- serveur, pour qu'aucune autre page du navigateur ne puisse s'en servir.

contexte = require("scriptorium.web.contexte")
requete = require("scriptorium.web.requete")
cible = require("scriptorium.web.cible")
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
sur_boucle_locale = cible.sur_boucle_locale
partie_demandee = cible.partie_demandee
valider_partie = cible.valider_partie
cible_de = cible.cible_de
adresse = cible.adresse
pdf_present = cible.pdf_present
mode_apercu = cible.mode_apercu
partie_apercu = cible.partie_apercu
chemin_apercu = cible.chemin_apercu
chemin_sync = cible.chemin_sync
apercu_est_perime = cible.apercu_est_perime
exiger_libre = cible.exiger_libre
exiger_editable = cible.exiger_editable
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

M = {}

aide = [[
Interface web de scriptorium.com.

  scriptorium.com web [--donnees DOSSIER] [--port N] [--adresse ADRESSE] [--sans-navigateur]
  scriptorium.com

Sans argument, scriptorium.com lance l'interface et ouvre le navigateur.
--donnees (défaut : dossier « donnees » du dossier courant s'il existe, sinon
à côté de l'exécutable, créé au besoin)
contient cache/, ordo/, profils/ et ressources/ ; polices/ est facultatif (un
fichier du même nom y remplace celui de l'exécutable). Les documents composés
vont dans documents/. Sans --port, le premier port libre de 8080 à 8099 est
pris. --adresse : 127.0.0.1 par défaut ; toute autre adresse ouvre l'interface,
sans mot de passe, à qui peut la joindre. --sans-navigateur : ne pas ouvrir le
navigateur.
]]

local racine, port, adresse_ecoute, serveur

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
      if nom != "--port" and nom != "--adresse" and nom != "--donnees"
        echec("option inconnue : " .. a .. " (voir --help)")
      if not valeur
        i = i + 1
        valeur = args[i] or echec("valeur manquante pour " .. a)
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

M.demarrer = (args) ->
  r = lire_arguments(args)
  adresse_ecoute = r["--adresse"]
  pages.quitter = sur_boucle_locale()
  ip = ParseIp and ParseIp(adresse_ecoute)
  if not ip or ip == -1
    echec("--adresse attend une adresse IPv4")
  if r["--port"]
    port = math.tointeger(tonumber(r["--port"]))
    if not port or port < 1 or port > 65535
      echec("--port attend un nombre de 1 à 65535")
  else
    port = choisir_port(ip)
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
  racine = unix.realpath(dossier) or echec("dossier de données absent : " .. dossier)
  etat_racine = unix.stat(racine)
  if not etat_racine or not unix.S_ISDIR(etat_racine\mode()) 
    echec("dossier de données absent : " .. dossier)
  serveur = unix.getpid()
  contexte.racine = racine
  contexte.port = port
  contexte.adresse_ecoute = adresse_ecoute
  contexte.serveur = serveur
  ProgramAddr(adresse_ecoute)
  ProgramPort(port)
  if not r["--sans-navigateur"]
    LaunchBrowser("/")
  ProgramMaxPayloadSize(donnees.TAILLE_FICHIER_MAX + 4 * 1024 * 1024)
  -- Une connexion inactive est fermée au bout de 5 s (au lieu de 60 s).
  ProgramTimeout(5000)
  ProgramBrand("scriptorium")
  _G.OnServerStart = () ->
    io.write("scriptorium : http://", adresse_ecoute == "0.0.0.0" and "127.0.0.1" or adresse_ecoute, ":", port,
      "/ (données : ", racine, ")\n")
    io.stdout\flush()
  _G.OnHttpRequest = () ->
    M.requete()

-- L'en-tête Host désigne-t-il ce serveur ? Un nom quelconque est refusé (un
-- domaine étranger peut se résoudre en 127.0.0.1).
hote_admis = (hote) ->
  nom, p = (hote or "")\match("^([^:]+):(%d+)$")
  if not nom
    nom, p = hote, "80"
  if tonumber(p) != port
    return false
  if nom == adresse_ecoute or (nom == "localhost" and (adresse_ecoute == "127.0.0.1" or adresse_ecoute == "0.0.0.0"))
    return true
  return adresse_ecoute == "0.0.0.0" and nom\match("^%d+%.%d+%.%d+%.%d+$") != nil

PAS_DE_PDF = "Il n’y a pas encore de PDF : ouvrez le document et cliquez sur "   .. "« Enregistrer et graver »."

-- Lit et écrit une plage du fichier par blocs.
routes = {
  GET: {
    ["/"]: (_, p) -> accueil(p.corbeille[1]),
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
    ,
    ,
    ,
    ,
    ,
    ,
    ,
    ,
  },
  POST: {
    ,
    ,
    ,
    ,
    ,
    ,
    ,
    ,
    ,
    ,
    ,
    ,
    ,
    ["/quitter"]: (_, p) ->
      if not sur_boucle_locale()
        donnees.refus("Scriptorium ne s’arrête que depuis l’ordinateur où il tourne "           .. "(boucle locale).", 403)
      en_cours, titres = {}, {}
      for _, nom in ipairs(donnees.documents(racine))
        if gravure.en_cours(racine, nom)
          en_cours[#en_cours + 1] = nom
          titres[#titres + 1] = documents.titre(donnees.reglages(racine, nom), nom)
      if #en_cours > 0 and not p.confirme[1]
        html(pages.confirmer_quitter(titres))
        return
      for _, nom in ipairs(en_cours)
        gravure.arreter(racine, nom)
      html(pages.arrete())
      unix.kill(serveur, unix.SIGINT)
    ,
  },
}

-- Réunion des tables de routes rendues par les modules.
partition_module = require("scriptorium.web.routes.partition")
for methode, r in pairs(partition_module.routes()) do
  for chemin, handler in pairs(r) do
    if routes[methode] == nil
      routes[methode] = {}
    if routes[methode][chemin] != nil
      error("route définie deux fois : " .. methode .. " " .. chemin)
    routes[methode][chemin] = handler

for methode, r in pairs(plan.routes()) do
  for chemin, handler in pairs(r) do
    if routes[methode] == nil
      routes[methode] = {}
    if routes[methode][chemin] != nil
      error("route définie deux fois : " .. methode .. " " .. chemin)
    routes[methode][chemin] = handler

for methode, r in pairs(routes_gravure.routes()) do
  for chemin, handler in pairs(r) do
    if routes[methode] == nil
      routes[methode] = {}
    if routes[methode][chemin] != nil
      error("route définie deux fois : " .. methode .. " " .. chemin)
    routes[methode][chemin] = handler

for methode, r in pairs(routes_documents.routes()) do
  for chemin, handler in pairs(r) do
    if routes[methode] == nil
      routes[methode] = {}
    if routes[methode][chemin] != nil
      error("route définie deux fois : " .. methode .. " " .. chemin)
    routes[methode][chemin] = handler

SANS_DOCUMENT = {}
for chemin in ("/ /documents /favicon.ico /quitter /editeur.js /apercu.js /confort.js "   .. "/pdf.worker.js")\gmatch("%S+") do
  SANS_DOCUMENT[chemin] = true

-- Sert une image du guide contre la liste blanche de aide.lua : aucun chemin
-- libre n'est accepté.
traiter = () ->
  methode, chemin = GetMethod(), GetPath()
  if methode == "HEAD"
    methode = "GET"
  hote = GetHeader("Host")
  if not hote_admis(hote)
    donnees.refus("en-tête Host étranger à ce serveur.", 403)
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
    dossier = donnees.dossier(racine, nom)
    if unix.stat(dossier .. "/reglages.json")       and donnees.editable(donnees.reglages(racine, nom)) then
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
    erreur = { message: "Une erreur inattendue s’est produite : rechargez la page ; si elle "       .. "se répète, fermez Scriptorium et relancez-le.", code: 500 }
  html(pages.page("Action impossible", { pages.erreur(erreur.message) }), erreur.code)

return M
