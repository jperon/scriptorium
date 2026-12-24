-- « scriptorium.com web » et « scriptorium.com » sans argument : serveur redbean de
-- l'interface.
--
-- N'écoute que 127.0.0.1 sans --adresse. Tout ce qui écrit ou lance est un
-- POST ; les en-têtes Host (toujours) et Origin (POST) doivent désigner ce
-- serveur, pour qu'aucune autre page du navigateur ne puisse s'en servir.

local donnees = require("scriptorium.web.donnees")
local gravure = require("scriptorium.web.gravure")
local pages = require("scriptorium.web.pages")

local M = {}

local aide = [[
Interface web de scriptorium.com.

  scriptorium.com web [--donnees DOSSIER] [--port N] [--adresse ADRESSE] [--sans-navigateur]
  scriptorium.com

Sans argument, scriptorium.com lance l'interface et ouvre le navigateur.
--donnees (défaut : dossier « donnees » du dossier courant s'il existe, sinon
à côté de l'exécutable, créé au besoin)
contient cache/, ordo/, profils/, ressources/, polices/ ; les documents
composés vont dans documents/. Sans --port, le premier port libre de 8080 à
8099 est pris. --adresse : 127.0.0.1 par défaut ; toute autre adresse ouvre
l'interface, sans mot de passe, à qui peut la joindre. --sans-navigateur :
ne pas ouvrir le navigateur.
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
    "default-src 'none'; style-src 'unsafe-inline'; script-src 'self' 'unsafe-inline'; connect-src 'self'; form-action 'self'; base-uri 'none'")
  Write(corps)
end

local function rediriger (chemin)
  SetStatus(303)
  SetHeader("Location", chemin)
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
    donnees.refus("aucun fichier joint reçu.")
  end
  return nom_fichier, contenu
end

local function accueil (erreur, code)
  local documents = {}
  for _, nom in ipairs(donnees.documents(racine)) do
    local reglages = donnees.reglages(racine, nom)
    documents[#documents + 1] = { nom = nom, type = donnees.type(reglages),
      profil = reglages.profil, etat = gravure.etat(racine, nom).etat }
  end
  html(pages.accueil(documents, donnees.profils(racine), erreur, racine), code)
end

local MESSAGE_LIBRE = "document libre refusé : le serveur n'écoute pas uniquement sur la boucle locale."

local function exiger_libre ()
  if not sur_boucle_locale() then
    donnees.refus(MESSAGE_LIBRE, 403)
  end
end

local function exiger_document_libre (nom)
  if donnees.type(donnees.reglages(racine, nom)) ~= "libre" then
    donnees.refus("pas un document libre.")
  end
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
    donnees.refus("choix inconnu : " .. inconnue)
  end
  return r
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
    donnees.refus("mode de choix inconnu.")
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

local function pdf_present (nom, etat)
  -- Après un échec ou un arrêt, le PDF d'une passe n'est pas le document.
  return etat.etat == "fini" and unix.stat(donnees.pdf(racine, nom)) ~= nil
end

local function page_document (nom, erreur, code)
  local reglages = donnees.reglages(racine, nom)
  if donnees.type(reglages) == "libre" then
    local etat = gravure.etat(racine, nom)
    html(pages.libre(nom, donnees.lire_libre(racine, nom), donnees.fichiers(racine, nom),
      etat, pdf_present(nom, etat), erreur), code)
  else
    html(pages.document(nom, donnees.ordo(racine), donnees.periodes(racine), reglages, erreur,
      { pages.reglages(donnees.profils(racine), donnees.profil(racine, reglages.profil), reglages) }), code)
  end
end

local function jour_demande (p)
  local ordo = donnees.ordo(racine)
  local _, jours = donnees.index(ordo)
  local j = jours[p.jour[1] or ""] or donnees.refus("jour inconnu.", 404)
  return j.jour
end

-- Éditeur CodeMirror embarqué dans /zip, lu une fois ; ETag pour revalider
-- sans le retélécharger à chaque page.
local editeur_contenu, editeur_etag

local function lire_editeur ()
  if editeur_contenu == nil then
    local f = io.open("/zip/editeur.js", "rb")
    if not f then
      donnees.refus("éditeur absent de l'exécutable.", 500)
    end
    local contenu = f:read("a") or ""
    f:close()
    local h = 0
    for i = 1, #contenu do
      h = (h * 131 + contenu:byte(i)) % 2147483647
    end
    editeur_contenu = contenu
    editeur_etag = ('"%d-%d"'):format(#contenu, h)
  end
  return editeur_contenu, editeur_etag
end

local routes = {
  GET = {
    ["/"] = function () accueil() end,
    -- Pas d'icône : sans cela, chaque navigateur reçoit un refus.
    ["/favicon.ico"] = function () SetStatus(204) end,
    ["/editeur.js"] = function ()
      local contenu, etag = lire_editeur()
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
    end,
    ["/doc"] = function (nom) page_document(nom) end,
    ["/pieces"] = function (nom, p)
      local jour = jour_demande(p)
      html(pages.pieces(nom, jour, donnees.pieces(racine, jour), donnees.reglages(racine, nom).exclues[jour.key]))
    end,
    ["/suivi"] = function (nom)
      donnees.reglages(racine, nom)
      local etat = gravure.etat(racine, nom)
      html(pages.suivi(nom, etat, pdf_present(nom, etat)))
    end,
    ["/pdf"] = function (nom, p)
      donnees.reglages(racine, nom)
      local contenu = pdf_present(nom, gravure.etat(racine, nom))
        and donnees.lire(donnees.pdf(racine, nom))
      if not contenu then
        donnees.refus("pas de PDF pour ce document.", 404)
      end
      SetStatus(200)
      SetHeader("Content-Type", "application/pdf")
      SetHeader("Cache-Control", "no-store")
      SetHeader("Content-Disposition",
        (p.telecharger[1] and "attachment" or "inline") .. "; filename=\"" .. nom .. ".pdf\"")
      Write(contenu)
    end,
  },
  POST = {
    ["/documents"] = function (_, p)
      local nom = p.nom[1] or ""
      local genre = p.type[1] or "modele"
      if genre == "libre" then
        exiger_libre()
      elseif genre ~= "modele" then
        donnees.refus("type de document inconnu.")
      end
      donnees.creer(racine, nom, p.profil[1], genre)
      rediriger("/doc?nom=" .. nom)
    end,
    ["/doc"] = function (nom, p)
      local reglages = donnees.reglages(racine, nom)
      if donnees.type(reglages) == "libre" then
        donnees.enregistrer_libre(racine, nom, p.source[1] or "")
      else
        enregistrer(nom, p)
      end
      if p.graver[1] then
        gravure.lancer(racine, nom, serveur)
        rediriger("/suivi?nom=" .. nom)
      else
        rediriger("/doc?nom=" .. nom)
      end
    end,
    ["/fichier"] = function (nom)
      exiger_document_libre(nom)
      local fichier, contenu = televersement()
      donnees.ajouter_fichier(racine, nom, fichier, contenu)
      rediriger("/doc?nom=" .. nom)
    end,
    ["/fichier/supprimer"] = function (nom, p)
      exiger_document_libre(nom)
      donnees.supprimer_fichier(racine, nom, p.fichier[1] or "")
      rediriger("/doc?nom=" .. nom)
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
        donnees.refus("gardez au moins une pièce ; pour retirer tout le jour, choisissez les jours.")
      end
      reglages.exclues[jour.key] = #rangs > 0 and rangs or nil
      donnees.enregistrer(racine, nom, reglages)
      rediriger("/doc?nom=" .. nom)
    end,
    ["/graver"] = function (nom)
      gravure.lancer(racine, nom, serveur)
      rediriger("/suivi?nom=" .. nom)
    end,
    ["/arreter"] = function (nom)
      donnees.reglages(racine, nom)
      gravure.arreter(racine, nom)
      rediriger("/suivi?nom=" .. nom)
    end,
    ["/quitter"] = function (_, p)
      if not sur_boucle_locale() then
        donnees.refus("arrêt refusé : le serveur n'écoute pas uniquement sur la boucle locale.", 403)
      end
      local en_cours = {}
      for _, nom in ipairs(donnees.documents(racine)) do
        if gravure.etat(racine, nom).etat == "en-cours" then
          en_cours[#en_cours + 1] = nom
        end
      end
      if #en_cours > 0 and not p.confirme[1] then
        html(pages.confirmer_quitter(en_cours))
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
  local route = routes[methode][chemin]
  if not route then
    donnees.refus("page inconnue.", 404)
  end
  local p = parametres()
  local nom = p.nom[1]
  -- Le nom est vérifié avant tout usage dans un chemin ou une redirection.
  if chemin ~= "/" and chemin ~= "/documents" and chemin ~= "/favicon.ico"
    and chemin ~= "/quitter" and chemin ~= "/editeur.js" then
    local dossier = donnees.dossier(racine, nom)
    if unix.stat(dossier .. "/reglages.json")
      and donnees.type(donnees.reglages(racine, nom)) == "libre" then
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
    erreur = { message = "erreur interne (voir le journal du serveur).", code = 500 }
  end
  html(pages.page("Refus", { pages.erreur(erreur.message) }), erreur.code)
end

return M
