-- scriptorium.com -i tests/scoretk.lua LISTE DOSSIER
-- Convertit par le module lié chaque ligne « NUMÉRO DE VERS CHEMIN » de LISTE
-- et écrit dans DOSSIER : NUMÉRO.sortie, NUMÉRO.message et NUMÉRO.code, à
-- comparer à ceux du programme scoretk (tests/scoretk.sh).
local scoretk = require("scoretk")

local function ecrire(nom, contenu)
  local f = assert(io.open(nom, "wb"))
  f:write(contenu)
  assert(f:close())
end

for ligne in io.lines(arg[1]) do
  local n, de, vers, chemin = ligne:match("^(%d+) (%S+) (%S+) (.+)$")
  local f = assert(io.open(chemin, "rb"))
  local octets = f:read("a")
  f:close()
  local resultat, message, code = scoretk.convertir(octets, de, vers, chemin)
  local base = arg[2] .. "/" .. n
  ecrire(base .. ".sortie", resultat or "")
  ecrire(base .. ".message", resultat and "" or "scoretk : " .. message .. "\n")
  ecrire(base .. ".code", tostring(code or 0))
end
