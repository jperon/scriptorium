-- Guide : lexique des mots employés dans Scriptorium.

return function (c)
  local h, E = c.h, c.E
  local function terme (mot, definition)
    return { h.dt(h.strong(E(mot))), h.dd(definition) }
  end
  local function liste (termes)
    local elements = {}
    for _, t in ipairs(termes) do
      elements[#elements + 1] = t[1]
      elements[#elements + 1] = t[2]
    end
    return h.dl({ class = "aide-lexique" }, elements)
  end
  return {
    {
      id = "ecran", titre = "Les mots de l’écran",
      blocs = {
        liste {
          terme("Document libre", "Document dont vous écrivez vous-même le texte (feuille de chants, partition, feuille de messe, page blanche)."),
          terme("Modele", "Livre de chants grégoriens de la messe, créé par Scriptorium à partir des données du modele (jours, périodes ou parties), puis modifiable comme un document libre."),
          terme("Modèle", "Texte de départ proposé à la création d’un document (Feuille de chants, Partition…). Le titre que vous donnez remplace celui du modèle."),
          terme("Gravure", "Action de transformer votre texte en PDF. Le bouton « Enregistrer et graver » enregistre puis lance la gravure ; une gravure peut prendre du temps pour un modele."),
          terme("Aperçu", "Affichage du PDF à droite de la page, avant ou après la gravure. Il ne modifie pas le fichier ; il montre le résultat."),
          terme("Aperçu en retard", "L’aperçu affiché ne correspond plus au texte enregistré depuis sa dernière gravure : il faut cliquer sur « Enregistrer et graver » pour le mettre à jour. Dans le plan, la marque ◐ le signale ; ● signale un « Aperçu à jour » et ○ un aperçu « Jamais gravé »."),
          terme("Plan", "Panneau à gauche de l’éditeur qui montre le livre rangé en sections, périodes et jours. Le bouton « Plan », en haut de la page, l’affiche ou le cache ; la petite flèche à gauche d’un titre déplie ses sous-titres ou ses chants, et un clic sur un titre ouvre cette section, cette période ou ce jour."),
          terme("Police", "Forme des lettres (par exemple Linux Libertine O ou EB Garamond). Une police peut être jointe à un document libre ou à un modele créé avec un fichier .otf ou .ttf."),
          terme("Corps", "Taille des caractères du texte, donnée en points (par exemple 11 points). À la création d’un modele, la taille des titres suit celle du corps."),
          terme("Marge", "Espace laissé vide autour du texte sur la page : marge du haut, du bas, de gauche et de droite, en millimètres."),
          terme("Grandeur", "Profil de départ d’un modele (par exemple lutrin ou manuel) : il fixe le format, les marges et les tailles de texte et de notes. La grandeur et la mise en page se choisissent à la création et ne changent plus ensuite."),
          terme("Fichier joint", "Fichier envoyé avec un document libre ou un modele créé (image, police, chant GABC, partition) pour être utilisé par le texte."),
          terme("PDF", "Fichier du document prêt à lire et à imprimer, produit par la gravure."),
        },
      },
    },
    {
      id = "papier", titre = "Les mots du papier et du chant",
      blocs = {
        liste {
          terme("GABC", "Écriture du chant grégorien : le texte des syllabes et les notes en lettres entre parenthèses, par exemple (c4) Al(g)le(gh)."),
          terme("Neume", "Groupe de notes chantées sur une même syllabe : punctum, podatus, clivis, torculus, porrectus, scandicus, quilisma, liquescente…"),
          terme("Portée", "Les quatre lignes sur lesquelles les notes grégoriennes sont placées."),
          terme("Clé", "Signe au début de la portée qui fixe la hauteur des notes ; dans ce guide, (c4) est une clé de do sur la quatrième ligne."),
          terme("Barre", "Trait vertical qui sépare les phrases du chant : , ; : et :: (double barre de fin)."),
          terme("Épisème", "Petit trait horizontal tracé au-dessus ou au-dessous d’une note grégorienne pour l’allonger ; il s’écrit avec _ en GABC."),
          terme("Point d’augmentation", "Point placé après une note grégorienne pour l’allonger ; il s’écrit avec . en GABC."),
          terme("LilyPond", "Langage de partition moderne utilisé dans le bloc créé par le bouton « Musique » ; il écrit notes, durées, altérations, mesures et paroles."),
          terme("Lettres de note", "En GABC, les lettres a à m donnent la hauteur des notes ; a est la plus basse et m la plus haute."),
          terme("Syllabe", "Partie d’un mot imprimée sous une note ou un neume. En GABC, elle s’écrit juste avant ses notes entre parenthèses."),
        },
      },
    },
  }
end
