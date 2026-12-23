-- Données dérivées d'un document web : <document>/donnees/, liens vers les
-- données d'origine, sauf ce que les réglages changent.
-- Rend { racine, profil, selection }.

local donnees = require("scriptorium.web.donnees")

return function (racine, dossier, reglages)
  local derive = dossier .. "/donnees"
  local function lien (chemin)
    local cible = derive .. "/" .. chemin
    unix.unlink(cible)
    local source = unix.realpath(racine .. "/" .. chemin)
    if source then
      assert(unix.symlink(source, cible))
    end
  end
  assert(unix.makedirs(derive .. "/ordo"))
  assert(unix.makedirs(derive .. "/profils"))
  for _, chemin in ipairs({ "cache", "ressources", "polices", "ordo/periodes.lua",
    "ordo/tons-psaume.lua", "ordo/ordo.lua" }) do
    lien(chemin)
  end
  lien("profils/" .. reglages.profil .. ".lua")
  return {
    racine = derive,
    profil = reglages.profil,
    selection = donnees.selection(donnees.ordo(racine), reglages),
  }
end
