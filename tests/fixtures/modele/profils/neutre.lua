-- Profil neutre de la fixture, sans lien avec un modèle réel.
return {
  nom = "Neutre",
  titre = "Essai",
  format = { width = 148, height = 210 },
  margins = { top = 15, bottom = 15, left = 15, right = 15 },
  font = { size = 11 },
  running = { top = 10, bottom = 10, size = 8 },
  folio = { top = 200, bottom = 5, size = 9 },
  title = { size = 16 },
  gabc = { orthography = "latin", staffsize = 12, textscale = 1 },
  livre = {
    titres = {
      section = { size = 18 },
      mois = { size = 16 },
      jour = { size = 14 },
      date = { size = 10 },
    },
  },
  index = {
    title = { size = 16 },
    section = { size = 12 },
    month = { size = 12 },
    day = { size = 10 },
    entry = { size = 10 },
    part = { size = 10 },
  },
}
