-- Cale Lua 5.4 pour du code écrit pour LuaJIT (SILE, sile-gabc, scriptorium et
-- leurs dépendances). Aucune source tierce n'est modifiée.

export unpack = unpack or table.unpack
export loadstring = loadstring or load
math.pow = math.pow or (x, y) -> x ^ y
math.atan2 = math.atan2 or math.atan
math.ldexp = math.ldexp or (m, e) -> m * 2.0 ^ e

unless math.frexp
  math.frexp = (x) ->
    if x == 0 or x != x or x == math.huge or x == -math.huge
      return x, 0
    e = 0
    m = math.abs x
    while m >= 1
      m = m / 2
      e += 1
    while m < 0.5
      m = m * 2
      e -= 1
    m = -m if x < 0
    m, e
return
