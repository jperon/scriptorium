-- sile-gabc interroge fontconfig par « fc-list » et « fc-match » pour choisir
-- la police des signes ℣ et ℟ : répondre depuis les polices du document, sans
-- jamais lancer ceux de l'hôte.

local fontes = require("scriptorium.fontes")

local popen = io.popen

local function reponse (texte)
  local lignes, position = {}, 1
  for ligne in texte:gmatch("[^\n]+") do
    lignes[#lignes + 1] = ligne
  end
  return {
    lines = function ()
      return function ()
        local l = lignes[position]
        position = position + 1
        return l
      end
    end,
    read = function () return texte end,
    close = function () return true end,
  }
end

io.popen = function (commande, mode)
  if commande:match("^fc%-list ") then
    local points = {}
    for hexa in (commande:match(":charset=([%x ]+)") or ""):gmatch("%x+") do
      points[#points + 1] = tonumber(hexa, 16)
    end
    local r = {}
    for _, police in ipairs(fontes.liste()) do
      if fontes.couvre(police, points) then
        r[#r + 1] = police.fichier .. "\t" .. table.concat(police.familles, ",") .. "\n"
      end
    end
    return reponse(table.concat(r))
  end
  if commande:match("^fc%-match ") then
    local famille = commande:match("^fc%-match %-f '%%{file}' '(.*)' 2>")
    if not famille then
      error("fc-match : commande non reconnue : " .. commande)
    end
    famille = famille:gsub("'\\''", "'")
    local police = fontes.trouver(famille, 400, false)
    return reponse(police and police.fichier or "")
  end
  return popen(commande, mode)
end
