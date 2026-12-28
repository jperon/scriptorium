-- Guide : écrire et mettre en forme un document libre.

(c) ->
  h, E = c.h, c.E
  k = (texte) ->
    h.code(E(texte))
  return {
    {
      id: "paragraphes", titre: "Les paragraphes",
      blocs: {
        h.p("Un paragraphe se termine par une ligne vide. Pour commencer un nouveau paragraphe, appuyez deux fois sur Entrée et continuez à écrire."),
        c.exemple("ecrire-paragraphes"),
        h.p("Dans l’exemple, la ligne vide entre les deux phrases sépare deux paragraphes : sans elle, elles se suivraient sur la même ligne."),
      },
    },
    {
      id: "titre", titre: "Un titre centré",
      blocs: {
        h.p("Le bouton « Titre » de la barre au-dessus du texte insère la commande d’un titre centré, plus grand et en gras : " ..
          k("\\center{\\font[size=16pt,weight=700]{Mon titre}}") .. "."),
        h.p("Remplacez « Mon titre » par vos mots. " .. k("\\center{...}") ..
          " centre son contenu, et " .. k("\\font[size=16pt,weight=700]{...}") ..
          " choisit la taille (16 points) et la graisse (700, gras)."),
        c.exemple("ecrire-titre"),
      },
    },
    {
      id: "gras", titre: "Le gras",
      blocs: {
        h.p("Sélectionnez le passage à mettre en gras, puis cliquez sur le bouton « G » de la barre : " ..
          k("\\strong{un passage en gras}") .. ". Sans sélection, le bouton insère " .. k("\\strong{}") ..
          " et place le curseur entre les accolades."),
        c.exemple("ecrire-gras"),
      },
    },
    {
      id: "italique", titre: "L’italique",
      blocs: {
        h.p("Sélectionnez le passage à mettre en italique, puis cliquez sur le bouton « I » de la barre : " ..
          k("\\em{un passage en italique}") .. "."),
        c.exemple("ecrire-italique"),
      },
    },
    {
      id: "rouge", titre: "Le rouge",
      blocs: {
        h.p("Le bouton « Rouge » de la barre met le passage sélectionné en rouge. Il ajoute aussi en tête du document la ligne ",
          k("\\use[module=packages.color]"), " si elle n’y est pas déjà."),
        h.p("La commande est " .. k("\\color[color=red]{...}") .. " ; la couleur s’écrit " .. k("red") .. " pour le rouge."),
        c.exemple("ecrire-rouge"),
      },
    },
    {
      id: "saut", titre: "Le saut de page",
      blocs: {
        h.p("Placez le curseur à l’endroit où la page doit se terminer, puis cliquez sur le bouton « Saut » de la barre.",
          " La commande " .. k("\\supereject") .. " est insérée et tout ce qui suit passe sur la page suivante."),
        c.exemple("ecrire-saut"),
      },
    },
    {
      id: "image", titre: "Une image jointe",
      blocs: {
        h.p("Une image doit d’abord être jointe au document, puis insérée dans le texte."),
        h.ol({
          c.etape("Sous le texte, cliquez sur « Fichiers joints (0), versions précédentes, aide » pour ouvrir le bloc.",
            "le bloc se déplie et montre « Fichiers joints », le champ « Ajouter un fichier » et le bouton « Envoyer »."),
          c.etape("Dans « Ajouter un fichier », choisissez une image sur votre ordinateur (par exemple un fichier PNG ou JPG), puis cliquez sur « Envoyer ».",
            "la page se recharge et le nom du fichier apparaît dans la liste, avec un bouton « Supprimer »."),
          c.etape("Placez le curseur dans le texte à l’endroit voulu, puis cliquez sur le bouton « Image » de la barre.",
            "un menu s’ouvre avec le nom de l’image ; cliquez sur ce nom."),
          c.etape("Cliquez sur « Enregistrer et graver ».",
            "l’image apparaît dans l’aperçu et dans le PDF."),
        }),
        h.p("Le bouton « Image » ajoute en tête du document la ligne " ..
          k("\\use[module=packages.image]") .. " si elle manque, puis écrit " ..
          k("\\img[src=mon-image.png,width=80%fw]") .. ". Remplacez " .. k("80%fw") ..
          " pour changer la largeur : c’est un pourcentage de la largeur du texte (50%fw, 100%fw…). Pour une image SVG, le bouton ajoute en tête du document " ..
          k("\\use[module=packages.svg]") .. " et écrit " .. k("\\svg[src=mon-image.svg,width=80%fw]") .. "."),
        h.p({ class: "note", "Les fichiers joints peuvent être rangés dans des sous-dossiers : indiquez un chemin de destination (par exemple " .. k("illustrations/photo.jpg") .. ") ou laissez vide pour garder le nom du fichier. Chaque segment du chemin ne peut contenir que des lettres, des chiffres, un point, un tiret ou un souligné, sans point initial ni « .. ». Les extensions connues sont acceptées (png, jpg, jpeg, gif, webp, pdf, svg, eps, gabc, ly, otf, ttf…). La taille est limitée à 16 Mo par fichier." }),
        c.exemple("ecrire-image"),
      },
    },
    {
      id: "signes", titre: "Les signes \\, { }, %",
      blocs: {
        h.p("Quatre signes ont un rôle spécial dans le texte :"),
        h.ul({
          h.li { k("\\") .. " commence une commande (par exemple " .. k("\\strong") .. ")." },
          h.li { k("{ }") .. " entourent le contenu d’une commande." },
          h.li { k("%") .. " commence un commentaire : tout ce qui suit jusqu’à la fin de la ligne est ignoré et n’apparaît pas dans le PDF." },
        }),
        h.p("Pour écrire ces signes eux-mêmes dans le PDF, placez une barre oblique inverse devant chacun : ",
          k("\\\\") .. " donne " .. h.code(E("\\")) .. ", " .. k("\\{") .. " donne {, ",
          k("\\}") .. " donne }, et " .. k("\\%") .. " donne %."),
        c.exemple("ecrire-signes"),
      },
    },
    {
      id: "taille", titre: "Taille de page et des caractères",
      blocs: {
        h.p("Deux lignes en tête du document règlent la page et le texte :"),
        h.ul({
          h.li { k("\\begin[papersize=a5,class=plain]{document}") .. " : remplacez " .. k("a5") ..
            " par un autre format de papier, par exemple " .. k("a4") .. " (210 × 297 mm) ou " .. k("b5") ..
            ". Les modèles utilisent " .. k("a5") .. " (148 × 210 mm)." },
          h.li { k("\\font[family=Linux Libertine O,size=11pt,language=fr]") .. " : remplacez " .. k("11pt") ..
            " par la taille voulue, par exemple " .. k("14pt") .. ". La partie " .. k("language=fr") ..
            " indique le français pour la coupure des mots." },
        }),
        h.p("Les titres ont leur propre taille (" .. k("size=16pt") .. " dans " ..
          k("\\font[size=16pt,weight=700]{...}") ..
          ") : si vous agrandissez le texte, agrandissez aussi les titres si vous le souhaitez."),
        h.p("Ci-dessous, la même phrase à 11 points, puis la même phrase à 14 points : seule la taille change."),
        c.exemple("ecrire-taille-11"),
        c.exemple("ecrire-taille-14"),
      },
    },
    {
      id: "raccourcis", titre: "Raccourcis clavier",
      blocs: {
        h.p("Dans la zone de texte, les raccourcis suivants fonctionnent :"),
        h.ul({
          h.li { "Ctrl+S : enregistrer sans graver." },
          h.li { "Ctrl+Entrée : enregistrer et graver." },
          h.li { "Ctrl+Espace : ouvrir la liste des commandes, des environnements, des polices et des fichiers joints à l’endroit du curseur. Taper ",
            k("\\") .. " ouvre aussi la liste des commandes." },
          h.li { "Ctrl+Z : annuler la dernière modification ; Ctrl+Y : la rétablir." },
          h.li { "Tab : indenter la ligne ; Échap puis Tab : quitter la zone de texte et passer au contrôle suivant." },
          h.li { "Ctrl+F : ouvrir la recherche dans le texte." },
        }),
        h.p("La barre de boutons au-dessus du texte s’utilise aussi au clavier : les flèches gauche et droite parcourent les boutons, et Échap ferme le menu des images."),
      },
    },
  }
