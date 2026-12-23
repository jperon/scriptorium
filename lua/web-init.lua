-- /.init.lua de redbean : ne fait rien hors de « scriptorium.com web » (le
-- lanceur C pose alors le global SCRIPTORIUM_WEB).
if SCRIPTORIUM_WEB then
  require("scriptorium.web").demarrer(arg)
end
