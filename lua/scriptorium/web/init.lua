-- « scriptorium.com web » et « scriptorium.com » sans argument : serveur redbean de
-- l'interface.
--
-- N'écoute que 127.0.0.1 sans --adresse. Tout ce qui écrit ou lance est un
-- POST ; les en-têtes Host (toujours) et Origin (POST) doivent désigner ce
-- serveur, pour qu'aucune autre page du navigateur ne puisse s'en servir.

local contenu_modele = require("scriptorium.web.contenu")
local documents = require("scriptorium.web.documents")
local donnees = require("scriptorium.web.donnees")
local modeles = require("scriptorium.web.modeles")
local page_accueil = require("scriptorium.web.accueil")
local gravure = require("scriptorium.web.gravure")
local inclusions = require("scriptorium.inclusions")
local repartir_module = require("scriptorium.repartir")
local pages = require("scriptorium.web.pages")
local pages_aide = require("scriptorium.web.aide")
local versions = require("scriptorium.web.versions")

local M = {}

local aide = [[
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

local racine, port, adresse, serveur

local function echec (message)
  io.stderr:write("web : ", message, "\n")
  unix.exit(2)
end

local function lire_arguments (args)
  local reglages = { ["--adresse"] = "127.0.0.1" }
  local i = 1
  while args[i] do
    local a = args[i]
    if a == "-h" or a == "--help" then
      io.write(aide)
      io.stdout:flush()
      unix.exit(0)
    end
    if a == "--sans-navigateur" then
      reglages[a] = true
      i = i + 1
    else
      local nom, valeur = a:match("^(%-%-%a+)=(.*)$")
      nom = nom or a
      if nom ~= "--port" and nom ~= "--adresse" and nom ~= "--donnees" then
        echec("option inconnue : " .. a .. " (voir --help)")
      end
      if not valeur then
        i = i + 1
        valeur = args[i] or echec("valeur manquante pour " .. a)
      end
      reglages[nom] = valeur
      i = i + 1
    end
  end
  return reglages
end

-- Vrai si le port est libre sur l'adresse (essai par unix.bind, socket
-- refermée aussitôt).
local function port_libre (ip, p)
  local fd = unix.socket(unix.AF_INET, unix.SOCK_STREAM, 0)
  if not fd then
    return false
  end
  local libre = unix.bind(fd, ip, p)
  unix.close(fd)
  return libre and true or false
end

local function choisir_port (ip)
  for p = 8080, 8099 do
    if port_libre(ip, p) then
      return p
    end
  end
  echec("aucun port libre de 8080 à 8099")
end

local function sur_boucle_locale ()
  return adresse:match("^127%.") ~= nil
end

function M.demarrer (args)
  local r = lire_arguments(args)
  adresse = r["--adresse"]
  pages.quitter = sur_boucle_locale()
  local ip = ParseIp and ParseIp(adresse)
  if not ip or ip == -1 then
    echec("--adresse attend une adresse IPv4")
  end
  if r["--port"] then
    port = math.tointeger(tonumber(r["--port"]))
    if not port or port < 1 or port > 65535 then
      echec("--port attend un nombre de 1 à 65535")
    end
  else
    port = choisir_port(ip)
  end
  local dossier = r["--donnees"]
  if not dossier then
    local etat_courant = unix.stat("donnees")
    if etat_courant and unix.S_ISDIR(etat_courant:mode()) then
      dossier = "donnees"
    else
      dossier = (SCRIPTORIUM_EXE:match("^(.*)/") or ".") .. "/donnees"
      if not unix.stat(dossier) then
        local fait, erreur = unix.makedirs(dossier, 493) -- 0755
        if not fait then
          echec("création impossible du dossier de données " .. dossier .. " : " ..
            tostring(erreur) ..
            " (créez « donnees/ » dans le dossier courant ou passez --donnees DOSSIER)")
        end
      end
    end
  end
  racine = unix.realpath(dossier) or echec("dossier de données absent : " .. dossier)
  local etat_racine = unix.stat(racine)
  if not etat_racine or not unix.S_ISDIR(etat_racine:mode()) then
    echec("dossier de données absent : " .. dossier)
  end
  serveur = unix.getpid()
  ProgramAddr(adresse)
  ProgramPort(port)
  if not r["--sans-navigateur"] then
    LaunchBrowser("/")
  end
  ProgramMaxPayloadSize(donnees.TAILLE_FICHIER_MAX + 4 * 1024 * 1024)
  -- Une connexion inactive est fermée au bout de 5 s (au lieu de 60 s).
  ProgramTimeout(5000)
  ProgramBrand("scriptorium")
  function OnServerStart ()
    io.write("scriptorium : http://", adresse == "0.0.0.0" and "127.0.0.1" or adresse, ":", port,
      "/ (données : ", racine, ")\n")
    io.stdout:flush()
  end
  function OnHttpRequest ()
    M.requete()
  end
end

-- L'en-tête Host désigne-t-il ce serveur ? Un nom quelconque est refusé (un
-- domaine étranger peut se résoudre en 127.0.0.1).
local function hote_admis (hote)
  local nom, p = (hote or ""):match("^([^:]+):(%d+)$")
  if not nom then
    nom, p = hote, "80"
  end
  if tonumber(p) ~= port then
    return false
  end
  if nom == adresse or (nom == "localhost" and (adresse == "127.0.0.1" or adresse == "0.0.0.0")) then
    return true
  end
  return adresse == "0.0.0.0" and nom:match("^%d+%.%d+%.%d+%.%d+$") ~= nil
end

local function html (corps, code)
  SetStatus(code or 200)
  SetHeader("Content-Type", "text/html; charset=utf-8")
  SetHeader("Cache-Control", "no-store")
  SetHeader("X-Content-Type-Options", "nosniff")
  SetHeader("Content-Security-Policy",
    "default-src 'none'; style-src 'unsafe-inline'; script-src 'self' 'unsafe-inline'; "
      .. "worker-src 'self'; connect-src 'self'; img-src 'self' data: blob:; "
      .. "font-src 'self' data: blob:; form-action 'self'; base-uri 'none'")
  Write(corps)
end

local function rediriger (chemin)
  SetStatus(303)
  SetHeader("Location", chemin)
end

-- Réponse à une requête de script : pas de redirection ni de page à relire.
local function succes_ou_redirection (chemin)
  if GetHeader("X-Scriptorium") == "1" then
    SetStatus(204)
    return
  end
  rediriger(chemin)
end

-- Paramètres en ensemble de listes : un nom peut revenir (cases cochées).
local function parametres ()
  local r = {}
  for _, p in ipairs(GetParams()) do
    r[p[1]] = r[p[1]] or {}
    table.insert(r[p[1]], p[2] or "")
  end
  return setmetatable(r, { __index = function () return {} end })
end

local function televersement ()
  local type_contenu = GetHeader("Content-Type") or ""
  local frontiere = type_contenu:match('^multipart/form%-data;%s*boundary="?([^";]+)"?')
  if not frontiere then
    donnees.refus("envoi de fichier attendu en multipart/form-data.")
  end
  local marque = ("--" .. frontiere):gsub("%W", "%%%0")
  local entetes, contenu = (GetBody() or ""):match(
    marque .. "\r\n(.-)\r\n\r\n(.-)\r\n" .. marque)
  local nom_champ = entetes and entetes:match('name="([^"]*)"')
  local nom_fichier = entetes and entetes:match('filename="([^"]*)"')
  if nom_champ ~= "fichier" or not nom_fichier then
    donnees.refus("Aucun fichier reçu : choisissez un fichier, puis « Envoyer ».")
  end
  return nom_fichier, contenu
end

local function partie_demandee (p)
  local partie = p.partie[1]
  if partie == nil or partie == "" then
    return nil
  end
  return partie
end

local function valider_partie (nom, reglages, p)
  return donnees.valider_partie(racine, nom, reglages, partie_demandee(p))
end

-- Adresse d'une route du document en conservant le niveau demandé et, pour
-- l'édition d'un chant, le fichier GABC.
local function adresse (chemin, nom, partie, fichier)
  local r = chemin .. "?nom=" .. nom
  if partie then
    r = r .. "&partie=" .. partie
  end
  if fichier then
    r = r .. "&fichier=" .. fichier
  end
  return r
end

local function pdf_present (nom, etat, reglages, partie)
  -- Après un échec ou un arrêt, le PDF d'une passe n'est pas le document.
  local chemin = donnees.pdf(racine, nom, reglages, partie)
  return etat.etat == "fini" and chemin ~= nil and unix.stat(chemin) ~= nil
end

-- Mode d'aperçu demandé : "maitre" (PDF du document entier) ou "partie".
local function mode_apercu (p, partie, accepte_un)
  local v = p.apercu[1] or ""
  if v == "" then return "partie" end
  if v == "maitre" then
    if not partie then
      donnees.refus("Le choix d’aperçu « maitre » ne s’utilise qu’avec une partie.", 400)
    end
    return "maitre"
  end
  if accepte_un and v == "1" then return "partie" end
  donnees.refus("Choix d’aperçu invalide.", 400)
end

-- Partie dont le PDF sert d'aperçu : aucune (document entier) en mode "maitre".
local function partie_apercu (mode, partie)
  if mode == "maitre" then return nil end
  return partie
end

-- Dernier PDF réussi : la copie faite à la fin de la gravure, ou à défaut le
-- PDF courant s'il est le document fini.
local function chemin_apercu (nom, etat, reglages, partie)
  local copie = donnees.apercu_pdf(racine, nom, partie, reglages)
  if unix.stat(copie) then
    return copie
  end
  if pdf_present(nom, etat, reglages, partie) then
    return donnees.pdf(racine, nom, reglages, partie)
  end
end

-- Repères de synchronisation du PDF affiché : à côté de la copie d'aperçu si
-- elle existe, sinon à côté du PDF courant fini. nil s'il n'y en a pas.
local function chemin_sync (nom, etat, reglages, partie)
  local apercu = donnees.apercu_pdf(racine, nom, partie, reglages)
  if unix.stat(apercu) then
    local s = apercu .. ".sync.json"
    if unix.stat(s) then
      return s
    end
    return nil
  end
  if pdf_present(nom, etat, reglages, partie) then
    local pdf = donnees.pdf(racine, nom, reglages, partie)
    local s = pdf and (pdf .. ".sync.json")
    if s and unix.stat(s) then
      return s
    end
  end
  return nil
end

local function apercu_est_perime (nom, etat, apercu, reglages, partie)
  if not apercu or etat.texte_sha256 == nil then
    return false
  end
  local empreinte = donnees.empreinte_editable(racine, nom, reglages, partie)
  return donnees.est_perime(empreinte, etat)
end

-- Ajoute l'état d'aperçu de chaque nœud de l'arbre et retire l'empreinte
-- interne. Un nœud manquant n'a jamais d'aperçu. Les dossiers d'état et de
-- PDF sont calculés une fois par nœud.
local function completer_arbre (noeud, nom, reglages, contexte)
  contexte = contexte or {
    base_gravures = donnees.dossier_editable(racine, nom, reglages) .. "/gravures/",
    dossier_document = donnees.dossier(racine, nom),
    pdf_maitre = donnees.pdf(racine, nom, reglages),
  }
  local partie = noeud.partie
  local dossier
  if partie then
    dossier = contexte.base_gravures .. inclusions.chemin_gravure(partie)
  else
    dossier = contexte.dossier_document
  end
  local etat
  local apercu = false
  if not noeud.manquant then
    local dossier_etat = unix.stat(dossier)
    if dossier_etat and unix.S_ISDIR(dossier_etat:mode()) then
      if unix.stat(dossier .. "/dernier.pdf") then
        apercu = true
      end
      etat = gravure.etat_fichier(dossier)
      if not apercu and etat.etat == "fini" then
        local pdf
        if partie then
          pdf = dossier .. "/" .. inclusions.nom_partie(partie) .. ".pdf"
        else
          pdf = contexte.pdf_maitre
        end
        apercu = pdf ~= nil and unix.stat(pdf) ~= nil
      end
    end
  end
  if apercu and donnees.est_perime(noeud._empreinte, etat) then
    noeud.apercu = "en-retard"
  elseif apercu then
    noeud.apercu = "a-jour"
  else
    noeud.apercu = "absent"
  end
  noeud._empreinte = nil
  for _, enfant in ipairs(noeud.enfants) do
    completer_arbre(enfant, nom, reglages, contexte)
  end
end

local function reponse_json (corps)
  SetStatus(200)
  SetHeader("Content-Type", "application/json; charset=utf-8")
  SetHeader("Cache-Control", "no-store")
  SetHeader("X-Content-Type-Options", "nosniff")
  Write(corps)
end

local function accueil (jete)
  local liste = documents.liste(racine)
  for _, d in ipairs(liste) do
    local reglages = donnees.reglages(racine, d.nom)
    local etat = gravure.etat(racine, d.nom)
    d.etat = etat.etat
    d.pdf = chemin_apercu(d.nom, etat, reglages) ~= nil
  end
  html(page_accueil.accueil({
    documents = liste,
    grandeurs = donnees.grandeurs(racine),
    local_seul = sur_boucle_locale(),
    racine = racine,
    jete = documents.jete(racine, jete),
  }))
end

local MESSAGE_LIBRE = "Les documents dont le texte se modifie ne s’ouvrent que sur "
  .. "l’ordinateur où tourne Scriptorium (boucle locale) : faites-le depuis cet ordinateur."

local function exiger_libre ()
  if not sur_boucle_locale() then
    donnees.refus(MESSAGE_LIBRE, 403)
  end
end

-- Un document qui a un texte modifiable (document libre ou modele créé) ;
-- rend ses réglages. Un modele en préparation n'en a pas encore.
local function exiger_editable (nom)
  local reglages = donnees.reglages(racine, nom)
  if not donnees.editable(reglages) then
    donnees.refus("Ce document n’a pas encore de texte à modifier : créez d’abord le modele.")
  end
  return reglages
end

-- Ne retient d'une liste reçue que les valeurs connues, dans l'ordre connu.
local function choisies (recues, connues)
  local vues = {}
  for _, v in ipairs(recues) do
    vues[v] = true
  end
  local r = {}
  for _, v in ipairs(connues) do
    if vues[v] then
      r[#r + 1] = v
      vues[v] = nil
    end
  end
  local inconnue = next(vues)
  if inconnue then
    donnees.refus("Choix inconnu : " .. inconnue .. ". Rechargez la page, puis recommencez.")
  end
  return r
end

-- Champs du formulaire de préparation d'un modele (ancien formulaire renvoyé
-- après la création, ou double clic sur « Créer le document »).
local champs_preparation = { "creer", "mode", "profil", "section", "annexe",
  "periode", "jour", "pieces", "format" }

local function est_preparation (p)
  for _, cle in ipairs(champs_preparation) do
    if #p[cle] > 0 then
      return true
    end
  end
  for _, champ in ipairs(donnees.champs) do
    if #p[champ.nom] > 0 then
      return true
    end
  end
  return false
end

local function enregistrer (nom, p)
  local reglages = donnees.reglages(racine, nom)
  local ordo = donnees.ordo(racine)
  local sections, periodes, jours = {}, {}, {}
  for _, s in ipairs(ordo.sections) do
    sections[#sections + 1] = s.id
    for _, j in ipairs(s.days or {}) do
      jours[#jours + 1] = j.key
    end
  end
  for periode in pairs(donnees.periodes(racine)) do
    periodes[#periodes + 1] = periode
  end
  table.sort(periodes)
  local mode = p.mode[1]
  if mode ~= "sections" and mode ~= "periodes" and mode ~= "jours" then
    donnees.refus("Indiquez ce que le livre doit contenir : parties, périodes ou jours.")
  end
  reglages.mode = mode
  reglages.sections = choisies(p.section, sections)
  reglages.annexes = choisies(p.annexe, sections)
  reglages.periodes = choisies(p.periode, periodes)
  reglages.jours = choisies(p.jour, jours)
  reglages.profil = p.profil[1] or reglages.profil
  local valeurs = { format = p.format[1] }
  for _, champ in ipairs(donnees.champs) do
    valeurs[champ.nom] = p[champ.nom][1]
  end
  reglages.options = donnees.options(valeurs, donnees.profil(racine, reglages.profil))
  donnees.enregistrer(racine, nom, reglages)
end

local function page_document (nom, erreur, code, partie, fichier, message, apercu_mode)
  local reglages = donnees.reglages(racine, nom)
  local piece
  if fichier then
    piece = donnees.valider_fichier(racine, nom, reglages, partie, fichier)
  end
  local cible = (fichier and donnees.extension_fichier(fichier)) and fichier or partie
  local etat_cible = gravure.etat(racine, nom, cible)
  local e = donnees.editable(reglages)
  local apercu_propre = chemin_apercu(nom, etat_cible, reglages, cible) ~= nil
  local apercu_propre_perime = apercu_est_perime(nom, etat_cible, apercu_propre, reglages, cible)
  local etat_maitre = cible and gravure.etat(racine, nom, nil) or etat_cible
  local apercu_maitre = cible and (chemin_apercu(nom, etat_maitre, reglages, nil) ~= nil) or false
  local mode = "partie"
  local auto_graver_partie = false
  if cible then
    if apercu_mode == "maitre" then
      mode = "maitre"
    elseif apercu_propre and not apercu_propre_perime then
      mode = "partie"
    else
      local feuille = true
      if not fichier and cible == partie then
        local source_partie = donnees.lire_editable(racine, nom, reglages, partie) or ""
        feuille = #inclusions.lister(source_partie) == 0
      end
      if apercu_propre then
        mode = "partie" -- PDF propre périmé : l'afficher en attendant
      elseif apercu_maitre then
        mode = "maitre"
      end
      if feuille and apercu_mode ~= "maitre"
        and not gravure.en_cours(racine, nom) then
        local empreinte = donnees.empreinte_editable(racine, nom, reglages, cible)
        local echec_meme_texte = etat_cible.etat == "echec" and etat_cible.texte_sha256 == empreinte
        if not echec_meme_texte then
          auto_graver_partie = true
        end
      end
    end
  end
  local partie_ap = partie_apercu(mode, cible)
  local etat_ap, apercu = etat_cible, apercu_propre
  if mode == "maitre" then
    etat_ap, apercu = etat_maitre, apercu_maitre
  end
  local d = { nom = nom, titre = documents.titre(reglages, nom), reglages = reglages,
    etat = etat_ap, pdf = pdf_present(nom, etat_ap, reglages, partie_ap), partie = partie,
    cible_apercu = cible, partie_doc = partie,
    fichier = fichier, piece = piece,
    apercu = apercu, apercu_perime = apercu_est_perime(nom, etat_ap, apercu, reglages, partie_ap),
    apercu_mode = mode, apercu_propre = apercu_propre, apercu_maitre = apercu_maitre,
    auto_graver_partie = auto_graver_partie,
    erreur = erreur, message = message }
  if e then
    d.editable = e
    d.modele = donnees.type(reglages) ~= "libre"
    if fichier then
      d.source_nom = fichier
      d.source = donnees.lire_fichier(racine, nom, reglages, fichier)
      local ext = donnees.extension_fichier(fichier)
      if ext == ".ly" then
        local nom_f = fichier:match("([^/]+)$") or fichier
        d.titre_piece = nom_f
      else
        d.titre_piece = inclusions.titre_cantus(piece or {}, fichier)
      end
      d.fil = donnees.fil_ariane(racine, nom, reglages, partie)
      d.fil[#d.fil + 1] = { titre = d.titre_piece }
      d.titre_niveau = d.titre_piece
    else
      d.source_nom = partie or e.source
      d.source = donnees.lire_editable(racine, nom, reglages, partie)
      if partie then
        d.fil = donnees.fil_ariane(racine, nom, reglages, partie)
        d.titre_niveau = d.fil[#d.fil].titre
      end
    end
    d.fichiers = donnees.fichiers(racine, nom, reglages)
    d.polices = donnees.polices(racine, nom, reglages)
    -- Le panneau de gauche est disponible pour tout document éditable,
    -- avec ou sans \include : le maître y figure, puis les fichiers.
    d.avec_plan = true
    d.empreinte = donnees.empreinte(d.source or "")
    if not fichier then
      local nombre = repartir_module.compter(d.source or "")
      if nombre then
        d.repartir_nombre = nombre
        d.repartir_empreinte = d.empreinte
      end
    end
    if fichier then
      local citations = donnees.citations_fichier(racine, nom, reglages, fichier)
      d.citations_fichier = citations
      local courant = partie or d.editable.source
      local vu = {}
      local n = 0
      for _, c in ipairs(citations) do
        if c.f ~= courant and not vu[c.f] then
          vu[c.f] = true
          n = n + 1
        end
      end
      d.autres_jours = n
    end
    html(pages.libre(d), code)
  else
    d.ordo = donnees.ordo(racine)
    d.periodes = donnees.periodes(racine)
    d.grandeurs = donnees.grandeurs(racine)
    d.profil = donnees.profil(racine, reglages.profil)
    html(contenu_modele.document(d), code)
  end
end

local function jour_demande (p)
  local ordo = donnees.ordo(racine)
  local _, jours = donnees.index(ordo)
  local j = jours[p.jour[1] or ""]
    or donnees.refus("Ce jour n’existe pas : revenez au document.", 404)
  return j.jour
end

-- Scripts embarqués dans /zip, lus une fois ; ETag pour revalider sans les
-- retélécharger à chaque page.
local scripts_contenus = {}

local function lire_script (fichier)
  local cache = scripts_contenus[fichier]
  if not cache then
    local f = io.open("/zip/" .. fichier, "rb")
    if not f then
      donnees.refus("Scriptorium est incomplet (" .. fichier .. " manque) : téléchargez-le "
        .. "de nouveau.", 500)
    end
    local contenu = f:read("a") or ""
    f:close()
    local h = 0
    for i = 1, #contenu do
      h = (h * 131 + contenu:byte(i)) % 2147483647
    end
    cache = { contenu = contenu, etag = ('"%d-%d"'):format(#contenu, h) }
    scripts_contenus[fichier] = cache
  end
  return cache.contenu, cache.etag
end

local function servir_script (fichier)
  local contenu, etag = lire_script(fichier)
  if GetHeader("If-None-Match") == etag then
    SetStatus(304)
    SetHeader("ETag", etag)
    SetHeader("Cache-Control", "no-cache")
    SetHeader("X-Content-Type-Options", "nosniff")
    return
  end
  SetStatus(200)
  SetHeader("Content-Type", "text/javascript; charset=utf-8")
  SetHeader("X-Content-Type-Options", "nosniff")
  SetHeader("Cache-Control", "no-cache")
  SetHeader("ETag", etag)
  Write(contenu)
end

local PAS_DE_PDF = "Il n’y a pas encore de PDF : ouvrez le document et cliquez sur "
  .. "« Enregistrer et graver »."

-- Lit et écrit une plage du fichier par blocs.
local function ecrire_plage (fd, debut, longueur)
  local position, reste = debut, longueur
  while reste > 0 do
    local bloc = unix.read(fd, math.min(reste, 65536), position)
    if not bloc or #bloc == 0 then
      break
    end
    Write(bloc)
    position = position + #bloc
    reste = reste - #bloc
  end
end

-- Sert un PDF, en flux pour un fichier entier et par plage avec Range.
local function servir_pdf (chemin, nom, telecharger)
  local fd = unix.open(chemin, unix.O_RDONLY)
  if not fd then
    donnees.refus(PAS_DE_PDF, 404)
  end
  local taille = unix.fstat(fd):size()
  local entete = GetHeader("Range")
  local debut, fin, partiel
  if entete and entete ~= "" then
    local plage = entete:match("^%s*bytes=(.-)%s*$")
    local premier, dernier
    if plage then
      premier, dernier = plage:match("^(%d*)%-(%d*)$")
    end
    local valide = false
    if plage and premier and dernier and (premier ~= "" or dernier ~= "") then
      if premier == "" then
        local n = tonumber(dernier)
        if n and n > 0 and taille > 0 then
          debut = math.max(0, taille - n)
          fin = taille - 1
          valide = true
        end
      else
        local s = tonumber(premier)
        local e = dernier ~= "" and tonumber(dernier) or (taille - 1)
        if s and e and s < taille and s <= e then
          debut = s
          fin = math.min(e, taille - 1)
          valide = true
        end
      end
    end
    if not valide then
      unix.close(fd)
      SetStatus(416)
      SetHeader("Content-Range", ("bytes */%d"):format(taille))
      SetHeader("Content-Type", "text/plain; charset=utf-8")
      SetHeader("X-Content-Type-Options", "nosniff")
      Write("plage demandée invalide.\n")
      return
    end
    partiel = true
  else
    debut, fin = 0, taille - 1
  end
  if partiel then
    SetStatus(206)
    SetHeader("Content-Range", ("bytes %d-%d/%d"):format(debut, fin, taille))
    SetHeader("Content-Length", tostring(fin - debut + 1))
  else
    SetStatus(200)
    SetHeader("Content-Length", tostring(taille))
  end
  SetHeader("Content-Type", "application/pdf")
  SetHeader("Accept-Ranges", "bytes")
  SetHeader("Cache-Control", "no-store")
  SetHeader("X-Content-Type-Options", "nosniff")
  SetHeader("Content-Disposition",
    (telecharger and "attachment" or "inline") .. "; filename=\"" .. nom .. ".pdf\"")
  if taille > 0 then
    ecrire_plage(fd, debut, fin - debut + 1)
  end
  unix.close(fd)
end

local function creer_par_nom (p)
  local nom = p.nom[1] or ""
  local genre = p.type[1] or "modele"
  if genre == "libre" then
    exiger_libre()
  elseif genre ~= "modele" then
    donnees.refus("Ce genre de document n’existe pas : choisissez un modèle dans la liste.")
  end
  donnees.creer(racine, nom, { profil = p.profil[1], genre = genre })
  return nom
end

local function creer_depuis_modele (p)
  local titre = documents.titre_valide(p.titre[1])
  local modele = modeles.trouver(p.modele[1])
    or donnees.refus("Choisissez un modèle dans la liste.")
  if modele.genre == "libre" then
    exiger_libre()
  end
  local source = modele.source
  if source then
    source = modeles.avec_titre(source, titre)
  end
  return documents.creer(racine, { titre = titre, genre = modele.genre, mode = modele.mode,
    source = source, profil = p.profil[1] })
end

local function graver_document (nom, cible, partie_redir, fichier_redir)
  local ok_lancer, erreur_lancer = pcall(gravure.lancer, racine, nom, serveur, cible)
  if not ok_lancer then
    if type(erreur_lancer) == "table" and erreur_lancer.code == 409 then
      donnees.refus("Texte enregistré. Une gravure est déjà en cours : attendez qu’elle "
        .. "finisse ou arrêtez-la, puis recommencez.", 409)
    end
    error(erreur_lancer, 0)
  end
  succes_ou_redirection(adresse("/suivi", nom, partie_redir or cible, fichier_redir))
end

-- Titre lisible de la ligne du plan retirée ou déplacée : titre déclaré du
-- niveau pour un \include, « Genre : Titre » pour un \cantus.
local function titre_element_plan (base, genre, element)
  if genre == "cantus" then
    return inclusions.titre_cantus(element, element.source or element.id)
  end
  local enfant
  if inclusions.chemin_valide(base, element.chemin) then
    enfant = donnees.lire(base .. "/" .. element.chemin)
  end
  return inclusions.titre_niveau(enfant, element.titre, element.chemin)
end

-- Claviers des \dies déjà présents dans le document atteint depuis le maître.
local function clavis_du_document (base, depart)
  local utilises = {}
  inclusions.parcourir_inspecte(depart, function (rel)
    if not inclusions.chemin_valide(base, rel) then
      return nil
    end
    local contenu = donnees.lire(base .. "/" .. rel)
    if contenu == nil then
      return nil
    end
    for cle in pairs(inclusions.clavis_jours(contenu)) do
      utilises[cle] = true
    end
    return inclusions.lister(contenu)
  end)
  return utilises
end

-- Modules du générateur embarqués (liturgie, gabc_ortho) pour le commentaire
-- exact des lignes \cantus ; le chemin SILE n'est ouvert que le temps du
-- premier chargement.
local function module_liturgie ()
  local ok, module = pcall(require, "liturgie")
  if ok then
    return module
  end
  local ancien = package.path
  package.path = "/zip/?.lua;/zip/?/init.lua;/zip/sile/?.lua;"
    .. "/zip/sile/vendor/gabc/?.lua;" .. ancien
  local trouve, resultat = pcall(require, "liturgie")
  if trouve then
    pcall(require, "gabc_ortho")
  end
  package.path = ancien
  if not trouve then
    return nil
  end
  return resultat
end

-- Commentaire de fin de ligne d'un \cantus, comme le générateur : genre
-- latin et titre de base du GABC dans l'orthographe du profil.
local function commentaire_cantus_web (racine, reglages, gabc, genre_brut)
  local liturgie = module_liturgie()
  local orthography
  if reglages and reglages.profil then
    local ok, profil = pcall(donnees.profil, racine, reglages.profil)
    if ok and profil and profil.gabc then
      orthography = profil.gabc.orthography
    end
  end
  if not liturgie then
    local titre = gabc:match("^name:%s*(.-)%s*;")
    local genre = genre_brut or ""
    if titre and titre ~= "" then
      return "% " .. genre .. " : " .. titre
    end
    if genre ~= "" then
      return "% " .. genre
    end
    return ""
  end
  local genre = liturgie.orthographier(
    liturgie.genre_partie(genre_brut or ""), orthography)
  local titre = liturgie.titre_gabc(gabc)
  if titre then
    titre = liturgie.orthographier(titre, orthography)
    return "% " .. genre .. " : " .. titre
  end
  if genre ~= "" then
    return "% " .. genre
  end
  return ""
end

local function dossier_gabc (base)
  local dossier = base .. "/gabc"
  local etat = unix.stat(dossier, unix.AT_SYMLINK_NOFOLLOW)
  if etat then
    if not unix.S_ISDIR(etat:mode()) then
      donnees.refus("Le dossier gabc/ du document n’est pas un dossier.", 400)
    end
    return dossier
  end
  local ok = unix.makedirs(dossier)
  if not ok then
    etat = unix.stat(dossier, unix.AT_SYMLINK_NOFOLLOW)
    if not (etat and unix.S_ISDIR(etat:mode())) then
      donnees.refus("Création du dossier gabc/ impossible.", 500)
    end
  end
  return dossier
end

local function sans_caractere_genant (texte)
  return not (texte:find("\n", 1, true) or texte:find("\r", 1, true)
    or texte:find("\0", 1, true) or texte:find(";", 1, true))
end

-- Ajoute un chant (choisi dans le cache par « id », ou à saisir par « titre »
-- et « genre_chant ») : écrit son GABC seulement s'il manque (jamais
-- écrasé), l'insère après le bloc indiqué ou à la fin du jour, et ouvre le
-- GABC créé pour une saisie.
local function ajouter_chant_plan (racine, nom, reglages, p, partie, contenu, base)
  local ligne_cible
  local ligne_texte = p.ligne[1]
  if ligne_texte and ligne_texte ~= "" then
    if not ligne_texte:match("^%d+$") then
      donnees.refus("Numéro de ligne invalide.", 400)
    end
    ligne_cible = tonumber(ligne_texte)
  end
  local ligne_apres, erreur = inclusions.point_insertion_cantus(contenu, ligne_cible)
  if not ligne_apres then
    donnees.refus(erreur, 400)
  end
  local id_cache = p.id[1]
  local source_rel, gabc, genre_brut, titre
  local gabc_cree = false
  local ouvrir
  if id_cache and id_cache ~= "" then
    if not id_cache:match("^%d+$") then
      donnees.refus("Identifiant de chant invalide.", 400)
    end
    local chant = donnees.gabc_du_cache(racine, id_cache)
    if not chant then
      donnees.refus("Ce chant n’existe pas dans le cache du modele : "
        .. "choisissez-en un autre.", 404)
    end
    gabc = chant.gabc
    source_rel = "gabc/" .. id_cache .. ".gabc"
    genre_brut = chant.usage
    if not genre_brut or genre_brut == "" then
      local entete = gabc:match("^(.-)\n%%") or gabc
      local office = entete:match("office%-part%s*:%s*([^;\n]*)")
      if office then
        genre_brut = office:match("^%s*(.-)%s*$")
      end
    end
    if not inclusions.chemin_valide(base, source_rel, nil, ".gabc") then
      donnees.refus("Chemin de chant invalide.", 400)
    end
    local chemin = base .. "/" .. source_rel
    if not unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW) then
      dossier_gabc(base)
      if donnees.enregistrer_fichier(racine, nom, gabc, reglages, source_rel,
        { brut = true, sans_ecraser = true }) then
        gabc_cree = true
      elseif not unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW) then
        donnees.refus("Écriture du chant impossible.", 500)
      end
    end
    titre = chant.titre
  else
    local titre_saisi = p.titre[1]
    local genre_saisi = p.genre_chant[1]
    if titre_saisi == nil or titre_saisi:match("^%s*$") then
      donnees.refus("Indiquez le titre du chant.", 400)
    end
    if genre_saisi == nil or genre_saisi:match("^%s*$") then
      donnees.refus("Indiquez le genre du chant.", 400)
    end
    titre = titre_saisi:match("^%s*(.-)%s*$")
    genre_brut = genre_saisi:match("^%s*(.-)%s*$")
    if not sans_caractere_genant(titre) or not sans_caractere_genant(genre_brut) then
      donnees.refus("Le titre et le genre ne peuvent pas contenir ; ni de saut de ligne.", 400)
    end
    gabc = "name:" .. titre .. ";\noffice-part:" .. genre_brut
      .. ";\n%%\n(c4) A(g) (::)\n"
    dossier_gabc(base)
    local choisi
    for i = 1, 1000 do
      local candidat = i == 1 and "chant" or ("chant-" .. i)
      local rel = "gabc/" .. candidat .. ".gabc"
      if inclusions.chemin_valide(base, rel, nil, ".gabc")
        and donnees.enregistrer_fichier(racine, nom, gabc, reglages, rel,
          { sans_ecraser = true }) then
        choisi = rel
        break
      end
    end
    if not choisi then
      donnees.refus("Impossible de créer le chant : aucun nom libre dans gabc/.", 500)
    end
    source_rel = choisi
    gabc_cree = true
    ouvrir = source_rel
  end
  local commentaire = commentaire_cantus_web(racine, reglages, gabc, genre_brut)
  local nouveau_parent, ligne_inseree = inclusions.inserer_cantus(
    contenu, ligne_apres, source_rel, commentaire)
  if not nouveau_parent then
    if gabc_cree then
      pcall(unix.unlink, base .. "/" .. source_rel)
      donnees.maj_empreinte(racine, nom, reglages)
    end
    donnees.refus(ligne_inseree, 400)
  end
  local ok, err = pcall(donnees.enregistrer_editable, racine, nom,
    nouveau_parent, reglages, partie, { forcer = true, brut = true })
  if not ok then
    if gabc_cree then
      pcall(unix.unlink, base .. "/" .. source_rel)
      donnees.maj_empreinte(racine, nom, reglages)
    end
    error(err, 0)
  end
  local titre_affiche = titre
  local liturgie = module_liturgie()
  if liturgie then
    local orthography
    if reglages and reglages.profil then
      local ok_p, profil = pcall(donnees.profil, racine, reglages.profil)
      if ok_p and profil and profil.gabc then
        orthography = profil.gabc.orthography
      end
    end
    local t = liturgie.titre_gabc(gabc)
    if t then
      titre_affiche = liturgie.orthographier(t, orthography)
    end
  end
  if titre_affiche == nil or titre_affiche == "" then
    titre_affiche = source_rel
  end
  local genre_affiche = (genre_brut and genre_brut ~= "")
    and (genre_brut .. " : " .. titre_affiche) or titre_affiche
  local corps = {
    message = "« " .. genre_affiche .. " » ajouté.",
    empreinte = donnees.empreinte(nouveau_parent),
    texte = nouveau_parent,
    ligne = ligne_inseree,
  }
  if ouvrir then
    corps.ouvrir = ouvrir
  end
  return corps
end

-- Ajoute un jour : crée son fichier dans le dossier du jour voisin, puis
-- l'inclut dans le parent. Si l'écriture du parent échoue, le fichier qui
-- vient d'être créé est retiré. Rend le corps de réponse de /plan.
local function ajouter_jour_plan (racine, nom, reglages, p, partie, contenu, base)
  local titre = p.titre[1]
  if titre == nil or titre:match("^%s*$") then
    donnees.refus("Indiquez le titre du jour.", 400)
  end
  titre = titre:match("^%s*(.-)%s*$")
  if titre:find("\\", 1, true) or titre:find("{", 1, true)
    or titre:find("}", 1, true) or titre:find("%", 1, true)
    or titre:find("\n", 1, true) or titre:find("\r", 1, true)
    or titre:find("\0", 1, true) then
    donnees.refus("Le titre ne peut pas contenir \\, {, } ni % : modifiez-le.", 400)
  end
  local ligne_cible
  local ligne_texte = p.ligne[1]
  if ligne_texte and ligne_texte ~= "" then
    if not ligne_texte:match("^%d+$") then
      donnees.refus("Numéro de ligne invalide.", 400)
    end
    ligne_cible = tonumber(ligne_texte)
  end
  local ligne_apres, voisin = inclusions.point_insertion_include(contenu, ligne_cible)
  if not ligne_apres then
    donnees.refus(voisin, 400)
  end
  if not inclusions.chemin_relatif_valide(voisin, ".sil") then
    donnees.refus("Chemin du jour voisin invalide.", 400)
  end
  local dossier = voisin:match("^(.*)/[^/]*$") or ""
  local base_dossier = base .. (dossier ~= "" and ("/" .. dossier) or "")
  local etat_dossier = unix.stat(base_dossier)
  if not etat_dossier or not unix.S_ISDIR(etat_dossier:mode()) then
    donnees.refus("Le dossier du jour voisin est introuvable : " .. dossier, 400)
  end
  local e = donnees.editable(reglages)
  local utilises = clavis_du_document(base, e.source)
  local chemin_nouveau, rel_nouveau
  for i = 1, 1000 do
    local candidat = i == 1 and "jour" or ("jour-" .. i)
    local rel = (dossier ~= "" and (dossier .. "/") or "") .. candidat .. ".sil"
    if not utilises[candidat] and inclusions.chemin_valide(base, rel) then
      local chemin = base .. "/" .. rel
      local contenu_jour = "\\dies[clavis=" .. candidat .. "]{" .. titre .. "}\n"
      if donnees.ecrire_exclusif(chemin, contenu_jour) then
        chemin_nouveau = chemin
        rel_nouveau = rel
        break
      end
    end
  end
  if not chemin_nouveau then
    donnees.refus("Impossible de créer le jour : aucun nom libre dans ce dossier.", 500)
  end
  local nouveau_parent, ligne_inseree = inclusions.inserer_include(
    contenu, ligne_apres, rel_nouveau, titre)
  if not nouveau_parent then
    pcall(unix.unlink, chemin_nouveau)
    donnees.refus(ligne_inseree, 400)
  end
  local ok, erreur = pcall(donnees.enregistrer_editable, racine, nom,
    nouveau_parent, reglages, partie, { forcer = true, brut = true })
  if not ok then
    pcall(unix.unlink, chemin_nouveau)
    error(erreur, 0)
  end
  return {
    message = "Jour « " .. titre .. " » ajouté.",
    empreinte = donnees.empreinte(nouveau_parent),
    texte = nouveau_parent,
    partie = rel_nouveau,
    ligne = ligne_inseree,
  }
end

local routes = {
  GET = {
    ["/"] = function (_, p) accueil(p.corbeille[1]) end,
    -- Pas d'icône : sans cela, chaque navigateur reçoit un refus.
    ["/favicon.ico"] = function () SetStatus(204) end,
    ["/aide"] = function (_, p)
      local corps, code = pages_aide.page(p.page[1])
      html(corps, code)
    end,
    ["/editeur.js"] = function () servir_script("editeur.js") end,
    ["/apercu.js"] = function () servir_script("apercu.js") end,
    ["/confort.js"] = function () servir_script("confort.js") end,
    ["/pdf.worker.js"] = function () servir_script("pdf.worker.js") end,
    ["/doc"] = function (nom, p)
      local reglages = donnees.reglages(racine, nom)
      local partie = valider_partie(nom, reglages, p)
      local fichier = p.fichier[1]
      if fichier == "" then
        fichier = nil
      end
      local message
      local retablie = p.retablie[1]
      if retablie and retablie ~= "" then
        local temps = versions.temps(retablie)
        if not temps then
          donnees.refus("Identifiant de version invalide : le lien est abîmé ou a été modifié.", 400)
        end
        message = "Version du " .. versions.date_complete(temps) .. " rétablie."
      end
      local reparti = p.reparti[1]
      if not message and reparti and reparti:match("^%d+$") then
        message = "Fichier réparti en " .. reparti .. " parties."
      end
      local mode = mode_apercu(p, partie, false)
      page_document(nom, nil, nil, partie, fichier, message, mode)
    end,
    ["/versions"] = function (nom, p)
      local reglages = exiger_editable(nom)
      exiger_libre()
      local partie = valider_partie(nom, reglages, p)
      local fichier = p.fichier[1]
      if fichier == "" then
        fichier = nil
      end
      local piece
      if fichier then
        piece = donnees.valider_fichier(racine, nom, reglages, partie, fichier)
      end
      local e = donnees.editable(reglages)
      local rel = fichier or partie or e.source
      local titre_niveau
      if fichier then
        titre_niveau = inclusions.titre_cantus(piece, fichier)
      elseif partie then
        local fil = donnees.fil_ariane(racine, nom, reglages, partie)
        titre_niveau = fil[#fil] and fil[#fil].titre
      end
      local base = donnees.dossier_editable(racine, nom, reglages)
      local liste = versions.lister(base, rel)
      for _, version in ipairs(liste) do
        version.date = versions.date_fr(version.temps)
      end
      local choisi = p.version[1]
      local selection, lignes, changees, identique
      if choisi and choisi ~= "" then
        local temps = versions.temps(choisi)
        if not temps then
          donnees.refus("Identifiant de version invalide : le lien est abîmé ou a été modifié.", 400)
        end
        local texte = versions.lire(base, rel, choisi)
        if texte == nil then
          donnees.refus("Cette version n’existe plus : choisissez-en une dans la liste.", 404)
        end
        local actuel
        if fichier then
          actuel = donnees.lire_fichier(racine, nom, reglages, fichier)
        else
          actuel = donnees.lire_editable(racine, nom, reglages, partie)
        end
        identique = actuel == texte
        if not identique then
          lignes, changees = versions.diff_lignes(actuel, texte)
        end
        selection = {
          id = choisi,
          texte = texte,
          date_complete = versions.date_complete(temps),
        }
      end
      html(pages.versions({
        nom = nom, titre = documents.titre(reglages, nom), titre_niveau = titre_niveau,
        partie = partie, fichier = fichier, rel = rel,
        versions = liste, selection = selection,
        lignes = lignes, changees = changees, identique = identique,
      }))
    end,
    ["/arbre"] = function (nom, p)
      local reglages = exiger_editable(nom)
      local partie = valider_partie(nom, reglages, p)
      if partie then
        local texte = donnees.lire_editable(racine, nom, reglages, partie)
        local pieces = inclusions.cantus(texte)
        local blocs = inclusions.blocs_cantus(texte)
        for _, piece in ipairs(pieces) do
          piece.lignes = blocs[piece.ligne] or 1
        end
        for _, c in ipairs(inclusions.citations_ly(texte)) do
          local nom_f = c.source:match("([^/]+)$") or c.source
          pieces[#pieces + 1] = { source = c.source, ligne = c.ligne, lignes = 1,
            id = nom_f:gsub("%.[^.]+$", ""), titre = nom_f, genre = "LilyPond", type = "ly" }
        end
        table.sort(pieces, function (a, b) return (a.ligne or 0) < (b.ligne or 0) end)
        if #pieces == 0 then
          pieces[0] = false
        end
        reponse_json(EncodeJson(pieces))
        return
      end
      local arbre = donnees.arbre_document(racine, nom, reglages,
        documents.titre(reglages, nom))
      completer_arbre(arbre, nom, reglages)
      local autres = donnees.fichiers(racine, nom, reglages)
      if #autres == 0 then
        autres[0] = false
      end
      reponse_json(EncodeJson({ arbre = arbre, autres = autres }))
    end,
    ["/chants"] = function (nom, p)
      local reglages = exiger_editable(nom)
      exiger_libre()
      local requete = p.requete[1] or ""
      if #requete > 200 then
        requete = requete:sub(1, 200)
      end
      local chants = donnees.rechercher_chants(racine, requete)
      if chants == nil then
        reponse_json(EncodeJson({ disponibles = false, chants = { [0] = false } }))
        return
      end
      if #chants == 0 then
        chants[0] = false
      end
      reponse_json(EncodeJson({ disponibles = true, chants = chants }))
    end,
    ["/pieces"] = function (nom, p)
      local jour = jour_demande(p)
      local reglages = donnees.reglages(racine, nom)
      html(contenu_modele.pieces({ nom = nom, titre = documents.titre(reglages, nom), jour = jour,
        pieces = donnees.pieces(racine, jour), exclues = reglages.exclues[jour.key] }))
    end,
    ["/suivi"] = function (nom, p)
      local reglages = donnees.reglages(racine, nom)
      local partie = valider_partie(nom, reglages, p)
      local fichier = p.fichier[1]
      local cible = partie
      if fichier and fichier ~= "" and inclusions.est_partition_source(fichier) then
        local ext = fichier:match("(%.[^./]+)$")
        local base = donnees.dossier_editable(racine, nom, reglages)
        if inclusions.chemin_valide(base, fichier, nil, ext) then
          cible = fichier
        end
      end
      local titre = documents.titre(reglages, nom)
      local etat = gravure.etat(racine, nom, cible)
      local e = donnees.editable(reglages)
      html(pages.suivi(nom, titre, etat, pdf_present(nom, etat, reglages, cible),
        chemin_apercu(nom, etat, reglages, cible) ~= nil,
        { partie = partie, source = partie or (e and e.source),
          maitre = e and e.source,
          fichier = (fichier and fichier ~= "") and fichier or nil }))
    end,
    ["/etat"] = function (nom, p)
      local reglages = donnees.reglages(racine, nom)
      local partie = valider_partie(nom, reglages, p)
      local fichier = p.fichier[1]
      local cible = partie
      if fichier and fichier ~= "" and inclusions.est_partition_source(fichier) then
        local ext = fichier:match("(%.[^./]+)$")
        local base = donnees.dossier_editable(racine, nom, reglages)
        if inclusions.chemin_valide(base, fichier, nil, ext) then
          cible = fichier
        end
      end
      local etat = gravure.etat(racine, nom, cible)
      local copie = unix.stat(donnees.apercu_pdf(racine, nom, cible, reglages)) ~= nil
      local courant = pdf_present(nom, etat, reglages, cible)
      local apercu = copie or courant
      local precedent = apercu and etat.etat ~= "fini" and etat.etat ~= "jamais" or false
      local perime = apercu_est_perime(nom, etat, apercu, reglages, cible)
      local corps = EncodeJson({
        etat = etat.etat,
        phase = etat.phase,
        passe = etat.passe,
        page = etat.page,
        message = etat.message,
        ligne = etat.ligne,
        colonne = etat.colonne,
        fichier = etat.fichier,
        journal = pages.journal_etat(etat),
        texte = pages.texte_etat(etat),
        pdf = courant,
        apercu = apercu,
        apercu_precedent = precedent,
        apercu_perime = perime,
      })
      reponse_json(corps)
    end,
    ["/sync"] = function (nom, p)
      local reglages = donnees.reglages(racine, nom)
      local partie = valider_partie(nom, reglages, p)
      local mode = mode_apercu(p, partie, false)
      local partie_ap = partie_apercu(mode, partie)
      local etat = gravure.etat(racine, nom, partie_ap)
      local chemin = chemin_sync(nom, etat, reglages, partie_ap)
      if not chemin then
        SetStatus(200)
        SetHeader("Content-Type", "application/json; charset=utf-8")
        SetHeader("Cache-Control", "no-store")
        SetHeader("X-Content-Type-Options", "nosniff")
        Write("[]")
        return
      end
      local texte = donnees.lire(chemin)
      if not texte or texte == "" then
        texte = "[]"
      end
      SetStatus(200)
      SetHeader("Content-Type", "application/json; charset=utf-8")
      SetHeader("Cache-Control", "no-store")
      SetHeader("X-Content-Type-Options", "nosniff")
      Write(texte)
    end,
    ["/pdf"] = function (nom, p)
      local reglages = donnees.reglages(racine, nom)
      local partie = valider_partie(nom, reglages, p)
      local fichier = p.fichier[1]
      local cible = partie
      if fichier and fichier ~= "" and inclusions.est_partition_source(fichier) then
        local ext = fichier:match("(%.[^./]+)$")
        local base = donnees.dossier_editable(racine, nom, reglages)
        if inclusions.chemin_valide(base, fichier, nil, ext) then
          cible = fichier
        end
      end
      local mode = mode_apercu(p, cible, true)
      local partie_ap = partie_apercu(mode, cible)
      local etat_ap = gravure.etat(racine, nom, partie_ap)
      local chemin
      local demande_apercu = p.apercu[1] and p.apercu[1] ~= ""
      if demande_apercu then
        chemin = chemin_apercu(nom, etat_ap, reglages, partie_ap)
      else
        local etat = gravure.etat(racine, nom, cible)
        if pdf_present(nom, etat, reglages, cible) then
          chemin = donnees.pdf(racine, nom, reglages, cible)
        end
      end
      local partie_servie = cible
      if demande_apercu then partie_servie = partie_ap end
      if not chemin and demande_apercu and cible ~= partie and mode ~= "maitre" then
        local etat_partie = gravure.etat(racine, nom, partie)
        chemin = chemin_apercu(nom, etat_partie, reglages, partie)
        if chemin then partie_servie = partie end
      end
      if not chemin then
        donnees.refus(PAS_DE_PDF, 404)
      end
      local nom_fichier = partie_servie and inclusions.nom_partie(partie_servie) or nom
      servir_pdf(chemin, nom_fichier, p.telecharger[1])
    end,
  },
  POST = {
    ["/documents"] = function (_, p)
      -- Sans titre : l'ancienne demande, par identifiant.
      local nom = p.titre[1] and creer_depuis_modele(p) or creer_par_nom(p)
      rediriger("/doc?nom=" .. nom)
    end,
    ["/renommer"] = function (nom, p)
      documents.renommer(racine, nom, p.titre[1])
      rediriger("/")
    end,
    ["/dupliquer"] = function (nom)
      documents.dupliquer(racine, nom)
      rediriger("/")
    end,
    ["/corbeille"] = function (nom, p)
      local titre = documents.titre(donnees.reglages(racine, nom), nom)
      local cible = gravure.exclusivement(racine, nom, function ()
        return p.confirme[1] and documents.jeter(racine, nom)
      end)
      if not cible then
        html(page_accueil.confirmer_corbeille(nom, titre))
        return
      end
      rediriger("/?corbeille=" .. cible)
    end,
    ["/versions"] = function (nom, p)
      local reglages = exiger_editable(nom)
      exiger_libre()
      local partie = valider_partie(nom, reglages, p)
      local fichier = p.fichier[1]
      if fichier == "" then
        fichier = nil
      end
      if fichier then
        donnees.valider_fichier(racine, nom, reglages, partie, fichier)
      end
      local id = p.version[1]
      local temps = versions.temps(id)
      if not temps then
        donnees.refus("Identifiant de version invalide : le lien est abîmé ou a été modifié.", 400)
      end
      local e = donnees.editable(reglages)
      local rel = fichier or partie or e.source
      local base = donnees.dossier_editable(racine, nom, reglages)
      local texte = versions.lire(base, rel, id)
      if texte == nil then
        donnees.refus("Cette version n’existe plus : choisissez-en une dans la liste.", 404)
      end
      if fichier then
        donnees.enregistrer_fichier(racine, nom, texte, reglages, fichier, { forcer = true })
      else
        donnees.enregistrer_editable(racine, nom, texte, reglages, partie, { forcer = true })
      end
      succes_ou_redirection(adresse("/doc", nom, partie, fichier) .. "&retablie=" .. id)
    end,
    ["/doc"] = function (nom, p)
      local reglages = donnees.reglages(racine, nom)
      local partie = valider_partie(nom, reglages, p)
      local fichier = p.fichier[1]
      if fichier == "" then
        fichier = nil
      end
      if donnees.editable(reglages) then
        if fichier then
          donnees.valider_fichier(racine, nom, reglages, partie, fichier)
          local source = p.source[1]
          if source == nil then
            donnees.refus("Le texte n’a pas été reçu : rechargez la page, puis recommencez.", 400)
          end
          donnees.enregistrer_fichier(racine, nom, source, reglages, fichier)
          reglages.graver_auto = p.graver_auto[1] ~= nil
          donnees.enregistrer(racine, nom, reglages)
          if p.graver[1] then
            if inclusions.est_partition_source(fichier) then
              graver_document(nom, fichier, partie, fichier)
            else
              graver_document(nom, partie)
            end
          else
            succes_ou_redirection(adresse("/doc", nom, partie, fichier))
          end
          return
        end
        local source = p.source[1]
        if source == nil then
          if est_preparation(p) then
            -- Ancien formulaire de préparation renvoyé après la création :
            -- le document existe déjà, ne rien écrire.
            succes_ou_redirection(adresse("/doc", nom, partie))
          else
            donnees.refus("Le texte n’a pas été reçu : rechargez la page, puis recommencez.", 400)
          end
          return
        end
        donnees.enregistrer_editable(racine, nom, source, reglages, partie)
        reglages.graver_auto = p.graver_auto[1] ~= nil
        donnees.enregistrer(racine, nom, reglages)
        if p.graver[1] then
          graver_document(nom, partie)
        else
          succes_ou_redirection(adresse("/doc", nom, partie))
        end
        return
      end
      if p.creer[1] then
        exiger_libre()
        local ok, resultat, code = pcall(function ()
          enregistrer(nom, p)
          local choix = donnees.reglages(racine, nom)
          -- Un choix vide est refusé avant toute écriture du document.
          donnees.selection(donnees.ordo(racine), choix)
          local ok_creation, message = gravure.exclusivement(racine, nom, function ()
            return gravure.creer_document(racine, nom, choix)
          end)
          if not ok_creation then
            return "Création du document impossible : " .. message, 500
          end
          choix.cree = true
          donnees.enregistrer(racine, nom, choix)
          donnees.maj_empreinte(racine, nom, choix)
          return nil
        end)
        if not ok then
          if type(resultat) == "table" then
            page_document(nom, resultat.message, 400)
            return
          end
          error(resultat, 0)
        end
        if resultat then
          page_document(nom, resultat, code or 400)
          return
        end
        rediriger("/doc?nom=" .. nom)
        return
      end
      if p.graver[1] then
        donnees.refus("Ce modele est encore en préparation : cliquez sur « Créer le document ».")
      end
      enregistrer(nom, p)
      if p.pieces[1] then
        -- Le choix des pièces d'un jour, après avoir enregistré.
        local jour = jour_demande({ jour = p.pieces })
        rediriger("/pieces?nom=" .. nom .. "&jour=" .. EscapeParam(jour.key))
      else
        succes_ou_redirection("/doc?nom=" .. nom)
      end
    end,
    ["/fichier"] = function (nom, p)
      local reglages = exiger_editable(nom)
      local partie = valider_partie(nom, reglages, p)
      local fichier, contenu = televersement()
      donnees.ajouter_fichier(racine, nom, fichier, contenu, reglages)
      rediriger(adresse("/doc", nom, partie))
    end,
    ["/fichier/supprimer"] = function (nom, p)
      local reglages = exiger_editable(nom)
      local partie = valider_partie(nom, reglages, p)
      donnees.supprimer_fichier(racine, nom, p.fichier[1] or "", reglages)
      rediriger(adresse("/doc", nom, partie))
    end,
    ["/refaire"] = function (nom)
      exiger_libre()
      local nouveau = documents.refaire(racine, nom)
      rediriger("/doc?nom=" .. nouveau)
    end,
    ["/pieces"] = function (nom, p)
      local jour = jour_demande(p)
      local reglages = donnees.reglages(racine, nom)
      local gardees, rangs = {}, {}
      for _, v in ipairs(p.piece) do
        gardees[v] = true
      end
      local pieces = donnees.pieces(racine, jour)
      for _, piece in ipairs(pieces) do
        if not gardees[tostring(piece.rang)] then
          rangs[#rangs + 1] = piece.rang
        end
      end
      -- Un titre sans pièce fait échouer le contrôle des titres de scriptorium.
      if #pieces > 0 and #rangs == #pieces then
        donnees.refus("Gardez au moins une pièce ; pour retirer tout le jour, décochez-le dans "
          .. "la liste des jours.")
      end
      reglages.exclues[jour.key] = #rangs > 0 and rangs or nil
      donnees.enregistrer(racine, nom, reglages)
      rediriger("/doc?nom=" .. nom)
    end,
    ["/plan"] = function (nom, p)
      local reglages = exiger_editable(nom)
      exiger_libre()
      local partie = valider_partie(nom, reglages, p)
      local operation = p.operation[1] or ""
      if operation ~= "monter" and operation ~= "descendre"
        and operation ~= "retirer" and operation ~= "annuler"
        and operation ~= "ajouter-jour" and operation ~= "ajouter-chant" then
        donnees.refus("Action du plan inconnue : rechargez la page.", 400)
      end
      local empreinte = p.empreinte[1]
      if not empreinte or empreinte == "" then
        donnees.refus("L’empreinte du texte est absente : rechargez la page.", 400)
      end
      local contenu = donnees.lire_editable(racine, nom, reglages, partie)
      if empreinte ~= donnees.empreinte(contenu) then
        donnees.refus("Le texte a changé entre-temps : rechargez la page.", 409)
      end
      local base = donnees.dossier_editable(racine, nom, reglages)
      if operation == "ajouter-jour" then
        local corps = ajouter_jour_plan(racine, nom, reglages, p, partie,
          contenu, base)
        reponse_json(EncodeJson(corps))
        return
      elseif operation == "ajouter-chant" then
        local corps = ajouter_chant_plan(racine, nom, reglages, p, partie,
          contenu, base)
        reponse_json(EncodeJson(corps))
        return
      end
      local nouveau, element, message, avant
      if operation == "annuler" then
        local precedent = p.source[1]
        if precedent == nil then
          donnees.refus("Le texte précédent n’a pas été reçu : rechargez la page.", 400)
        end
        nouveau = precedent
        message = "Texte précédent rétabli."
      else
        local genre = p.genre[1]
        if genre ~= "include" and genre ~= "cantus" then
          donnees.refus("Ce genre de ligne n’est pas reconnu.", 400)
        end
        local ligne_texte = p.ligne[1] or ""
        local ligne
        if ligne_texte:match("^%d+$") then
          ligne = tonumber(ligne_texte)
        end
        if not ligne or ligne < 1 then
          donnees.refus("Numéro de ligne invalide.", 400)
        end
        local titre
        if operation == "retirer" then
          nouveau, element = inclusions.retirer_ligne(contenu, genre, ligne)
          if not nouveau then
            donnees.refus(element, 400)
          end
          avant = contenu
          titre = titre_element_plan(base, genre, element)
          message = "« " .. titre .. " » a été retiré."
        else
          nouveau, element = inclusions.deplacer_ligne(contenu, genre, ligne, operation)
          if not nouveau then
            donnees.refus(element, 400)
          end
          titre = titre_element_plan(base, genre, element)
          message = "« " .. titre .. " » a été "
            .. (operation == "monter" and "monté." or "descendu.")
        end
      end
      donnees.enregistrer_editable(racine, nom, nouveau, reglages, partie,
        { forcer = true, brut = true })
      local corps = {
        message = message,
        empreinte = donnees.empreinte(nouveau),
        texte = nouveau,
      }
      if avant then
        corps.avant = avant
      end
      reponse_json(EncodeJson(corps))
    end,
    ["/repartir"] = function (nom, p)
      local reglages = exiger_editable(nom)
      exiger_libre()
      local partie = valider_partie(nom, reglages, p)
      local empreinte = p.empreinte[1]
      if not empreinte or empreinte == "" then
        donnees.refus("L’empreinte du texte est absente : rechargez la page.", 400)
      end
      local nombre
      gravure.exclusivement(racine, nom, function ()
        local contenu = donnees.lire_editable(racine, nom, reglages, partie)
        if empreinte ~= donnees.empreinte(contenu) then
          donnees.refus("Le texte a changé entre-temps : rechargez la page.", 409)
        end
        nombre = donnees.repartir(racine, nom, reglages, partie)
      end)
      if GetHeader("X-Scriptorium") == "1" then
        reponse_json(EncodeJson({
          message = "Fichier réparti en " .. nombre .. " parties.",
          parties = nombre,
        }))
      else
        rediriger(adresse("/doc", nom, partie) .. "&reparti=" .. nombre)
      end
    end,
    ["/partition"] = function (nom, p)
      local reglages = exiger_editable(nom)
      local partie = valider_partie(nom, reglages, p)
      local type_p = p.type[1] or "gabc"
      local titre = (p.titre[1] or ""):gsub("[\r\n%z]", " "):match("^%s*(.-)%s*$")
      local source = p.source[1]
      if source == nil then
        donnees.refus("Le texte n’a pas été reçu : rechargez la page, puis recommencez.", 400)
      end
      local empreinte = p.empreinte[1]
      if empreinte and empreinte ~= "" then
        local actuel = donnees.lire_editable(racine, nom, reglages, partie)
        if empreinte ~= donnees.empreinte(actuel) then
          donnees.refus("Le texte a changé entre-temps : rechargez la page.", 409)
        end
      end
      local base = donnees.dossier_editable(racine, nom, reglages)

      local function module_charge (texte, module)
        local pat = module:gsub("%.", "%%.")
        for ligne in ((texte or "") .. "\n"):gmatch("([^\n]*)\n") do
          local sans = ligne:gsub("%%.*", "")
          if sans:match("\\use%f[%W]") or sans:match("\\script%f[%W]") then
            if sans:match("module%s*=%s*[\"']*" .. pat)
              or sans:match("src%s*=%s*[\"']*" .. pat) then
              return true
            end
          end
        end
        return false
      end

      local function ajouter_use (texte, module)
        local ligne_use = "\\use[module=" .. module .. "]"
        local ls = {}
        for l in ((texte or "") .. "\n"):gmatch("([^\n]*)\n") do
          ls[#ls + 1] = l
        end
        local dernier
        for i, l in ipairs(ls) do
          local sans = l:gsub("%%.*", "")
          if sans:match("\\use%f[%W]") then
            dernier = i
          end
        end
        local pos
        if dernier then
          pos = dernier + 1
        else
          for i, l in ipairs(ls) do
            local sans = l:gsub("%%.*", "")
            if sans:match("\\begin%f[%W]") and sans:match("{document}") then
              pos = i
              break
            end
          end
        end
        if not pos then pos = 1 end
        table.insert(ls, pos, ligne_use)
        return table.concat(ls, "\n")
      end

      local types = {
        gabc = {
          dossier = "gabc",
          ext = ".gabc",
          modele = function (t)
            local nom_chant = t ~= "" and t or "Chant"
            return "name:" .. nom_chant:gsub("[;\r\n%%]", " ") .. ";\n%%\n(c4) A(g) (::)\n"
          end,
          commande = function (rel)
            if donnees.type(reglages) == "libre" then
              return "\\gabcfile{" .. rel .. "}"
            end
            return "\\cantus{" .. rel .. "}"
          end,
          module = function ()
            if donnees.type(reglages) == "libre" then
              return "packages.gabc"
            end
            return nil
          end,
        },
        ly = {
          dossier = "partitions",
          ext = ".ly",
          modele = function (t)
            local entete = t ~= "" and ('\\header { title = "' .. t:gsub('[\\"]', '') .. '" }\n') or ""
            return '\\version "2.24.0"\n' .. entete .. "\\relative c' {\n  c4 d e f | g2 g |\n}\n"
          end,
          commande = function (rel)
            return "\\lilypondfile{" .. rel .. "}"
          end,
          module = function () return "packages.lilypond" end,
        },
      }
      local cfg = types[type_p]
      if not cfg then
        donnees.refus("Type de partition inconnu.", 400)
      end
      local repli = type_p == "ly" and "partition" or "chant"
      local nom_base = documents.identifiant(titre, repli)
      local dossier = base .. "/" .. cfg.dossier
      local etatd = unix.stat(dossier, unix.AT_SYMLINK_NOFOLLOW)
      if not etatd then
        assert(unix.makedirs(dossier))
      end
      local rel
      for i = 1, 1000 do
        local suffixe = i == 1 and "" or ("-" .. i)
        local candidat = cfg.dossier .. "/" .. nom_base .. suffixe .. cfg.ext
        if inclusions.chemin_valide(base, candidat, nil, cfg.ext)
          and donnees.ecrire_exclusif(base .. "/" .. candidat, cfg.modele(titre)) then
          rel = candidat
          break
        end
      end
      if not rel then
        donnees.refus("Impossible de créer la partition.", 500)
      end

      local ls = {}
      for l in (source .. "\n"):gmatch("([^\n]*)\n") do
        ls[#ls + 1] = l
      end
      if #ls == 0 then ls[1] = "" end
      local ligne = tonumber(p.ligne[1] or "")
      local ligne_apres = #ls
      if ligne and ligne > 0 then
        ligne_apres = math.max(1, math.min(math.floor(ligne), #ls))
        local point = inclusions.point_insertion_cantus(source, ligne_apres)
        if type(point) == "number" then
          ligne_apres = point
        end
      end
      local insertion = ligne_apres + 1
      local debut_doc, fin_doc
      for i, l in ipairs(ls) do
        local sans = l:gsub("%%.*", "")
        if not debut_doc and sans:match("\\begin%f[%W]") and sans:match("{document}") then
          debut_doc = i
        end
        if not fin_doc and sans:match("\\end%s*{document}") then
          fin_doc = i
        end
      end
      if debut_doc and insertion <= debut_doc then insertion = debut_doc + 1 end
      if fin_doc and insertion > fin_doc then insertion = fin_doc end
      if insertion < 1 then insertion = 1 end
      if insertion > #ls + 1 then insertion = #ls + 1 end
      table.insert(ls, insertion, cfg.commande(rel))
      local nouveau = table.concat(ls, "\n")

      local module_requis = cfg.module and cfg.module() or nil
      local e = donnees.editable(reglages)
      local maitre = e.source
      local rel_edite = partie or maitre
      local ancien_maitre
      if module_requis then
        local texte_maitre = (rel_edite == maitre) and nouveau or donnees.lire_editable(racine, nom, reglages, nil)
        if not module_charge(texte_maitre, module_requis) then
          local avec_use = ajouter_use(texte_maitre, module_requis)
          if rel_edite == maitre then
            nouveau = avec_use
          else
            ancien_maitre = texte_maitre
            local ok_m, err_m = pcall(donnees.enregistrer_editable, racine, nom, avec_use, reglages, nil, { forcer = true })
            if not ok_m then
              pcall(unix.unlink, base .. "/" .. rel)
              error(err_m, 0)
            end
          end
        end
      end

      local ok_e, err_e = pcall(donnees.enregistrer_editable, racine, nom, nouveau, reglages, partie)
      if not ok_e then
        pcall(unix.unlink, base .. "/" .. rel)
        if ancien_maitre then
          pcall(donnees.enregistrer_editable, racine, nom, ancien_maitre, reglages, nil, { forcer = true })
        end
        error(err_e, 0)
      end
      local url = adresse("/doc", nom, partie, rel)
      reponse_json(EncodeJson({ url = url, fichier = rel }))
    end,
    ["/graver"] = function (nom, p)
      local reglages = donnees.reglages(racine, nom)
      local partie = valider_partie(nom, reglages, p)
      local fichier = p.fichier[1]
      if fichier and fichier ~= "" and inclusions.est_partition_source(fichier) then
        donnees.valider_fichier(racine, nom, reglages, partie, fichier)
        graver_document(nom, fichier, partie, fichier)
      else
        graver_document(nom, partie)
      end
    end,
    ["/arreter"] = function (nom, p)
      local reglages = donnees.reglages(racine, nom)
      local partie = valider_partie(nom, reglages, p)
      local fichier = p.fichier[1]
      local cible = partie
      if fichier and fichier ~= "" and inclusions.est_partition_source(fichier) then
        local ext = fichier:match("(%.[^./]+)$")
        local base = donnees.dossier_editable(racine, nom, reglages)
        if inclusions.chemin_valide(base, fichier, nil, ext) then
          cible = fichier
        end
      end
      gravure.arreter(racine, nom, cible)
      succes_ou_redirection(adresse("/suivi", nom, partie, (fichier and fichier ~= "" and fichier or nil)))
    end,
    ["/quitter"] = function (_, p)
      if not sur_boucle_locale() then
        donnees.refus("Scriptorium ne s’arrête que depuis l’ordinateur où il tourne "
          .. "(boucle locale).", 403)
      end
      local en_cours, titres = {}, {}
      for _, nom in ipairs(donnees.documents(racine)) do
        if gravure.en_cours(racine, nom) then
          en_cours[#en_cours + 1] = nom
          titres[#titres + 1] = documents.titre(donnees.reglages(racine, nom), nom)
        end
      end
      if #en_cours > 0 and not p.confirme[1] then
        html(pages.confirmer_quitter(titres))
        return
      end
      for _, nom in ipairs(en_cours) do
        gravure.arreter(racine, nom)
      end
      html(pages.arrete())
      unix.kill(serveur, unix.SIGINT)
    end,
  },
}

local SANS_DOCUMENT = {}
for chemin in ("/ /documents /favicon.ico /quitter /editeur.js /apercu.js /confort.js "
  .. "/pdf.worker.js"):gmatch("%S+") do
  SANS_DOCUMENT[chemin] = true
end

-- Sert une image du guide contre la liste blanche de aide.lua : aucun chemin
-- libre n'est accepté.
local function servir_image_aide (nom)
  local type_image = pages_aide.image(nom)
  if not type_image then
    donnees.refus("Cette page n’existe pas : revenez à l’accueil.", 404)
  end
  local f = io.open("/zip/aide/" .. nom, "rb")
  if not f then
    donnees.refus("Cette image manque dans Scriptorium : téléchargez-le de nouveau.", 404)
  end
  local contenu = f:read("a") or ""
  f:close()
  SetStatus(200)
  SetHeader("Content-Type", type_image.type)
  SetHeader("Cache-Control", "no-store")
  SetHeader("X-Content-Type-Options", "nosniff")
  Write(contenu)
end

local function traiter ()
  local methode, chemin = GetMethod(), GetPath()
  if methode == "HEAD" then
    methode = "GET"
  end
  local hote = GetHeader("Host")
  if not hote_admis(hote) then
    donnees.refus("en-tête Host étranger à ce serveur.", 403)
  end
  if methode == "POST" and GetHeader("Origin") ~= "http://" .. hote then
    donnees.refus("requête d'une autre origine refusée.", 403)
  end
  if methode ~= "GET" and methode ~= "POST" then
    donnees.refus("méthode refusée.", 405)
  end
  if methode == "GET" then
    local nom_image = chemin:match("^/aide/(.+)$")
    if nom_image then
      servir_image_aide(nom_image)
      return
    end
  end
  local route = routes[methode][chemin]
  if not route then
    donnees.refus("Cette page n’existe pas : revenez à l’accueil.", 404)
  end
  local p = parametres()
  local nom = p.nom[1]
  local est_aide = chemin == "/aide" or chemin:match("^/aide/") ~= nil
  -- Le nom est vérifié avant tout usage dans un chemin ou une redirection.
  if not SANS_DOCUMENT[chemin] and not est_aide then
    local dossier = donnees.dossier(racine, nom)
    if unix.stat(dossier .. "/reglages.json")
      and donnees.editable(donnees.reglages(racine, nom)) then
      exiger_libre()
    end
  end
  route(nom, p)
end

function M.requete ()
  -- Chaque réponse ferme sa connexion : aucun ouvrier keep-alive ne retient
  -- l'arrêt, et les pages sont autonomes (style et script en ligne).
  SetHeader("Connection", "close")
  local ok, erreur = pcall(traiter)
  if ok then
    return
  end
  if type(erreur) ~= "table" then
    Log(kLogError, tostring(erreur))
    erreur = { message = "Une erreur inattendue s’est produite : rechargez la page ; si elle "
      .. "se répète, fermez Scriptorium et relancez-le.", code = 500 }
  end
  html(pages.page("Action impossible", { pages.erreur(erreur.message) }), erreur.code)
end

return M
