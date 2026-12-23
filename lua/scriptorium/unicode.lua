-- Coupures de mots (UAX 29) et de lignes (UAX 14) pour le répertoire latin,
-- français et chiffres. Tout caractère hors de ce répertoire est une erreur.
-- Écrit pour Lua 5.4 et LuaJIT (comparaison au vrai justenoughicu).

local unicode = {}

local floor = math.floor

-- Décodage UTF-8 : points de code et position (en octets) après chacun.
function unicode.decoder (texte, fonction)
  local points, fins = {}, {}
  local i, n = 1, #texte
  while i <= n do
    local a = texte:byte(i)
    local taille, c
    if a < 0x80 then
      taille, c = 1, a
    elseif a >= 0xC2 and a < 0xE0 then
      taille, c = 2, a - 0xC0
    elseif a >= 0xE0 and a < 0xF0 then
      taille, c = 3, a - 0xE0
    elseif a >= 0xF0 and a < 0xF5 then
      taille, c = 4, a - 0xF0
    else
      error(fonction .. " : UTF-8 invalide", 3)
    end
    for k = i + 1, i + taille - 1 do
      local b = texte:byte(k)
      if not b or b < 0x80 or b >= 0xC0 then
        error(fonction .. " : UTF-8 invalide", 3)
      end
      c = c * 64 + (b - 0x80)
    end
    i = i + taille
    points[#points + 1] = c
    fins[#fins + 1] = i - 1
  end
  return points, fins
end

function unicode.encoder (c)
  if c < 0x80 then
    return string.char(c)
  elseif c < 0x800 then
    return string.char(0xC0 + floor(c / 64), 0x80 + c % 64)
  elseif c < 0x10000 then
    return string.char(0xE0 + floor(c / 4096), 0x80 + floor(c / 64) % 64, 0x80 + c % 64)
  end
  return string.char(0xF0 + floor(c / 262144), 0x80 + floor(c / 4096) % 64,
    0x80 + floor(c / 64) % 64, 0x80 + c % 64)
end

-- Classes de coupure de ligne (lb) et de mot (wb).
local lb, wb = {}, {}

local function poser (liste, l, w)
  for _, c in ipairs(liste) do
    lb[c], wb[c] = l, w or "Other"
  end
end

local function plage (a, b, l, w)
  for c = a, b do
    lb[c], wb[c] = l, w or "Other"
  end
end

-- Lettres latines (dont accentuées, ligatures) et diacritiques combinants.
plage(0x41, 0x5A, "AL", "ALetter")
plage(0x61, 0x7A, "AL", "ALetter")
plage(0xC0, 0x24F, "AL", "ALetter")
plage(0x1E00, 0x1EFF, "AL", "ALetter")
poser({ 0xAA, 0xBA }, "AL", "ALetter")
poser({ 0xD7, 0xF7 }, "AL")
plage(0x300, 0x36F, "CM", "Extend")
lb[0x34F] = "GL"
plage(0x30, 0x39, "NU", "Numeric")

poser({ 0x20 }, "SP", "WSegSpace")
poser({ 0x0A }, "LF", "LF")
poser({ 0x0D }, "CR", "CR")
poser({ 0x09 }, "BA")
poser({ 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2008, 0x2009, 0x200A }, "BA", "WSegSpace")
poser({ 0xA0 }, "GL")
poser({ 0x2007 }, "GL")
poser({ 0x202F }, "GL", "ExtendNumLet")
poser({ 0xAD }, "BA", "Format")
poser({ 0x200B }, "ZW")
poser({ 0x200C }, "CM", "Extend")
poser({ 0x200D }, "ZWJ", "ZWJ")
poser({ 0x2060, 0xFEFF }, "WJ", "Format")

poser({ 0x21 }, "EX")
poser({ 0x3F }, "EX")
poser({ 0x2C }, "IS", "MidNum")
poser({ 0x2E }, "IS", "MidNumLet")
poser({ 0x3A }, "IS", "MidLetter")
poser({ 0x3B }, "IS", "MidNum")
poser({ 0x22 }, "QU", "DQ")
poser({ 0x27 }, "QU", "SQ")
poser({ 0xAB }, "QUi")
poser({ 0xBB }, "QUf")
poser({ 0x2018 }, "QUi", "MidNumLet")
poser({ 0x2019 }, "QUf", "MidNumLet")
poser({ 0x201C }, "QUi")
poser({ 0x201D }, "QUf")
poser({ 0x2039 }, "QUi")
poser({ 0x203A }, "QUf")
poser({ 0x28, 0x5B }, "OP")
poser({ 0x7B }, "OP")
poser({ 0x29, 0x5D }, "CP")
poser({ 0x7D }, "CL")
poser({ 0x201A, 0x201E }, "OP")
poser({ 0x2D }, "HY")
poser({ 0x2010 }, "BA")
poser({ 0x2011 }, "GL")
poser({ 0x2012, 0x2013 }, "BA")
poser({ 0x2014 }, "B2")
poser({ 0x2026 }, "IN")
poser({ 0x2024 }, "IN", "MidNumLet")
poser({ 0x2027 }, "BA", "MidLetter")
poser({ 0x2F }, "SY")
poser({ 0x7C }, "BA")
poser({ 0x24, 0x2B, 0x5C, 0xA3, 0xA5, 0xB1, 0x20AC }, "PR")
poser({ 0x25, 0xA2, 0xB0, 0x2030 }, "PO")
poser({ 0x23, 0x26, 0x2A, 0x3C, 0x3D, 0x3E, 0x40, 0x5E, 0x60, 0x7E }, "AL")
poser({ 0x5F }, "AL", "ExtendNumLet")
poser({ 0xA9, 0xAE, 0x2022, 0x2020, 0x2021, 0xA7, 0xB6 }, "AL")
poser({ 0xB7 }, "AL", "MidLetter")
poser({ 0x211F, 0x2123, 0x2720, 0x271D, 0x25CF, 0x2042, 0x2190, 0x2192 }, "AL")
poser({ 0x2212 }, "PR")

function unicode.classe (c, fonction)
  local l = lb[c]
  if not l then
    error(("%s : caractère hors du répertoire latin pris en charge (U+%04X)"):format(fonction, c), 3)
  end
  return l, wb[c]
end

local function ensemble (...)
  local t = {}
  for _, v in ipairs({ ... }) do
    t[v] = true
  end
  return t
end

-- Frontières de mots : frontiere[i] vrai si coupure avant le point i (1..n+1).
function unicode.mots (points, fonction)
  local n = #points
  local c = {}
  for i = 1, n do
    local _, w = unicode.classe(points[i], fonction)
    c[i] = w
  end
  local ignore = ensemble("Extend", "Format", "ZWJ")
  local nl = ensemble("CR", "LF", "Newline")
  local lettre = ensemble("ALetter")
  local milieuL = ensemble("MidLetter", "MidNumLet", "SQ")
  local milieuN = ensemble("MidNum", "MidNumLet", "SQ")
  local coupe = { [1] = n > 0, [n + 1] = true }
  local function avant (i) -- indice significatif précédant i
    local j = i - 1
    while j >= 1 and ignore[c[j]] do
      j = j - 1
    end
    return j >= 1 and j or nil
  end
  local function apres (i)
    local j = i + 1
    while j <= n and ignore[c[j]] do
      j = j + 1
    end
    return j <= n and j or nil
  end
  for i = 2, n do
    local p, s = c[i - 1], c[i]
    local r = true
    if p == "CR" and s == "LF" then
      r = false
    elseif nl[p] or nl[s] then
      r = true
    elseif p == "WSegSpace" and s == "WSegSpace" then
      r = false
    elseif ignore[s] then
      r = false
    else
      local j = avant(i)
      local a = j and c[j] or "Other"
      local jj = j and avant(j)
      local aa = jj and c[jj] or "Other"
      local k = apres(i)
      local ss = k and c[k] or "Other"
      if lettre[a] and lettre[s] then
        r = false
      elseif lettre[a] and milieuL[s] and lettre[ss] then
        r = false
      elseif lettre[aa] and milieuL[a] and lettre[s] then
        r = false
      elseif (a == "Numeric" or lettre[a]) and s == "Numeric" then
        r = false
      elseif a == "Numeric" and lettre[s] then
        r = false
      elseif aa == "Numeric" and milieuN[a] and s == "Numeric" then
        r = false
      elseif a == "Numeric" and milieuN[s] and ss == "Numeric" then
        r = false
      elseif (lettre[a] or a == "Numeric" or a == "ExtendNumLet") and s == "ExtendNumLet" then
        r = false
      elseif a == "ExtendNumLet" and (lettre[s] or s == "Numeric") then
        r = false
      end
    end
    coupe[i] = r
  end
  return coupe
end

-- Occasions de coupure de ligne : coupe[i] est nil (interdite), "soft" ou
-- "hard" pour une coupure avant le point i (1..n+1).
function unicode.lignes (points, fonction)
  local n = #points
  -- Unités après LB9/LB10 : une base et ses marques combinantes.
  local u = {}
  local attaches = ensemble("BK", "CR", "LF", "NL", "SP", "ZW")
  for i = 1, n do
    local k = unicode.classe(points[i], fonction)
    local d = u[#u]
    if (k == "CM" or k == "ZWJ") and d and not attaches[d.k] then
      d.zwj = k == "ZWJ"
    else
      local x = { i = i, c = points[i], zwj = k == "ZWJ" }
      if k == "CM" or k == "ZWJ" then
        k = "AL"
      end
      if k == "QUi" then
        x.pi, k = true, "QU"
      elseif k == "QUf" then
        x.pf, k = true, "QU"
      end
      x.k = k
      u[#u + 1] = x
    end
  end

  local coupe = {}
  if n == 0 then
    coupe[1] = "soft"
    return coupe
  end
  coupe[1] = "soft" -- ICU rapporte le début comme une occasion de ligne
  local m = #u

  local function k (j)
    return u[j] and u[j].k or nil
  end
  -- dernier indice avant j qui n'est pas une espace
  local function sansEspaces (j)
    while j >= 1 and u[j].k == "SP" do
      j = j - 1
    end
    return j
  end
  local fort = ensemble("BK", "CR", "LF", "NL")
  local numerique = function (j) -- u[..j] se termine par NU (SY|IS)*
    while j >= 1 and (u[j].k == "SY" or u[j].k == "IS") do
      j = j - 1
    end
    return j >= 1 and u[j].k == "NU"
  end

  local ouvrants = ensemble("BK", "CR", "LF", "NL", "OP", "QU", "GL", "SP", "ZW")
  local fermants = ensemble("SP", "GL", "WJ", "CL", "QU", "CP", "EX", "IS", "SY", "BK", "CR", "LF", "NL", "ZW")
  local debutMot = ensemble("BK", "CR", "LF", "NL", "SP", "ZW", "CB", "GL")

  local function decider (j) -- entre u[j] et u[j+1]
    local a, b = u[j].k, u[j + 1].k
    local y = u[j + 1]
    local s = sansEspaces(j)
    local as = k(s)
    if fort[a] and not (a == "CR" and b == "LF") then return "hard" end -- LB4, LB5
    if a == "CR" and b == "LF" then return nil end
    if fort[b] then return nil end -- LB6
    if b == "SP" or b == "ZW" then return nil end -- LB7
    if as == "ZW" then return "soft" end -- LB8
    if u[j].zwj then return nil end -- LB8a
    if a == "WJ" or b == "WJ" then return nil end -- LB11
    if a == "GL" then return nil end -- LB12
    if b == "GL" and a ~= "SP" and a ~= "BA" and a ~= "HY" then return nil end -- LB12a
    if b == "CL" or b == "CP" or b == "EX" or b == "SY" then return nil end -- LB13
    if as == "OP" then return nil end -- LB14
    if s >= 1 and u[s].pi and (s == 1 or ouvrants[k(s - 1)]) then return nil end -- LB15a
    if y.pf and (j + 2 > m or fermants[k(j + 2)]) then return nil end -- LB15b
    if a == "SP" and b == "IS" and k(j + 2) == "NU" then return "soft" end -- LB15c
    if b == "IS" then return nil end -- LB15d
    if (as == "CL" or as == "CP") and b == "NS" then return nil end -- LB16
    if as == "B2" and b == "B2" then return nil end -- LB17
    if a == "SP" then return "soft" end -- LB18
    if a == "QU" or b == "QU" then return nil end -- LB19
    if (a == "HY" or u[j].c == 0x2010 or u[j].c == 0x2012 or u[j].c == 0x2013) and b == "AL" and (j == 1 or debutMot[k(j - 1)]) then
      return nil -- LB20a
    end
    if b == "BA" or b == "HY" or b == "NS" or a == "BB" then return nil end -- LB21
    if b == "IN" then return nil end -- LB22
    if (a == "AL" and b == "NU") or (a == "NU" and b == "AL") then return nil end -- LB23
    if ((a == "PR" or a == "PO") and b == "AL") or (a == "AL" and (b == "PR" or b == "PO")) then
      return nil -- LB24
    end
    -- LB25
    if (b == "PO" or b == "PR") then
      if (a == "CL" or a == "CP") and numerique(j - 1) then return nil end
      if numerique(j) then return nil end
    end
    if (a == "PO" or a == "PR") and b == "NU" then return nil end
    if (a == "PO" or a == "PR") and b == "OP" then
      if k(j + 2) == "NU" or (k(j + 2) == "IS" and k(j + 3) == "NU") then return nil end
    end
    if (a == "HY" or a == "IS") and b == "NU" then return nil end
    if b == "NU" and numerique(j) then return nil end
    if a == "AL" and b == "AL" then return nil end -- LB28
    if a == "IS" and b == "AL" then return nil end -- LB29
    if (a == "AL" or a == "NU") and b == "OP" then return nil end -- LB30
    if a == "CP" and (b == "AL" or b == "NU") then return nil end
    return "soft" -- LB31
  end

  for j = 1, m - 1 do
    coupe[u[j + 1].i] = decider(j)
  end
  coupe[n + 1] = fort[u[m].k] and "hard" or "soft"
  return coupe
end

return unicode
