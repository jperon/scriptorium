-- Guide : créer, modifier et graver un document à modèle.

(c) ->
  h, E = c.h, c.E
  k = (texte) ->
    h.code(E(texte))
  return {
    {
      id: "creer", titre: "Créer un document à modèle",
      blocs: {
        h.p("Si le modèle de document n’est pas proposé à l’accueil, voyez " ..
          h.a({ href: "#donnees" }, "la section « Si le modèle de document n’est pas proposé »") ..
          " à la fin de cette page."),
        h.ol {
          c.etape("Sur l’accueil, écrivez un titre dans « Titre », choisissez un des modèles de document, puis cliquez sur « Créer ».",
            "la page « Nouveau document à modèle : » suivie de votre titre s’ouvre. Elle sert à préparer le document : une seule colonne, sans aperçu."),
          c.etape("Choisissez une des trois façons de composer le livre (parties, périodes ou jours) ; les trois modèles de document ne font que présélectionner l’une d’elles.",
            "le bloc correspondant s’affiche : « Parties du livre », « Périodes de l’année » ou « Jours »."),
          c.etape("Vérifiez la ligne « Le livre contiendra … » au-dessus du formulaire.",
            "elle résume ce que contiendra le livre, par exemple « Aucun jour choisi pour l’instant. » ou « Le livre contiendra tout le modèle (première gravure : plusieurs heures). »."),
          c.etape("Choisissez la « Grandeur » et, si besoin, ouvrez « Mise en page » (voyez plus bas). Cliquez sur « Enregistrer les choix » pour garder ces choix sans créer le document, ou sur « Créer le document ».",
            "vos choix sont enregistrés, le livre est écrit (environ une seconde pour le livre entier), puis la page du document s’ouvre : le plan à gauche, la liste des sections dans l’éditeur et l’aperçu à droite, avec « Graver automatiquement ». Les fichiers joints se gèrent dans le plan à gauche."),
        },
        h.p("Si aucune partie, période ou aucun jour n’est choisi, « Créer le document » s’arrête avec « Rien à composer : … » et le document reste en préparation. Après la création, vous ouvrez un jour depuis le plan pour modifier son texte (voyez « Se déplacer dans le livre : le plan » et « Modifier le texte du livre »)."),
        c.figure("modele-document.webp", "La page de création d’un document à modèle : choix entre parties, périodes et jours, grandeur et mise en page, puis « Enregistrer les choix » ou « Créer le document »."),
      },
    },
    {
      id: "choisir", titre: "Les trois façons de choisir",
      blocs: {
        h.p("Dans « Que mettre dans le livre ? », cochez l’une des trois cases. Avant de créer le document, vous pouvez changer de choix puis cliquer sur « Enregistrer les choix » ou « Créer le document ». Une fois le document créé, vous ouvrez un jour depuis le plan pour modifier son texte."),
      },
      sous: {
        {
          id: "parties", titre: "Des parties entières du livre",
          blocs: {
            h.ol {
              c.etape("Cochez « Des parties entières du livre ».",
                "la liste « Parties du livre » apparaît, avec les parties du Proprium de Tempore, du Commune Sanctorum, du Proprium Sanctorum, des Missae Votivae, le Kyriale, les tons du Gloria Patri, les tons communs et les messes pour certains lieux."),
              c.etape("Cochez les parties à mettre dans le livre et décochez les autres.",
                "chaque ligne indique en gris ce qu’elle contient, par exemple « dimanches et fêtes du temps liturgique (Avent, Noël, Carême, Pâques…) »."),
              c.etape("Cliquez sur « Créer le document ».",
                "le résumé « Le livre contiendra … » se met à jour avant la création."),
            },
          },
        },
        {
          id: "periodes", titre: "Des périodes de l’année",
          blocs: {
            h.ol {
              c.etape("Cochez « Des périodes de l’année ».",
                "deux listes apparaissent : « Périodes de l’année » et « Ajouter aussi, en entier »."),
              c.etape("Cochez une ou plusieurs périodes, par exemple « Tempus Adventus (avent) » ou « Tempus Nativitatis (noel) ».",
                "les périodes sont les tranches du Proprium de Tempore de l’année liturgique."),
              c.etape("Cochez éventuellement dans « Ajouter aussi, en entier » les parties à joindre en entier, comme le Kyriale et les tons du Gloria Patri.",
                "ces parties sont ajoutées à la fin du livre."),
            },
            h.p({ class: "note", "Les périodes ne comprennent pas les fêtes des saints : pour un saint, choisissez « Des jours choisis » et cochez son jour. Si aucune période n’est cochée, la création s’arrête avec « Rien à composer : aucune période choisie. Cochez au moins une période. »" }),
          },
        },
        {
          id: "jours", titre: "Des jours choisis",
          blocs: {
            h.ol {
              c.etape("Cochez « Des jours choisis ».",
                "la liste « Jours » apparaît, rangée par parties du livre ; chaque partie s’ouvre en cliquant sur son titre."),
              c.etape("Dans le champ « Chercher un jour », tapez quelques lettres d’un titre latin ou d’un identifiant, par exemple Nativitate, Paschæ ou Adv.",
                "seuls les jours qui correspondent restent affichés ; s’il n’y en a aucun, le message « Aucun jour ne correspond. » s’affiche."),
              c.etape("Cochez la case des jours voulus.",
                "le compteur « … jour(s) choisi(s) » et la ligne « Le livre contiendra … » changent."),
            },
          },
        },
      },
    },
    {
      id: "pieces", titre: "Retirer des pièces d’un jour",
      blocs: {
        h.p("Un jour contient plusieurs pièces (entrée, psaume, offertoire, communion…). Vous pouvez en retirer pour ce jour."),
        h.ol {
          c.etape("À côté d’un jour coché, cliquez sur le bouton « pièces ».",
            "la page du jour s’ouvre ; elle montre la liste « Pièces à intégrer » avec une case par pièce, du type « introitus — … » ou « offertorium — … »."),
          c.etape("Décochez les pièces à retirer, puis cliquez sur « Enregistrer ».",
            "vous revenez à la page de création et le bouton du jour affiche « pièces (1 retirée(s)) » ou le nombre de pièces retirées."),
        },
        h.p("Le choix vaut pour ce jour ; il s’applique aussi quand ce jour est pris dans une partie ou une période. Gardez au moins une pièce : si vous décochez tout, la page refuse avec « Gardez au moins une pièce ; pour retirer tout le jour, décochez-le dans la liste des jours. » Pour retirer le jour entier, décochez sa case dans « Jours »."),
        c.figure("pieces.webp", "La page des pièces d’un jour : chaque pièce a sa case ; décocher retire la pièce de ce jour."),
      },
    },
    {
      id: "grandeur", titre: "La grandeur",
      blocs: {
        h.p("La grandeur est le profil de départ du livre : elle fixe le format, les marges, la taille du texte et celle de la notation. Elle se choisit dans la liste « Grandeur » de la page de création, avant de cliquer sur « Créer le document ». La grandeur et la mise en page se choisissent à la création et ne changent plus ensuite : pour un autre livre de même contenu avec une autre présentation, créez un « Nouveau document à modèle avec les mêmes choix » (voyez plus bas)."),
        h.p("Chaque choix montre son format, par exemple « lutrin — A3, 297 × 420 mm » ou « manuel — B6, 125 × 176 mm ». Choisissez la grandeur, puis cliquez sur « Enregistrer les choix » ou « Créer le document »."),
      },
    },
    {
      id: "mise-en-page", titre: "La mise en page",
      blocs: {
        h.p("La mise en page se règle dans le bloc « Mise en page », replié tant qu’aucun réglage ne diffère de la grandeur. Cliquez sur « Mise en page » pour l’ouvrir. Un champ vide garde la valeur habituelle, affichée en gris."),
        h.ul {
          h.li { "« Format de page » : « Celui de la grandeur », A3, A4, B5, A5, B6, ou « Autre (à préciser) » pour saisir une largeur et une hauteur en millimètres." },
          h.li { "« Largeur de la page (mm, format « autre ») » et « Hauteur de la page (mm, format « autre ») » : de 90 à 420 mm de large et de 120 à 600 mm de haut." },
          h.li { "« Marge du haut (mm) », « Marge du bas (mm) », « Marge de gauche (mm) », « Marge de droite (mm) » : de 5 à 60 mm." },
          h.li { "« Taille des caractères (points) ; les titres suivent » : de 7 à 36 points." },
          h.li { "« Taille des notes et des paroles chantées (%, 100 = habituelle) » : de 50 à 150 %." },
        },
        h.p("Laissez au moins 70 mm de largeur et 90 mm de hauteur entre les marges : sinon, le message « La page est trop étroite… » ou « La page est trop basse… » s’affiche. Les valeurs sont bornées, mais toute combinaison n’a pas été essayée : une gravure peut échouer aux contrôles du document ; le message est alors affiché dans la page."),
      },
    },
    {
      id: "plan", titre: "Se déplacer dans le livre : le plan",
      blocs: {
        h.p("La page d’un document à modèle créé montre à gauche le « Plan » : l’arbre du livre, avec ses sections, ses périodes et ses jours. Le bouton « Plan », en haut de la page, affiche ou cache ce panneau ; son état et sa largeur sont mémorisés."),
        h.ol {
          c.etape("Cliquez sur « Plan » si le panneau n’est pas visible.",
            "le plan apparaît à gauche de l’éditeur ; la ligne du jour ouvert est mise en évidence."),
          c.etape("Cliquez sur la petite flèche à gauche d’un titre pour le déplier ou le replier.",
            "les titres suivants apparaissent ou disparaissent ; un jour déplié montre la liste de ses chants."),
          c.etape("Cliquez sur le titre d’un jour.",
            "la page du jour s’ouvre : son texte dans l’éditeur et son aperçu à droite. Le chemin en haut de la page indique le livre, la section, la période et le jour."),
          c.etape("Dans la liste des chants d’un jour, cliquez sur le titre d’un chant.",
            "le jour s’ouvre à la ligne de ce chant."),
          c.etape("Tapez quelques lettres dans le champ « Filtrer… ».",
            "seuls les titres qui correspondent restent affichés, avec les titres qui les contiennent ; effacez le champ pour tout revoir. Taper dans le champ ne lance aucune gravure."),
          c.etape("Pour revenir au livre entier, cliquez sur le titre du document, au début du chemin en haut de la page.",
            "la page du livre s’ouvre avec la liste de ses sections."),
        },
        h.p("À droite de chaque titre, une petite marque indique l’état de son aperçu ; passez la souris dessus pour lire son nom : ● « Aperçu à jour », ◐ « Aperçu en retard », ○ « Jamais gravé »."),
        h.p("Pour régler la largeur du plan, tirez son bord droit avec la souris, ou placez le curseur sur ce bord et utilisez les flèches gauche et droite ; un double-clic sur le bord rétablit la largeur habituelle. Sur un petit écran, le plan se superpose à la page : il est fermé à l’ouverture, s’ouvre avec « Plan », puis se ferme après un choix ou avec la touche Échap."),
        h.p("La rubrique « Fichiers joints », repliée en bas du plan, présente en arborescence les fichiers du dossier du document (sous-dossiers compris) dont l’extension est reconnue (images, chants GABC, partitions, polices, textes SILE, PDF), sauf les fichiers et dossiers réservés au livre lui-même (document.sil, livre.sil, livre.pdf…, versions, tmp-gabc…). Les dossiers se replient et se déplient ; chaque fichier affiche son nom (chemin complet au survol) et des icônes pour le voir, le télécharger ou le supprimer. Le formulaire sous la liste permet d’ajouter un fichier et, au besoin, un chemin de destination."),
        h.p("Quand le fichier ouvert contient au moins deux divisions du même niveau, le plan propose « Répartir en parties » pour le découper en fichiers plus petits sans changer le texte."),
        c.figure("plan.webp", "Un jour ouvert dans le plan à gauche, avec son texte dans l’éditeur et l’aperçu du jour à droite."),
      },
    },
    {
      id: "modifier-plan", titre: "Modifier le livre depuis le plan",
      blocs: {
        h.p("Le plan sert aussi à réorganiser le livre sans modifier son texte. Chaque ligne du plan a un bouton « ⋯ » : il apparaît quand on passe la souris sur la ligne ou quand on y arrive au clavier, et il reste visible sur un écran tactile. Un clic ou la touche Entrée ouvre son menu ; les flèches parcourent les choix et Échap ferme le menu."),
        h.p("Sur une section, une période ou un jour, « Monter » et « Descendre » échangent la ligne avec la ligne voisine du même genre. Sur un chant, ils déplacent aussi les lignes qui le suivent (versets, invocations). « Retirer du livre… » pour un niveau, ou « Retirer du jour… » pour un chant, demande confirmation en nommant l’élément, puis l’enlève. Le message qui suit propose « Annuler » : il remet le texte précédent, sauf si le fichier a été modifié entre-temps."),
        h.p("Sur un jour, « Ajouter un jour après… » ; sur une période ou un mois qui contient des jours, « Ajouter un jour… » ajoute à la fin. Écrivez le titre du nouveau jour, puis cliquez sur « Ajouter » : le jour est créé et ouvert, avec la fenêtre « Ajouter un chant » déjà ouverte. Vous pouvez la fermer par « Annuler » : le jour reste vide, sans erreur ; pour le graver, il faut d’abord lui ajouter un chant."),
        h.p("Sur un jour, « Ajouter un chant… » ajoute un chant à la fin ; sur un chant, « Ajouter un chant après… » l’ajoute après ses versets et ses invocations. Dans la fenêtre, cherchez un chant du modèle par quelques lettres de son titre : les accents et les majuscules ne comptent pas, et æ peut s’écrire ae ; le genre est affiché à côté du titre. Les flèches parcourent les résultats, Entrée ajoute le résultat choisi et Échap ferme la fenêtre. La seconde possibilité, « Un chant à saisir », sert quand le chant n’est pas dans la liste : indiquez son titre et son genre (choisissez dans la liste ou écrivez librement), puis « Créer et ouvrir » crée un petit chant et l’ouvre dans l’éditeur. Si les données du modèle manquent, seule cette saisie est proposée."),
        h.p("Si vous avez modifié le texte dans l’éditeur sans l’enregistrer et que l’action du plan touche ce même fichier, Scriptorium refuse et demande de l’enregistrer d’abord. Sinon, si le fichier touché est ouvert dans l’éditeur, le nouveau texte s’y affiche. Pour le détail des commandes du texte, voyez " .. h.a({ href: "#modifier" }, "Modifier le texte du livre") .. " et " .. h.a({ href: "#chant" }, "Corriger un chant") .. "."),
      },
    },
    {
      id: "modifier", titre: "Modifier le texte du livre",
      blocs: {
        h.p("La page du livre entier contient seulement la liste de ses sections : chaque ligne ouvre la section, la période ou le jour correspondant. Les titres, les jours et les chants se modifient dans la page du jour."),
        h.ol {
          c.etape("Dans le plan, ouvrez la section, la période ou le jour à modifier.",
            "la page s’ouvre avec son texte dans l’éditeur et son aperçu à droite ; les boutons sont « Enregistrer », « Enregistrer et graver » et « Graver automatiquement »."),
          c.etape("Pour changer le titre d’une section ou d’un jour, modifiez le texte entre les accolades d’une ligne " .. k("\\sectio[id=…]{…}") .. " (dans la page de la section) ou " .. k("\\dies[clavis=…]{…}") .. " (dans la page du jour). Par exemple, dans " .. k("\\dies[clavis=Sep15, gradus=16]{Septem Dolorum B. Mariae V.}") .. ", remplacez le titre par le vôtre.",
            "le nouveau titre apparaît dans le plan dès l’enregistrement (rechargez la page si elle n’est pas mise à jour), et dans l’aperçu après « Enregistrer et graver »."),
          c.etape("Pour retirer un chant d’un jour, supprimez sa ligne " .. k("\\cantus{gabc/…}") .. " avec son commentaire, puis enregistrez.",
            "le chant n’est plus gravé à cet endroit."),
          c.etape("Pour déplacer un chant d’un jour à l’autre, ouvrez le jour de départ, coupez la ligne du chant avec son commentaire et cliquez sur « Enregistrer » ; ouvrez ensuite le jour d’arrivée, collez la ligne sous le titre du jour et cliquez sur « Enregistrer et graver ».",
            "le chant est retiré du premier jour et gravé sous le second."),
          c.etape("Pour ajouter un chant à vous : dans le plan à gauche, ouvrez « Fichiers joints », cliquez sur « Ajouter un fichier », choisissez votre fichier " .. k("nom.gabc") .. " puis cliquez sur « Envoyer ». Ajoutez ensuite la ligne " .. k("\\cantus{nom.gabc}") .. " sous le titre du jour voulu.",
            "le nom du fichier apparaît dans « Fichiers joints » ; après « Enregistrer et graver », le chant est gravé avec les autres. Dans l’éditeur, taper " .. k("\\") .. " propose les commandes du livre " .. k("\\sectio") .. ", " .. k("\\dies") .. ", " .. k("\\cantus") .. " et " .. k("\\versus") .. ", et " .. k("\\cantus{") .. " propose les fichiers GABC joints."),
        },
        h.p("Chaque chant est suivi d’un commentaire qui donne son genre et son titre, collé à la commande : par exemple " .. k("\\cantus{gabc/917.gabc}% Introitus : Lux fulgebit") .. ". C’est ainsi qu’on repère un chant dans le texte du jour."),
        h.p("Pour corriger le texte d’un chant lui-même, voyez « Corriger un chant ». Les autres commandes d’écriture (gras, italique, rouge, image, etc.) sont celles de la page " .. h.a({ href: c.lien_page("ecrire") }, "Écrire et mettre en forme") .. ". Pour qu’une modification du texte soit gardée, cliquez sur « Enregistrer » ou sur « Enregistrer et graver »."),
      },
    },
    {
      id: "jour", titre: "Travailler sur un seul jour",
      blocs: {
        h.p("Vous pouvez corriger un jour sans regraver tout le livre."),
        h.ol {
          c.etape("Ouvrez le jour depuis le plan, puis modifiez son texte dans l’éditeur.",
            "le chemin en haut de la page se termine par le titre du jour ; l’aperçu à droite est celui de ce jour."),
          c.etape("Cliquez sur « Enregistrer et graver ».",
            "seul ce jour est gravé : comptez quelques secondes une fois ses chants déjà gravés. L’aperçu du jour se met à jour ; ceux de la période, de la section et du livre sont marqués « Aperçu en retard » dans le plan."),
          c.etape("Quand plusieurs jours sont prêts, revenez au livre par le chemin en haut de la page, puis cliquez sur « Enregistrer et graver ».",
            "le livre entier est gravé avec tous les jours."),
        },
        h.p("Dans la gravure d’un jour seul, une pièce qui n’était indiquée que par « voir p. … » dans le livre est imprimée en entier : le jour reste lisible seul. Les numéros de page de cette gravure repartent de 1."),
      },
    },
    {
      id: "chant", titre: "Corriger un chant",
      blocs: {
        h.p("Il n’y a qu’un seul texte par chant dans le livre : le corriger change le chant partout où il figure. Modifier le chant marque « Aperçu en retard » les aperçus de ce jour, de sa période, de sa section et du livre, ainsi que ceux des autres jours où le même chant figure et de leurs périodes et sections ; les autres jours, où il ne figure pas, ne sont pas marqués. Seul le jour ouvert est regravé."),
        h.ol {
          c.etape("Ouvrez le jour qui contient le chant, dépliez-le dans le plan si besoin, puis cliquez sur le petit crayon « Modifier ce chant » à droite du chant.",
            "la page du chant s’ouvre : son texte GABC est dans l’éditeur et l’aperçu du jour reste à droite. Le titre du chant apparaît à la fin du chemin en haut de la page, sans lien."),
          c.etape("Modifiez le texte GABC. Pour revoir l’écriture des notes, des neumes et des barres, ouvrez la page " .. h.a({ href: c.lien_page("gregorien") }, "Saisir un chant grégorien") .. ".",
            "la coloration du texte distingue les notes, les paroles et les commentaires ; la barre de boutons du texte ordinaire n’est pas affichée, car elle n’insère pas de GABC."),
          c.etape("Cliquez sur « Enregistrer » pour garder sans graver, ou sur « Enregistrer et graver » pour regraver le jour.",
            "le chant est enregistré tel quel ; la gravure du jour prend une quinzaine de secondes après une petite retouche, et environ une minute pour les introïts à grande lettrine ornée."),
          c.etape("Si le chant figure aussi dans d’autres jours, lisez le message sous l’éditeur : « Ce chant figure aussi dans un autre jour : la correction y vaudra aussi. » (ou « dans 2 autres jours », « dans 3 autres jours »…).",
            "la correction s’applique à tous ces jours ; les aperçus des autres jours où il figure, de leurs périodes et sections, ainsi que celui du livre, sont marqués « Aperçu en retard » jusqu’à leur gravure."),
        },
        h.p("Depuis l’éditeur, Ctrl+clic (ou Cmd+clic) sur le chemin d’une partition, dans une ligne " .. k("\\cantus{…}") .. ", " .. k("\\gabcfile{…}") .. " ou " .. k("\\lilypondfile{…}") .. " (ainsi que " .. k("\\includely{…}") .. " et " .. k("\\musicfile{…}") .. " pour un fichier LilyPond), ouvre cette partition ; une info-bulle le signale au survol."),
        h.p("Si une erreur de gravure se trouve dans un chant, le lien « Aller à la ligne N » ouvre le chant à la ligne à corriger."),
        h.p("Quand le chant ouvert vient de GregoBase, le lien « Corriger sur GregoBase » en haut de la page copie la partition, même non enregistrée, et ouvre sa page de modification sur le site : connectez-vous là-bas, puis collez la partition dans le champ « Score ». Scriptorium n’envoie rien lui-même."),
        c.figure("chant.webp", "Un chant ouvert : son texte GABC dans l’éditeur, le plan à gauche et l’aperçu du jour à droite."),
      },
    },
    {
      id: "graver", titre: "Graver et attendre",
      blocs: {
        h.ol {
          c.etape("Cliquez sur « Enregistrer et graver ».",
            "l’état affiche « Gravure en cours : passe 1, page N… » pendant la gravure."),
          c.etape("Attendez la fin ; vous pouvez suivre l’avancement dans l’aperçu et dans le bloc « Gravure ».",
            "à la fin, l’état affiche « Gravure terminée. » et le PDF apparaît dans l’aperçu ; les liens « Voir le PDF » et « Télécharger » sont disponibles."),
          c.etape("Pour interrompre, cliquez sur « Arrêter ».",
            "l’état devient « Gravure arrêtée à votre demande. » ; vous pouvez relancer plus tard."),
        },
        h.p("La case « Graver automatiquement » enregistre et grave 1,5 seconde après la dernière frappe : vous pouvez corriger le texte et voir le résultat sans cliquer. Elle est décochée par défaut et son choix est mémorisé pour chaque document."),
        h.p("Jusqu’à trois gravures peuvent tourner en même temps, y compris plusieurs parties d’un même document et le livre entier. Si vous modifiez et gravez la même partie pendant sa gravure, le texte est enregistré et gravé dès que cette gravure finit ; si toutes les places sont prises, le texte est aussi enregistré et il faut recommencer lorsqu’une gravure se termine. « Arrêter » ne stoppe que la gravure de la page suivie."),
        h.p("La durée dépend beaucoup du nombre de jours et de la grandeur. Une seule messe demande une à deux minutes la première fois, davantage si l’ordinateur est occupé, puis quelques secondes après une petite modification du texte ; pour un livre entier, la ligne « Le livre contiendra tout le modèle (première gravure : plusieurs heures). » prévient au moment de la création."),
      },
    },
    {
      id: "refaire", titre: "Refaire avec les mêmes choix",
      blocs: {
        h.p("Sur la page d’un document à modèle créé, ouvrez « Versions précédentes, aide » sous le texte, puis cliquez sur le bouton « Nouveau document à modèle avec les mêmes choix ». Un autre document, en préparation, est créé avec les mêmes choix (parties, périodes, jours, pièces, grandeur et mise en page) ; son titre se termine par « (copie) ». Vous pouvez alors changer les choix et cliquer sur « Créer le document »."),
        h.p("Ce bouton ne modifie ni n’écrase le document en cours ; sur l’accueil, « Dupliquer » copie en plus le texte modifié et les chants."),
        h.p("Un ancien document à modèle écrit d’un seul tenant reste valide, sans plan. « Nouveau document à modèle avec les mêmes choix » en donne la nouvelle forme, avec un plan, sans reprendre les textes que vous aviez modifiés à la main dans l’ancien."),
      },
    },
    {
      id: "donnees", titre: "Si le modèle de document n’est pas proposé",
      blocs: {
        h.p("Si la page d’accueil affiche « Les données du modèle n'ont pas été trouvées : le modèle n’est pas proposé. », les dossiers de données du modèle manquent. Le formulaire ne propose alors que les documents libres."),
        h.p("Ouvrez « Détail » sous ce message : il indique le dossier où Scriptorium cherche ses données. Placez-y les quatre dossiers ",
          k("cache/") .. ", " .. k("ordo/") .. ", " .. k("profils/") .. " et ",
          k("ressources/") .. ". Vous pouvez aussi lancer Scriptorium avec l’option " .. k("--donnees DOSSIER") ..
          " pour désigner un autre dossier de données, et avec l’option " .. k("--modele DOSSIER") ..
          " (ou la clé " .. k("modele") .. " de " .. k("scriptorium.json") .. " dans le dossier de données) pour désigner le dossier du modèle de document."),
        h.p("Après avoir placé les dossiers, rechargez la page d’accueil : les modèles « Document à modèle : quelques jours », « Document à modèle : une période » et « Document à modèle : livre entier » apparaissent."),
        h.p("Si le message dit « Les données du modèle sont abîmées (…) » ou « Les chants du modèle sont illisibles », recopiez le dossier de données d’origine, puis rechargez la page."),
      },
    },
  }
