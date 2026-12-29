-- Paquet SILE minimal du modèle de document d'essai.
local base = require("packages.base")

local package = pl.class(base)
package._name = "scriptorium"

function package:registerCommands()
  self:registerCommand("modeleEssai", function (options, content)
    SILE.typesetter:typeset(content or "")
  end, "Écrit le texte du modèle d'essai.")
end

return package
