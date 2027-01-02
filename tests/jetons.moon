-- Test du module jetons (mapshared) : scriptorium.com -i tests/jetons.lua
-- Vérifie la rétention concurrente par plusieurs processus.

echec = (message) ->
  io.stderr\write "échec : ", message, "\n"
  os.exit 1

jetons = require "scriptorium.web.jetons"
unix = _G.unix

ok = jetons.demarrer()
unless ok
  -- mapshared absent : repli acceptable
  print "jetons : mapshared indisponible, test sauté"
  os.exit 0

-- cas simple
jetons.retenir("https://exemple.test/a.git", "u", "tok-a", true)
r = jetons.lire("https://exemple.test/a.git")
if not r or r.jeton != "tok-a"
  echec "lecture simple échouée"

-- concurrence : N fils retiennent chacun un jeton différent
N = 8
pids = {}
for i = 1, N
  pid = unix.fork()
  if pid == 0
    -- fils
    okr = jetons.retenir("https://h#{i}.test/depot.git", "u#{i}", "jeton-#{i}", true)
    if okr
      unix.exit(0)
    unix.exit(2)
  pids[#pids + 1] = pid

echecs = 0
for _, pid in ipairs(pids)
  _, status = unix.wait(pid)
  code = 1
  if type(status) == "number"
    if unix.WIFEXITED and unix.WIFEXITED(status)
      code = unix.WEXITSTATUS(status)
    else
      -- redbean/cosmopolitan: status peut être le code directement
      code = status
  if code != 0
    echecs += 1

if echecs > 0
  echec tostring(echecs) .. " processus fils ont échoué"

for i = 1, N
  r = jetons.lire("https://h#{i}.test/depot.git")
  if not r or r.jeton != "jeton-#{i}"
    echec "jeton manquant pour l'origine " .. tostring(i)

print "jetons : " .. tostring(N) .. " jetons concurrents retenus : réussi"
