-- Guide : partition moderne en LilyPond.

return function (c)
  local h, E = c.h, c.E
  local k = function (texte)
    return h.code(E(texte))
  end
  return {
    {
      id = "saisir", titre = "Saisir une partition",
      blocs = {
        h.p("Dans la barre au-dessus du texte, le bouton « Nouvelle partition » crée un fichier de partition et l’insère dans le document."),
        h.p("Choisissez « Chant grégorien » pour un chant GABC, ou « Notation moderne » pour une partition LilyPond. Donnez un titre si vous le souhaitez, puis cliquez sur « Créer »."),
        h.p("La partition s’ouvre : tapez la musique dans la zone de gauche, puis regardez l’aperçu à droite. L’aperçu se met à jour après l’enregistrement."),
        h.p("Si l’aperçu affiche une erreur, lisez le message : il indique la ligne à corriger dans la partition."),
        h.p("Quand la partition est ouverte avec l’aperçu du document entier, l’aperçu se place sur l’endroit où cette partition est gravée."),
      },
    },
    {
      id = "bloc", titre = "Le bloc de musique",
      blocs = {
        h.p("Pour écrire une partition moderne, cliquez sur le bouton « Musique » de la barre. Il ajoute la ligne ",
          k("\\use[module=packages.lilypond]") .. " en tête du document si elle manque, puis ouvre un bloc :"),
        h.p(k("\\begin[type=lilypond]{raw}") .. " … " .. k("\\end{raw}") .. "."),
        h.p("La musique à l’intérieur est écrite en LilyPond, un langage de partition. Gardez le mot ",
          k("type=lilypond") .. " et le nom " .. k("raw") .. " : dans un bloc " .. k("\\begin{lilypond}") ..
          " ordinaire, les accolades et " .. k("\\relative") .. " ne sont pas lus correctement."),
        h.p("Le bloc se ferme par " .. k("\\end{raw}") .. ". Après modification, cliquez sur « Enregistrer et graver »."),
      },
    },
    {
      id = "notes", titre = "Notes et durées",
      blocs = {
        h.p("Les notes s’écrivent avec les lettres anglaises : " .. k("c") .. " = do, " .. k("d") .. " = ré, ",
          k("e") .. " = mi, " .. k("f") .. " = fa, " .. k("g") .. " = sol, " .. k("a") .. " = la, " .. k("b") .. " = si."),
        h.p("Un nombre placé après la note donne sa durée : " .. k("1") .. " pour une ronde, " .. k("2") ..
          " pour une blanche, " .. k("4") .. " pour une noire, " .. k("8") .. " pour une croche. Par exemple ",
          k("c4 d e f") .. " écrit quatre noires do, ré, mi, fa, et " .. k("g2 g") .. " deux blanches sol."),
        h.p("La barre verticale " .. k("|") .. " sépare les mesures. " .. k("\\relative c'") ..
          " place les notes par rapport au do central ; " .. k("\\bar \"|.\"") .. " trace la barre finale."),
        c.exemple("partition-notes"),
      },
    },
    {
      id = "alterations", titre = "Les altérations",
      blocs = {
        h.p("Pour un dièse, ajoutez " .. k("is") .. " au nom de la note : " .. k("cis") ..
          " est do dièse, " .. k("fis") .. " fa dièse, " .. k("gis") .. " sol dièse. Pour un bémol, ",
          k("bes") .. " est si bémol. Exemple : " .. k("c4 cis d dis | e f fis gis | a bes b c") .. "."),
        c.exemple("partition-alterations"),
      },
    },
    {
      id = "mesure", titre = "La mesure",
      blocs = {
        h.p("La commande " .. k("\\time 3/4") .. " indique une mesure à trois temps de noires ; ",
          k("\\time 4/4") .. " une mesure à quatre temps. Vous pouvez changer de mesure au milieu du morceau."),
        c.exemple("partition-mesure"),
      },
    },
    {
      id = "paroles", titre = "Les paroles",
      blocs = {
        h.p("Pour mettre des paroles sous une mélodie, encadrez la mélodie et les paroles par ",
          k("<<") .. " et " .. k(">>") .. ". Nommez la mélodie avec " .. k("\\new Voice = \"chant\"") ..
          " et rattachez les paroles à ce nom avec " .. k("\\new Lyrics \\lyricsto \"chant\"") .. "."),
        h.p("Dans les paroles, séparez les syllabes d’un même mot par " .. k("--") ..
          ", comme " .. k("Chan -- tons") .. " ; un espace sépare deux mots."),
        c.exemple("partition-paroles"),
      },
    },
  }
end
