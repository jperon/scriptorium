-- Guide : que faire quand quelque chose ne va pas.

return function (c)
  local h, E = c.h, c.E
  local k = function (texte)
    return h.code(E(texte))
  end
  local function ligne (vu, pourquoi, faire)
    return h.tr({
      h.td(h.code(E(vu))),
      h.td(pourquoi),
      h.td(faire),
    })
  end
  local function tableau (lignes)
    return h.table({ class = "aide-problemes" },
      h.thead(h.tr({
        h.th({ scope = "col" }, "Ce que vous voyez"),
        h.th({ scope = "col" }, "Pourquoi"),
        h.th({ scope = "col" }, "Que faire"),
      })),
      h.tbody(lignes))
  end
  return {
    {
      id = "lire", titre = "Lire un message d’erreur",
      blocs = {
        h.p("Quand une gravure échoue, le bloc « Gravure » affiche « La gravure a échoué. », le message en français, et un lien « Que faire ? » qui mène à cette page. Le lien « Aller à la ligne N » place le curseur sur la ligne à corriger ; si l’erreur se trouve dans un chant, il ouvre le chant à cette ligne. Le bloc « Journal » montre le message d’origine."),
        h.p("Après une correction, cliquez de nouveau sur « Enregistrer et graver ». Le PDF réussi précédent reste visible dans l’aperçu avec la mention « Aperçu de la gravure précédente » pendant qu’une nouvelle gravure échoue ou tourne."),
        c.figure("erreur.webp", "Un message d’erreur de gravure, avec « Aller à la ligne » et le lien « Que faire ? »."),
      },
    },
    {
      id = "demarrage", titre = "Au démarrage de Scriptorium",
      blocs = {
        tableau {
          ligne("Exec format error",
            "Vous avez double-cliqué sur scriptorium.com sous Linux : le format portable n’est pas toujours reconnu pour un lancement direct.",
            "Lancez-le avec " .. k("sh scriptorium.com") .. ". Pour n’avoir plus qu’à double-cliquer, faites une copie locale puis " .. k("sh scriptorium.com --assimilate") .. " : la copie devient un programme Linux (elle ne fonctionne alors plus qu’avec Linux) ; placez-la à côté de " .. k("donnees/") .. "."),
          ligne("Les données du modele n'ont pas été trouvées : le modele n’est pas proposé.",
            "Les dossiers cache/, ordo/, profils/ ou ressources/ manquent dans le dossier de données.",
            "Placez ces dossiers dans le dossier de données indiqué sous « Détail », ou lancez avec " .. k("--donnees DOSSIER") .. " ; voyez " ..
              h.a({ href = c.lien_page("modele") .. "#donnees" }, "Composer un modele") .. "."),
          ligne("Les données du modele sont abîmées (…) : recopiez le dossier de données d’origine, puis rechargez la page.",
            "Un fichier du modele est illisible ou mal formé.",
            "Remettez en place la copie de sauvegarde du dossier de données ; voyez « Faire une copie de sauvegarde » dans " ..
              h.a({ href = c.lien_page("ranger") }, "Retrouver, copier, sauvegarder") .. "."),
          ligne("Les chants du modele sont illisibles : recopiez le dossier de données d’origine, puis rechargez la page.",
            "Le fichier des chants du modele est absent ou abîmé.",
            "Remettez en place la copie de sauvegarde du dossier de données, puis rechargez la page."),
        },
        h.p("Si le navigateur ne s’ouvre pas tout seul, regardez dans le terminal la ligne qui commence par " ..
          k("scriptorium : http://127.0.0.1:…/") .. " et recopiez cette adresse dans votre navigateur."),
      },
    },
    {
      id = "creation", titre = "Créer un document ou un modele",
      blocs = {
        tableau {
          ligne("Le modele ne peut pas être composé : données absentes (…). Copiez-les dans le dossier de données, ou choisissez un autre modèle.",
            "Il manque un ou plusieurs dossiers ou fichiers du modele.",
            "Voyez " .. h.a({ href = c.lien_page("modele") .. "#donnees" },
              "la section « Si le modèle Modele n’est pas proposé »") ..
              " de la page Composer un modele, ou créez un document libre."),
          ligne("Création du document impossible : …",
            "La commande qui écrit le dossier du modele n’a pas pu aller au bout (données ou disque).",
            "Le document reste en préparation : lisez le détail après les deux-points, corrigez s’il y a lieu, puis cliquez de nouveau sur « Créer le document »."),
          ligne("Rien à composer : …",
            "Aucune partie, période ou aucun jour n’est coché pour le modele.",
            "Cochez au moins un choix dans la page de création, puis cliquez sur « Créer le document »."),
        },
      },
    },
    {
      id = "fichiers", titre = "Fichiers joints",
      blocs = {
        tableau {
          ligne("Fichier introuvable : « … ». Joignez-le au document ou corrigez son nom.",
            "Le texte demande une image, une police ou un fichier qui n’est pas joint ou dont le nom est mal orthographié.",
            "Ouvrez « Fichiers joints » sous le texte, cliquez sur « Ajouter un fichier » puis sur « Envoyer » ; pour une image, le bouton « Image » propose ensuite les images jointes. Corrigez aussi le nom dans le texte s’il est mal orthographié."),
        },
      },
    },
    {
      id = "versions", titre = "Revenir à une version précédente",
      blocs = {
        tableau {
          ligne("J’ai abîmé mon texte et je veux retrouver une version enregistrée avant.",
            "Scriptorium conserve les anciennes versions de chaque fichier modifiable.",
            "Ouvrez « Fichiers joints (N), versions précédentes, aide » sous le texte, cliquez sur « Versions précédentes », choisissez une date, puis cliquez sur « Revenir à cette version »."),
        },
      },
    },
    {
      id = "gravure", titre = "Pendant ou après une gravure",
      blocs = {
        tableau {
          ligne("Une gravure est déjà en cours : attendez qu’elle finisse ou arrêtez-la, puis recommencez.",
            "Une seule gravure peut tourner à la fois, pour ce document ou un autre.",
            "Le bouton « Arrêter » est dans le bloc « Gravure », sous l’aperçu ; sans JavaScript, ou pour une autre gravure, attendez la fin ou arrêtez la gravure en cours, puis recommencez."),
          ligne("Texte enregistré. Une gravure est déjà en cours : …",
            "Le texte a été enregistré, mais la gravure n’a pas pu démarrer tout de suite (sans JavaScript, ou une autre gravure tourne).",
            "Attendez la fin de la gravure en cours ou arrêtez-la, puis cliquez de nouveau sur « Enregistrer et graver »."),
          ligne("la gravure s'est arrêtée sans message : recommencez ; le journal donne le détail.",
            "La gravure s’est arrêtée sans écrire de message compréhensible.",
            "Ouvrez « Journal » dans le bloc « Gravure » pour lire le détail, puis cliquez de nouveau sur « Enregistrer et graver »."),
          ligne("Gravure interrompue.",
            "Scriptorium ou l’ordinateur a été arrêté pendant la gravure.",
            "Relancez Scriptorium, ouvrez le document, puis cliquez sur « Graver » ou « Enregistrer et graver »."),
          ligne("Commande inconnue : « \\… ». Vérifiez son orthographe, ou le « \\use » du module qui la fournit.",
            "Une commande est mal orthographiée, ou le module qui la fournit n’est pas chargé.",
            "Corrigez le nom de la commande ; pour une image, un chant, une couleur ou une partition, utilisez les boutons de la barre, qui ajoutent le module en tête du document."),
          ligne("Commande inconnue : « \\img ». Ajoutez « \\use[module=packages.image] » en tête du document.",
            "La commande existe, mais son module n’est pas chargé.",
            "Ajoutez la ligne " .. k("\\use[module=packages.image]") .. " en tête du document, ou cliquez sur le bouton « Image » qui le fait."),
          ligne("Une accolade « { » n'est pas fermée.",
            "Il manque une accolade « } » pour fermer un groupe ou une commande.",
            "Comptez les accolades : chaque « { » ouvre un groupe qui finit par « } ». Le lien « Aller à la ligne N » mène à la ligne signalée."),
          ligne("Un « \\end » ne correspond pas au « \\begin » ouvert.",
            "Le nom après " .. k("\\end") .. " n’est pas celui du " .. k("\\begin") .. " ouvert.",
            "Vérifiez que chaque " .. k("\\begin{...}") .. " a son " .. k("\\end{...}") .. " avec le même nom."),
          ligne("Un « \\begin » n'a pas son « \\end », ou une accolade « } » est en trop.",
            "Il manque la fermeture d’un environnement, ou il y a une accolade fermante en trop.",
            "Ajoutez le " .. k("\\end{...}") .. " correspondant ou retirez l’accolade en trop."),
          ligne("Erreur dans un chant grégorien : ….",
            "Le texte GABC d’un chant est mal formé (lettre de note inconnue, parenthèse manquante…).",
            "Ouvrez le chant par le crayon dans le plan, ou par « Aller à la ligne N » ; comparez son texte à la page " .. h.a({ href = c.lien_page("gregorien") }, "Saisir un chant grégorien") .. " et corrigez les notes ou les parenthèses."),
          ligne("La partition LilyPond est refusée : ….",
            "Le code de la partition contient une erreur ou une commande non prise en charge.",
            "Lisez la raison après les deux-points, corrigez la partition, et vérifiez le bloc " .. k("\\begin[type=lilypond]{raw}") .. " … " .. k("\\end{raw}") .. "."),
          ligne("police introuvable : famille « … » absente du dossier des polices du document. Polices disponibles : …",
            "Le nom de famille de la police est mal orthographié, ou la police n’est pas jointe au document.",
            "Choisissez un nom dans la liste après « Polices disponibles », ou joignez un fichier .otf ou .ttf (voir « Ajouter une police à un document » dans " .. h.a({ href = c.lien_page("ranger") }, "Retrouver, copier, sauvegarder") .. ")."),
          ligne("Une erreur inattendue s’est produite : rechargez la page ; si elle se répète, fermez Scriptorium et relancez-le.",
            "Une panne interne est survenue.",
            "Rechargez la page ; si le message revient, cliquez sur « Quitter », relancez Scriptorium et recommencez."),
          ligne("copie de l'aperçu impossible : …",
            "La copie du dernier PDF réussi n’a pas pu être écrite dans le dossier du document.",
            "Vérifiez que le dossier de données est modifiable et que le disque n’est pas plein, puis relancez la gravure."),
        },
      },
    },
    {
      id = "options", titre = "Si vous lancez Scriptorium avec des options",
      blocs = {
        tableau {
          ligne("web : aucun port libre de 8080 à 8099",
            "Tous les ports de 8080 à 8099 sont déjà utilisés par d’autres programmes.",
            "Fermez l’autre copie de Scriptorium ou passez " .. k("--port N") .. " à Scriptorium pour prendre un port libre (entre 1 et 65535)."),
          ligne("web : dossier de données absent : …",
            "Le dossier donné à " .. k("--donnees") .. " n’existe pas.",
            "Corrigez le chemin ou créez le dossier ; sans option, Scriptorium utilise " .. k("donnees/") .. " dans le dossier courant ou à côté du programme."),
          ligne("web : création impossible du dossier de données … : … (créez « donnees/ » dans le dossier courant ou passez --donnees DOSSIER)",
            "Le dossier du programme n’est pas modifiable (par exemple un dossier installé par Nix).",
            "Créez un dossier " .. k("donnees/") .. " dans le dossier courant, ou lancez avec " .. k("--donnees DOSSIER") .. "."),
          ligne("web : option inconnue : … (voir --help)",
            "Une option du lancement comporte une faute de frappe ou n’existe pas.",
            "Corrigez l’option, ou lancez " .. k("sh scriptorium.com web --help") .. " pour voir la liste."),
          ligne("web : --port attend un nombre de 1 à 65535",
            "La valeur de " .. k("--port") .. " n’est pas un nombre entre 1 et 65535.",
            "Donnez un nombre valide, par exemple " .. k("--port 8080") .. "."),
          ligne("web : --adresse attend une adresse IPv4",
            "La valeur de " .. k("--adresse") .. " n’est pas une adresse de la forme 127.0.0.1.",
            "Écrivez une adresse IPv4, ou ne mettez pas " .. k("--adresse") .. " pour rester sur l’ordinateur."),
          ligne("web : valeur manquante pour …",
            "Une option attend une valeur après elle (par exemple " .. k("--port") .. ").",
            "Ajoutez la valeur après l’option."),
        },
        h.p("Si Scriptorium a été ouvert aux autres ordinateurs, le bouton « Quitter » et les documents libres ne fonctionnent que sur l’ordinateur où il tourne : faites ces opérations depuis cet ordinateur."),
      },
    },
  }
end
