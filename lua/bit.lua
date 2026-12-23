-- Module « bit » de LuaJIT (entiers de 32 bits signés) pour Lua 5.4.

local bit = {}

-- LuaJIT arrondit un flottant au plus proche, les demis vers le pair.
local function entier (x)
  local i = math.tointeger(x)
  if i then
    return i
  end
  i = math.floor(x)
  local reste = x - i
  if reste > 0.5 or (reste == 0.5 and i % 2 ~= 0) then
    i = i + 1
  end
  return math.tointeger(i)
end

local function signe (x)
  x = x & 0xffffffff
  if x >= 0x80000000 then
    x = x - 0x100000000
  end
  return x
end

local function nu (x)
  return entier(x) & 0xffffffff
end

function bit.tobit (x)
  return signe(entier(x))
end

local function reduire (operation)
  return function (a, ...)
    local r = nu(a)
    for i = 1, select("#", ...) do
      r = operation(r, nu((select(i, ...))))
    end
    return signe(r)
  end
end

bit.band = reduire(function (a, b) return a & b end)
bit.bor = reduire(function (a, b) return a | b end)
bit.bxor = reduire(function (a, b) return a ~ b end)

function bit.bnot (a)
  return signe(~nu(a))
end

function bit.lshift (a, n)
  return signe(nu(a) << (nu(n) & 31))
end

function bit.rshift (a, n)
  return signe(nu(a) >> (nu(n) & 31))
end

function bit.arshift (a, n)
  return signe(signe(nu(a)) // (1 << (nu(n) & 31)))
end

function bit.rol (a, n)
  a, n = nu(a), nu(n) & 31
  return signe((a << n) | (a >> (32 - n)))
end

function bit.ror (a, n)
  a, n = nu(a), nu(n) & 31
  return signe((a >> n) | (a << (32 - n)))
end

function bit.bswap (a)
  a = nu(a)
  return signe(((a & 0xff) << 24) | ((a & 0xff00) << 8) | ((a >> 8) & 0xff00) | (a >> 24))
end

function bit.tohex (a, n)
  n = n or 8
  local format = n < 0 and "%08X" or "%08x"
  n = math.min(math.abs(n), 8)
  return string.sub(string.format(format, nu(a)), -n)
end

return bit
