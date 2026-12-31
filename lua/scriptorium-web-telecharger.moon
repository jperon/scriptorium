-- Téléchargement lancé par le serveur web, qui tourne sans TLS (option -X de
-- redbean, voir cosmo/scriptorium.c) :
--   scriptorium.com -i -- /zip/.lua/scriptorium-web-telecharger.lua URL
-- Écrit l'état de la réponse sur une ligne, puis son corps ; en cas d'échec,
-- « 0 » puis la cause.
ok, etat, entetes, corps = pcall Fetch, arg[1]
if ok and etat
  io.write etat, "\n", corps or ""
else
  io.write "0\n", tostring(ok and entetes or etat)
io.stdout\flush!
os.exit 0
