-- Test de l'arrêt des sous-processus : un fils qui a avalé SIGTERM entre le
-- fork et l'execve doit être tué quand le signal est répété, et un fils
-- ordinaire doit s'arrêter dès le premier SIGTERM.
--
-- Lancement : compiler ce test et lua/scriptorium/processus.moon, puis
--   scriptorium.com -i processus-arret.lua DOSSIER_COMPILE
-- (DOSSIER_COMPILE contient scriptorium/processus.lua).

dossier_compile = arg and arg[1]

echec = (message) ->
  io.stderr\write("processus-arret : échec : " .. tostring(message) .. "\n")
  os.exit(1)

if not dossier_compile
  echec("argument manquant (DOSSIER_COMPILE)")

package.path = dossier_compile .. "/?.lua;" .. dossier_compile .. "/?/init.lua;" .. (package.path or "")

ok_require, processus = pcall(require, "scriptorium.processus")
if not ok_require or type(processus) != "table"
  echec("chargement de scriptorium.processus : " .. tostring(processus))

compteur = 0
controle = (nom, condition, details) ->
  compteur += 1
  if not condition
    message = "contrôle « " .. nom .. " »"
    if details != nil
      message = message .. " : " .. tostring(details)
    echec(message)
  print("processus-arret : " .. nom .. " : réussi")

maintenant = ->
  s, ns = unix.clock_gettime unix.CLOCK_MONOTONIC
  if ns == nil
    return s
  s + ns / 1000000000

attendre = (secondes) ->
  unix.nanosleep(math.floor(secondes), math.floor((secondes % 1) * 1000000000))

lire_tout = (fd) ->
  morceaux = {}
  while true
    donnees, err = unix.read(fd)
    if donnees == ""
      break
    if not donnees
      if err\errno! == unix.EINTR
        continue
      break
    morceaux[#morceaux + 1] = donnees
  table.concat(morceaux)

ecrire_nombre = (fd, n) ->
  texte = tostring(n) .. "\n"
  while #texte > 0
    ecrit, err = unix.write(fd, texte)
    if ecrit
      texte = texte\sub(ecrit + 1)
    elseif err\errno! != unix.EINTR
      break

fermer_silencieux = (fd) ->
  if fd
    pcall(unix.close, fd)

existe_pid = (pid) ->
  ok, err = unix.kill(pid, 0)
  if ok
    return true
  -- ESRCH : le processus n'existe plus.
  if err and err\errno! == unix.ESRCH
    return false
  -- EPERM ou autre : le processus existe encore.
  true

attendre_pid_mort = (pid, delai) ->
  debut = maintenant!
  while maintenant! - debut < delai
    if not existe_pid(pid)
      return true
    attendre 0.05
  not existe_pid(pid)

-- Lance un fils qui exécute « commande » via processus.executer avec groupe.
-- Rend pid_fils, pid_sh, tube_sortie (lecture).
lancer_cas = (commande) ->
  lecture_pid, ecriture_pid = assert unix.pipe!
  lecture_sortie, ecriture_sortie = assert unix.pipe!
  pid_fils = assert unix.fork!
  if pid_fils == 0
    unix.close lecture_pid
    unix.close lecture_sortie
    unix.dup ecriture_sortie, 1
    unix.dup ecriture_sortie, 2
    unix.close ecriture_sortie
    processus.intercepter!
    pid_sh = nil
    ok, err = pcall ->
      processus.executer("/bin/sh", { "sh", "-c", commande }, unix.environ!, true,
        ((donnees) -> processus.ecrire(1, donnees)),
        ((pid) ->
          pid_sh = pid
          ecrire_nombre(ecriture_pid, pid)),
        true)
    fermer_silencieux(ecriture_pid)
    if ok
      unix.exit(0)
    unix.write(2, "processus-arret (fils) : " .. tostring(err) .. "\n")
    unix.exit(1)
  unix.close ecriture_pid
  unix.close ecriture_sortie
  donnees = ""
  while not donnees\match("\n")
    morceau, err = unix.read(lecture_pid, 64)
    if morceau and #morceau > 0
      donnees = donnees .. morceau
    elseif morceau == ""
      break
    elseif err and err\errno! != unix.EINTR
      break
  unix.close lecture_pid
  pid_sh = tonumber((donnees\match("(%d+)")))
  pid_fils, pid_sh, lecture_sortie

attendre_fils = (pid_fils, delai) ->
  debut = maintenant!
  while maintenant! - debut < delai
    fini, statut = unix.wait(pid_fils, unix.WNOHANG)
    if fini == pid_fils
      return fini, statut, maintenant! - debut
    if fini == nil and statut and statut\errno! != unix.EINTR and statut\errno! != unix.ECHILD
      break
    attendre 0.05
  fini, statut = unix.wait(pid_fils, unix.WNOHANG)
  if fini == pid_fils
    return fini, statut, maintenant! - debut
  nil, statut, maintenant! - debut

tuer_si_vivant = (pid) ->
  if pid and existe_pid(pid)
    pcall(unix.kill, pid, unix.SIGKILL)
    pcall(unix.kill, -pid, unix.SIGKILL)

-- Cas 1 : le sh piège TERM ; le chef doit finir quand même (< 8 s) après des
-- SIGTERM répétés, et le sh doit être mort.
do
  pid_fils, pid_sh, sortie_fd = lancer_cas("trap '' TERM; echo pret; sleep 30")
  controle("cas 1 : pid du fils connu", type(pid_fils) == "number" and pid_fils > 0, pid_fils)
  controle("cas 1 : pid du sh connu", type(pid_sh) == "number" and pid_sh > 0, pid_sh)

  -- Attendre que le sh ait installé son piège.
  pcall(unix.fcntl, sortie_fd, unix.F_SETFL, unix.O_NONBLOCK)
  debut_pret = maintenant!
  pret = false
  tampon = ""
  while maintenant! - debut_pret < 3
    donnees, err = unix.read(sortie_fd, 64)
    if donnees and #donnees > 0
      tampon = tampon .. donnees
      if tampon\match("pret")
        pret = true
        break
    if donnees == ""
      break
    if not donnees and err and err\errno! != unix.EINTR and err\errno! != unix.EAGAIN
      break
    attendre 0.05
  fermer_silencieux(sortie_fd)
  controle("cas 1 : sh prêt", pret, "le sh n'a pas signalé pret")

  debut = maintenant!
  fini = nil
  statut = nil
  duree = 0
  while maintenant! - debut < 8
    unix.kill(pid_fils, unix.SIGTERM)
    fini, statut, duree = attendre_fils(pid_fils, 1)
    if fini == pid_fils
      duree = maintenant! - debut
      break
  if fini != pid_fils
    tuer_si_vivant(pid_sh)
    tuer_si_vivant(pid_fils)
    -- Ramasser si possible.
    pcall(unix.wait, pid_fils, unix.WNOHANG)
    controle("cas 1 : le fils finit après SIGTERM répétés", false, "toujours vivant après 8 s")
  else
    controle("cas 1 : le fils finit en moins de 8 s", duree < 8, string.format("%.2fs", duree))
    mort = attendre_pid_mort(pid_sh, 2)
    if not mort
      tuer_si_vivant(pid_sh)
    controle("cas 1 : le sh piégé est mort", mort, "pid " .. tostring(pid_sh) .. " encore vivant")

-- Cas 2 : un sh ordinaire finit dès le premier SIGTERM, en moins de 2 s.
do
  pid_fils, pid_sh, sortie_fd = lancer_cas("sleep 30")
  fermer_silencieux(sortie_fd)
  controle("cas 2 : pid du fils connu", type(pid_fils) == "number" and pid_fils > 0, pid_fils)
  controle("cas 2 : pid du sh connu", type(pid_sh) == "number" and pid_sh > 0, pid_sh)

  attendre 0.1
  debut = maintenant!
  unix.kill(pid_fils, unix.SIGTERM)
  fini, statut, _duree = attendre_fils(pid_fils, 2)
  duree = maintenant! - debut
  if fini != pid_fils
    tuer_si_vivant(pid_sh)
    tuer_si_vivant(pid_fils)
    pcall(unix.wait, pid_fils, unix.WNOHANG)
    controle("cas 2 : le fils finit dès le premier SIGTERM", false, "toujours vivant après 2 s")
  else
    controle("cas 2 : le fils finit en moins de 2 s", duree < 2, string.format("%.2fs", duree))
    mort = attendre_pid_mort(pid_sh, 2)
    if not mort
      tuer_si_vivant(pid_sh)
    controle("cas 2 : le sh est mort", mort, "pid " .. tostring(pid_sh) .. " encore vivant")

print("processus-arret : " .. tostring(compteur) .. " contrôles réussis")
