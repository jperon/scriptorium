-- Sous-processus sans shell, par les fonctions « unix » de redbean.

local processus = {}

local interruption, cible, suivis = nil, nil, {}

local function tuer (pid, signal)
  if pid then
    unix.kill(pid, signal)
  end
end

-- SIGINT, SIGTERM, SIGHUP : arrêter le sous-processus en cours et le noter.
function processus.intercepter ()
  for _, signal in ipairs({ unix.SIGINT, unix.SIGTERM, unix.SIGHUP }) do
    unix.sigaction(signal, function ()
      interruption = signal
      tuer(cible, unix.SIGTERM)
      for pid, _ in pairs(suivis) do
        tuer(pid, unix.SIGTERM)
      end
    end)
  end
  unix.sigaction(unix.SIGPIPE, unix.SIG_IGN)
end

-- Suivre/oublier un sous-processus lancé en parallèle : l'interruption le tue.
function processus.suivre (pid)
  suivis[pid] = true
end

function processus.oublier (pid)
  suivis[pid] = nil
end

-- Numéro du signal reçu, ou nil.
function processus.interruption ()
  return interruption
end

local function ecrire (fd, donnees)
  while #donnees > 0 do
    local n, erreur = unix.write(fd, donnees)
    if n then
      donnees = donnees:sub(n + 1)
    elseif erreur:errno() ~= unix.EINTR then
      return
    end
  end
end

-- Lance programme (chemin absolu) et passe sa sortie à recevoir, au fil de
-- l'eau ; erreurs comprises si « erreurs ». demarrage(pid) est appelé après le
-- lancement. Avec « groupe », le sous-processus mène un groupe de processus et
-- l'interruption les arrête tous (les tâches de fond d'un shell ignorent le
-- SIGINT du terminal). cpus : liste optionnelle de CPU pour l'affinité du fils.
-- Rend true s'il sort avec le code 0.
function processus.executer (programme, arguments, environnement, erreurs, recevoir, demarrage, groupe, cpus)
  if interruption then
    return false
  end
  local lecture, ecriture = assert(unix.pipe())
  local pid = assert(unix.fork())
  if pid == 0 then
    if groupe then
      unix.setpgid(0, 0)
    end
    if cpus then
      pcall(function ()
        local coeurs = require("scriptorium.coeurs")
        coeurs.fixer(0, cpus)
      end)
    end
    unix.dup(ecriture, 1)
    if erreurs then
      unix.dup(ecriture, 2)
    else
      unix.dup(assert(unix.open("/dev/null", unix.O_WRONLY)), 2)
    end
    unix.close(lecture)
    unix.close(ecriture)
    local _, erreur = unix.execve(programme, arguments, environnement)
    unix.write(2, "grave : " .. programme .. " : " .. tostring(erreur) .. "\n")
    unix.exit(127)
  end
  if groupe then
    -- Des deux côtés : le groupe existe avant tout signal.
    unix.setpgid(pid, pid)
  end
  cible = groupe and -pid or pid
  if interruption then
    unix.kill(cible, unix.SIGTERM)
  end
  unix.close(ecriture)
  if demarrage then
    demarrage(pid)
  end
  while true do
    local donnees, erreur = unix.read(lecture)
    if donnees == "" or (not donnees and erreur:errno() ~= unix.EINTR) then
      break
    end
    if donnees then
      recevoir(donnees)
    end
  end
  unix.close(lecture)
  local fini, statut
  repeat
    fini, statut = unix.wait(pid)
    -- En cas d'échec, unix.wait rend (nil, erreur).
  until fini or statut:errno() ~= unix.EINTR
  cible = nil
  return fini ~= nil and unix.WIFEXITED(statut) and unix.WEXITSTATUS(statut) == 0
end

-- os.execute par /bin/sh, mêmes retours ; environnement facultatif (liste de
-- « NOM=valeur »).
function processus.shell (commande, environnement)
  if not commande then
    return true
  end
  io.stdout:flush()
  local pid = assert(unix.fork())
  if pid == 0 then
    unix.execve("/bin/sh", { "sh", "-c", commande }, environnement or unix.environ())
    unix.exit(127)
  end
  local fini, statut
  repeat
    fini, statut = unix.wait(pid)
  until fini or statut:errno() ~= unix.EINTR
  if fini and unix.WIFEXITED(statut) then
    local code = unix.WEXITSTATUS(statut)
    return code == 0 or nil, "exit", code
  end
  return nil, "signal", fini and unix.WTERMSIG(statut) or 0
end

processus.ecrire = ecrire

return processus
