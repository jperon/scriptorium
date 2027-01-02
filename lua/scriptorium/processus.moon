-- Sous-processus sans shell, par les fonctions « unix » de redbean.

processus = {}

interruption, cible, suivis, premier_signal = nil, nil, {}, nil

tuer = (pid, signal) ->
  if pid
    unix.kill pid, signal

maintenant_monotone = ->
  s, ns = unix.clock_gettime unix.CLOCK_MONOTONIC
  if ns == nil
    return s
  s + ns / 1000000000

-- SIGINT, SIGTERM, SIGHUP : arrêter le sous-processus en cours et le noter.
-- Le premier signal est mémorisé ; à partir de 3 s après ce premier signal,
-- les suivants transmettent SIGKILL (le chef tue alors lui-même ses enfants
-- qui ont avalé SIGTERM, par exemple entre fork et execve).
processus.intercepter = ->
  for _, signal in ipairs { unix.SIGINT, unix.SIGTERM, unix.SIGHUP }
    unix.sigaction signal, ->
      interruption = signal
      if not premier_signal
        premier_signal = maintenant_monotone!
      a_envoyer = unix.SIGTERM
      if maintenant_monotone! - premier_signal >= 3
        a_envoyer = unix.SIGKILL
      tuer cible, a_envoyer
      for pid, _ in pairs suivis
        tuer pid, a_envoyer
  unix.sigaction unix.SIGPIPE, unix.SIG_IGN

-- Suivre/oublier un sous-processus lancé en parallèle : l'interruption le tue.
processus.suivre = (pid) ->
  suivis[pid] = true

processus.oublier = (pid) ->
  suivis[pid] = nil

-- Numéro du signal reçu, ou nil.
processus.interruption = -> interruption

ecrire = (fd, donnees) ->
  while #donnees > 0
    n, erreur = unix.write fd, donnees
    if n
      donnees = donnees\sub n + 1
    elseif erreur\errno! != unix.EINTR
      return

-- Lance programme (chemin absolu) et passe sa sortie à recevoir, au fil de
-- l'eau ; erreurs comprises si « erreurs ». demarrage(pid) est appelé après le
-- lancement. Avec « groupe », le sous-processus mène un groupe de processus et
-- l'interruption les arrête tous (les tâches de fond d'un shell ignorent le
-- SIGINT du terminal). cpus : liste optionnelle de CPU pour l'affinité du fils.
-- Rend true s'il sort avec le code 0.
processus.executer = (programme, arguments, environnement, erreurs, recevoir, demarrage, groupe, cpus) ->
  if interruption
    return false
  lecture, ecriture = assert unix.pipe!
  pid = assert unix.fork!
  if pid == 0
    if groupe
      unix.setpgid 0, 0
    if cpus
      pcall ->
        coeurs = require "scriptorium.coeurs"
        coeurs.fixer 0, cpus
    unix.dup ecriture, 1
    if erreurs
      unix.dup ecriture, 2
    else
      unix.dup (assert unix.open("/dev/null", unix.O_WRONLY)), 2
    unix.close lecture
    unix.close ecriture
    _, erreur = unix.execve programme, arguments, environnement
    unix.write 2, "grave : " .. programme .. " : " .. tostring(erreur) .. "\n"
    unix.exit 127
  if groupe
    -- Des deux côtés : le groupe existe avant tout signal.
    unix.setpgid pid, pid
  cible = groupe and -pid or pid
  if interruption
    unix.kill cible, unix.SIGTERM
  unix.close ecriture
  if demarrage
    demarrage pid
  while true
    donnees, erreur = unix.read lecture
    if donnees == "" or (not donnees and erreur\errno! != unix.EINTR)
      break
    if donnees
      recevoir donnees
  unix.close lecture
  local fini, statut
  while true
    fini, statut = unix.wait pid
    -- En cas d'échec, unix.wait rend (nil, erreur).
    break if fini or statut\errno! != unix.EINTR
  cible = nil
  fini != nil and unix.WIFEXITED(statut) and unix.WEXITSTATUS(statut) == 0

-- os.execute par /bin/sh, mêmes retours ; environnement facultatif (liste de
-- « NOM=valeur »).
processus.shell = (commande, environnement) ->
  unless commande
    return true
  io.stdout\flush!
  pid = assert unix.fork!
  if pid == 0
    unix.execve "/bin/sh", { "sh", "-c", commande }, environnement or unix.environ!
    unix.exit 127
  local fini, statut
  while true
    fini, statut = unix.wait pid
    break if fini or statut\errno! != unix.EINTR
  if fini and unix.WIFEXITED statut
    code = unix.WEXITSTATUS statut
    return code == 0 or nil, "exit", code
  nil, "signal", fini and unix.WTERMSIG(statut) or 0

processus.ecrire = ecrire

processus
