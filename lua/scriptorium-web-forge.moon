-- Requête HTTP lancée par le serveur web, qui tourne sans TLS : la requête
-- (JSON : adresse, méthode, en-têtes, corps) arrive par la variable
-- d'environnement SCRIPTORIUM_FORGE_REQUETE. Aucune redirection n'est suivie.
requete_json = os.getenv("SCRIPTORIUM_FORGE_REQUETE")
ok, requete = pcall(DecodeJson, requete_json or "")
if not ok or type(requete) != "table"
  io.write "0\n", tostring(ok and requete or "requête invalide")
  io.stdout\flush()
  os.exit(0)
ok2, etat, entetes, corps = pcall(Fetch, requete.adresse, {
  method: requete.methode or "GET"
  body: requete.corps
  headers: requete.entetes or {}
  followredirect: false
})
if ok2 and type(etat) == "number" and etat != nil
  io.write etat, "\n", corps or ""
else
  io.write "0\n", tostring(ok2 and entetes or etat)
io.stdout\flush()
os.exit(0)