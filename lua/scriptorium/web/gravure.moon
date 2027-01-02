-- Gravure en arrière-plan d'un document web, du maître ou d'un fragment
-- (partie).
--
-- lancer() (dans un processus du serveur) détache un processus à lui (double
-- fork, nouvelle session) qui relance l'exécutable ; superviser() (ce
-- processus) écrit le document puis le grave dans un fils, et arrête tout sur
-- demande (fichier « arreter ») ou quand le serveur disparaît.
--
-- Verrous fcntl : <données>/documents/.verrou-1…N (N places globales, prises
-- en écriture exclusive par autant de gravures) et <document>/.verrou (lecture
-- partagée pour chaque gravure, écriture exclusive pour M.exclusivement : les
-- modifications excluent toutes les gravures du document, qui ne s'excluent
-- pas entre elles). Chaque gravure tient en outre son verrou propre
-- <cible>/.verrou-gravure et son fichier « arreter » dans son dossier d'état
-- (cible) : un état « en cours » sans ce verrou est celui d'une gravure
-- interrompue. Pour un fragment, état, journal, verrou et arrêt sont dans
-- <document>/<livre|libre>/gravures/…/ ; les sorties du maître et des autres
-- fragments ne sont pas touchées.

systeme = require "scriptorium.systeme"
contexte = require "scriptorium.web.contexte"
donnees = require "scriptorium.web.donnees"
diagnostiquer = require "scriptorium.web.diagnostic"
inclusions = require "scriptorium.inclusions"
lfs = require "lfs"
processus = require "scriptorium.processus"

M = {}

verrous = {}

verrouiller = (chemin, genre) ->
  fd = assert(unix.open(chemin, unix.O_RDWR | unix.O_CREAT, 420))
  if unix.fcntl(fd, unix.F_SETLK, genre or unix.F_WRLCK)
    return fd
  unix.close(fd)
  nil

verrouille = (chemin, genre) ->
  fd = unix.open(chemin, unix.O_RDWR)
  if not fd
    return false
  genre = unix.fcntl(fd, unix.F_GETLK, genre or unix.F_WRLCK)
  unix.close(fd)
  return genre ~= nil and genre ~= unix.F_UNLCK

places = () ->
  contexte.gravures or 3

NOMBRES = { [1]: "Une", [2]: "Deux", [3]: "Trois", [4]: "Quatre", [5]: "Cinq",
  [6]: "Six", [7]: "Sept", [8]: "Huit", [9]: "Neuf", [10]: "Dix" }

message_plein = (n) ->
  mot = NOMBRES[n] or tostring(n)
  if n == 1
    return mot .. " gravure est déjà en cours : attendez qu’elle finisse ou arrêtez-la, puis recommencez."
  mot .. " gravures sont déjà en cours : attendez qu’elles finissent ou arrêtez-les, puis recommencez."

places_libres = (racine, n) ->
  for i = 1, n
    if not verrouille(racine .. "/documents/.verrou-" .. i)
      return true
  false

noter = (dossier, etat) ->
  donnees.ecrire(dossier .. "/etat.json", assert(EncodeJson(etat)))

normaliser_partie = (partie) ->
  if partie == nil or partie == ""
    return nil
  partie

environnement_sile = ->
  r = {}
  for _, ligne in ipairs(unix.environ())
    nom = ligne\match("^([^=]*)=")
    if nom != "SCRIPTORIUM_VERROU_FD" and nom != "SCRIPTORIUM_PLACE"
      r[#r + 1] = ligne
  r

dossier_cible = (racine, nom, partie, reglages) ->
  return donnees.dossier_etat(racine, nom, partie, reglages)

-- Contenu brut d'etat.json dans un dossier d'état (sans verrou ni journal).
M.etat_fichier = (dossier) ->
  texte = donnees.lire(dossier .. "/etat.json")
  texte and DecodeJson(texte) or { etat: "jamais" }

-- État d'un document (ou d'un fragment) : { etat = "jamais" | "en-cours" |
-- "fini" | "echec" | "arrete" | "interrompu", phase, passe, page, message }.
M.etat = (racine, nom, partie) ->
  partie = normaliser_partie(partie)
  local reglages
  if partie
    reglages = donnees.reglages(racine, nom)
  dossier = dossier_cible(racine, nom, partie, reglages)
  -- Le verrou propre à cette cible d'abord : un superviseur note son état
  -- avant de le lâcher ; sans verrou, la gravure a été interrompue.
  actif = verrouille(dossier .. "/.verrou-gravure")
  etat = M.etat_fichier(dossier)
  if etat.etat == "en-cours" and not actif
    etat.etat = "interrompu"
  journal = unix.open(dossier .. "/gravure.log", unix.O_RDONLY)
  if journal
    taille = unix.fstat(journal)\size()
    fin = unix.read(journal, 4000, math.max(0, taille - 4000)) or ""
    unix.close(journal)
    etat.journal = fin
    if etat.etat == "en-cours" and etat.phase == "gravure"
      for page in fin\gmatch("%[(%d+)%]")
        etat.page = tonumber(page)
  return etat

-- Vrai si au moins une gravure (maître ou fragment) tient le verrou partagé du
-- document.
M.en_cours = (racine, nom) ->
  return verrouille(donnees.dossier(racine, nom) .. "/.verrou")

-- Dossiers d'état des gravures actives d'un document (maître et fragments).
gravures_actives = (racine, nom, reglages) ->
  dossier = donnees.dossier(racine, nom)
  reglages = reglages or donnees.reglages(racine, nom)
  r = {}
  if verrouille(dossier .. "/.verrou-gravure")
    r[#r + 1] = dossier
  e = donnees.editable(reglages)
  if e
    parcourir = (chemin) ->
      d = unix.opendir(chemin)
      return unless d
      for entree in d
        continue if entree == "." or entree == ".."
        p = chemin .. "/" .. entree
        st = unix.stat(p, unix.AT_SYMLINK_NOFOLLOW)
        continue unless st and unix.S_ISDIR(st\mode())
        if verrouille(p .. "/.verrou-gravure")
          r[#r + 1] = p
        parcourir(p)
    parcourir(dossier .. "/" .. e.dossier .. "/gravures")
  r

M.gravures_actives = gravures_actives

-- « arreter » dans le dossier d'état de la seule cible demandée.
M.arreter = (racine, nom, partie) ->
  reglages = donnees.reglages(racine, nom)
  cible = dossier_cible(racine, nom, partie, reglages)
  donnees.ecrire(cible .. "/arreter", "")

-- Arrête toutes les gravures actives du document (maître et fragments).
M.arreter_tout = (racine, nom) ->
  reglages = donnees.reglages(racine, nom)
  for _, cible in ipairs(gravures_actives(racine, nom, reglages))
    donnees.ecrire(cible .. "/arreter", "")

-- Exécute « action » en tenant le verrou du document en écriture : aucune
-- gravure (maître ou fragment) ne peut être en cours ni démarrer pendant ce
-- temps.
M.exclusivement = (racine, nom, action) ->
  fd = verrouiller(donnees.dossier(racine, nom) .. "/.verrou", unix.F_WRLCK)
  if not fd
    donnees.refus("Ce document est en cours de gravure : attendez la fin des " ..
      "gravures ou arrêtez-les, puis recommencez.", 409)
  resultats = table.pack(pcall(action))
  unix.close(fd)
  if not resultats[1]
    error(resultats[2], 0)
  return table.unpack(resultats, 2, resultats.n)

-- Écrit le dossier de document d'un document à modèle avec la commande « document »,
-- dans un dossier temporaire voisin, puis le renomme en <document>/livre.
-- Rend true, ou false et un message clair. À appeler sous exclusivement().
M.creer_document = (racine, nom, reglages) ->
  dossier = donnees.dossier(racine, nom)
  tmp = dossier .. "/livre.tmp-" .. unix.getpid()
  donnees.supprimer_dossier(tmp)
  derive = require("scriptorium.web.derive")(racine, dossier, reglages)
  arguments = { SCRIPTORIUM_EXE, "document", "--donnees", derive.racine,
    "--profil", derive.profil, "-o", tmp }
  if contexte.modele and contexte.modele != ""
    arguments[#arguments + 1] = "--modele"
    arguments[#arguments + 1] = contexte.modele
  for _, cle in ipairs({ "sections", "jours", "periode" })
    if derive.selection[cle]
      arguments[#arguments + 1] = "--" .. cle
      arguments[#arguments + 1] = derive.selection[cle]
  morceaux = {}
  reussi = require("scriptorium.processus").executer(SCRIPTORIUM_EXE, arguments,
    unix.environ(), true, ((sortie) ->
      if #morceaux < 4000
        morceaux[#morceaux + 1] = sortie))
  if not reussi
    donnees.supprimer_dossier(tmp)
    texte = table.concat(morceaux)
    local message
    for ligne in texte\gmatch("[^\n]+")
      detail = ligne\match("^document : (.*)$")
      if detail
        message = detail
    if not message or message == ""
      for ligne in texte\gmatch("[^\n]+")
        if ligne\match("%S")
          message = ligne
    return false, message or "la commande document a échoué."
  -- Le manifeste du générateur ne vaut plus quand l'utilisateur retire,
  -- déplace ou ajoute un \cantus : sans lui, le paquet vérifie le compte
  -- lui-même.
  unix.unlink(tmp .. "/occurrences.tsv")
  cible = dossier .. "/livre"
  local ancien
  if unix.stat(cible, unix.AT_SYMLINK_NOFOLLOW)
    ancien = dossier .. "/livre.ancien-" .. unix.getpid()
    donnees.supprimer_dossier(ancien)
    renomme, erreur = systeme.renommer(cible, ancien)
    if not renomme
      donnees.supprimer_dossier(tmp)
      return false, "remplacement du dossier livre impossible : " .. tostring(erreur)
  renomme, erreur = systeme.renommer(tmp, cible)
  if not renomme
    if ancien
      systeme.renommer(ancien, cible)
    donnees.supprimer_dossier(tmp)
    return false, "renommage du document impossible : " .. tostring(erreur)
  if ancien
    -- Garde le cache de gravure de l'ancien document dans le nouveau.
    cache_ancien = ancien .. "/tmp-gabc"
    if unix.stat(cache_ancien)
      cache_nouveau = cible .. "/tmp-gabc"
      donnees.supprimer_dossier(cache_nouveau)
      ok_cache, erreur_cache = systeme.renommer(cache_ancien, cache_nouveau)
      if not ok_cache
        donnees.supprimer_dossier(cible)
        systeme.renommer(ancien, cible)
        return false, "déplacement du cache de gravure impossible : " .. tostring(erreur_cache)
    donnees.supprimer_dossier(ancien)
  return true

-- Refuse un jour sans contenu (\dies sans chant ni autre contenu) et, pour
-- le document entier, nomme les jours vides.
verifier_jours_vides = (racine, nom, reglages, e, partie) ->
  base = donnees.dossier_editable(racine, nom, reglages)
  lire_rel = (rel) ->
    if not inclusions.chemin_valide(base, rel)
      return nil
    return donnees.lire(base .. "/" .. rel)
  if partie
    contenu = lire_rel(partie)
    if contenu and inclusions.jour_sans_contenu(contenu)
      donnees.refus("Ce jour n’a encore aucun chant : ajoutez-en un depuis le plan " ..
"(menu ⋯), puis gravez.", 400)
    return
  vides = inclusions.jours_sans_contenu(e.source, lire_rel)
  if #vides == 0
    return
  noms = {}
  for _, vide in ipairs(vides)
    noms[#noms + 1] = "« " .. vide.titre .. " »"
  if #vides == 1
    donnees.refus("Le jour " .. noms[1] .. " n’a encore aucun chant : ajoutez-en un " ..
"depuis le plan (menu ⋯), puis gravez.", 400)
  donnees.refus("Les jours " .. table.concat(noms, ", ") .. " n’ont encore aucun chant : " ..
"ajoutez-en un depuis le plan (menu ⋯), puis gravez.", 400)

-- Détache la gravure du document (ou du fragment partie). Refus si toutes les
-- places sont prises, si cette cible est déjà en cours ou si le document est en
-- cours de modification.
M.lancer = (racine, nom, serveur, partie) ->
  partie = normaliser_partie(partie)
  dossier = donnees.dossier(racine, nom)
  reglages = donnees.reglages(racine, nom)
  depot = reglages and reglages.depot
  if type(depot) == "table" and depot.a_confirmer == true
    donnees.refus("Ce document récupéré doit être confirmé avant la gravure : ouvrez « Suivi » ou cliquez sur « J’ai confiance : graver » sur la page du document.", 403)
  e = donnees.editable(reglages)
  if not e
    donnees.refus("Ce document à modèle est encore en préparation : ouvrez-le et cliquez sur " ..
"« Créer le document ».", 400)
  if partie
    partie = donnees.valider_partie(racine, nom, reglages, partie)
  partition = inclusions.est_partition_source(partie)
  if not partition
    verifier_jours_vides(racine, nom, reglages, e, partie)
  cible = dossier_cible(racine, nom, partie, reglages)
  modele_cree = (not partition) and donnees.type(reglages) ~= "libre"
  empreinte = donnees.empreinte_editable(racine, nom, reglages, partie)
  n = places()
  if not places_libres(racine, n)
    donnees.refus(message_plein(n), 409)
  lire_reponse = (fd) ->
    while true
      reponse, erreur_lecture = unix.read(fd)
      return reponse if reponse != nil
      return "lecture du lancement : " .. tostring(erreur_lecture) unless erreur_lecture\errno! == unix.EINTR
  lecture, ecriture = assert(unix.pipe())
  relais = assert(unix.fork())
  if relais == 0 then
    unix.close(lecture)
    unix.setsid()
    if assert(unix.fork()) ~= 0
      unix.exit(0)
    ok, erreur = pcall((->
      -- Pas de ramasse-miettes jusqu'à execve : un objet hérité du serveur
      -- (dossier, fichier) refermerait son numéro de descripteur, réattribué
      -- entre-temps à un verrou, qui serait perdu.
      collectgarbage("stop")
      -- Aucun descripteur du serveur (écoute, connexion) ne doit survivre.
      for fd = 3, 255
        if fd ~= ecriture
          unix.close(fd)
      -- Les verrous survivent à execve. Sous Windows, quand le parent est
      -- déjà mort (double fork), l'ancien processus reste attardé après
      -- execve jusqu'à la fin du nouveau, avec tous ses descripteurs ouverts :
      -- il faut donc fermer les verrous avant execve et laisser le superviseur
      -- les reprendre.
      place, numero = nil, 1
      while numero <= n and not place
        place = verrouiller(racine .. "/documents/.verrou-" .. numero)
        numero = numero + 1
      if not place
        unix.write(ecriture, "plein")
        unix.exit(0)
      place_numero = numero - 1
      assert(unix.makedirs(cible))
      verrou_cible = verrouiller(cible .. "/.verrou-gravure")
      if not verrou_cible
        unix.write(ecriture, "cible")
        unix.exit(0)
      -- Lecture partagée : les gravures du même document coexistent, mais
      -- excluent toute modification tant qu'elles tournent.
      verrou_document = verrouiller(dossier .. "/.verrou", unix.F_RDLCK)
      if not verrou_document
        unix.write(ecriture, "modification")
        unix.exit(0)
      unix.unlink(cible .. "/arreter")
      if modele_cree
        noter(cible, { etat: "en-cours", phase: "gravure", passe: 1,
          texte_sha256: empreinte })
      else
        noter(cible, { etat: "en-cours", phase: "génération",
          texte_sha256: empreinte })
      journal = assert(unix.open(cible .. "/gravure.log",
        unix.O_WRONLY | unix.O_CREAT | unix.O_TRUNC, 420))
      nul = assert(unix.open("/dev/null", unix.O_RDONLY))
      unix.dup(nul, 0)
      unix.dup(journal, 1)
      unix.dup(journal, 2)
      unix.close(nul)
      unix.close(journal)
      unix.sigprocmask(unix.SIG_SETMASK, unix.Sigset())
      for _, signal in ipairs({ unix.SIGINT, unix.SIGTERM, unix.SIGHUP, unix.SIGPIPE, unix.SIGCHLD })
        unix.sigaction(signal, unix.SIG_DFL)
      -- Le pipe porte l’état du lancement. Sous POSIX, FD_CLOEXEC le ferme si
      -- execve réussit ; sinon, l’erreur est écrite avant la sortie du fils.
      -- Sous Windows, on garde le tube ouvert pour que le superviseur confirme
      -- la reprise des verrous (« pret »). L'ancien processus, attardé après
      -- execve quand le parent est déjà mort, garde aussi les verrous ouverts :
      -- on les ferme juste avant execve pour que le superviseur puisse les
      -- reprendre.
      if not systeme.windows()
        assert(unix.fcntl(ecriture, unix.F_SETFD, unix.FD_CLOEXEC))
      assert(unix.write(ecriture, "exec"))
      arguments = { SCRIPTORIUM_EXE, "web-gravure", racine, nom, tostring(serveur),
        partie or "" }
      env = unix.environ()
      env[#env + 1] = "SCRIPTORIUM_SYNC=1"
      env[#env + 1] = "SCRIPTORIUM_GRAVURES=" .. tostring(n)
      if systeme.windows()
        env[#env + 1] = "SCRIPTORIUM_DETACHE=1"
        env[#env + 1] = "SCRIPTORIUM_VERROU_FD=" .. tostring(ecriture)
        env[#env + 1] = "SCRIPTORIUM_PLACE=" .. tostring(place_numero)
        unix.close(place)
        unix.close(verrou_cible)
        unix.close(verrou_document)
      _, erreur_exec = systeme.execve(SCRIPTORIUM_EXE, arguments, env)
      error("execve : " .. tostring(erreur_exec), 0)
    ))
    if not ok
      unix.write(ecriture, tostring(erreur))
      unix.write(2, "lancement de la gravure : " .. tostring(erreur) .. "\n")
      unix.exit(1)
    unix.write(ecriture, "execve inattendu")
    unix.exit(1)
  unix.close(ecriture)
  unix.wait(relais)
  -- Accumulation jusqu'à EOF : sous Windows, « exec » et « pret » peuvent
  -- arriver dans une seule lecture. Sous Windows, on s'arrête dès que la
  -- réponse vaut « execpret » : l'ancien processus, attardé après execve,
  -- garde le tube ouvert jusqu'à la fin de la gravure.
  morceaux = {}
  while true
    fragment = lire_reponse(lecture)
    if fragment == nil
      break
    if fragment == ""
      break
    morceaux[#morceaux + 1] = fragment
    if systeme.windows() and table.concat(morceaux) == "execpret"
      break
  reponse = table.concat(morceaux)
  unix.close(lecture)
  demarre = false
  if systeme.windows()
    demarre = reponse == "execpret"
  else
    demarre = reponse == "exec"
  if reponse\sub(1, 4) == "exec" and reponse != "exec" and reponse != "execpret"
    reponse = reponse\sub(5)
  if reponse == "plein"
    donnees.refus(message_plein(n), 409)
  elseif reponse == "cible"
    donnees.refus("Cette gravure est déjà en cours : attendez qu’elle finisse ou " ..
"arrêtez-la, puis recommencez.", 409)
  elseif reponse == "modification"
    donnees.refus("Ce document est en cours de modification : attendez la fin, " ..
"puis recommencez.", 409)
  elseif not demarre
    Log(kLogError, "lancement de la gravure : " .. tostring(reponse))
    donnees.refus("La gravure n’a pas pu démarrer : fermez Scriptorium, relancez-le et " ..
"recommencez.", 500)

-- Dans le fils du superviseur : grave un document éditable avec SILE.
graver_sile = (racine, nom, dossier, reglages, e) ->
  ed = dossier .. "/" .. e.dossier
  donnees.preparer_polices(racine, nom, reglages)
  processus.intercepter()
  unix.unlink(ed .. "/" .. e.pdf)
  assert(unix.chdir(ed))
  return processus.executer(SCRIPTORIUM_EXE, { SCRIPTORIUM_EXE, "sile", e.source },
    environnement_sile(), true, ((donnees_lues) -> processus.ecrire(1, donnees_lues))) and 0 or 1

-- Chaque gravure a son propre fils (pid distinct) : les enveloppes
-- .partie-<pid>.sil ne se croisent pas entre gravures parallèles ; le rang
-- couvre le cas d'un pid réutilisé.
nom_enveloppe = (base) ->
  debut = ".partie-" .. tostring(unix.getpid())
  nom, rang = debut .. ".sil", 1
  while lfs.attributes(base .. "/" .. nom, "mode")
    rang = rang + 1
    nom = debut .. "-" .. rang .. ".sil"
  return nom


-- Dans le fils du superviseur : grave un fragment en une seule passe.
-- Pour une partition (.gabc/.ly), l'enveloppe contient la commande de citation.
graver_sile_partie = (racine, nom, dossier, reglages, e, partie) ->
  ed = dossier .. "/" .. e.dossier
  donnees.preparer_polices(racine, nom, reglages)
  processus.intercepter()
  pdf = donnees.pdf(racine, nom, reglages, partie)
  unix.unlink(pdf)
  sous = "gravures/" .. inclusions.chemin_gravure(partie)
  assert(unix.makedirs(ed .. "/" .. sous))
  contenu_maitre = donnees.lire(ed .. "/" .. e.source) or ""
  enveloppe = nom_enveloppe(ed)
  local corps
  if inclusions.est_partition_source(partie)
    lire = (rel) ->
      return donnees.lire(ed .. "/" .. rel)
    corps = inclusions.trouver_commande_partition(e.source, partie, lire, donnees.type(reglages))
  pre = inclusions.preamble(contenu_maitre)
  if inclusions.est_partition_source(partie)
    local module
    if partie\match("%.gabc$")
      if corps and corps\match("^%s*\\gabcfile")
        module = "packages.gabc"
    else
      module = "packages.lilypond"
    if module and not pre\find(module, 1, true)
      pre = pre .. "\\use[module=" .. module .. "]\n"
  contenu = inclusions.enveloppe(pre, partie, sous, corps,
    inclusions.module_paquet_document(ed))
  f = assert(io.open(ed .. "/" .. enveloppe, "wb"))
  assert(f\write(contenu))
  assert(f\close())
  ok, code = pcall((->
    assert(unix.chdir(ed))
    reussi = processus.executer(SCRIPTORIUM_EXE,
      { SCRIPTORIUM_EXE, "sile", "-o", sous .. "/" .. inclusions.nom_partie(partie) .. ".pdf",
        enveloppe },
      environnement_sile(), true, ((donnees_lues) -> processus.ecrire(1, donnees_lues)))
    signal = processus.interruption()
    if signal
      return 128 + signal
    return reussi and 0 or 1
  ))
  os.remove(ed .. "/" .. enveloppe)
  prefixe = enveloppe\gsub("%.sil$", "")
  for _, extension in ipairs({ ".aux", ".toc", ".log", ".pdf" })
    os.remove(ed .. "/" .. prefixe .. extension)
  if not ok
    error(code, 0)
  return code

-- Dans le fils du superviseur : grave un document à modèle créé, sans jamais
-- réécrire son texte : plusieurs passes sur livre/livre.sil (ou sur un fragment).
graver_modele = (racine, nom, dossier, reglages, e, empreinte, partie) ->
  ed = dossier .. "/" .. e.dossier
  donnees.preparer_polices(racine, nom, reglages)
  unix.unlink(donnees.pdf(racine, nom, reglages, partie))
  cible = dossier_cible(racine, nom, partie, reglages)
  return require("scriptorium.grave")({
    sil: ed .. "/" .. e.source,
    partie: partie,
    passesMax: 6,
    -- Pièces gravées en parallèle à cache vide ; le bassin demande un shell.
    async: unix.access("/bin/sh", unix.X_OK) == true,
    progression: ((passe) ->
      noter(cible, { etat: "en-cours", phase: "gravure", passe: passe,
        texte_sha256: empreinte })),
    avancementSections: ((faites, total) ->
      noter(cible, { etat: "en-cours", phase: "sections", passe: 1,
        sections_faites: faites, sections_total: total, texte_sha256: empreinte }))
  })

graver = (racine, nom, dossier, empreinte, partie) ->
  reglages = donnees.reglages(racine, nom)
  e = donnees.editable(reglages)
  if not e
    io.stderr\write("web : ce document à modèle est encore en préparation.\n")
    return 1
  if partie and inclusions.est_partition_source(partie)
    return graver_sile_partie(racine, nom, dossier, reglages, e, partie)
  if donnees.type(reglages) == "libre"
    if partie
      return graver_sile_partie(racine, nom, dossier, reglages, e, partie)
    return graver_sile(racine, nom, dossier, reglages, e)
  return graver_modele(racine, nom, dossier, reglages, e, empreinte, partie)

dernier_message = (journal) ->
  lignes = {}
  for ligne in (journal or "")\gmatch("[^\n]+")
    lignes[#lignes + 1] = ligne
  local message, message_grave
  for i, ligne in ipairs(lignes)
    if ligne\match("^! ") or ligne\match("^police introuvable")
      bloc = { ligne }
      j = i + 1
      while j <= #lignes
        l = lignes[j]
        if l\match("^/zip/") or l\match("^stack traceback:") or l\match("^%[C%]")
          break
        bloc[#bloc + 1] = l
        j = j + 1
      while #bloc > 1 and bloc[#bloc]\match("^%s*$")
        table.remove(bloc)
      message = table.concat(bloc, "\n")
    elseif ligne\match("^document : ") or ligne\match("^grave : ") or ligne\match("^pas de point fixe") or ligne\match("^web : ") or ligne\match("^police ")
      message_grave = ligne
  -- Le lanceur de passes ajoute « grave : SILE a échoué… » après le message
  -- de SILE : garder le message de SILE, plus utile.
  if message
    return message
  return message_grave

abreger = (message) ->
  if message and #message > 2000
    return message\sub(1, 2000)\gsub("[\192-\255][\128-\191]*$", "") .. "…"
  return message

-- Place, dans la partition « texte », d'une erreur que LilyPond situe dans
-- tmp-ly/….ly : ce fichier contient la partition telle quelle, après un en-tête.
place_partition = (base, texte, message) ->
  extrait, ligne, colonne = message\match("(tmp%-ly/%w+%.ly):(%d+):(%d+)")
  grave = extrait and donnees.lire(base .. "/" .. extrait)
  corps = texte and texte\match("^%s*(.-)%s*$")
  debut = grave and corps and corps ~= "" and grave\find(corps, 1, true)
  if not debut
    return nil
  _, avant = grave\sub(1, debut - 1)\gsub("\n", "")
  _, vides = texte\match("^%s*")\gsub("\n", "")
  ligne = tonumber(ligne) - avant + vides
  _, total = texte\gsub("\n", "")
  if ligne >= 1 and ligne <= total + 1
    return ligne, tonumber(colonne)

-- Dans le fils du superviseur : grave un document éditable avec SILE.
M.superviser = (racine, nom, serveur, partie) ->
  partie = normaliser_partie(partie)
  dossier = donnees.dossier(racine, nom)
  reglages = donnees.reglages(racine, nom)
  cible = dossier_cible(racine, nom, partie, reglages)
  -- Sous Windows, les verrous pris avant execve sont fermés par le lanceur
  -- (quand le parent est déjà mort, l'ancien processus reste attardé après
  -- execve jusqu'à la fin du nouveau et garderait ses descripteurs ouverts) :
  -- le superviseur les reprend ici. Entre la libération et la reprise, une
  -- autre gravure peut prendre la place ; on réessaie donc 5 s au plus avant
  -- d'échouer proprement.
  fd_verrou = os.getenv("SCRIPTORIUM_VERROU_FD")
  place_verrou = os.getenv("SCRIPTORIUM_PLACE")
  if systeme.windows() and fd_verrou and place_verrou
    maintenant = ->
      s, ns = unix.clock_gettime()
      if ns == nil
        return s
      s + ns / 1000000000
    fd_pipe = tonumber(fd_verrou)
    place_num = tonumber(place_verrou)
    n = contexte.gravures or tonumber(os.getenv("SCRIPTORIUM_GRAVURES")) or 3
    verrou_place = nil
    verrou_cible = nil
    verrou_document = nil
    debut = maintenant()
    while not (verrou_place and verrou_cible and verrou_document)
      if not verrou_place
        verrou_place = verrouiller(racine .. "/documents/.verrou-" .. place_num)
      if not verrou_cible
        verrou_cible = verrouiller(cible .. "/.verrou-gravure")
      if not verrou_document
        verrou_document = verrouiller(dossier .. "/.verrou", unix.F_RDLCK)
      if verrou_place and verrou_cible and verrou_document
        break
      if maintenant() - debut >= 5
        break
      unix.nanosleep(0, 50000000)
    if not (verrou_place and verrou_cible and verrou_document)
      pcall(noter, cible, { etat: "echec",
        message: "reprise des verrous de gravure impossible sous Windows.",
        texte_sha256: nil })
      pcall(unix.write, fd_pipe, "verrous")
      pcall(unix.close, fd_pipe)
      return
    verrous.place = verrou_place
    verrous.cible = verrou_cible
    verrous.document = verrou_document
    pcall(unix.write, fd_pipe, "pret")
    pcall(unix.close, fd_pipe)
  local empreinte
  etat_initial = donnees.lire(cible .. "/etat.json")
  if etat_initial
    decode = DecodeJson(etat_initial)
    empreinte = decode and decode.texte_sha256
  signal_recu = false
  for _, signal in ipairs({ unix.SIGINT, unix.SIGTERM, unix.SIGHUP })
    unix.sigaction signal, ((-> signal_recu = true))
  fils = assert(unix.fork())
  if fils == 0
    unix.setpgid(0, 0)
    ok, code = pcall(graver, racine, nom, dossier, empreinte, partie)
    if not ok
      io.stderr\write("web : ", type(code) == "table" and code.message or tostring(code), "\n")
      code = 1
    io.stdout\flush()
    unix.exit(code)
  unix.setpgid(fils, fils)
  local arret, depuis, dernier_terme, statut
  while true
    fini, s = unix.wait(fils, unix.WNOHANG)
    if fini == fils
      statut = s
      break
    if not arret
      if unix.stat(cible .. "/arreter")
        arret = "arrete"
      elseif signal_recu or not unix.kill(serveur, 0)
        arret = "interrompu"
      if arret
        depuis = unix.clock_gettime()
        dernier_terme = depuis
        unix.kill(-fils, unix.SIGTERM)
    else
      maintenant = unix.clock_gettime()
      if maintenant - dernier_terme >= 1
        unix.kill(-fils, unix.SIGTERM)
        dernier_terme = maintenant
      if maintenant - depuis > 10
        unix.kill(-fils, unix.SIGKILL)
    unix.nanosleep(0, 200000000)
  -- Ne rien laisser du groupe (passes, ouvriers).
  unix.kill(-fils, unix.SIGKILL)
  reussi = unix.WIFEXITED(statut) and unix.WEXITSTATUS(statut) == 0
  fin_fils = nil
  if unix.WIFEXITED(statut)
    fin_fils = "code " .. tostring(unix.WEXITSTATUS(statut))
  elseif unix.WIFSIGNALED(statut)
    fin_fils = "signal " .. tostring(unix.WTERMSIG(statut))
  etat = { etat: arret or (reussi and "fini" or "echec"),
    texte_sha256: empreinte }
  if etat.etat == "echec"
    journal_chemin = cible .. "/gravure.log"
    message = dernier_message(donnees.lire(journal_chemin) or "")
    -- Si SILE n'a rien écrit, le journal ne doit pas rester vide : on y note
    -- comment le fils a fini, sous forme de phrase claire.
    if fin_fils and (donnees.lire(journal_chemin) or "")\match("^%s*$")
      f = io.open(journal_chemin, "a")
      if f
        f\write("la gravure s'est arrêtée sans message (" .. fin_fils .. ")\n")
        f\close()
    e = donnees.editable(reglages)
    if message and e
      source = partie or e.source
      traduction, ligne, colonne, fichier = diagnostiquer(message, source)
      etat.ligne, etat.colonne, etat.fichier = ligne, colonne, fichier
      if not ligne and partie and inclusions.est_partition_source(partie)
        base = donnees.dossier_editable(racine, nom, reglages)
        texte = donnees.lire(base .. "/" .. partie)
        ligne, colonne = place_partition(base, texte, message)
        if ligne
          etat.ligne, etat.colonne, etat.fichier = ligne, colonne, partie
      if traduction
        etat.message, etat.origine = abreger(traduction), abreger(message)
    etat.message = etat.message or abreger(message) or ("la gravure s'est arrêtée sans message" .. (fin_fils and (" (" .. fin_fils .. ")") or "") .. " : recommencez ; le journal donne le détail.")
  elseif etat.etat == "fini"
    -- Copie du dernier PDF réussi avant d'annoncer la fin : l'aperçu peut être
    -- relu tout de suite, et reste affiché pendant la gravure suivante.
    pdf = donnees.pdf(racine, nom, reglages, partie)
    apercu = donnees.apercu_pdf(racine, nom, partie, reglages)
    ok, erreur = pcall(donnees.copier_atomique, pdf, apercu)
    if not ok
      etat = { etat: "echec",
        message: "copie de l'aperçu impossible : " .. tostring(erreur),
        texte_sha256: empreinte }
    else
      -- Repères de synchronisation (absents sur les anciens PDF) : copie
      -- best-effort, sans faire échouer la gravure.
      sync = pdf .. ".sync.json"
      sync_apercu = apercu .. ".sync.json"
      if unix.stat(sync)
        pcall(donnees.copier_atomique, sync, sync_apercu)
      else
        pcall(unix.unlink, sync_apercu)
  noter(cible, etat)
  unix.unlink(cible .. "/arreter")

return M
