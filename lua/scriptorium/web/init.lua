-- « scriptorium.com web » : serveur redbean de l'interface.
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

  scriptorium.com web [--donnees DOSSIER] [--port N] [--adresse ADRESSE]

--donnees (défaut : dossier « donnees » à côté de l'exécutable) contient cache/,
ordo/, profils/, ressources/, polices/ ; les documents composés vont dans
documents/. --port : 8080 par défaut. --adresse : 127.0.0.1 par défaut ; toute
autre adresse ouvre l'interface, sans mot de passe, à qui peut la joindre.
]]

local racine, port, adresse, serveur

local function echec (message)
  io.stderr:write("web : ", message, "\n")
  unix.exit(2)
end

local function lire_arguments (args)
  local reglages = { ["--port"] = "8080", ["--adresse"] = "127.0.0.1" }
  local i = 1
  while args[i] do
    local a = args[i]
    if a == "-h" or a == "--help" then
      io.write(aide)
      io.stdout:flush()
      unix.exit(0)
    end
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
  return reglages
end

function M.demarrer (args)
  local r = lire_arguments(args)
  port = math.tointeger(tonumber(r["--port"]))
  if not port or port < 1 or port > 65535 then
    echec("--port attend un nombre de 1 à 65535")
  end
  adresse = r["--adresse"]
  if not ParseIp or ParseIp(adresse) == -1 then
    echec("--adresse attend une adresse IPv4")
  end
  local dossier = r["--donnees"] or (SCRIPTORIUM_EXE:match("^(.*)/") or ".") .. "/donnees"
  racine = unix.realpath(dossier) or echec("dossier de données absent : " .. dossier)
  for _, chemin in ipairs({ "cache/gregobase.sqlite", "ordo/ordo.lua", "ordo/periodes.lua",
    "ordo/tons-psaume.lua", "profils", "ressources", "polices" }) do
    if not unix.stat(racine .. "/" .. chemin) then
      echec("données absentes de " .. racine .. " : " .. chemin .. " (voir --donnees)")
    end
  end
  serveur = unix.getpid()
  ProgramAddr(adresse)
  ProgramPort(port)
  ProgramMaxPayloadSize(1024 * 1024)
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
    "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; form-action 'self'; base-uri 'none'")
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

local function accueil (erreur, code)
  local documents = {}
  for _, nom in ipairs(donnees.documents(racine)) do
    documents[#documents + 1] = { nom = nom, profil = donnees.reglages(racine, nom).profil,
      etat = gravure.etat(racine, nom).etat }
  end
  html(pages.accueil(documents, donnees.profils(racine), erreur), code)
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

local function page_document (nom, erreur, code)
  local reglages = donnees.reglages(racine, nom)
  html(pages.document(nom, donnees.ordo(racine), donnees.periodes(racine), reglages, erreur,
    { pages.reglages(donnees.profils(racine), donnees.profil(racine, reglages.profil), reglages) }), code)
end

local function jour_demande (p)
  local ordo = donnees.ordo(racine)
  local _, jours = donnees.index(ordo)
  local j = jours[p.jour[1] or ""] or donnees.refus("jour inconnu.", 404)
  return j.jour
end

local function pdf_present (nom, etat)
  -- Après un échec ou un arrêt, le PDF d'une passe n'est pas le document.
  return etat.etat == "fini" and unix.stat(donnees.dossier(racine, nom) .. "/livre/livre.pdf") ~= nil
end

local routes = {
  GET = {
    ["/"] = function () accueil() end,
    -- Pas d'icône : sans cela, chaque navigateur reçoit un refus.
    ["/favicon.ico"] = function () SetStatus(204) end,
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
        and donnees.lire(donnees.dossier(racine, nom) .. "/livre/livre.pdf")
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
      donnees.creer(racine, nom, p.profil[1])
      rediriger("/doc?nom=" .. nom)
    end,
    ["/doc"] = function (nom, p)
      enregistrer(nom, p)
      if p.graver[1] then
        gravure.lancer(racine, nom, serveur)
        rediriger("/suivi?nom=" .. nom)
      else
        rediriger("/doc?nom=" .. nom)
      end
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
  if chemin ~= "/" and chemin ~= "/documents" and chemin ~= "/favicon.ico" then
    donnees.dossier(racine, nom)
  end
  route(nom, p)
end

function M.requete ()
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
