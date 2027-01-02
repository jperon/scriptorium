-- Suivi git d'un document libre : préparation du git, état du suivi,
-- récupération d'un dépôt distant, démarrage du suivi sur un document
-- existant. Sans HTML.

depot_git = require "scriptorium.depot_git"
systeme = require "scriptorium.systeme"
contexte = require "scriptorium.web.contexte"
jetons = require "scriptorium.web.jetons"
donnees = require "scriptorium.web.donnees"
documents = require "scriptorium.web.documents"
modeles = require "scriptorium.web.modeles"
forges = require "scriptorium.web.forges"

M = {}

message_erreur = (err, repli) ->
  if type(err) == "table" and type(err.message) == "string" and err.message != ""
    return err.message
  repli

branche_principale = (brs) ->
  return nil unless brs
  brs.defaut

courante_de = (brs) ->
  return nil unless brs
  for _, b in ipairs(brs.locales or {})
    if b.courante
      return b.nom
  nil

refuser_si_principale = (g, libre) ->
  brs, err = depot_git.branches(g, libre)
  if not brs
    donnees.refus(message_erreur(err, "Impossible de lire les branches."), 500)
  defaut = branche_principale(brs)
  courante = courante_de(brs)
  if defaut and courante and courante == defaut
    err = { message: "Vous êtes sur la branche principale. Créez une branche pour faire ce changement.", code: 409, cause: "principale" }
    error(err, 0)

-- Dossier des outils git (<racine>/.outils), mémorisé.
git_memo = nil
M.git = () ->
  if git_memo
    return git_memo
  dossier = contexte.racine .. "/.outils"
  g, err = depot_git.preparer(dossier)
  if not g
    message = (type(err) == "table" and err.message) or tostring(err)
    donnees.refus("Le suivi par git n’est pas disponible : " .. message, 500)
  git_memo = g
  return g

M.suivi = (reglages) ->
  return reglages and donnees.type(reglages) == "libre" and type(reglages.depot) == "table" and reglages.depot or nil

M.exiger_suivi = (nom) ->
  reglages = donnees.reglages(contexte.racine, nom)
  d = M.suivi(reglages)
  if not d
    donnees.refus("Ce document n’est pas suivi par git.", 400)
  return reglages, d

dossier_libre = (racine, nom) ->
  donnees.dossier(racine, nom) .. "/libre"

-- Identité d'auteur mémorisée dans <racine>/scriptorium-auteur.json (mode 0600).
M.chemin_auteur = (racine) ->
  racine .. "/scriptorium-auteur.json"

M.lire_auteur = (racine) ->
  texte = donnees.lire(M.chemin_auteur(racine))
  if not texte
    return { nom: "", courriel: "" }
  ok, r = pcall(DecodeJson, texte)
  if not ok or type(r) != "table"
    return { nom: "", courriel: "" }
  { nom: type(r.nom) == "string" and r.nom or "", courriel: type(r.courriel) == "string" and r.courriel or "" }

M.enregistrer_auteur = (racine, nom, courriel) ->
  chemin = M.chemin_auteur(racine)
  donnees.ecrire(chemin, assert(EncodeJson({ nom: nom, courriel: courriel })))
  pcall(unix.chmod, chemin, 384) -- 0600

nom_auteur_ou_defaut = (nom) ->
  if type(nom) == "string" and nom\match("%S")
    return (nom\match("^%s*(.-)%s*$"))
  "auteur"

courriel_ou_defaut = (courriel, nom) ->
  if type(courriel) == "string" and courriel\match("%S")
    return (courriel\match("^%s*(.-)%s*$"))
  nom .. "@localhost"

M.auteur = (nom, courriel) ->
  n = nom_auteur_ou_defaut(nom)
  { nom: n, courriel: courriel_ou_defaut(courriel, n) }


titre_depuis_adresse = (adresse) ->
  segment = adresse\match("([^/]+)/*$") or "document"
  segment = segment\gsub("%.git$", "")
  if segment == ""
    segment = "document"
  segment

-- Nom de fichier source sûr, à la racine (liste blanche de nom de fichier
-- joint : segment sûr, extension .sil connue).
M.nom_source_valide = (nom) ->
  return false if type(nom) != "string" or nom == ""
  return false if nom\find("/", 1, true) or nom\find("\\", 1, true) or nom\find("\0", 1, true)
  return false unless nom\match("^[A-Za-z0-9._-]+%.sil$")
  return false if nom\sub(1, 1) == "."
  return true

lister_sil_racine = (dossier) ->
  r = {}
  d = unix.opendir(dossier)
  if not d
    return r
  for nom in d
    if M.nom_source_valide(nom)
      chemin = dossier .. "/" .. nom
      st = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
      if st and unix.S_ISREG(st\mode())
        r[#r + 1] = nom
  table.sort(r)
  return r

source_preferree = { "document.sil", "livre.sil", "main.sil" }

choisir_source = (dossier) ->
  sils = lister_sil_racine(dossier)
  for _, pref in ipairs(source_preferree)
    for _, nom in ipairs(sils)
      if nom == pref
        return nom, sils
  if #sils == 1
    return sils[1], sils
  if #sils > 1
    return sils[1], sils
  return nil, sils

M.sources_disponibles = (racine, nom) ->
  lister_sil_racine(dossier_libre(racine, nom))

-- Exclusions : fichiers produits par une gravure (PDF du source, journaux,
-- sommaires/auxiliaires, caches, dossiers internes), jamais les sources.
M.motifs_exclusions = (source) ->
  pdf = source\gsub("%.[^.]+$", "") .. ".pdf"
  base = source\gsub("%.[^.]+$", "")
  r = {}
  vus = {}
  ajoute = (m) ->
    if vus[m]
      return false
    vus[m] = true
    r[#r + 1] = m
    return true
  for _, m in ipairs(depot_git.motifs_defaut)
    ajoute(m)
  for _, m in ipairs({
    pdf,
    pdf .. ".sync.json",
    base .. ".aux",
    base .. ".aux.avant",
    base .. ".toc",
    base .. ".log",
    "*.aux",
    "*.aux.avant",
    "*.toc",
    "*.log",
    "*.pdf.sync.json",
    "fonts/",
    "fonts.conf",
    "sil.etat",
    ".document",
    "tmp-ly/",
  })
    ajoute(m)
  return r

M.appliquer_exclusions = (g, dossier, source) ->
  ok, err = depot_git.exclure(dossier, M.motifs_exclusions(source))
  if not ok
    donnees.refus(message_erreur(err, "Les exclusions du dépôt n’ont pas pu être écrites."), 500)
  return true

assurer_branche_travail = (g, dossier, auteur) ->
  etat, err = depot_git.etat(g, dossier)
  if not etat
    return nil, err
  -- Dépôt sans commit (distant vide) : rester sur la branche initiale.
  if not etat.tete
    return true
  nom_branche, err_nb = depot_git.nom_branche_travail(g, dossier, auteur.nom)
  if not nom_branche
    return nil, err_nb
  ok_cb, err_cb = depot_git.creer_branche(g, dossier, nom_branche)
  if not ok_cb
    return nil, err_cb
  ok_sw, err_sw = depot_git.changer_branche(g, dossier, nom_branche)
  if not ok_sw
    return nil, err_sw
  return true

creer_document_pour = (tmp, racine, base, titre, adresse, source, confirmer) ->
  nom_doc = nil
  for rang = 1, 1000
    candidat = rang == 1 and base or (base .. "-" .. rang)
    dossier_doc = donnees.dossier(racine, candidat)
    if not unix.stat(dossier_doc)
      -- créer le dossier du document puis y placer l'arbre cloné
      if unix.mkdir(dossier_doc)
        libre = dossier_doc .. "/libre"
        ok_ren, err_ren = systeme.renommer(tmp, libre)
        if ok_ren
          nom_doc = candidat
          break
        pcall(unix.rmdir, dossier_doc)
        donnees.refus("Impossible de mettre le document en place : " .. tostring(err_ren), 500)
  if not nom_doc
    donnees.refus("Impossible de créer le document : choisissez un autre titre.", 409)
  reglages = {
    type: "libre",
    titre: titre,
    depot: {
      source: source,
      adresse: adresse,
      confirmer: confirmer == true,
      a_confirmer: confirmer == true,
    },
  }
  donnees.enregistrer(racine, nom_doc, reglages)
  return nom_doc

M.recuperer = (racine, opts) ->
  g = M.git()
  adresse = opts and opts.adresse or ""
  adresse_normale, err_adresse = depot_git.adresse_valide(adresse)
  if not adresse_normale
    donnees.refus(message_erreur(err_adresse, "L’adresse du dépôt n’est pas valable."))
  titre = type(opts.titre) == "string" and (opts.titre\match("^%s*(.-)%s*$")) or ""
  if titre == ""
    titre = titre_depuis_adresse(adresse_normale)
  titre = documents.titre_valide(titre)
  confirmer = opts.confirmer == true
  auteur = M.auteur(opts.nom_auteur, opts.courriel)
  M.enregistrer_auteur(racine, auteur.nom, auteur.courriel)

  assert(unix.makedirs(racine .. "/documents"))
  base = documents.identifiant(titre)
  tmp = racine .. "/documents/.clone-" .. tostring(unix.getpid()) .. "-" .. tostring(os.time())
  ok_clone, err_clone = depot_git.cloner(g, adresse_normale, tmp, {
    jeton: opts.jeton,
    utilisateur: opts.utilisateur,
    delai: 240,
  })
  if not ok_clone
    pcall(donnees.supprimer_dossier, tmp)
    donnees.refus(message_erreur(err_clone, "La récupération a échoué."))
  ok, resultat = pcall(() ->
    source, _sils = choisir_source(tmp)
    avertissement = nil
    if not source
      source = "document.sil"
      donnees.ecrire(tmp .. "/" .. source, modeles.exemple)
      etat, _ = depot_git.etat(g, tmp)
      if etat and etat.tete
        avertissement = "source-exemple"
    ok_branche, err_branche = assurer_branche_travail(g, tmp, auteur)
    if not ok_branche
      donnees.refus(message_erreur(err_branche, "Impossible de préparer la branche de travail."), 500)
    M.appliquer_exclusions(g, tmp, source)
    nom_doc = creer_document_pour(tmp, racine, base, titre, adresse_normale, source, confirmer)
    return { nom: nom_doc, avertissement: avertissement }
  )
  if not ok
    pcall(donnees.supprimer_dossier, tmp)
    if type(resultat) == "table"
      error(resultat, 0)
    donnees.refus("La récupération a échoué : " .. tostring(resultat), 500)
  return resultat

-- Validation commune du nom de la branche principale (utilisée par les routes).
M.valider_principale = (git, principale) ->
  if type(principale) != "string" or principale == ""
    principale = "main"
  principale = principale\match("^%s*(.-)%s*$")
  if principale == ""
    principale = "main"
  if principale\sub(1, 12) == "scriptorium/"
    donnees.refus("Ce nom de branche principale est réservé aux branches de travail : choisissez un autre nom.", 400)
  ok_bp, err_bp = depot_git.valider_nom_branche(git, principale)
  unless ok_bp
    donnees.refus("Le nom de la branche principale n’est pas valable.", 400)
  principale

-- Commencer le suivi d'un document libre existant (ou lors de la création),
-- avec une première version si le dépôt est nouveau.
M.suivre = (racine, nom, opts) ->
  opts = opts or {}
  g = M.git()
  reglages = donnees.reglages(racine, nom)
  if donnees.type(reglages) != "libre"
    donnees.refus("Seul un document libre peut être suivi par git.", 400)
  if M.suivi(reglages)
    return reglages
  libre = dossier_libre(racine, nom)
  etat_dir = unix.stat(libre)
  if not etat_dir or not unix.S_ISDIR(etat_dir\mode())
    donnees.refus("Le dossier du document est introuvable.", 404)

  principale = M.valider_principale(g, opts.principale)

  -- auteur : fourni ou memorise
  auteur_memoise = M.lire_auteur(racine)
  nom_auteur = opts.nom_auteur
  courriel = opts.courriel
  fourni = (type(nom_auteur) == "string" and nom_auteur\match("%S")) or (type(courriel) == "string" and courriel\match("%S"))
  auteur = nil
  if fourni
    auteur = M.auteur(nom_auteur, courriel)
    M.enregistrer_auteur(racine, auteur.nom, auteur.courriel)
  else
    auteur = M.auteur(auteur_memoise.nom, auteur_memoise.courriel)

  gravure = require "scriptorium.web.gravure"
  nous_avons_initialise = false
  resultat = nil
  ok_pcall, err_pcall = pcall(() ->
    gravure.exclusivement(racine, nom, () ->
      st_git = unix.stat(libre .. "/.git")
      deja_git = st_git != nil

      e = donnees.editable(reglages)
      source = e and e.source or "document.sil"

      if deja_git
        M.appliquer_exclusions(g, libre, source)
        ok_branche, err_b = assurer_branche_travail(g, libre, auteur)
        if not ok_branche
          donnees.refus(message_erreur(err_b, "Impossible de préparer la branche de travail."), 500)
        reglages_frais = donnees.reglages(racine, nom)
        reglages_frais.depot = {
          source: source,
          confirmer: false,
          a_confirmer: false,
        }
        donnees.enregistrer(racine, nom, reglages_frais)
        resultat = reglages_frais
        return resultat

      -- nouveau depot : poser le drapeau avant initialiser
      nous_avons_initialise = true
      ok_init, err_init = depot_git.initialiser(g, libre, { branche: principale })
      unless ok_init
        donnees.refus(message_erreur(err_init, "Impossible de commencer le suivi."), 500)
      M.appliquer_exclusions(g, libre, source)
      etat, err_etat = depot_git.etat(g, libre)
      if not etat
        donnees.refus(message_erreur(err_etat, "Impossible de lire l’état du dépôt."), 500)
      chemins = {}
      for _, f in ipairs(etat.fichiers or {})
        chemins[#chemins + 1] = f.chemin
      if #chemins > 0
        id, errv = depot_git.valider(g, libre, {
          chemins: chemins,
          message: "Première version",
          nom: auteur.nom,
          courriel: auteur.courriel,
        })
        if not id
          donnees.refus(message_erreur(errv, "L’enregistrement de la première version a échoué."), 500)
      ok_branche, err_b = assurer_branche_travail(g, libre, auteur)
      if not ok_branche
        donnees.refus(message_erreur(err_b, "Impossible de préparer la branche de travail."), 500)
      reglages_frais = donnees.reglages(racine, nom)
      reglages_frais.depot = {
        source: source,
        confirmer: false,
        a_confirmer: false,
      }
      donnees.enregistrer(racine, nom, reglages_frais)
      resultat = reglages_frais
      return resultat
    )
  )
  if not ok_pcall
    if nous_avons_initialise
      pcall(donnees.supprimer_dossier, libre .. "/.git")
    error(err_pcall, 0)
  return resultat

M.etat_depot = (racine, nom) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  etat, err = depot_git.etat(g, libre)
  if not etat
    return reglages, d, nil, message_erreur(err, "Impossible de lire l’état du dépôt.")
  return reglages, d, etat, nil

M.dossier_libre = dossier_libre

M.id_valide = (id) ->
  type(id) == "string" and #id >= 7 and #id <= 64 and id\match("^[0-9a-f]+$") != nil

M.exiger_id = (id) ->
  if not M.id_valide(id)
    donnees.refus("Identifiant de version invalide.")
  id

-- Vérifie qu'un chemin demandé figure bien dans la liste d'état rendue.
M.chemin_dans_etat = (chemin, etat) ->
  return false if type(chemin) != "string" or chemin == ""
  for _, f in ipairs(etat.fichiers or {})
    if f.chemin == chemin
      return true
  return false

M.filtrer_chemins = (demandes, etat) ->
  r = {}
  vus = {}
  for _, chemin in ipairs(demandes or {})
    continue if type(chemin) != "string" or chemin == "" or vus[chemin]
    unless M.chemin_dans_etat(chemin, etat)
      donnees.refus("Fichier inconnu ou non modifié : " .. chemin .. ".")
    vus[chemin] = true
    r[#r + 1] = chemin
  r

auteur_depot = (racine, nom_auteur, courriel) ->
  nom = type(nom_auteur) == "string" and (nom_auteur\match("^%s*(.-)%s*$")) or ""
  mail = type(courriel) == "string" and (courriel\match("^%s*(.-)%s*$")) or ""
  if nom == "" or mail == ""
    donnees.refus("Le nom et le courriel sont nécessaires pour enregistrer une version. Ils seront publics dans l’historique du dépôt.")
  if nom\find("%c") or mail\find("%c")
    donnees.refus("Le nom ou le courriel contient un caractère invalide.")
  if mail\find("%s") or not mail\find("@", 1, true) or mail\find("[<>]", 1)
    donnees.refus("Le courriel n’est pas valable.")
  M.enregistrer_auteur(racine, nom, mail)
  { nom: nom, courriel: mail }

longueur_texte = (texte) ->
  n = utf8.len(texte)
  if not n
    donnees.refus("Le message contient un texte invalide (encodage).")
  n

message_valide = (message) ->
  msg = type(message) == "string" and message or ""
  msg = msg\gsub("\r\n", "\n")\gsub("\r", "\n")
  if msg\match("\n")
    -- garder la première ligne comme titre, le reste comme détail
    premiere, reste = msg\match("^([^\n]*)\n(.*)$")
    premiere = (premiere or "")\match("^%s*(.-)%s*$") or ""
    reste = (reste or "")\gsub("^%s+", "")\gsub("%s+$", "")
    if premiere == ""
      donnees.refus("Le message est nécessaire pour enregistrer une version.")
    if longueur_texte(premiere) > 200
      donnees.refus("Le message est trop long (200 caractères au plus pour la première ligne).")
    if reste == ""
      return premiere
    return premiere .. "\n\n" .. reste
  msg = msg\match("^%s*(.-)%s*$") or ""
  if msg == ""
    donnees.refus("Le message est nécessaire pour enregistrer une version.")
  if longueur_texte(msg) > 200
    donnees.refus("Le message est trop long (200 caractères au plus).")
  msg

M.lister_historique = (racine, nom, page) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  page = math.max(1, math.floor(tonumber(page) or 1))
  taille = 30
  depuis = (page - 1) * taille
  -- on demande une de plus pour savoir s'il y a une suite
  liste, err = depot_git.historique(g, libre, { nombre: taille + 1, depuis: depuis })
  if not liste
    return reglages, d, nil, message_erreur(err, "Impossible de lire l’historique.")
  suite = #liste > taille
  if suite
    table.remove(liste, #liste)
  return reglages, d, { commits: liste, page: page, suite: suite }, nil

M.montrer_version = (racine, nom, id) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  M.exiger_id(id)
  diff, err = depot_git.montrer(g, libre, id)
  if not diff
    return reglages, d, nil, message_erreur(err, "Impossible de lire cette version.")
  -- détails du commit
  liste, _ = depot_git.historique(g, libre, { nombre: 1, depuis: 0, reference: id })
  commit = liste and liste[1] or nil
  return reglages, d, { diff: diff, commit: commit, id: id }, nil

M.diff_travail = (racine, nom, chemin) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  opts = { max: 200 * 1024 }
  if chemin and chemin != ""
    opts.chemin = chemin
  diff, err = depot_git.diff(g, libre, opts)
  if not diff
    return reglages, d, nil, message_erreur(err, "Impossible de lire les différences.")
  return reglages, d, diff, nil

M.diff_versions = (racine, nom, de, a, chemin) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  M.exiger_id(de)
  M.exiger_id(a)
  opts = { de: de, a: a, max: 200 * 1024 }
  if chemin and chemin != ""
    opts.chemin = chemin
  diff, err = depot_git.diff(g, libre, opts)
  if not diff
    return reglages, d, nil, message_erreur(err, "Impossible de lire les différences.")
  return reglages, d, diff, nil

maj_empreinte_si_editable = (racine, nom, reglages) ->
  if donnees.editable(reglages)
    ok, err = pcall(donnees.maj_empreinte, racine, nom, reglages)
    if not ok
      -- ne pas bloquer l'opération git déjà faite ; signaler au journal
      pcall(() -> Log(kLogWarn, "empreinte après opération git : " .. tostring(err)))


M.adresse_origine = (depot) ->
  a = depot and depot.adresse
  if type(a) == "string" and a != ""
    return a
  nil

M.adresse_fourche = (depot) ->
  a = depot and depot.adresse_fourche
  if type(a) == "string" and a != ""
    return a
  nil

M.distant_envoi = (depot) ->
  if M.adresse_fourche(depot)
    return "fourche"
  "origin"

M.adresse_envoi = (depot) ->
  M.adresse_fourche(depot) or M.adresse_origine(depot)

M.lire_jeton = (adresse) ->
  jetons.lire(adresse)

M.retenir_jeton = (adresse, utilisateur, jeton, retenir) ->
  if retenir
    return jetons.retenir(adresse, utilisateur, jeton)
  jetons.oublier(adresse)
  false

M.oublier_jeton = (adresse) ->
  jetons.oublier(adresse)

oublier_si_acces = (err, adresse) ->
  if type(err) == "table" and err.cause == "acces" and adresse
    jetons.oublier(adresse)
  err

M.infos_echange = (racine, nom) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  etat, err = depot_git.etat(g, libre)
  if not etat
    return reglages, d, nil, message_erreur(err, "Impossible de lire l’état du dépôt.")
  non_envoyees = 0
  liste, _ = depot_git.historique(g, libre, { nombre: 200, depuis: 0 })
  if liste
    for _, c in ipairs(liste)
      if not c.pousse
        non_envoyees += 1
      else
        break
  infos = {
    etat: etat,
    origine: M.adresse_origine(d),
    fourche: M.adresse_fourche(d),
    distant_envoi: M.distant_envoi(d),
    adresse_envoi: M.adresse_envoi(d),
    non_envoyees: non_envoyees,
  }
  -- Publication déjà faite dès qu'une branche distante origin/* existe localement.
  publie_local = false
  res_refs = depot_git.lancer(g, { "-C", libre, "for-each-ref", "--format=%(refname)", "refs/remotes/origin/" }, {})
  if res_refs and res_refs.code == 0 and (res_refs.sortie or "") != ""
    publie_local = true
  infos.publie = publie_local
  if infos.origine and infos.fourche
    infos.meme_origine = jetons.origine(infos.origine) != nil and jetons.origine(infos.origine) == jetons.origine(infos.fourche)
  if infos.origine
    j = M.lire_jeton(infos.origine)
    infos.jeton_origine = j != nil
    infos.utilisateur_origine = j and j.utilisateur or ""
  if infos.fourche
    j = M.lire_jeton(infos.fourche)
    infos.jeton_fourche = j != nil
    infos.utilisateur_fourche = j and j.utilisateur or ""
  if infos.meme_origine
    infos.jeton_fourche = infos.jeton_origine or infos.jeton_fourche
    if infos.utilisateur_fourche == ""
      infos.utilisateur_fourche = infos.utilisateur_origine
  return reglages, d, infos, nil

auteur_memo = (racine) ->
  a = M.lire_auteur(racine)
  nom = (type(a.nom) == "string" and a.nom\match("%S")) and a.nom or nil
  courriel = (type(a.courriel) == "string" and a.courriel\match("%S")) and a.courriel or nil
  { nom: nom, courriel: courriel }

compter_recus = (g, libre, avant, apres) ->
  return 0 if not avant or not apres or avant == apres
  r = depot_git.lancer(g, {"-C", libre, "rev-list", "--count", avant .. ".." .. apres}, {})
  if r and r.code == 0
    n = tonumber((tostring(r.sortie or ""))\match("(%d+)"))
    return n or 0
  0

ref_existe = (g, libre, ref) ->
  r = depot_git.lancer(g, {"-C", libre, "rev-parse", "--verify", "-q", ref}, {})
  r != nil and r.code == 0

M.recevoir = (racine, nom, opts) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  origine = M.adresse_origine(d)
  unless origine
    donnees.refus("Aucune adresse de dépôt partagé n’est réglée. Indiquez l’adresse du dépôt partagé pour recevoir des nouveautés.")
  jeton = opts and opts.jeton or nil
  utilisateur = opts and opts.utilisateur or nil
  retenir = opts and opts.retenir
  if (not jeton or jeton == "") and origine
    memo = M.lire_jeton(origine)
    if memo
      jeton = memo.jeton
      utilisateur = memo.utilisateur if (not utilisateur or utilisateur == "")
  -- refuser avant tout s'il y a des modifications non enregistrées
  etat, err_etat = depot_git.etat(g, libre)
  if not etat
    donnees.refus(message_erreur(err_etat, "Impossible de lire l’état du dépôt."), 500)
  if #(etat.fichiers or {}) > 0
    donnees.refus("Des modifications ne sont pas encore enregistrées. Enregistrez-les ou abandonnez-les avant de recevoir les nouveautés.", 409)

  -- fetch (réseau) hors verrou pour ne pas bloquer la gravure
  ok_fetch, err_fetch = depot_git.recuperer(g, libre, { distant: "origin", jeton: jeton, utilisateur: utilisateur, delai: 120 })
  if not ok_fetch
    oublier_si_acces(err_fetch, origine)
    donnees.refus(message_erreur(err_fetch, "La récupération des nouveautés a échoué."), 500)

  -- fourche : récupérer aussi si elle existe (jeton propre)
  avertissement_fourche = nil
  fourche = M.adresse_fourche(d)
  meme_site = false
  if fourche
    jeton_fourche = (opts and opts.jeton_fourche) or nil
    utilisateur_fourche = (opts and opts.utilisateur_fourche) or nil
    meme_site = jetons.origine(origine) != nil and jetons.origine(origine) == jetons.origine(fourche)
    if meme_site and (not jeton_fourche or jeton_fourche == "") and jeton and jeton != ""
      jeton_fourche = jeton
      if (not utilisateur_fourche or utilisateur_fourche == "")
        utilisateur_fourche = utilisateur
    if (not jeton_fourche or jeton_fourche == "")
      memo_f = M.lire_jeton(fourche)
      if memo_f
        jeton_fourche = memo_f.jeton
        utilisateur_fourche = memo_f.utilisateur if (not utilisateur_fourche or utilisateur_fourche == "")
    ok_ff, err_ff = depot_git.recuperer(g, libre, { distant: "fourche", jeton: jeton_fourche, utilisateur: utilisateur_fourche, delai: 120 })
    if not ok_ff
      oublier_si_acces(err_ff, fourche)
      avertissement_fourche = "La copie personnelle n’a pas pu être contactée : " .. message_erreur(err_ff, "erreur inconnue") .. " Les nouveautés du dépôt partagé ont quand même été cherchées."

  gravure = require "scriptorium.web.gravure"
  resultat = gravure.exclusivement(racine, nom, () ->
    -- relire l'état sous verrou
    etat2, err_etat2 = depot_git.etat(g, libre)
    if not etat2
      donnees.refus(message_erreur(err_etat2, "Impossible de lire l’état du dépôt."), 500)
    if #(etat2.fichiers or {}) > 0
      donnees.refus("Des modifications ne sont pas encore enregistrées. Enregistrez-les ou abandonnez-les avant de recevoir les nouveautés.", 409)

    tete_avant = etat2.tete
    auteur = auteur_memo(racine)
    recus = 0
    avance = false
    conflit = nil
    erreur_fin = nil
    principal_inconnu = false

    finaliser = () ->
      if avance
        reglages_frais = donnees.reglages(racine, nom)
        depot_frais = M.suivi(reglages_frais)
        if depot_frais and depot_frais.confirmer
          depot_frais.a_confirmer = true
          donnees.enregistrer(racine, nom, reglages_frais)
        maj_empreinte_si_editable(racine, nom, reglages_frais)

    branche = etat2.branche
    -- d'abord la branche de travail de la fourche si elle existe
    if fourche and branche and branche != "" and (not conflit) and (not erreur_fin)
      ref_fourche = "fourche/" .. branche
      if ref_existe(g, libre, "refs/remotes/" .. ref_fourche)
        tete0 = tete_avant
        resf, errf = depot_git.mettre_a_jour(g, libre, { reference: ref_fourche, nom: auteur.nom, courriel: auteur.courriel })
        if not resf
          oublier_si_acces(errf, fourche)
          if type(errf) == "table" and errf.cause == "conflit"
            conflit = errf
          elseif type(errf) == "table" and errf.cause == "modifie"
            finaliser()
            donnees.refus(message_erreur(errf, "Des modifications non enregistrées empêchent la réception."), 409)
          else
            avertissement_fourche = "La copie personnelle n’a pas pu être fusionnée : " .. message_erreur(errf, "erreur inconnue")
        elseif resf.avance
          avance = true
          tete1 = resf.tete or tete0
          recus += compter_recus(g, libre, tete0, tete1)
          tete_avant = tete1

    -- ensuite la branche de travail distante (origin) si elle existe
    if branche and branche != "" and (not conflit) and (not erreur_fin)
      ref_branche = "origin/" .. branche
      if ref_existe(g, libre, "refs/remotes/" .. ref_branche)
        tete0 = tete_avant
        res1, err1 = depot_git.mettre_a_jour(g, libre, { reference: ref_branche, nom: auteur.nom, courriel: auteur.courriel })
        if not res1
          oublier_si_acces(err1, origine)
          if type(err1) == "table" and err1.cause == "conflit"
            conflit = err1
          elseif type(err1) == "table" and err1.cause == "modifie"
            finaliser()
            donnees.refus(message_erreur(err1, "Des modifications non enregistrées empêchent la réception."), 409)
          else
            erreur_fin = err1
        elseif res1.avance
          avance = true
          tete1 = res1.tete or tete0
          recus += compter_recus(g, libre, tete0, tete1)
          tete_avant = tete1

    -- puis la branche principale de l'origine (sauf si déjà bloqué)
    unless conflit or erreur_fin
      res2, err2 = depot_git.mettre_a_jour(g, libre, { nom: auteur.nom, courriel: auteur.courriel })
      if not res2
        oublier_si_acces(err2, origine)
        if type(err2) == "table" and err2.cause == "conflit"
          conflit = err2
        elseif type(err2) == "table" and err2.cause == "absent"
          -- dépôt distant vide / branche principale inconnue
          if not avance
            principal_inconnu = true
        elseif type(err2) == "table" and err2.cause == "modifie"
          finaliser()
          donnees.refus(message_erreur(err2, "Des modifications non enregistrées empêchent la réception."), 409)
        else
          erreur_fin = err2
      elseif res2.avance
        avance = true
        recus += compter_recus(g, libre, tete_avant, res2.tete or tete_avant)

    finaliser()
    if erreur_fin
      donnees.refus(message_erreur(erreur_fin, "La mise à jour a échoué."), 500)
    if conflit
      return { conflit: conflit, recus: recus, avance: avance, avertissement_fourche: avertissement_fourche }
    if principal_inconnu
      return { principal_inconnu: true, recus: recus, avertissement_fourche: avertissement_fourche }
    return { recus: recus, avance: avance, avertissement_fourche: avertissement_fourche }
  )

  if retenir and jeton and jeton != "" and origine
    M.retenir_jeton(origine, utilisateur or "", jeton, true)
  elseif not retenir and origine
    jetons.oublier(origine)
  fourche = M.adresse_fourche(d)
  if fourche and not meme_site
    jeton_fourche = (opts and opts.jeton_fourche) or nil
    utilisateur_fourche = (opts and opts.utilisateur_fourche) or nil
    retenir_fourche = opts and opts.retenir_fourche
    if retenir_fourche and jeton_fourche and jeton_fourche != ""
      M.retenir_jeton(fourche, utilisateur_fourche or "", jeton_fourche, true)
    elseif not retenir_fourche and jeton_fourche and jeton_fourche != ""
      jetons.oublier(fourche)

  resultat

M.envoyer = (racine, nom, opts) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  refuser_si_principale(g, libre)
  distant = M.distant_envoi(d)
  adresse = M.adresse_envoi(d)
  unless adresse
    donnees.refus("Aucune adresse de dépôt partagé n’est réglée. Indiquez l’adresse du dépôt partagé pour envoyer vos versions.")
  jeton = opts and opts.jeton or nil
  utilisateur = opts and opts.utilisateur or nil
  retenir = opts and opts.retenir
  if (not jeton or jeton == "") and adresse
    memo = M.lire_jeton(adresse)
    if memo
      jeton = memo.jeton
      utilisateur = memo.utilisateur if (not utilisateur or utilisateur == "")
  -- s'assurer que le distant existe dans le dépôt git
  if distant == "fourche"
    ok_d, err_d = depot_git.regler_distant(g, libre, "fourche", adresse)
    if not ok_d
      donnees.refus(message_erreur(err_d, "Impossible de régler l’adresse de la copie personnelle."), 500)
  else
    ok_d, err_d = depot_git.regler_distant(g, libre, "origin", adresse)
    if not ok_d
      donnees.refus(message_erreur(err_d, "Impossible de régler l’adresse du dépôt partagé."), 500)

  jeton_fourni = jeton and jeton != ""
  res, err = depot_git.pousser(g, libre, { distant: distant, jeton: jeton, utilisateur: utilisateur, delai: 120 })
  if not res
    oublier_si_acces(err, adresse)
    if type(err) == "table" and err.cause == "acces" and distant == "origin" and not M.adresse_fourche(d)
      return nil, { cause: "acces_origin", jeton_fourni: jeton_fourni, jeton_refuse: jeton_fourni }
    if type(err) == "table" and err.cause == "retard"
      return nil, { cause: "retard", message: message_erreur(err, "L’envoi a été refusé.") }
    if type(err) == "table" and err.cause == "pousse"
      return nil, { cause: "pousse", message: message_erreur(err, "L’envoi a été refusé.") }
    return nil, err

  if retenir and jeton and jeton != "" and adresse
    M.retenir_jeton(adresse, utilisateur or "", jeton, true)
  elseif adresse
    jetons.oublier(adresse)

  lien = res.lien
  if type(lien) == "string"
    unless lien\match("^https?://")
      lien = nil
  else
    lien = nil
  return { lien: lien, branche: res.branche, distant: distant, adresse: adresse }, nil

M.regler_origine = (racine, nom, adresse) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  adresse_normale, err = depot_git.adresse_valide(adresse)
  unless adresse_normale
    donnees.refus(message_erreur(err, "L’adresse du dépôt partagé n’est pas valable."))
  ok_d, err_d = depot_git.regler_distant(g, libre, "origin", adresse_normale)
  unless ok_d
    donnees.refus(message_erreur(err_d, "Impossible de régler l’adresse du dépôt partagé."), 500)
  reglages, d = M.exiger_suivi(nom)
  d.adresse = adresse_normale
  donnees.enregistrer(racine, nom, reglages)
  adresse_normale

M.regler_fourche = (racine, nom, adresse) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  adresse_normale, err = depot_git.adresse_valide(adresse)
  unless adresse_normale
    donnees.refus(message_erreur(err, "L’adresse de la copie personnelle n’est pas valable."))
  ok_d, err_d = depot_git.regler_distant(g, libre, "fourche", adresse_normale)
  unless ok_d
    donnees.refus(message_erreur(err_d, "Impossible de régler l’adresse de la copie personnelle."), 500)
  reglages, d = M.exiger_suivi(nom)
  d.adresse_fourche = adresse_normale
  donnees.enregistrer(racine, nom, reglages)
  adresse_normale

M.retirer_fourche = (racine, nom) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  -- retirer le distant git si présent (sans modifier depot_git)
  pcall(() -> depot_git.lancer(g, {"-C", libre, "remote", "remove", "fourche"}, {}))
  reglages, d = M.exiger_suivi(nom)
  d.adresse_fourche = nil
  donnees.enregistrer(racine, nom, reglages)
  true

nom_branche_local = (g, libre, souhait) ->
  nom, err = depot_git.nom_branche(g, libre, souhait)
  if not nom
    return nil, err
  nom

M.lister_branches = (racine, nom) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  brs, err = depot_git.branches(g, libre)
  if not brs
    return nil, nil, message_erreur(err, "Impossible de lire les branches.")
  return reglages, d, brs, nil

M.creer_branche = (racine, nom, souhait) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  souhait = (type(souhait) == "string" and souhait or "")\gsub("^%s+", "")\gsub("%s+$", "")
  if souhait == ""
    donnees.refus("Donnez un nom à la nouvelle branche.")
  if souhait\sub(1, 1) == "-"
    donnees.refus("Un nom de branche ne peut pas commencer par un tiret.")
  nom_voulu = nil
  gravure = require "scriptorium.web.gravure"
  gravure.exclusivement(racine, nom, () ->
    n, errn = depot_git.nom_branche(g, libre, souhait, { exiger_libre: true })
    if not n
      if type(errn) == "table" and errn.cause == "existe"
        donnees.refus("Ce nom de branche existe déjà. Choisissez un autre nom.", 409)
      donnees.refus(message_erreur(errn, "Ce nom de branche n’est pas possible."), 400)
    nom_voulu = n
    okc, errc = depot_git.creer_branche(g, libre, nom_voulu, { basculer: true })
    if not okc
      donnees.refus(message_erreur(errc, "La branche n’a pas pu être créée."), 500)
    reglages_frais = donnees.reglages(racine, nom)
    maj_empreinte_si_editable(racine, nom, reglages_frais)
  )
  nom_voulu


verifier_nom_branche_choisi = (g, libre, nom_branche) ->
  nom_branche = (type(nom_branche) == "string" and nom_branche or "")\gsub("^%s+", "")\gsub("%s+$", "")
  if nom_branche == ""
    donnees.refus("Choisissez une branche.")
  brs, err = depot_git.branches(g, libre)
  if not brs
    donnees.refus(message_erreur(err, "Impossible de lire les branches."), 500)
  trouve = false
  for _, b in ipairs(brs.locales or {})
    if b.nom == nom_branche
      trouve = true
  unless trouve
    donnees.refus("Cette branche est introuvable.")
  brs

M.changer_branche = (racine, nom, nom_branche) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  brs = verifier_nom_branche_choisi(g, libre, nom_branche)
  gravure = require "scriptorium.web.gravure"
  gravure.exclusivement(racine, nom, () ->
    etat, err_etat = depot_git.etat(g, libre)
    if not etat
      donnees.refus(message_erreur(err_etat, "Impossible de lire l’état du dépôt."), 500)
    if #(etat.fichiers or {}) > 0
      donnees.refus("Des modifications ne sont pas encore enregistrées. Enregistrez-les ou abandonnez-les avant de changer de branche.", 409)
    okc, errc = depot_git.changer_branche(g, libre, nom_branche)
    if not okc
      donnees.refus(message_erreur(errc, "Impossible de changer de branche."), 500)
    maj_empreinte_si_editable(racine, nom, reglages)
  )
  true

M.comparer_branches = (racine, nom, de, a) ->
  g = M.git()
  _reglages, _d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  -- valider que ce sont des branches connues
  brs, err = depot_git.branches(g, libre)
  if not brs
    return nil, message_erreur(err, "Impossible de lire les branches.")
  noms = {}
  for _, b in ipairs(brs.locales or {})
    noms[b.nom] = true
  unless noms[de] and noms[a]
    return nil, "Branche inconnue."
  diff, errd = depot_git.diff(g, libre, { de: de, a: a, max: 200 * 1024 })
  if not diff
    return nil, message_erreur(errd, "Impossible de comparer ces branches.")
  diff, nil

M.compter_versions_uniques = (racine, nom, nom_branche) ->
  g = M.git()
  _reglages, _d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  verifier_nom_branche_choisi(g, libre, nom_branche)
  n, err = depot_git.commits_uniques(g, libre, nom_branche)
  if not n
    return nil, err
  n

M.info_branche = (racine, nom, nom_branche) ->
  g = M.git()
  _reglages, _d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  brs = verifier_nom_branche_choisi(g, libre, nom_branche)
  courante = nil
  tete = nil
  defaut = brs.defaut
  for _, b in ipairs(brs.locales or {})
    if b.courante
      courante = b.nom
    if b.nom == nom_branche
      tete = b.tete
  { brs: brs, courante: courante, defaut: defaut, tete: tete }

M.supprimer_branche = (racine, nom, nom_branche, opts) ->
  g = M.git()
  _reglages, _d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  tete_attendue = opts and opts.tete or nil
  gravure = require "scriptorium.web.gravure"
  return gravure.exclusivement(racine, nom, () ->
    info = M.info_branche(racine, nom, nom_branche)
    if nom_branche == info.courante
      donnees.refus("Impossible de supprimer la branche sur laquelle vous êtes.")
    if info.defaut and nom_branche == info.defaut
      donnees.refus("Impossible de supprimer la branche principale.")
    n_uniques, err_compte = M.compter_versions_uniques(racine, nom, nom_branche)
    if err_compte
      donnees.refus(message_erreur(err_compte, "Impossible de compter les versions de cette branche."), 500)
    unless tete_attendue and type(tete_attendue) == "string" and tete_attendue != ""
      return nil, { cause: "confirmation", tete: info.tete, unique: n_uniques, erreur_compte: nil }
    if info.tete != tete_attendue
      return nil, { cause: "deplacee", tete: info.tete, unique: n_uniques, erreur_compte: nil }
    okd, errd = depot_git.supprimer_branche(g, libre, nom_branche, { force: true })
    if not okd
      if type(errd) == "table"
        return nil, errd
      donnees.refus(message_erreur(errd, "La branche n’a pas pu être supprimée."), 500)
    true, nil
  )


M.enregistrer_version = (racine, nom, opts) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  gravure = require "scriptorium.web.gravure"
  return gravure.exclusivement(racine, nom, () ->
    refuser_si_principale(g, libre)
    etat, err = depot_git.etat(g, libre)
    if not etat
      donnees.refus(message_erreur(err, "Impossible de lire l’état du dépôt."), 500)
    chemins = M.filtrer_chemins(opts.chemins, etat)
    if #chemins == 0
      donnees.refus("Choisissez au moins un fichier à enregistrer.")
    message = message_valide(opts.message)
    auteur = auteur_depot(racine, opts.nom_auteur, opts.courriel)
    id, errv = depot_git.valider(g, libre, {
      chemins: chemins,
      message: message,
      nom: auteur.nom,
      courriel: auteur.courriel,
    })
    if not id
      donnees.refus(message_erreur(errv, "L’enregistrement a échoué."), 500)
    reglages_frais = donnees.reglages(racine, nom)
    maj_empreinte_si_editable(racine, nom, reglages_frais)
    return id, nil
  )


M.abandonner_modifications = (racine, nom, opts) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  etat, err = depot_git.etat(g, libre)
  if not etat
    donnees.refus(message_erreur(err, "Impossible de lire l’état du dépôt."), 500)
  chemins = M.filtrer_chemins(opts.chemins, etat)
  if #chemins == 0
    donnees.refus("Choisissez au moins un fichier à abandonner.")
  -- refuser l'abandon de fichiers nouveaux non validés ? depot_git le refuse.
  gravure = require "scriptorium.web.gravure"
  gravure.exclusivement(racine, nom, () ->
    ok, err2 = depot_git.abandonner(g, libre, chemins)
    if not ok
      donnees.refus(message_erreur(err2, "L’abandon a échoué."), 500)
    reglages_frais = donnees.reglages(racine, nom)
    maj_empreinte_si_editable(racine, nom, reglages_frais)
  )
  return true

M.annuler_version = (racine, nom, opts) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  M.exiger_id(opts.id)
  auteur = auteur_depot(racine, opts.nom_auteur, opts.courriel)
  gravure = require "scriptorium.web.gravure"
  return gravure.exclusivement(racine, nom, () ->
    refuser_si_principale(g, libre)
    ok, err = depot_git.revenir(g, libre, opts.id, { nom: auteur.nom, courriel: auteur.courriel })
    if not ok
      if type(err) == "table" and err.cause == "conflit"
        return nil, err
      donnees.refus(message_erreur(err, "L’annulation a échoué."), 500)
    reglages_frais = donnees.reglages(racine, nom)
    maj_empreinte_si_editable(racine, nom, reglages_frais)
    return true, nil
  )

M.reculer_version = (racine, nom, opts) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  M.exiger_id(opts.id)
  gravure = require "scriptorium.web.gravure"
  gravure.exclusivement(racine, nom, () ->
    refuser_si_principale(g, libre)
    ok, err = depot_git.reculer(g, libre, opts.id, { garder: false })
    if not ok
      if type(err) == "table" and err.cause == "pousse"
        donnees.refus("Cette version a déjà été envoyée (ou des versions envoyées seraient perdues) : le retour en arrière est refusé pour ne pas réécrire l’historique partagé. Utilisez plutôt « Annuler cette version ».", 409)
      donnees.refus(message_erreur(err, "Le retour à cette version a échoué."), 500)
    reglages_frais = donnees.reglages(racine, nom)
    maj_empreinte_si_editable(racine, nom, reglages_frais)
  )
  return true

M.nom_propose = forges.nom_propose

M.publier = (racine, nom, opts) ->
  opts = opts or {}
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  origine = M.adresse_origine(d)
  unless origine
    donnees.refus("Aucune adresse de dépôt partagé n’est réglée. Indiquez l’adresse du dépôt partagé pour publier le document.")
  if M.adresse_fourche(d)
    donnees.refus("Retirez d’abord la copie personnelle pour publier le dépôt partagé.", 409)
  etat, err_etat = depot_git.etat(g, libre)
  if not etat
    donnees.refus(message_erreur(err_etat, "Impossible de lire l’état du dépôt."), 500)
  unless etat.tete
    donnees.refus("Enregistrez d’abord une version avant de publier le document.", 409)

  brs, _ = depot_git.branches(g, libre)
  principale = (brs and brs.defaut) or depot_git.principale_locale(g, libre) or "main"
  courante = etat.branche
  if not courante or courante == ""
    courante = principale

  auteur_memoise = M.lire_auteur(racine)
  nom_auteur = opts.nom_auteur
  courriel = opts.courriel
  fourni = (type(nom_auteur) == "string" and nom_auteur\match("%S")) or (type(courriel) == "string" and courriel\match("%S"))
  auteur = nil
  if fourni
    auteur = M.auteur(nom_auteur, courriel)
    M.enregistrer_auteur(racine, auteur.nom, auteur.courriel)
  else
    auteur = M.auteur(auteur_memoise.nom, auteur_memoise.courriel)

  if courante == principale
    ok_b, err_b = assurer_branche_travail(g, libre, auteur)
    if not ok_b
      donnees.refus(message_erreur(err_b, "Impossible de préparer la branche de travail."), 500)
    etat2, _ = depot_git.etat(g, libre)
    if etat2 and etat2.branche
      courante = etat2.branche

  ok_d, err_d = depot_git.regler_distant(g, libre, "origin", origine)
  unless ok_d
    donnees.refus(message_erreur(err_d, "Impossible de régler l’adresse du dépôt partagé."), 500)

  jeton = opts.jeton
  utilisateur = opts.utilisateur
  retenir = opts.retenir
  if (not jeton or jeton == "") and origine
    memo = M.lire_jeton(origine)
    if memo
      jeton = memo.jeton
      utilisateur = memo.utilisateur if (not utilisateur or utilisateur == "")
  jeton_fourni = jeton and jeton != ""

  res, err = depot_git.publier(g, libre, { distant: "origin", principale: principale, travail: courante, jeton: jeton, utilisateur: utilisateur, delai: 120 })
  if not res
    oublier_si_acces(err, origine)
    if type(err) == "table" and err.cause == "acces"
      return nil, { cause: "acces", jeton_fourni: jeton_fourni, jeton_refuse: jeton_fourni, message: message_erreur(err, "L’envoi a été refusé.") }
    if type(err) == "table" and err.cause == "occupe"
      return nil, err
    if type(err) == "table"
      return nil, err
    donnees.refus(message_erreur(err, "La publication a échoué."), 500)

  if retenir and jeton and jeton != "" and origine
    M.retenir_jeton(origine, utilisateur or "", jeton, true)
  elseif origine
    jetons.oublier(origine)

  { principale: principale, travail: courante, adresse: origine }, nil

M.creer_distant = (racine, nom, opts) ->
  opts = opts or {}
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  if M.adresse_origine(d)
    donnees.refus("Une adresse de dépôt partagé est déjà réglée pour ce document.", 409)
  etat, err_etat = depot_git.etat(g, libre)
  if not etat
    donnees.refus(message_erreur(err_etat, "Impossible de lire l’état du dépôt."), 500)
  unless etat.tete
    donnees.refus("Enregistrez d’abord une version avant de créer le dépôt partagé.", 409)

  type_forge = opts.type or "github"
  site = opts.site or ""
  nom_depot = opts.nom_depot or ""
  if nom_depot == ""
    nom_depot = forges.nom_propose(reglages.titre or nom)
  visibilite = opts.visibilite or "prive"
  prive = visibilite != "public"
  jeton = opts.jeton
  utilisateur = opts.utilisateur
  retenir = opts.retenir

  res, err = forges.creer({ type: type_forge, site: site, nom: nom_depot, prive: prive, jeton: jeton })
  if not res
    return nil, err
  M.regler_origine(racine, nom, res.adresse)
  pub, err_pub = M.publier(racine, nom, { jeton: jeton, utilisateur: utilisateur, retenir: retenir, nom_auteur: opts.nom_auteur, courriel: opts.courriel })
  if not pub
    return { adresse: res.adresse, page: res.page, publie: false, erreur_publication: err_pub }, nil
  { adresse: res.adresse, page: res.page, publie: true, principale: pub.principale, travail: pub.travail }, nil

return M
