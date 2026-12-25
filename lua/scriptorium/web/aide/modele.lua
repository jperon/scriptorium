-- Guide : composer un modele.

return function (c)
  local h, E = c.h, c.E
  local k = function (texte)
    return h.code(E(texte))
  end
  return {
    {
      id = "creer", titre = "Créer un modele",
      blocs = {
        h.p("Si le modèle Modele n’est pas proposé à l’accueil, voyez " ..
          h.a({ href = "#donnees" }, "la section « Si le modèle Modele n’est pas proposé »") ..
          " à la fin de cette page."),
        h.ol {
          c.etape("Sur l’accueil, écrivez un titre dans « Titre », choisissez un des modèles de modele, puis cliquez sur « Créer ».",
            "la page « Document » suivie de votre titre s’ouvre avec le formulaire « Que mettre dans le livre ? » et l’aperçu vide à droite."),
          c.etape("Choisissez une des trois façons de composer le livre (parties, périodes ou jours) ; les trois modèles de modele ne font que présélectionner l’une d’elles.",
            "le bloc correspondant s’affiche : « Parties du modele », « Périodes de l’année » ou « Jours »."),
          c.etape("Vérifiez la ligne « À graver : … » au-dessus du formulaire.",
            "elle résume ce qui sera composé, par exemple « À graver : aucun jour choisi. » ou « À graver : livre entier : peut durer plusieurs heures la première fois »."),
          c.etape("Cliquez sur « Enregistrer et graver ».",
            "la gravure démarre et l’aperçu du PDF se remplit à la fin."),
        },
        c.figure("modele.webp", "La page d’un modele : choix entre parties, périodes et jours, puis grandeur et mise en page."),
      },
    },
    {
      id = "choisir", titre = "Les trois façons de choisir",
      blocs = {
        h.p("Dans « Que mettre dans le livre ? », cochez l’une des trois cases. Vous pouvez changer de choix plus tard : cliquez ensuite sur « Enregistrer » ou « Enregistrer et graver »."),
      },
      sous = {
        {
          id = "parties", titre = "Des parties entières du modele",
          blocs = {
            h.ol {
              c.etape("Cochez « Des parties entières du modele ».",
                "la liste « Parties du modele » apparaît, avec les parties du Proprium de Tempore, du Commune Sanctorum, du Proprium Sanctorum, des Missae Votivae, le Kyriale, les tons du Gloria Patri, les tons communs et les messes pour certains lieux."),
              c.etape("Cochez les parties à mettre dans le livre et décochez les autres.",
                "chaque ligne indique en gris ce qu’elle contient, par exemple « dimanches et fêtes du temps liturgique (Avent, Noël, Carême, Pâques…) »."),
              c.etape("Cliquez sur « Enregistrer et graver ».",
                "le résumé « À graver : … partie(s) choisie(s). » se met à jour avant la gravure."),
            },
          },
        },
        {
          id = "periodes", titre = "Des périodes de l’année",
          blocs = {
            h.ol {
              c.etape("Cochez « Des périodes de l’année ».",
                "deux listes apparaissent : « Périodes de l’année » et « Ajouter aussi, en entier »."),
              c.etape("Cochez une ou plusieurs périodes, par exemple « Tempus Adventus (avent) » ou « Tempus Nativitatis (noel) ».",
                "les périodes sont les tranches du Proprium de Tempore de l’année liturgique."),
              c.etape("Cochez éventuellement dans « Ajouter aussi, en entier » les parties à joindre en entier, comme le Kyriale et les tons du Gloria Patri.",
                "ces parties sont ajoutées à la fin du livre."),
            },
            h.p({ class = "note", "Les périodes ne comprennent pas les fêtes des saints : pour un saint, choisissez « Des jours choisis » et cochez son jour. Si aucune période n’est cochée, la gravure s’arrête avec « Rien à composer : aucune période choisie. Cochez au moins une période. »" }),
          },
        },
        {
          id = "jours", titre = "Des jours choisis",
          blocs = {
            h.ol {
              c.etape("Cochez « Des jours choisis ».",
                "la liste « Jours » apparaît, rangée par parties du modele ; chaque partie s’ouvre en cliquant sur son titre."),
              c.etape("Dans le champ « Chercher un jour », tapez quelques lettres d’un titre latin ou d’un identifiant, par exemple Nativitate, Paschæ ou Adv.",
                "seuls les jours qui correspondent restent affichés ; s’il n’y en a aucun, le message « Aucun jour ne correspond. » s’affiche."),
              c.etape("Cochez la case des jours voulus.",
                "le compteur « … jour(s) choisi(s) » et la ligne « À graver : … » changent."),
            },
          },
        },
      },
    },
    {
      id = "pieces", titre = "Retirer des pièces d’un jour",
      blocs = {
        h.p("Un jour contient plusieurs pièces (entrée, modele, offertoire, communion…). Vous pouvez en retirer pour ce jour."),
        h.ol {
          c.etape("À côté d’un jour coché, cliquez sur le bouton « pièces ».",
            "la page du jour s’ouvre ; elle montre la liste « Pièces à intégrer » avec une case par pièce, du type « introitus — … » ou « scriptorium — … »."),
          c.etape("Décochez les pièces à retirer, puis cliquez sur « Enregistrer ».",
            "vous revenez au document et le bouton du jour affiche « pièces (1 retirée(s)) » ou le nombre de pièces retirées."),
        },
        h.p("Le choix vaut pour ce jour ; il s’applique aussi quand ce jour est pris dans une partie ou une période. Gardez au moins une pièce : si vous décochez tout, la page refuse avec « Gardez au moins une pièce ; pour retirer tout le jour, décochez-le dans la liste des jours. » Pour retirer le jour entier, décochez sa case dans « Jours »."),
        c.figure("pieces.webp", "La page des pièces d’un jour : chaque pièce a sa case ; décocher retire la pièce de ce jour."),
      },
    },
    {
      id = "grandeur", titre = "La grandeur",
      blocs = {
        h.p("La grandeur est le profil de départ du livre : elle fixe le format, les marges, la taille du texte et celle de la notation. À la création, elle se choisit dans « Grandeur du modele » ; sur la page du document, elle se change dans la liste « Grandeur »."),
        h.p("Chaque choix montre son format, par exemple « lutrin — A3, 297 × 420 mm » ou « manuel — B6, 125 × 176 mm ». Choisissez la grandeur, puis cliquez sur « Enregistrer » ou « Enregistrer et graver »."),
      },
    },
    {
      id = "mise-en-page", titre = "La mise en page",
      blocs = {
        h.p("Le bloc « Mise en page » est replié tant qu’aucun réglage ne diffère de la grandeur. Cliquez sur « Mise en page » pour l’ouvrir. Un champ vide garde la valeur habituelle, affichée en gris."),
        h.ul {
          h.li { "« Format de page » : « Celui de la grandeur », A3, A4, B5, A5, B6, ou « Autre (à préciser) » pour saisir une largeur et une hauteur en millimètres." },
          h.li { "« Largeur de la page (mm, format « autre ») » et « Hauteur de la page (mm, format « autre ») » : de 90 à 420 mm de large et de 120 à 600 mm de haut." },
          h.li { "« Marge du haut (mm) », « Marge du bas (mm) », « Marge de gauche (mm) », « Marge de droite (mm) » : de 5 à 60 mm." },
          h.li { "« Taille des caractères (points) ; les titres suivent » : de 7 à 36 points." },
          h.li { "« Taille des notes et des paroles chantées (%, 100 = habituelle) » : de 50 à 150 %." },
        },
        h.p("Laissez au moins 70 mm de largeur et 90 mm de hauteur entre les marges : sinon, le message « La page est trop étroite… » ou « La page est trop basse… » s’affiche. Les valeurs sont bornées, mais toute combinaison n’a pas été essayée : une gravure peut échouer aux contrôles du modele ; le message est alors affiché dans la page."),
      },
    },
    {
      id = "graver", titre = "Graver et attendre",
      blocs = {
        h.ol {
          c.etape("Cliquez sur « Enregistrer et graver ».",
            "l’état affiche « Gravure en cours : écriture du document… », puis « Gravure en cours : passe 1, page N… » pendant la gravure."),
          c.etape("Attendez la fin ; vous pouvez suivre l’avancement dans l’aperçu et dans le bloc « Gravure ».",
            "à la fin, l’état affiche « Gravure terminée. » et le PDF apparaît dans l’aperçu ; les liens « Voir le PDF » et « Télécharger » sont disponibles."),
          c.etape("Pour interrompre, cliquez sur « Arrêter ».",
            "l’état devient « Gravure arrêtée à votre demande. » ; vous pouvez relancer plus tard."),
        },
        h.p("Une seule gravure tourne à la fois : si vous demandez une autre gravure pendant ce temps, le message « Une gravure est déjà en cours : attendez qu’elle finisse ou arrêtez-la, puis recommencez. » s’affiche."),
        h.p("La durée dépend beaucoup du nombre de jours et de la grandeur. Un ou quelques jours se gravent bien plus vite qu’un livre entier ; pour un livre entier, le résumé prévient qu’il « peut durer plusieurs heures la première fois »."),
        h.p("La page « Suivi de la gravure et PDF », accessible depuis le document, donne aussi l’état, le journal et les liens vers le PDF."),
      },
    },
    {
      id = "donnees", titre = "Si le modèle Modele n’est pas proposé",
      blocs = {
        h.p("Si la page d’accueil affiche « Les données du modele n’ont pas été trouvées : le modele n’est pas proposé. », les dossiers de données du modele manquent. Le formulaire ne propose alors que les documents libres."),
        h.p("Ouvrez « Détail » sous ce message : il indique le dossier où Scriptorium cherche ses données. Placez-y les cinq dossiers ",
          k("cache/") .. ", " .. k("ordo/") .. ", " .. k("profils/") .. ", " .. k("ressources/") .. " et ",
          k("polices/") .. ". Vous pouvez aussi lancer Scriptorium avec l’option " .. k("--donnees DOSSIER") ..
          " pour désigner un autre dossier de données."),
        h.p("Après avoir placé les dossiers, rechargez la page d’accueil : les modèles « Modele : quelques jours », « Modele : une période » et « Modele : livre entier » apparaissent."),
        h.p("Si le message dit « Les données du modele sont abîmées (…) » ou « Les chants du modele sont illisibles », recopiez le dossier de données d’origine, puis rechargez la page."),
      },
    },
  }
end
