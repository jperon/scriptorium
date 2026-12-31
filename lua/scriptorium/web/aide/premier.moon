-- Guide : votre premier document.

(c) ->
  h, E = c.h, c.E
  return {
    {
      id: "ouvrir", titre: "Ouvrir Scriptorium",
      blocs: {
        h.p("Scriptorium est un programme qui transforme votre texte en un fichier PDF prêt à imprimer."),
        h.ol({
          c.etape("Dans un terminal, tapez " .. h.code(E("sh scriptorium.com")) .. " et validez.",
            "la page « Documents » s’ouvre dans votre navigateur. Le navigateur peut mettre quelques secondes à l’afficher."),
          c.etape("Vous pouvez aussi double-cliquer sur le fichier " .. h.code(E("scriptorium.com")) ..
            ", mais cela ne fonctionne pas sur tous les Linux."),
          c.etape("Regardez en haut de la page.",
            "le lien « Documents », le lien « Aide » et, sur l’ordinateur où tourne Scriptorium, le bouton « Quitter » (à gauche, près de « Documents » ; sur la page d’un document, il est à droite)."),
        }),
        h.p({ class: "note" }, "Les boutons portent une icône : le nom de chacun s’affiche au survol."),
        h.p({ class: "note" }, "Si un message ressemblant à « Exec format error » apparaît après un double-clic, ouvrez la page " ..
          h.a({ href: c.lien_page("problemes") }, "Quand quelque chose ne va pas") .. "."),
        c.figure("accueil.webp", "La page d’accueil de Scriptorium, avec la liste des documents et le formulaire « Nouveau document »."),
      },
    },
    {
      id: "creer", titre: "Créer le document",
      blocs: {
        h.ol({
          c.etape("Dans « Nouveau document », écrivez un titre dans le champ « Titre », par exemple « Vêpres de Noël ».",
            "il servira à nommer le document ; les accents et les espaces sont acceptés."),
          c.etape("Sous « Modèle », cliquez sur une carte, par exemple « Feuille de chants ».",
            "la carte choisie est entourée d’un cadre."),
          c.etape("Cliquez sur le bouton « Créer ».",
            "la page du document s’ouvre. À gauche se trouve le texte à modifier ; à droite, l’aperçu avec le message « Cliquez sur 🖨 (« Enregistrer et graver ») : votre document apparaîtra ici. »."),
        }),
        h.p("Le titre que vous avez donné remplace le titre du modèle dans le texte. Vous pouvez aussi changer de modèle en créant un autre document : le modèle « Page blanche » ne contient qu’un titre et un paragraphe, « Feuille de chants » ajoute un chant et un refrain, « Partition » une mélodie moderne et « Feuille de messe » des parties de la messe."),
        h.p({ class: "note", "Pour un modèle de document, une page de création s’ouvre d’abord ; elle est expliquée dans " .. h.a({ href: c.lien_page("modele-document") }, "Composer un document à modèle") .. "." }),
      },
    },
    {
      id: "modifier", titre: "Modifier le texte",
      blocs: {
        h.ol({
          c.etape("Cliquez dans la grande zone de texte à gauche, puis remplacez les mots du modèle par les vôtres.",
            "le curseur clignote dans le texte. Les numéros de ligne sont à gauche ; au-dessus, la barre « Titre », « G », « I », « Rouge », « Grégorien (gabc) », « Musique (ly) », « Image », « Saut » insère des commandes à votre place."),
          c.etape("Pour corriger une faute, sélectionnez le mot et tapez le bon."),
          c.etape("Pour enregistrer sans graver tout de suite, cliquez sur « Enregistrer » (ou appuyez sur Ctrl+S).",
            "le message « Enregistré. » s’affiche quelques instants sous le texte."),
        }),
        h.p("La page « " .. h.a({ href: c.lien_page("ecrire") }, "Écrire et mettre en forme") ..
          " » explique les commandes du texte, les images et les tailles."),
      },
    },
    {
      id: "graver", titre: "Graver et lire l’aperçu",
      blocs: {
        h.ol({
          c.etape("Cliquez sur le bouton « Enregistrer et graver » (ou appuyez sur Ctrl+Entrée).",
            "le message « Gravure lancée. » apparaît, puis l’état passe à « Gravure en cours… » et enfin à « Gravure terminée. »."),
          c.etape("Regardez l’aperçu à droite.",
            "la première page de votre document apparaît. Le bouton « Largeur » adapte la page à la largeur, « Page entière » montre la page en entier, et « + » et « − » changent le zoom. Le champ « Page » permet d’aller à une page précise."),
          c.etape("Faites défiler l’aperçu avec la molette ou la barre de défilement.",
            "vous voyez toutes les pages, dans l’ordre, avec les notes et les textes."),
          c.etape("Pour interrompre une gravure trop longue, cliquez sur « Arrêter ».",
            "l’état devient « Gravure arrêtée à votre demande. » ; vous pouvez cliquer de nouveau sur « Enregistrer et graver »."),
        }),
        h.p({ class: "note", "La case à cocher « Graver automatiquement » (dans la barre du haut, à côté de « Enregistrer et graver ») enregistre et grave tout seul 1,5 seconde après la dernière frappe. Elle est décochée par défaut et son choix est mémorisé pour chaque document." }),
        h.p("Vous pouvez aussi passer du code à l’aperçu et inversement. Faites un double-clic dans l’aperçu pour aller à l’endroit correspondant dans le texte ; faites Ctrl+clic dans le texte (Cmd+clic sur Mac), ou cliquez sur le bouton « ↔ PDF » au-dessus du texte, pour montrer cet endroit dans l’aperçu. Quand vous travaillez sur une partie, son aperçu se prépare tout seul s’il manque encore, pendant que le livre entier reste affiché à l’endroit de cette partie. Quand il est prêt, l’aperçu passe à cette partie ; le choix au-dessus de l’aperçu permet de revenir au livre entier."),
        c.figure("document-libre.webp", "Après la gravure : le texte à gauche, le PDF dans l’aperçu à droite, et l’état « Gravure terminée. » sous l’aperçu."),
      },
    },
    {
      id: "imprimer", titre: "Télécharger et imprimer",
      blocs: {
        h.ol({
          c.etape("Sous l’aperçu, cliquez sur le lien « Télécharger ».",
            "votre navigateur enregistre le fichier PDF, par exemple " .. h.code(E("vepres-de-noel.pdf")) .. " dans le dossier des téléchargements."),
          c.etape("Ouvrez le fichier PDF téléchargé avec votre lecteur habituel.",
            "le document s’affiche en entier, prêt à être imprimé."),
          c.etape("Dans votre lecteur, choisissez « Imprimer », puis validez.",
            "l’imprimante imprime les pages telles qu’elles apparaissent dans l’aperçu."),
          c.etape("Pour retrouver le PDF plus tard, revenez à l’accueil et cliquez sur le bouton « PDF » à côté du document.",
            "le même PDF s’ouvre dans le navigateur."),
        }),
        h.p("Sur la page d’un document, « Voir le PDF » ouvre le fichier dans le navigateur, et « Télécharger » l’enregistre sur votre ordinateur."),
      },
    },
    {
      id: "fermer", titre: "Fermer Scriptorium",
      blocs: {
        h.ol({
          c.etape("Cliquez sur le bouton « Quitter » en haut de la page (à droite sur la page d’un document, à gauche près de « Documents » sur les autres pages).",
            "si aucune gravure n’est en cours, la page « Scriptorium est arrêté » s’affiche avec le texte « Vous pouvez fermer cet onglet. »."),
          c.etape("Fermez l’onglet du navigateur et, si vous l’avez lancé dans un terminal, fermez aussi le terminal.",
            "Scriptorium ne tourne plus ; vos documents restent enregistrés."),
        }),
        h.p({ class: "note", "Si des gravures sont en cours, une page « Une gravure est en cours » liste les documents concernés et demande de confirmer avec le bouton « Arrêter la gravure et quitter »." }),
      },
    },
  }
