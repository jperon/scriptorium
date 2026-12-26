-- Choix automatique du nombre de processus d'amorçage et affectation aux
-- cœurs. Tout est optionnel : sans support ou en cas d'erreur, les fonctions
-- rendent nil et l'appelant retombe sur le comportement par défaut.

local coeurs = {}

local ok_c, coeur_c = pcall(require, "coeurs")
if not ok_c then coeur_c = nil end

local function maintenant ()
  local s, ns = unix.clock_gettime()
  if ns == nil then
    return s
  end
  return s + ns / 1000000000
end

local function lire (chemin)
  local f = io.open(chemin, "rb")
  if not f then
    return nil
  end
  local donnees = f:read("a")
  f:close()
  return donnees
end

local function lire_nombre (chemin)
  local s = lire(chemin)
  if not s then
    return nil
  end
  local n = tonumber(s:match("(%-?%d+)"))
  return n
end

-- Liste des CPU autorisés par l'affinité du processus.
function coeurs.permis ()
  if not coeur_c or not coeur_c.permis then
    return nil, "module coeurs absent"
  end
  return coeur_c.permis()
end

-- Fixe l'affinité de pid (0 = soi) à la liste de CPU.
function coeurs.fixer (pid, cpus)
  if not coeur_c or not coeur_c.fixer then
    return nil, "module coeurs absent"
  end
  return coeur_c.fixer(pid, cpus)
end

-- Lit le premier CPU d'une liste de frères (thread_siblings_list) : "0-1,4".
local function premier_frere (liste)
  if not liste then
    return nil
  end
  local premier = liste:match("^(%d+)")
  if not premier then
    return nil
  end
  return tonumber(premier)
end

-- Fréquence relative d'un CPU (plus grand = plus rapide), ou 0.
local function frequence (racine, cpu)
  local base = racine .. "/cpu" .. cpu
  local n = lire_nombre(base .. "/acpi_cppc/highest_perf")
  if n then return n end
  n = lire_nombre(base .. "/cpufreq/cpuinfo_max_freq")
  if n then return n end
  n = lire_nombre(base .. "/cpufreq/scaling_max_freq")
  if n then return n end
  return 0
end

-- Cœurs physiques parmi les CPU permis : un CPU par cœur, triés du plus rapide
-- au plus lent. Rend nil si la topologie n'est pas lisible.
function coeurs.topologie (racine, permis)
  racine = racine or "/sys/devices/system/cpu"
  permis = permis or coeurs.permis()
  if not permis or #permis == 0 then
    return nil
  end
  local permis_set = {}
  for _, cpu in ipairs(permis) do permis_set[cpu] = true end

  local vu_topologie = false
  local vus = {}
  local choix = {}
  for _, cpu in ipairs(permis) do
    local freres = lire(racine .. "/cpu" .. cpu .. "/topology/thread_siblings_list")
    if freres then vu_topologie = true end
    local representant = premier_frere(freres)
    if not representant or not permis_set[representant] then
      representant = cpu
    end
    if not vus[representant] then
      vus[representant] = true
      -- garder un CPU du cœur qui est permis (le représentant si permis)
      local elu = representant
      if not permis_set[elu] then
        elu = cpu
      end
      choix[#choix + 1] = { cpu = elu, freq = frequence(racine, elu), id = representant }
    end
  end
  if not vu_topologie or #choix == 0 then
    return nil
  end
  table.sort(choix, function (a, b)
    if a.freq ~= b.freq then return a.freq > b.freq end
    return a.cpu < b.cpu
  end)
  local r = {}
  for i, c in ipairs(choix) do r[i] = c.cpu end
  return r
end

-- Charge d'essai : allocations, chaînes et tables vivantes, comme SILE.
local function charge (duree_s)
  local sac = {}
  local n = 0
  local fin = maintenant() + duree_s
  while maintenant() < fin do
    for i = 1, 200 do
      local t = {}
      for j = 1, 20 do
        t[j] = string.rep("x", 200) .. j .. "-" .. n
      end
      sac[(n % 4000) + 1] = t
      n = n + 1
    end
  end
  -- empêcher l'optimisation imaginaire : toucher le sac
  if #sac < 0 then return 0 end
  return n
end

-- Mesure n fils en parallèle sur les n premiers CPU. Rend {v1,...,vn} ou nil.
local function mesurer_n (cpus, n, duree)
  if n < 1 then return nil end
  local pipes = {}
  local pids = {}
  local ok, resultat = pcall(function ()
    for i = 1, n do
      local r, w = assert(unix.pipe())
      pipes[i] = { r = r, w = w }
    end
    local tous_fds = {}
    for i = 1, n do
      tous_fds[#tous_fds + 1] = pipes[i].r
      tous_fds[#tous_fds + 1] = pipes[i].w
    end
    for i = 1, n do
      local pid = assert(unix.fork())
      if pid == 0 then
        pcall(function ()
          unix.sigprocmask(unix.SIG_SETMASK, unix.Sigset())
          for _, signal in ipairs({ unix.SIGINT, unix.SIGTERM, unix.SIGHUP, unix.SIGPIPE, unix.SIGCHLD }) do
            unix.sigaction(signal, unix.SIG_DFL)
          end
        end)
        for _, fd in ipairs(tous_fds) do
          if fd ~= pipes[i].w then
            pcall(unix.close, fd)
          end
        end
        -- fixer l'affinité avant la charge
        pcall(coeurs.fixer, 0, { cpus[i] })
        local v = charge(duree)
        local msg = tostring(v)
        pcall(unix.write, pipes[i].w, msg)
        pcall(unix.close, pipes[i].w)
        unix.exit(0)
      end
      pids[#pids + 1] = pid
      unix.close(pipes[i].w)
      pipes[i].w = nil
    end
    local vitesses = {}
    for i = 1, n do
      local morceaux = {}
      while true do
        local d, err = unix.read(pipes[i].r)
        if d == "" or (not d and (type(err) ~= "table" or err:errno() ~= unix.EINTR)) then
          break
        end
        if d then morceaux[#morceaux + 1] = d end
      end
      unix.close(pipes[i].r)
      pipes[i].r = nil
      vitesses[i] = tonumber(table.concat(morceaux)) or 0
    end
    return vitesses
  end)

  -- fermer les descripteurs restants
  for _, p in ipairs(pipes) do
    if p.r then pcall(unix.close, p.r) end
    if p.w then pcall(unix.close, p.w) end
  end
  -- récolter tous les fils
  for _, pid in ipairs(pids) do
    repeat
      local fini, statut = unix.wait(pid)
    until fini or (statut and statut:errno() ~= unix.EINTR)
  end

  if not ok then
    return nil
  end
  return resultat
end

-- Profilage : rend une table { [n] = {v1,...,vn}, ... } pour quelques valeurs
-- de n. Budget total <= 2 s.
function coeurs.profiler (cpus, n_max)
  if not cpus or #cpus == 0 then return nil end
  n_max = math.min(n_max or #cpus, #cpus)
  if n_max < 1 then return nil end
  local valeurs = { 1, 2, 3, 4, 6, 8 }
  local ns = {}
  local vu = {}
  for _, n in ipairs(valeurs) do
    if n <= n_max and not vu[n] then
      ns[#ns + 1] = n
      vu[n] = true
    end
  end
  if not vu[n_max] and n_max > 0 then
    ns[#ns + 1] = n_max
    table.sort(ns)
  end
  -- durée par sonde pour tenir sous 2 s au total
  local duree = 1.8 / math.max(#ns, 1)
  if duree > 0.25 then duree = 0.25 end
  if duree < 0.08 then duree = 0.08 end

  local vitesses = {}
  local debut = maintenant()
  for _, n in ipairs(ns) do
    if maintenant() - debut > 2.0 then break end
    local v = mesurer_n(cpus, n, duree)
    if v then
      vitesses[n] = v
    end
  end
  if not vitesses[1] then
    return nil
  end
  return vitesses
end

-- Simulation pure : assigne les sections (longueurs) aux places de vitesses
-- données (plus longue d'abord, à la place qui finit le plus tôt). Rend la
-- durée totale (makespan) dans l'unité longueur/vitesse.
local function simuler (vitesses_place, longueurs)
  local n = #vitesses_place
  if n == 0 then return math.huge end
  local fin = {}
  for i = 1, n do fin[i] = 0 end
  local ordre = {}
  for i, l in ipairs(longueurs) do ordre[i] = { l = l } end
  table.sort(ordre, function (a, b) return a.l > b.l end)
  for _, item in ipairs(ordre) do
    local meilleur, meilleur_t = 1, math.huge
    for i = 1, n do
      local v = vitesses_place[i]
      if not v or v <= 0 then v = 1e-9 end
      local t = fin[i] + item.l / v
      if t < meilleur_t then
        meilleur_t = t
        meilleur = i
      end
    end
    local v = vitesses_place[meilleur]
    if not v or v <= 0 then v = 1e-9 end
    fin[meilleur] = fin[meilleur] + item.l / v
  end
  local m = 0
  for i = 1, n do if fin[i] > m then m = fin[i] end end
  return m
end

-- Choisit le nombre de processus : durée totale minimale simulée ; à moins de
-- 5 % d'écart, le plus petit n. vitesses = {[n]={v1,..,vn}}, longueurs = {l1,..}.
function coeurs.choisir (vitesses, longueurs)
  if not vitesses or not longueurs or #longueurs == 0 then
    return nil
  end
  local ns = {}
  for n, v in pairs(vitesses) do
    if type(n) == "number" and type(v) == "table" and #v == n and n >= 1 then
      ns[#ns + 1] = n
    end
  end
  table.sort(ns)
  if #ns == 0 then return nil end

  local meilleur_n, meilleur_t = nil, math.huge
  local resultats = {}
  for _, n in ipairs(ns) do
    local t = simuler(vitesses[n], longueurs)
    resultats[#resultats + 1] = { n = n, t = t }
    if t < meilleur_t then
      meilleur_t = t
      meilleur_n = n
    end
  end
  if not meilleur_n then return nil end
  -- à moins de 5 % d'écart, le plus petit n
  local seuil = meilleur_t * 1.05
  local choix = meilleur_n
  for _, r in ipairs(resultats) do
    if r.t <= seuil and r.n < choix then
      choix = r.n
    end
  end
  return choix, resultats
end

-- Estimation du nombre maximal par mémoire : MemAvailable / 700 Mo.
function coeurs.max_par_memoire (chemin)
  local s = lire(chemin or "/proc/meminfo")
  if not s then
    return nil
  end
  local kb = s:match("MemAvailable:%s*(%d+)%s*kB")
  if not kb then
    return nil
  end
  local mo = tonumber(kb) / 1024
  local n = math.floor(mo / 700)
  if n < 1 then n = 1 end
  return n
end

-- CPU permis appartenant au même cœur physique que cpu.
function coeurs.cpus_coeur (racine, cpu, permis)
  racine = racine or "/sys/devices/system/cpu"
  permis = permis or coeurs.permis()
  if not permis or #permis == 0 then return nil end
  local permis_set = {}
  for _, c in ipairs(permis) do permis_set[c] = true end
  local freres = lire(racine .. "/cpu" .. cpu .. "/topology/thread_siblings_list")
  local r = {}
  if freres then
    -- format "0-1,4,6-7"
    for morceau in (freres .. ","):gmatch("([^,]+),") do
      local a, b = morceau:match("^(%d+)%-(%d+)$")
      if a then
        for v = tonumber(a), tonumber(b) do
          if permis_set[v] then r[#r + 1] = v end
        end
      else
        local v = tonumber(morceau:match("^(%d+)$"))
        if v and permis_set[v] then r[#r + 1] = v end
      end
    end
  end
  if #r == 0 and permis_set[cpu] then
    r[1] = cpu
  end
  if #r == 0 then return nil end
  table.sort(r)
  return r
end

-- CPUs du cœur physique le plus rapide parmi les permis.
function coeurs.coeur_rapide (racine, permis)
  local topo = coeurs.topologie(racine, permis)
  if not topo or #topo == 0 then return nil end
  return coeurs.cpus_coeur(racine, topo[1], permis)
end

coeurs._simuler = simuler
coeurs._maintenant = maintenant
coeurs._charge = charge

return coeurs
