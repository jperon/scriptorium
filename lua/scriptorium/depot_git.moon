-- Pilotage du git portable embarqué, sans shell : préparation des
-- programmes, exécution enclose (environnement construit de zéro, jeton
-- uniquement par variables d'environnement de configuration), lecture de
-- l'état et de l'historique, validations choisies, branches, envoi et
-- réception. Aucune fonction ne lève d'erreur pour un échec de git : elle
-- rend nil et une table {cause, message, details} où « message » est une
-- phrase claire pour un musicien et « details » la fin de la sortie
-- d'erreur, sans jeton.

systeme = require "scriptorium.systeme"

M = {}

ARBRE_VIDE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"
DEFAUT_MAX = 4 * 1024 * 1024
MARQUE_DEBUT = "# --- Scriptorium : debut ---"
MARQUE_FIN = "# --- Scriptorium : fin ---"
MOTIFS_DEFAUT = { ".cache/", ".home/", ".tmp/", "gravures/", "tmp-gabc/", "versions/" }
M.motifs_defaut = MOTIFS_DEFAUT

MESSAGES_DEFAUT = {
  adresse: "L'adresse du dépôt n'est pas valable."
  acces: "L'accès au dépôt a été refusé : vérifiez le jeton."
  reseau: "Le dépôt est injoignable : vérifiez votre connexion ou l'adresse."
  delai: "L'opération a pris trop longtemps : elle a été arrêtée."
  conflit: "Un conflit empêche l'opération."
  modifie: "Des modifications en attente empêchent l'opération."
  pousse: "La version distante a avancé : récupérez d'abord ses changements."
  absent: "L'élément demandé est introuvable."
  rien: "Aucun changement à enregistrer."
  refuse: "L'opération a été refusée."
  git: "Git n'a pas pu terminer l'opération."
}

-- ---------------------------------------------------------------------------
-- Petites utilités de chaînes

chaine = (valeur) ->
  if type(valeur) == "string"
    return valeur
  ""

tronquer_fin = (texte, maximum) ->
  s = chaine(texte)
  if #s <= maximum
    return s
  s = s\sub(-maximum)
  debut = 1
  while debut <= #s and s\byte(debut) >= 128 and s\byte(debut) < 192
    debut += 1
  s\sub(debut)

nettoyer = (texte) ->
  (chaine(texte)\match("^%s*(.-)%s*$")) or ""

motif_echo = (texte) ->
  texte\gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")

joindre = (base, relatif) ->
  if not base or base == ""
    return relatif
  if base == "/"
    return "/" .. relatif
  (base\gsub("/+$", "")) .. "/" .. relatif

parent_de = (chemin) ->
  candidat = chemin\match("^(.*)/[^/]*$")
  if candidat == nil
    return ""
  candidat

separer = (texte, separateur) ->
  r = {}
  s = chaine(texte)
  debut = 1
  while true
    i, j = s\find(separateur, debut, true)
    if not i
      r[#r + 1] = s\sub(debut)
      break
    r[#r + 1] = s\sub(debut, i - 1)
    debut = j + 1
  r

separer_lignes = (texte) ->
  lignes = {}
  for ligne in (chaine(texte) .. "\n")\gmatch("(.-)\n")
    lignes[#lignes + 1] = ligne\gsub("\r$", "")
  -- gmatch ajoute une dernière ligne vide pour le \n terminal ajouté
  if #lignes > 0 and lignes[#lignes] == ""
    table.remove(lignes, #lignes)
  lignes

premiere_ligne = (texte) ->
  lignes = separer_lignes(texte)
  if #lignes > 0
    return lignes[1]
  ""

contient = (texte, sous) ->
  chaine(texte)\find(sous, 1, true) != nil

contient_nombre = (baisse, nombre) ->
  if baisse\find("[^%d]" .. nombre .. "[^%d]")
    return true
  if baisse\find("^" .. nombre .. "[^%d]")
    return true
  if baisse\find("[^%d]" .. nombre .. "$")
    return true
  baisse == nombre

-- Base64 : celui de redbean s'il est là, sinon un codeur simple équivalent.
ALPHABET64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
base64_local = (s) ->
  r = {}
  for i = 1, #s, 3
    a = s\byte(i) or 0
    b = s\byte(i + 1)
    c = s\byte(i + 2)
    n = a * 65536 + (b or 0) * 256 + (c or 0)
    r[#r + 1] = ALPHABET64\sub(math.floor(n / 262144) % 64 + 1, math.floor(n / 262144) % 64 + 1)
    r[#r + 1] = ALPHABET64\sub(math.floor(n / 4096) % 64 + 1, math.floor(n / 4096) % 64 + 1)
    if b
      r[#r + 1] = ALPHABET64\sub(math.floor(n / 64) % 64 + 1, math.floor(n / 64) % 64 + 1)
    else
      r[#r + 1] = "="
    if c
      r[#r + 1] = ALPHABET64\sub(n % 64 + 1, n % 64 + 1)
    else
      r[#r + 1] = "="
  table.concat(r)

encoder_base64 = (s) ->
  if type(EncodeBase64) == "function"
    return EncodeBase64(s)
  base64_local(s)

maintenant = ->
  if unix and unix.clock_gettime and unix.CLOCK_MONOTONIC
    sec, nsec = unix.clock_gettime(unix.CLOCK_MONOTONIC)
    if sec
      return sec + (nsec or 0) / 1000000000
  os.time()

compteur_temporaire = 0
suffixe_temporaire = ->
  compteur_temporaire += 1
  horloge = ""
  if unix and unix.clock_gettime and unix.CLOCK_MONOTONIC
    sec, nsec = unix.clock_gettime(unix.CLOCK_MONOTONIC)
    horloge = tostring(sec or 0) .. "-" .. tostring(nsec or 0)
  else
    horloge = tostring(os.time())
  tostring(unix.getpid()) .. "-" .. tostring(compteur_temporaire) .. "-" .. horloge

nom_temporaire = (prefixe) ->
  prefixe .. suffixe_temporaire()

hote_windows = ->
  if type(GetHostOs) != "function"
    return false
  ok, nom = pcall(GetHostOs)
  if not ok
    return false
  nom == "WINDOWS"

-- ---------------------------------------------------------------------------
-- Système de fichiers (aucune de ces fonctions ne lève d'erreur)

mode_de = (chemin, drapeaux) ->
  if type(chemin) != "string"
    return nil
  etat = unix.stat chemin, drapeaux
  if etat
    return etat\mode()
  return nil

est_dossier = (chemin) ->
  mode = mode_de(chemin)
  mode != nil and unix.S_ISDIR(mode)

est_dossier_reel = (chemin) ->
  mode = mode_de(chemin, unix.AT_SYMLINK_NOFOLLOW)
  mode != nil and unix.S_ISDIR(mode)

est_fichier = (chemin) ->
  mode = mode_de(chemin)
  mode != nil and unix.S_ISREG(mode)

existe_entree = (chemin) ->
  mode_de(chemin, unix.AT_SYMLINK_NOFOLLOW) != nil

entrees_de = (dossier) ->
  ok, it = pcall(unix.opendir, dossier)
  if not ok or not it
    return nil
  r = {}
  for nom in it
    if nom != "." and nom != ".."
      r[#r + 1] = nom
  r

dossier_vide = (chemin) ->
  noms = entrees_de(chemin)
  noms != nil and #noms == 0

creer_dossier = (chemin) ->
  if type(chemin) != "string" or chemin == ""
    return false
  fait = unix.makedirs chemin, 493
  if fait
    return true
  est_dossier(chemin)

lire_fichier = (chemin) ->
  f = io.open chemin, "rb"
  if not f
    return false
  s = f\read("a")
  f\close()
  if s == nil
    return ""
  s

ecrire_fichier = (chemin, contenu) ->
  f = io.open chemin, "wb"
  if not f
    return false
  ok = f\write(contenu)
  ferme = f\close()
  ok != nil and ferme != nil

copier_fichier = (source, cible, droit) ->
  donnees = lire_fichier(source)
  if donnees == false
    return false
  unless ecrire_fichier(cible, donnees)
    return false
  if droit
    unix.chmod cible, droit
  true

effacer = (chemin) ->
  mode = mode_de(chemin, unix.AT_SYMLINK_NOFOLLOW)
  if not mode
    return false
  if unix.S_ISDIR(mode)
    unix.chmod chemin, (mode & 4095) | 448
    noms = entrees_de(chemin) or {}
    for _, nom in ipairs noms
      effacer(chemin .. "/" .. nom)
    ok = unix.rmdir(chemin)
    return ok and true or false
  if unix.S_ISREG(mode)
    unix.chmod chemin, (mode & 4095) | 128
  ok = unix.unlink(chemin)
  ok and true or false

-- ---------------------------------------------------------------------------
-- Erreurs rendues à l'appelant

fabriquer_erreur = (cause, message, details) ->
  { cause: cause, message: message, details: details or "" }

erreur_git = ->
  fabriquer_erreur("git", MESSAGES_DEFAUT.git, "")

nettoyer_details = (texte, jeton, utilisateur) ->
  s = chaine(texte)
  candidats = {}
  if type(jeton) == "string" and jeton != ""
    candidats[#candidats + 1] = encoder_base64((utilisateur or "x-access-token") .. ":" .. jeton)
    candidats[#candidats + 1] = encoder_base64("x-access-token:" .. jeton)
    candidats[#candidats + 1] = encoder_base64(jeton)
    candidats[#candidats + 1] = jeton
  for _, candidat in ipairs candidats
    if candidat and candidat != ""
      s = s\gsub(motif_echo(candidat), "***")
  s = s\gsub("([Aa]uthorization:%s*Basic%s+)%S+", "%1***")
  s = s\gsub("://[^/%s@]+@", "://***@")
  tronquer_fin(nettoyer(s), 1200)

classer = (texte, resultat) ->
  baisse = chaine(texte)\lower()
  if resultat and resultat.delai_depasse
    return "delai"
  if contient(baisse, "non-fast-forward") or contient(baisse, "fetch first")
    return "retard"
  if contient(baisse, "authentication failed") or contient(baisse, "authorization failed") or
     contient(baisse, "could not read username") or contient(baisse, "invalid username") or
     contient(baisse, "access denied") or contient(baisse, "permission denied") or
     contient_nombre(baisse, "401") or contient_nombre(baisse, "403")
    -- 403/401 seulement : un compteur de port ne doit pas décider seul, mais
    -- ces mots apparaissent avec les refus HTTP de git.
    if contient(baisse, "authentication") or contient(baisse, "unauthorized") or
       contient(baisse, "forbidden") or contient_nombre(baisse, "401") or
       contient(baisse, "403") or contient(baisse, "permission") or contient(baisse, "access denied") or
       contient(baisse, "could not read username") or contient(baisse, "invalid username")
      return "acces"
  if contient(baisse, "automatic merge failed") or contient(baisse, "merge conflict") or
     contient(baisse, "concurrent modifications") or contient(baisse, "conflict (")
    return "conflit"
  if contient(baisse, "could not revert") and contient(baisse, "conflict")
    return "conflit"
  if contient(baisse, "nothing to commit") or contient(baisse, "nothing added to commit") or
     contient(baisse, "no changes added to commit")
    return "rien"
  if contient(baisse, "not a git repository") or contient(baisse, "unknown revision") or
     contient(baisse, "bad revision") or contient(baisse, "invalid object name") or
     contient(baisse, "did not match") or contient(baisse, "does not exist") or
     contient(baisse, "no such file")
    return "absent"
  if contient(baisse, "your local changes") or contient(baisse, "would be overwritten") or
     contient(baisse, "please commit your changes") or contient(baisse, "unmerged files")
    return "modifie"
  if contient(baisse, "could not resolve host") or contient(baisse, "could not resolve hostname") or
     contient(baisse, "failed to connect") or contient(baisse, "connection refused") or
     contient(baisse, "connection timed out") or contient(baisse, "operation timed out") or
     contient(baisse, "network is unreachable") or contient(baisse, "couldn't connect") or
     contient(baisse, "early eof") or contient(baisse, "recv failure") or contient(baisse, "empty reply") or
     contient(baisse, "unable to access") or contient(baisse, "certificate") or contient(baisse, "ssl") or
     contient(baisse, "curl")
    return "reseau"
  if contient(baisse, "! [rejected]")
    return "pousse"
  if contient(baisse, "transport") and contient(baisse, "not allowed")
    return "refuse"
  if contient(baisse, "remote rejected") or contient(baisse, "pre-receive hook declined")
    return "refuse"
  "git"

echec_depuis = (resultat, messages, jeton, utilisateur, cause_forcee) ->
  if not resultat
    return nil, erreur_git()
  morceaux = {}
  if resultat.erreurs and resultat.erreurs != ""
    morceaux[#morceaux + 1] = resultat.erreurs
  if resultat.sortie and resultat.sortie != ""
    morceaux[#morceaux + 1] = resultat.sortie
  texte = table.concat(morceaux, "\n")
  cause = cause_forcee or classer(texte, resultat)
  message = nil
  if type(messages) == "table" and messages[cause]
    message = messages[cause]
  if not message and type(messages) == "string"
    message = messages
  if not message
    message = MESSAGES_DEFAUT[cause] or MESSAGES_DEFAUT.git
  nil, fabriquer_erreur(cause, message, nettoyer_details(texte, jeton, utilisateur))

-- ---------------------------------------------------------------------------
-- Adresses de dépôt

valider_adresse = (texte) ->
  erreur = (message) -> fabriquer_erreur("adresse", message, "")
  if type(texte) != "string" or texte == ""
    return nil, erreur("L'adresse du dépôt est vide.")
  if (texte\find("%s")) or (texte\find("%c"))
    return nil, erreur("L'adresse du dépôt ne doit contenir ni espace ni caractère invisible.")
  if texte\sub(1, 1) == "-"
    return nil, erreur("L'adresse du dépôt ne doit pas commencer par un tiret.")
  if texte\find("[?#]")
    return nil, erreur("L'adresse du dépôt ne doit pas contenir de point d'interrogation ni de dièse.")
  schema = nil
  reste = texte
  debut_schema = texte\find("://", 1, true)
  if debut_schema
    schema = texte\sub(1, debut_schema - 1)\lower()
    reste = texte\sub(debut_schema + 3)
    unless schema == "http" or schema == "https"
      return nil, erreur("Seules les adresses https suffisent (http seulement en local) : donnez une adresse en https.")
  else
    schema = "https"
  if reste == "" or reste\sub(1, 1) == "/"
    return nil, erreur("L'adresse du dépôt doit indiquer un hôte puis un chemin.")
  autorite, chemin = reste\match("^([^/]*)/(.*)$")
  if not autorite
    return nil, erreur("L'adresse du dépôt doit indiquer un hôte puis un chemin.")
  if autorite\find("@", 1, true)
    return nil, erreur("L'adresse contient des identifiants : le jeton se donne à part, jamais dans l'adresse.")
  hote = nil
  port = nil
  if autorite\sub(1, 1) == "["
    hote, apres = autorite\match("^(%b[])(.*)$")
    if not hote
      return nil, erreur("L'adresse du dépôt n'est pas valable.")
    apres = apres or ""
    if apres != ""
      if apres\sub(1, 1) != ":"
        return nil, erreur("L'adresse du dépôt n'est pas valable.")
      port = apres\sub(2)
  else
    position = autorite\find(":", 1, true)
    if position
      hote = autorite\sub(1, position - 1)
      port = autorite\sub(position + 1)
      if port\find(":", 1, true)
        return nil, erreur("L'adresse du dépôt n'est pas valable.")
    else
      hote = autorite
  if not hote or hote == ""
    return nil, erreur("L'adresse du dépôt doit indiquer un hôte.")
  if hote\sub(1, 1) == "-" or hote\sub(-1) == "-" or hote\find("..", 1, true)
    return nil, erreur("L'adresse du dépôt n'est pas valable.")
  if hote\sub(1, 1) == "." or hote\sub(-1) == "."
    return nil, erreur("L'adresse du dépôt n'est pas valable.")
  if hote\find("[%s%c]") or hote\find("/", 1, true)
    return nil, erreur("L'adresse du dépôt n'est pas valable.")
  if port and port != ""
    if not port\match("^%d+$")
      return nil, erreur("Le numéro de port de l'adresse n'est pas valable.")
    numero = tonumber(port)
    if not numero or numero < 1 or numero > 65535
      return nil, erreur("Le numéro de port de l'adresse n'est pas valable.")
  else
    port = nil
  hote_baisse = hote\lower()
  if schema == "http" and hote_baisse != "127.0.0.1" and hote_baisse != "localhost"
    return nil, erreur("Une adresse http n'est admise qu'en local (127.0.0.1 ou localhost) : utilisez https ailleurs.")
  if not chemin or (chemin\match("^/*$")) or chemin == ""
    return nil, erreur("L'adresse du dépôt doit indiquer un chemin après l'hôte.")
  for _, segment in ipairs separer(chemin, "/")
    if segment == ".."
      return nil, erreur("L'adresse du dépôt n'est pas valable.")
  chemin_nettoye = ("/" .. chemin)\gsub("/+$", "")
  if chemin_nettoye == "" or chemin_nettoye == "/"
    return nil, erreur("L'adresse du dépôt doit indiquer un chemin après l'hôte.")
  autorite_nettoyee = hote_baisse
  if port
    autorite_nettoyee = autorite_nettoyee .. ":" .. port
  schema .. "://" .. autorite_nettoyee .. chemin_nettoye

M.adresse_valide = valider_adresse

-- Origine (schéma://hôte[:port]) et hôte d'une adresse, pour le jeton et
-- pour « protocol.http.allow » en boucle locale seulement.
origine_de = (adresse) ->
  if type(adresse) != "string"
    return nil
  schema, reste = adresse\match("^([%a][%w%+%.%-]*)://(.*)$")
  if not schema or not reste
    return nil
  autorite = reste\match("^([^/]+)")
  if not autorite
    return nil
  at = autorite\find("@", 1, true)
  if at
    autorite = autorite\sub(at + 1)
  schema\lower() .. "://" .. autorite

hote_de = (adresse) ->
  origine = origine_de(adresse)
  if not origine
    return nil
  autorite = origine\match("^[^://]+://(.*)$")
  if not autorite
    return nil
  if autorite\sub(1, 1) == "["
    return autorite\match("^(%b[])")
  hote = autorite\match("^([^:]+)")
  if hote
    return hote\lower()
  return nil

adresse_locale = (adresse) ->
  hote = hote_de(adresse)
  hote == "127.0.0.1" or hote == "localhost"

-- ---------------------------------------------------------------------------
-- Préparation du git portable

git_prepare_valide = (racine, windows) ->
  exec = joindre(racine, "libexec/git-core")
  if not est_fichier(joindre(exec, "git"))
    return false
  if not est_fichier(joindre(exec, "git-remote-http"))
    return false
  if not est_fichier(joindre(exec, "git-remote-https"))
    return false
  if windows
    if not est_fichier(joindre(exec, "git.exe"))
      return false
    if not est_fichier(joindre(exec, "git-remote-http.exe"))
      return false
    if not est_fichier(joindre(exec, "git-remote-https.exe"))
      return false
  true

objet_git = (racine, home, windows, source) ->
  exec = joindre(racine, "libexec/git-core")
  ca = joindre(racine, "share/ca-bundle.crt")
  if not est_fichier(ca)
    ca = nil
  {
    racine: racine
    exec: exec
    git: joindre(exec, "git")
    git_exe: joindre(exec, "git.exe")
    programme: joindre(exec, "git")
    ca: ca
    home: home
    windows: windows
    source: source
  }

trouver_source_git = (source) ->
  for _, exec in ipairs {
    joindre(source, "libexec/git-core")
    joindre(source, "git-core")
    joindre(source, "libexec")
    source
  }
    if est_fichier(joindre(exec, "git")) and est_fichier(joindre(exec, "git-remote-http"))
      https = joindre(exec, "git-remote-https")
      if not est_fichier(https)
        https = nil
      ca = nil
      for _, candidat in ipairs { joindre(source, "share/ca-bundle.crt"), joindre(source, "ca-bundle.crt") }
        if est_fichier(candidat)
          ca = candidat
          break
      return { exec: exec, git: joindre(exec, "git"), http: joindre(exec, "git-remote-http"), https: https, ca: ca }
  return nil

preparer_interne = (outils, source) ->
  if type(outils) != "string" or outils == ""
    return nil, fabriquer_erreur("git", "Le dossier des outils git est invalide.", "")
  windows = hote_windows()
  source_effective = source
  if type(source_effective) != "string" or source_effective == ""
    source_effective = os.getenv("SCRIPTORIUM_GIT") or "/zip/git"
  trouve = trouver_source_git(source_effective)
  if not trouve
    return nil, fabriquer_erreur("git", "Les programmes git sont introuvables dans le dossier indiqué.", "")
  cible = joindre(outils, "git-2.98.0")
  home = joindre(outils, "git-home")
  unless creer_dossier(outils)
    return nil, fabriquer_erreur("git", "Le dossier des outils git ne peut pas être créé.", "")
  if git_prepare_valide(cible, windows)
    unless creer_dossier(home)
      if not est_dossier(home)
        return nil, fabriquer_erreur("git", "Le dossier personnel de git ne peut pas être créé.", "")
    return objet_git(cible, home, windows, source_effective)
  temporaire = joindre(outils, nom_temporaire(".git-2.98.0.tmp"))
  unless creer_dossier(temporaire)
    if not est_dossier(temporaire)
      return nil, fabriquer_erreur("git", "La copie temporaire de git ne peut pas être créée.", "")
  copies = {
    { trouve.git, "libexec/git-core/git", 493 }
    { trouve.http, "libexec/git-core/git-remote-http", 493 }
    { trouve.https or trouve.http, "libexec/git-core/git-remote-https", 493 }
  }
  if windows
    copies[#copies + 1] = { trouve.git, "libexec/git-core/git.exe", 493 }
    copies[#copies + 1] = { trouve.http, "libexec/git-core/git-remote-http.exe", 493 }
    copies[#copies + 1] = { trouve.https or trouve.http, "libexec/git-core/git-remote-https.exe", 493 }
  if trouve.ca
    copies[#copies + 1] = { trouve.ca, "share/ca-bundle.crt", 420 }
  copie_ok = true
  detail_copie = ""
  for _, copie in ipairs copies
    destination = joindre(temporaire, copie[2])
    dossier_parent = parent_de(destination)
    if dossier_parent != "" and not creer_dossier(dossier_parent)
      copie_ok = false
      detail_copie = copie[1]
      break
    if not copier_fichier(copie[1], destination, copie[3])
      copie_ok = false
      detail_copie = copie[1]
      break
  if not copie_ok
    effacer(temporaire)
    return nil, fabriquer_erreur("git", "La copie des programmes git a échoué.", detail_copie)
  -- Un appel simultané a pu poser la cible complète pendant la copie.
  if git_prepare_valide(cible, windows)
    effacer(temporaire)
    unless creer_dossier(home)
      if not est_dossier(home)
        return nil, fabriquer_erreur("git", "Le dossier personnel de git ne peut pas être créé.", "")
    return objet_git(cible, home, windows, source_effective)
  renomme, erreur_renommage = systeme.renommer temporaire, cible
  if not renomme
    -- Un appel simultané a posé la cible complète entre-temps.
    if git_prepare_valide(cible, windows)
      effacer(temporaire)
      unless creer_dossier(home)
        if not est_dossier(home)
          return nil, fabriquer_erreur("git", "Le dossier personnel de git ne peut pas être créé.", "")
      return objet_git(cible, home, windows, source_effective)
    effacer(temporaire)
    return nil, fabriquer_erreur("git", "La copie des programmes git ne peut pas être mise en place.", tostring(erreur_renommage))
  unless creer_dossier(home)
    if not est_dossier(home)
      return nil, fabriquer_erreur("git", "Le dossier personnel de git ne peut pas être créé.", "")
  objet_git(cible, home, windows, source_effective)

M.preparer = (outils, source) ->
  preparer_interne(outils, source)

-- ---------------------------------------------------------------------------
-- Lancement d'un git : aucun shell, deux tuyaux lus avec unix.poll

git_est_prepare = (git) ->
  type(git) == "table" and type(git.git) == "string" and est_fichier(git.git)

lancer_interne = (git, arguments, options) ->
  if not git_est_prepare(git)
    return { code: nil, sortie: "", erreurs: "git non préparé\n" }
  options = options or {}
  arguments = arguments or {}
  delai = options.delai
  if type(delai) != "number"
    delai = 60
  maximum = options.max
  if type(maximum) != "number" or maximum <= 0
    maximum = DEFAUT_MAX
  jeton = options.jeton
  if type(jeton) != "string" or jeton == ""
    jeton = nil
  utilisateur = options.utilisateur
  if type(utilisateur) != "string" or utilisateur == ""
    utilisateur = "x-access-token"
  adresse = options.adresse
  if type(adresse) != "string" or adresse == ""
    adresse = nil
  -- Adresse cherchée aussi dans les arguments (adresse sur la ligne de
  -- commande), pour le jeton et pour http en boucle locale seulement.
  origine = nil
  if adresse
    origine = origine_de(adresse)
  locale = adresse_locale(adresse)
  for _, argument in ipairs arguments
    if type(argument) == "string"
      trouvee = argument\match("^(https?://[^/]+)")
      if trouvee
        if not origine
          origine = origine_de(trouvee)
        if adresse_locale(trouvee)
          locale = true
  -- HOME illisible : git travaillera sans, les options -c suffisent.
  creer_dossier(git.home or git.racine)
  noms_repris = {
    path: true
    systemroot: true
    tmp: true
    tmpdir: true
    temp: true
    windir: true
    http_proxy: true
    https_proxy: true
    all_proxy: true
    no_proxy: true
  }
  valeurs_env = {}
  if unix.environ
    ok_env, lignes_env = pcall(unix.environ)
    if ok_env and type(lignes_env) == "table"
      for _, ligne in ipairs lignes_env
        if type(ligne) == "string"
          nom, valeur = ligne\match("^([^=]*)=(.*)$")
          -- Noms comparés sans casse (cosmopolitan rend SYSTEMROOT sous
          -- Windows), mais gardés tels qu'ils ont été reçus ; rien d'autre
          -- ne passe, surtout aucun GIT_* hérité.
          if nom and noms_repris[nom\lower()]
            valeurs_env[nom] = valeur
  if git.home or git.racine
    valeurs_env.HOME = git.home or git.racine
  valeurs_env.GIT_CONFIG_NOSYSTEM = "1"
  valeurs_env.GIT_CONFIG_GLOBAL = "/dev/null"
  valeurs_env.GIT_TERMINAL_PROMPT = "0"
  if git.exec
    valeurs_env.GIT_EXEC_PATH = git.exec
  if git.ca
    valeurs_env.GIT_SSL_CAINFO = git.ca
  valeurs_env.LC_ALL = "C"
  valeurs_env.GIT_PAGER = "cat"
  valeurs_env.GIT_EDITOR = "true"
  if jeton and origine
    valeurs_env.GIT_CONFIG_COUNT = "1"
    valeurs_env.GIT_CONFIG_KEY_0 = "http." .. origine .. "/.extraHeader"
    valeurs_env.GIT_CONFIG_VALUE_0 = "Authorization: Basic " .. encoder_base64(utilisateur .. ":" .. jeton)
  if type(options.env) == "table"
    for nom, valeur in pairs options.env
      valeurs_env[tostring(nom)] = tostring(valeur)
  environnement = {}
  for nom, valeur in pairs valeurs_env
    environnement[#environnement + 1] = nom .. "=" .. valeur
  configurations = {
    { "protocol.version", "0" }
    { "core.hooksPath", "/dev/null" }
    { "core.symlinks", "false" }
    { "core.fsmonitor", "false" }
    { "core.trustctime", "false" }
    { "core.checkStat", "minimal" }
    { "core.quotePath", "false" }
    { "core.autocrlf", "false" }
    { "core.longpaths", "true" }
    { "credential.helper", "" }
    { "gc.auto", "0" }
    { "maintenance.auto", "false" }
    { "commit.gpgSign", "false" }
    { "submodule.recurse", "false" }
    { "protocol.allow", "never" }
    { "protocol.https.allow", "always" }
  }
  if locale
    configurations[#configurations + 1] = { "protocol.http.allow", "always" }
  if type(options.config) == "table"
    for _, paire in ipairs options.config
      if type(paire) == "table" and paire[1] and paire[2] != nil
        configurations[#configurations + 1] = { tostring(paire[1]), tostring(paire[2]) }
  arguments_git = {}
  for _, paire in ipairs configurations
    arguments_git[#arguments_git + 1] = "-c"
    arguments_git[#arguments_git + 1] = paire[1] .. "=" .. paire[2]
  for _, argument in ipairs arguments
    arguments_git[#arguments_git + 1] = argument
  programme = nil
  argv = nil
  if git.windows
    programme = git.git_exe or (git.git .. ".exe")
    argv = { programme }
  else
    programme = "/bin/sh"
    argv = { "sh", git.git }
  for _, argument in ipairs arguments_git
    argv[#argv + 1] = argument
  lecture_sortie, ecriture_sortie = unix.pipe()
  lecture_erreurs, ecriture_erreurs = unix.pipe()
  pid = unix.fork()
  if pid == 0
    unix.setpgid 0, 0
    for _, signal in ipairs { unix.SIGINT, unix.SIGTERM, unix.SIGHUP, unix.SIGPIPE, unix.SIGCHLD }
      unix.sigaction signal, unix.SIG_DFL
    unix.sigprocmask unix.SIG_SETMASK, unix.Sigset()
    nul = unix.open "/dev/null", unix.O_RDONLY
    if nul
      if nul != 0
        unix.dup nul, 0
      if nul > 2
        unix.close nul
    unix.dup ecriture_sortie, 1
    unix.dup ecriture_erreurs, 2
    for _, fd in ipairs { lecture_sortie, ecriture_sortie, lecture_erreurs, ecriture_erreurs }
      if fd and fd > 2
        unix.close fd
    _, erreur_exec = unix.execve programme, argv, environnement
    unix.write 2, "git : lancement impossible : " .. tostring(erreur_exec) .. "\n"
    unix.exit 127
  if pid == nil
    unix.close lecture_sortie
    unix.close ecriture_sortie
    unix.close lecture_erreurs
    unix.close ecriture_erreurs
    return { code: nil, sortie: "", erreurs: "git : création du processus impossible\n" }
  unix.setpgid pid, pid
  unix.close ecriture_sortie
  unix.close ecriture_erreurs
  morceaux_sortie = {}
  morceaux_erreurs = {}
  taille_lue = 0
  tronque = false
  ouvert = {}
  ouvert[lecture_sortie] = true
  ouvert[lecture_erreurs] = true
  fini = false
  statut = nil
  fini_le = nil
  depasse = false
  tue_le = nil
  tue_fort = false
  echeance = maintenant() + delai
  -- Le budget « max » est commun à la sortie et aux erreurs lues.
  ajouter = (morceaux, donnees) ->
    if #donnees == 0
      return
    if taille_lue >= maximum
      tronque = true
      return
    reste = maximum - taille_lue
    morceaux[#morceaux + 1] = donnees\sub(1, reste)
    if #donnees > reste
      tronque = true
    taille_lue += math.min(#donnees, reste)
  lire_fd = (fd) ->
    donnees, erreur = unix.read(fd)
    if donnees == "" or (not donnees and erreur and type(erreur) == "userdata" and erreur\errno() != unix.EINTR)
      ouvert[fd] = nil
      unix.close(fd)
      return
    if donnees and donnees != ""
      if fd == lecture_sortie
        ajouter(morceaux_sortie, donnees)
      else
        ajouter(morceaux_erreurs, donnees)
  while ouvert[lecture_sortie] or ouvert[lecture_erreurs] or not fini
    if not fini
      r, s = unix.wait pid, unix.WNOHANG
      if r and r != 0
        fini = true
        statut = s
        fini_le = maintenant()
      elseif r == nil and s and type(s) == "userdata" and s\errno() == unix.ECHILD
        fini = true
        statut = nil
        fini_le = maintenant()
    courante = maintenant()
    if not fini and not depasse and courante >= echeance
      depasse = true
      tue_le = courante
      if not unix.kill(-pid, unix.SIGTERM)
        unix.kill(pid, unix.SIGTERM)
    if depasse and not fini and tue_le and courante >= tue_le + 2 and not tue_fort
      tue_fort = true
      if not unix.kill(-pid, unix.SIGKILL)
        unix.kill(pid, unix.SIGKILL)
    if fini and fini_le and courante >= fini_le + 1 and (ouvert[lecture_sortie] or ouvert[lecture_erreurs])
      -- Le fils est fini mais un petit-fils garde un tuyau : on n'attend pas.
      if ouvert[lecture_sortie]
        ouvert[lecture_sortie] = nil
        unix.close(lecture_sortie)
      if ouvert[lecture_erreurs]
        ouvert[lecture_erreurs] = nil
        unix.close(lecture_erreurs)
      break
    if ouvert[lecture_sortie] or ouvert[lecture_erreurs]
      attente = 100
      if not depasse and not fini
        reste_ms = math.floor((echeance - courante) * 1000)
        if reste_ms < attente
          attente = math.max(reste_ms, 0)
      carte = {}
      if ouvert[lecture_sortie]
        carte[lecture_sortie] = unix.POLLIN
      if ouvert[lecture_erreurs]
        carte[lecture_erreurs] = unix.POLLIN
      evenements, erreur_poll = unix.poll(carte, attente)
      if type(evenements) == "table"
        if ouvert[lecture_sortie] and evenements[lecture_sortie]
          lire_fd(lecture_sortie)
        if ouvert[lecture_erreurs] and evenements[lecture_erreurs]
          lire_fd(lecture_erreurs)
      elseif not (erreur_poll and type(erreur_poll) == "userdata" and erreur_poll\errno() == unix.EINTR)
        unix.nanosleep(0, 10000000)
    else
      unix.nanosleep(0, 20000000)
  if ouvert[lecture_sortie]
    unix.close(lecture_sortie)
    ouvert[lecture_sortie] = nil
  if ouvert[lecture_erreurs]
    unix.close(lecture_erreurs)
    ouvert[lecture_erreurs] = nil
  while not fini
    r, s = unix.wait(pid)
    if r
      fini = true
      statut = s
      break
    if not s or type(s) != "userdata" or s\errno() != unix.EINTR
      break
  code = nil
  if not depasse and type(statut) == "number"
    if unix.WIFEXITED(statut)
      code = unix.WEXITSTATUS(statut)
    elseif unix.WIFSIGNALED(statut)
      code = 128 + unix.WTERMSIG(statut)
  resultat = {
    code: code
    sortie: table.concat(morceaux_sortie)
    erreurs: table.concat(morceaux_erreurs)
  }
  if depasse
    resultat.delai_depasse = true
  if tronque
    resultat.tronque = true
  resultat

M.lancer = (git, arguments, options) ->
  lancer_interne(git, arguments, options)

-- ---------------------------------------------------------------------------
-- Exécution dans un dépôt, validations de références et de chemins

executer = (git, dossier, arguments, options) ->
  tous = {}
  if dossier
    tous[#tous + 1] = "-C"
    tous[#tous + 1] = dossier
  for _, argument in ipairs arguments or {}
    tous[#tous + 1] = argument
  M.lancer(git, tous, options or {})

executer_ok = (git, dossier, arguments, options, messages) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  options = options or {}
  resultat = executer(git, dossier, arguments, options)
  if resultat.code == 0
    return resultat
  echec_depuis(resultat, messages, options.jeton, options.utilisateur)

id_valide = (id) ->
  type(id) == "string" and #id >= 7 and #id <= 64 and id\match("^[%x]+$") != nil

valider_reference = (git, reference) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  if type(reference) != "string" or reference == ""
    return nil, fabriquer_erreur("refuse", "La référence est vide.", "")
  if reference\sub(1, 1) == "-"
    return nil, fabriquer_erreur("refuse", "La référence ne doit pas commencer par un tiret.", "")
  if reference == "HEAD"
    return reference
  if id_valide(reference)
    return reference
  resultat = executer(git, nil, { "check-ref-format", "--branch", reference }, {})
  if resultat.code == 0
    return reference
  nil, fabriquer_erreur("refuse", "La référence demandée n'est pas un nom valable.", nettoyer_details(resultat.erreurs))

valider_nom_branche = (git, nom) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  if type(nom) != "string" or nom == ""
    return nil, fabriquer_erreur("refuse", "Le nom de branche est vide.", "")
  if nom\sub(1, 1) == "-"
    return nil, fabriquer_erreur("refuse", "Le nom de branche ne doit pas commencer par un tiret.", "")
  if nom == "@" or contient(nom, "@{") or nom\sub(1, 5) == "refs/"
    return nil, fabriquer_erreur("refuse", "Le nom de branche n'est pas valable.", "")
  resultat = executer(git, nil, { "check-ref-format", "--branch", nom }, {})
  if resultat.code == 0
    return nom
  nil, fabriquer_erreur("refuse", "Le nom de branche n'est pas valable.", nettoyer_details(resultat.erreurs))

chemin_valide = (chemin) ->
  if type(chemin) != "string" or chemin == ""
    return false
  if chemin\sub(1, 1) == "/"
    return false
  if chemin\match("^%a:")
    return false
  if chemin\find("%c")
    return false
  if chemin == ".git" or chemin\sub(1, 5) == ".git/"
    return false
  for _, segment in ipairs separer(chemin, "/")
    if segment == ".."
      return false
  true

valider_chemins = (chemins) ->
  if type(chemins) != "table" or #chemins == 0
    return nil, fabriquer_erreur("refuse", "Indiquez au moins un fichier.", "")
  for _, chemin in ipairs chemins
    if not chemin_valide(chemin)
      return nil, fabriquer_erreur("refuse", "Le chemin « " .. chaine(chemin) .. " » n'est pas valable dans le dépôt.", "")
  chemins

valider_nom_personne = (nom) ->
  if type(nom) != "string" or nettoyer(nom) == "" or nom\find("%c")
    return nil, fabriquer_erreur("refuse", "Le nom est vide ou invalide.", "")
  nom

valider_courriel = (courriel) ->
  if type(courriel) != "string" or courriel == "" or courriel\find("%c") or courriel\find("%s")
    return nil, fabriquer_erreur("refuse", "Le courriel est invalide.", "")
  if courriel\find("<", 1, true) or courriel\find(">", 1, true)
    return nil, fabriquer_erreur("refuse", "Le courriel ne doit pas contenir « < » ni « > ».", "")
  if not courriel\find("@", 1, true)
    return nil, fabriquer_erreur("refuse", "Le courriel doit contenir un « @ ».", "")
  if courriel\sub(1, 1) == "@" or courriel\sub(-1) == "@"
    return nil, fabriquer_erreur("refuse", "Le courriel est invalide.", "")
  courriel

options_identite = (nom, courriel) ->
  config = {}
  if nom
    config[#config + 1] = { "user.name", tostring(nom) }
  if courriel
    config[#config + 1] = { "user.email", tostring(courriel) }
  { config: config }

resoudre_commit = (git, dossier, reference, messages) ->
  resultat, err = executer_ok(git, dossier, { "rev-parse", "--verify", "-q", reference .. "^{commit}" }, {}, messages)
  if not resultat
    return nil, err
  id = nettoyer(resultat.sortie)
  if id == ""
    return nil, fabriquer_erreur("absent", "La validation demandée est introuvable.", "")
  id

ensemble_pousse = (git, dossier) ->
  ensemble = {}
  if not git_est_prepare(git)
    return ensemble
  resultat = executer(git, dossier, { "rev-list", "--remotes" }, {})
  if resultat.code == 0
    for _, ligne in ipairs separer_lignes(resultat.sortie)
      id = nettoyer(ligne)
      if id != ""
        ensemble[id] = true
  ensemble

branche_courante = (git, dossier) ->
  if not git_est_prepare(git)
    return nil
  resultat = executer(git, dossier, { "symbolic-ref", "-q", "--short", "HEAD" }, {})
  if resultat.code == 0
    nom = nettoyer(resultat.sortie)
    if nom != ""
      return nom
  return nil

branche_defaut_connue = (git, dossier) ->
  if not git_est_prepare(git)
    return nil
  resultat = executer(git, dossier, { "symbolic-ref", "-q", "--short", "refs/remotes/origin/HEAD" }, {})
  if resultat.code == 0
    complet = nettoyer(resultat.sortie)
    if complet != ""
      position = complet\find("/", 1, true)
      if position
        return complet\sub(position + 1)
      return complet
  return nil

M.principale_locale = (git, dossier) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  resultat = executer(git, dossier, { "config", "--local", "--get", "scriptorium.principale" }, {})
  if resultat.code == 0
    nom = nettoyer(resultat.sortie)
    if nom != ""
      return nom
  return nil

-- ---------------------------------------------------------------------------
-- Lecture de l'état (porcelain v2)

champs_et_reste = (texte, nombre) ->
  r = {}
  pos = 1
  for _ = 1, nombre
    -- En porcelain v2, les champs sont séparés par exactement une espace :
    -- le reste commence donc juste après la dernière, et un nom de fichier
    -- commençant par une espace la garde.
    suivant = texte\find(" ", pos, true)
    if not suivant
      return r, ""
    r[#r + 1] = texte\sub(pos, suivant - 1)
    pos = suivant + 1
  r, texte\sub(pos)

genre_depuis_xy = (xy, renommage) ->
  x = xy\sub(1, 1)
  y = xy\sub(2, 2)
  if x == "U" or y == "U" or xy == "DD" or xy == "AA"
    return "conflit"
  if renommage and (x == "R" or x == "C" or y == "R" or y == "C")
    return "renomme"
  if x == "A"
    return "nouveau"
  if x == "D" or y == "D"
    return "supprime"
  "modifie"

analyser_statut = (texte) ->
  etat = { fichiers: {}, avance: 0, retard: 0, detachee: false }
  internes = {}
  jetons = separer(texte, "\0")
  i = 1
  while i <= #jetons
    jeton = jetons[i]
    if jeton == ""
      i += 1
      continue
    prefixe = jeton\sub(1, 2)
    if prefixe == "# "
      cle, valeur = jeton\sub(3)\match("^([^%s]+)%s+(.*)$")
      if cle == "branch.oid"
        if valeur != "(initial)"
          etat.tete = valeur
      elseif cle == "branch.head"
        if valeur and valeur\match("^%(detached")
          etat.detachee = true
        else
          etat.branche = valeur
      elseif cle == "branch.upstream"
        etat.amont = valeur
      elseif cle == "branch.ab" and valeur
        a, r = valeur\match("^%+(%d+)%s+%-(%d+)$")
        etat.avance = tonumber(a) or 0
        etat.retard = tonumber(r) or 0
    elseif prefixe == "1 "
      champs, chemin = champs_et_reste(jeton, 8)
      xy = champs[2] or ""
      genre = genre_depuis_xy(xy, false)
      etat.fichiers[#etat.fichiers + 1] = { chemin: chemin, genre: genre }
      internes[#internes + 1] = { type: "1", xy: xy, chemin: chemin, genre: genre }
    elseif prefixe == "2 "
      champs, chemin = champs_et_reste(jeton, 9)
      xy = champs[2] or ""
      i += 1
      ancien = jetons[i] or ""
      genre = genre_depuis_xy(xy, true)
      if genre == "nouveau" or genre == "modifie" or genre == "supprime"
        genre = "renomme"
      entree = { chemin: chemin, genre: genre }
      if genre == "conflit"
        entree = { chemin: chemin, genre: genre }
      else
        entree.ancien = ancien
      etat.fichiers[#etat.fichiers + 1] = entree
      internes[#internes + 1] = { type: "2", xy: xy, chemin: chemin, ancien: ancien, genre: genre }
    elseif prefixe == "u "
      champs, chemin = champs_et_reste(jeton, 10)
      xy = champs[2] or ""
      etat.fichiers[#etat.fichiers + 1] = { chemin: chemin, genre: "conflit" }
      internes[#internes + 1] = { type: "u", xy: xy, chemin: chemin, genre: "conflit" }
    elseif prefixe == "? "
      chemin = jeton\sub(3)
      etat.fichiers[#etat.fichiers + 1] = { chemin: chemin, genre: "nouveau" }
      internes[#internes + 1] = { type: "?", xy: "??", chemin: chemin, genre: "nouveau" }
    i += 1
  if etat.amont
    position = etat.amont\find("/", 1, true)
    if position
      etat.origine = etat.amont\sub(1, position - 1)
      etat.distant = etat.origine
  etat.internes = internes
  etat

etat_interne = (git, dossier, arguments_extra) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  if type(dossier) != "string" or dossier == ""
    return nil, fabriquer_erreur("absent", "Le dossier du dépôt est invalide.", "")
  arguments = { "status", "--porcelain=v2", "--branch", "-z", "--untracked-files=all" }
  if arguments_extra
    for _, argument in ipairs arguments_extra
      arguments[#arguments + 1] = argument
  resultat, err = executer_ok(git, dossier, arguments, {}, {
    absent: "Ce dossier n'est pas un dépôt dont l'historique peut être lu."
  })
  if not resultat
    return nil, err
  analyser_statut(resultat.sortie)

statut_sans_internes = (etat) ->
  r = {}
  for cle, valeur in pairs etat
    if cle != "internes"
      r[cle] = valeur
  r

arbre_propre = (etat) ->
  #etat.fichiers == 0

modifications_suivies = (etat) ->
  r = {}
  for _, entree in ipairs etat.internes or {}
    if entree.type != "?"
      r[#r + 1] = entree
  r

M.est_depot = (dossier) ->
  if type(dossier) != "string" or dossier == ""
    return false
  est_dossier_reel(joindre(dossier, ".git"))

M.etat = (git, dossier) ->
  etat, err = etat_interne(git, dossier)
  if not etat
    return nil, err
  statut_sans_internes(etat)

-- ---------------------------------------------------------------------------
-- Exclusions gérées dans .git/info/exclude

M.exclure = (dossier, motifs) ->
  if type(dossier) != "string" or dossier == "" or not M.est_depot(dossier)
    return nil, fabriquer_erreur("absent", "Ce dossier n'est pas un dépôt : les exclusions ne peuvent pas être écrites.", "")
  if type(motifs) != "table"
    return nil, fabriquer_erreur("refuse", "La liste des exclusions est invalide.", "")
  propres = {}
  for _, motif in ipairs motifs
    if type(motif) != "string" or motif == "" or motif\find("%c")
      return nil, fabriquer_erreur("refuse", "Une exclusion est invalide.", "")
    propres[#propres + 1] = motif
  info = joindre(dossier, ".git/info")
  unless creer_dossier(info)
    if not est_dossier(info)
      return nil, fabriquer_erreur("git", "Le dossier des exclusions ne peut pas être créé.", "")
  chemin_exclude = joindre(info, "exclude")
  contenu = lire_fichier(chemin_exclude)
  if contenu == false
    contenu = ""
  conservees = {}
  dans_bloc = false
  for _, ligne in ipairs separer_lignes(contenu)
    if ligne == MARQUE_DEBUT
      dans_bloc = true
      continue
    if dans_bloc
      if ligne == MARQUE_FIN
        dans_bloc = false
      continue
    conservees[#conservees + 1] = ligne
  bloc = { MARQUE_DEBUT }
  for _, motif in ipairs propres
    bloc[#bloc + 1] = motif
  bloc[#bloc + 1] = MARQUE_FIN
  toutes = {}
  for _, ligne in ipairs conservees
    toutes[#toutes + 1] = ligne
  for _, ligne in ipairs bloc
    toutes[#toutes + 1] = ligne
  unless ecrire_fichier(chemin_exclude, table.concat(toutes, "\n") .. "\n")
    return nil, fabriquer_erreur("git", "Les exclusions ne peuvent pas être écrites.", "")
  true

-- ---------------------------------------------------------------------------
-- Création et clonage

M.initialiser = (git, dossier, options) ->
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  if type(dossier) != "string" or dossier == ""
    return nil, fabriquer_erreur("refuse", "Le dossier du nouveau dépôt est invalide.", "")
  if existe_entree(dossier) and not est_dossier(dossier)
    return nil, fabriquer_erreur("refuse", "Le dossier du nouveau dépôt existe déjà et n'est pas un dossier.", "")
  branche = options.branche
  if type(branche) != "string" or branche == ""
    branche = "main"
  branche = branche\match("^%s*(.-)%s*$")
  if branche == ""
    branche = "main"
  branche_validee, err_branche = valider_nom_branche(git, branche)
  if not branche_validee
    return nil, err_branche
  argument = dossier
  if argument\sub(1, 1) == "-"
    argument = "./" .. argument
  resultat, err = executer_ok(git, nil, { "init", "-b", branche_validee, argument }, {})
  if not resultat
    return nil, err
  exclu, err_exclure = M.exclure(dossier, MOTIFS_DEFAUT)
  if not exclu
    return nil, err_exclure
  res_cfg, err_cfg = executer_ok(git, dossier, { "config", "--local", "scriptorium.principale", branche_validee }, {})
  if not res_cfg
    return nil, err_cfg
  true

M.cloner = (git, adresse, cible, options) ->
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  adresse_normale, err_adresse = valider_adresse(adresse)
  if not adresse_normale
    return nil, err_adresse
  if type(cible) != "string" or cible == ""
    return nil, fabriquer_erreur("refuse", "Le dossier de destination du clonage est invalide.", "")
  if existe_entree(cible)
    unless est_dossier_reel(cible) and dossier_vide(cible)
      return nil, fabriquer_erreur("refuse", "Le dossier de destination existe déjà et n'est pas vide : le clonage est refusé.", "")
  parent = parent_de(cible)
  if parent != ""
    unless creer_dossier(parent)
      if not est_dossier(parent)
        return nil, fabriquer_erreur("git", "Le dossier parent de la destination ne peut pas être créé.", "")
  temporaire = joindre(parent, nom_temporaire(".scriptorium-clone"))
  unless creer_dossier(temporaire)
    if not est_dossier(temporaire)
      return nil, fabriquer_erreur("git", "Le dossier temporaire de clonage ne peut pas être créé.", "")
  delai = options.delai
  if type(delai) != "number"
    delai = 600
  resultat = M.lancer(git, { "clone", adresse_normale, temporaire }, {
    jeton: options.jeton
    utilisateur: options.utilisateur
    adresse: adresse_normale
    delai: delai
  })
  if resultat.code != 0
    effacer(temporaire)
    return echec_depuis(resultat, {
      acces: "Le clonage a été refusé pour des raisons d'accès : vérifiez le jeton."
      reseau: "Le dépôt est injoignable : vérifiez votre connexion ou l'adresse."
    }, options.jeton, options.utilisateur)
  renomme, erreur_renommage = systeme.renommer temporaire, cible
  if not renomme and est_dossier_reel(cible) and dossier_vide(cible)
    unix.rmdir(cible)
    renomme, erreur_renommage = systeme.renommer temporaire, cible
  if not renomme
    effacer(temporaire)
    return nil, fabriquer_erreur("git", "Le clonage terminé ne peut pas être mis en place.", tostring(erreur_renommage))
  exclu, err_exclure = M.exclure(cible, MOTIFS_DEFAUT)
  if not exclu
    effacer(cible)
    return nil, err_exclure
  true

-- ---------------------------------------------------------------------------
-- Validation, abandon, retour et recul

M.valider = (git, dossier, options) ->
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  chemins, err_chemins = valider_chemins(options.chemins)
  if not chemins
    return nil, err_chemins
  if type(options.message) != "string" or nettoyer(options.message) == ""
    return nil, fabriquer_erreur("refuse", "Le message de validation est vide.", "")
  nom, err_nom = valider_nom_personne(options.nom)
  if not nom
    return nil, err_nom
  courriel, err_courriel = valider_courriel(options.courriel)
  if not courriel
    return nil, err_courriel
  arguments_ajout = { "--literal-pathspecs", "add", "--" }
  for _, chemin in ipairs chemins
    arguments_ajout[#arguments_ajout + 1] = chemin
  resultat_ajout, err_ajout = executer_ok(git, dossier, arguments_ajout, {}, {
    absent: "Un des fichiers à valider est introuvable ou non suivi."
  })
  if not resultat_ajout
    return nil, err_ajout
  arguments_commit = { "--literal-pathspecs", "commit", "-m", options.message, "--" }
  for _, chemin in ipairs chemins
    arguments_commit[#arguments_commit + 1] = chemin
  options_commit = options_identite(nom, courriel)
  resultat_commit, err_commit = executer_ok(git, dossier, arguments_commit, options_commit, {
    rien: "Aucun changement à valider pour ces fichiers."
  })
  if not resultat_commit
    return nil, err_commit
  id, err_id = resoudre_commit(git, dossier, "HEAD", {
    git: "La validation est faite mais son identifiant est illisible."
  })
  if not id
    return nil, err_id
  id

M.abandonner = (git, dossier, chemins) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  chemins_valides, err_chemins = valider_chemins(chemins)
  if not chemins_valides
    return nil, err_chemins
  etat, err_etat = etat_interne(git, dossier)
  if not etat
    return nil, err_etat
  for _, entree in ipairs etat.internes
    vise = false
    for _, chemin in ipairs chemins_valides
      if entree.chemin == chemin or entree.chemin\sub(1, #chemin + 1) == chemin .. "/"
        vise = true
        break
    nouveau = entree.type == "?" or ((entree.xy\sub(1, 1) == "A") and entree.type == "1")
    if vise and nouveau
      return nil, fabriquer_erreur("refuse", "Le fichier « " .. entree.chemin .. " » n'a pas encore été validé : il ne peut pas être abandonné, supprimez-le vous même si besoin.", "")
  arguments = { "--literal-pathspecs", "restore", "--source=HEAD", "--staged", "--worktree", "--" }
  for _, chemin in ipairs chemins_valides
    arguments[#arguments + 1] = chemin
  resultat, err = executer_ok(git, dossier, arguments, {}, {
    modifie: "Les fichiers choisis ne peuvent pas être ramenés à leur dernière validation."
    absent: "Un des fichiers choisis est introuvable dans la dernière validation."
  })
  if not resultat
    return nil, err
  true

M.revenir = (git, dossier, id, options) ->
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  if not id_valide(id)
    return nil, fabriquer_erreur("refuse", "L'identifiant de la validation à annuler n'est pas valable.", "")
  nom, err_nom = valider_nom_personne(options.nom)
  if not nom
    return nil, err_nom
  courriel, err_courriel = valider_courriel(options.courriel)
  if not courriel
    return nil, err_courriel
  parents_res, err_parents = executer_ok(git, dossier, { "rev-list", "--parents", "-n", "1", id }, {}, {
    absent: "La validation à annuler est introuvable."
  })
  if not parents_res
    return nil, err_parents
  parents = separer(nettoyer(premiere_ligne(parents_res.sortie)), " ")
  nombre_parents = 0
  for _, parent in ipairs parents
    if parent != ""
      nombre_parents += 1
  if nombre_parents > 2
    return nil, fabriquer_erreur("refuse", "Cette validation est une fusion : son retour est refusé.", "")
  options_revert = options_identite(nom, courriel)
  resultat = executer(git, dossier, { "revert", "--no-edit", id }, options_revert)
  if resultat.code == 0
    return true
  texte = chaine(resultat.erreurs) .. "\n" .. chaine(resultat.sortie)
  en_cours = existe_entree(joindre(dossier, ".git/REVERT_HEAD")) or
    existe_entree(joindre(dossier, ".git/sequencer"))
  conflit = contient(texte, "CONFLICT") or contient(texte, "Automatic merge failed") or
    (contient(texte, "could not revert") and en_cours)
  fichiers_conf = {}
  etat_conf = etat_interne(git, dossier)
  if etat_conf
    for _, entree in ipairs etat_conf.fichiers
      if entree.genre == "conflit"
        fichiers_conf[#fichiers_conf + 1] = entree.chemin
  if en_cours
    executer(git, dossier, { "revert", "--abort" }, {})
  if conflit
    err = fabriquer_erreur("conflit", "Le retour de cette validation entre en conflit avec les suivantes : le dépôt n'a pas changé.", nettoyer_details(texte))
    err.fichiers = fichiers_conf
    return nil, err
  echec_depuis(resultat, {}, nil, nil)

M.reculer = (git, dossier, id, options) ->
  if options == true
    options = { garder: true }
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  if not id_valide(id)
    return nil, fabriquer_erreur("refuse", "L'identifiant du commit visé n'est pas valable.", "")
  cible, err_cible = resoudre_commit(git, dossier, id, {
    absent: "La validation visée est introuvable."
  })
  if not cible
    return nil, err_cible
  tete, err_tete = resoudre_commit(git, dossier, "HEAD", {
    absent: "Ce dépôt n'a encore aucune validation."
  })
  if not tete
    return nil, err_tete
  if cible == tete
    return nil, fabriquer_erreur("rien", "La branche est déjà à cette validation : rien à reculer.", "")
  ancetre = executer(git, dossier, { "merge-base", "--is-ancestor", cible, "HEAD" }, {})
  if ancetre.code != 0
    return nil, fabriquer_erreur("refuse", "Cette validation ne fait pas partie de l'historique de la branche courante.", "")
  retirees_res, err_retirees = executer_ok(git, dossier, { "rev-list", cible .. "..HEAD" }, {})
  if not retirees_res
    return nil, err_retirees
  connus = ensemble_pousse(git, dossier)
  for _, ligne in ipairs separer_lignes(retirees_res.sortie)
    retire = nettoyer(ligne)
    if retire != "" and connus[retire]
      return nil, fabriquer_erreur("pousse", "Une des validations retirées a déjà été envoyée : le recul est refusé pour ne pas réécrire l'historique distant.", "")
  unless options.garder
    etat, err_etat = etat_interne(git, dossier)
    if not etat
      return nil, err_etat
    if #modifications_suivies(etat) > 0
      return nil, fabriquer_erreur("modifie", "Des fichiers suivis ont des modifications non validées : validez-les, abandonnez-les ou demandez de les garder.", "")
  arguments = { "reset", options.garder and "--mixed" or "--hard", cible }
  resultat, err = executer_ok(git, dossier, arguments, {}, {
    modifie: "Des modifications en attente empêchent le recul."
  })
  if not resultat
    return nil, err
  true

-- ---------------------------------------------------------------------------
-- Historique et différences

M.historique = (git, dossier, options) ->
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  nombre = options.nombre
  if nombre == nil
    nombre = 50
  depuis = options.depuis
  if depuis == nil
    depuis = 0
  if type(nombre) != "number" or nombre < 0 or nombre != math.floor(nombre)
    return nil, fabriquer_erreur("refuse", "Le nombre de validations demandées est invalide.", "")
  if type(depuis) != "number" or depuis < 0 or depuis != math.floor(depuis)
    return nil, fabriquer_erreur("refuse", "La position de départ dans l'historique est invalide.", "")
  reference = "HEAD"
  reference_fournie = false
  if options.reference != nil
    reference_fournie = true
    validee, err_ref = valider_reference(git, options.reference)
    if not validee
      return nil, err_ref
    reference = validee
  format = "%x1e%H%x00%h%x00%an%x00%ae%x00%at%x00%s%x00%b%x00%P"
  arguments = { "log", "--format=" .. format, "-n", tostring(nombre), "--skip=" .. tostring(depuis), reference, "--" }
  resultat = executer(git, dossier, arguments, {})
  if resultat.code != 0
    if not reference_fournie
      tete = executer(git, dossier, { "rev-parse", "--verify", "-q", "HEAD" }, {})
      if tete.code != 0
        return {}
    return echec_depuis(resultat, {
      absent: "La référence demandée est introuvable dans l'historique."
    })
  connus = ensemble_pousse(git, dossier)
  liste = {}
  for _, morceau in ipairs separer(resultat.sortie, "\x1e")
    if morceau == "" or morceau == "\n"
      continue
    champs = separer(morceau, "\0")
    if #champs < 8
      continue
    parents = {}
    for _, parent in ipairs separer(nettoyer(champs[8]), " ")
      if parent != ""
        parents[#parents + 1] = parent
    liste[#liste + 1] = {
      id: champs[1]
      court: champs[2]
      auteur: champs[3]
      courriel: champs[4]
      temps: tonumber(champs[5]) or 0
      sujet: champs[6]
      corps: chaine(champs[7])\gsub("\n+$", "")
      parents: parents
      pousse: connus[champs[1]] and true or false
    }
  liste

diff_interne = (git, dossier, de, a, chemin, options) ->
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  if chemin != nil and not chemin_valide(chemin)
    return nil, fabriquer_erreur("refuse", "Le chemin « " .. chaine(chemin) .. " » n'est pas valable dans le dépôt.", "")
  if a and not de
    return nil, fabriquer_erreur("refuse", "Indiquez les deux extrémités de la comparaison.", "")
  de_valide = nil
  a_valide = nil
  if de
    de_valide, err_de = valider_reference(git, de)
    if not de_valide
      return nil, err_de
  if a
    a_valide, err_a = valider_reference(git, a)
    if not a_valide
      return nil, err_a
  if not de_valide
    tete = executer(git, dossier, { "rev-parse", "--verify", "-q", "HEAD" }, {})
    if tete.code == 0
      de_valide = "HEAD"
  arguments = { "--literal-pathspecs", "diff", "--no-ext-diff", "--no-textconv", "--no-color" }
  if de_valide
    arguments[#arguments + 1] = de_valide
  if a_valide
    arguments[#arguments + 1] = a_valide
  if chemin
    arguments[#arguments + 1] = "--"
    arguments[#arguments + 1] = chemin
  options_lancer = {}
  if type(options.max) == "number"
    options_lancer.max = options.max
  resultat, err = executer_ok(git, dossier, arguments, options_lancer, {
    absent: "Une des extrémités de la comparaison est introuvable."
  })
  if not resultat
    return nil, err
  arguments_stats = { "--literal-pathspecs", "diff", "--numstat", "-z", "--no-ext-diff", "--no-textconv", "--no-color" }
  if de_valide
    arguments_stats[#arguments_stats + 1] = de_valide
  if a_valide
    arguments_stats[#arguments_stats + 1] = a_valide
  if chemin
    arguments_stats[#arguments_stats + 1] = "--"
    arguments_stats[#arguments_stats + 1] = chemin
  fichiers = {}
  stats, err_stats = executer_ok(git, dossier, arguments_stats, {}, {
    absent: "Une des extrémités de la comparaison est introuvable."
  })
  if not stats
    return nil, err_stats
  jetons = separer(stats.sortie, "\0")
  i = 1
  while i <= #jetons
    jeton = jetons[i]
    if jeton == ""
      i += 1
      continue
    ajouts_txt, retraits_txt, chemin_entree = jeton\match("^([%-%d]+)\t([%-%d]+)\t(.*)$")
    if not ajouts_txt
      i += 1
      continue
    binaire = ajouts_txt == "-"
    entree = {
      chemin: chemin_entree
      ajouts: binaire and 0 or tonumber(ajouts_txt) or 0
      retraits: binaire and 0 or tonumber(retraits_txt) or 0
      binaire: binaire
    }
    if chemin_entree == ""
      ancien = jetons[i + 1] or ""
      nouveau = jetons[i + 2] or ""
      entree.chemin = nouveau
      entree.ancien = ancien
      i += 3
    else
      i += 1
    fichiers[#fichiers + 1] = entree
  { texte: resultat.sortie, tronque: resultat.tronque and true or false, fichiers: fichiers }

M.diff = (git, dossier, options) ->
  options = options or {}
  diff_interne(git, dossier, options.de, options.a, options.chemin, options)

M.montrer = (git, dossier, id) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  if not id_valide(id)
    return nil, fabriquer_erreur("refuse", "L'identifiant de la validation n'est pas valable.", "")
  resultat, err = executer_ok(git, dossier, { "rev-list", "--parents", "-n", "1", id }, {}, {
    absent: "La validation demandée est introuvable."
  })
  if not resultat
    return nil, err
  jetons = separer(nettoyer(premiere_ligne(resultat.sortie)), " ")
  de = jetons[2]
  if not de or de == ""
    de = ARBRE_VIDE
  diff_interne(git, dossier, de, id, nil, {})

-- ---------------------------------------------------------------------------
-- Branches

analyser_refs = (texte, est_distante, branche_courante_nom) ->
  r = {}
  for _, ligne in ipairs separer_lignes(texte)
    if ligne == ""
      continue
    champs = separer(ligne, "\0")
    if #champs < 7
      continue
    if champs[7] != ""
      continue
    nom = champs[1]
    track = champs[3] or ""
    avance = tonumber((track\match("ahead (%d+)"))) or 0
    retard = tonumber((track\match("behind (%d+)"))) or 0
    entree = {
      nom: nom
      amont: champs[2] != "" and champs[2] or nil
      avance: avance
      retard: retard
      tete: champs[4]
      temps: tonumber(champs[5]) or 0
      sujet: champs[6]
    }
    if est_distante
      position = nom\find("/", 1, true)
      entree.distant = position and nom\sub(1, position - 1) or nom
    else
      entree.courante = branche_courante_nom != nil and nom == branche_courante_nom
    r[#r + 1] = entree
  r

FORMAT_REFS = "%(refname:short)%00%(upstream:short)%00%(upstream:track)%00%(objectname)%00%(committerdate:unix)%00%(subject)%00%(symref)"

-- Compte les commits atteignables depuis <branche> mais pas depuis les autres
-- refs (branches, remotes, tags). Rend une erreur si git échoue, jamais 0.
M.commits_uniques = (git, dossier, branche) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  branche_valide, err_b = valider_nom_branche(git, branche)
  if not branche_valide
    return nil, err_b
  -- vérifier que la branche existe
  ok_ref = executer(git, dossier, { "rev-parse", "--verify", "-q", "refs/heads/" .. branche_valide }, {})
  if not ok_ref or ok_ref.code != 0
    return nil, fabriquer_erreur("absent", "La branche demandée est introuvable.", "")
  resultat, err = executer_ok(git, dossier, { "rev-list", "--count", "refs/heads/" .. branche_valide, "--not", "--exclude=" .. branche_valide, "--branches", "--remotes", "--tags" }, {})
  if not resultat
    return nil, err
  n = tonumber((tostring(resultat.sortie or ""))\match("(%d+)"))
  if not n
    return nil, fabriquer_erreur("git", "Impossible de compter les versions de cette branche.", tostring(resultat.sortie))
  n

M.branches = (git, dossier) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  courante = branche_courante(git, dossier)
  locales_res, err_locales = executer_ok(git, dossier, { "for-each-ref", "--format=" .. FORMAT_REFS, "refs/heads" }, {}, {
    absent: "Ce dossier n'est pas un dépôt."
  })
  if not locales_res
    return nil, err_locales
  distantes_res, err_distantes = executer_ok(git, dossier, { "for-each-ref", "--format=" .. FORMAT_REFS, "refs/remotes" }, {})
  if not distantes_res
    return nil, err_distantes
  locales = analyser_refs(locales_res.sortie, false, courante)
  defaut = branche_defaut_connue(git, dossier)
  noms_locaux = {}
  for _, b in ipairs(locales or {})
    noms_locaux[b.nom] = true
  if defaut == nil
    principale = M.principale_locale(git, dossier)
    if type(principale) == "string" and principale != "" and noms_locaux[principale]
      defaut = principale
    elseif noms_locaux["main"]
      defaut = "main"
    elseif noms_locaux["master"]
      defaut = "master"
  {
    locales: locales
    distantes: analyser_refs(distantes_res.sortie, true, courante)
    defaut: defaut
  }

ACCENTS_SIMPLES = {
  { "à", "a" }, { "á", "a" }, { "â", "a" }, { "ä", "a" }, { "ã", "a" }, { "å", "a" }
  { "À", "a" }, { "Á", "a" }, { "Â", "a" }, { "Ä", "a" }, { "Ã", "a" }, { "Å", "a" }
  { "æ", "ae" }, { "Æ", "ae" }, { "œ", "oe" }, { "Œ", "oe" }
  { "ç", "c" }, { "Ç", "c" }
  { "è", "e" }, { "é", "e" }, { "ê", "e" }, { "ë", "e" }, { "È", "e" }, { "É", "e" }, { "Ê", "e" }, { "Ë", "e" }
  { "ì", "i" }, { "í", "i" }, { "î", "i" }, { "ï", "i" }, { "Ì", "i" }, { "Í", "i" }, { "Î", "i" }, { "Ï", "i" }
  { "ñ", "n" }, { "Ñ", "n" }
  { "ò", "o" }, { "ó", "o" }, { "ô", "o" }, { "ö", "o" }, { "õ", "o" }
  { "Ò", "o" }, { "Ó", "o" }, { "Ô", "o" }, { "Ö", "o" }, { "Õ", "o" }
  { "ù", "u" }, { "ú", "u" }, { "û", "u" }, { "ü", "u" }, { "Ù", "u" }, { "Ú", "u" }, { "Û", "u" }, { "Ü", "u" }
  { "ý", "y" }, { "ÿ", "y" }, { "Ý", "y" }, { "Ÿ", "y" }
  { "ß", "ss" }
}

simplifier_nom = (texte) ->
  if type(texte) != "string"
    return ""
  s = texte\lower()
  for _, paire in ipairs ACCENTS_SIMPLES
    s = s\gsub(paire[1], paire[2])
  s = s\gsub("[\128-\255]+", "")
  s = s\gsub("[^a-z0-9/]+", "-")
  for _ = 1, 3
    s = s\gsub("/+", "/")
    s = s\gsub("-+", "-")
    s = s\gsub("/%-", "/")
    s = s\gsub("%-/", "/")
  s = s\gsub("^[-/]+", "")
  s = s\gsub("[-/]+$", "")
  s

noms_branches_connus = (git, dossier) ->
  noms = {}
  locales_res, err_locales = executer_ok(git, dossier, { "for-each-ref", "--format=%(refname:short)%00%(symref)", "refs/heads" }, {}, {
    absent: "Ce dossier n'est pas un dépôt."
  })
  if not locales_res
    return nil, err_locales
  for _, ligne in ipairs separer_lignes(locales_res.sortie)
    if ligne == ""
      continue
    champs = separer(ligne, "\0")
    if champs[1] and champs[2] == ""
      noms[#noms + 1] = champs[1]
  distantes_res, err_distantes = executer_ok(git, dossier, { "for-each-ref", "--format=%(refname:short)%00%(symref)", "refs/remotes" }, {})
  if not distantes_res
    return nil, err_distantes
  for _, ligne in ipairs separer_lignes(distantes_res.sortie)
    if ligne == ""
      continue
    champs = separer(ligne, "\0")
    if champs[1] and champs[2] == ""
      position = champs[1]\find("/", 1, true)
      if position
        noms[#noms + 1] = champs[1]\sub(position + 1)
  noms

M.nom_branche = (git, dossier, souhait, options) ->
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  connus, err_connus = noms_branches_connus(git, dossier)
  if not connus
    return nil, err_connus
  base = simplifier_nom(souhait)
  if base == ""
    base = "branche"
  validee = valider_nom_branche(git, base)
  if not validee
    base = "branche"
  for n = 1, 10000
    candidat = base
    if n > 1
      candidat = base .. "-" .. tostring(n)
    pris = false
    for _, nom in ipairs connus
      if nom == candidat or candidat\sub(1, #nom + 1) == nom .. "/" or nom\sub(1, #candidat + 1) == candidat .. "/"
        pris = true
        break
    if pris and options.exiger_libre
      return nil, fabriquer_erreur("existe", "Ce nom de branche existe déjà.", "")
    unless pris
      return candidat
  nil, fabriquer_erreur("refuse", "Aucun nom de branche libre n'a été trouvé.", "")

M.nom_branche_travail = (git, dossier, auteur, temps) ->
  simple = simplifier_nom(auteur)
  if simple == ""
    simple = "auteur"
  date = nil
  if temps == nil
    date = os.date("!%Y-%m-%d")
  elseif type(temps) == "number" or type(temps) == "table"
    date = os.date("!%Y-%m-%d", temps)
  else
    return nil, fabriquer_erreur("refuse", "La date de la branche de travail est invalide.", "")
  if not date
    return nil, fabriquer_erreur("refuse", "La date de la branche de travail est invalide.", "")
  M.nom_branche(git, dossier, "scriptorium/" .. simple .. "-" .. date)

branche_locale_existe = (git, dossier, nom) ->
  resultat = executer(git, dossier, { "rev-parse", "--verify", "-q", "refs/heads/" .. nom }, {})
  resultat.code == 0

M.creer_branche = (git, dossier, nom, options) ->
  if type(options) == "string"
    options = { depart: options }
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  nom_valide, err_nom = valider_nom_branche(git, nom)
  if not nom_valide
    return nil, err_nom
  depart = options.depart
  depart_valide = "HEAD"
  if depart != nil
    depart_valide, err_depart = valider_reference(git, depart)
    if not depart_valide
      return nil, err_depart
  if branche_locale_existe(git, dossier, nom_valide)
    return nil, fabriquer_erreur("existe", "La branche « " .. nom_valide .. " » existe déjà.", "")
  if options.basculer
    args = { "switch", "-c", nom_valide }
    if depart != nil
      args[#args + 1] = depart_valide
    resultat, err = executer_ok(git, dossier, args, {}, {
      refuse: "La branche ne peut pas être créée à partir de ce départ."
      absent: "Le départ de la nouvelle branche est introuvable."
    })
    if not resultat
      return nil, err
    return true
  resultat, err = executer_ok(git, dossier, { "branch", nom_valide, depart_valide }, {}, {
    refuse: "La branche ne peut pas être créée à partir de ce départ."
    absent: "Le départ de la nouvelle branche est introuvable."
  })
  if not resultat
    return nil, err
  true

M.changer_branche = (git, dossier, nom) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  nom_valide, err_nom = valider_nom_branche(git, nom)
  if not nom_valide
    return nil, err_nom
  etat, err_etat = etat_interne(git, dossier)
  if not etat
    return nil, err_etat
  unless arbre_propre(etat)
    return nil, fabriquer_erreur("modifie", "Des changements sont en attente : validez-les ou abandonnez-les avant de changer de branche.", "")
  cible = nom_valide
  if not branche_locale_existe(git, dossier, cible)
    distantes_res, err_distantes = executer_ok(git, dossier, { "for-each-ref", "--format=%(refname:short)%00%(symref)", "refs/remotes" }, {})
    if not distantes_res
      return nil, err_distantes
    choix = nil
    choix_origine = nil
    for _, ligne in ipairs separer_lignes(distantes_res.sortie)
      if ligne == ""
        continue
      champs = separer(ligne, "\0")
      complet = champs[1]
      if not complet or champs[2] != ""
        continue
      position = complet\find("/", 1, true)
      if not position
        continue
      court = complet\sub(position + 1)
      if court == nom_valide or complet == nom_valide
        if not choix
          choix = complet
        if complet\sub(1, position) == "origin/"
          choix_origine = complet
    choisi = choix_origine or choix
    unless choisi
      return nil, fabriquer_erreur("absent", "La branche « " .. nom_valide .. " » est introuvable, ici ou à distance.", "")
    position = choisi\find("/", 1, true)
    cible = choisi\sub(position + 1)
    resultat_branche, err_branche = executer_ok(git, dossier, { "branch", "--track", cible, choisi }, {})
    if not resultat_branche
      return nil, err_branche
  resultat, err = executer_ok(git, dossier, { "switch", cible }, {}, {
    modifie: "Des changements en attente empêchent de changer de branche."
    absent: "La branche demandée est introuvable."
  })
  if not resultat
    return nil, err
  true

M.supprimer_branche = (git, dossier, nom, options) ->
  if options == true
    options = { force: true }
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  nom_valide, err_nom = valider_nom_branche(git, nom)
  if not nom_valide
    return nil, err_nom
  if branche_courante(git, dossier) == nom_valide
    return nil, fabriquer_erreur("refuse", "La branche courante ne peut pas être supprimée.", "")
  unless branche_locale_existe(git, dossier, nom_valide)
    return nil, fabriquer_erreur("absent", "La branche « " .. nom_valide .. " » est introuvable.", "")
  unless options.force
    fusionnee = executer(git, dossier, { "merge-base", "--is-ancestor", nom_valide, "HEAD" }, {})
    poussee = false
    if fusionnee.code != 0
      id_branche = resoudre_commit(git, dossier, nom_valide, {})
      if id_branche and ensemble_pousse(git, dossier)[id_branche]
        poussee = true
    unless fusionnee.code == 0 or poussee
      return nil, fabriquer_erreur("refuse", "Cette branche contient des validations ni fusionnées ni envoyées : supprimez-la seulement en la forçant.", "")
  argument = "-d"
  if options.force
    argument = "-D"
  resultat, err = executer_ok(git, dossier, { "branch", argument, nom_valide }, {}, {
    refuse: "La branche ne peut pas être supprimée dans son état actuel."
  })
  if not resultat
    return nil, err
  true

-- ---------------------------------------------------------------------------
-- Distants, récupération, mise à jour et envoi

nom_distant_valide = (nom) ->
  type(nom) == "string" and nom\match("^[%w][%w%._%-]*$") != nil and not contient(nom, "..")

M.distant = (git, dossier, nom) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  if not nom_distant_valide(nom)
    return nil, fabriquer_erreur("refuse", "Le nom du dépôt distant est invalide.", "")
  resultat, err = executer_ok(git, dossier, { "remote", "get-url", nom }, {}, {
    absent: "Ce dépôt n'a pas de distant « " .. nom .. " »."
  })
  if not resultat
    return nil, err
  url = nettoyer(premiere_ligne(resultat.sortie))
  if url == ""
    return nil, fabriquer_erreur("absent", "Ce dépôt n'a pas de distant « " .. nom .. " ».", "")
  url

M.regler_distant = (git, dossier, nom, adresse) ->
  if not git_est_prepare(git)
    return nil, erreur_git()
  if not nom_distant_valide(nom)
    return nil, fabriquer_erreur("refuse", "Le nom du dépôt distant est invalide.", "")
  adresse_normale, err_adresse = valider_adresse(adresse)
  if not adresse_normale
    return nil, err_adresse
  liste, err_liste = executer_ok(git, dossier, { "remote" }, {}, {
    absent: "Ce dossier n'est pas un dépôt."
  })
  if not liste
    return nil, err_liste
  existe = false
  for _, ligne in ipairs separer_lignes(liste.sortie)
    if nettoyer(ligne) == nom
      existe = true
      break
  arguments = { "remote", existe and "set-url" or "add", nom, adresse_normale }
  resultat, err = executer_ok(git, dossier, arguments, {}, {
    refuse: "Le distant ne peut pas être réglé avec cette adresse."
  })
  if not resultat
    return nil, err
  true

M.recuperer = (git, dossier, options) ->
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  distant = options.distant or "origin"
  if not nom_distant_valide(distant)
    return nil, fabriquer_erreur("refuse", "Le nom du dépôt distant est invalide.", "")
  url, err_url = M.distant(git, dossier, distant)
  if not url
    return nil, err_url
  options_lancer = { jeton: options.jeton, utilisateur: options.utilisateur, adresse: url }
  if type(options.delai) == "number"
    options_lancer.delai = options.delai
  resultat, err = executer_ok(git, dossier, { "fetch", "--prune", distant }, options_lancer, {
    acces: "La récupération a été refusée pour des raisons d'accès : vérifiez le jeton."
    reseau: "Le dépôt distant est injoignable : vérifiez votre connexion ou l'adresse."
  })
  if not resultat
    return nil, err
  true

M.mettre_a_jour = (git, dossier, options) ->
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  if options.nom != nil
    nom_v, err_nom = valider_nom_personne(options.nom)
    if not nom_v
      return nil, err_nom
  if options.courriel != nil
    courriel_v, err_courriel = valider_courriel(options.courriel)
    if not courriel_v
      return nil, err_courriel
  reference = options.reference
  if not reference
    defaut = branche_defaut_connue(git, dossier)
    unless defaut
      return nil, fabriquer_erreur("absent", "La branche principale de l'origine est inconnue dans ce dépôt : récupérez d'abord.", "")
    reference = "origin/" .. defaut
  reference_validee, err_ref = valider_reference(git, reference)
  if not reference_validee
    return nil, err_ref
  etat, err_etat = etat_interne(git, dossier)
  if not etat
    return nil, err_etat
  unless arbre_propre(etat)
    return nil, fabriquer_erreur("modifie", "Des changements sont en attente : validez-les ou abandonnez-les avant la mise à jour.", "")
  ancienne_tete, err_tete = resoudre_commit(git, dossier, "HEAD", {
    absent: "Ce dépôt n'a encore aucune validation locale."
  })
  if not ancienne_tete
    return nil, err_tete
  deja = executer(git, dossier, { "merge-base", "--is-ancestor", reference_validee, "HEAD" }, {})
  if deja.code == 0
    return { avance: false, deja: true, tete: ancienne_tete }
  options_merge = options_identite(options.nom, options.courriel)
  resultat = executer(git, dossier, { "merge", "--no-edit", reference_validee }, options_merge)
  if resultat.code ~= 0
    texte = chaine(resultat.erreurs) .. "\n" .. chaine(resultat.sortie)
    en_cours = existe_entree(joindre(dossier, ".git/MERGE_HEAD"))
    conflit = contient(texte, "CONFLICT") or contient(texte, "Automatic merge failed") or en_cours
    if conflit
      fichiers_conf = {}
      etat_conf = etat_interne(git, dossier)
      if etat_conf
        for _, entree in ipairs etat_conf.fichiers
          if entree.genre == "conflit"
            fichiers_conf[#fichiers_conf + 1] = entree.chemin
      if #fichiers_conf == 0
        for _, ligne in ipairs separer_lignes(resultat.sortie)
          chemin_conf = ligne\match("in ([^%s]+)%s*$")
          if chemin_conf and not contient(table.concat(fichiers_conf, " "), chemin_conf)
            fichiers_conf[#fichiers_conf + 1] = chemin_conf
      executer(git, dossier, { "merge", "--abort" }, {})
      err = fabriquer_erreur("conflit", "La mise à jour entre en conflit avec vos changements : le dépôt n'a pas changé.", nettoyer_details(texte))
      err.fichiers = fichiers_conf
      return nil, err
    return echec_depuis(resultat, {
      absent: "La référence à fusionner est introuvable : récupérez d'abord."
    }, options.jeton, options.utilisateur)
  nouvelle_tete = ancienne_tete
  resolue = resoudre_commit(git, dossier, "HEAD", {})
  if resolue
    nouvelle_tete = resolue
  { avance: nouvelle_tete != ancienne_tete, deja: false, tete: nouvelle_tete }

-- Adresse de création d'une demande de fusion, selon la forge devinée à
-- l'hôte seul. Aucun réseau ici : seulement la forme de l'adresse.
analyser_url = (adresse) ->
  if type(adresse) != "string"
    return nil
  normale = valider_adresse(adresse)
  if not normale
    return nil
  schema, reste = normale\match("^([^://]+)://(.*)$")
  if not schema or not reste
    return nil
  autorite, chemin = reste\match("^([^/]+)/(.*)$")
  if not autorite or not chemin
    return nil
  segments = separer(chemin, "/")
  while #segments > 0 and segments[#segments] == ""
    table.remove(segments, #segments)
  if #segments == 0
    return nil
  segments[#segments] = segments[#segments]\gsub("%.git$", "")
  {
    schema: schema
    autorite: autorite
    hote: hote_de(normale)
    segments: segments
  }

encoder_octets = (s, garder_slash) ->
  motif = "[^%w_%.%-%~]"
  if garder_slash
    motif = "[^%w_%.%-%~/]"
  s\gsub(motif, (c) -> string.format("%%%02X", string.byte(c, 1)))

depot_sans_git = (analyse) ->
  if not analyse
    return ""
  analyse.schema .. "://" .. analyse.autorite .. "/" .. table.concat(analyse.segments, "/")

M.lien_demande = (adresse_origine, adresse_poussee, branche, base) ->
  branche_eff = ""
  if type(branche) == "string"
    branche_eff = branche
  base_eff = "main"
  if type(base) == "string" and base != ""
    base_eff = base
  org = analyser_url(adresse_origine)
  pou = analyser_url(adresse_poussee)
  ref = org or pou
  unless ref
    brut = ""
    if type(adresse_poussee) == "string" and adresse_poussee != ""
      brut = adresse_poussee
    elseif type(adresse_origine) == "string"
      brut = adresse_origine
    return (brut\gsub("/+$", ""))\gsub("%.git$", "")
  hote = (ref.hote or "")\lower()
  depot_ref = depot_sans_git(ref)
  -- Depuis une fourche : même hôte, propriétaire poussé différent de celui
  -- de l'origine. Sur des hôtes différents, aucun lien de comparaison n'a
  -- de sens : l'adresse du dépôt poussé, sans « .git ».
  proprietaire_fourche = nil
  if org and pou and org.hote and pou.hote
    if (org.hote\lower()) != (pou.hote\lower())
      return depot_sans_git(pou)
    if org.segments[1] and pou.segments[1] and pou.segments[1] != org.segments[1]
      proprietaire_fourche = pou.segments[1]
  if hote == "github.com"
    proprietaire = nil
    depot_nom = nil
    if org and org.segments[1] and org.segments[2]
      proprietaire = org.segments[1]
      depot_nom = org.segments[2]
    elseif pou and pou.segments[1] and pou.segments[2]
      proprietaire = pou.segments[1]
      depot_nom = pou.segments[2]
    if proprietaire and depot_nom
      source = encoder_octets(branche_eff, true)
      if org and pou and pou.segments[1] and proprietaire and pou.segments[1] != proprietaire
        source = encoder_octets(pou.segments[1], true) .. ":" .. source
      return "https://github.com/" .. proprietaire .. "/" .. depot_nom .. "/compare/" ..
        encoder_octets(base_eff, true) .. "..." .. source .. "?expand=1"
    return depot_ref
  if contient(hote, "gitlab")
    if proprietaire_fourche
      -- Depuis la fourche, GitLab propose lui-même le dépôt parent comme
      -- cible : ni « target_branch » ni identifiant de projet cible ici.
      return depot_sans_git(pou) .. "/-/merge_requests/new?merge_request%5Bsource_branch%5D=" ..
        encoder_octets(branche_eff, false)
    return depot_ref .. "/-/merge_requests/new?merge_request%5Bsource_branch%5D=" ..
      encoder_octets(branche_eff, false) .. "&merge_request%5Btarget_branch%5D=" .. encoder_octets(base_eff, false)
  if hote == "codeberg.org" or contient(hote, "gitea") or contient(hote, "forgejo")
    source_compare = encoder_octets(branche_eff, true)
    if proprietaire_fourche
      source_compare = encoder_octets(proprietaire_fourche, true) .. ":" .. source_compare
    return depot_ref .. "/compare/" .. encoder_octets(base_eff, true) .. "..." .. source_compare
  if pou
    return depot_sans_git(pou)
  depot_ref

branche_defaut_distante = (git, dossier, distant, url, options) ->
  connue = branche_defaut_connue(git, dossier)
  if connue
    return connue
  if not url
    return nil
  options_lancer = { adresse: url }
  if options
    options_lancer.jeton = options.jeton
    options_lancer.utilisateur = options.utilisateur
  resultat = executer(git, dossier, { "ls-remote", "--symref", url, "HEAD" }, options_lancer)
  if resultat.code == 0
    for _, ligne in ipairs separer_lignes(resultat.sortie)
      nom = ligne\match("^ref:%s+refs/heads/(%S+)%s+HEAD")
      if nom
        return nom
  return nil

M.pousser = (git, dossier, options) ->
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  distant = options.distant or "origin"
  if not nom_distant_valide(distant)
    return nil, fabriquer_erreur("refuse", "Le nom du dépôt distant est invalide.", "")
  branche = options.branche
  if not branche
    branche = branche_courante(git, dossier)
  unless branche
    return nil, fabriquer_erreur("absent", "Aucune branche courante à envoyer.", "")
  branche_valide, err_branche = valider_nom_branche(git, branche)
  if not branche_valide
    return nil, err_branche
  url, err_url = M.distant(git, dossier, distant)
  if not url
    return nil, err_url
  unless branche_locale_existe(git, dossier, branche_valide)
    return nil, fabriquer_erreur("absent", "La branche « " .. branche_valide .. " » est introuvable ici.", "")
  defaut = branche_defaut_distante(git, dossier, distant, url, options)
  if defaut and branche_valide == defaut and not options.meme_principale
    return nil, fabriquer_erreur("refuse", "La branche principale ne s'envoie pas directement : créez une branche de travail, ou confirmez l'envoi de la principale.", "")
  options_lancer = { jeton: options.jeton, utilisateur: options.utilisateur, adresse: url }
  if type(options.delai) == "number"
    options_lancer.delai = options.delai
  refspec = branche_valide .. ":" .. branche_valide
  resultat = executer(git, dossier, { "push", "--set-upstream", distant, refspec }, options_lancer)
  if resultat.code != 0
    texte_refus = nettoyer_details(chaine(resultat.erreurs) .. "\n" .. chaine(resultat.sortie), options.jeton, options.utilisateur)
    lignes_remote = {}
    for _, ligne in ipairs(separer_lignes(texte_refus))
      l = ligne\match("^remote:%s*(.*)$") or ligne\match("^remote:(.*)$")
      if l
        l = nettoyer(l)
        if l != ""
          lignes_remote[#lignes_remote + 1] = l
    explication_remote = ""
    if #lignes_remote > 0
      explication_remote = " Explication du serveur : " .. table.concat(lignes_remote, " | ")\sub(1, 300)
    messages = {
      acces: "L'envoi a été refusé pour des raisons d'accès : vérifiez le jeton. Si ce dépôt n'est pas votre copie personnelle, utilisez « fourche »."
      retard: "L'envoi a été refusé parce que la version distante a avancé : récupérez d'abord ses changements, puis réessayez."
      pousse: "L'envoi a été refusé par le serveur." .. explication_remote
      refuse: "L'envoi a été refusé par le serveur." .. explication_remote
      reseau: "Le dépôt distant est injoignable : vérifiez votre connexion ou l'adresse."
    }
    return echec_depuis(resultat, messages, options.jeton, options.utilisateur)
  lien = nil
  hote_dist = hote_de(url)
  for _, ligne in ipairs separer_lignes(chaine(resultat.erreurs) .. "\n" .. chaine(resultat.sortie))
    if contient(ligne, "remote:")
      annoncee = ligne\match("(https?://%S+)")
      if annoncee
        annoncee = annoncee\gsub("[,.;:%)]+$", "")
        if hote_de(annoncee) == hote_dist
          lien = annoncee
          break
  unless lien
    adresse_origine = url
    origine_url = M.distant(git, dossier, "origin")
    if origine_url
      adresse_origine = origine_url
    lien = M.lien_demande(adresse_origine, url, branche_valide, defaut or "main")
  { lien: lien, branche: branche_valide, distant: distant }

-- Publication d'un dépôt neuf : la principale une seule fois, puis la branche
-- de travail, avec upstream fixé pour les deux et origin/HEAD sur la principale.
M.publier = (git, dossier, options) ->
  options = options or {}
  if not git_est_prepare(git)
    return nil, erreur_git()
  distant = options.distant or "origin"
  if not nom_distant_valide(distant)
    return nil, fabriquer_erreur("refuse", "Le nom du dépôt distant est invalide.", "")
  principale = options.principale
  travail = options.travail
  if type(principale) != "string" or principale == ""
    return nil, fabriquer_erreur("refuse", "La branche principale est invalide.", "")
  if type(travail) != "string" or travail == ""
    return nil, fabriquer_erreur("refuse", "La branche de travail est invalide.", "")
  url, err_url = M.distant(git, dossier, distant)
  if not url
    return nil, err_url
  options_lancer = { jeton: options.jeton, utilisateur: options.utilisateur, adresse: url }
  if type(options.delai) == "number"
    options_lancer.delai = options.delai
  -- État distant : ls-remote --heads (mêmes options que pousser).
  resultat_ls, err_ls = executer_ok(git, dossier, { "ls-remote", "--heads", url }, options_lancer, {
    reseau: "Le dépôt distant est injoignable : vérifiez votre connexion ou l'adresse."
  })
  if not resultat_ls
    return nil, err_ls
  branches_dist = {}
  for _, ligne in ipairs separer_lignes(resultat_ls.sortie)
    commit, ref = ligne\match("^(%x+)%s+refs/heads/(.+)$")
    if commit and ref
      branches_dist[ref] = commit
  nombre_branches = 0
  for _ in pairs(branches_dist)
    nombre_branches += 1
  notre_principale, err_notre = resoudre_commit(git, dossier, principale, {})
  if not notre_principale
    return nil, err_notre
  if nombre_branches == 0
    -- dépôt neuf : pousser la principale une seule fois
    res_p, err_p = M.pousser(git, dossier, { distant: distant, branche: principale, jeton: options.jeton, utilisateur: options.utilisateur, delai: options.delai, meme_principale: true })
    if not res_p
      return nil, err_p
  else
    commit_distant = branches_dist[principale]
    if commit_distant and commit_distant == notre_principale
      -- reprise : ne pas repousser la principale
      nil
    else
      return nil, fabriquer_erreur("occupe", "Ce dépôt contient déjà des versions : utilisez « Récupérer un document partagé » pour les récupérer.", "")
  -- puis la branche de travail
  res_t, err_t = M.pousser(git, dossier, { distant: distant, branche: travail, jeton: options.jeton, utilisateur: options.utilisateur, delai: options.delai })
  if not res_t
    return nil, err_t
  -- origin/HEAD sur la principale
  executer(git, dossier, { "symbolic-ref", "refs/remotes/" .. distant .. "/HEAD", "refs/remotes/" .. distant .. "/" .. principale }, options_lancer)
  { branches: { principale, travail } }

-- Aucune fonction publique ne doit lever d'erreur pour un échec de git ou
-- du système de fichiers : un accident interne devient une erreur « git »
-- dont « details » garde la trace pour le diagnostic.
proteger = (f, lancer_brut) ->
  (...) ->
    if lancer_brut
      ok, r1 = pcall(f, ...)
      if ok
        return r1
      return { code: nil, sortie: "", erreurs: nettoyer_details(tostring(r1)) }
    ok, r1, r2 = pcall(f, ...)
    if ok
      return r1, r2
    nil, fabriquer_erreur("git", MESSAGES_DEFAUT.git, nettoyer_details(tostring(r1)))

M.preparer = proteger(M.preparer, false)
M.lancer = proteger(M.lancer, true)
M.adresse_valide = proteger(M.adresse_valide, false)
M.cloner = proteger(M.cloner, false)
M.initialiser = proteger(M.initialiser, false)
M.principale_locale = proteger(M.principale_locale, false)
M.valider_nom_branche = valider_nom_branche
M.valider_nom_branche = proteger(M.valider_nom_branche, false)
M.exclure = proteger(M.exclure, false)
M.etat = proteger(M.etat, false)
M.valider = proteger(M.valider, false)
M.historique = proteger(M.historique, false)
M.diff = proteger(M.diff, false)
M.montrer = proteger(M.montrer, false)
M.abandonner = proteger(M.abandonner, false)
M.reculer = proteger(M.reculer, false)
M.revenir = proteger(M.revenir, false)
M.commits_uniques = proteger(M.commits_uniques, false)
M.branches = proteger(M.branches, false)
M.nom_branche = proteger(M.nom_branche, false)
M.nom_branche_travail = proteger(M.nom_branche_travail, false)
M.creer_branche = proteger(M.creer_branche, false)
M.changer_branche = proteger(M.changer_branche, false)
M.supprimer_branche = proteger(M.supprimer_branche, false)
M.distant = proteger(M.distant, false)
M.regler_distant = proteger(M.regler_distant, false)
M.recuperer = proteger(M.recuperer, false)
M.mettre_a_jour = proteger(M.mettre_a_jour, false)
M.pousser = proteger(M.pousser, false)
M.publier = proteger(M.publier, false)
M.lien_demande = proteger(M.lien_demande, false)

M
