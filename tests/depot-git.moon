-- Test du module scriptorium.depot_git avec le git portable et un serveur
-- HTTP git local : depot-git.sh SCRIPTORIUM.com DOSSIER_GIT (arguments du
-- programme : DOSSIER_GIT TRAVAIL PORT DOSSIER_COMPILE). Chaque contrôle
-- est nommé ; le premier échec arrête le test avec un code non nul.

debut = os.time()
source_git = arg and arg[1]
travail = arg and arg[2]
port = arg and arg[3]
dossier_compile = arg and arg[4]

echec = (message) ->
  io.stderr\write("depot-git : échec : " .. tostring(message) .. "\n")
  os.exit(1)

if not source_git or not travail or not port or not dossier_compile
  echec("arguments manquants (DOSSIER_GIT TRAVAIL PORT DOSSIER_COMPILE)")

package.path = dossier_compile .. "/?.lua;" .. dossier_compile .. "/?/init.lua;" .. (package.path or "")

ok_require, M = pcall(require, "scriptorium.depot_git")
if not ok_require or type(M) != "table"
  echec("chargement de scriptorium.depot_git : " .. tostring(M))

windows = do
  ok_h, nom_h = pcall(GetHostOs)
  ok_h and nom_h == "WINDOWS"

compteur = 0
controle = (nom, condition, details) ->
  compteur += 1
  if not condition
    message = "contrôle « " .. nom .. " »"
    if details != nil
      message = message .. " : " .. tostring(details)
    echec(message)
  print("depot-git : " .. nom .. " : réussi")

erreur_texte = (err) ->
  if type(err) == "table"
    return tostring(err.cause) .. " | " .. tostring(err.message) .. " | " .. tostring(err.details)
  tostring(err)

avec_ok = (nom, f) ->
  res, err = f()
  controle(nom, res ~= nil, erreur_texte(err))
  res

avec_echec = (nom, cause, f) ->
  res, err = f()
  controle(nom .. " (refus)", res == nil, tostring(res))
  controle(nom .. " (cause " .. cause .. ")", type(err) == "table" and err.cause == cause, erreur_texte(err))
  err

joindre = (base, relatif) ->
  (base\gsub("/+$", "")) .. "/" .. relatif

lire = (chemin) ->
  f = io.open(chemin, "rb")
  if not f
    return nil
  s = f\read("a")
  f\close()
  s

ecrire = (chemin, contenu) ->
  parent = chemin\match("^(.*)/[^/]*$")
  if parent and parent != ""
    unix.makedirs(parent, 493)
  f = io.open(chemin, "wb")
  if not f
    echec("écriture impossible : " .. chemin)
  f\write(contenu)
  f\close()
  true

ajouter = (chemin, contenu) ->
  f = io.open(chemin, "ab")
  if not f
    echec("ajout impossible : " .. chemin)
  f\write(contenu)
  f\close()
  true

existe = (chemin) ->
  unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW) != nil

mode_sans_suivi = (chemin) ->
  etat = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
  if etat
    return etat\mode()
  return nil

est_fichier_ordinaire = (chemin) ->
  mode = mode_sans_suivi(chemin)
  mode != nil and unix.S_ISREG(mode)

contient_texte = (texte, sous) ->
  type(texte) == "string" and texte\find(sous, 1, true) != nil

chaine_trouvee = (texte, sous, pos) ->
  if type(texte) != "string"
    return nil
  texte\find(sous, pos, true)

occurrences = (texte, sous) ->
  n = 0
  pos = 1
  while true
    i = chaine_trouvee(texte, sous, pos)
    if not i
      break
    n += 1
    pos = i + 1
  n

lister = (dossier) ->
  r = {}
  it = unix.opendir(dossier)
  if not it
    return r
  for nom in it
    if nom != "." and nom != ".."
      r[#r + 1] = nom
  table.sort(r)
  r

trouver_entree = (etat, chemin) ->
  if type(etat) != "table"
    return nil
  for _, entree in ipairs etat.fichiers or {}
    if entree.chemin == chemin
      return entree
  return nil

sans_jeton = (err) ->
  if type(err) != "table"
    return false
  texte = tostring(err.message or "") .. "\n" .. tostring(err.details or "")
  -- le mot « jeton » peut figurer dans les phrases ; les valeurs secrètes,
  -- leurs formes « utilisateur:secret » et leurs formes base64, jamais.
  secrets = { "jetonsecret", "fauxjeton", "moi:jeton", "moi:fauxjeton", "bW9pOmpldG9u", "bW9pOmZhdXhqZXRvbg==", "eC1hY2Nlc3MtdG9rZW46" }
  for _, secret in ipairs secrets
    if contient_texte(texte, secret)
      return false
  true

arbre_sans_jeton = (dossier) ->
  for _, nom in ipairs lister(dossier)
    chemin = dossier .. "/" .. nom
    mode = mode_sans_suivi(chemin)
    if mode and unix.S_ISDIR(mode)
      unless arbre_sans_jeton(chemin)
        return false
    elseif mode and unix.S_ISREG(mode)
      contenu = lire(chemin)
      if type(contenu) == "string" and #contenu < 2000000
        if contient_texte(contenu, "jeton") or contient_texte(contenu, "bW9pOmpldG9u")
          return false
  true

aucun_nom_contenant = (dossier, sous) ->
  for _, nom in ipairs lister(dossier)
    if contient_texte(nom, sous)
      return false
  true

NOM = "Moi Test"
COURRIEL = "moi@example.invalid"
adresse_http = "http://127.0.0.1:" .. tostring(port) .. "/depot.git"
adresse_fourche = "http://127.0.0.1:" .. tostring(port) .. "/fork.git"
adresse_http_sans_git = "http://127.0.0.1:" .. tostring(port) .. "/depot"
adresse_fourche_sans_git = "http://127.0.0.1:" .. tostring(port) .. "/fork"

-- ---------------------------------------------------------------------------
-- Adresses

bonnes_adresses = {
  { "github.com/o/r", "https://github.com/o/r" }
  { "github.com/o/r.git", "https://github.com/o/r.git" }
  { "https://GITHUB.com/O/R.git/", "https://github.com/O/R.git" }
  { "https://git.example.fr:8443/g/r.git", "https://git.example.fr:8443/g/r.git" }
  { "http://127.0.0.1:" .. tostring(port) .. "/depot.git", "http://127.0.0.1:" .. tostring(port) .. "/depot.git" }
  { "http://localhost:" .. tostring(port) .. "/depot.git", "http://localhost:" .. tostring(port) .. "/depot.git" }
  { "https://127.0.0.1:8443/depot.git", "https://127.0.0.1:8443/depot.git" }
}
for i, cas in ipairs bonnes_adresses
  normale, err = M.adresse_valide(cas[1])
  controle("adresse valable " .. i .. " (" .. cas[1] .. ")", normale == cas[2], erreur_texte(err))

mauvaises_adresses = {
  ""
  "-https://github.com/o/r"
  "http://example.com/o/r"
  "http://127.0.0.1.evil.example/depot.git"
  "ftp://github.com/o/r"
  "git@github.com:o/r"
  "https://github.com"
  "https://github.com/"
  "https://github.com/o r"
  "https://git hub.com/o/r"
  "https://github.com/o/r?x=1"
  "https://github.com/o/r#frag"
  "https://github.com:99999/o/r"
  "https://github.com:abc/o/r"
  "https://github.com/../r"
  "https://github.com/o/" .. string.char(1) .. "r"
}
for i, cas in ipairs mauvaises_adresses
  normale, err = M.adresse_valide(cas)
  controle("adresse refusée " .. i .. " (cause adresse)", normale == nil and type(err) == "table" and err.cause == "adresse", erreur_texte(err))

_, err_ident = M.adresse_valide("https://moi:jetonsecret@github.com/o/r")
controle("adresse avec identifiants : le jeton se donne à part", err_ident and contient_texte(err_ident.message, "jeton") and sans_jeton(err_ident), erreur_texte(err_ident))
_, err_ident2 = M.adresse_valide("https://moi@github.com/o/r")
controle("adresse avec nom d'utilisateur seule refusée", err_ident2 and err_ident2.cause == "adresse", erreur_texte(err_ident2))

-- ---------------------------------------------------------------------------
-- Adresses de demande de fusion (fonction pure)

controle("lien demande github", M.lien_demande("https://github.com/o/r.git", "https://github.com/o/r.git", "feature", "main") == "https://github.com/o/r/compare/main...feature?expand=1")
controle("lien demande github depuis une fourche", M.lien_demande("https://github.com/o/r.git", "https://github.com/moi/r.git", "feature", "main") == "https://github.com/o/r/compare/main...moi:feature?expand=1")
controle("lien demande gitlab", M.lien_demande("https://gitlab.example.fr/g/r.git", "https://gitlab.example.fr/g/r.git", "feature/x", "main") == "https://gitlab.example.fr/g/r/-/merge_requests/new?merge_request%5Bsource_branch%5D=feature%2Fx&merge_request%5Btarget_branch%5D=main")
controle("lien demande codeberg", M.lien_demande("https://codeberg.org/o/r.git", "https://codeberg.org/o/r.git", "feature", "main") == "https://codeberg.org/o/r/compare/main...feature")
controle("lien demande gitea", M.lien_demande("https://gitea.example.com/o/r", "https://gitea.example.com/o/r", "feature", "main") == "https://gitea.example.com/o/r/compare/main...feature")
controle("lien demande forge inconnue", M.lien_demande("https://example.com/o/r.git", "https://example.com/o/r.git", "feature", "main") == "https://example.com/o/r")
controle("lien demande gitlab depuis une fourche", M.lien_demande("https://gitlab.example.fr/g/r.git", "https://gitlab.example.fr/moi/r.git", "feature/x", "main") == "https://gitlab.example.fr/moi/r/-/merge_requests/new?merge_request%5Bsource_branch%5D=feature%2Fx")
controle("lien demande gitea depuis une fourche", M.lien_demande("https://gitea.example.com/o/r.git", "https://gitea.example.com/moi/r.git", "feature", "main") == "https://gitea.example.com/o/r/compare/main...moi:feature")
controle("lien demande forgejo depuis une fourche", M.lien_demande("https://forgejo.example.com/o/r.git", "https://forgejo.example.com/moi/r.git", "feature", "main") == "https://forgejo.example.com/o/r/compare/main...moi:feature")
controle("lien demande codeberg depuis une fourche", M.lien_demande("https://codeberg.org/o/r.git", "https://codeberg.org/moi/r.git", "feature", "main") == "https://codeberg.org/o/r/compare/main...moi:feature")
controle("lien demande sur des hôtes différents : dépôt poussé", M.lien_demande("https://github.com/o/r.git", "https://gitlab.example.fr/moi/r.git", "feature", "main") == "https://gitlab.example.fr/moi/r")
controle("lien demande gitea sur des hôtes différents : dépôt poussé", M.lien_demande("https://gitea.example.com/o/r.git", "https://example.com/moi/r.git", "feature", "main") == "https://example.com/moi/r")

-- ---------------------------------------------------------------------------
-- Préparation

outils = joindre(travail, "outils")
git, err = M.preparer(outils, source_git)
controle("préparation de git (premier appel)", git ~= nil, erreur_texte(err))
controle("programme git préparé", git and est_fichier_ordinaire(git.git))
controle("remote http préparé", git and est_fichier_ordinaire(joindre(git.exec, "git-remote-http")))
controle("remote https préparé", git and est_fichier_ordinaire(joindre(git.exec, "git-remote-https")))
controle("certificats préparés", git and git.ca and est_fichier_ordinaire(git.ca))
controle("HOME de git préparé et vide", git and git.home and existe(git.home) and #lister(git.home) == 0)
ecrire(joindre(git.racine, "MARQUEUR"), "present\n")
git2, err = M.preparer(outils)
controle("préparation de git (second appel)", git2 ~= nil, erreur_texte(err))
controle("préparation une seule fois : marqueur conservé", existe(joindre(git.racine, "MARQUEUR")))

faux_source = joindre(travail, "faux-git")
ecrire(joindre(faux_source, "libexec/git-core/git"), lire(joindre(source_git, "libexec/git-core/git")))
ecrire(joindre(faux_source, "libexec/git-core/git-remote-http"), lire(joindre(source_git, "libexec/git-core/git-remote-http")))
ecrire(joindre(faux_source, "share/ca-bundle.crt"), "ca factice\n")
git_faux, err = M.preparer(joindre(travail, "outils2"), faux_source)
controle("préparation sans remote https dans la source", git_faux ~= nil, erreur_texte(err))
controle("remote https créé par copie de http", git_faux and lire(joindre(git_faux.exec, "git-remote-https")) == lire(joindre(faux_source, "libexec/git-core/git-remote-http")))

-- ---------------------------------------------------------------------------
-- Lancement direct

r = M.lancer(git, { "--version" }, {})
controle("lancer --version", r.code == 0 and contient_texte(r.sortie, "git version 2.98.0"), tostring(r.erreurs))
piege_shell = joindre(travail, "piege-shell")
r = M.lancer(git, { "check-ref-format", "--branch", "x;touch " .. piege_shell }, {})
controle("lancer sans shell : les métacaractères ne créent rien", r.code ~= 0 and not existe(piege_shell), tostring(r.sortie))
-- Délai dépassé : une socket d'écoute TCP locale ne répond jamais, donc
-- git ls-remote attend sans fin tant qu'on ne le tue pas (fiable partout,
-- contrairement à --version qui peut finir avant le délai sur une machine rapide).
ip_locale = ParseIp("127.0.0.1")
ecoute = unix.socket(unix.AF_INET, unix.SOCK_STREAM, 0)
if not ecoute
  echec("création de la socket d'écoute impossible")
if not unix.bind(ecoute, ip_locale, 0)
  unix.close(ecoute)
  echec("liaison de la socket d'écoute impossible")
if not unix.listen(ecoute, 1)
  unix.close(ecoute)
  echec("mise en écoute de la socket impossible")
_, port_ecoute = unix.getsockname(ecoute)
if type(port_ecoute) != "number" or port_ecoute <= 0
  unix.close(ecoute)
  echec("port d'écoute introuvable")
debut_delai, debut_delai_ns = unix.clock_gettime(unix.CLOCK_MONOTONIC)
r = M.lancer(git, { "ls-remote", "http://127.0.0.1:" .. tostring(port_ecoute) .. "/x" }, { delai: 1 })
fin_delai, fin_delai_ns = unix.clock_gettime(unix.CLOCK_MONOTONIC)
unix.close(ecoute)
duree_delai = (fin_delai - debut_delai) + ((fin_delai_ns or 0) - (debut_delai_ns or 0)) / 1000000000
controle("lancer avec délai dépassé : code nil", r.code == nil, tostring(r.code))
controle("lancer avec délai dépassé : signalé", r.delai_depasse == true, tostring(r.delai_depasse))
controle("lancer avec délai dépassé : arrêté sans attendre", duree_delai >= 0.9 and duree_delai < 20, tostring(duree_delai) .. " s")

-- ---------------------------------------------------------------------------
-- Dépôt initial : init, exclusions, validation, lien symbolique, première poussée

initial = joindre(travail, "initial")
avec_ok("initialiser le dépôt initial", () -> M.initialiser(git, initial))
controle("est_depot sur un vrai dépôt", M.est_depot(initial) == true)
unix.makedirs(joindre(travail, "faux-depot"), 493)
ecrire(joindre(travail, "faux-depot/.git"), "fichier\n")
controle("est_depot faux si .git est un fichier", M.est_depot(joindre(travail, "faux-depot")) == false)
unix.makedirs(joindre(travail, "faux-lien"), 493)
if windows
  print("depot-git : est_depot faux si .git est un lien : ignoré sous Windows")
else
  unix.symlink(joindre(initial, ".git"), joindre(travail, "faux-lien/.git"))
  controle("est_depot faux si .git est un lien", M.est_depot(joindre(travail, "faux-lien")) == false)

contenu_exclude = lire(joindre(initial, ".git/info/exclude"))
controle("exclusions écrites à l'initialisation", contient_texte(contenu_exclude, "# --- Scriptorium : debut ---") and contient_texte(contenu_exclude, ".tmp/"), contenu_exclude)
ajouter(joindre(initial, ".git/info/exclude"), "# ligne personnelle\n")
avec_ok("exclure avec des motifs choisis", () -> M.exclure(initial, { "perso.tmp/" }))
contenu_exclude = lire(joindre(initial, ".git/info/exclude"))
controle("exclure conserve le reste du fichier", contient_texte(contenu_exclude, "# ligne personnelle") and contient_texte(contenu_exclude, "perso.tmp/"))
avec_ok("exclure une seconde fois", () -> M.exclure(initial, { "autre.tmp/" }))
contenu_exclude = lire(joindre(initial, ".git/info/exclude"))
controle("exclure remplace son bloc sans doublon", contient_texte(contenu_exclude, "# ligne personnelle") and
  not contient_texte(contenu_exclude, "perso.tmp/") and contient_texte(contenu_exclude, "autre.tmp/") and
  occurrences(contenu_exclude, "# --- Scriptorium : debut ---") == 1 and occurrences(contenu_exclude, "# --- Scriptorium : fin ---") == 1, contenu_exclude)

ecrire(joindre(initial, "café.sil"), "café accentué première version\n")
ecrire(joindre(initial, "dossier avec espaces/fichier musique.sil"), "partition accentuée\n")
ecrire(joindre(initial, "simple.txt"), "un\ndeux\n")
ecrire(joindre(initial, " espace.gabc"), "espace en tête\n")
id_graine = avec_ok("validation initiale complète", () -> M.valider(git, initial, {
  message: "graine"
  nom: NOM
  courriel: COURRIEL
  chemins: { "café.sil", "dossier avec espaces/fichier musique.sil", "simple.txt", " espace.gabc" }
}))
controle("identifiant de la validation initiale", type(id_graine) == "string" and #id_graine == 40 and id_graine\match("^[%x]+$") != nil, tostring(id_graine))

r = M.lancer(git, { "-C", initial, "log", "--format=%H" }, { max: 5 })
controle("lancer borne la sortie lue (max)", r.code == 0 and #r.sortie <= 5, tostring(#r.sortie))

if windows
  print("depot-git : lien symbolique versionné : ignoré sous Windows")
else
  symlink_ok = unix.symlink("café.sil", joindre(initial, "lien-musique"))
  controle("lien symbolique d'essai créé", symlink_ok ~= nil and symlink_ok ~= false, tostring(symlink_ok))
  r = M.lancer(git, { "-c", "core.symlinks=true", "-C", initial, "add", "--", "lien-musique" }, {})
  controle("lien symbolique indexé comme un lien", r.code == 0, tostring(r.erreurs))
  r = M.lancer(git, { "-c", "core.symlinks=true", "-C", initial, "-c", "user.name=" .. NOM, "-c", "user.email=" .. COURRIEL, "commit", "-m", "lien symbolique", "--", "lien-musique" }, {})
  controle("lien symbolique validé comme un lien", r.code == 0, tostring(r.erreurs))

avec_ok("régler le distant origin", () -> M.regler_distant(git, initial, "origin", adresse_http))
controle("lire le distant origin", M.distant(git, initial, "origin") == adresse_http)
avec_echec("adresse avec identifiants pour le distant", "adresse", () -> M.regler_distant(git, initial, "origin", "https://moi:jeton@129.0.0.1/depot.git"))
pousse_graine = avec_ok("poussée initiale de la principale (option)", () -> M.pousser(git, initial, {
  distant: "origin"
  branche: "main"
  jeton: "jeton"
  utilisateur: "moi"
  meme_principale: true
}))
controle("lien de la poussée initiale", pousse_graine and pousse_graine.lien == adresse_http_sans_git, pousse_graine and pousse_graine.lien)
avec_echec("poussée directe de la principale sans option", "refuse", () -> M.pousser(git, initial, {
  branche: "main"
  jeton: "jeton"
  utilisateur: "moi"
}))

-- ---------------------------------------------------------------------------
-- Clonage : mauvais jeton (rien ne reste), puis bon jeton

clone_mauvais = joindre(travail, "clone-mauvais")
err_clone = avec_echec("clonage avec un mauvais jeton", "acces", () -> M.cloner(git, adresse_http, clone_mauvais, {
  jeton: "fauxjeton"
  utilisateur: "moi"
  delai: 30
}))
controle("clonage refusé : la cible est absente", not existe(clone_mauvais))
controle("clonage refusé : aucun dossier temporaire voisin ne reste", aucun_nom_contenant(travail, "scriptorium-clone"))
controle("clonage refusé : aucun jeton dans le message ni les détails", sans_jeton(err_clone), erreur_texte(err_clone))

clone1 = joindre(travail, "clone1")
avec_ok("clonage avec le bon jeton", () -> M.cloner(git, adresse_http, clone1, {
  jeton: "jeton"
  utilisateur: "moi"
  delai: 30
}))
controle("contenu accentué cloné", lire(joindre(clone1, "café.sil")) == "café accentué première version\n")
controle("lien symbolique reçu devenu fichier ordinaire", est_fichier_ordinaire(joindre(clone1, "lien-musique")) and lire(joindre(clone1, "lien-musique")) == "café.sil", tostring(lire(joindre(clone1, "lien-musique"))))
config_clone = lire(joindre(clone1, ".git/config")) or ""
controle("adresse distante dans .git/config sans jeton ni identifiant", contient_texte(config_clone, adresse_http) and not contient_texte(config_clone, "jeton") and not contient_texte(config_clone, "moi@"), config_clone)
controle("exclusions écrites au clonage", contient_texte(lire(joindre(clone1, ".git/info/exclude")), ".tmp/"))

etat = avec_ok("état juste après le clonage", () -> M.etat(git, clone1))
controle("état cloné : branche, amont, avances", etat.branche == "main" and etat.detachee == false and etat.amont == "origin/main" and etat.avance == 0 and etat.retard == 0 and #etat.fichiers == 0, erreur_texte(etat))

-- ---------------------------------------------------------------------------
-- État avec accents et espaces, abandon choisi

ajouter(joindre(clone1, "café.sil"), "ligne modifiée\n")
ajouter(joindre(clone1, " espace.gabc"), "ligne modifiée\n")
ecrire(joindre(clone1, "nouveau fichier.sil"), "nouveau\n")
unix.unlink(joindre(clone1, "simple.txt"))
ecrire(joindre(clone1, ".tmp/cache.txt"), "cache\n")
etat = avec_ok("état avec accents et espaces", () -> M.etat(git, clone1))
entree_cafe = trouver_entree(etat, "café.sil")
controle("état : café.sil modifié", entree_cafe and entree_cafe.genre == "modifie", erreur_texte(entree_cafe))
entree_nouveau = trouver_entree(etat, "nouveau fichier.sil")
controle("état : nouveau fichier avec espaces nouveau", entree_nouveau and entree_nouveau.genre == "nouveau")
entree_simple = trouver_entree(etat, "simple.txt")
controle("état : simple.txt supprimé", entree_simple and entree_simple.genre == "supprime")
entree_espace = trouver_entree(etat, " espace.gabc")
controle("état : fichier dont le nom commence par une espace", entree_espace and entree_espace.genre == "modifie", erreur_texte(entree_espace))
aucun_cache = true
for _, entree in ipairs etat.fichiers
  if contient_texte(entree.chemin, ".tmp")
    aucun_cache = false
controle("état : le dossier .tmp exclus n'apparaît pas", aucun_cache)
avec_ok("abandonner le modifié et le supprimé", () -> M.abandonner(git, clone1, { "café.sil", "simple.txt", " espace.gabc" }))
controle("abandon : contenus restaurés", lire(joindre(clone1, "café.sil")) == "café accentué première version\n" and lire(joindre(clone1, "simple.txt")) == "un\ndeux\n" and lire(joindre(clone1, " espace.gabc")) == "espace en tête\n")
avec_echec("abandonner un fichier nouveau est refusé", "refuse", () -> M.abandonner(git, clone1, { "nouveau fichier.sil" }))
controle("abandon refusé : le nouveau fichier est toujours là", lire(joindre(clone1, "nouveau fichier.sil")) == "nouveau\n")
unix.unlink(joindre(clone1, "nouveau fichier.sil"))

-- ---------------------------------------------------------------------------
-- Pièges : hook et core.fsmonitor ne doivent jamais être exécutés

piege = joindre(travail, "piege.sh")
marqueur_piege = joindre(travail, "piege-touche")
ecrire(piege, "#!/bin/sh\ntouch " .. marqueur_piege .. "\nexit 1\n")
unix.chmod(piege, 493)
ecrire(joindre(clone1, ".git/hooks/pre-commit"), "#!/bin/sh\ntouch " .. marqueur_piege .. "\nexit 1\n")
unix.chmod(joindre(clone1, ".git/hooks/pre-commit"), 493)
r = M.lancer(git, { "-C", clone1, "config", "core.fsmonitor", piege }, {})
controle("core.fsmonitor piégé inscrit dans la configuration locale", r.code == 0, tostring(r.erreurs))
etat = avec_ok("état avec un piège fsmonitor configuré", () -> M.etat(git, clone1))
controle("fsmonitor piégé non exécuté", not existe(marqueur_piege))
ecrire(joindre(clone1, "hook.txt"), "hook\n")
id_hook = avec_ok("validation avec un hook piégé", () -> M.valider(git, clone1, {
  message: "fichier hook"
  nom: NOM
  courriel: COURRIEL
  chemins: { "hook.txt" }
}))
controle("hook piégé non exécuté", not existe(marqueur_piege))

-- ---------------------------------------------------------------------------
-- Branches et noms sans collision

nom1 = avec_ok("nom de branche libre simplifié", () -> M.nom_branche(git, clone1, "Ma Belle Idée !"))
controle("nom de branche simplifié", nom1 == "ma-belle-idee", tostring(nom1))
avec_ok("créer la branche simplifiée", () -> M.creer_branche(git, clone1, nom1))
nom2 = avec_ok("nom de branche après création", () -> M.nom_branche(git, clone1, "Ma Belle Idée !"))
controle("nom de branche sans collision : suffixe -2", nom2 == nom1 .. "-2", tostring(nom2))
avec_echec("changer vers une branche inexistante", "absent", () -> M.changer_branche(git, clone1, "branche-inexistante"))
ajouter(joindre(clone1, "simple.txt"), "sale\n")
avec_echec("changer de branche avec un arbre sale", "modifie", () -> M.changer_branche(git, clone1, nom1))
avec_ok("abandonner la saleté avant le changement", () -> M.abandonner(git, clone1, { "simple.txt" }))
avec_ok("changer de branche", () -> M.changer_branche(git, clone1, nom1))
etat = avec_ok("état sur la nouvelle branche", () -> M.etat(git, clone1))
controle("branche courante après changement", etat.branche == nom1, tostring(etat.branche))
temps_travail = 1798824141
attendu_travail = "scriptorium/jean-sebastien-bach-" .. os.date("!%Y-%m-%d", temps_travail)
nom_travail = avec_ok("nom de branche de travail", () -> M.nom_branche_travail(git, clone1, "Jean Sébastien Bach", temps_travail))
controle("nom de branche de travail daté", nom_travail == attendu_travail, tostring(nom_travail))
ecrire(joindre(clone1, "branche.txt"), "branche\n")
id_branche = avec_ok("validation sur la branche d'essai", () -> M.valider(git, clone1, {
  message: "sur la branche"
  nom: NOM
  courriel: COURRIEL
  chemins: { "branche.txt" }
}))
avec_ok("revenir à main", () -> M.changer_branche(git, clone1, "main"))
infos = avec_ok("lire les branches", () -> M.branches(git, clone1))
locales_par_nom = {}
for _, entree in ipairs infos.locales
  locales_par_nom[entree.nom] = entree
controle("branches : locales, courante", locales_par_nom["main"] and locales_par_nom["main"].courante == true and locales_par_nom[nom1] ~= nil)
distante_main = nil
for _, entree in ipairs infos.distantes
  if entree.nom == "origin/main"
    distante_main = entree
controle("branches : distante origin/main", distante_main and distante_main.distant == "origin")
controle("branches : branche par défaut de l'origine", infos.defaut == "main", tostring(infos.defaut))
avec_echec("supprimer la branche courante est refusé", "refuse", () -> M.supprimer_branche(git, clone1, "main"))
avec_echec("supprimer une branche non fusionnée non poussée est refusé", "refuse", () -> M.supprimer_branche(git, clone1, nom1))
avec_ok("supprimer la branche en la forçant", () -> M.supprimer_branche(git, clone1, nom1, { force: true }))
infos = avec_ok("branches après suppression forcée", () -> M.branches(git, clone1))
reste_branche = false
for _, entree in ipairs infos.locales
  if entree.nom == nom1
    reste_branche = true
controle("branche supprimée absente des locales", not reste_branche)

-- ---------------------------------------------------------------------------
-- Création de branche avec modifications emportées

ecrire(joindre(clone1, "modif-emportee.txt"), "modif en cours\n")
avec_ok("créer une branche en emportant les modifications", () -> M.creer_branche(git, clone1, "branche-modifs", { basculer: true }))
controle("la modification est emportée sur la nouvelle branche", existe(joindre(clone1, "modif-emportee.txt")))
etat_modifs = avec_ok("état après création avec modifications", () -> M.etat(git, clone1))
controle("la branche courante est la nouvelle", etat_modifs.branche == "branche-modifs", tostring(etat_modifs.branche))
-- nettoyage
os.remove(joindre(clone1, "modif-emportee.txt"))
avec_ok("revenir sur main", () -> M.changer_branche(git, clone1, "main"))
avec_ok("supprimer la branche modifs en la forçant", () -> M.supprimer_branche(git, clone1, "branche-modifs", { force: true }))

-- ---------------------------------------------------------------------------
-- Commits uniques avec branches distantes présentes

avec_ok("créer la branche uniques-dist", () -> M.creer_branche(git, clone1, "uniques-dist"))
avec_ok("changer vers uniques-dist", () -> M.changer_branche(git, clone1, "uniques-dist"))
ecrire(joindre(clone1, "u1.txt"), "u1\n")
avec_ok("validation uniques 1", () -> M.valider(git, clone1, { message: "u1", nom: NOM, courriel: COURRIEL, chemins: { "u1.txt" } }))
ecrire(joindre(clone1, "u2.txt"), "u2\n")
avec_ok("validation uniques 2", () -> M.valider(git, clone1, { message: "u2", nom: NOM, courriel: COURRIEL, chemins: { "u2.txt" } }))
avec_ok("revenir sur main pour compter", () -> M.changer_branche(git, clone1, "main"))
n_nd = avec_ok("commits uniques non envoyés (branches distantes présentes)", () -> M.commits_uniques(git, clone1, "uniques-dist"))
controle("deux commits uniques non envoyés", n_nd == 2, tostring(n_nd))
-- envoi de la branche
pousse_ud = avec_ok("pousser uniques-dist", () -> M.pousser(git, clone1, { branche: "uniques-dist", jeton: "jeton", utilisateur: "moi" }))
n_0 = avec_ok("commits uniques après envoi", () -> M.commits_uniques(git, clone1, "uniques-dist"))
controle("zéro commit unique après envoi", n_0 == 0, tostring(n_0))
_, err_inconnue = M.commits_uniques(git, clone1, "branche-absente-xyz")
controle("commits uniques d'une branche inconnue : erreur", err_inconnue != nil, tostring(err_inconnue))
-- nettoyage
avec_ok("supprimer la branche uniques-dist en la forçant", () -> M.supprimer_branche(git, clone1, "uniques-dist", { force: true }))

-- ---------------------------------------------------------------------------
-- Validation partielle, historique, différences

etat = avec_ok("état avant la validation partielle", () -> M.etat(git, clone1))
tete_avant_partiel = etat.tete
ajouter(joindre(clone1, "café.sil"), "ligne café validée\n")
ajouter(joindre(clone1, "simple.txt"), "ligne simple en attente\n")
ecrire(joindre(clone1, "nouveau2.sil"), "nouveau deux\n")
avec_echec("valider sans message est refusé", "refuse", () -> M.valider(git, clone1, {
  nom: NOM
  courriel: COURRIEL
  chemins: { "café.sil" }
}))
avec_echec("valider avec un courriel sans @ est refusé", "refuse", () -> M.valider(git, clone1, {
  message: "x"
  nom: NOM
  courriel: "pas-un-courriel"
  chemins: { "café.sil" }
}))
avec_echec("valider sans chemin est refusé", "refuse", () -> M.valider(git, clone1, {
  message: "x"
  nom: NOM
  courriel: COURRIEL
  chemins: {}
}))
id_partiel = avec_ok("validation partielle d'un seul fichier", () -> M.valider(git, clone1, {
  message: "validation partielle café"
  nom: NOM
  courriel: COURRIEL
  chemins: { "café.sil" }
}))
etat = avec_ok("état après la validation partielle", () -> M.etat(git, clone1))
controle("validation partielle : seul café.sil est validé", trouver_entree(etat, "café.sil") == nil and
  trouver_entree(etat, "simple.txt") and trouver_entree(etat, "simple.txt").genre == "modifie" and
  trouver_entree(etat, "nouveau2.sil") and trouver_entree(etat, "nouveau2.sil").genre == "nouveau")

hist = avec_ok("historique", () -> M.historique(git, clone1, {}))
controle("historique : tête et métadonnées", hist[1] and hist[1].id == id_partiel and hist[1].auteur == NOM and
  hist[1].courriel == COURRIEL and hist[1].sujet == "validation partielle café" and hist[1].temps > 0 and
  hist[1].court == id_partiel\sub(1, #hist[1].court) and hist[1].parents[1] == tete_avant_partiel, erreur_texte(hist[1]))
controle("historique : validation non poussée marquée fausse", hist[1] and hist[1].pousse == false)
graine_pousse = false
graine_sans_parent = false
for _, entree in ipairs hist
  if entree.id == id_graine
    graine_pousse = entree.pousse and true or false
    graine_sans_parent = #entree.parents == 0
controle("historique : validation poussée marquée vraie", graine_pousse)
controle("historique : premier commit sans parent", graine_sans_parent)
hist_decale = avec_ok("historique décalé", () -> M.historique(git, clone1, { nombre: 1, depuis: 1 }))
controle("historique décalé par depuis", hist_decale[1] and hist_decale[1].id == tete_avant_partiel and #hist_decale == 1)

ajouter(joindre(clone1, "simple.txt"), "ligne de diff\n")
diff0 = avec_ok("différence non validée", () -> M.diff(git, clone1, {}))
entree_diff = trouver_entree({ fichiers: diff0.fichiers }, "simple.txt")
controle("diff : texte, fichiers et compteurs", diff0.tronque == false and contient_texte(diff0.texte, "ligne de diff") and
  entree_diff and entree_diff.ajouts >= 2 and entree_diff.retraits == 0 and entree_diff.binaire == false, tostring(diff0.texte))
diff_simple = avec_ok("différence d'un seul chemin", () -> M.diff(git, clone1, { chemin: "simple.txt" }))
controle("diff par chemin : le reste n'y est pas", contient_texte(diff_simple.texte, "ligne de diff") and not contient_texte(diff_simple.texte, "nouveau2"))
montre = avec_ok("montrer la validation partielle", () -> M.montrer(git, clone1, id_partiel))
entree_montre = trouver_entree({ fichiers: montre.fichiers }, "café.sil")
controle("montrer : la ligne validée", contient_texte(montre.texte, "ligne café validée") and entree_montre and entree_montre.ajouts == 1)
montre_graine = avec_ok("montrer le premier commit", () -> M.montrer(git, clone1, id_graine))
entree_graine = trouver_entree({ fichiers: montre_graine.fichiers }, "café.sil")
controle("montrer le premier commit : contenu initial", contient_texte(montre_graine.texte, "café accentué première version") and entree_graine and entree_graine.ajouts == 1)

avec_ok("abandonner le reste avant la suite", () -> M.abandonner(git, clone1, { "simple.txt" }))
unix.unlink(joindre(clone1, "nouveau2.sil"))

-- ---------------------------------------------------------------------------
-- Reculer : permis, refusé si modifié, avec garde, refusé après poussée

ajouter(joindre(clone1, "simple.txt"), "ligne à reculer\n")
id_recul = avec_ok("validation à reculer", () -> M.valider(git, clone1, {
  message: "ligne à reculer"
  nom: NOM
  courriel: COURRIEL
  chemins: { "simple.txt" }
}))
ajouter(joindre(clone1, "café.sil"), "sale avant recul\n")
avec_echec("reculer avec des modifications suivies est refusé", "modifie", () -> M.reculer(git, clone1, id_partiel, {}))
etat = avec_ok("état après le refus de reculer", () -> M.etat(git, clone1))
controle("recul refusé : la tête n'a pas bougé", etat.tete == id_recul)
avec_ok("abandonner la saleté avant le recul", () -> M.abandonner(git, clone1, { "café.sil" }))
avec_ok("reculer à la validation partielle", () -> M.reculer(git, clone1, id_partiel, {}))
etat = avec_ok("état après le recul", () -> M.etat(git, clone1))
controle("recul permis : tête et contenu revenus", etat.tete == id_partiel and lire(joindre(clone1, "simple.txt")) == "un\ndeux\n")
ajouter(joindre(clone1, "simple.txt"), "ligne gardée\n")
id_garde = avec_ok("validation à reculer en gardant", () -> M.valider(git, clone1, {
  message: "ligne gardée"
  nom: NOM
  courriel: COURRIEL
  chemins: { "simple.txt" }
}))
avec_ok("reculer en gardant les fichiers", () -> M.reculer(git, clone1, id_partiel, { garder: true }))
etat = avec_ok("état après le recul avec garde", () -> M.etat(git, clone1))
controle("recul avec garde : le fichier garde sa ligne", etat.tete == id_partiel and contient_texte(lire(joindre(clone1, "simple.txt")), "ligne gardée"))
avec_ok("abandonner la ligne gardée", () -> M.abandonner(git, clone1, { "simple.txt" }))
avec_ok("pousser la principale après les reculs (option)", () -> M.pousser(git, clone1, {
  branche: "main"
  jeton: "jeton"
  utilisateur: "moi"
  meme_principale: true
}))
avec_echec("reculer après une poussée est refusé", "pousse", () -> M.reculer(git, clone1, id_graine, {}))
etat = avec_ok("état après le refus de recul poussé", () -> M.etat(git, clone1))
controle("recul poussé refusé : la tête n'a pas bougé", etat.tete == id_partiel)
avec_echec("reculer hors de l'historique de la branche est refusé", "refuse", () -> M.reculer(git, clone1, id_branche, {}))

-- ---------------------------------------------------------------------------
-- Revenir : un retour simple

avec_ok("revenir de la validation partielle", () -> M.revenir(git, clone1, id_partiel, {
  nom: NOM
  courriel: COURRIEL
}))
controle("revenir : la ligne validée a disparu", not contient_texte(lire(joindre(clone1, "café.sil")), "ligne café validée"))
hist = avec_ok("historique après le retour", () -> M.historique(git, clone1, { nombre: 1 }))
controle("historique après retour : sujet Revert", hist[1] and contient_texte(hist[1].sujet, "Revert"), hist[1] and hist[1].sujet)

-- ---------------------------------------------------------------------------
-- Second clone : poussée, refus non-fast-forward, mise à jour, conflit annulé

clone2 = joindre(travail, "clone2")
avec_ok("cloner un second dépôt", () -> M.cloner(git, adresse_http, clone2, {
  jeton: "jeton"
  utilisateur: "moi"
  delai: 30
}))
controle("second clone : contenu poussé", contient_texte(lire(joindre(clone2, "café.sil")), "ligne café validée"))
avec_ok("créer la branche partagée dans le second clone", () -> M.creer_branche(git, clone2, "partagee"))
avec_ok("changer vers la branche partagée (second clone)", () -> M.changer_branche(git, clone2, "partagee"))
ecrire(joindre(clone2, "partage.txt"), "base\n")
ecrire(joindre(clone2, "conflit.txt"), "base\n")
avec_ok("valider la base partagée", () -> M.valider(git, clone2, {
  message: "base partagée"
  nom: NOM
  courriel: COURRIEL
  chemins: { "partage.txt", "conflit.txt" }
}))
pousse_partage = avec_ok("pousser la branche partagée", () -> M.pousser(git, clone2, {
  branche: "partagee"
  jeton: "jeton"
  utilisateur: "moi"
}))
controle("lien de la poussée partagée", pousse_partage and pousse_partage.lien == adresse_http_sans_git, pousse_partage and pousse_partage.lien)

avec_ok("récupérer dans le premier clone", () -> M.recuperer(git, clone1, { jeton: "jeton", utilisateur: "moi" }))
avec_ok("suivre la branche distante sans locale", () -> M.changer_branche(git, clone1, "partagee"))
etat = avec_ok("état sur la branche suivie", () -> M.etat(git, clone1))
controle("branche suivie : courante et amont", etat.branche == "partagee" and etat.amont == "origin/partagee" and #etat.fichiers == 0, tostring(etat.branche) .. " " .. tostring(etat.amont))

ajouter(joindre(clone1, "partage.txt"), "ligne clone1\n")
id_div1 = avec_ok("validation divergente du premier clone", () -> M.valider(git, clone1, {
  message: "divergence clone1"
  nom: NOM
  courriel: COURRIEL
  chemins: { "partage.txt" }
}))
ecrire(joindre(clone2, "clone2.txt"), "clone2\n")
avec_ok("validation divergente du second clone", () -> M.valider(git, clone2, {
  message: "divergence clone2"
  nom: NOM
  courriel: COURRIEL
  chemins: { "clone2.txt" }
}))
avec_ok("pousser la divergence du second clone", () -> M.pousser(git, clone2, {
  branche: "partagee"
  jeton: "jeton"
  utilisateur: "moi"
}))
err_non_ff = avec_echec("poussée divergente du premier clone", "retard", () -> M.pousser(git, clone1, {
  branche: "partagee"
  jeton: "jeton"
  utilisateur: "moi"
}))
controle("refus non-fast-forward : cause retard, message de récupération, sans jeton", contient_texte(err_non_ff.message, "récupérez") and sans_jeton(err_non_ff), erreur_texte(err_non_ff))
etat = avec_ok("état après le refus non-fast-forward", () -> M.etat(git, clone1))
controle("refus non-fast-forward : tête inchangée", etat.tete == id_div1)

avec_ok("récupérer la divergence distante", () -> M.recuperer(git, clone1, { jeton: "jeton", utilisateur: "moi" }))
mise = avec_ok("mettre à jour par fusion", () -> M.mettre_a_jour(git, clone1, {
  reference: "origin/partagee"
  nom: NOM
  courriel: COURRIEL
}))
controle("mise à jour par fusion : avance vraie, déjà faux", mise.avance == true and mise.deja == false)
etat = avec_ok("état après la fusion", () -> M.etat(git, clone1))
controle("fusion : les deux fichiers sont là, arbre propre", existe(joindre(clone1, "clone2.txt")) and #etat.fichiers == 0)
id_fusion = etat.tete
hist = avec_ok("historique de la fusion", () -> M.historique(git, clone1, { nombre: 1 }))
controle("fusion : deux parents", hist[1] and hist[1].id == id_fusion and #hist[1].parents == 2)
mise_deja = avec_ok("mettre à jour une seconde fois", () -> M.mettre_a_jour(git, clone1, {
  reference: "origin/partagee"
  nom: NOM
  courriel: COURRIEL
}))
controle("mise à jour déjà faite : avance faux, déjà vrai", mise_deja.avance == false and mise_deja.deja == true)
err_fusion = avec_echec("revenir d'une fusion est refusé", "refuse", () -> M.revenir(git, clone1, id_fusion, {
  nom: NOM
  courriel: COURRIEL
}))
controle("revenir une fusion : message de fusion", contient_texte(err_fusion.message, "fusion"), erreur_texte(err_fusion))

ecrire(joindre(clone1, "conflit.txt"), "clone1\n")
id_conf1 = avec_ok("validation de conflit du premier clone", () -> M.valider(git, clone1, {
  message: "conflit clone1"
  nom: NOM
  courriel: COURRIEL
  chemins: { "conflit.txt" }
}))
ecrire(joindre(clone2, "conflit.txt"), "clone2\n")
avec_ok("validation de conflit du second clone", () -> M.valider(git, clone2, {
  message: "conflit clone2"
  nom: NOM
  courriel: COURRIEL
  chemins: { "conflit.txt" }
}))
avec_ok("pousser le conflit du second clone", () -> M.pousser(git, clone2, {
  branche: "partagee"
  jeton: "jeton"
  utilisateur: "moi"
}))
avec_ok("récupérer le conflit distant", () -> M.recuperer(git, clone1, { jeton: "jeton", utilisateur: "moi" }))
err_conflit_merge = avec_echec("mise à jour en conflit", "conflit", () -> M.mettre_a_jour(git, clone1, {
  reference: "origin/partagee"
  nom: NOM
  courriel: COURRIEL
}))
fichiers_conflit = err_conflit_merge and err_conflit_merge.fichiers or {}
trouve_conf = false
for _, chemin in ipairs fichiers_conflit
  if chemin == "conflit.txt"
    trouve_conf = true
controle("conflit de mise à jour : le fichier est nommé", trouve_conf, table.concat(fichiers_conflit, ","))
etat = avec_ok("état après le conflit annulé", () -> M.etat(git, clone1))
controle("conflit annulé : dépôt inchangé", etat.tete == id_conf1 and #etat.fichiers == 0 and
  lire(joindre(clone1, "conflit.txt")) == "clone1\n" and not existe(joindre(clone1, ".git/MERGE_HEAD")))

-- ---------------------------------------------------------------------------
-- Revenir en conflit, binaire et renommage (dépôt local dédié)

repo_rev = joindre(travail, "repo-revenir")
avec_ok("initialiser le dépôt de retour", () -> M.initialiser(git, repo_rev))
ecrire(joindre(repo_rev, "texte.sil"), "un\n")
ecrire(joindre(repo_rev, "image.dat"), "a" .. string.char(0, 1, 255) .. "b\n")
id_rev1 = avec_ok("valider la base du retour", () -> M.valider(git, repo_rev, {
  message: "base retour"
  nom: NOM
  courriel: COURRIEL
  chemins: { "texte.sil", "image.dat" }
}))
ecrire(joindre(repo_rev, "image.dat"), "x" .. string.char(0, 9, 8) .. "y\n")
diff_bin = avec_ok("différence binaire", () -> M.diff(git, repo_rev, {}))
entree_bin = trouver_entree({ fichiers: diff_bin.fichiers }, "image.dat")
controle("diff binaire signalé", entree_bin and entree_bin.binaire == true)
avec_ok("abandonner le binaire modifié", () -> M.abandonner(git, repo_rev, { "image.dat" }))
r = M.lancer(git, { "-C", repo_rev, "mv", "texte.sil", "texte renommé.sil" }, {})
controle("renommage préparé pour l'état", r.code == 0, tostring(r.erreurs))
etat = avec_ok("état avec un renommage", () -> M.etat(git, repo_rev))
entree_renomme = trouver_entree(etat, "texte renommé.sil")
controle("état : renommage avec ancien chemin", entree_renomme and entree_renomme.genre == "renomme" and entree_renomme.ancien == "texte.sil", erreur_texte(entree_renomme))
r = M.lancer(git, { "-C", repo_rev, "mv", "texte renommé.sil", "texte.sil" }, {})
controle("renommage défait pour la suite", r.code == 0, tostring(r.erreurs))
ecrire(joindre(repo_rev, "texte.sil"), "deux\n")
id_rev2 = avec_ok("valider deux", () -> M.valider(git, repo_rev, {
  message: "deux"
  nom: NOM
  courriel: COURRIEL
  chemins: { "texte.sil" }
}))
ecrire(joindre(repo_rev, "texte.sil"), "trois\n")
id_rev3 = avec_ok("valider trois", () -> M.valider(git, repo_rev, {
  message: "trois"
  nom: NOM
  courriel: COURRIEL
  chemins: { "texte.sil" }
}))
err_rev_conflit = avec_echec("revenir en conflit", "conflit", () -> M.revenir(git, repo_rev, id_rev2, {
  nom: NOM
  courriel: COURRIEL
}))
etat = avec_ok("état après le retour en conflit annulé", () -> M.etat(git, repo_rev))
controle("retour en conflit annulé : dépôt inchangé", etat.tete == id_rev3 and #etat.fichiers == 0 and
  lire(joindre(repo_rev, "texte.sil")) == "trois\n" and not existe(joindre(repo_rev, ".git/REVERT_HEAD")))
fichiers_rev = err_rev_conflit and err_rev_conflit.fichiers or {}
trouve_rev = false
for _, chemin in ipairs fichiers_rev
  if chemin == "texte.sil"
    trouve_rev = true
controle("retour en conflit : le fichier est nommé", trouve_rev, table.concat(fichiers_rev, ","))

-- ---------------------------------------------------------------------------
-- Fourche et refus d'accès à la poussée

err_acces_push = avec_echec("poussée avec un mauvais jeton", "acces", () -> M.pousser(git, clone1, {
  branche: "partagee"
  jeton: "fauxjeton"
  utilisateur: "moi"
}))
controle("refus d'accès à la poussée : la fourche est suggérée, sans jeton", contient_texte(err_acces_push.message, "fourche") and sans_jeton(err_acces_push), erreur_texte(err_acces_push))

avec_ok("régler le distant fourche", () -> M.regler_distant(git, clone2, "fourche", adresse_fourche))
controle("lire le distant fourche", M.distant(git, clone2, "fourche") == adresse_fourche)
controle("le distant origin est inchangé par la fourche", M.distant(git, clone2, "origin") == adresse_http)
avec_ok("créer la branche pour la fourche", () -> M.creer_branche(git, clone2, "pour-fourche"))
avec_ok("changer vers la branche pour la fourche", () -> M.changer_branche(git, clone2, "pour-fourche"))
ecrire(joindre(clone2, "fourche.txt"), "fourche\n")
avec_ok("valider pour la fourche", () -> M.valider(git, clone2, {
  message: "pour la fourche"
  nom: NOM
  courriel: COURRIEL
  chemins: { "fourche.txt" }
}))
pousse_fourche = avec_ok("pousser vers la fourche", () -> M.pousser(git, clone2, {
  distant: "fourche"
  branche: "pour-fourche"
  jeton: "jeton"
  utilisateur: "moi"
}))
controle("lien de la poussée vers la fourche", pousse_fourche and pousse_fourche.lien == adresse_fourche_sans_git, pousse_fourche and pousse_fourche.lien)
controle("distant fourche inchangé après la poussée", M.distant(git, clone2, "fourche") == adresse_fourche)
avec_echec("poussée de la principale vers la fourche sans option", "refuse", () -> M.pousser(git, clone2, {
  distant: "fourche"
  branche: "main"
  jeton: "jeton"
  utilisateur: "moi"
}))

-- ---------------------------------------------------------------------------
-- Commits uniques d'une branche (rev-list --exclude)

repo_u = joindre(travail, "uniques")
avec_ok("initialiser le dépôt uniques", () -> M.initialiser(git, repo_u))
ecrire(joindre(repo_u, "base.txt"), "base\n")
id_u0 = avec_ok("validation initiale uniques", () -> M.valider(git, repo_u, {
  message: "base"
  nom: NOM
  courriel: COURRIEL
  chemins: { "base.txt" }
}))
avec_ok("créer la branche sujet", () -> M.creer_branche(git, repo_u, "sujet"))
avec_ok("changer vers la branche sujet", () -> M.changer_branche(git, repo_u, "sujet"))
ecrire(joindre(repo_u, "base.txt"), "sujet1\n")
avec_ok("validation sujet 1", () -> M.valider(git, repo_u, { message: "s1", nom: NOM, courriel: COURRIEL, chemins: { "base.txt" } }))
ecrire(joindre(repo_u, "base.txt"), "sujet2\n")
avec_ok("validation sujet 2", () -> M.valider(git, repo_u, { message: "s2", nom: NOM, courriel: COURRIEL, chemins: { "base.txt" } }))
avec_ok("revenir sur main", () -> M.changer_branche(git, repo_u, "main"))
ecrire(joindre(repo_u, "autre.txt"), "autre\n")
avec_ok("validation main", () -> M.valider(git, repo_u, { message: "m1", nom: NOM, courriel: COURRIEL, chemins: { "autre.txt" } }))
n_uniques = avec_ok("compter les commits uniques de sujet", () -> M.commits_uniques(git, repo_u, "sujet"))
controle("deux commits uniques sur la branche sujet", n_uniques == 2, tostring(n_uniques))
n_uniques_main = avec_ok("compter les commits uniques de main", () -> M.commits_uniques(git, repo_u, "main"))
controle("un commit unique sur main", n_uniques_main == 1, tostring(n_uniques_main))
_, err_uniques = M.commits_uniques(git, repo_u, "absente")
controle("commits uniques d'une branche absente : erreur", err_uniques != nil, tostring(err_uniques))

-- nom_branche : refus si pris (option)
nom_libre = avec_ok("nom de branche libre (mode refus)", () -> M.nom_branche(git, repo_u, "Nouvelle idée", { exiger_libre: true }))
controle("nom libre simplifié", nom_libre == "nouvelle-idee", nom_libre)
_, err_pris = M.nom_branche(git, repo_u, "sujet", { exiger_libre: true })
controle("nom de branche pris refusé", err_pris != nil and err_pris.cause == "existe", erreur_texte(err_pris))

-- ---------------------------------------------------------------------------
-- initialiser avec une branche personnalisée
init_perso = joindre(travail, "init-perso")
avec_ok("initialiser avec branche personnalisee", () -> M.initialiser(git, init_perso, { branche: "tronc" }))
controle("principale_locale apres init personnalise", M.principale_locale(git, init_perso) == "tronc", tostring(M.principale_locale(git, init_perso)))
ecrire(joindre(init_perso, "f.txt"), "x\n")
avec_ok("validation initiale personnalisee", () -> M.valider(git, init_perso, { message: "x", nom: NOM, courriel: COURRIEL, chemins: { "f.txt" } }))
infos_perso = avec_ok("branches du depot personnalise", () -> M.branches(git, init_perso))
controle("branches.defaut personnalise", infos_perso.defaut == "tronc", tostring(infos_perso.defaut))
init_bad = joindre(travail, "init-bad")
res_bad, err_bad = M.initialiser(git, init_bad, { branche: "a..b" })
controle("init avec branche invalide refuse", res_bad == nil, tostring(res_bad))
controle("init avec branche invalide cause refuse", type(err_bad) == "table" and err_bad.cause == "refuse", erreur_texte(err_bad))

-- ---------------------------------------------------------------------------
-- Publier : dépôt vide, reprise, dépôt occupé refusé, amont réglé

creer_depot_nu_publier = (nom) ->
  chemin = joindre(travail, "srv/" .. nom)
  r = M.lancer(git, { "init", "--bare", "-b", "main", chemin }, {})
  controle("publier : dépôt nu " .. nom .. " créé", r.code == 0, tostring(r.erreurs))
  r = M.lancer(git, { "--git-dir", chemin, "config", "http.receivepack", "true" }, {})
  controle("publier : dépôt nu " .. nom .. " ouvert aux poussées", r.code == 0, tostring(r.erreurs))
  chemin

adresse_publier = (nom) ->
  "http://127.0.0.1:" .. tostring(port) .. "/" .. nom

branches_distantes = (chemin) ->
  M.lancer(git, { "--git-dir", chemin, "for-each-ref", "--format=%(objectname) %(refname)", "refs/heads" }, {})

repo_pub = joindre(travail, "repo-publier")
avec_ok("publier : initialiser le dépôt local", () -> M.initialiser(git, repo_pub))
ecrire(joindre(repo_pub, "doc.sil"), "document à publier\n")
id_pub = avec_ok("publier : validation initiale", () -> M.valider(git, repo_pub, {
  message: "à publier"
  nom: NOM
  courriel: COURRIEL
  chemins: { "doc.sil" }
}))
avec_ok("publier : créer la branche de travail locale", () -> M.creer_branche(git, repo_pub, "scriptorium/test-publier"))
distant_pub = creer_depot_nu_publier("publier-vide.git")
avec_ok("publier : régler le distant vide", () -> M.regler_distant(git, repo_pub, "origin", adresse_publier("publier-vide.git")))
res_pub = avec_ok("publier sur un dépôt vide", () -> M.publier(git, repo_pub, {
  principale: "main"
  travail: "scriptorium/test-publier"
  jeton: "jeton"
  utilisateur: "moi"
}))
controle("publier : branches rendues", res_pub.branches[1] == "main" and res_pub.branches[2] == "scriptorium/test-publier", erreur_texte(res_pub))
r = branches_distantes(distant_pub)
controle("publier vide : deux branches distantes au même commit", r.code == 0 and occurrences(r.sortie, "refs/heads/main") == 1 and
  occurrences(r.sortie, "refs/heads/scriptorium/test-publier") == 1 and occurrences(r.sortie, id_pub) == 2, tostring(r.sortie) .. tostring(r.erreurs))
controle("publier : amont de la principale (distant)", contient_texte((M.lancer(git, { "-C", repo_pub, "config", "--get", "branch.main.remote" }, {})).sortie, "origin"))
controle("publier : amont de la principale (fusion)", contient_texte((M.lancer(git, { "-C", repo_pub, "config", "--get", "branch.main.merge" }, {})).sortie, "refs/heads/main"))
controle("publier : amont de la branche de travail (distant)", contient_texte((M.lancer(git, { "-C", repo_pub, "config", "--get", "branch.scriptorium/test-publier.remote" }, {})).sortie, "origin"))
controle("publier : amont de la branche de travail (fusion)", contient_texte((M.lancer(git, { "-C", repo_pub, "config", "--get", "branch.scriptorium/test-publier.merge" }, {})).sortie, "refs/heads/scriptorium/test-publier"))
controle("publier : origin/HEAD sur la principale", contient_texte((M.lancer(git, { "-C", repo_pub, "symbolic-ref", "refs/remotes/origin/HEAD" }, {})).sortie, "refs/remotes/origin/main"))

repo_reprise = joindre(travail, "repo-reprise")
avec_ok("reprise : initialiser le dépôt local", () -> M.initialiser(git, repo_reprise))
ecrire(joindre(repo_reprise, "doc.sil"), "document repris\n")
id_reprise = avec_ok("reprise : validation initiale", () -> M.valider(git, repo_reprise, {
  message: "repris"
  nom: NOM
  courriel: COURRIEL
  chemins: { "doc.sil" }
}))
avec_ok("reprise : créer la branche de travail locale", () -> M.creer_branche(git, repo_reprise, "scriptorium/test-reprise"))
distant_reprise = creer_depot_nu_publier("publier-reprise.git")
avec_ok("reprise : régler le distant", () -> M.regler_distant(git, repo_reprise, "origin", adresse_publier("publier-reprise.git")))
avec_ok("reprise : pousser seulement la principale", () -> M.pousser(git, repo_reprise, {
  branche: "main"
  jeton: "jeton"
  utilisateur: "moi"
  meme_principale: true
}))
r = branches_distantes(distant_reprise)
controle("reprise : une seule branche distante avant la publication", r.code == 0 and occurrences(r.sortie, "\n") == 1, tostring(r.sortie))
avec_ok("reprise : publier complète la branche de travail", () -> M.publier(git, repo_reprise, {
  principale: "main"
  travail: "scriptorium/test-reprise"
  jeton: "jeton"
  utilisateur: "moi"
}))
r = branches_distantes(distant_reprise)
controle("reprise : deux branches distantes au même commit", r.code == 0 and occurrences(r.sortie, "refs/heads/main") == 1 and
  occurrences(r.sortie, "refs/heads/scriptorium/test-reprise") == 1 and occurrences(r.sortie, id_reprise) == 2, tostring(r.sortie) .. tostring(r.erreurs))

repo_occupe = joindre(travail, "repo-occupe")
avec_ok("occupé : initialiser le dépôt local", () -> M.initialiser(git, repo_occupe))
ecrire(joindre(repo_occupe, "doc.sil"), "document qui ne doit pas écraser\n")
id_occupe = avec_ok("occupé : validation initiale", () -> M.valider(git, repo_occupe, {
  message: "occupé"
  nom: NOM
  courriel: COURRIEL
  chemins: { "doc.sil" }
}))
avec_ok("occupé : créer la branche de travail locale", () -> M.creer_branche(git, repo_occupe, "scriptorium/test-occupe"))
repo_autre = joindre(travail, "repo-autre-histoire")
avec_ok("occupé : initialiser l’autre histoire", () -> M.initialiser(git, repo_autre))
ecrire(joindre(repo_autre, "autre.txt"), "autre histoire\n")
avec_ok("occupé : valider l’autre histoire", () -> M.valider(git, repo_autre, {
  message: "autre"
  nom: NOM
  courriel: COURRIEL
  chemins: { "autre.txt" }
}))
distant_occupe = creer_depot_nu_publier("publier-occupe.git")
avec_ok("occupé : régler l’autre histoire sur le dépôt distant", () -> M.regler_distant(git, repo_autre, "origin", adresse_publier("publier-occupe.git")))
avec_ok("occupé : l’autre histoire est poussée dans le dépôt distant", () -> M.pousser(git, repo_autre, {
  branche: "main"
  jeton: "jeton"
  utilisateur: "moi"
  meme_principale: true
}))
avec_ok("occupé : régler le distant occupé", () -> M.regler_distant(git, repo_occupe, "origin", adresse_publier("publier-occupe.git")))
refs_avant = branches_distantes(distant_occupe)
controle("occupé : photo des références distantes avant", refs_avant.code == 0 and occurrences(refs_avant.sortie, "refs/heads/main") == 1 and not contient_texte(refs_avant.sortie, id_occupe), tostring(refs_avant.sortie))
avec_echec("publier sur un dépôt occupé d’une autre histoire", "occupe", () -> M.publier(git, repo_occupe, {
  principale: "main"
  travail: "scriptorium/test-occupe"
  jeton: "jeton"
  utilisateur: "moi"
}))
refs_apres = branches_distantes(distant_occupe)
controle("occupé : références distantes inchangées après le refus", refs_apres.code == 0 and refs_apres.sortie == refs_avant.sortie, tostring(refs_apres.sortie))

-- ---------------------------------------------------------------------------
-- Jeton absent de .git et durée

controle("jeton absent de tout .git du premier clone", arbre_sans_jeton(joindre(clone1, ".git")))
ecoule = os.time() - debut
controle("durée du test inférieure à 60 secondes", ecoule < 60, tostring(ecoule) .. " s")
print("depot-git : " .. tostring(compteur) .. " contrôles réussis en " .. tostring(ecoule) .. " s")
