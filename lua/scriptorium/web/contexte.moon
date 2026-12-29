-- État partagé du serveur web : une seule table, lue par tous les modules via
-- require. Remplie par init.demarrer avant toute requête ; héritée par fork.
M = {}
M.racine = nil
M.port = nil
M.adresse_ecoute = nil
M.serveur = nil
M.gravures = 3
return M
