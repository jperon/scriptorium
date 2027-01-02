-- Création d’un dépôt partagé sur une forge (GitHub, GitLab, Forgejo/Gitea).
-- Aucun accès réseau direct ici : la requête part d’un processus fils,
-- comme pour le téléchargeur GregoBase, pour ne jamais envoyer le jeton
-- dans une redirection.

depot_git = require "scriptorium.depot_git"
jetons = require "scriptorium.web.jetons"
documents = require "scriptorium.web.documents"
processus = require "scriptorium.processus"

M = {}

M.types = {
  github: { site: "https://github.com", libelle: "GitHub" }
  gitlab: { site: "https://gitlab.com", libelle: "GitLab" }
  gitea: { site: "https://codeberg.org", libelle: "Forgejo ou Gitea (Codeberg…)" }
}

M.nom_propose = (titre) ->
  documents.identifiant(titre or "", "document")

-- Validation d’un site : https://hôte[:port], sans chemin, identifiants ni
-- requête ; http seulement en boucle locale.
valider_site = (site) ->
  erreur = (message) -> { cause: "adresse", message: message }
  if type(site) != "string" or site == ""
    return nil, erreur("L’adresse du site est vide.")
  if site\find("%s") or site\find("%c")
    return nil, erreur("L’adresse du site ne doit contenir ni espace ni caractère invisible.")
  if site\find("?") or site\find("#")
    return nil, erreur("L’adresse du site ne doit pas contenir de point d’interrogation ni de dièse.")
  schema, reste = site\match("^(https?)://(.*)$")
  unless schema and reste and reste != ""
    return nil, erreur("L’adresse du site doit commencer par http:// ou https://.")
  if reste\find("/")
    return nil, erreur("L’adresse du site ne doit pas contenir de chemin.")
  if reste\find("@", 1, true)
    return nil, erreur("L’adresse du site ne doit pas contenir d’identifiants.")
  hote = nil
  port = nil
  if reste\sub(1, 1) == "["
    h, apres = reste\match("^(%b[])(.*)$")
    unless h
      return nil, erreur("L’adresse du site n’est pas valable.")
    apres = apres or ""
    hote = h
    if apres != ""
      unless apres\sub(1, 1) == ":"
        return nil, erreur("L’adresse du site n’est pas valable.")
      port = apres\sub(2)
  else
    pos = reste\find(":", 1, true)
    if pos
      hote = reste\sub(1, pos - 1)
      port = reste\sub(pos + 1)
    else
      hote = reste
  if not hote or hote == ""
    return nil, erreur("L’adresse du site doit indiquer un hôte.")
  if hote\sub(1, 1) == "["
    unless hote\match("^%[[%x:]+%]$")
      return nil, erreur("L’adresse du site n’est pas valable.")
  else
    unless hote\match("^[%w][%w%.%-]*$")
      return nil, erreur("L’adresse du site n’est pas valable.")
  if port and port != ""
    unless port\match("^%d+$")
      return nil, erreur("Le numéro de port de l’adresse du site n’est pas valable.")
    numero = tonumber(port)
    unless numero and numero >= 1 and numero <= 65535
      return nil, erreur("Le numéro de port de l’adresse du site n’est pas valable.")
  else
    port = nil
  hote_baisse = hote\lower()
  if schema == "http" and hote_baisse != "127.0.0.1" and hote_baisse != "localhost"
    return nil, erreur("Une adresse http n’est admise qu’en local (127.0.0.1 ou localhost) : utilisez https ailleurs.")
  if port
    return schema .. "://" .. hote_baisse .. ":" .. port
  schema .. "://" .. hote_baisse

valider_nom = (nom) ->
  erreur = (message) -> { cause: "nom", message: message }
  if type(nom) != "string" or nom == ""
    return nil, erreur("Le nom du dépôt est vide.")
  if #nom > 100
    return nil, erreur("Le nom du dépôt est trop long (100 caractères au plus).")
  unless nom\match("^[%w][%w%._%-]*$")
    return nil, erreur("Le nom du dépôt n’est pas valable : lettres, chiffres, points, tirets et traits bas seulement.")
  if nom\sub(-4) == ".git"
    return nil, erreur("Le nom du dépôt ne doit pas se terminer par « .git ».")
  nom

appeler = (requete_json) ->
  exe = SCRIPTORIUM_EXE
  env = {}
  if unix and unix.environ
    ok_env, lignes = pcall(unix.environ)
    if ok_env and type(lignes) == "table"
      for _, ligne in ipairs lignes
        if type(ligne) == "string" and not ligne\match("^SCRIPTORIUM_FORGE_REQUETE=")
          env[#env + 1] = ligne
  env[#env + 1] = "SCRIPTORIUM_FORGE_REQUETE=" .. requete_json
  morceaux = {}
  ok = processus.executer(exe, { exe, "-i", "--", "/zip/.lua/scriptorium-web-forge.lua" }, env, false, (morceau) -> morceaux[#morceaux + 1] = morceau)
  texte = table.concat(morceaux)
  etat, corps = texte\match("^(%d+)\n(.*)$")
  etat = tonumber(etat)
  if etat and etat != 0
    return etat, corps or ""
  nil, (corps or texte or "")

M.creer = (opts) ->
  opts = opts or {}
  type_forge = opts.type
  def = M.types[type_forge]
  if type(def) != "table"
    return nil, { cause: "adresse", message: "Type de site inconnu." }
  site = opts.site
  if site == nil or (type(site) == "string" and site\match("^%s*$"))
    site = def.site
  if type(site) == "string"
    site = site\match("^%s*(.-)%s*$")
  site_norm, err_site = valider_site(site)
  unless site_norm
    return nil, err_site
  nom, err_nom = valider_nom(opts.nom)
  unless nom
    return nil, err_nom
  jeton = opts.jeton
  if type(jeton) != "string" or jeton == ""
    return nil, { cause: "refuse", message: "Le jeton est nécessaire pour créer le dépôt." }
  if jeton\find("%c")
    return nil, { cause: "refuse", message: "Le jeton contient un caractère invalide." }
  prive = true
  if opts.prive == false
    prive = false
  if opts.prive == true
    prive = true

  host = site_norm\match("^https?://([^/:]+)") or ""
  port = site_norm\match("^https?://[^/]+:(%d+)")

  -- Construction de la requête selon la forge.
  url = nil
  headers = {}
  body_table = nil
  if type_forge == "github"
    if host\lower() == "github.com" and not port
      url = "https://api.github.com/user/repos"
    else
      url = site_norm .. "/api/v3/user/repos"
    headers["Authorization"] = "Bearer " .. jeton
    headers["Accept"] = "application/vnd.github+json"
    headers["X-GitHub-Api-Version"] = "2022-11-28"
    headers["User-Agent"] = "scriptorium"
    body_table = { name: nom, private: prive, auto_init: false }
  elseif type_forge == "gitea"
    url = site_norm .. "/api/v1/user/repos"
    headers["Authorization"] = "token " .. jeton
    body_table = { name: nom, private: prive, auto_init: false }
  elseif type_forge == "gitlab"
    url = site_norm .. "/api/v4/projects"
    headers["PRIVATE-TOKEN"] = jeton
    visibilite = prive and "private" or "public"
    body_table = { name: nom, path: nom, visibility: visibilite, initialize_with_readme: false }
  else
    return nil, { cause: "adresse", message: "Type de site inconnu." }

  body_json = EncodeJson(body_table)
  requete = { adresse: url, methode: "POST", entetes: headers, corps: body_json }
  status, corps_reponse = appeler(EncodeJson(requete))

  if not status
    return nil, { cause: "reseau", message: "Le site est injoignable : vérifiez votre connexion ou l’adresse. Vérifiez sur le site si le dépôt n’a pas été créé quand même." }

  -- Redirection : jamais suivie.
  if status >= 300 and status < 400
    return nil, { cause: "reseau", message: "Le site a répondu par une redirection, qui n’est pas suivie." }

  if status == 201
    ok, data = pcall(DecodeJson, corps_reponse or "")
    if not ok or type(data) != "table"
      return nil, { cause: "refuse", message: "Réponse illisible du site." }
    clone_url = nil
    page_url = nil
    if type_forge == "gitlab"
      clone_url = data.http_url_to_repo
      page_url = data.web_url
    else
      clone_url = data.clone_url
      page_url = data.html_url
    clone_norm, err_clone = depot_git.adresse_valide(clone_url)
    unless clone_norm
      return nil, { cause: "adresse", message: "Le site a renvoyé une adresse de dépôt invalide." }
    if jetons.origine(clone_norm) != jetons.origine(site_norm)
      return nil, { cause: "adresse", message: "Le site a renvoyé une adresse d’un autre site." }
    page = nil
    if type(page_url) == "string" and page_url != "" and page_url\match("^https?://")
      if jetons.origine(page_url) == jetons.origine(site_norm)
        page = page_url
    return { adresse: clone_norm, page: page }

  -- Erreurs classées.
  if status == 401
    return nil, { cause: "acces", message: "Le jeton a été refusé par le site." }
  if status == 403
    msg = nil
    if type_forge == "github"
      msg = "Le jeton n’a pas les droits nécessaires. Jeton classique : droit « repo ». Jeton à granularité fine : « Administration » et « Contents » en écriture."
    elseif type_forge == "gitlab"
      msg = "Le jeton n’a pas les droits nécessaires. Droits « api » (création) et « write_repository »."
    else
      msg = "Le jeton n’a pas les droits nécessaires pour créer un dépôt."
    return nil, { cause: "droits", message: msg }
  if type_forge == "github" and status == 422
    return nil, { cause: "nom", message: "Ce nom de dépôt est déjà pris ou invalide." }
  if type_forge == "gitea"
    if status == 409
      return nil, { cause: "nom", message: "Ce nom de dépôt est déjà pris." }
    if status == 413
      return nil, { cause: "refuse", message: "Le quota de dépôts du site est atteint." }
    if status == 422
      return nil, { cause: "nom", message: "Ce nom de dépôt est déjà pris ou invalide." }
  if type_forge == "gitlab" and status == 400
    if type(corps_reponse) == "string" and corps_reponse\lower()\find("has already been taken")
      return nil, { cause: "nom", message: "Ce nom de dépôt est déjà pris." }
    return nil, { cause: "refuse", message: "Le site a refusé la création." }
  if status == 404 or status == 405
    return nil, { cause: "adresse", message: "Ce site ne répond pas comme prévu : vérifiez son type et son adresse." }
  if status >= 500
    return nil, { cause: "reseau", message: "Le site est injoignable ou en erreur : réessayez plus tard. Vérifiez sur le site si le dépôt n’a pas été créé quand même." }
  nil, { cause: "refuse", message: "Le site a refusé la création (réponse " .. tostring(status) .. ")." }

return M