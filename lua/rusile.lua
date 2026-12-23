-- Remplace rusile.so (Rust) : « semver » et « setenv ».

local rusile = {}

-- Redbean n'offre pas setenv(3) : les valeurs posées ne sont visibles que de
-- Lua (os.getenv). SILE ne s'en sert que pour LANG (core/languages.lua).
local poses = {}
local getenv = os.getenv

os.getenv = function (nom)
  local valeur = poses[nom]
  if valeur ~= nil then
    return valeur
  end
  return getenv(nom)
end

function rusile.setenv (nom, valeur)
  poses[nom] = tostring(valeur)
end

local Version = {}

local function comparer (a, b)
  for _, champ in ipairs({ "major", "minor", "patch" }) do
    if a[champ] ~= b[champ] then
      return a[champ] < b[champ] and -1 or 1
    end
  end
  return 0
end

Version.__index = Version
Version.__tostring = function (v) return ("%d.%d.%d"):format(v.major, v.minor, v.patch) end
Version.__eq = function (a, b) return comparer(a, b) == 0 end
Version.__lt = function (a, b) return comparer(a, b) < 0 end
Version.__le = function (a, b) return comparer(a, b) <= 0 end

function rusile.semver (texte)
  if getmetatable(texte) == Version then
    return texte
  end
  if texte == nil then
    texte = "0.0.0"
  end
  local majeure, mineure, correctif = tostring(texte):match("^v?(%d+)%.(%d+)%.(%d+)$")
  if not majeure then
    error("rusile.semver : version non reconnue « " .. tostring(texte) .. " »", 2)
  end
  return setmetatable({
    major = math.tointeger(tonumber(majeure)),
    minor = math.tointeger(tonumber(mineure)),
    patch = math.tointeger(tonumber(correctif)),
  }, Version)
end

return rusile
