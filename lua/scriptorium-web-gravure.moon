require("scriptorium.systeme").garder_detache()
-- Processus de gravure lancé par le serveur web (voir scriptorium/web/gravure.lua) :
--   scriptorium.com web-gravure DONNEES NOM PID_SERVEUR [PARTIE]
partie = arg[4]
partie = nil if partie == ""
require("scriptorium.web.gravure").superviser arg[1], arg[2], tonumber(arg[3]), partie
os.exit 0
