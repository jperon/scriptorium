-- Processus de gravure lancé par le serveur web (voir scriptorium/web/gravure.lua) :
--   scriptorium.com web-gravure DONNEES NOM PID_SERVEUR
require("scriptorium.web.gravure").superviser(arg[1], arg[2], tonumber(arg[3]))
os.exit(0)
