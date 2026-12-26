-- Choix automatique du nombre de processus d'amorçage et affectation aux
-- cœurs. Tout est optionnel : sans support ou en cas d'erreur, les fonctions
-- rendent nil et l'appelant retombe sur le comportement par défaut.

coeurs = {}

ok_c, coeur_c = pcall(require, "coeurs")
coeur_c = nil unless ok_c

maintenant = ->
  s, ns = unix.clock_gettime()
  if ns == nil
    return s
  s + ns / 1000000000

lire = (chemin) ->
  f = io.open(chemin, "rb")
  unless f
    return nil
  donnees = f\read("a")
  f\close()
  donnees

lire_nombre = (chemin) ->
  s = lire(chemin)
  unless s
    return nil
  n = tonumber(s\match("(%-?%d+)"))
  n

-- Liste des CPU autorisés par l'affinité du processus.
coeurs.permis = ->
  if not coeur_c or not coeur_c.permis
    return nil, "module coeurs absent"
  coeur_c.permis()

-- Fixe l'affinité de pid (0 = soi) à la liste de CPU.
coeurs.fixer = (pid, cpus) ->
  if not coeur_c or not coeur_c.fixer
    return nil, "module coeurs absent"
  coeur_c.fixer(pid, cpus)

-- Lit le premier CPU d'une liste de frères (thread_siblings_list) : "0-1,4".
premier_frere = (liste) ->
  unless liste
    return nil
  premier = liste\match("^(%d+)")
  unless premier
    return nil
  tonumber(premier)

-- Fréquence relative d'un CPU (plus grand = plus rapide), ou 0.
frequence = (racine, cpu) ->
  base = racine .. "/cpu" .. cpu
  n = lire_nombre(base .. "/acpi_cppc/highest_perf")
  if n then return n
  n = lire_nombre(base .. "/cpufreq/cpuinfo_max_freq")
  if n then return n
  n = lire_nombre(base .. "/cpufreq/scaling_max_freq")
  if n then return n
  0

-- Cœurs physiques parmi les CPU permis : un CPU par cœur, triés du plus rapide
-- au plus lent. Rend nil si la topologie n'est pas lisible.
coeurs.topologie = (racine, permis) ->
  racine = racine or "/sys/devices/system/cpu"
  permis = permis or coeurs.permis()
  if not permis or #permis == 0
    return nil
  permis_set = {}
  for _, cpu in ipairs(permis)
    permis_set[cpu] = true

  vu_topologie = false
  vus = {}
  choix = {}
  for _, cpu in ipairs(permis)
    freres = lire(racine .. "/cpu" .. cpu .. "/topology/thread_siblings_list")
    if freres then vu_topologie = true
    representant = premier_frere(freres)
    if not representant or not permis_set[representant]
      representant = cpu
    unless vus[representant]
      vus[representant] = true
      -- garder un CPU du cœur qui est permis (le représentant si permis)
      elu = representant
      unless permis_set[elu]
        elu = cpu
      choix[#choix + 1] = { cpu: elu, freq: frequence(racine, elu), id: representant }
  if not vu_topologie or #choix == 0
    return nil
  table.sort choix, (a, b) ->
    if a.freq != b.freq
      return a.freq > b.freq
    a.cpu < b.cpu
  r = {}
  for i, c in ipairs(choix)
    r[i] = c.cpu
  r

-- Charge d'essai : allocations, chaînes et tables vivantes, comme SILE.
charge = (duree_s) ->
  sac = {}
  n = 0
  fin = maintenant() + duree_s
  while maintenant() < fin
    for i = 1, 200
      t = {}
      for j = 1, 20
        t[j] = string.rep("x", 200) .. j .. "-" .. n
      sac[(n % 4000) + 1] = t
      n = n + 1
  n

-- Mesure n fils en parallèle sur les n premiers CPU. Rend {v1,...,vn} ou nil.
mesurer_n = (cpus, n, duree) ->
  if n < 1
    return nil
  pipes = {}
  pids = {}
  ok, resultat = pcall ->
    for i = 1, n
      r, w = assert(unix.pipe())
      pipes[i] = { r: r, w: w }
    tous_fds = {}
    for i = 1, n
      tous_fds[#tous_fds + 1] = pipes[i].r
      tous_fds[#tous_fds + 1] = pipes[i].w
    for i = 1, n
      pid = assert(unix.fork())
      if pid == 0
        pcall ->
          unix.sigprocmask(unix.SIG_SETMASK, unix.Sigset())
          for _, signal in ipairs({ unix.SIGINT, unix.SIGTERM, unix.SIGHUP, unix.SIGPIPE, unix.SIGCHLD })
            unix.sigaction(signal, unix.SIG_DFL)
        for _, fd in ipairs(tous_fds)
          if fd != pipes[i].w
            pcall(unix.close, fd)
        -- fixer l'affinité avant la charge
        pcall(coeurs.fixer, 0, { cpus[i] })
        v = charge(duree)
        msg = tostring(v)
        pcall(unix.write, pipes[i].w, msg)
        pcall(unix.close, pipes[i].w)
        unix.exit(0)
      pids[#pids + 1] = pid
      unix.close(pipes[i].w)
      pipes[i].w = nil
    vitesses = {}
    for i = 1, n
      morceaux = {}
      while true
        d, err = unix.read(pipes[i].r)
        if d == "" or (not d and (type(err) != "table" or err\errno() != unix.EINTR))
          break
        if d
          morceaux[#morceaux + 1] = d
      unix.close(pipes[i].r)
      pipes[i].r = nil
      vitesses[i] = tonumber(table.concat(morceaux)) or 0
    vitesses

  -- fermer les descripteurs restants
  for _, p in ipairs(pipes)
    if p.r
      pcall(unix.close, p.r)
    if p.w
      pcall(unix.close, p.w)
  -- récolter tous les fils
  for _, pid in ipairs(pids)
    while true
      fini, statut = unix.wait(pid)
      break if fini or (statut and statut\errno() != unix.EINTR)

  unless ok
    return nil
  resultat

-- Profilage : rend une table { [n] = {v1,...,vn}, ... } pour quelques valeurs
-- de n. Budget total <= 2 s.
coeurs.profiler = (cpus, n_max) ->
  if not cpus or #cpus == 0
    return nil
  n_max = math.min(n_max or #cpus, #cpus)
  if n_max < 1
    return nil
  valeurs = { 1, 2, 3, 4, 6, 8 }
  ns = {}
  vu = {}
  for _, n in ipairs(valeurs)
    if n <= n_max and not vu[n]
      ns[#ns + 1] = n
      vu[n] = true
  if not vu[n_max] and n_max > 0
    ns[#ns + 1] = n_max
    table.sort(ns)
  -- durée par sonde pour tenir sous 2 s au total
  duree = 1.8 / math.max(#ns, 1)
  if duree > 0.25 then duree = 0.25
  if duree < 0.08 then duree = 0.08

  vitesses = {}
  debut = maintenant()
  for _, n in ipairs(ns)
    if maintenant() - debut > 2.0
      break
    v = mesurer_n(cpus, n, duree)
    if v
      vitesses[n] = v
  unless vitesses[1]
    return nil
  vitesses

-- Répartition LPT (plus longue d'abord, à la place qui finit le plus tôt).
-- Rend files (liste par place) et la durée totale.
coeurs.repartir = (elements, vitesses_place) ->
  n = #vitesses_place
  fin = {}
  files = {}
  for i = 1, n
    fin[i] = 0
    files[i] = {}
  if n == 0
    return files, math.huge
  ordre = {}
  for _, e in ipairs(elements)
    ordre[#ordre + 1] = e
  table.sort ordre, (a, b) ->
    la = type(a) == "number" and a or (a.len or 1)
    lb = type(b) == "number" and b or (b.len or 1)
    la > lb
  for _, item in ipairs(ordre)
    l = type(item) == "number" and item or (item.len or 1)
    meilleur, meilleur_t = 1, math.huge
    for i = 1, n
      v = vitesses_place[i]
      if not v or v <= 0
        v = 1e-9
      t = fin[i] + l / v
      if t < meilleur_t
        meilleur_t = t
        meilleur = i
    v = vitesses_place[meilleur]
    if not v or v <= 0
      v = 1e-9
    fin[meilleur] = fin[meilleur] + l / v
    files[meilleur][#files[meilleur] + 1] = item
  m = 0
  for i = 1, n
    if fin[i] > m
      m = fin[i]
  files, m

-- Choisit le nombre de processus : durée totale minimale ; à moins de 5 %
-- d'écart, le plus petit n.
coeurs.choisir = (vitesses, longueurs) ->
  if not vitesses or not longueurs or #longueurs == 0
    return nil
  ns = {}
  for n, v in pairs(vitesses)
    if type(n) == "number" and type(v) == "table" and #v == n and n >= 1
      ns[#ns + 1] = n
  table.sort(ns)
  if #ns == 0
    return nil
  local meilleur_n, meilleur_t
  meilleur_t = math.huge
  resultats = {}
  for _, n in ipairs(ns)
    _, t = coeurs.repartir(longueurs, vitesses[n])
    resultats[#resultats + 1] = { n: n, t: t }
    if t < meilleur_t
      meilleur_t = t
      meilleur_n = n
  unless meilleur_n
    return nil
  seuil = meilleur_t * 1.05
  choix = meilleur_n
  for _, r in ipairs(resultats)
    if r.t <= seuil and r.n < choix
      choix = r.n
  choix, resultats

-- Estimation du nombre maximal par mémoire : MemAvailable / 700 Mo.
coeurs.max_par_memoire = (chemin) ->
  s = lire(chemin or "/proc/meminfo")
  unless s
    return nil
  kb = s\match("MemAvailable:%s*(%d+)%s*kB")
  unless kb
    return nil
  mo = tonumber(kb) / 1024
  n = math.floor(mo / 700)
  if n < 1
    n = 1
  n

-- CPU permis appartenant au même cœur physique que cpu.
coeurs.cpus_coeur = (racine, cpu, permis) ->
  racine = racine or "/sys/devices/system/cpu"
  permis = permis or coeurs.permis()
  if not permis or #permis == 0
    return nil
  permis_set = {}
  for _, c in ipairs(permis)
    permis_set[c] = true
  freres = lire(racine .. "/cpu" .. cpu .. "/topology/thread_siblings_list")
  r = {}
  if freres
    -- format "0-1,4,6-7"
    for morceau in (freres .. ",")\gmatch("([^,]+),")
      a, b = morceau\match("^(%d+)%-(%d+)$")
      if a
        for v = tonumber(a), tonumber(b)
          if permis_set[v]
            r[#r + 1] = v
      else
        v = tonumber(morceau\match("^(%d+)$"))
        if v and permis_set[v]
          r[#r + 1] = v
  if #r == 0 and permis_set[cpu]
    r[1] = cpu
  if #r == 0
    return nil
  table.sort(r)
  r

-- CPUs du cœur physique le plus rapide parmi les permis.
coeurs.coeur_rapide = (racine, permis) ->
  topo = coeurs.topologie(racine, permis)
  if not topo or #topo == 0
    return nil
  coeurs.cpus_coeur(racine, topo[1], permis)

coeurs.maintenant = maintenant

coeurs
