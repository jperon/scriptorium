-- Gestion des documents depuis l'accueil : titres, identifiants de dossier,
-- liste, renommer, dupliquer, mettre à la corbeille. Rien n'est jamais effacé.

systeme = require("scriptorium.systeme")
donnees = require("scriptorium.web.donnees")

M = {}

TITRE_MAX = 100

-- Lettres latines accentuées et ligatures, ramenées à l'ASCII.
sans_accent = require("scriptorium.web.accents").par_caractere

-- Titre reçu : une ligne, 100 caractères au plus, espaces de bord ôtées.
M.titre_valide = (titre) ->
  titre = (titre or "")\match("^%s*(.-)%s*$")
  longueur = utf8.len(titre)
  if titre == ""
    donnees.refus("Il manque un titre : donnez un nom à votre document.")
  if not longueur or titre\find("%c")
    donnees.refus("Ce titre ne peut pas être lu : écrivez-le sur une seule ligne.")
  if longueur > TITRE_MAX
    donnees.refus("Ce titre est trop long : raccourcissez-le à 100 caractères au plus.")
  return titre

-- Forme de recherche sans accents ni casse, æ ramené à ae (et œ à oe).
M.normaliser_recherche = (texte) ->
  r = {}
  for c in tostring(texte or "")\gmatch(utf8.charpattern)
    point = utf8.codepoint(c)
    if point < 0x300 or point > 0x36F
      base = sans_accent[c]
      if base
        r[#r + 1] = base
      elseif point < 128
        r[#r + 1] = c\lower()
      else
        r[#r + 1] = c
  return (table.concat(r)\gsub("%s+", " ")\match("^%s*(.-)%s*$"))

-- Identifiant de dossier déduit du titre ; 60 caractères pour laisser la
-- place d'un suffixe « -2 ».
M.identifiant = (titre, repli) ->
  simple = titre\gsub(utf8.charpattern, (c) ->
    point = utf8.codepoint(c)
    if point >= 0x300 and point <= 0x36F
      return "" -- accent combiné (forme décomposée)
    return sans_accent[c] or (point < 128 and c\lower() or "-")
  )
  simple = simple\gsub("[^a-z0-9]+", "-")\gsub("^%-+", "")
  simple = simple\sub(1, 60)\gsub("%-+$", "")
  if simple == ""
    return repli or "document"
  return simple

M.titre = (reglages, nom) ->
  return reglages.titre or nom

-- Crée un document sous le premier identifiant libre pour ce titre.
M.creer = (racine, choix) ->
  base = M.identifiant(choix.titre)
  for rang = 1, 1000
    nom = rang == 1 and base or (base .. "-" .. rang)
    if not unix.stat(donnees.dossier(racine, nom))
      ok, erreur = pcall(donnees.creer, racine, nom, choix)
      if ok
        return nom
      elseif type(erreur) != "table" or erreur.code != 409
        error(erreur, 0)
  donnees.refus("Trop de documents portent ce titre : choisissez-en un autre.", 409)

-- Date de la dernière modification de ce qu'écrit l'utilisateur (ni PDF, ni
-- journal), en secondes.
modifie = (racine, nom, reglages) ->
  dossier = donnees.dossier(racine, nom)
  recent = 0
  voir = (chemin) ->
    etat = unix.stat(chemin)
    if etat
      s, ns = etat\mtim()
      recent = math.max(recent, s + (ns or 0) / 1e9)
  voir(dossier .. "/reglages.json")
  e = donnees.editable(reglages)
  if e
    voir(dossier .. "/" .. e.dossier .. "/" .. e.source)
  return recent

mois = { "janvier", "février", "mars", "avril", "mai", "juin", "juillet",
  "août", "septembre", "octobre", "novembre", "décembre" }

M.date = (secondes) ->
  d = os.date("*t", math.floor(secondes))
  return ("%s %s %d à %d h %02d")\format(d.day == 1 and "1er" or d.day, mois[d.month],
    d.year, d.hour, d.min)

-- Tous les documents, les plus récemment modifiés d'abord.
M.liste = (racine) ->
  r = {}
  for _, nom in ipairs(donnees.documents(racine))
    reglages = donnees.reglages(racine, nom)
    r[#r + 1] = { nom: nom, titre: M.titre(reglages, nom), type: donnees.type(reglages),
      editable: donnees.editable(reglages) != nil, profil: reglages.profil,
      modifie: modifie(racine, nom, reglages) }
  table.sort(r, (a, b) ->
    if a.modifie != b.modifie
      return a.modifie > b.modifie
    return a.nom < b.nom
  )
  return r

M.renommer = (racine, nom, titre) ->
  reglages = donnees.reglages(racine, nom)
  reglages.titre = M.titre_valide(titre)
  donnees.enregistrer(racine, nom, reglages)

titre_copie = (titre) ->
  suffixe = " (copie)"
  place = TITRE_MAX - #suffixe
  if utf8.len(titre) > place
    titre = titre\sub(1, utf8.offset(titre, place + 1) - 1)
  return titre .. suffixe

-- Crée un dossier de document sous le premier identifiant libre pour ce titre.
dossier_libre_pour = (racine, titre) ->
  base = M.identifiant(titre)
  copie, rang = base, 1
  assert(unix.makedirs(racine .. "/documents"))
  while not unix.mkdir(donnees.dossier(racine, copie))
    rang = rang + 1
    if rang > 1000
      donnees.refus("Trop de copies de ce document : renommez-en quelques-unes.", 409)
    copie = base .. "-" .. rang
  return copie

-- Copie réglages, source et fichiers joints ; jamais PDF ni gravure. Un
-- document à modèle créé copie tout livre/ sauf son PDF, son journal et tmp-gabc.
-- Un document suivi est dupliqué en document libre ordinaire (sans .git ni
-- table depot), en gardant la bonne source.
M.dupliquer = (racine, nom) ->
  original = donnees.reglages(racine, nom)
  reglages = {}
  for k, v in pairs(original)
    reglages[k] = v
  reglages.titre = titre_copie(M.titre(reglages, nom))
  if donnees.type(reglages) == "libre" and type(reglages.depot) == "table"
    reglages.depot = nil
  copie = dossier_libre_pour(racine, reglages.titre)
  e_original = donnees.editable(original)
  e_copie = donnees.editable(reglages)
  if e_original and e_copie
    source = donnees.dossier(racine, nom) .. "/" .. e_original.dossier
    cible = donnees.dossier(racine, copie) .. "/" .. e_copie.dossier
    if donnees.type(original) == "libre"
      assert(unix.mkdir(cible))
      fichiers = donnees.fichiers(racine, nom, original)
      fichiers[#fichiers + 1] = e_original.source
      deja = { [e_original.source]: true }
      for _, fichier in ipairs(fichiers)
        continue if deja[fichier] and fichier != e_original.source
        deja[fichier] = true
        chemin = source .. "/" .. fichier
        if unix.stat(chemin)
          dir = fichier\match("^(.*)/[^/]+$")
          if dir
            assert(unix.makedirs(cible .. "/" .. dir))
          donnees.copier_atomique(chemin, cible .. "/" .. fichier)
      if e_copie.source != e_original.source
        src = cible .. "/" .. e_original.source
        dst = cible .. "/" .. e_copie.source
        if unix.stat(src) and not unix.stat(dst)
          assert(systeme.renommer(src, dst))
    else
      ignorer = (relatif, est_dossier) ->
        if relatif == ""
          return false
        if est_dossier
          return relatif == "tmp-gabc" or relatif == "gravures" or relatif == ".cache" or relatif == ".home" or relatif == ".tmp" or relatif == "versions"
        racine_relatif = not relatif\find("/", 1, true)
        if racine_relatif and (relatif == e_original.pdf or relatif == "livre-sile.log")
          return true
        return relatif\match("%.log$") != nil
      donnees.copier_arbre(source, cible, ignorer)
    empreinte = donnees.lire_empreinte(racine, nom)
    if empreinte
      if e_copie.source != e_original.source
        contenu = donnees.lire(cible .. "/" .. e_copie.source)
        if contenu
          donnees.ecrire_empreinte(racine, copie, donnees.empreinte(contenu))
      else
        donnees.ecrire_empreinte(racine, copie, empreinte)
  -- En dernier : un document n'apparaît qu'avec ses réglages.
  donnees.enregistrer(racine, copie, reglages)
  return copie

-- Crée un autre document, en préparation, avec les choix d'un document à modèle créé.
M.refaire = (racine, nom) ->
  reglages = donnees.reglages(racine, nom)
  if donnees.type(reglages) != "modele" or not reglages.cree
    donnees.refus("Seul un document à modèle créé peut être refait avec les mêmes choix.")
  choix = {}
  for cle, valeur in pairs(reglages)
    choix[cle] = valeur
  choix.titre = titre_copie(M.titre(reglages, nom))
  choix.cree = nil
  choix.graver_auto = nil
  copie = dossier_libre_pour(racine, choix.titre)
  donnees.enregistrer(racine, copie, choix)
  return copie

-- Déplace le dossier dans <données>/corbeille/ ; rend son nom là-bas.
M.jeter = (racine, nom) ->
  donnees.reglages(racine, nom)
  corbeille = racine .. "/corbeille"
  assert(unix.makedirs(corbeille))
  base = nom .. "-" .. os.date("%Y%m%d-%H%M%S")
  cible, rang = base, 1
  while unix.stat(corbeille .. "/" .. cible)
    rang = rang + 1
    cible = base .. "-" .. rang
  assert(systeme.renommer(donnees.dossier(racine, nom), corbeille .. "/" .. cible))
  return cible

-- Chemin d'un document jeté, si ce nom désigne bien un dossier de la corbeille.
M.jete = (racine, cible) ->
  if cible and cible\match("^[a-z0-9-]+$") and unix.stat(racine .. "/corbeille/" .. cible)
    return racine .. "/corbeille/" .. cible

return M
