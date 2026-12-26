-- scriptorium.com -i tests/scoretk.lua LISTE DOSSIER
-- Convertit par le module lié chaque ligne « NUMÉRO DE VERS CHEMIN » de LISTE
-- et écrit dans DOSSIER : NUMÉRO.sortie, NUMÉRO.message et NUMÉRO.code, à
-- comparer à ceux du programme scoretk (tests/scoretk.sh).
scoretk = require "scoretk"

ecrire = (nom, contenu) ->
  f = assert io.open nom, "wb"
  f\write contenu
  assert f\close!

for ligne in io.lines arg[1]
  n, de, vers, chemin = ligne\match "^(%d+) (%S+) (%S+) (.+)$"
  f = assert io.open chemin, "rb"
  octets = f\read "a"
  f\close!
  resultat, message, code = scoretk.convertir octets, de, vers, chemin
  base = arg[2] .. "/" .. n
  ecrire base .. ".sortie", resultat or ""
  ecrire base .. ".message", resultat and "" or "scoretk : " .. message .. "\n"
  ecrire base .. ".code", tostring(code or 0)
return
