-- Remplace justenoughfontconfig.so : « _face » sur les seules polices du
-- document. Formes relevées dans justenough/justenoughfontconfig.c.

local fontes = require("scriptorium.fontes")

local fontconfig = {}

local ordinaires = { [""] = true, regular = true, roman = true, normal = true, book = true }

function fontconfig._face (options)
  local taille = tonumber(options.size) or 12
  if options.filename and options.filename ~= "" then
    return { filename = options.filename, index = 0, pointsize = taille }
  end
  local famille = options.family or "Gentium"
  local graisse = math.tointeger(tonumber(options.weight)) or 400
  local style, italique = options.style or "", false
  local s = style:lower()
  if s:find("italic", 1, true) or s:find("oblique", 1, true) then
    italique, style = true, nil
  elseif ordinaires[s] then
    style = nil
  end
  local police, nom = fontes.trouver(famille, graisse, italique, style)
  if not police then
    local familles = fontes.familles()
    local message = "police introuvable : famille « " .. famille
      .. " » absente du dossier des polices du document."
    if #familles > 0 then
      message = message .. "\nPolices disponibles : " .. table.concat(familles, ", ") .. "."
    end
    -- L'endroit du document, comme dans les erreurs de SILE.
    local ok, lieu = pcall(function () return SILE.traceStack:locationHead() end)
    if ok and lieu then
      message = message .. "\n\n  at " .. lieu
    end
    error(message, 0)
  end
  return {
    filename = police.fichier,
    family = nom,
    fullname = police.complet,
    index = 0,
    pointsize = taille,
  }
end

return fontconfig
