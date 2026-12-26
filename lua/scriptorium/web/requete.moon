-- Réponses et lecture de la requête HTTP (redbean).
donnees = require("scriptorium.web.donnees")
pages = require("scriptorium.web.pages")

PAS_DE_PDF = "Il n’y a pas encore de PDF : ouvrez le document et cliquez sur " .. "« Enregistrer et graver »."
pages_aide = require("scriptorium.web.aide")
inclusions = require("scriptorium.inclusions")

M = {}

scripts_contenus = {}

html = (corps, code) ->
  SetStatus(code or 200)
  SetHeader("Content-Type", "text/html; charset=utf-8")
  SetHeader("Cache-Control", "no-store")
  SetHeader("X-Content-Type-Options", "nosniff")
  SetHeader("Content-Security-Policy",
    "default-src 'none'; style-src 'unsafe-inline'; script-src 'self' 'unsafe-inline'; " .. "worker-src 'self'; connect-src 'self'; img-src 'self' data: blob:; " .. "font-src 'self' data: blob:; form-action 'self'; base-uri 'none'")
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


reponse_json = (corps) ->
  SetStatus(200)
  SetHeader("Content-Type", "application/json; charset=utf-8")
  SetHeader("Cache-Control", "no-store")
  SetHeader("X-Content-Type-Options", "nosniff")
  Write(corps)


lire_script = (fichier) ->
  cache = scripts_contenus[fichier]
  if not cache
    f = io.open("/zip/" .. fichier, "rb")
    if not f
      donnees.refus("Scriptorium est incomplet (" .. fichier .. " manque) : téléchargez-le " .. "de nouveau.", 500)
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


M.html = html
M.rediriger = rediriger
M.succes_ou_redirection = succes_ou_redirection
M.parametres = parametres
M.televersement = televersement
M.reponse_json = reponse_json
M.lire_script = lire_script
M.servir_script = servir_script
M.ecrire_plage = ecrire_plage
M.servir_pdf = servir_pdf
M.servir_image_aide = servir_image_aide
M.PAS_DE_PDF = PAS_DE_PDF

return M
