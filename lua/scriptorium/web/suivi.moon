-- Suivi git d'un document libre : préparation du git, état du suivi,
-- récupération d'un dépôt distant, démarrage du suivi sur un document
-- existant. Sans HTML.

depot_git = require "scriptorium.depot_git"
contexte = require "scriptorium.web.contexte"
donnees = require "scriptorium.web.donnees"
documents = require "scriptorium.web.documents"
modeles = require "scriptorium.web.modeles"

M = {}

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

message_erreur = (err, repli) ->
  if type(err) == "table" and type(err.message) == "string" and err.message != ""
    return err.message
  repli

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
        ok_ren, err_ren = unix.rename(tmp, libre)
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

-- Commencer le suivi d'un document libre existant (sans rien valider).
M.suivre = (racine, nom) ->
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
  ok_init, err_init = depot_git.initialiser(g, libre)
  if not ok_init
    donnees.refus(message_erreur(err_init, "Impossible de commencer le suivi."), 500)
  e = donnees.editable(reglages)
  source = e and e.source or "document.sil"
  M.appliquer_exclusions(g, libre, source)
  auteur = M.lire_auteur(racine)
  ok_branche, err_branche = assurer_branche_travail(g, libre, M.auteur(auteur.nom, auteur.courriel))
  if not ok_branche
    -- pas bloquant si le dépôt est vide, mais initialiser crée un dépôt vide
    -- et on reste sur la branche initiale ; une erreur ici est réelle
    donnees.refus(message_erreur(err_branche, "Impossible de préparer la branche de travail."), 500)
  reglages.depot = {
    source: source,
    confirmer: false,
    a_confirmer: false,
  }
  donnees.enregistrer(racine, nom, reglages)
  return reglages

M.etat_depot = (racine, nom) ->
  g = M.git()
  reglages, d = M.exiger_suivi(nom)
  libre = dossier_libre(racine, nom)
  etat, err = depot_git.etat(g, libre)
  if not etat
    return reglages, d, nil, message_erreur(err, "Impossible de lire l’état du dépôt.")
  return reglages, d, etat, nil

return M
