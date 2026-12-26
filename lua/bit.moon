-- Module « bit » de LuaJIT (entiers de 32 bits signés) pour Lua 5.4.

bit = {}

-- LuaJIT arrondit un flottant au plus proche, les demis vers le pair.
entier = (x) ->
  i = math.tointeger x
  if i
    return i
  i = math.floor x
  reste = x - i
  if reste > 0.5 or (reste == 0.5 and i % 2 != 0)
    i = i + 1
  math.tointeger i

signe = (x) ->
  x = x & 0xffffffff
  if x >= 0x80000000
    x = x - 0x100000000
  x

nu = (x) ->
  entier(x) & 0xffffffff

bit.tobit = (x) ->
  signe entier x

reduire = (operation) ->
  (a, ...) ->
    r = nu a
    for i = 1, select "#", ...
      r = operation r, nu (select i, ...)
    signe r

bit.band = reduire (a, b) -> a & b
bit.bor = reduire (a, b) -> a | b
bit.bxor = reduire (a, b) -> (a | b) - (a & b)

bit.bnot = (a) ->
  signe(~nu(a))

bit.lshift = (a, n) ->
  signe(nu(a) << (nu(n) & 31))

bit.rshift = (a, n) ->
  signe(nu(a) >> (nu(n) & 31))

bit.arshift = (a, n) ->
  signe(signe(nu(a)) // (1 << (nu(n) & 31)))

bit.rol = (a, n) ->
  a, n = nu(a), nu(n) & 31
  signe((a << n) | (a >> (32 - n)))

bit.ror = (a, n) ->
  a, n = nu(a), nu(n) & 31
  signe((a >> n) | (a << (32 - n)))

bit.bswap = (a) ->
  a = nu a
  signe(((a & 0xff) << 24) | ((a & 0xff00) << 8) | ((a >> 8) & 0xff00) | (a >> 24))

bit.tohex = (a, n) ->
  n = n or 8
  format = n < 0 and "%08X" or "%08x"
  n = math.min math.abs(n), 8
  string.sub string.format(format, nu(a)), -n

bit
