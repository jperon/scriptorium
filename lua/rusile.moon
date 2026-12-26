-- Remplace rusile.so (Rust) : « semver » et « setenv ».

rusile = {}

-- Redbean n'offre pas setenv(3) : les valeurs posées ne sont visibles que de
-- Lua (os.getenv). SILE ne s'en sert que pour LANG (core/languages.lua).
poses = {}
getenv = os.getenv

os.getenv = (nom) ->
  valeur = poses[nom]
  if valeur != nil
    return valeur
  getenv nom

rusile.setenv = (nom, valeur) ->
  poses[nom] = tostring valeur

Version = {}

comparer = (a, b) ->
  for _, champ in ipairs { "major", "minor", "patch" }
    if a[champ] != b[champ]
      return a[champ] < b[champ] and -1 or 1
  0

Version.__index = Version
Version.__tostring = (v) -> ("%d.%d.%d")\format v.major, v.minor, v.patch
Version.__eq = (a, b) -> comparer(a, b) == 0
Version.__lt = (a, b) -> comparer(a, b) < 0
Version.__le = (a, b) -> comparer(a, b) <= 0

rusile.semver = (texte) ->
  if getmetatable(texte) == Version
    return texte
  if texte == nil
    texte = "0.0.0"
  majeure, mineure, correctif = tostring(texte)\match "^v?(%d+)%.(%d+)%.(%d+)$"
  unless majeure
    error "rusile.semver : version non reconnue « " .. tostring(texte) .. " »", 2
  setmetatable {
    major: math.tointeger tonumber majeure
    minor: math.tointeger tonumber mineure
    patch: math.tointeger tonumber correctif
  }, Version

rusile
