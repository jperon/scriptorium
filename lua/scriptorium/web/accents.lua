-- Correspondance des lettres latines accentuées et ligatures vers l'ASCII,
-- partagée (recherche de documents, noms de fichiers répartis).
local paires = {
  ["àáâãäåāăÀÁÂÃÄÅĀĂ"] = "a", ["çćčÇĆČ"] = "c", ["èéêëēĕėęÈÉÊËĒĔĖĘ"] = "e",
  ["ìíîïīĭįÌÍÎÏĪĬĮ"] = "i", ["ñńňÑŃŇ"] = "n", ["òóôõöøōŏőÒÓÔÕÖØŌŎŐ"] = "o",
  ["ùúûüūŭůűÙÚÛÜŪŬŮŰ"] = "u", ["ýÿÝŸ"] = "y", ["æǽÆǼ"] = "ae", ["œŒ"] = "oe", ["ß"] = "ss",
}

local par_caractere = {}
if utf8 and utf8.charpattern then
  for lettres, base in pairs(paires) do
    for lettre in lettres:gmatch(utf8.charpattern) do
      par_caractere[lettre] = base
    end
  end
end

return { paires = paires, par_caractere = par_caractere }
