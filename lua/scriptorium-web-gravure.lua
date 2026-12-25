-- Processus de gravure lancé par le serveur web (voir scriptorium/web/gravure.lua) :
--   scriptorium.com web-gravure DONNEES NOM PID_SERVEUR [PARTIE]
local partie = arg[4]
if partie == "" then partie = nil end
require("scriptorium.web.gravure").superviser(arg[1], arg[2], tonumber(arg[3]), partie)
os.exit(0)
