-- Cale Lua 5.4 pour du code écrit pour LuaJIT (SILE, sile-gabc, scriptorium et
-- leurs dépendances). Aucune source tierce n'est modifiée.

unpack = unpack or table.unpack
loadstring = loadstring or load
math.pow = math.pow or function (x, y) return x ^ y end
math.atan2 = math.atan2 or math.atan
math.ldexp = math.ldexp or function (m, e) return m * 2.0 ^ e end

if not math.frexp then
  function math.frexp (x)
    if x == 0 or x ~= x or x == math.huge or x == -math.huge then
      return x, 0
    end
    local e = 0
    local m = math.abs(x)
    while m >= 1 do
      m = m / 2
      e = e + 1
    end
    while m < 0.5 do
      m = m * 2
      e = e - 1
    end
    if x < 0 then
      m = -m
    end
    return m, e
  end
end
