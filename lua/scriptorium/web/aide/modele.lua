-- Guide : créer, modifier et graver un modele.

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
            "la page « Nouveau modele : » suivie de votre titre s’ouvre. Elle sert à préparer le document : une seule colonne, sans aperçu."),
          c.etape("Choisissez une des trois façons de composer le livre (parties, périodes ou jours) ; les trois modèles de modele ne font que présélectionner l’une d’elles.",
            "le bloc correspondant s’affiche : « Parties du modele », « Périodes de l’année » ou « Jours »."),
          c.etape("Vérifiez la ligne « Le livre contiendra : … » au-dessus du formulaire.",
            "elle résume ce que contiendra le livre, par exemple « Le livre contiendra : aucun jour choisi. » ou « Le livre contiendra : livre entier : peut durer plusieurs heures la première fois »."),
          c.etape("Choisissez la « Grandeur » et, si besoin, ouvrez « Mise en page » (voyez plus bas). Cliquez sur « Enregistrer les choix » pour garder ces choix sans créer le document, ou sur « Créer le document ».",
            "vos choix sont enregistrés, le dossier du livre est écrit (environ une seconde pour le livre entier), puis la page du document s’ouvre : à gauche le texte " .. k("livre/livre.sil") .. " dans l’éditeur, à droite l’aperçu, avec « Graver automatiquement » et « Fichiers joints »."),
        },
        h.p("Si aucune partie, période ou aucun jour n’est choisi, « Créer le document » s’arrête avec « Rien à composer : … » et le document reste en préparation. Après la création, le texte ne passe plus par le générateur : vous l’éditez directement (voyez « Modifier le texte du modele »)."),
        c.figure("modele.webp", "La page de création d’un modele : choix entre parties, périodes et jours, grandeur et mise en page, puis « Enregistrer les choix » ou « Créer le document »."),
      },
    },
    {
      id = "choisir", titre = "Les trois façons de choisir",
      blocs = {
        h.p("Dans « Que mettre dans le livre ? », cochez l’une des trois cases. Avant de créer le document, vous pouvez changer de choix puis cliquer sur « Enregistrer les choix » ou « Créer le document ». Une fois le document créé, le texte s’édite directement."),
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
              c.etape("Cliquez sur « Créer le document ».",
                "le résumé « Le livre contiendra : … partie(s) choisie(s). » résume le contenu avant la création."),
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
            h.p({ class = "note", "Les périodes ne comprennent pas les fêtes des saints : pour un saint, choisissez « Des jours choisis » et cochez son jour. Si aucune période n’est cochée, la création s’arrête avec « Rien à composer : aucune période choisie. Cochez au moins une période. »" }),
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
                "le compteur « … jour(s) choisi(s) » et la ligne « Le livre contiendra : … » changent."),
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
            "vous revenez à la page de création et le bouton du jour affiche « pièces (1 retirée(s)) » ou le nombre de pièces retirées."),
        },
        h.p("Le choix vaut pour ce jour ; il s’applique aussi quand ce jour est pris dans une partie ou une période. Gardez au moins une pièce : si vous décochez tout, la page refuse avec « Gardez au moins une pièce ; pour retirer tout le jour, décochez-le dans la liste des jours. » Pour retirer le jour entier, décochez sa case dans « Jours »."),
        c.figure("pieces.webp", "La page des pièces d’un jour : chaque pièce a sa case ; décocher retire la pièce de ce jour."),
      },
    },
    {
      id = "grandeur", titre = "La grandeur",
      blocs = {
        h.p("La grandeur est le profil de départ du livre : elle fixe le format, les marges, la taille du texte et celle de la notation. Elle se choisit dans la liste « Grandeur » de la page de création, avant de cliquer sur « Créer le document ». Après la création, elle ne se change plus : pour un livre de même contenu avec une autre grandeur, créez un « Nouveau modele avec les mêmes choix » (voyez plus bas)."),
        h.p("Chaque choix montre son format, par exemple « lutrin — A3, 297 × 420 mm » ou « manuel — B6, 125 × 176 mm ». Choisissez la grandeur, puis cliquez sur « Enregistrer les choix » ou « Créer le document »."),
      },
    },
    {
      id = "mise-en-page", titre = "La mise en page",
      blocs = {
        h.p("La mise en page se règle à la création, dans le bloc « Mise en page » replié tant qu’aucun réglage ne diffère de la grandeur. Cliquez sur « Mise en page » pour l’ouvrir. Un champ vide garde la valeur habituelle, affichée en gris."),
        h.ul {
          h.li { "« Format de page » : « Celui de la grandeur », A3, A4, B5, A5, B6, ou « Autre (à préciser) » pour saisir une largeur et une hauteur en millimètres." },
          h.li { "« Largeur de la page (mm, format « autre ») » et « Hauteur de la page (mm, format « autre ») » : de 90 à 420 mm de large et de 120 à 600 mm de haut." },
          h.li { "« Marge du haut (mm) », « Marge du bas (mm) », « Marge de gauche (mm) », « Marge de droite (mm) » : de 5 à 60 mm." },
          h.li { "« Taille des caractères (points) ; les titres suivent » : de 7 à 36 points." },
          h.li { "« Taille des notes et des paroles chantées (%, 100 = habituelle) » : de 50 à 150 %." },
        },
        h.p("Laissez au moins 70 mm de largeur et 90 mm de hauteur entre les marges : sinon, le message « La page est trop étroite… » ou « La page est trop basse… » s’affiche. Les valeurs sont bornées, mais toute combinaison n’a pas été essayée : une gravure peut échouer aux contrôles du modele ; le message est alors affiché dans la page. Une fois le document créé, la grandeur et la mise en page se fixent à la création."),
      },
    },
    {
      id = "modifier", titre = "Modifier le texte du modele",
      blocs = {
        h.p("Une fois le document créé, sa page est la même que celle d’un document libre : l’éditeur à gauche porte sur " .. k("livre/livre.sil") .. ", l’aperçu est à droite, et les boutons sont « Enregistrer », « Enregistrer et graver » et « Graver automatiquement ». Le texte que vous enregistrez n’est jamais réécrit par le générateur : il est gravé tel quel."),
        h.p({ class = "note", "Gardez les premières lignes d’en-tête du fichier (commentaires, " .. k("\\begin") .. ", " .. k("\\use") .. " et la ligne " .. k("\\lua") .. ") : modifiez le contenu à partir des " .. k("\\sectio") .. " et des " .. k("\\dies") .. "." }),
        h.ol {
          c.etape("Pour changer un titre, modifiez le texte entre les accolades d’une ligne " .. k("\\sectio[id=…]{…}") .. " ou " .. k("\\dies[clavis=…]{…}") .. ". Par exemple, dans " .. k("\\dies[clavis=Sep15, gradus=16]{Septem Dolorum B. Mariae V.}") .. ", remplacez le titre par le vôtre.",
            "le nouveau titre apparaît après « Enregistrer et graver »."),
          c.etape("Pour retirer un chant d’un jour, supprimez sa ligne " .. k("\\cantus{gabc/…}") .. ". Pour le déplacer, coupez cette ligne et collez-la sous un autre " .. k("\\dies") .. ".",
            "le chant n’est plus gravé à cet endroit, ou il l’est sous le nouveau jour."),
          c.etape("Pour ajouter un chant à vous : ouvrez « Fichiers joints (N) et aide » sous le texte, cliquez sur « Ajouter un fichier », choisissez votre fichier " .. k("nom.gabc") .. " puis cliquez sur « Envoyer ». Ajoutez ensuite la ligne " .. k("\\cantus{nom.gabc}") .. " sous le " .. k("\\dies") .. " voulu.",
            "le nom du fichier apparaît dans « Fichiers joints » ; après « Enregistrer et graver », le chant est gravé avec les autres. Dans l’éditeur, taper " .. k("\\") .. " propose les commandes du modele " .. k("\\sectio") .. ", " .. k("\\dies") .. ", " .. k("\\cantus") .. " et " .. k("\\versus") .. ", et " .. k("\\cantus{") .. " propose les fichiers GABC joints."),
        },
        h.p("Les autres commandes d’écriture (gras, italique, rouge, image, etc.) sont celles de la page " .. h.a({ href = c.lien_page("ecrire") }, "Écrire et mettre en forme") .. ". Pour qu’une modification du texte soit gardée, cliquez sur « Enregistrer » ou sur « Enregistrer et graver »."),
      },
    },
    {
      id = "graver", titre = "Graver et attendre",
      blocs = {
        h.ol {
          c.etape("Cliquez sur « Enregistrer et graver ».",
            "l’état affiche « Gravure en cours : passe 1, page N… » pendant la gravure."),
          c.etape("Attendez la fin ; vous pouvez suivre l’avancement dans l’aperçu et dans le bloc « Gravure ».",
            "à la fin, l’état affiche « Gravure terminée. » et le PDF apparaît dans l’aperçu ; les liens « Voir le PDF » et « Télécharger » sont disponibles."),
          c.etape("Pour interrompre, cliquez sur « Arrêter ».",
            "l’état devient « Gravure arrêtée à votre demande. » ; vous pouvez relancer plus tard."),
        },
        h.p("La case « Graver automatiquement » enregistre et grave 1,5 seconde après la dernière frappe : vous pouvez corriger le texte et voir le résultat sans cliquer. Elle est décochée par défaut et son choix est mémorisé pour chaque document."),
        h.p("Une seule gravure tourne à la fois : si vous demandez une autre gravure pendant ce temps, le message « Une gravure est déjà en cours : attendez qu’elle finisse ou arrêtez-la, puis recommencez. » s’affiche."),
        h.p("La durée dépend beaucoup du nombre de jours et de la grandeur. Un ou quelques jours se gravent bien plus vite qu’un livre entier ; pour un livre entier, la ligne « Le livre contiendra : livre entier : peut durer plusieurs heures la première fois » prévient au moment de la création."),
      },
    },
    {
      id = "refaire", titre = "Refaire avec les mêmes choix",
      blocs = {
        h.p("Sur la page d’un modele créé, ouvrez « Fichiers joints (N) et aide », puis cliquez sur le bouton « Nouveau modele avec les mêmes choix ». Un autre document, en préparation, est créé avec les mêmes choix (parties, périodes, jours, pièces, grandeur et mise en page) ; son titre se termine par « (copie) ». Vous pouvez alors changer les choix et cliquer sur « Créer le document »."),
        h.p("La grandeur et la mise en page se fixent à la création. Ce bouton ne modifie ni n’écrase le document en cours ; sur l’accueil, « Dupliquer » copie en plus le texte modifié et les chants."),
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
