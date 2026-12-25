-- Guide : retrouver, copier et sauvegarder ses documents.

return function (c)
  local h, E = c.h, c.E
  local k = function (texte)
    return h.code(E(texte))
  end
  return {
    {
      id = "renommer", titre = "Renommer un document",
      blocs = {
        h.ol {
          c.etape("Sur l’accueil, sous le document à renommer, cliquez sur « Autres actions ».",
            "le menu s’ouvre avec le champ « Nouveau titre », puis les boutons « Renommer », « Dupliquer » et « Mettre à la corbeille »."),
          c.etape("Remplacez le texte du champ « Nouveau titre » par le nouveau nom, puis cliquez sur « Renommer ».",
            "la page d’accueil revient et le document porte son nouveau titre dans la liste."),
        },
        h.p("Le titre doit tenir sur une seule ligne et faire 100 caractères au plus. Le dossier interne du document ne change pas : seul le titre affiché change."),
        c.figure("ranger.webp", "Le menu « Autres actions » d’un document sur la page d’accueil."),
      },
    },
    {
      id = "dupliquer", titre = "Dupliquer un document",
      blocs = {
        h.ol {
          c.etape("Sur l’accueil, ouvrez « Autres actions » sous le document, puis cliquez sur « Dupliquer ».",
            "la page d’accueil revient avec un nouveau document dont le titre se termine par « (copie) »."),
        },
        h.p("La copie reprend le texte du document, ses fichiers joints et ses réglages. Pour un modele créé, elle reprend le texte modifié et les chants, sans le PDF, le journal ni le cache de gravure ; pour un modele en préparation, elle reprend ses choix. Elle ne reprend jamais le PDF déjà gravé : ouvrez la copie puis cliquez sur « Enregistrer et graver » pour obtenir son PDF."),
      },
    },
    {
      id = "corbeille", titre = "La corbeille et comment récupérer un document",
      blocs = {
        h.ol {
          c.etape("Sur l’accueil, ouvrez « Autres actions » sous le document, puis cliquez sur « Mettre à la corbeille ».",
            "une page « Mettre à la corbeille ? » demande confirmation, avec le bouton « Mettre à la corbeille » et le lien « Annuler »."),
          c.etape("Cliquez sur « Mettre à la corbeille ».",
            "la page d’accueil revient ; le document n’est plus dans la liste et un message indique qu’il a été mis à la corbeille, sans rien effacer."),
        },
        h.p("Rien n’est supprimé : le dossier du document est simplement déplacé dans le sous-dossier ",
          k("corbeille/") .. " du dossier de données. Son nom y est " .. k("<identifiant>-<date>-<heure>") .. "."),
        h.p("Pour récupérer un document jeté :"),
        h.ol {
          c.etape("Arrêtez Scriptorium avec « Quitter », ou ouvrez le dossier de données indiqué au lancement.",
            "vous voyez le dossier " .. k("corbeille/") .. " à côté de " .. k("documents/") .. "."),
          c.etape("Dans " .. k("corbeille/") .. ", renommez le dossier du document en retirant la date et l’heure finales, pour retrouver son identifiant d’origine.",
            "le nom redevient par exemple " .. k("vepres-de-noel") .. "."),
          c.etape("Déplacez ce dossier dans " .. k("documents/") .. ", puis relancez Scriptorium ou rechargez l’accueil.",
            "le document réapparaît dans la liste avec son titre."),
        },
        h.p({ class = "note", "Si une gravure est en cours pour ce document, la mise à la corbeille est refusée avec « Ce document est en cours de gravure : attendez qu’elle finisse ou arrêtez-la, puis recommencez. » Attendez la fin ou arrêtez la gravure, puis recommencez." }),
      },
    },
    {
      id = "fichiers", titre = "Où sont enregistrés les fichiers",
      blocs = {
        h.p("Scriptorium range tout dans un dossier de données. Au lancement, la ligne affichée dans le terminal indique son emplacement après ",
          k("données :") .. ". Sans option, c’est le dossier " .. k("donnees/") ..
          " du dossier courant s’il existe, sinon " .. k("donnees/") .. " à côté du programme (créé s’il manque). Si ce dossier n’est pas modifiable, créez " .. k("donnees/") ..
          " dans le dossier courant ou lancez Scriptorium avec " .. k("--donnees DOSSIER") .. "."),
        h.p("Dans ce dossier de données :"),
        h.ul {
          h.li { k("documents/") .. " contient un dossier par document, nommé par son identifiant (par exemple " .. k("vepres-de-noel") .. ")." },
          h.li { "Pour un document libre, le texte est dans " .. k("documents/<identifiant>/libre/document.sil") ..
            " et le PDF dans " .. k("documents/<identifiant>/libre/document.pdf") .. " à côté." },
          h.li { "Pour un modele créé, le livre est dans " .. k("documents/<identifiant>/livre/livre.sil") .. " (la liste des sections), les textes des sections, périodes et jours dans " .. k("livre/partes/") .. ", les chants dans " .. k("livre/gabc/") .. " et le PDF dans " .. k("documents/<identifiant>/livre/livre.pdf") .. ". Un modele en préparation n’a pas encore de texte." },
          h.li { k("corbeille/") .. " contient les documents mis à la corbeille." },
          h.li { k("cache/") .. ", " .. k("ordo/") .. ", " .. k("profils/") .. ", " .. k("ressources/") ..
            " et " .. k("polices/") .. " sont les données du modele et les polices ; elles ne sont pas modifiées par l’interface." },
        },
        h.p("Ne renommez pas vous-même les fichiers à l’intérieur d’un document : passez par l’interface (titre, ajout de fichiers) pour éviter de l’abîmer."),
      },
    },
    {
      id = "sauvegarde", titre = "Faire une copie de sauvegarde",
      blocs = {
        h.ol {
          c.etape("Cliquez sur « Quitter » dans Scriptorium, puis attendez que la page « Scriptorium est arrêté » s’affiche.",
            "plus aucune gravure n’écrit dans les dossiers."),
          c.etape("Copiez tout le dossier de données ( " .. k("donnees/") .. " ou celui désigné par " .. k("--donnees") ..
            " ) sur une clé USB ou un disque externe.",
            "la copie contient vos documents et la corbeille ; vous pouvez aussi ne copier que le sous-dossier " .. k("documents/") .. "."),
          c.etape("Pour restaurer, remettez le dossier copié au même endroit, puis relancez Scriptorium.",
            "tous vos documents réapparaissent sur la page d’accueil."),
        },
        h.p({ class = "note", "La copie du dossier de données suffit : les documents ne sont enregistrés nulle part ailleurs." }),
      },
    },
    {
      id = "versions", titre = "Revenir à une version précédente",
      blocs = {
        h.p("Sous le texte, ouvrez « Fichiers joints (N), versions précédentes, aide », puis cliquez sur « Versions précédentes »."),
        h.ol {
          c.etape("Choisissez une date dans la liste, de la plus récente à la plus ancienne.",
            "le texte de cette version s’affiche en lecture seule ; une légende au-dessus explique si les lignes sur fond coloré diffèrent du texte actuel, si cette version ne contient aucune ligne nouvelle ou si les textes sont identiques."),
          c.etape("Cliquez sur « Revenir à cette version ».",
            "le texte actuel est conservé à son tour comme version, puis le texte choisi redevient le texte du document. Le bouton n’est pas proposé quand la version est identique au texte actuel."),
        },
        h.p({ class = "note", "Une version est gardée avant chaque enregistrement qui remplace le texte par un texte différent : au plus une par tranche de 5 minutes, et les 30 plus récentes par fichier. Le rétablissement garde toujours le texte actuel, même s’il vient d’être enregistré. Ces versions ne sont ni gravées, ni copiées avec le document." }),
      },
    },
    {
      id = "police", titre = "Ajouter une police à un document",
      blocs = {
        h.p("Vous pouvez joindre un fichier de police " .. k(".otf") .. " ou " .. k(".ttf") .. " à un document libre ou à un modele créé, puis l’utiliser dans le texte."),
        h.ol {
          c.etape("Ouvrez le document, puis cliquez sur « Fichiers joints (N), versions précédentes, aide » sous le texte pour ouvrir le bloc.",
            "le bloc « Fichiers joints » apparaît."),
          c.etape("Dans « Ajouter un fichier », choisissez le fichier de police sur votre ordinateur, puis cliquez sur « Envoyer ».",
            "la page se recharge et le nom du fichier apparaît dans la liste des fichiers joints."),
          c.etape("Dans le texte, remplacez la ligne " .. k("\\font[family=Linux Libertine O,size=11pt,language=fr]") ..
            " par " .. k("\\font[family=Nom de la famille,size=11pt,language=fr]") ..
            ", en mettant le nom de famille de la police à la place de « Nom de la famille ».",
            "pour connaître ce nom exact, tapez " .. k("family=") .. " dans le texte puis appuyez sur Ctrl+Espace : la liste des polices disponibles s’ouvre, avec celles du dossier de données et vos polices jointes."),
          c.etape("Cliquez sur « Enregistrer et graver ».",
            "le texte est gravé avec la nouvelle police ; le fichier de police est copié dans le sous-dossier " .. k("fonts/") .. " du document au moment de la gravure."),
        },
        h.p("L’exemple ci-dessous change seulement la taille (14 points) ; remplacez de la même façon le nom de la famille par celui de votre police."),
        c.exemple("ranger-police"),
        h.p({ class = "note", "Seuls les fichiers " .. k(".otf") .. " et " .. k(".ttf") .. " sont copiés dans " .. k("fonts/") .. " ; le fichier doit être envoyé avec le nom de fichier autorisé (lettres, chiffres, point, tiret ou souligné, sans point initial ni « .. »)." }),
      },
    },
  }
end
