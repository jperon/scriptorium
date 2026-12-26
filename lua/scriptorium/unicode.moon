-- Coupures de mots (UAX 29) et de lignes (UAX 14) pour le répertoire latin,
-- français et chiffres. Tout caractère hors de ce répertoire est une erreur.
-- Écrit pour Lua 5.4 et LuaJIT (comparaison au vrai justenoughicu).

unicode = {}

floor = math.floor

-- Décodage UTF-8 : points de code et position (en octets) après chacun.
unicode.decoder = (texte, fonction) ->
  points, fins = {}, {}
  i, n = 1, #texte
  while i <= n
    a = texte\byte(i)
    local taille, c
    if a < 0x80
      taille, c = 1, a
    elseif a >= 0xC2 and a < 0xE0
      taille, c = 2, a - 0xC0
    elseif a >= 0xE0 and a < 0xF0
      taille, c = 3, a - 0xE0
    elseif a >= 0xF0 and a < 0xF5
      taille, c = 4, a - 0xF0
    else
      error(fonction .. " : UTF-8 invalide", 3)
    for k = i + 1, i + taille - 1
      b = texte\byte(k)
      if not b or b < 0x80 or b >= 0xC0
        error(fonction .. " : UTF-8 invalide", 3)
      c = c * 64 + (b - 0x80)
    i = i + taille
    points[#points + 1] = c
    fins[#fins + 1] = i - 1
  points, fins

unicode.encoder = (c) ->
  if c < 0x80
    return string.char(c)
  elseif c < 0x800
    return string.char(0xC0 + floor(c / 64), 0x80 + c % 64)
  elseif c < 0x10000
    return string.char(0xE0 + floor(c / 4096), 0x80 + floor(c / 64) % 64, 0x80 + c % 64)
  string.char(0xF0 + floor(c / 262144), 0x80 + floor(c / 4096) % 64,
    0x80 + floor(c / 64) % 64, 0x80 + c % 64)

-- Classes de coupure de ligne (lb) et de mot (wb).
lb, wb = {}, {}

poser = (liste, l, w) ->
  for _, c in ipairs(liste)
    lb[c], wb[c] = l, w or "Other"

plage = (a, b, l, w) ->
  for c = a, b
    lb[c], wb[c] = l, w or "Other"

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

unicode.classe = (c, fonction) ->
  l = lb[c]
  unless l
    error(("%s : caractère hors du répertoire latin pris en charge (U+%04X)")\format(fonction, c), 3)
  l, wb[c]

ensemble = (...) ->
  t = {}
  for _, v in ipairs({ ... })
    t[v] = true
  t

-- Frontières de mots : frontiere[i] vrai si coupure avant le point i (1..n+1).
unicode.mots = (points, fonction) ->
  n = #points
  c = {}
  for i = 1, n
    _, w = unicode.classe(points[i], fonction)
    c[i] = w
  ignore = ensemble("Extend", "Format", "ZWJ")
  nl = ensemble("CR", "LF", "Newline")
  lettre = ensemble("ALetter")
  milieuL = ensemble("MidLetter", "MidNumLet", "SQ")
  milieuN = ensemble("MidNum", "MidNumLet", "SQ")
  coupe = { [1]: n > 0, [n + 1]: true }
  avant = (i) -> -- indice significatif précédant i
    j = i - 1
    while j >= 1 and ignore[c[j]]
      j = j - 1
    j >= 1 and j or nil
  apres = (i) ->
    j = i + 1
    while j <= n and ignore[c[j]]
      j = j + 1
    j <= n and j or nil
  for i = 2, n
    p, s = c[i - 1], c[i]
    r = true
    if p == "CR" and s == "LF"
      r = false
    elseif nl[p] or nl[s]
      r = true
    elseif p == "WSegSpace" and s == "WSegSpace"
      r = false
    elseif ignore[s]
      r = false
    else
      j = avant(i)
      a = j and c[j] or "Other"
      jj = j and avant(j)
      aa = jj and c[jj] or "Other"
      k = apres(i)
      ss = k and c[k] or "Other"
      if lettre[a] and lettre[s]
        r = false
      elseif lettre[a] and milieuL[s] and lettre[ss]
        r = false
      elseif lettre[aa] and milieuL[a] and lettre[s]
        r = false
      elseif (a == "Numeric" or lettre[a]) and s == "Numeric"
        r = false
      elseif a == "Numeric" and lettre[s]
        r = false
      elseif aa == "Numeric" and milieuN[a] and s == "Numeric"
        r = false
      elseif a == "Numeric" and milieuN[s] and ss == "Numeric"
        r = false
      elseif (lettre[a] or a == "Numeric" or a == "ExtendNumLet") and s == "ExtendNumLet"
        r = false
      elseif a == "ExtendNumLet" and (lettre[s] or s == "Numeric")
        r = false
    coupe[i] = r
  coupe

-- Occasions de coupure de ligne : coupe[i] est nil (interdite), "soft" ou
-- "hard" pour une coupure avant le point i (1..n+1).
unicode.lignes = (points, fonction) ->
  n = #points
  -- Unités après LB9/LB10 : une base et ses marques combinantes.
  u = {}
  attaches = ensemble("BK", "CR", "LF", "NL", "SP", "ZW")
  for i = 1, n
    k = unicode.classe(points[i], fonction)
    d = u[#u]
    if (k == "CM" or k == "ZWJ") and d and not attaches[d.k]
      d.zwj = k == "ZWJ"
    else
      x = { i: i, c: points[i], zwj: k == "ZWJ" }
      if k == "CM" or k == "ZWJ"
        k = "AL"
      if k == "QUi"
        x.pi, k = true, "QU"
      elseif k == "QUf"
        x.pf, k = true, "QU"
      x.k = k
      u[#u + 1] = x

  coupe = {}
  if n == 0
    coupe[1] = "soft"
    return coupe
  coupe[1] = "soft" -- ICU rapporte le début comme une occasion de ligne
  m = #u

  k_of = (j) ->
    u[j] and u[j].k or nil
  -- dernier indice avant j qui n'est pas une espace
  sansEspaces = (j) ->
    while j >= 1 and u[j].k == "SP"
      j = j - 1
    j
  fort = ensemble("BK", "CR", "LF", "NL")
  numerique = (j) -> -- u[..j] se termine par NU (SY|IS)*
    while j >= 1 and (u[j].k == "SY" or u[j].k == "IS")
      j = j - 1
    j >= 1 and u[j].k == "NU"

  ouvrants = ensemble("BK", "CR", "LF", "NL", "OP", "QU", "GL", "SP", "ZW")
  fermants = ensemble("SP", "GL", "WJ", "CL", "QU", "CP", "EX", "IS", "SY", "BK", "CR", "LF", "NL", "ZW")
  debutMot = ensemble("BK", "CR", "LF", "NL", "SP", "ZW", "CB", "GL")

  decider = (j) -> -- entre u[j] et u[j+1]
    a, b = u[j].k, u[j + 1].k
    y = u[j + 1]
    s = sansEspaces(j)
    as_ = k_of(s)
    if fort[a] and not (a == "CR" and b == "LF")
      return "hard" -- LB4, LB5
    if a == "CR" and b == "LF"
      return nil
    if fort[b]
      return nil -- LB6
    if b == "SP" or b == "ZW"
      return nil -- LB7
    if as_ == "ZW"
      return "soft" -- LB8
    if u[j].zwj
      return nil -- LB8a
    if a == "WJ" or b == "WJ"
      return nil -- LB11
    if a == "GL"
      return nil -- LB12
    if b == "GL" and a != "SP" and a != "BA" and a != "HY"
      return nil -- LB12a
    if b == "CL" or b == "CP" or b == "EX" or b == "SY"
      return nil -- LB13
    if as_ == "OP"
      return nil -- LB14
    if s >= 1 and u[s].pi and (s == 1 or ouvrants[k_of(s - 1)])
      return nil -- LB15a
    if y.pf and (j + 2 > m or fermants[k_of(j + 2)])
      return nil -- LB15b
    if a == "SP" and b == "IS" and k_of(j + 2) == "NU"
      return "soft" -- LB15c
    if b == "IS"
      return nil -- LB15d
    if (as_ == "CL" or as_ == "CP") and b == "NS"
      return nil -- LB16
    if as_ == "B2" and b == "B2"
      return nil -- LB17
    if a == "SP"
      return "soft" -- LB18
    if a == "QU" or b == "QU"
      return nil -- LB19
    if (a == "HY" or u[j].c == 0x2010 or u[j].c == 0x2012 or u[j].c == 0x2013) and b == "AL" and (j == 1 or debutMot[k_of(j - 1)])
      return nil -- LB20a
    if b == "BA" or b == "HY" or b == "NS" or a == "BB"
      return nil -- LB21
    if b == "IN"
      return nil -- LB22
    if (a == "AL" and b == "NU") or (a == "NU" and b == "AL")
      return nil -- LB23
    if ((a == "PR" or a == "PO") and b == "AL") or (a == "AL" and (b == "PR" or b == "PO"))
      return nil -- LB24
    -- LB25
    if b == "PO" or b == "PR"
      if (a == "CL" or a == "CP") and numerique(j - 1)
        return nil
      if numerique(j)
        return nil
    if (a == "PO" or a == "PR") and b == "NU"
      return nil
    if (a == "PO" or a == "PR") and b == "OP"
      if k_of(j + 2) == "NU" or (k_of(j + 2) == "IS" and k_of(j + 3) == "NU")
        return nil
    if (a == "HY" or a == "IS") and b == "NU"
      return nil
    if b == "NU" and numerique(j)
      return nil
    if a == "AL" and b == "AL"
      return nil -- LB28
    if a == "IS" and b == "AL"
      return nil -- LB29
    if (a == "AL" or a == "NU") and b == "OP"
      return nil -- LB30
    if a == "CP" and (b == "AL" or b == "NU")
      return nil
    "soft" -- LB31

  for j = 1, m - 1
    coupe[u[j + 1].i] = decider(j)
  coupe[n + 1] = fort[u[m].k] and "hard" or "soft"
  coupe

unicode
