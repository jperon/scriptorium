-- Polices du document : lues dans un seul dossier (tables « name », « OS/2 »,
-- « head » et « cmap »). Aucune police de l'hôte n'est consultée.

local lfs = require("lfs")

local fontes = {}

-- Polices livrées dans l'exécutable : /zip/sile/polices/.
local EMBARQUEES = "/zip/sile/polices"

local dossier, liste

function fontes.dossier (chemin)
  dossier, liste = chemin, nil
end

local function u16 (s, i)
  return (string.unpack(">I2", s, i))
end

local function u32 (s, i)
  return (string.unpack(">I4", s, i))
end

local function utf16 (s)
  local r, i = {}, 1
  while i + 1 <= #s do
    local c = u16(s, i)
    i = i + 2
    if c >= 0xD800 and c < 0xDC00 and i + 1 <= #s then
      c = 0x10000 + (c - 0xD800) * 1024 + (u16(s, i) - 0xDC00)
      i = i + 2
    end
    r[#r + 1] = utf8.char(c)
  end
  return table.concat(r)
end

local function noms (t)
  local r, rang = {}, {}
  local n, debut = u16(t, 3), u16(t, 5)
  for k = 0, n - 1 do
    local p = 7 + 12 * k
    local plateforme, codage, langue, id = u16(t, p), u16(t, p + 2), u16(t, p + 4), u16(t, p + 6)
    local taille, decalage = u16(t, p + 8), u16(t, p + 10)
    local brut = t:sub(debut + decalage + 1, debut + decalage + taille)
    local valeur, priorite
    if plateforme == 3 and (codage == 1 or codage == 10) then
      valeur, priorite = utf16(brut), langue == 0x409 and 3 or 2
    elseif plateforme == 1 and codage == 0 then
      valeur, priorite = brut, 1
    end
    if valeur and priorite > (rang[id] or 0) then
      r[id], rang[id] = valeur, priorite
    end
  end
  return r
end

-- Vrai si la table cmap couvre le point de code c (formats 4 et 12).
local function couvre (cmap, c)
  for k = 0, u16(cmap, 3) - 1 do
    local d = u32(cmap, 9 + 8 * k) + 1
    local format = u16(cmap, d)
    if format == 4 and c <= 0xFFFF then
      local x2 = u16(cmap, d + 6)
      for s = 0, x2 - 2, 2 do
        local fin, debut = u16(cmap, d + 14 + s), u16(cmap, d + 16 + x2 + s)
        if c >= debut and c <= fin then
          local delta, ro = u16(cmap, d + 16 + 2 * x2 + s), u16(cmap, d + 16 + 3 * x2 + s)
          if ro == 0 then
            return (c + delta) % 65536 ~= 0
          end
          return u16(cmap, d + 16 + 3 * x2 + s + ro + 2 * (c - debut)) ~= 0
        end
      end
    elseif format == 12 then
      for g = 0, u32(cmap, d + 12) - 1 do
        local p = d + 16 + 12 * g
        if c >= u32(cmap, p) and c <= u32(cmap, p + 4) then
          return true
        end
      end
    end
  end
  return false
end

local function lire (chemin)
  local f = assert(io.open(chemin, "rb"))
  local s = f:read("a")
  f:close()
  local signature = s:sub(1, 4)
  if signature ~= "OTTO" and signature ~= "\0\1\0\0" and signature ~= "true" then
    error("police non prise en charge (ni OpenType ni TrueType simple) : " .. chemin)
  end
  local tables = {}
  for k = 0, u16(s, 5) - 1 do
    local p = 13 + 16 * k
    tables[s:sub(p, p + 3)] = s:sub(u32(s, p + 8) + 1, u32(s, p + 8) + u32(s, p + 12))
  end
  local n = noms(assert(tables.name, "police sans table name : " .. chemin))
  local graisse, italique, oblique = 400, false, false
  local os2 = tables["OS/2"]
  if os2 then
    graisse = u16(os2, 5)
    local selection = u16(os2, 63)
    italique, oblique = selection & 1 ~= 0, selection & 0x200 ~= 0
  elseif tables.head then
    local style = u16(tables.head, 45)
    graisse, italique = style & 1 ~= 0 and 700 or 400, style & 2 ~= 0
  end
  local familles = {}
  if n[16] then
    familles[#familles + 1] = n[16]
  end
  if n[1] and n[1] ~= n[16] then
    familles[#familles + 1] = n[1]
  end
  return {
    fichier = chemin,
    familles = familles,
    style = n[17] or n[2] or "",
    complet = n[4],
    graisse = graisse,
    italique = italique or oblique,
    cmap = tables.cmap,
  }
end

-- Fichiers .otf/.ttf d'un dossier (sans sous-dossiers), nom -> chemin ;
-- unix.opendir lit aussi /zip. Un dossier absent ne rend rien.
local function fichiers_du_dossier (chemin)
  local r = {}
  if not chemin or chemin == "" then
    return r
  end
  local ok, repertoire = pcall(unix.opendir, chemin)
  if not ok or not repertoire then
    return r
  end
  for nom in repertoire do
    if nom ~= "." and nom ~= ".." and nom:lower():match("%.[ot]tf$") then
      local entree = chemin .. "/" .. nom
      local etat = unix.stat(entree)
      if etat and unix.S_ISREG(etat:mode()) then
        r[nom] = entree
      end
    end
  end
  return r
end

local embarquees

local function fichiers_embarques ()
  if not embarquees then
    embarquees = fichiers_du_dossier(EMBARQUEES)
  end
  return embarquees
end

-- Règle unique de résolution des polices : pour un même nom de fichier, le
-- premier dossier de « dossiers » l'emporte ; les polices de l'exécutable
-- (/zip/sile/polices) viennent en dernier recours. Rend nom de fichier -> chemin.
local function table_polices (dossiers)
  local r = {}
  for _, d in ipairs(dossiers or {}) do
    for nom, chemin in pairs(fichiers_du_dossier(d)) do
      if not r[nom] then
        r[nom] = chemin
      end
    end
  end
  for nom, chemin in pairs(fichiers_embarques()) do
    if not r[nom] then
      r[nom] = chemin
    end
  end
  return r
end

-- Polices retenues par la règle unique, triées par nom de fichier.
function fontes.choisir (dossiers)
  local r = {}
  for nom, chemin in pairs(table_polices(dossiers)) do
    r[#r + 1] = { nom = nom, chemin = chemin }
  end
  table.sort(r, function (a, b) return a.nom < b.nom end)
  return r
end

-- Chemin de la police de nom de fichier « nom » selon la même règle.
function fontes.chemin (nom, dossiers)
  return table_polices(dossiers)[nom]
end

-- Familles des polices retenues par la règle unique, triées.
function fontes.familles_choisies (dossiers)
  local vues, r = {}, {}
  for _, entree in ipairs(fontes.choisir(dossiers)) do
    local ok, police = pcall(lire, entree.chemin)
    local nom = ok and police.familles[1]
    if nom and not vues[nom] then
      vues[nom] = true
      r[#r + 1] = nom
    end
  end
  table.sort(r)
  return r
end

function fontes.liste ()
  if liste then
    return liste
  end
  if not dossier or lfs.attributes(dossier, "mode") ~= "directory" then
    error("dossier des polices introuvable : " .. tostring(dossier)
      .. " (un document fournit ses polices dans « fonts/ »)", 0)
  end
  local fichiers = {}
  local function parcourir (d)
    for nom in lfs.dir(d) do
      if nom ~= "." and nom ~= ".." then
        local chemin = d .. "/" .. nom
        if lfs.attributes(chemin, "mode") == "directory" then
          parcourir(chemin)
        elseif nom:lower():match("%.[ot]tf$") then
          fichiers[#fichiers + 1] = chemin
        end
      end
    end
  end
  parcourir(dossier)
  table.sort(fichiers)
  local r = {}
  for i, chemin in ipairs(fichiers) do
    r[i] = lire(chemin)
  end
  liste = r
  return r
end

-- Comme fontconfig : casse et espaces ignorées.
local function cle (nom)
  return (nom:lower():gsub("%s+", ""))
end

-- Meilleure police de la famille, ou nil si la famille est absente.
function fontes.trouver (famille, graisse, italique, style)
  local voulue = cle(famille)
  local meilleure, score, nom
  for _, police in ipairs(fontes.liste()) do
    for _, f in ipairs(police.familles) do
      if cle(f) == voulue then
        local s = math.abs(police.graisse - graisse)
        if police.italique ~= italique then
          s = s + 10000
        end
        if style and cle(police.style) ~= cle(style) then
          s = s + 1000
        end
        if not score or s < score then
          meilleure, score, nom = police, s, f
        end
      end
    end
  end
  return meilleure, nom
end

-- Noms des familles du dossier, triés.
function fontes.familles ()
  local vues, r = {}, {}
  for _, police in ipairs(fontes.liste()) do
    local nom = police.familles[1]
    if nom and not vues[nom] then
      vues[nom] = true
      r[#r + 1] = nom
    end
  end
  table.sort(r)
  return r
end

-- Famille à prendre si « voulue » est absente : Linux Libertine O, sinon celle
-- de la première police. Rien si « voulue » est là ou sans police lisible.
function fontes.defaut (voulue)
  local ok, liste = pcall(fontes.liste)
  if not ok or (voulue and fontes.trouver(voulue, 400, false)) then
    return nil
  end
  local _, nom = fontes.trouver("Linux Libertine O", 400, false)
  return nom or (liste[1] and liste[1].familles[1])
end

function fontes.couvre (police, points)
  if not police.cmap then
    return false
  end
  for _, c in ipairs(points) do
    if not couvre(police.cmap, c) then
      return false
    end
  end
  return true
end

return fontes
