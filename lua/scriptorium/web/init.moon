-- « scriptorium.com web » et « scriptorium.com » sans argument : serveur redbean de
-- l'interface.
--
-- N'écoute que 127.0.0.1 sans --adresse. Tout ce qui écrit ou lance est un
-- POST ; les en-têtes Host (toujours) et Origin (POST) doivent désigner ce
-- serveur, pour qu'aucune autre page du navigateur ne puisse s'en servir.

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

sur_boucle_locale = () ->
  return adresse_ecoute\match("^127%.") != nil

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

html = (corps, code) ->
  SetStatus(code or 200)
  SetHeader("Content-Type", "text/html; charset=utf-8")
  SetHeader("Cache-Control", "no-store")
  SetHeader("X-Content-Type-Options", "nosniff")
  SetHeader("Content-Security-Policy",
    "default-src 'none'; style-src 'unsafe-inline'; script-src 'self' 'unsafe-inline'; "       .. "worker-src 'self'; connect-src 'self'; img-src 'self' data: blob:; "       .. "font-src 'self' data: blob:; form-action 'self'; base-uri 'none'")
  Write(corps)

rediriger = (chemin) ->
  SetStatus(303)
  SetHeader("Location", chemin)

-- Réponse à une requête de script : pas de redirection ni de page à relire.
succes_ou_redirection = (chemin) ->
  if GetHeader("X-Scriptorium") == "1" 
    SetStatus(204)
    return
  rediriger(chemin)

-- Paramètres en ensemble de listes : un nom peut revenir (cases cochées).
parametres = () ->
  r = {}
  for _, p in ipairs(GetParams()) 
    r[p[1]] = r[p[1]] or {}
    table.insert(r[p[1]], p[2] or "")
  return setmetatable(r, { __index: () -> {} })

televersement = () ->
  type_contenu = GetHeader("Content-Type") or ""
  frontiere = type_contenu\match('^multipart/form%-data;%s*boundary="?([^";]+)"?')
  if not frontiere 
    donnees.refus("envoi de fichier attendu en multipart/form-data.")
  marque = ("--" .. frontiere)\gsub("%W", "%%%0")
  entetes, contenu = (GetBody() or "")\match(
    marque .. "\r\n(.-)\r\n\r\n(.-)\r\n" .. marque)
  nom_champ = entetes and entetes\match('name="([^"]*)"')
  nom_fichier = entetes and entetes\match('filename="([^"]*)"')
  if nom_champ != "fichier" or not nom_fichier 
    donnees.refus("Aucun fichier reçu : choisissez un fichier, puis « Envoyer ».")
  return nom_fichier, contenu

partie_demandee = (p) ->
  partie = p.partie[1]
  if partie == nil or partie == "" 
    return nil
  return partie

valider_partie = (nom, reglages, p) ->
  return donnees.valider_partie(racine, nom, reglages, partie_demandee(p))

-- Adresse d'une route du document en conservant le niveau demandé et, pour
-- l'édition d'un chant, le fichier GABC.
adresse = (chemin, nom, partie, fichier) ->
  r = chemin .. "?nom=" .. nom
  if partie 
    r = r .. "&partie=" .. partie
  if fichier 
    r = r .. "&fichier=" .. fichier
  return r

pdf_present = (nom, etat, reglages, partie) ->
  -- Après un échec ou un arrêt, le PDF d'une passe n'est pas le document.
  chemin = donnees.pdf(racine, nom, reglages, partie)
  return etat.etat == "fini" and chemin != nil and unix.stat(chemin) != nil

-- Mode d'aperçu demandé : "maitre" (PDF du document entier) ou "partie".
mode_apercu = (p, partie, accepte_un) ->
  v = p.apercu[1] or ""
  if v == "" then return "partie"
  if v == "maitre" 
    if not partie 
      donnees.refus("Le choix d’aperçu « maitre » ne s’utilise qu’avec une partie.", 400)
    return "maitre"
  if accepte_un and v == "1" then return "partie"
  donnees.refus("Choix d’aperçu invalide.", 400)

-- Partie dont le PDF sert d'aperçu : aucune (document entier) en mode "maitre".
partie_apercu = (mode, partie) ->
  if mode == "maitre" then return nil
  return partie

-- Dernier PDF réussi : la copie faite à la fin de la gravure, ou à défaut le
-- PDF courant s'il est le document fini.
chemin_apercu = (nom, etat, reglages, partie) ->
  copie = donnees.apercu_pdf(racine, nom, partie, reglages)
  if unix.stat(copie) 
    return copie
  if pdf_present(nom, etat, reglages, partie) 
    return donnees.pdf(racine, nom, reglages, partie)

-- Repères de synchronisation du PDF affiché : à côté de la copie d'aperçu si
-- elle existe, sinon à côté du PDF courant fini. nil s'il n'y en a pas.
chemin_sync = (nom, etat, reglages, partie) ->
  apercu = donnees.apercu_pdf(racine, nom, partie, reglages)
  if unix.stat(apercu) 
    s = apercu .. ".sync.json"
    if unix.stat(s) 
      return s
    return nil
  if pdf_present(nom, etat, reglages, partie) 
    pdf = donnees.pdf(racine, nom, reglages, partie)
    s = pdf and (pdf .. ".sync.json")
    if s and unix.stat(s) 
      return s
  return nil

apercu_est_perime = (nom, etat, apercu, reglages, partie) ->
  if not apercu or etat.texte_sha256 == nil 
    return false
  empreinte = donnees.empreinte_editable(racine, nom, reglages, partie)
  return donnees.est_perime(empreinte, etat)

-- Ajoute l'état d'aperçu de chaque nœud de l'arbre et retire l'empreinte
-- interne. Un nœud manquant n'a jamais d'aperçu. Les dossiers d'état et de
-- PDF sont calculés une fois par nœud.
completer_arbre = (noeud, nom, reglages, contexte) ->
  contexte = contexte or {
    base_gravures: donnees.dossier_editable(racine, nom, reglages) .. "/gravures/",
    dossier_document: donnees.dossier(racine, nom),
    pdf_maitre: donnees.pdf(racine, nom, reglages),
  }
  partie = noeud.partie
  local dossier
  if partie 
    dossier = contexte.base_gravures .. inclusions.chemin_gravure(partie)
  else
    dossier = contexte.dossier_document
  local etat
  apercu = false
  if not noeud.manquant 
    dossier_etat = unix.stat(dossier)
    if dossier_etat and unix.S_ISDIR(dossier_etat\mode()) 
      if unix.stat(dossier .. "/dernier.pdf") 
        apercu = true
      etat = gravure.etat_fichier(dossier)
      if not apercu and etat.etat == "fini" 
        local pdf
        if partie 
          pdf = dossier .. "/" .. inclusions.nom_partie(partie) .. ".pdf"
        else
          pdf = contexte.pdf_maitre
        apercu = pdf != nil and unix.stat(pdf) != nil
  if apercu and donnees.est_perime(noeud._empreinte, etat) 
    noeud.apercu = "en-retard"
  elseif apercu 
    noeud.apercu = "a-jour"
  else
    noeud.apercu = "absent"
  noeud._empreinte = nil
  for _, enfant in ipairs(noeud.enfants) 
    completer_arbre(enfant, nom, reglages, contexte)

reponse_json = (corps) ->
  SetStatus(200)
  SetHeader("Content-Type", "application/json; charset=utf-8")
  SetHeader("Cache-Control", "no-store")
  SetHeader("X-Content-Type-Options", "nosniff")
  Write(corps)

accueil = (jete) ->
  liste = documents.liste(racine)
  for _, d in ipairs(liste) 
    reglages = donnees.reglages(racine, d.nom)
    etat = gravure.etat(racine, d.nom)
    d.etat = etat.etat
    d.pdf = chemin_apercu(d.nom, etat, reglages) != nil
  html(page_accueil.accueil({
    documents: liste,
    grandeurs: donnees.grandeurs(racine),
    local_seul: sur_boucle_locale(),
    racine: racine,
    jete: documents.jete(racine, jete),
  }))

MESSAGE_LIBRE = "Les documents dont le texte se modifie ne s’ouvrent que sur "   .. "l’ordinateur où tourne Scriptorium (boucle locale) : faites-le depuis cet ordinateur."

exiger_libre = () ->
  if not sur_boucle_locale() 
    donnees.refus(MESSAGE_LIBRE, 403)

-- Un document qui a un texte modifiable (document libre ou modele créé) ;
-- rend ses réglages. Un modele en préparation n'en a pas encore.
exiger_editable = (nom) ->
  reglages = donnees.reglages(racine, nom)
  if not donnees.editable(reglages) 
    donnees.refus("Ce document n’a pas encore de texte à modifier : créez d’abord le modele.")
  return reglages

-- Ne retient d'une liste reçue que les valeurs connues, dans l'ordre connu.
choisies = (recues, connues) ->
  vues = {}
  for _, v in ipairs(recues) 
    vues[v] = true
  r = {}
  for _, v in ipairs(connues) 
    if vues[v] 
      r[#r + 1] = v
      vues[v] = nil
  inconnue = next(vues)
  if inconnue 
    donnees.refus("Choix inconnu : " .. inconnue .. ". Rechargez la page, puis recommencez.")
  return r

-- Champs du formulaire de préparation d'un modele (ancien formulaire renvoyé
-- après la création, ou double clic sur « Créer le document »).
champs_preparation = { "creer", "mode", "profil", "section", "annexe",
  "periode", "jour", "pieces", "format" }

est_preparation = (p) ->
  for _, cle in ipairs(champs_preparation) 
    if #p[cle] > 0 
      return true
  for _, champ in ipairs(donnees.champs) 
    if #p[champ.nom] > 0 
      return true
  return false

enregistrer = (nom, p) ->
  reglages = donnees.reglages(racine, nom)
  ordo = donnees.ordo(racine)
  sections, periodes, jours = {}, {}, {}
  for _, s in ipairs(ordo.sections) 
    sections[#sections + 1] = s.id
    for _, j in ipairs(s.days or {}) 
      jours[#jours + 1] = j.key
  for periode in pairs(donnees.periodes(racine)) 
    periodes[#periodes + 1] = periode
  table.sort(periodes)
  mode = p.mode[1]
  if mode != "sections" and mode != "periodes" and mode != "jours" 
    donnees.refus("Indiquez ce que le livre doit contenir : parties, périodes ou jours.")
  reglages.mode = mode
  reglages.sections = choisies(p.section, sections)
  reglages.annexes = choisies(p.annexe, sections)
  reglages.periodes = choisies(p.periode, periodes)
  reglages.jours = choisies(p.jour, jours)
  reglages.profil = p.profil[1] or reglages.profil
  valeurs = { format: p.format[1] }
  for _, champ in ipairs(donnees.champs) 
    valeurs[champ.nom] = p[champ.nom][1]
  reglages.options = donnees.options(valeurs, donnees.profil(racine, reglages.profil))
  donnees.enregistrer(racine, nom, reglages)

page_document = (nom, erreur, code, partie, fichier, message, apercu_mode) ->
  reglages = donnees.reglages(racine, nom)
  local piece
  if fichier 
    piece = donnees.valider_fichier(racine, nom, reglages, partie, fichier)
  cible = (fichier and donnees.extension_fichier(fichier)) and fichier or partie
  etat_cible = gravure.etat(racine, nom, cible)
  e = donnees.editable(reglages)
  apercu_propre = chemin_apercu(nom, etat_cible, reglages, cible) != nil
  apercu_propre_perime = apercu_est_perime(nom, etat_cible, apercu_propre, reglages, cible)
  etat_maitre = cible and gravure.etat(racine, nom, nil) or etat_cible
  apercu_maitre = cible and (chemin_apercu(nom, etat_maitre, reglages, nil) != nil) or false
  mode = "partie"
  auto_graver_partie = false
  if cible 
    if apercu_mode == "maitre" 
      mode = "maitre"
    elseif apercu_propre and not apercu_propre_perime 
      mode = "partie"
    else
      feuille = true
      if not fichier and cible == partie 
        source_partie = donnees.lire_editable(racine, nom, reglages, partie) or ""
        feuille = #inclusions.lister(source_partie) == 0
      if apercu_propre 
        mode = "partie" -- PDF propre périmé : l'afficher en attendant
      elseif apercu_maitre 
        mode = "maitre"
      if feuille and apercu_mode != "maitre"         and not gravure.en_cours(racine, nom) then
        empreinte = donnees.empreinte_editable(racine, nom, reglages, cible)
        echec_meme_texte = etat_cible.etat == "echec" and etat_cible.texte_sha256 == empreinte
        if not echec_meme_texte 
          auto_graver_partie = true
  partie_ap = partie_apercu(mode, cible)
  etat_ap, apercu = etat_cible, apercu_propre
  if mode == "maitre" 
    etat_ap, apercu = etat_maitre, apercu_maitre
  d = { nom: nom, titre: documents.titre(reglages, nom), reglages: reglages,
    etat: etat_ap, pdf: pdf_present(nom, etat_ap, reglages, partie_ap), partie: partie,
    cible_apercu: cible, partie_doc: partie,
    fichier: fichier, piece: piece,
    apercu: apercu, apercu_perime: apercu_est_perime(nom, etat_ap, apercu, reglages, partie_ap),
    apercu_mode: mode, apercu_propre: apercu_propre, apercu_maitre: apercu_maitre,
    auto_graver_partie: auto_graver_partie,
    erreur: erreur, message: message }
  if e 
    d.editable = e
    d.modele = donnees.type(reglages) != "libre"
    if fichier 
      d.source_nom = fichier
      d.source = donnees.lire_fichier(racine, nom, reglages, fichier)
      ext = donnees.extension_fichier(fichier)
      if ext == ".ly" 
        nom_f = fichier\match("([^/]+)$") or fichier
        d.titre_piece = nom_f
      else
        d.titre_piece = inclusions.titre_cantus(piece or {}, fichier)
      d.fil = donnees.fil_ariane(racine, nom, reglages, partie)
      d.fil[#d.fil + 1] = { titre: d.titre_piece }
      d.titre_niveau = d.titre_piece
    else
      d.source_nom = partie or e.source
      d.source = donnees.lire_editable(racine, nom, reglages, partie)
      if partie 
        d.fil = donnees.fil_ariane(racine, nom, reglages, partie)
        d.titre_niveau = d.fil[#d.fil].titre
    d.fichiers = donnees.fichiers(racine, nom, reglages)
    d.polices = donnees.polices(racine, nom, reglages)
    -- Le panneau de gauche est disponible pour tout document éditable,
    -- avec ou sans \include : le maître y figure, puis les fichiers.
    d.avec_plan = true
    d.empreinte = donnees.empreinte(d.source or "")
    if not fichier 
      nombre = repartir_module.compter(d.source or "")
      if nombre 
        d.repartir_nombre = nombre
        d.repartir_empreinte = d.empreinte
    if fichier 
      citations = donnees.citations_fichier(racine, nom, reglages, fichier)
      d.citations_fichier = citations
      courant = partie or d.editable.source
      vu = {}
      n = 0
      for _, c in ipairs(citations) 
        if c.f != courant and not vu[c.f] 
          vu[c.f] = true
          n = n + 1
      d.autres_jours = n
    html(pages.libre(d), code)
  else
    d.ordo = donnees.ordo(racine)
    d.periodes = donnees.periodes(racine)
    d.grandeurs = donnees.grandeurs(racine)
    d.profil = donnees.profil(racine, reglages.profil)
    html(contenu_modele.document(d), code)

jour_demande = (p) ->
  ordo = donnees.ordo(racine)
  _, jours = donnees.index(ordo)
  j = jours[p.jour[1] or ""]     or donnees.refus("Ce jour n’existe pas : revenez au document.", 404)
  return j.jour

-- Scripts embarqués dans /zip, lus une fois ; ETag pour revalider sans les
-- retélécharger à chaque page.
scripts_contenus = {}

lire_script = (fichier) ->
  cache = scripts_contenus[fichier]
  if not cache 
    f = io.open("/zip/" .. fichier, "rb")
    if not f 
      donnees.refus("Scriptorium est incomplet (" .. fichier .. " manque) : téléchargez-le "         .. "de nouveau.", 500)
    contenu = f\read("a") or ""
    f\close()
    h = 0
    for i = 1, #contenu 
      h = (h * 131 + contenu\byte(i)) % 2147483647
    cache = { contenu: contenu, etag: ('"%d-%d"')\format(#contenu, h) }
    scripts_contenus[fichier] = cache
  return cache.contenu, cache.etag

servir_script = (fichier) ->
  contenu, etag = lire_script(fichier)
  if GetHeader("If-None-Match") == etag 
    SetStatus(304)
    SetHeader("ETag", etag)
    SetHeader("Cache-Control", "no-cache")
    SetHeader("X-Content-Type-Options", "nosniff")
    return
  SetStatus(200)
  SetHeader("Content-Type", "text/javascript; charset=utf-8")
  SetHeader("X-Content-Type-Options", "nosniff")
  SetHeader("Cache-Control", "no-cache")
  SetHeader("ETag", etag)
  Write(contenu)

PAS_DE_PDF = "Il n’y a pas encore de PDF : ouvrez le document et cliquez sur "   .. "« Enregistrer et graver »."

-- Lit et écrit une plage du fichier par blocs.
ecrire_plage = (fd, debut, longueur) ->
  position, reste = debut, longueur
  while reste > 0 
    bloc = unix.read(fd, math.min(reste, 65536), position)
    if not bloc or #bloc == 0 
      break
    Write(bloc)
    position = position + #bloc
    reste = reste - #bloc

-- Sert un PDF, en flux pour un fichier entier et par plage avec Range.
servir_pdf = (chemin, nom, telecharger) ->
  fd = unix.open(chemin, unix.O_RDONLY)
  if not fd 
    donnees.refus(PAS_DE_PDF, 404)
  taille = unix.fstat(fd)\size()
  entete = GetHeader("Range")
  local debut, fin, partiel
  if entete and entete != "" 
    plage = entete\match("^%s*bytes=(.-)%s*$")
    local premier, dernier
    if plage 
      premier, dernier = plage\match("^(%d*)%-(%d*)$")
    valide = false
    if plage and premier and dernier and (premier != "" or dernier != "") 
      if premier == "" 
        n = tonumber(dernier)
        if n and n > 0 and taille > 0 
          debut = math.max(0, taille - n)
          fin = taille - 1
          valide = true
      else
        s = tonumber(premier)
        e = dernier != "" and tonumber(dernier) or (taille - 1)
        if s and e and s < taille and s <= e 
          debut = s
          fin = math.min(e, taille - 1)
          valide = true
    if not valide 
      unix.close(fd)
      SetStatus(416)
      SetHeader("Content-Range", ("bytes */%d")\format(taille))
      SetHeader("Content-Type", "text/plain; charset=utf-8")
      SetHeader("X-Content-Type-Options", "nosniff")
      Write("plage demandée invalide.\n")
      return
    partiel = true
  else
    debut, fin = 0, taille - 1
  if partiel 
    SetStatus(206)
    SetHeader("Content-Range", ("bytes %d-%d/%d")\format(debut, fin, taille))
    SetHeader("Content-Length", tostring(fin - debut + 1))
  else
    SetStatus(200)
    SetHeader("Content-Length", tostring(taille))
  SetHeader("Content-Type", "application/pdf")
  SetHeader("Accept-Ranges", "bytes")
  SetHeader("Cache-Control", "no-store")
  SetHeader("X-Content-Type-Options", "nosniff")
  SetHeader("Content-Disposition",
    (telecharger and "attachment" or "inline") .. "; filename=\"" .. nom .. ".pdf\"")
  if taille > 0 
    ecrire_plage(fd, debut, fin - debut + 1)
  unix.close(fd)

creer_par_nom = (p) ->
  nom = p.nom[1] or ""
  genre = p.type[1] or "modele"
  if genre == "libre" 
    exiger_libre()
  elseif genre != "modele" 
    donnees.refus("Ce genre de document n’existe pas : choisissez un modèle dans la liste.")
  donnees.creer(racine, nom, { profil: p.profil[1], genre: genre })
  return nom

creer_depuis_modele = (p) ->
  titre = documents.titre_valide(p.titre[1])
  modele = modeles.trouver(p.modele[1])     or donnees.refus("Choisissez un modèle dans la liste.")
  if modele.genre == "libre" 
    exiger_libre()
  source = modele.source
  if source 
    source = modeles.avec_titre(source, titre)
  return documents.creer(racine, { titre: titre, genre: modele.genre, mode: modele.mode,
    source: source, profil: p.profil[1] })

graver_document = (nom, cible, partie_redir, fichier_redir) ->
  ok_lancer, erreur_lancer = pcall(gravure.lancer, racine, nom, serveur, cible)
  if not ok_lancer 
    if type(erreur_lancer) == "table" and erreur_lancer.code == 409 
      donnees.refus("Texte enregistré. Une gravure est déjà en cours : attendez qu’elle "         .. "finisse ou arrêtez-la, puis recommencez.", 409)
    error(erreur_lancer, 0)
  succes_ou_redirection(adresse("/suivi", nom, partie_redir or cible, fichier_redir))

-- Titre lisible de la ligne du plan retirée ou déplacée : titre déclaré du
-- niveau pour un \include, « Genre : Titre » pour un \cantus.
titre_element_plan = (base, genre, element) ->
  if genre == "cantus" 
    return inclusions.titre_cantus(element, element.source or element.id)
  local enfant
  if inclusions.chemin_valide(base, element.chemin) 
    enfant = donnees.lire(base .. "/" .. element.chemin)
  return inclusions.titre_niveau(enfant, element.titre, element.chemin)

-- Claviers des \dies déjà présents dans le document atteint depuis le maître.
clavis_du_document = (base, depart) ->
  utilises = {}
  inclusions.parcourir_inspecte(depart, (rel) ->
    if not inclusions.chemin_valide(base, rel) 
      return nil
    contenu = donnees.lire(base .. "/" .. rel)
    if contenu == nil 
      return nil
    for cle in pairs(inclusions.clavis_jours(contenu)) 
      utilises[cle] = true
    return inclusions.lister(contenu)
  )
  return utilises

-- Modules du générateur embarqués (liturgie, gabc_ortho) pour le commentaire
-- exact des lignes \cantus ; le chemin SILE n'est ouvert que le temps du
-- premier chargement.
module_liturgie = () ->
  ok, module = pcall(require, "liturgie")
  if ok 
    return module
  ancien = package.path
  package.path = "/zip/?.lua;/zip/?/init.lua;/zip/sile/?.lua;"     .. "/zip/sile/vendor/gabc/?.lua;" .. ancien
  trouve, resultat = pcall(require, "liturgie")
  if trouve 
    pcall(require, "gabc_ortho")
  package.path = ancien
  if not trouve 
    return nil
  return resultat

-- Commentaire de fin de ligne d'un \cantus, comme le générateur : genre
-- latin et titre de base du GABC dans l'orthographe du profil.
commentaire_cantus_web = (racine, reglages, gabc, genre_brut) ->
  liturgie = module_liturgie()
  local orthography
  if reglages and reglages.profil 
    ok, profil = pcall(donnees.profil, racine, reglages.profil)
    if ok and profil and profil.gabc 
      orthography = profil.gabc.orthography
  if not liturgie 
    titre = gabc\match("^name:%s*(.-)%s*;")
    genre = genre_brut or ""
    if titre and titre != "" 
      return "% " .. genre .. " : " .. titre
    if genre != "" 
      return "% " .. genre
    return ""
  genre = liturgie.orthographier(
    liturgie.genre_partie(genre_brut or ""), orthography)
  titre = liturgie.titre_gabc(gabc)
  if titre 
    titre = liturgie.orthographier(titre, orthography)
    return "% " .. genre .. " : " .. titre
  if genre != "" 
    return "% " .. genre
  return ""

dossier_gabc = (base) ->
  dossier = base .. "/gabc"
  etat = unix.stat(dossier, unix.AT_SYMLINK_NOFOLLOW)
  if etat 
    if not unix.S_ISDIR(etat\mode()) 
      donnees.refus("Le dossier gabc/ du document n’est pas un dossier.", 400)
    return dossier
  ok = unix.makedirs(dossier)
  if not ok 
    etat = unix.stat(dossier, unix.AT_SYMLINK_NOFOLLOW)
    if not (etat and unix.S_ISDIR(etat\mode())) 
      donnees.refus("Création du dossier gabc/ impossible.", 500)
  return dossier

sans_caractere_genant = (texte) ->
  return not (texte\find("\n", 1, true) or texte\find("\r", 1, true)     or texte\find("\0", 1, true) or texte\find(";", 1, true))

-- Ajoute un chant (choisi dans le cache par « id », ou à saisir par « titre »
-- et « genre_chant ») : écrit son GABC seulement s'il manque (jamais
-- écrasé), l'insère après le bloc indiqué ou à la fin du jour, et ouvre le
-- GABC créé pour une saisie.
ajouter_chant_plan = (racine, nom, reglages, p, partie, contenu, base) ->
  local ligne_cible
  ligne_texte = p.ligne[1]
  if ligne_texte and ligne_texte != "" 
    if not ligne_texte\match("^%d+$") 
      donnees.refus("Numéro de ligne invalide.", 400)
    ligne_cible = tonumber(ligne_texte)
  ligne_apres, erreur = inclusions.point_insertion_cantus(contenu, ligne_cible)
  if not ligne_apres 
    donnees.refus(erreur, 400)
  id_cache = p.id[1]
  local source_rel, gabc, genre_brut, titre
  gabc_cree = false
  local ouvrir
  if id_cache and id_cache != "" 
    if not id_cache\match("^%d+$") 
      donnees.refus("Identifiant de chant invalide.", 400)
    chant = donnees.gabc_du_cache(racine, id_cache)
    if not chant 
      donnees.refus("Ce chant n’existe pas dans le cache du modele : "         .. "choisissez-en un autre.", 404)
    gabc = chant.gabc
    source_rel = "gabc/" .. id_cache .. ".gabc"
    genre_brut = chant.usage
    if not genre_brut or genre_brut == "" 
      entete = gabc\match("^(.-)\n%%") or gabc
      office = entete\match("office%-part%s*:%s*([^;\n]*)")
      if office 
        genre_brut = office\match("^%s*(.-)%s*$")
    if not inclusions.chemin_valide(base, source_rel, nil, ".gabc") 
      donnees.refus("Chemin de chant invalide.", 400)
    chemin = base .. "/" .. source_rel
    if not unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW) 
      dossier_gabc(base)
      if donnees.enregistrer_fichier(racine, nom, gabc, reglages, source_rel,
        { brut: true, sans_ecraser: true }) then
        gabc_cree = true
      elseif not unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW) 
        donnees.refus("Écriture du chant impossible.", 500)
    titre = chant.titre
  else
    titre_saisi = p.titre[1]
    genre_saisi = p.genre_chant[1]
    if titre_saisi == nil or titre_saisi\match("^%s*$") 
      donnees.refus("Indiquez le titre du chant.", 400)
    if genre_saisi == nil or genre_saisi\match("^%s*$") 
      donnees.refus("Indiquez le genre du chant.", 400)
    titre = titre_saisi\match("^%s*(.-)%s*$")
    genre_brut = genre_saisi\match("^%s*(.-)%s*$")
    if not sans_caractere_genant(titre) or not sans_caractere_genant(genre_brut) 
      donnees.refus("Le titre et le genre ne peuvent pas contenir ; ni de saut de ligne.", 400)
    gabc = "name:" .. titre .. ";\noffice-part:" .. genre_brut       .. ";\n%%\n(c4) A(g) (::)\n"
    dossier_gabc(base)
    local choisi
    for i = 1, 1000 
      candidat = i == 1 and "chant" or ("chant-" .. i)
      rel = "gabc/" .. candidat .. ".gabc"
      if inclusions.chemin_valide(base, rel, nil, ".gabc")         and donnees.enregistrer_fichier(racine, nom, gabc, reglages, rel,
          { sans_ecraser: true }) then
        choisi = rel
        break
    if not choisi 
      donnees.refus("Impossible de créer le chant : aucun nom libre dans gabc/.", 500)
    source_rel = choisi
    gabc_cree = true
    ouvrir = source_rel
  commentaire = commentaire_cantus_web(racine, reglages, gabc, genre_brut)
  nouveau_parent, ligne_inseree = inclusions.inserer_cantus(
    contenu, ligne_apres, source_rel, commentaire)
  if not nouveau_parent 
    if gabc_cree 
      pcall(unix.unlink, base .. "/" .. source_rel)
      donnees.maj_empreinte(racine, nom, reglages)
    donnees.refus(ligne_inseree, 400)
  ok, err = pcall(donnees.enregistrer_editable, racine, nom,
    nouveau_parent, reglages, partie, { forcer: true, brut: true })
  if not ok 
    if gabc_cree 
      pcall(unix.unlink, base .. "/" .. source_rel)
      donnees.maj_empreinte(racine, nom, reglages)
    error(err, 0)
  titre_affiche = titre
  liturgie = module_liturgie()
  if liturgie 
    local orthography
    if reglages and reglages.profil 
      ok_p, profil = pcall(donnees.profil, racine, reglages.profil)
      if ok_p and profil and profil.gabc 
        orthography = profil.gabc.orthography
    t = liturgie.titre_gabc(gabc)
    if t 
      titre_affiche = liturgie.orthographier(t, orthography)
  if titre_affiche == nil or titre_affiche == "" 
    titre_affiche = source_rel
  genre_affiche = (genre_brut and genre_brut != "")     and (genre_brut .. " : " .. titre_affiche) or titre_affiche
  corps = {
    message: "« " .. genre_affiche .. " » ajouté.",
    empreinte: donnees.empreinte(nouveau_parent),
    texte: nouveau_parent,
    ligne: ligne_inseree,
  }
  if ouvrir 
    corps.ouvrir = ouvrir
  return corps

-- Ajoute un jour : crée son fichier dans le dossier du jour voisin, puis
-- l'inclut dans le parent. Si l'écriture du parent échoue, le fichier qui
-- vient d'être créé est retiré. Rend le corps de réponse de /plan.
ajouter_jour_plan = (racine, nom, reglages, p, partie, contenu, base) ->
  titre = p.titre[1]
  if titre == nil or titre\match("^%s*$") 
    donnees.refus("Indiquez le titre du jour.", 400)
  titre = titre\match("^%s*(.-)%s*$")
  if titre\find("\\", 1, true) or titre\find("{", 1, true)     or titre\find("}", 1, true) or titre\find("%", 1, true)     or titre\find("\n", 1, true) or titre\find("\r", 1, true)     or titre\find("\0", 1, true) then
    donnees.refus("Le titre ne peut pas contenir \\, {, } ni % : modifiez-le.", 400)
  local ligne_cible
  ligne_texte = p.ligne[1]
  if ligne_texte and ligne_texte != "" 
    if not ligne_texte\match("^%d+$") 
      donnees.refus("Numéro de ligne invalide.", 400)
    ligne_cible = tonumber(ligne_texte)
  ligne_apres, voisin = inclusions.point_insertion_include(contenu, ligne_cible)
  if not ligne_apres 
    donnees.refus(voisin, 400)
  if not inclusions.chemin_relatif_valide(voisin, ".sil") 
    donnees.refus("Chemin du jour voisin invalide.", 400)
  dossier = voisin\match("^(.*)/[^/]*$") or ""
  base_dossier = base .. (dossier != "" and ("/" .. dossier) or "")
  etat_dossier = unix.stat(base_dossier)
  if not etat_dossier or not unix.S_ISDIR(etat_dossier\mode()) 
    donnees.refus("Le dossier du jour voisin est introuvable : " .. dossier, 400)
  e = donnees.editable(reglages)
  utilises = clavis_du_document(base, e.source)
  local chemin_nouveau, rel_nouveau
  for i = 1, 1000 
    candidat = i == 1 and "jour" or ("jour-" .. i)
    rel = (dossier != "" and (dossier .. "/") or "") .. candidat .. ".sil"
    if not utilises[candidat] and inclusions.chemin_valide(base, rel) 
      chemin = base .. "/" .. rel
      contenu_jour = "\\dies[clavis=" .. candidat .. "]{" .. titre .. "}\n"
      if donnees.ecrire_exclusif(chemin, contenu_jour) 
        chemin_nouveau = chemin
        rel_nouveau = rel
        break
  if not chemin_nouveau 
    donnees.refus("Impossible de créer le jour : aucun nom libre dans ce dossier.", 500)
  nouveau_parent, ligne_inseree = inclusions.inserer_include(
    contenu, ligne_apres, rel_nouveau, titre)
  if not nouveau_parent 
    pcall(unix.unlink, chemin_nouveau)
    donnees.refus(ligne_inseree, 400)
  ok, erreur = pcall(donnees.enregistrer_editable, racine, nom,
    nouveau_parent, reglages, partie, { forcer: true, brut: true })
  if not ok 
    pcall(unix.unlink, chemin_nouveau)
    error(erreur, 0)
  return {
    message: "Jour « " .. titre .. " » ajouté.",
    empreinte: donnees.empreinte(nouveau_parent),
    texte: nouveau_parent,
    partie: rel_nouveau,
    ligne: ligne_inseree,
  }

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
    ["/doc"]: (nom, p) ->
      reglages = donnees.reglages(racine, nom)
      partie = valider_partie(nom, reglages, p)
      fichier = p.fichier[1]
      if fichier == "" 
        fichier = nil
      local message
      retablie = p.retablie[1]
      if retablie and retablie != "" 
        temps = versions.temps(retablie)
        if not temps 
          donnees.refus("Identifiant de version invalide : le lien est abîmé ou a été modifié.", 400)
        message = "Version du " .. versions.date_complete(temps) .. " rétablie."
      reparti = p.reparti[1]
      if not message and reparti and reparti\match("^%d+$") 
        message = "Fichier réparti en " .. reparti .. " parties."
      mode = mode_apercu(p, partie, false)
      page_document(nom, nil, nil, partie, fichier, message, mode)
    ,
    ["/versions"]: (nom, p) ->
      reglages = exiger_editable(nom)
      exiger_libre()
      partie = valider_partie(nom, reglages, p)
      fichier = p.fichier[1]
      if fichier == "" 
        fichier = nil
      local piece
      if fichier 
        piece = donnees.valider_fichier(racine, nom, reglages, partie, fichier)
      e = donnees.editable(reglages)
      rel = fichier or partie or e.source
      local titre_niveau
      if fichier 
        titre_niveau = inclusions.titre_cantus(piece, fichier)
      elseif partie 
        fil = donnees.fil_ariane(racine, nom, reglages, partie)
        titre_niveau = fil[#fil] and fil[#fil].titre
      base = donnees.dossier_editable(racine, nom, reglages)
      liste = versions.lister(base, rel)
      for _, version in ipairs(liste) 
        version.date = versions.date_fr(version.temps)
      choisi = p.version[1]
      local selection, lignes, changees, identique
      if choisi and choisi != "" 
        temps = versions.temps(choisi)
        if not temps 
          donnees.refus("Identifiant de version invalide : le lien est abîmé ou a été modifié.", 400)
        texte = versions.lire(base, rel, choisi)
        if texte == nil 
          donnees.refus("Cette version n’existe plus : choisissez-en une dans la liste.", 404)
        local actuel
        if fichier 
          actuel = donnees.lire_fichier(racine, nom, reglages, fichier)
        else
          actuel = donnees.lire_editable(racine, nom, reglages, partie)
        identique = actuel == texte
        if not identique 
          lignes, changees = versions.diff_lignes(actuel, texte)
        selection = {
          id: choisi,
          texte: texte,
          date_complete: versions.date_complete(temps),
        }
      html(pages.versions({
        nom: nom, titre: documents.titre(reglages, nom), titre_niveau: titre_niveau,
        partie: partie, fichier: fichier, rel: rel,
        versions: liste, selection: selection,
        lignes: lignes, changees: changees, identique: identique,
      }))
    ,
    ["/arbre"]: (nom, p) ->
      reglages = exiger_editable(nom)
      partie = valider_partie(nom, reglages, p)
      if partie 
        texte = donnees.lire_editable(racine, nom, reglages, partie)
        pieces = inclusions.cantus(texte)
        blocs = inclusions.blocs_cantus(texte)
        for _, piece in ipairs(pieces) 
          piece.lignes = blocs[piece.ligne] or 1
        for _, c in ipairs(inclusions.citations_ly(texte)) 
          nom_f = c.source\match("([^/]+)$") or c.source
          pieces[#pieces + 1] = { source: c.source, ligne: c.ligne, lignes: 1,
            id: nom_f\gsub("%.[^.]+$", ""), titre: nom_f, genre: "LilyPond", type: "ly" }
        table.sort(pieces, (a, b) -> return (a.ligne or 0) < (b.ligne or 0))
        if #pieces == 0 
          pieces[0] = false
        reponse_json(EncodeJson(pieces))
        return
      arbre = donnees.arbre_document(racine, nom, reglages,
        documents.titre(reglages, nom))
      completer_arbre(arbre, nom, reglages)
      autres = donnees.fichiers(racine, nom, reglages)
      if #autres == 0 
        autres[0] = false
      reponse_json(EncodeJson({ arbre: arbre, autres: autres }))
    ,
    ["/chants"]: (nom, p) ->
      reglages = exiger_editable(nom)
      exiger_libre()
      requete = p.requete[1] or ""
      if #requete > 200 
        requete = requete\sub(1, 200)
      chants = donnees.rechercher_chants(racine, requete)
      if chants == nil 
        reponse_json(EncodeJson({ disponibles: false, chants: { [0]: false } }))
        return
      if #chants == 0 
        chants[0] = false
      reponse_json(EncodeJson({ disponibles: true, chants: chants }))
    ,
    ["/pieces"]: (nom, p) ->
      jour = jour_demande(p)
      reglages = donnees.reglages(racine, nom)
      html(contenu_modele.pieces({ nom: nom, titre: documents.titre(reglages, nom), jour: jour,
        pieces: donnees.pieces(racine, jour), exclues: reglages.exclues[jour.key] }))
    ,
    ["/suivi"]: (nom, p) ->
      reglages = donnees.reglages(racine, nom)
      partie = valider_partie(nom, reglages, p)
      fichier = p.fichier[1]
      cible = partie
      if fichier and fichier != "" and inclusions.est_partition_source(fichier) 
        ext = fichier\match("(%.[^./]+)$")
        base = donnees.dossier_editable(racine, nom, reglages)
        if inclusions.chemin_valide(base, fichier, nil, ext) 
          cible = fichier
      titre = documents.titre(reglages, nom)
      etat = gravure.etat(racine, nom, cible)
      e = donnees.editable(reglages)
      html(pages.suivi(nom, titre, etat, pdf_present(nom, etat, reglages, cible),
        chemin_apercu(nom, etat, reglages, cible) != nil,
        { partie: partie, source: partie or (e and e.source),
          maitre: e and e.source,
          fichier: (fichier and fichier != "") and fichier or nil }))
    ,
    ["/etat"]: (nom, p) ->
      reglages = donnees.reglages(racine, nom)
      partie = valider_partie(nom, reglages, p)
      fichier = p.fichier[1]
      cible = partie
      if fichier and fichier != "" and inclusions.est_partition_source(fichier) 
        ext = fichier\match("(%.[^./]+)$")
        base = donnees.dossier_editable(racine, nom, reglages)
        if inclusions.chemin_valide(base, fichier, nil, ext) 
          cible = fichier
      etat = gravure.etat(racine, nom, cible)
      copie = unix.stat(donnees.apercu_pdf(racine, nom, cible, reglages)) != nil
      courant = pdf_present(nom, etat, reglages, cible)
      apercu = copie or courant
      precedent = apercu and etat.etat != "fini" and etat.etat != "jamais" or false
      perime = apercu_est_perime(nom, etat, apercu, reglages, cible)
      corps = EncodeJson({
        etat: etat.etat,
        phase: etat.phase,
        passe: etat.passe,
        page: etat.page,
        message: etat.message,
        ligne: etat.ligne,
        colonne: etat.colonne,
        fichier: etat.fichier,
        journal: pages.journal_etat(etat),
        texte: pages.texte_etat(etat),
        pdf: courant,
        apercu: apercu,
        apercu_precedent: precedent,
        apercu_perime: perime,
      })
      reponse_json(corps)
    ,
    ["/sync"]: (nom, p) ->
      reglages = donnees.reglages(racine, nom)
      partie = valider_partie(nom, reglages, p)
      mode = mode_apercu(p, partie, false)
      partie_ap = partie_apercu(mode, partie)
      etat = gravure.etat(racine, nom, partie_ap)
      chemin = chemin_sync(nom, etat, reglages, partie_ap)
      if not chemin 
        SetStatus(200)
        SetHeader("Content-Type", "application/json; charset=utf-8")
        SetHeader("Cache-Control", "no-store")
        SetHeader("X-Content-Type-Options", "nosniff")
        Write("[]")
        return
      texte = donnees.lire(chemin)
      if not texte or texte == "" 
        texte = "[]"
      SetStatus(200)
      SetHeader("Content-Type", "application/json; charset=utf-8")
      SetHeader("Cache-Control", "no-store")
      SetHeader("X-Content-Type-Options", "nosniff")
      Write(texte)
    ,
    ["/pdf"]: (nom, p) ->
      reglages = donnees.reglages(racine, nom)
      partie = valider_partie(nom, reglages, p)
      fichier = p.fichier[1]
      cible = partie
      if fichier and fichier != "" and inclusions.est_partition_source(fichier) 
        ext = fichier\match("(%.[^./]+)$")
        base = donnees.dossier_editable(racine, nom, reglages)
        if inclusions.chemin_valide(base, fichier, nil, ext) 
          cible = fichier
      mode = mode_apercu(p, cible, true)
      partie_ap = partie_apercu(mode, cible)
      etat_ap = gravure.etat(racine, nom, partie_ap)
      local chemin
      demande_apercu = p.apercu[1] and p.apercu[1] != ""
      if demande_apercu 
        chemin = chemin_apercu(nom, etat_ap, reglages, partie_ap)
      else
        etat = gravure.etat(racine, nom, cible)
        if pdf_present(nom, etat, reglages, cible) 
          chemin = donnees.pdf(racine, nom, reglages, cible)
      partie_servie = cible
      if demande_apercu then partie_servie = partie_ap
      if not chemin and demande_apercu and cible != partie and mode != "maitre" 
        etat_partie = gravure.etat(racine, nom, partie)
        chemin = chemin_apercu(nom, etat_partie, reglages, partie)
        if chemin then partie_servie = partie
      if not chemin 
        donnees.refus(PAS_DE_PDF, 404)
      nom_fichier = partie_servie and inclusions.nom_partie(partie_servie) or nom
      servir_pdf(chemin, nom_fichier, p.telecharger[1])
    ,
  },
  POST: {
    ["/documents"]: (_, p) ->
      -- Sans titre : l'ancienne demande, par identifiant.
      nom = p.titre[1] and creer_depuis_modele(p) or creer_par_nom(p)
      rediriger("/doc?nom=" .. nom)
    ,
    ["/renommer"]: (nom, p) ->
      documents.renommer(racine, nom, p.titre[1])
      rediriger("/")
    ,
    ["/dupliquer"]: (nom) ->
      documents.dupliquer(racine, nom)
      rediriger("/")
    ,
    ["/corbeille"]: (nom, p) ->
      titre = documents.titre(donnees.reglages(racine, nom), nom)
      cible = gravure.exclusivement(racine, nom, () ->
        return p.confirme[1] and documents.jeter(racine, nom)
      )
      if not cible 
        html(page_accueil.confirmer_corbeille(nom, titre))
        return
      rediriger("/?corbeille=" .. cible)
    ,
    ["/versions"]: (nom, p) ->
      reglages = exiger_editable(nom)
      exiger_libre()
      partie = valider_partie(nom, reglages, p)
      fichier = p.fichier[1]
      if fichier == "" 
        fichier = nil
      if fichier 
        donnees.valider_fichier(racine, nom, reglages, partie, fichier)
      id = p.version[1]
      temps = versions.temps(id)
      if not temps 
        donnees.refus("Identifiant de version invalide : le lien est abîmé ou a été modifié.", 400)
      e = donnees.editable(reglages)
      rel = fichier or partie or e.source
      base = donnees.dossier_editable(racine, nom, reglages)
      texte = versions.lire(base, rel, id)
      if texte == nil 
        donnees.refus("Cette version n’existe plus : choisissez-en une dans la liste.", 404)
      if fichier 
        donnees.enregistrer_fichier(racine, nom, texte, reglages, fichier, { forcer: true })
      else
        donnees.enregistrer_editable(racine, nom, texte, reglages, partie, { forcer: true })
      succes_ou_redirection(adresse("/doc", nom, partie, fichier) .. "&retablie=" .. id)
    ,
    ["/doc"]: (nom, p) ->
      reglages = donnees.reglages(racine, nom)
      partie = valider_partie(nom, reglages, p)
      fichier = p.fichier[1]
      if fichier == "" 
        fichier = nil
      if donnees.editable(reglages) 
        if fichier 
          donnees.valider_fichier(racine, nom, reglages, partie, fichier)
          source = p.source[1]
          if source == nil 
            donnees.refus("Le texte n’a pas été reçu : rechargez la page, puis recommencez.", 400)
          donnees.enregistrer_fichier(racine, nom, source, reglages, fichier)
          reglages.graver_auto = p.graver_auto[1] != nil
          donnees.enregistrer(racine, nom, reglages)
          if p.graver[1] 
            if inclusions.est_partition_source(fichier) 
              graver_document(nom, fichier, partie, fichier)
            else
              graver_document(nom, partie)
          else
            succes_ou_redirection(adresse("/doc", nom, partie, fichier))
          return
        source = p.source[1]
        if source == nil 
          if est_preparation(p) 
            -- Ancien formulaire de préparation renvoyé après la création :
            -- le document existe déjà, ne rien écrire.
            succes_ou_redirection(adresse("/doc", nom, partie))
          else
            donnees.refus("Le texte n’a pas été reçu : rechargez la page, puis recommencez.", 400)
          return
        donnees.enregistrer_editable(racine, nom, source, reglages, partie)
        reglages.graver_auto = p.graver_auto[1] != nil
        donnees.enregistrer(racine, nom, reglages)
        if p.graver[1] 
          graver_document(nom, partie)
        else
          succes_ou_redirection(adresse("/doc", nom, partie))
        return
      if p.creer[1] 
        exiger_libre()
        ok, resultat, code = pcall(() ->
          enregistrer(nom, p)
          choix = donnees.reglages(racine, nom)
          -- Un choix vide est refusé avant toute écriture du document.
          donnees.selection(donnees.ordo(racine), choix)
          ok_creation, message = gravure.exclusivement(racine, nom, () ->
            return gravure.creer_document(racine, nom, choix)
          )
          if not ok_creation 
            return "Création du document impossible : " .. message, 500
          choix.cree = true
          donnees.enregistrer(racine, nom, choix)
          donnees.maj_empreinte(racine, nom, choix)
          return nil
        )
        if not ok 
          if type(resultat) == "table" 
            page_document(nom, resultat.message, 400)
            return
          error(resultat, 0)
        if resultat 
          page_document(nom, resultat, code or 400)
          return
        rediriger("/doc?nom=" .. nom)
        return
      if p.graver[1] 
        donnees.refus("Ce modele est encore en préparation : cliquez sur « Créer le document ».")
      enregistrer(nom, p)
      if p.pieces[1] 
        -- Le choix des pièces d'un jour, après avoir enregistré.
        jour = jour_demande({ jour: p.pieces })
        rediriger("/pieces?nom=" .. nom .. "&jour=" .. EscapeParam(jour.key))
      else
        succes_ou_redirection("/doc?nom=" .. nom)
    ,
    ["/fichier"]: (nom, p) ->
      reglages = exiger_editable(nom)
      partie = valider_partie(nom, reglages, p)
      fichier, contenu = televersement()
      donnees.ajouter_fichier(racine, nom, fichier, contenu, reglages)
      rediriger(adresse("/doc", nom, partie))
    ,
    ["/fichier/supprimer"]: (nom, p) ->
      reglages = exiger_editable(nom)
      partie = valider_partie(nom, reglages, p)
      donnees.supprimer_fichier(racine, nom, p.fichier[1] or "", reglages)
      rediriger(adresse("/doc", nom, partie))
    ,
    ["/refaire"]: (nom) ->
      exiger_libre()
      nouveau = documents.refaire(racine, nom)
      rediriger("/doc?nom=" .. nouveau)
    ,
    ["/pieces"]: (nom, p) ->
      jour = jour_demande(p)
      reglages = donnees.reglages(racine, nom)
      gardees, rangs = {}, {}
      for _, v in ipairs(p.piece) 
        gardees[v] = true
      pieces = donnees.pieces(racine, jour)
      for _, piece in ipairs(pieces) 
        if not gardees[tostring(piece.rang)] 
          rangs[#rangs + 1] = piece.rang
      -- Un titre sans pièce fait échouer le contrôle des titres de scriptorium.
      if #pieces > 0 and #rangs == #pieces 
        donnees.refus("Gardez au moins une pièce ; pour retirer tout le jour, décochez-le dans "           .. "la liste des jours.")
      reglages.exclues[jour.key] = #rangs > 0 and rangs or nil
      donnees.enregistrer(racine, nom, reglages)
      rediriger("/doc?nom=" .. nom)
    ,
    ["/plan"]: (nom, p) ->
      reglages = exiger_editable(nom)
      exiger_libre()
      partie = valider_partie(nom, reglages, p)
      operation = p.operation[1] or ""
      if operation != "monter" and operation != "descendre"         and operation != "retirer" and operation != "annuler"         and operation != "ajouter-jour" and operation != "ajouter-chant" then
        donnees.refus("Action du plan inconnue : rechargez la page.", 400)
      empreinte = p.empreinte[1]
      if not empreinte or empreinte == "" 
        donnees.refus("L’empreinte du texte est absente : rechargez la page.", 400)
      contenu = donnees.lire_editable(racine, nom, reglages, partie)
      if empreinte != donnees.empreinte(contenu) 
        donnees.refus("Le texte a changé entre-temps : rechargez la page.", 409)
      base = donnees.dossier_editable(racine, nom, reglages)
      if operation == "ajouter-jour" 
        corps = ajouter_jour_plan(racine, nom, reglages, p, partie,
          contenu, base)
        reponse_json(EncodeJson(corps))
        return
      elseif operation == "ajouter-chant" 
        corps = ajouter_chant_plan(racine, nom, reglages, p, partie,
          contenu, base)
        reponse_json(EncodeJson(corps))
        return
      local nouveau, element, message, avant
      if operation == "annuler" 
        precedent = p.source[1]
        if precedent == nil 
          donnees.refus("Le texte précédent n’a pas été reçu : rechargez la page.", 400)
        nouveau = precedent
        message = "Texte précédent rétabli."
      else
        genre = p.genre[1]
        if genre != "include" and genre != "cantus" 
          donnees.refus("Ce genre de ligne n’est pas reconnu.", 400)
        ligne_texte = p.ligne[1] or ""
        local ligne
        if ligne_texte\match("^%d+$") 
          ligne = tonumber(ligne_texte)
        if not ligne or ligne < 1 
          donnees.refus("Numéro de ligne invalide.", 400)
        local titre
        if operation == "retirer" 
          nouveau, element = inclusions.retirer_ligne(contenu, genre, ligne)
          if not nouveau 
            donnees.refus(element, 400)
          avant = contenu
          titre = titre_element_plan(base, genre, element)
          message = "« " .. titre .. " » a été retiré."
        else
          nouveau, element = inclusions.deplacer_ligne(contenu, genre, ligne, operation)
          if not nouveau 
            donnees.refus(element, 400)
          titre = titre_element_plan(base, genre, element)
          message = "« " .. titre .. " » a été "             .. (operation == "monter" and "monté." or "descendu.")
      donnees.enregistrer_editable(racine, nom, nouveau, reglages, partie,
        { forcer: true, brut: true })
      corps = {
        message: message,
        empreinte: donnees.empreinte(nouveau),
        texte: nouveau,
      }
      if avant 
        corps.avant = avant
      reponse_json(EncodeJson(corps))
    ,
    ["/repartir"]: (nom, p) ->
      reglages = exiger_editable(nom)
      exiger_libre()
      partie = valider_partie(nom, reglages, p)
      empreinte = p.empreinte[1]
      if not empreinte or empreinte == "" 
        donnees.refus("L’empreinte du texte est absente : rechargez la page.", 400)
      local nombre
      gravure.exclusivement(racine, nom, () ->
        contenu = donnees.lire_editable(racine, nom, reglages, partie)
        if empreinte != donnees.empreinte(contenu) 
          donnees.refus("Le texte a changé entre-temps : rechargez la page.", 409)
        nombre = donnees.repartir(racine, nom, reglages, partie)
      )
      if GetHeader("X-Scriptorium") == "1" 
        reponse_json(EncodeJson({
          message: "Fichier réparti en " .. nombre .. " parties.",
          parties: nombre,
        }))
      else
        rediriger(adresse("/doc", nom, partie) .. "&reparti=" .. nombre)
    ,
    ["/partition"]: (nom, p) ->
      reglages = exiger_editable(nom)
      partie = valider_partie(nom, reglages, p)
      type_p = p.type[1] or "gabc"
      titre = (p.titre[1] or "")\gsub("[\r\n%z]", " ")\match("^%s*(.-)%s*$")
      source = p.source[1]
      if source == nil 
        donnees.refus("Le texte n’a pas été reçu : rechargez la page, puis recommencez.", 400)
      empreinte = p.empreinte[1]
      if empreinte and empreinte != "" 
        actuel = donnees.lire_editable(racine, nom, reglages, partie)
        if empreinte != donnees.empreinte(actuel) 
          donnees.refus("Le texte a changé entre-temps : rechargez la page.", 409)
      base = donnees.dossier_editable(racine, nom, reglages)

      module_charge = (texte, module) ->
        pat = module\gsub("%.", "%%.")
        for ligne in ((texte or "") .. "\n")\gmatch("([^\n]*)\n") 
          sans = ligne\gsub("%%.*", "")
          if sans\match("\\use%f[%W]") or sans\match("\\script%f[%W]") 
            if sans\match("module%s*=%s*[\"']*" .. pat)               or sans\match("src%s*=%s*[\"']*" .. pat) then
              return true
        return false

      ajouter_use = (texte, module) ->
        ligne_use = "\\use[module=" .. module .. "]"
        ls = {}
        for l in ((texte or "") .. "\n")\gmatch("([^\n]*)\n") 
          ls[#ls + 1] = l
        local dernier
        for i, l in ipairs(ls) 
          sans = l\gsub("%%.*", "")
          if sans\match("\\use%f[%W]") 
            dernier = i
        local pos
        if dernier 
          pos = dernier + 1
        else
          for i, l in ipairs(ls) 
            sans = l\gsub("%%.*", "")
            if sans\match("\\begin%f[%W]") and sans\match("{document}") 
              pos = i
              break
        if not pos then pos = 1
        table.insert(ls, pos, ligne_use)
        return table.concat(ls, "\n")

      types = {
        gabc: {
          dossier: "gabc",
          ext: ".gabc",
          modele: (t) ->
            nom_chant = t != "" and t or "Chant"
            return "name:" .. nom_chant\gsub("[;\r\n%%]", " ") .. ";\n%%\n(c4) A(g) (::)\n"
          ,
          commande: (rel) ->
            if donnees.type(reglages) == "libre" 
              return "\\gabcfile{" .. rel .. "}"
            return "\\cantus{" .. rel .. "}"
          ,
          module: () ->
            if donnees.type(reglages) == "libre" 
              return "packages.gabc"
            return nil
          ,
        },
        ly: {
          dossier: "partitions",
          ext: ".ly",
          modele: (t) ->
            entete = t != "" and ('\\header { title = "' .. t\gsub('[\\"]', '') .. '" }\n') or ""
            return '\\version "2.24.0"\n' .. entete .. "\\relative c' {\n  c4 d e f | g2 g |\n}\n"
          ,
          commande: (rel) ->
            return "\\lilypondfile{" .. rel .. "}"
          ,
          module: () -> return "packages.lilypond",
        },
      }
      cfg = types[type_p]
      if not cfg 
        donnees.refus("Type de partition inconnu.", 400)
      repli = type_p == "ly" and "partition" or "chant"
      nom_base = documents.identifiant(titre, repli)
      dossier = base .. "/" .. cfg.dossier
      etatd = unix.stat(dossier, unix.AT_SYMLINK_NOFOLLOW)
      if not etatd 
        assert(unix.makedirs(dossier))
      local rel
      for i = 1, 1000 
        suffixe = i == 1 and "" or ("-" .. i)
        candidat = cfg.dossier .. "/" .. nom_base .. suffixe .. cfg.ext
        if inclusions.chemin_valide(base, candidat, nil, cfg.ext)           and donnees.ecrire_exclusif(base .. "/" .. candidat, cfg.modele(titre)) then
          rel = candidat
          break
      if not rel 
        donnees.refus("Impossible de créer la partition.", 500)

      ls = {}
      for l in (source .. "\n")\gmatch("([^\n]*)\n") 
        ls[#ls + 1] = l
      if #ls == 0 then ls[1] = ""
      ligne = tonumber(p.ligne[1] or "")
      ligne_apres = #ls
      if ligne and ligne > 0 
        ligne_apres = math.max(1, math.min(math.floor(ligne), #ls))
        point = inclusions.point_insertion_cantus(source, ligne_apres)
        if type(point) == "number" 
          ligne_apres = point
      insertion = ligne_apres + 1
      local debut_doc, fin_doc
      for i, l in ipairs(ls) 
        sans = l\gsub("%%.*", "")
        if not debut_doc and sans\match("\\begin%f[%W]") and sans\match("{document}") 
          debut_doc = i
        if not fin_doc and sans\match("\\end%s*{document}") 
          fin_doc = i
      if debut_doc and insertion <= debut_doc then insertion = debut_doc + 1
      if fin_doc and insertion > fin_doc then insertion = fin_doc
      if insertion < 1 then insertion = 1
      if insertion > #ls + 1 then insertion = #ls + 1
      table.insert(ls, insertion, cfg.commande(rel))
      nouveau = table.concat(ls, "\n")

      module_requis = cfg.module and cfg.module() or nil
      e = donnees.editable(reglages)
      maitre = e.source
      rel_edite = partie or maitre
      local ancien_maitre
      if module_requis 
        texte_maitre = (rel_edite == maitre) and nouveau or donnees.lire_editable(racine, nom, reglages, nil)
        if not module_charge(texte_maitre, module_requis) 
          avec_use = ajouter_use(texte_maitre, module_requis)
          if rel_edite == maitre 
            nouveau = avec_use
          else
            ancien_maitre = texte_maitre
            ok_m, err_m = pcall(donnees.enregistrer_editable, racine, nom, avec_use, reglages, nil, { forcer: true })
            if not ok_m 
              pcall(unix.unlink, base .. "/" .. rel)
              error(err_m, 0)

      ok_e, err_e = pcall(donnees.enregistrer_editable, racine, nom, nouveau, reglages, partie)
      if not ok_e 
        pcall(unix.unlink, base .. "/" .. rel)
        if ancien_maitre 
          pcall(donnees.enregistrer_editable, racine, nom, ancien_maitre, reglages, nil, { forcer: true })
        error(err_e, 0)
      url = adresse("/doc", nom, partie, rel)
      reponse_json(EncodeJson({ url: url, fichier: rel }))
    ,
    ["/graver"]: (nom, p) ->
      reglages = donnees.reglages(racine, nom)
      partie = valider_partie(nom, reglages, p)
      fichier = p.fichier[1]
      if fichier and fichier != "" and inclusions.est_partition_source(fichier) 
        donnees.valider_fichier(racine, nom, reglages, partie, fichier)
        graver_document(nom, fichier, partie, fichier)
      else
        graver_document(nom, partie)
    ,
    ["/arreter"]: (nom, p) ->
      reglages = donnees.reglages(racine, nom)
      partie = valider_partie(nom, reglages, p)
      fichier = p.fichier[1]
      cible = partie
      if fichier and fichier != "" and inclusions.est_partition_source(fichier) 
        ext = fichier\match("(%.[^./]+)$")
        base = donnees.dossier_editable(racine, nom, reglages)
        if inclusions.chemin_valide(base, fichier, nil, ext) 
          cible = fichier
      gravure.arreter(racine, nom, cible)
      succes_ou_redirection(adresse("/suivi", nom, partie, (fichier and fichier != "" and fichier or nil)))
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

SANS_DOCUMENT = {}
for chemin in ("/ /documents /favicon.ico /quitter /editeur.js /apercu.js /confort.js "   .. "/pdf.worker.js")\gmatch("%S+") do
  SANS_DOCUMENT[chemin] = true

-- Sert une image du guide contre la liste blanche de aide.lua : aucun chemin
-- libre n'est accepté.
servir_image_aide = (nom) ->
  type_image = pages_aide.image(nom)
  if not type_image 
    donnees.refus("Cette page n’existe pas : revenez à l’accueil.", 404)
  f = io.open("/zip/aide/" .. nom, "rb")
  if not f 
    donnees.refus("Cette image manque dans Scriptorium : téléchargez-le de nouveau.", 404)
  contenu = f\read("a") or ""
  f\close()
  SetStatus(200)
  SetHeader("Content-Type", type_image.type)
  SetHeader("Cache-Control", "no-store")
  SetHeader("X-Content-Type-Options", "nosniff")
  Write(contenu)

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
