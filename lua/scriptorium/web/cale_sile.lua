-- Cale SILE de l'interface web : le paquet scriptorium trie les identifiants de
-- pièces par tonumber, ce qui échoue pour un chant ajouté à la main
-- (\cantus{nom.gabc}). On charge sa copie corrigée avant que le paquet ne
-- demande le module. Chargée par la ligne \lua ajoutée au livre.sil créé.

local M = {}

function M.installer ()
  if package.loaded["packages.scriptorium.sorties"] then
    return
  end
  local f = io.open("/zip/sile/packages/scriptorium/sorties.lua", "rb")
  if not f then
    return
  end
  local s = f:read("a")
  f:close()
  local ancien = "table.sort(ids, function (a, b) return tonumber(a) < tonumber(b) end)"
  local nouveau = "table.sort(ids, function (a, b) local na, nb = tonumber(a), tonumber(b); "
    .. "if na and nb then return na < nb end; return tostring(a) < tostring(b) end)"
  local debut = s:find(ancien, 1, true)
  if not debut then
    return
  end
  s = s:sub(1, debut - 1) .. nouveau .. s:sub(debut + #ancien)
  local morceau, erreur = load(s, "@packages.scriptorium.sorties")
  if not morceau then
    error(erreur)
  end
  package.loaded["packages.scriptorium.sorties"] = morceau()
end

return M
