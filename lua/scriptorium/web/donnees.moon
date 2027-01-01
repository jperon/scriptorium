-- Données lues par l'interface web (ordo, périodes, profils) et dossiers des
-- documents : <données>/documents/<nom>/ avec reglages.json, etat.json,
-- gravure.log, donnees/ (données dérivées) et livre/ (document écrit).
-- Les fichiers d'origine (cache/, ordo/, profils/) ne sont que lus.

systeme = require("scriptorium.systeme")
inclusions = require("scriptorium.inclusions")
modeles = require("scriptorium.web.modeles")
repartir_module = require("scriptorium.repartir")
versions = require("scriptorium.web.versions")
contexte = require("scriptorium.web.contexte")

M = {}

M.TEMPS = "proprium-de-tempore"

-- Erreur destinée à l'utilisateur.
M.refus = (message, code) ->
  error({ message: message, code: code or 400 }, 0)

lire = (chemin) ->
  f = io.open(chemin, "rb")
  if not f
    return nil
  s = f\read("a")
  f\close()
  return s
M.lire = lire

-- Écriture atomique : un lecteur voit l'ancien contenu ou le nouveau.
M.ecrire = (chemin, contenu) ->
  tmp = chemin .. ".tmp" .. unix.getpid()
  f = assert(io.open(tmp, "wb"))
  assert(f\write(contenu))
  assert(f\close())
  assert(systeme.renommer(tmp, chemin))

-- Création exclusive d'un fichier (vide ou avec contenu) : échoue si le
-- chemin existe déjà, lien symbolique compris.
M.ecrire_exclusif = (chemin, contenu) ->
  fd = unix.open(chemin, unix.O_WRONLY | unix.O_CREAT | unix.O_EXCL, 420)
  if not fd
    return false
  ok = true
  pos = 1
  contenu = contenu or ""
  while pos <= #contenu
    n = unix.write(fd, contenu\sub(pos))
    if not n or n <= 0
      ok = false
      break
    pos = pos + n
  ferme = unix.close(fd)
  if not ferme
    ok = false
  if not ok
    pcall(unix.unlink, chemin)
  return ok

-- Copie atomique d'un fichier par blocs (sans le charger en mémoire).
M.copier_atomique = (source, destination) ->
  entree = assert(io.open(source, "rb"))
  tmp = destination .. ".tmp" .. unix.getpid()
  sortie = assert(io.open(tmp, "wb"))
  while true
    bloc = entree\read(65536)
    if not bloc
      break
    assert(sortie\write(bloc))
  assert(sortie\close())
  assert(entree\close())
  assert(systeme.renommer(tmp, destination))

table_lua = (chemin) ->
  f = loadfile(chemin)
  if not f
    M.refus("Les données du modèle sont abîmées (" .. chemin .. ") : " .. "recopiez le dossier de données d’origine, puis rechargez la page.", 500)
  return f()

-- Jonction d'un dossier et d'un chemin relatif, sans double barre oblique.
joindre = (base, rel) ->
  base = ((base or "")\gsub("/+$", ""))
  rel = ((rel or "")\gsub("^/+", ""))
  return base .. "/" .. rel

-- Chemin d'une donnée du modèle : données fusionnées temporaires du dépôt
-- s'il y en a, sinon <racine>/<rel> s'il existe, puis <modèle>/<rel> s'il
-- existe ; à défaut <racine>/<rel> pour produire l'erreur habituelle.
M.chemin_donnee = (racine, rel) ->
  depot = contexte.depot
  if depot and type(depot.donnees_temp) == "string" and depot.donnees_temp != ""
    return joindre(depot.donnees_temp, rel)
  chemin = joindre(racine, rel)
  if unix.stat(chemin)
    return chemin
  if depot and type(depot.modele) == "string" and depot.modele != ""
    chemin_modele = joindre(depot.modele, rel)
    if unix.stat(chemin_modele)
      return chemin_modele
  return chemin

-- Préfixe donné à gabc_cache.read_gabc pour trouver cache/corrections/<id>.gabc
-- dans le même dossier de données que le cache.
prefixe_cache = (racine) ->
  base = M.chemin_donnee(racine, "cache")\match("^(.*)/cache$")
  return joindre(base or racine, "")

M.ordo = (racine) ->
  return table_lua(M.chemin_donnee(racine, "ordo/ordo.lua"))

M.periodes = (racine) ->
  return table_lua(M.chemin_donnee(racine, "ordo/periodes.lua"))

M.profils = (racine) ->
  r = {}
  dossier = unix.opendir(M.chemin_donnee(racine, "profils"))
  if dossier
    for nom in dossier
      profil = nom\match("^([%w_-]+)%.lua$")
      if profil
        r[#r + 1] = profil
  table.sort(r)
  return r

M.profil = (racine, nom) ->
  connu = false
  for _, p in ipairs(M.profils(racine))
    connu = connu or p == nom
  if not connu
    M.refus("Cette grandeur n’existe pas : choisissez-en une dans la liste.")
  return table_lua(M.chemin_donnee(racine, "profils/" .. nom .. ".lua"))

-- Nom et format d'un profil, lus dans son fichier : « lutrin — A3, 297 × 420 mm ».
M.grandeur = (racine, nom) ->
  ok, profil = pcall(M.profil, racine, nom)
  if not ok or not profil.format
    return nom
  l, h = profil.format.width, profil.format.height
  format = ""
  for _, f in ipairs(M.formats)
    if f[2] == l and f[3] == h
      format = f[1] .. ", "
  return ("%s — %s%.14g × %.14g mm")\format(nom, format, l, h)

M.grandeurs = (racine) ->
  r = {}
  for _, nom in ipairs(M.profils(racine))
    r[#r + 1] = { nom, M.grandeur(racine, nom) }
  return r

-- Index de l'ordo : sections et jours par identifiant.
M.index = (ordo) ->
  sections, jours = {}, {}
  for _, section in ipairs(ordo.sections)
    sections[section.id] = section
    for _, jour in ipairs(section.days or {})
      jours[jour.key] = { jour: jour, section: section }
  return sections, jours

-- Pièces d'un jour : partie et incipit (en-tête « name: » du GABC).
M.pieces = (racine, jour) ->
  sqlite = require("lsqlite3")
  cache = require("gabc_cache")
  db = sqlite.open(M.chemin_donnee(racine, "cache/gregobase.sqlite"), sqlite.OPEN_READONLY)
  if not db
    M.refus("Les chants du modèle sont illisibles : recopiez le dossier de " .. "données d’origine, puis rechargez la page.", 500)
  prefixe = prefixe_cache(racine)
  r = {}
  for rang, partie in ipairs(jour.parts or {})
    if partie.id
      gabc = cache.read_gabc(db, partie.id, prefixe) or ""
      incipit = gabc\match("^name:%s*(.-)%s*;") or gabc\match("\nname:%s*(.-)%s*;")
      r[#r + 1] = { rang: rang, partie: partie.part, id: partie.id, incipit: incipit }
  db\close()
  return r

-- Chants du cache : recherche sur le titre (sans accents ni casse, æ = ae),
-- bornée à 50 ; rend nil si le cache du modèle est absent.
M.rechercher_chants = (racine, requete) ->
  chemin = M.chemin_donnee(racine, "cache/gregobase.sqlite")
  if not unix.stat(chemin)
    return nil
  sqlite = require("lsqlite3")
  cache = require("gabc_cache")
  db = sqlite.open(chemin, sqlite.OPEN_READONLY)
  if not db
    M.refus("Les chants du modèle sont illisibles : recopiez le dossier de " .. "données d’origine, puis rechargez la page.", 500)
  prefixe = prefixe_cache(racine)
  normaliser = require("scriptorium.web.documents").normaliser_recherche
  requete_normale = normaliser(requete)
  r = {}
  if requete_normale != ""
    mots = {}
    for mot in requete_normale\gmatch("%S+")
      mots[#mots + 1] = mot
    stmt = assert(db\prepare(
      "SELECT id, title, usage FROM chants WHERE title IS NOT NULL AND title <> '' " .. "ORDER BY title COLLATE NOCASE, id"))
    for row in stmt\nrows()
      if #r < 50
        titre = tostring(row.title or "")
        net = normaliser(titre)
        correspond = true
        for _, mot in ipairs(mots)
          if not net\find(mot, 1, true)
            correspond = false
            break
        if correspond
          genre = row.usage
          if genre == nil or genre == ""
            gabc = cache.read_gabc(db, row.id, prefixe)
            if gabc
              entete = gabc\match("^(.-)\n%%") or gabc
              office = entete\match("office%-part%s*:%s*([^;\n]*)")
              if office
                genre = office\match("^%s*(.-)%s*$")
          r[#r + 1] = { id: tostring(row.id), titre: titre, genre: genre or "" }
    stmt\finalize()
  db\close()
  return r

-- Chant du cache par identifiant, avec sa correction locale éventuelle
-- (gabc_cache.read_gabc) ; rend nil s'il est absent.
M.gabc_du_cache = (racine, id) ->
  chemin = M.chemin_donnee(racine, "cache/gregobase.sqlite")
  if not unix.stat(chemin)
    return nil
  sqlite = require("lsqlite3")
  cache = require("gabc_cache")
  db = sqlite.open(chemin, sqlite.OPEN_READONLY)
  if not db
    M.refus("Les chants du modèle sont illisibles : recopiez le dossier de " .. "données d’origine, puis rechargez la page.", 500)
  prefixe = prefixe_cache(racine)
  id_num = tonumber(id) or id
  trouve = false
  local titre, usage
  stmt = db\prepare("SELECT title, usage FROM chants WHERE id = ?")
  if stmt
    stmt\bind_values(id_num)
    for row in stmt\nrows()
      trouve = true
      titre = row.title
      usage = row.usage
    stmt\finalize()
  if not trouve
    db\close()
    return nil
  gabc, source = cache.read_gabc(db, id_num, prefixe)
  db\close()
  if not gabc or gabc\match("^%s*$")
    return nil
  return { gabc: gabc, source: source, titre: titre, usage: usage }

-- Documents -----------------------------------------------------------------

M.nom_valide = (nom) ->
  return type(nom) == "string" and #nom <= 64 and nom\match("^[a-z0-9-]+$") != nil

M.dossier = (racine, nom) ->
  if not M.nom_valide(nom)
    M.refus("nom de document refusé : revenez à l’accueil et ouvrez le document depuis la liste.")
  return racine .. "/documents/" .. nom

-- Les fichiers de places globales (.verrou-1…N) sont ignorés par nom_valide.
M.documents = (racine) ->
  r = {}
  dossier = unix.opendir(racine .. "/documents")
  if dossier
    for nom in dossier
      if M.nom_valide(nom) and unix.stat(racine .. "/documents/" .. nom .. "/reglages.json")
        r[#r + 1] = nom
  table.sort(r)
  return r

-- Supprime un dossier et son contenu, sans suivre les liens symboliques.
M.supprimer_dossier = (chemin) ->
  etat = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
  if not etat
    return
  mode = etat\mode()
  if unix.S_ISDIR(mode)
    dossier = unix.opendir(chemin)
    if dossier
      for nom in dossier
        if nom != "." and nom != ".."
          M.supprimer_dossier(chemin .. "/" .. nom)
    unix.rmdir(chemin)
  else
    unix.unlink(chemin)

creer_dossier = (chemin) ->
  if not unix.stat(chemin)
    assert(unix.makedirs(chemin))

-- Copie un dossier (fichiers et sous-dossiers) ; ignorer(relatif, est_dossier)
-- peut écarter une entrée.
M.copier_arbre = (source, cible, ignorer, relatif) ->
  relatif = relatif or ""
  etat = unix.stat(source, unix.AT_SYMLINK_NOFOLLOW)
  if not etat
    return
  mode = etat\mode()
  if unix.S_ISLNK(mode)
    reel = unix.stat(source)
    if not reel
      return
    mode = reel\mode()
  if unix.S_ISDIR(mode)
    if ignorer and ignorer(relatif, true)
      return
    creer_dossier(cible)
    dossier = unix.opendir(source)
    if not dossier
      return
    noms = {}
    for nom in dossier
      if nom != "." and nom != ".."
        noms[#noms + 1] = nom
    table.sort(noms)
    for _, nom in ipairs(noms)
      r = relatif == "" and nom or (relatif .. "/" .. nom)
      M.copier_arbre(source .. "/" .. nom, cible .. "/" .. nom, ignorer, r)
  elseif unix.S_ISREG(mode)
    if ignorer and ignorer(relatif, false)
      return
    creer_dossier(cible\match("^(.*)/[^/]*$") or ".")
    M.copier_atomique(source, cible)
    unix.chmod(cible, mode & 4095)

-- Sections que grave un profil quand rien n'est précisé (règle de livre).
M.sections_defaut = (ordo, profil) ->
  r = {}
  for _, section in ipairs(ordo.sections)
    if not section.optional or (section.id == "toni-communes" and (profil.sections or {}).toni_communes == true) then
      r[#r + 1] = section.id
  return r

-- Sections jointes d'office à des périodes : Kyriale et tons du Gloria Patri,
-- et les Toni communes si le profil les demande.
M.annexes_defaut = (ordo, profil) ->
  r = {}
  for _, id in ipairs(M.sections_defaut(ordo, profil))
    if id == "kyriale" or id == "toni-gloria-patri" or id == "toni-communes"
      r[#r + 1] = id
  return r

M.reglages = (racine, nom) ->
  texte = lire(M.dossier(racine, nom) .. "/reglages.json")
  if not texte
    M.refus("Le document « " .. nom .. " » n’existe pas ou a été mis à la corbeille : " .. "revenez à l’accueil.", 404)
  r = assert(DecodeJson(texte))
  for _, cle in ipairs({ "sections", "annexes", "periodes", "jours", "exclues", "options" })
    r[cle] = r[cle] or {}
  return r

M.enregistrer = (racine, nom, reglages) ->
  M.ecrire(M.dossier(racine, nom) .. "/reglages.json", assert(EncodeJson(reglages)))

-- Données nécessaires à un document à modèle, vérifiées avant de créer son
-- dossier ; un document libre n'en a pas besoin. Elles viennent du modèle de
-- document configuré dans le contexte web, ou du dossier de données temporaire
-- préparé par le dépôt.
M.verifier_donnees = (racine) ->
  depot = contexte.depot
  if not (depot and type(depot.donnees_requises) == "table")
    M.refus("Le document à modèle ne peut pas être composé : aucun modèle de document n’est configuré. Configurez un modèle de document (--modele ou la clé « modele » de scriptorium.json), ou choisissez un autre modèle.")
  absentes = {}
  for _, entree in ipairs(depot.donnees_requises)
    rel = type(entree) == "table" and entree.chemin or entree
    if not unix.stat(M.chemin_donnee(racine, rel))
      absentes[#absentes + 1] = rel
  if #absentes > 0
    M.refus("Le document à modèle ne peut pas être composé : données absentes (" .. table.concat(absentes, ", ") .. "). Copiez-les dans le dossier de données, ou choisissez un autre modèle.")

M.type = (reglages) ->
  return reglages.type == "libre" and "libre" or "modele"

-- Réglages de départ d'un document à modèle.
reglages_modele = (racine, choix, valeurs) ->
  ordo = M.ordo(racine)
  return {
    type: "modele",
    titre: choix.titre,
    profil: choix.profil,
    mode: choix.mode or "sections",
    sections: M.sections_defaut(ordo, valeurs),
    annexes: M.annexes_defaut(ordo, valeurs),
    periodes: {},
    jours: {},
    exclues: {},
    options: {},
  }

-- choix : genre (« modele » par défaut ou « libre »), profil et mode
-- (modele), source (libre), titre (facultatif).
M.creer = (racine, nom, choix) ->
  dossier = M.dossier(racine, nom)
  genre = choix.genre or "modele"
  if genre != "modele" and genre != "libre"
    M.refus("Ce genre de document n’existe pas : choisissez un modèle dans la liste.")
  local valeurs
  if genre == "modele"
    M.verifier_donnees(racine)
    valeurs = M.profil(racine, choix.profil)
  assert(unix.makedirs(racine .. "/documents"))
  if not unix.mkdir(dossier)
    M.refus("Le document « " .. nom .. " » existe déjà : choisissez un autre nom.", 409)
  if genre == "libre"
    reglages = { type: "libre", titre: choix.titre }
    e = M.editable(reglages)
    assert(unix.mkdir(dossier .. "/" .. e.dossier))
    M.enregistrer_editable(racine, nom, choix.source or modeles.exemple, reglages)
    M.enregistrer(racine, nom, reglages)
  else
    M.enregistrer(racine, nom, reglages_modele(racine, choix, valeurs))

-- Document éditable (document libre ou document à modèle créé) -------------

-- Dit où est le texte d'un document éditable : dossier, source, PDF. Un
-- document à modèle sans « cree » est encore en préparation : il n'a pas de texte
-- modifiable.
M.editable = (reglages) ->
  if M.type(reglages) == "libre"
    source = "document.sil"
    depot = reglages and reglages.depot
    if type(depot) == "table" and type(depot.source) == "string" and depot.source != ""
      source = depot.source
    pdf = source\gsub("%.[^.]+$", "") .. ".pdf"
    return { dossier: "libre", source: source, pdf: pdf }
  if reglages and reglages.cree == true
    return { dossier: "livre", source: "livre.sil", pdf: "livre.pdf" }

M.dossier_editable = (racine, nom, reglages) ->
  e = M.editable(reglages)
  if not e
    M.refus("Ce document à modèle est encore en préparation : créez-le d’abord.")
  return M.dossier(racine, nom) .. "/" .. e.dossier

-- Empreinte du texte enregistré (petit fichier à côté de reglages.json), et
-- de celui qui part à la gravure (etat.json) : pas de relecture du source à
-- chaque interrogation d'état.
M.empreinte = (source) ->
  return EncodeHex(Sha256(source))

M.fichier_empreinte = (racine, nom) ->
  return M.dossier(racine, nom) .. "/texte.sha256"

M.ecrire_empreinte = (racine, nom, empreinte) ->
  if empreinte
    M.ecrire(M.fichier_empreinte(racine, nom), empreinte .. "\n")

M.lire_empreinte = (racine, nom) ->
  texte = M.lire(M.fichier_empreinte(racine, nom))
  return texte and texte\match("^%x+") or nil

M.maj_empreinte = (racine, nom, reglages) ->
  e = M.editable(reglages)
  if e
    M.ecrire_empreinte(racine, nom, M.empreinte_editable(racine, nom, reglages))

-- Dossier des sorties d'un fragment : gravures/<chemin sous partes/ sans
-- .sil>/ dans le dossier éditable.
M.dossier_partie = (racine, nom, reglages, partie) ->
  return M.dossier_editable(racine, nom, reglages) .. "/gravures/" .. inclusions.chemin_gravure(partie)

-- Dossier de l'état, du journal et de l'aperçu : le document pour le maître,
-- le dossier gravures/… pour un fragment.
M.dossier_etat = (racine, nom, partie, reglages) ->
  if not partie or partie == ""
    return M.dossier(racine, nom)
  reglages = reglages or M.reglages(racine, nom)
  return M.dossier_partie(racine, nom, reglages, partie)

-- Valide le chemin d'un fragment/partition et vérifie qu'il existe.
M.valider_partie = (racine, nom, reglages, partie) ->
  if not partie or partie == ""
    return nil
  e = M.editable(reglages)
  if not e
    M.refus("Ce document n’a pas de texte à modifier.", 400)
  base = M.dossier_editable(racine, nom, reglages)
  ext = partie\match("(%.[^./]+)$")
  ok_ext = (ext == ".sil" or ext == ".gabc" or ext == ".ly")
  if partie == e.source or not ok_ext or not inclusions.chemin_valide(base, partie, nil, ext)
    M.refus("Chemin de fragment invalide : il doit être relatif au document, en segments " .. "de lettres, chiffres, points, tirets et soulignés sans point initial, finir par " .. ".sil, .gabc ou .ly et rester dans le dossier du document.", 400)
  etat = unix.stat(base .. "/" .. partie)
  if not etat or not unix.S_ISREG(etat\mode())
    M.refus("Ce fragment n’existe plus : « " .. partie .. " ». Revenez au livre en retirant " .. "« partie » de l’adresse, ou vérifiez que le fichier n’a pas été retiré ou renommé.", 404)
  return partie

M.lire_editable = (racine, nom, reglages, partie) ->
  e = M.editable(reglages)
  rel = partie or e.source
  return M.lire(M.dossier_editable(racine, nom, reglages) .. "/" .. rel) or ""

local chargeur

EXTENSIONS_FICHIERS = { [".gabc"]: "chant", [".ly"]: "partition" }

M.extension_fichier = (fichier) ->
  if type(fichier) != "string" then return nil
  ext = fichier\match("(%.[^./]+)$")
  if ext and EXTENSIONS_FICHIERS[ext] then return ext
  return nil

-- Valide un fichier source cité (gabc ou ly) d'un niveau. Rend la citation
-- trouvée ; 400 si invalide ou non cité, 404 s'il manque.
M.valider_fichier = (racine, nom, reglages, partie, fichier) ->
  if not fichier or fichier == ""
    return nil
  e = M.editable(reglages)
  if not e
    M.refus("Ce document n’a pas de texte à modifier.", 400)
  ext = M.extension_fichier(fichier)
  if not ext
    M.refus("Chemin de fichier invalide : extension attendue .gabc ou .ly.", 400)
  base = M.dossier_editable(racine, nom, reglages)
  if not inclusions.chemin_valide(base, fichier, nil, ext)
    nom_type = EXTENSIONS_FICHIERS[ext]
    M.refus("Chemin de " .. nom_type .. " invalide : il doit être relatif au document, en segments " .. "de lettres, chiffres, points, tirets et soulignés sans point initial, finir par " .. ext .. " et rester dans le dossier du document.", 400)
  source = M.lire_editable(racine, nom, reglages, partie)
  local trouve
  if ext == ".gabc"
    for _, piece in ipairs(inclusions.cantus_avec_gabcfile(source))
      if piece.source == fichier
        trouve = piece
        break
    if not trouve
      M.refus("Ce chant n’est pas cité par le niveau ouvert : ouvrez-le depuis le plan ou le texte.", 400)
  else
    for _, c in ipairs(inclusions.citations_ly(source))
      if c.source == fichier
        trouve = c
        break
    if not trouve
      M.refus("Cette partition n’est pas citée par le niveau ouvert : ouvrez-la depuis le plan ou le texte.", 400)
  etat = unix.stat(base .. "/" .. fichier)
  if not etat or not unix.S_ISREG(etat\mode())
    article = (ext == ".gabc") and "Ce chant" or "Cette partition"
    M.refus(article .. " n’existe plus : « " .. fichier .. " ». Revenez au niveau qui la cite.", 404)
  return trouve

-- Citations d'un fichier .gabc ou .ly dans tout le document (maître compris).
-- Rend une liste de { f: chemin_sil, l: ligne } ; le nombre s'en déduit.
M.citations_fichier = (racine, nom, reglages, fichier) ->
  e = M.editable(reglages)
  if not e or not fichier or fichier == ""
    return {}
  base = M.dossier_editable(racine, nom, reglages)
  lire_info = chargeur(base)
  analyse = inclusions.parcourir_inspecte(e.source, (rel) ->
    info = lire_info(rel)
    if not info
      return nil
    return info.inclusions
  )
  est_ly = fichier\match("%.ly$") != nil or fichier\match("%.ily$") != nil
  r = {}
  for _, rel in ipairs(analyse.ordre)
    info = lire_info(rel)
    if info
      if est_ly
        for _, c in ipairs(inclusions.citations_ly(info.contenu or ""))
          if c.source == fichier
            r[#r + 1] = { f: rel, l: c.ligne }
      else
        for _, piece in ipairs(inclusions.cantus_avec_gabcfile(info.contenu or ""))
          if piece.source == fichier
            r[#r + 1] = { f: rel, l: piece.ligne }
  return r

M.lire_fichier = (racine, nom, reglages, fichier) ->
  base = M.dossier_editable(racine, nom, reglages)
  return M.lire(base .. "/" .. fichier) or ""

M.enregistrer_fichier = (racine, nom, source, reglages, fichier, options) ->
  if #source > M.TAILLE_TEXTE_MAX
    M.refus("Le texte est trop long (1 Mo au plus) : répartissez-le en plusieurs documents.")
  brut = type(options) == "table" and options.brut == true
  sans_ecraser = type(options) == "table" and options.sans_ecraser == true
  if not brut
    source = source\gsub("\r\n", "\n")\gsub("\r", "\n")
  base = M.dossier_editable(racine, nom, reglages)
  chemin = base .. "/" .. fichier
  if sans_ecraser and unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
    return false
  ancien = M.lire(chemin)
  if ancien != nil and ancien != source
    pcall(versions.garder, base, fichier, ancien,
      type(options) == "table" and options.forcer == true)
  if sans_ecraser
    if not M.ecrire_exclusif(chemin, source)
      if unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
        return false
      M.refus("Écriture du fichier impossible : le dossier du document n’est pas inscriptible.", 500)
  else
    M.ecrire(chemin, source)
  M.maj_empreinte(racine, nom, reglages)
  return true

-- Redbean traite chaque connexion dans un processus fils : un cache Lua
-- n'est pas partagé d'une requête à l'autre. On lit donc chaque fichier une
-- seule fois par requête et l'on calcule empreintes et inclusions ensemble.
-- Charge les informations d'un fichier du dossier éditable, une seule fois
-- par appelant ; infos[rel] vaut false quand le fichier est absent ou hors du
-- dossier. Les dossiers parents sont résolus une fois (réels mis en cache) et
-- seuls les fichiers qui sont des liens symboliques sont résolus à leur tour.
-- Les GABC cités par les \cantus sont chargés de même, pour leur empreinte.
chargeur = (base) ->
  infos, gabcs = {}, {}
  reels = {}
  resoudre = (chemin) ->
    r = reels[chemin]
    if r == nil
      r = unix.realpath(chemin) or false
      reels[chemin] = r
    return r or nil
  racine_reelle = resoudre(base)
  local prefixe
  if racine_reelle
    prefixe = racine_reelle\sub(-1) == "/" and racine_reelle or (racine_reelle .. "/")
  dedans = (chemin_reel) ->
    return racine_reelle != nil and (chemin_reel == racine_reelle or chemin_reel\sub(1, #prefixe) == prefixe)
  autorise = (rel, extension) ->
    if not racine_reelle or not inclusions.chemin_relatif_valide(rel, extension) then
      return false
    parent = rel\match("^(.*)/[^/]+$") or ""
    chemin_parent = parent == "" and base or (base .. "/" .. parent)
    reel_parent = resoudre(chemin_parent)
    if reel_parent and not dedans(reel_parent)
      return false
    chemin = base .. "/" .. rel
    etat = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
    if not etat
      return false
    mode = etat\mode()
    if unix.S_ISLNK(mode)
      reel = resoudre(chemin)
      if not reel or not dedans(reel)
        return false
      etat = unix.stat(chemin)
      if not etat or not unix.S_ISREG(etat\mode())
        return false
    elseif not unix.S_ISREG(mode)
      return false
    return true
  lire_info = (rel) ->
    connu = infos[rel]
    if connu != nil
      return connu or nil
    if not autorise(rel, ".sil")
      infos[rel] = false
      return nil
    contenu = M.lire(base .. "/" .. rel)
    if contenu == nil
      infos[rel] = false
      return nil
    info = {
      contenu: contenu,
      sha: M.empreinte(contenu),
      inclusions: inclusions.lister(contenu),
      sources: inclusions.sources_cantus(contenu),
    }
    infos[rel] = info
    return info
  lire_gabc = (rel) ->
    connu = gabcs[rel]
    if connu != nil
      return connu or nil
    if not autorise(rel, ".gabc")
      gabcs[rel] = false
      return nil
    contenu = M.lire(base .. "/" .. rel)
    if contenu == nil
      gabcs[rel] = false
      return nil
    info = { sha: M.empreinte(contenu) }
    gabcs[rel] = info
    return info
  lys = {}
  lire_ly = (rel) ->
    connu = lys[rel]
    if connu != nil
      return connu or nil
    ext = rel\match("(%.[^./]+)$")
    if not (ext == ".ly" or ext == ".ily") or not autorise(rel, ext)
      lys[rel] = false
      return nil
    contenu = M.lire(base .. "/" .. rel)
    if contenu == nil
      lys[rel] = false
      return nil
    info = { sha: M.empreinte(contenu), contenu: contenu, includes: inclusions.includes_ly(contenu) }
    lys[rel] = info
    return info
  return lire_info, lire_gabc, lire_ly

-- L'aperçu est en retard quand l'empreinte actuelle diffère de celle que la
-- gravure a retenue (texte_sha256 dans etat.json).
M.est_perime = (empreinte, etat) ->
  return etat != nil and etat.texte_sha256 != nil and empreinte != etat.texte_sha256

normaliser_chemin_rel = (base, rel) ->
  chemin = (base != "" and (base .. "/" .. rel) or rel)
  parts = {}
  for seg in chemin\gmatch("[^/]+")
    if seg == ".."
      if #parts == 0
        return nil
      table.remove(parts)
    elseif seg != "." and seg != ""
      parts[#parts + 1] = seg
  return table.concat(parts, "/")

-- Empreinte d'un niveau : le fichier lui-même et tous les fragments qu'il
-- atteint ; pour une partie, le préambule du maître compte aussi. Sans
-- inclusion, c'est le SHA-256 du fichier seul.
M.empreinte_editable = (racine, nom, reglages, partie) ->
  e = M.editable(reglages)
  base = M.dossier_editable(racine, nom, reglages)
  depart = partie or e.source
  lire_info, lire_gabc, lire_ly = chargeur(base)
  hashs = {}
  local preambule
  if depart != e.source
    maitre = lire_info(e.source)
    if maitre
      preambule = inclusions.preamble(maitre.contenu)
  lire_texte = (rel) ->
    info = lire_info(rel)
    return info and info.contenu or nil
  collecter_ly = (rel, vus) ->
    info = lire_ly(rel)
    if not info or vus[rel]
      return
    vus[rel] = true
    hashs[rel] = info.sha
    dir = rel\match("^(.*)/[^/]+$") or ""
    for _, inc in ipairs(info.includes or {})
      cible = normaliser_chemin_rel(dir, inc)
      if cible and inclusions.chemin_valide(base, cible, nil, "." .. (cible\match("%.([^./]+)$") or ""))
        collecter_ly(cible, vus)
  if inclusions.est_partition_source(depart)
    info = depart\match("%.gabc$") and lire_gabc(depart) or lire_ly(depart)
    if info
      hashs[depart] = info.sha
    if depart\match("%.ly$")
      collecter_ly(depart, {})
    commande = inclusions.trouver_commande_partition(e.source, depart, lire_texte, M.type(reglages))
    morceaux = { preambule or "", "\0partition\0", depart, "\0", (hashs[depart] or ""), "\0cmd\0", (commande or "") }
    noms = {}
    for k in pairs(hashs)
      noms[#noms + 1] = k
    table.sort(noms)
    for _, k in ipairs(noms)
      if k != depart
        morceaux[#morceaux + 1] = "\0" .. k .. "\0" .. hashs[k]
    return M.empreinte(table.concat(morceaux))
  analyse = inclusions.parcourir_inspecte(depart, (rel) ->
    info = lire_info(rel)
    if not info
      return nil
    hashs[rel] = info.sha
    return info.inclusions
  )
  gabc = inclusions.ajouter_gabc(analyse, (rel) ->
    info = lire_info(rel)
    return info and info.sources or nil
  )
  for _, source in ipairs(gabc)
    info = lire_gabc(source)
    if info
      hashs[source] = info.sha
  ly_vus = {}
  for _, rel in ipairs(analyse.ordre)
    info = lire_info(rel)
    if info
      for _, src in ipairs(inclusions.sources_ly(info.contenu))
        collecter_ly(src, ly_vus)
  return inclusions.combiner(analyse, hashs, M.empreinte, preambule)

-- Arbre des \include depuis le maître, dans leur ordre : nœud { partie, titre,
-- enfants, _empreinte }, sans partie pour le maître ; manquant = true pour un
-- fragment absent ; un cycle s'arrête. Chaque fichier n'est lu qu'une fois
-- par requête et l'empreinte d'un nœud réutilise ces lectures.
M.arbre_document = (racine, nom, reglages, titre_racine) ->
  e = M.editable(reglages)
  if not e
    M.refus("Ce document n’a pas de texte à modifier : créez d’abord le document à modèle.")
  base = M.dossier_editable(racine, nom, reglages)
  lire_info, lire_gabc = chargeur(base)
  hashs = {}
  charger = (rel) ->
    info = lire_info(rel)
    if info
      hashs[rel] = info.sha
    return info
  charger_gabc = (sources) ->
    for _, source in ipairs(sources or {})
      info = lire_gabc(source)
      if info
        hashs[source] = info.sha
  maitre = charger(e.source)
  preambule = maitre and inclusions.preamble(maitre.contenu) or ""
  empreintes = {}
  empreinte_de = (rel, avec_preambule) ->
    cle = (avec_preambule and "p\0" or "m\0") .. rel
    valeur = empreintes[cle]
    if valeur == nil
      info = charger(rel)
      if not info
        return nil
      if #info.inclusions == 0
        gabc = info.sources or {}
        charger_gabc(gabc)
        valeur = inclusions.combiner_fichier(rel, info.sha, M.empreinte,
          avec_preambule and preambule or nil, gabc, hashs)
      else
        analyse = inclusions.parcourir_inspecte(rel, (r) ->
          courant = charger(r)
          if not courant
            return nil
          return courant.inclusions
        )
        gabc = inclusions.ajouter_gabc(analyse, (r) ->
          courant = charger(r)
          return courant and courant.sources or nil
        )
        charger_gabc(gabc)
        valeur = inclusions.combiner(analyse, hashs, M.empreinte,
          avec_preambule and preambule or nil)
      empreintes[cle] = valeur
    return valeur
  racine_noeud = { titre: titre_racine or "Livre", enfants: { [0]: false } }
  if not maitre
    return racine_noeud
  racine_noeud._empreinte = empreinte_de(e.source, false)
  racine_noeud.empreinte = maitre.sha
  pile = { [e.source]: true }
  ajouter = (parent, inc) ->
    rel = inc.chemin
    info = charger(rel)
    noeud = {
      partie: rel,
      ligne: inc.ligne,
      empreinte: info and info.sha or nil,
      jour: (info and inclusions.est_jour(info.contenu)) and true or nil,
      titre: inclusions.titre_niveau(info and info.contenu, inc.titre, rel),
      enfants: { [0]: false },
    }
    if not info
      noeud.manquant = true
    elseif pile[rel]
      -- Cycle : le nœud s'arrête là, sans enfants.
      noeud._empreinte = empreinte_de(rel, rel != e.source)
    else
      noeud._empreinte = empreinte_de(rel, rel != e.source)
      pile[rel] = true
      for _, suivante in ipairs(info.inclusions)
        ajouter(noeud, suivante)
      pile[rel] = nil
    parent.enfants[#parent.enfants + 1] = noeud
  for _, inc in ipairs(maitre.inclusions)
    ajouter(racine_noeud, inc)
  return racine_noeud

M.enregistrer_editable = (racine, nom, source, reglages, partie, options) ->
  if #source > M.TAILLE_TEXTE_MAX
    M.refus("Le texte est trop long (1 Mo au plus) : répartissez-le en plusieurs documents.")
  if not (type(options) == "table" and options.brut == true)
    source = source\gsub("\r\n", "\n")\gsub("\r", "\n")
  e = M.editable(reglages)
  rel = partie or e.source
  base = M.dossier_editable(racine, nom, reglages)
  chemin = base .. "/" .. rel
  ancien = M.lire(chemin)
  if ancien != nil and ancien != source
    pcall(versions.garder, base, rel, ancien,
      type(options) == "table" and options.forcer == true)
  M.ecrire(chemin, source)
  -- L'empreinte enregistrée est celle du maître (avec ses fragments atteints).
  M.maj_empreinte(racine, nom, reglages)

-- Répartition en parties -----------------------------------------------------
--
-- Regroupement facultatif des jours du temporel sous leur période : les
-- périodes (ordo/periodes.lua) n'ont aucune commande dans le texte, elles
-- sont fournies à l'algorithme générique comme une fonction de la clé du
-- jour à son titre. Même construction que le générateur : périodes de
-- découpage hors essais, bornes dans une même section, sans recouvrement ;
-- clé absente : le jour reste directement sous sa section.
regroupement_periodes = (racine, reglages) ->
  if M.type(reglages) == "libre"
    return nil
  ok, fabrique = pcall(() ->
    ordo = M.ordo(racine)
    periodes = M.periodes(racine)
    par_cle = {}
    for _, section in ipairs(ordo.sections or {})
      for rang, jour in ipairs(section.days or {})
        par_cle[jour.key] = { section: section, rang: rang }
    noms = {}
    for nom in pairs(periodes)
      noms[#noms + 1] = nom
    table.sort(noms)
    par_jour, section_periodes = {}, nil
    for _, nom in ipairs(noms)
      periode = periodes[nom]
      if type(periode) != "table" or not periode.debut or not periode.fin or not periode.titre then
        error("période " .. nom .. " : debut, fin et titre obligatoires")
      debut, fin = par_cle[periode.debut], par_cle[periode.fin]
      if not debut or not fin or debut.section != fin.section
        error("période " .. nom .. " : bornes inconnues ou dans deux sections")
      if section_periodes and section_periodes != debut.section
        error("périodes dans des sections différentes")
      section_periodes = debut.section
      if not periode.essai
        for rang = debut.rang, fin.rang
          cle = debut.section.days[rang].key
          if par_jour[cle]
            error("périodes de découpage recouvrantes : " .. cle)
          par_jour[cle] = periode.titre
    return (division, parent) ->
      if division.commande == "dies" and parent and parent.commande == "sectio" and division.clef then
        titre = par_jour[division.clef]
        if titre
          return { titre: titre }
      return nil
  )
  if ok
    return fabrique
  return nil

-- Met à jour les copies du programme dans le dossier d'un document à modèle
-- généré (packages/, grave, vendor/) depuis le modèle configuré, avec le code
-- de mise à jour du générateur. La gravure par Scriptorium lit le Lua de
-- l'exécutable, qui prime sur le dossier du document ; ces copies servent au
-- lanceur « grave » autonome du dossier, qui doit rester capable de graver les
-- parties nouvellement découpées.
maj_programme = (base) ->
  if not unix.stat(base .. "/grave") then
    return
  nom_paquet = inclusions.nom_paquet_document(base)
  if not nom_paquet then
    return
  modele = contexte.modele
  if type(modele) != "string" or modele == "" then
    return
  ok, module_depot = pcall(require, "scriptorium.depot")
  if not ok
    return
  ok_depot, d = pcall(module_depot, "", modele,
    { tolerer_donnees_absentes: true })
  if not ok_depot
    return
  for _, dossier in ipairs({ base .. "/packages/" .. nom_paquet,
    base .. "/packages/gabc", base .. "/vendor/gabc" }) do
    if not unix.stat(dossier)
      unix.makedirs(dossier)
  copie_ok, erreur = pcall(d.copier_programme, base)
  if not copie_ok
    M.refus("Mise à jour des copies du programme impossible (" .. tostring(erreur) .. ") : répartition abandonnée, le texte n’a pas été modifié.", 500)

-- Répartit le fichier ouvert (maître, ou fragment « partie ») en parties :
-- découpe du texte existant, contrôle par recomposition avant toute
-- écriture, fichiers préparés à part puis mis en place, fichier d'origine
-- remplacé en dernier et atomiquement (sa version précédente est gardée
-- par l'enregistrement). Un échec laisse le document tel qu'il était et ne
-- supprime aucun fichier de l'utilisateur. Rend le nombre de parties
-- créées. À appeler sous le verrou de gravure du document.
M.repartir = (racine, nom, reglages, partie) ->
  e = M.editable(reglages)
  if not e
    M.refus("Ce document à modèle est encore en préparation : créez-le d’abord.")
  base = M.dossier_editable(racine, nom, reglages)
  rel = partie or e.source
  texte = M.lire(base .. "/" .. rel)
  if texte == nil
    M.refus("Ce fichier n’existe plus : « " .. rel .. " ». Rechargez la page.", 404)
  resultat, erreur = repartir_module.repartir(texte, rel, {
    niveaux: repartir_module.NIVEAUX,
    regroupement: regroupement_periodes(racine, reglages),
    existe: (chemin) ->
      return unix.stat(base .. "/" .. chemin, unix.AT_SYMLINK_NOFOLLOW) != nil
    ,
  })
  if not resultat
    M.refus(erreur, 400)
  conforme, ecart = repartir_module.verifier(texte, resultat.maitre,
    resultat.fichiers, resultat.ajouts)
  if not conforme
    M.refus("Répartition abandonnée, le document n’a pas été modifié : le " .. "texte recomposé ne correspond pas à l’original (" .. tostring(ecart) .. ").", 400)
  if M.type(reglages) != "libre"
    maj_programme(base)
  tmp = base .. "/.repartir-" .. unix.getpid()
  if unix.stat(tmp, unix.AT_SYMLINK_NOFOLLOW)
    M.supprimer_dossier(tmp)
  dossiers_crees = {}
  dossiers_absents = (chemin) ->
    manquants = {}
    courant = chemin
    while #courant > #base and not unix.stat(courant)
      manquants[#manquants + 1] = courant
      parent = courant\match("^(.*)/[^/]+$")
      if not parent or parent == courant
        break
      courant = parent
    return manquants
  creer_dossiers = (chemin) ->
    manquants = dossiers_absents(chemin)
    for rang = #manquants, 1, -1
      dossiers_crees[#dossiers_crees + 1] = manquants[rang]
    if #manquants > 0
      assert(unix.makedirs(chemin))
  deplaces = {}
  tout_annuler = () ->
    for rang = #deplaces, 1, -1
      pcall(unix.unlink, base .. "/" .. deplaces[rang])
    M.supprimer_dossier(tmp)
    table.sort(dossiers_crees, (a, b) ->
      return #a > #b
    )
    for _, dossier in ipairs(dossiers_crees)
      pcall(unix.rmdir, dossier)
  abandon = (message, code) ->
    tout_annuler()
    M.refus(message, code)
  ok_atomique, erreur_atomique = pcall(() ->
    for _, fichier in ipairs(resultat.fichiers)
      cible = tmp .. "/" .. fichier.chemin
      creer_dossiers(cible\match("^(.*)/[^/]+$") or tmp)
      M.ecrire(cible, fichier.contenu)
      if M.lire(cible) != fichier.contenu
        error("fichier préparé illisible : " .. fichier.chemin, 0)
  )
  if not ok_atomique
    abandon("Préparation des parties impossible (" .. tostring(erreur_atomique) .. ") : répartition abandonnée, le document n’a pas été modifié.", 500)
  for _, fichier in ipairs(resultat.fichiers)
    destination = base .. "/" .. fichier.chemin
    if unix.stat(destination, unix.AT_SYMLINK_NOFOLLOW)
      abandon("Répartition abandonnée, le document n’a pas été modifié : un " .. "fichier existe déjà à l’emplacement prévu (« " .. fichier.chemin .. " »).", 409)
    creer_dossiers(destination\match("^(.*)/[^/]+$") or base)
    if not systeme.renommer(tmp .. "/" .. fichier.chemin, destination)
      abandon("Mise en place des parties impossible (« " .. fichier.chemin .. " ») : répartition abandonnée, le document n’a pas été modifié.", 500)
    deplaces[#deplaces + 1] = fichier.chemin
  ok_maitre, erreur_maitre = pcall(() ->
    M.enregistrer_editable(racine, nom, resultat.maitre, reglages, partie,
      { forcer: true, brut: true })
  )
  M.supprimer_dossier(tmp)
  if not ok_maitre
    tout_annuler()
    if type(erreur_maitre) == "table"
      M.refus(erreur_maitre.message, erreur_maitre.code)
    M.refus("Écriture du fichier réparti impossible (" .. tostring(erreur_maitre) .. ") : répartition abandonnée, le document n’a pas été modifié.", 500)
  return #resultat.fichiers

M.TAILLE_TEXTE_MAX = 1024 * 1024
M.TAILLE_FICHIER_MAX = 16 * 1024 * 1024

extensions = {}
for extension in ("sil gabc ly ily abc mei musicxml mxl mid midi mscz otf ttf " .. "png jpg jpeg gif webp pdf svg eps")\gmatch("%S+") do
  extensions[extension] = true

-- Fichiers écrits par le générateur ou le lanceur à la racine de livre/ :
-- réservés aux fichiers joints (jamais listés, ni remplacés ni supprimés).
reserves = {
  "document.sil", "document.pdf", "livre.sil", "livre.pdf", "livre.aux",
  "livre.aux.avant", "livre-rapport.tsv", "livre-sile.log", "sil.etat",
  "fonts.conf", "grave", "versions", "licences", "readme", ".document",
  "occurrences.tsv", "pieces-mesures.tsv", "pieces-mesures.tsv.avant",
  "pieces-pages.tsv", "pages.tsv", "pages.tsv.avant", "retournements.tsv",
  "retournements.tsv.avant", "frises.tsv", "titres.tsv",
  "largeur.tsv", "dernier-recours.tsv", "tournes.tsv", "tmp-gabc",
}
fichiers_reserves = {}
for _, nom in ipairs(reserves)
  fichiers_reserves[nom] = true

est_reserve = (bas, reglages) ->
  return true if fichiers_reserves[bas]
  if reglages
    e = M.editable(reglages)
    if e
      return true if bas == e.source\lower() or bas == e.pdf\lower()
      return true if bas == (e.pdf\lower() .. ".sync.json")
  return false

-- Répertoires internes (racine ou sous-dossier) jamais exposés comme joints.
repertoires_reserves = {
  ["versions"]: true, ["tmp-gabc"]: true, ["gravures"]: true,
  [".cache"]: true, [".home"]: true, [".tmp"]: true,
}

est_segment_joint = (segment) ->
  return false if type(segment) != "string" or segment == "" or #segment > 100
  return false if segment\sub(1, 1) == "."
  return false unless segment\match("^[A-Za-z0-9._-]+$")
  return false if repertoires_reserves[segment\lower()]
  return true

-- Chemin relatif de fichier joint : segments sûrs, pas de remontée, extension
-- connue, confiné par construction (et vérifié par realpath à l'usage).
M.chemin_joint_valide = (chemin, reglages) ->
  return false if type(chemin) != "string" or chemin == "" or #chemin > 4096
  return false if chemin\sub(1, 1) == "/" or chemin\find("\\", 1, true) or chemin\find("\0", 1, true)
  return false if chemin\find("//", 1, true) or chemin\sub(-1) == "/"
  segments = {}
  for segment in (chemin .. "/")\gmatch("(.-)/")
    return false unless est_segment_joint(segment)
    segments[#segments + 1] = segment
  return false if #segments == 0
  bas = segments[#segments]\lower()
  return false if est_reserve(bas, reglages)
  extension = bas\match("%.([a-z0-9]+)$")
  return extension != nil and extensions[extension] == true

M.verifier_chemin_joint = (chemin, reglages) ->
  if not M.chemin_joint_valide(chemin, reglages)
    M.refus("nom de fichier joint refusé : chemin relatif (sous-dossiers possibles), " .. "segments de lettres, chiffres, point, tiret et souligné sans point initial, " .. "extension connue (png, jpg, pdf, gabc, ly…). " .. "Renommez le fichier sur votre ordinateur, puis envoyez-le de nouveau.")
  return chemin

-- Compatibilité : nom plat historique (sans sous-dossier).
M.nom_fichier_valide = (nom) ->
  return M.chemin_joint_valide(nom) and not nom\find("/", 1, true)

M.verifier_nom_fichier = (nom) ->
  M.verifier_chemin_joint(nom)
  return nom

confine_dans = (base, chemin) ->
  reel = unix.realpath and unix.realpath(chemin)
  base_reel = unix.realpath and unix.realpath(base)
  return true unless reel and base_reel
  prefixe = base_reel .. "/"
  return reel == base_reel or reel\sub(1, #prefixe) == prefixe

lister_fichiers = (base, prefixe, r, reglages) ->
  dossier = unix.opendir(base)
  return unless dossier
  for nom in dossier
    continue if nom == "." or nom == ".."
    chemin = base .. "/" .. nom
    etat = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
    continue unless etat
    rel = prefixe == "" and nom or (prefixe .. "/" .. nom)
    if unix.S_ISDIR(etat\mode())
      continue if nom\sub(1, 1) == "." or repertoires_reserves[nom\lower()]
      lister_fichiers(chemin, rel, r, reglages)
    elseif unix.S_ISREG(etat\mode())
      r[#r + 1] = rel if M.chemin_joint_valide(rel, reglages)

M.fichiers = (racine, nom, reglages) ->
  r = {}
  lister_fichiers(M.dossier_editable(racine, nom, reglages), "", r, reglages)
  table.sort(r)
  return r

M.ajouter_fichier = (racine, nom, fichier, contenu, reglages) ->
  M.verifier_chemin_joint(fichier, reglages)
  if #contenu > M.TAILLE_FICHIER_MAX
    mo = math.floor(M.TAILLE_FICHIER_MAX / (1024 * 1024))
    M.refus(("Ce fichier est trop volumineux (%d Mo au plus) : réduisez-le, puis " .. "envoyez-le de nouveau.")\format(mo))
  base = M.dossier_editable(racine, nom, reglages)
  dir = fichier\match("^(.*)/[^/]+$")
  if dir
    assert(unix.makedirs(base .. "/" .. dir))
    if not confine_dans(base, base .. "/" .. dir)
      M.refus("Chemin de fichier joint refusé.", 400)
  chemin = base .. "/" .. fichier
  if not confine_dans(base, dir and (base .. "/" .. dir) or base)
    M.refus("Chemin de fichier joint refusé.", 400)
  M.ecrire(chemin, contenu)

M.lire_joint = (racine, nom, fichier, reglages) ->
  M.verifier_chemin_joint(fichier, reglages)
  base = M.dossier_editable(racine, nom, reglages)
  chemin = base .. "/" .. fichier
  etat = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
  if not etat or not unix.S_ISREG(etat\mode())
    M.refus("Le fichier joint « " .. fichier .. " » n’est plus là : rechargez la page.", 404)
  if not confine_dans(base, chemin)
    M.refus("Chemin de fichier joint refusé.", 400)
  return chemin

M.supprimer_fichier = (racine, nom, fichier, reglages) ->
  M.verifier_chemin_joint(fichier, reglages)
  base = M.dossier_editable(racine, nom, reglages)
  chemin = base .. "/" .. fichier
  etat = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
  if not etat or not unix.S_ISREG(etat\mode())
    M.refus("Le fichier joint « " .. fichier .. " » n’est plus là : rechargez la page.", 404)
  assert(unix.unlink(chemin))
  dir = fichier\match("^(.*)/[^/]+$")
  while dir
    ok = unix.rmdir(base .. "/" .. dir)
    break unless ok
    dir = dir\match("^(.*)/[^/]+$")

-- Familles de polices qu'aura le document : fichiers joints, puis
-- <données>/polices/ (un même nom de fichier l'emporte sur l'exécutable) et
-- polices de l'exécutable.
M.polices = (racine, nom, reglages) ->
  fontes = require("scriptorium.fontes")
  return fontes.familles_choisies({
    M.dossier_editable(racine, nom, reglages),
    racine .. "/polices",
  })

-- Copie dans <document éditable>/fonts/ les polices retenues par la règle
-- unique : fichiers joints, puis <données>/polices/, les polices de
-- l'exécutable servant de repli par nom de fichier. Écriture atomique et
-- idempotente, sans effacement : plusieurs gravures du même document peuvent
-- relire fonts/ en parallèle sans jamais y voir un dossier vide ou une police
-- tronquée ; une police retirée plus tard n'est pas nettoyée, mais n'est plus
-- demandée par la règle unique.
M.preparer_polices = (racine, nom, reglages) ->
  ed = M.dossier_editable(racine, nom, reglages)
  fonts = ed .. "/fonts"
  fontes = require("scriptorium.fontes")
  assert(unix.makedirs(fonts))
  for _, police in ipairs(fontes.choisir({ ed, racine .. "/polices" }))
    contenu = M.lire(police.chemin)
    if contenu
      M.ecrire(fonts .. "/" .. police.nom, contenu)

M.pdf = (racine, nom, reglages, partie) ->
  reglages = reglages or M.reglages(racine, nom)
  e = M.editable(reglages)
  if not e
    return nil
  if partie and partie != ""
    return M.dossier_partie(racine, nom, reglages, partie) .. "/" .. inclusions.nom_partie(partie) .. ".pdf"
  return M.dossier(racine, nom) .. "/" .. e.dossier .. "/" .. e.pdf

-- Dernier PDF réussi, copié à part pour rester affichable pendant une gravure.
M.apercu_pdf = (racine, nom, partie, reglages) ->
  if partie and partie != ""
    reglages = reglages or M.reglages(racine, nom)
    return M.dossier_partie(racine, nom, reglages, partie) .. "/dernier.pdf"
  return M.dossier(racine, nom) .. "/dernier.pdf"

-- Fil d'Ariane du maître jusqu'à un fragment : le titre de chaque niveau est
-- celui que son fichier déclare (\sectio ou \dies), sinon le commentaire de
-- l'\include qui l'appelle, sinon le nom court du fichier.
M.fil_ariane = (racine, nom, reglages, partie) ->
  e = M.editable(reglages)
  if not e
    return {}
  base = M.dossier_editable(racine, nom, reglages)
  titre_document = reglages.titre or nom
  if not partie or partie == ""
    return { { partie: nil, titre: titre_document } }
  contenus = {}
  contenu_de = (chemin) ->
    if contenus[chemin] == nil
      contenus[chemin] = M.lire(base .. "/" .. chemin) or false
    return contenus[chemin] or nil
  vus = { [e.source]: true }
  chercher = (chemin, cible) ->
    contenu = contenu_de(chemin)
    if not contenu
      return nil
    for _, inc in ipairs(inclusions.lister(contenu))
      if inc.chemin == cible
        return { { partie: inc.chemin,
          titre: inclusions.titre_niveau(contenu_de(inc.chemin), inc.titre, inc.chemin) } }
      if not vus[inc.chemin]
        vus[inc.chemin] = true
        reste = chercher(inc.chemin, cible)
        if reste
          table.insert(reste, 1, { partie: inc.chemin,
            titre: inclusions.titre_niveau(contenu_de(inc.chemin), inc.titre, inc.chemin) })
          return reste
    return nil
  suite = chercher(e.source, partie)
  if not suite
    suite = { { partie: partie,
      titre: inclusions.titre_niveau(contenu_de(partie), nil, partie) } }
  table.insert(suite, 1, { partie: nil, titre: titre_document })
  return suite

-- Réglages de mise en page ----------------------------------------------------

M.formats = {
  { "A3", 297, 420 }, { "A4", 210, 297 }, { "B5", 176, 250 }, { "A5", 148, 210 }, { "B6", 125, 176 },
}

-- Champs numériques : bornes et libellé ; une valeur vide laisse le profil.
M.champs = {
  { nom: "largeur", min: 90, max: 420, libelle: "Largeur de la page (mm, format « autre »)" },
  { nom: "hauteur", min: 120, max: 600, libelle: "Hauteur de la page (mm, format « autre »)" },
  { nom: "haut", min: 5, max: 60, libelle: "Marge du haut (mm)" },
  { nom: "bas", min: 5, max: 60, libelle: "Marge du bas (mm)" },
  { nom: "gauche", min: 5, max: 60, libelle: "Marge de gauche (mm)" },
  { nom: "droite", min: 5, max: 60, libelle: "Marge de droite (mm)" },
  { nom: "corps", min: 7, max: 36, libelle: "Taille des caractères (points) ; les titres suivent" },
  { nom: "notation", min: 50, max: 150, libelle: "Taille des notes et des paroles chantées (%, 100 = habituelle)" },
}

nombre = (texte, champ) ->
  t = texte\gsub(",", ".")
  n = (t\match("^%d+$") or t\match("^%d+%.%d+$")) and tonumber(t)
  if not n or n < champ.min or n > champ.max
    M.refus(("%s : nombre de %d à %d attendu. Corrigez la valeur ou laissez le champ vide.")\format(champ.libelle, champ.min, champ.max))
  return n

-- Largeur et hauteur du format demandé, ou celles du profil.
M.format = (options, profil) ->
  if options.format == "libre"
    return options.largeur or profil.format.width, options.hauteur or profil.format.height
  for _, f in ipairs(M.formats)
    if f[1] == options.format
      return f[2], f[3]
  return profil.format.width, profil.format.height

-- valeurs : textes reçus, par nom. Rend les options à conserver.
M.options = (valeurs, profil) ->
  r = {}
  format = valeurs.format or ""
  if format != ""
    connu = format == "libre"
    for _, f in ipairs(M.formats)
      connu = connu or f[1] == format
    if not connu
      M.refus("Ce format de page n’existe pas : choisissez-en un dans la liste.")
    r.format = format
  for _, champ in ipairs(M.champs)
    v = valeurs[champ.nom]
    if v and v != ""
      r[champ.nom] = nombre(v, champ)
  if r.format != "libre"
    r.largeur, r.hauteur = nil, nil
  m = profil.margins
  l, h = M.format(r, profil)
  if l - (r.gauche or m.left) - (r.droite or m.right) < 70
    M.refus("La page est trop étroite : il reste moins de 70 mm de largeur entre les " .. "marges. Réduisez les marges ou prenez un format plus grand.")
  if h - (r.haut or m.top) - (r.bas or m.bottom) < 90
    M.refus("La page est trop basse : il reste moins de 90 mm de hauteur entre les " .. "marges. Réduisez les marges ou prenez un format plus grand.")
  return r

-- Réglages de livre.ecrire (sections, jours, periode) pour ce choix.
M.selection = (ordo, reglages) ->
  _, jours = M.index(ordo)
  liste = (t) ->
    return table.concat(t, ",")
  if reglages.mode == "jours"
    if #reglages.jours == 0
      M.refus("Rien à composer : aucun jour choisi. Cochez au moins un jour, puis recommencez.")
    -- Les sections des jours choisis, optionnelles comprises.
    vues, sections = {}, {}
    for _, cle in ipairs(reglages.jours)
      j = jours[cle] or M.refus("Le jour « " .. cle .. " » n’est plus dans le modèle : " .. "décochez-le, puis recommencez.")
      if not vues[j.section.id]
        vues[j.section.id] = true
        sections[#sections + 1] = j.section.id
    return { sections: liste(sections), jours: liste(reglages.jours) }
  elseif reglages.mode == "periodes"
    if #reglages.periodes == 0
      M.refus("Rien à composer : aucune période choisie. Cochez au moins une période.")
    sections = { M.TEMPS }
    for _, id in ipairs(reglages.annexes)
      if id != M.TEMPS
        sections[#sections + 1] = id
    return {
      periode: liste(reglages.periodes),
      sections: #sections > 1 and liste(sections) or nil,
    }
  if #reglages.sections == 0
    M.refus("Rien à composer : aucune section choisie. Cochez au moins une partie du livre.")
  return { sections: liste(reglages.sections) }

return M
