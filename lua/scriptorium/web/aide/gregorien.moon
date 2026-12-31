-- Guide : saisir un chant grégorien en GABC.

(c) ->
  h, E = c.h, c.E
  k = (texte) ->
    h.code(E(texte))
  ligne_neume = (nom, ecriture, id, description) ->
    e = c.ex.par_id[id]
    attributs = {}
    if nom == "Note liquescente"
      attributs.class = "nom-long"

    return h.tr({
      h.td(attributs, h.strong(E(nom))),
      h.td(k(ecriture)),
      h.td(c.img(e.image, e.alt)),
      h.td(E(description)),
    })

  hauteurs = {
    { "a", "la" }, { "b", "si" }, { "c", "do" }, { "d", "ré" },
    { "e", "mi" }, { "f", "fa" }, { "g", "sol" }, { "h", "la" },
    { "i", "si" }, { "j", "do" }, { "k", "ré" }, { "l", "mi" }, { "m", "fa" },
  }
  lettres_hauteurs,notes_hauteurs = {}, {}
  for _, ligne in ipairs(hauteurs)
    lettres_hauteurs[#lettres_hauteurs + 1] = h.th({ scope: "col" }, E(ligne[1]))
    notes_hauteurs[#notes_hauteurs + 1] = h.td(E(ligne[2]))

  return {
    {
      id: "principe", titre: "Le principe du GABC",
      blocs: {
        h.p("Un chant grégorien s’écrit avec un texte et des notes en lettres, dans un bloc créé par le bouton « Grégorien (gabc) » de la barre. Le bouton ajoute la ligne " ..
          k("\\use[module=packages.gabc]") .. " en tête du document si elle manque, puis ouvre le bloc par " ..
          k("\\begin[initial=none]{gabc}") .. " et le ferme par " .. k("\\end{gabc}") .. "."),
        h.p("À l’intérieur de ce bloc, chaque syllabe du texte est suivie immédiatement de ses notes entre parenthèses : " ..
          k("Al(g)") .. " place la syllabe « Al » sur la hauteur g. Écrivez les syllabes d’un même mot sans espace entre elles ; un espace sépare deux mots. Le texte placé avant les parenthèses est ce qui est imprimé sous la portée."),
        h.p("L’option " .. k("initial=none") .. " supprime la grande lettrine au début du chant. Le bloc se termine par " ..
          k("\\end{gabc}") .. "."),
      },
    },
    {
      id: "cle", titre: "La clé",
      blocs: {
        h.p("Au début du chant, une clé entre parenthèses indique comment lire les lettres : " ..
          k("(c4)") .. " est une clé de do placée sur la quatrième ligne de la portée. " ..
          k("(c3)") .. " la place sur la troisième ligne, et " .. k("(f3)") ..
          " est une clé de fa sur la troisième ligne."),
        h.p("La lettre de note désigne une place sur la portée, pas une note absolue : dans la clé " ..
          k("(c4)") .. ", la lettre " .. k("j") .. " est un do sur la quatrième ligne ; avec une autre clé, la même lettre donne une autre note. La plupart des chants de ce guide commencent par " ..
          k("(c4)") .. "."),
        c.exemple("gabc-cle"),
      },
    },
    {
      id: "hauteurs", titre: "Les hauteurs a à m",
      blocs: {
        h.p("Les notes s’écrivent avec les lettres de " .. k("a") .. " à " .. k("m") ..
          ". " .. k("a") .. " est la plus basse et " .. k("m") .. " la plus haute ; chaque lettre monte d’un cran sur la portée. En clé " ..
          k("(c4)") .. ", elles valent :"),
        h.div({ class: "table-defilement" },
          h.table({ class: "aide-hauteurs" },
            h.tbody(
              h.tr(lettres_hauteurs),
              h.tr(notes_hauteurs)))),
        h.p("Pour écrire une note, mettez sa lettre entre parenthèses après la syllabe : " ..
          k("(g)") .. " pour la hauteur g, " .. k("(h)") .. " pour la hauteur h. Plusieurs lettres dans les mêmes parenthèses forment un neume."),
        c.exemple("gabc-hauteurs"),
      },
    },
    {
      id: "neumes", titre: "Les neumes courants",
      blocs: {
        h.p("Un neume est un groupe de notes chantées sur une même syllabe. Voici les plus fréquents ; la lettre de gauche est la première note chantée."),
        h.div({ class: "table-defilement" },
          h.table({ class: "aide-neumes" },
            h.thead(h.tr({
              h.th({ scope: "col" }, "Nom"),
              h.th({ scope: "col" }, "Écriture"),
              h.th({ scope: "col" }, "Image"),
              h.th({ scope: "col" }, "Description"),
            })),
            h.tbody({
              ligne_neume("Punctum", "(g)", "gabc-punctum",
                "Une seule note carrée."),
              ligne_neume("Podatus", "(gh)", "gabc-podatus",
                "Deux notes qui montent : la première est plus basse, la seconde plus haute."),
              ligne_neume("Clivis", "(hg)", "gabc-clivis",
                "Deux notes qui descendent : la première est plus haute, la seconde plus basse."),
              ligne_neume("Torculus", "(ghg)", "gabc-torculus",
                "Trois notes : monter puis redescendre."),
              ligne_neume("Porrectus", "(hgh)", "gabc-porrectus",
                "Trois notes : descendre puis remonter."),
              ligne_neume("Scandicus", "(ghi)", "gabc-scandicus",
                "Trois notes qui montent l’une après l’autre."),
              ligne_neume("Quilisma", "(gwh)", "gabc-quilisma",
                "Note ondulée (w) suivie de la note plus haute."),
              ligne_neume("Note liquescente", "(hg~)", "gabc-liquescent",
                "Seule la dernière note est réduite, pour adoucir le passage entre deux consonnes ou une diphtongue."),
            }))),
      },
    },
    {
      id: "barres", titre: "Les barres",
      blocs: {
        h.p("Les barres séparent les phrases du chant. Elles s’écrivent dans leurs propres parenthèses, entre deux mots :"),
        h.ul {
          h.li(k("(,)") .. " : quart de barre."),
          h.li(k("(;)") .. " : demi-barre."),
          h.li(k("(:)") .. " : grande barre."),
          h.li(k("(::)") .. " : double barre, qui termine le chant."),
        },
        h.p("La ponctuation reste attachée au mot et ne trace pas de barre : « meam. » garde son point sans barre. Écrivez la barre dans ses propres parenthèses, entre deux syllabes ou deux mots : " ..
          k("(,)") .. ", " .. k("(;)") .. ", " .. k("(:)") .. " ou " .. k("(::)") .. "."),
        c.exemple("gabc-barres"),
      },
    },
    {
      id: "point-episeme", titre: "Le point et l’épisème",
      blocs: {
        h.p("Le point " .. k(".") .. " placé après une note l’allonge (point d’augmentation) : " ..
          k("(g.)") .. " est un punctum de hauteur g avec un point."),
        h.p("L’épisème " .. k("_") .. " placé après une note trace un petit trait horizontal au-dessus d’elle : " ..
          k("(h_)") .. ". Pour le placer en dessous, écrivez " .. k("_0") .. " après la note."),
        c.exemple("gabc-point-episeme"),
      },
    },
    {
      id: "bemol", titre: "Le bémol",
      blocs: {
        h.p("En clé " .. k("(c4)") .. ", un bémol se place sur le si, c’est-à-dire la hauteur " .. k("i") ..
          ". Écrivez " .. k("ix") .. " avant la note " .. k("i") .. " : dans " .. k("(ixi)") ..
          ", le bémol précède la note si. Le bémol s’écrit donc avant la note qu’il modifie."),
        c.exemple("gabc-bemol"),
      },
    },
    {
      id: "texte", titre: "Le texte sous la portée",
      blocs: {
        h.p("Écrivez le texte juste avant les parenthèses de ses notes. Séparez les syllabes d’un même mot sans espace ; mettez un espace entre deux mots. La ponctuation reste attachée au mot : " ..
          k("Lau(g)dá(h)te(hg) Dó(g)mi(h)num.(g)") .. "."),
        h.p("Le graveur place le texte sous les notes et ajoute les traits d’union seulement si l’espace entre syllabes le demande. Les accents et les lettres latines sont acceptés."),
        c.exemple("gabc-texte"),
      },
    },
    {
      id: "erreurs", titre: "Erreurs habituelles",
      blocs: {
        h.ul {
          h.li("Oubli de " .. k("\\use[module=packages.gabc]") ..
            " : le message dit " ..
            k("Commande inconnue : « \\gabc ». Ajoutez « \\use[module=packages.gabc] » en tête du document.") ..
            " Utilisez le bouton « Grégorien (gabc) », qui l’ajoute."),
          h.li("Oubli de " .. k("\\end{gabc}") .. " : le message dit " ..
            k("Un « \\begin » n'a pas son « \\end », ou une accolade « } » est en trop.") ..
            " Ajoutez la ligne " .. k("\\end{gabc}") .. " après les notes."),
          h.li("Une parenthèse ou une accolade mal fermée : le message dit " ..
            k("Une accolade « { » n'est pas fermée.") .. " ou " ..
            k("Le texte ne peut pas être lu : vérifiez les accolades et les « \\end ».") ..
            " Comptez les parenthèses autour des notes et les accolades des commandes."),
          h.li("Un groupe de notes mal formé : le message commence par " ..
            k("Erreur dans un chant grégorien : …") ..
            ". Vérifiez que chaque syllabe a ses notes entre parenthèses, avec des lettres de " ..
            k("a") .. " à " .. k("m") .. " et les signes autorisés (" .. k(",") .. " " ..
            k(";") .. " " .. k(":") .. " " .. k("w") .. " " .. k("~") .. " " ..
            k(".") .. " " .. k("_") .. ")."),
          h.li("Une note ou une barre saisie hors des parenthèses reste du texte : elle s’imprime sous la portée au lieu d’être gravée."),
        },
        h.p("Après une erreur, le message s’affiche dans la page ; « Aller à la ligne N » place le curseur sur la ligne à corriger. La page " ..
          h.a({ href: c.lien_page("problemes") }, "Quand quelque chose ne va pas") ..
          " reprend les messages fréquents."),
      },
    },
    {
      id: "complet", titre: "Un exemple complet expliqué mot à mot",
      blocs: {
        h.p("Voici un chant très court, gravé ci-dessous :"),
        c.exemple("gabc-complet"),
        h.ul {
          h.li(k("\\begin[initial=none]{gabc}") .. " : ouvre le bloc du chant, sans lettrine."),
          h.li(k("(c4)") .. " : clé de do sur la quatrième ligne."),
          h.li(k("Al(gh)") .. " : la syllabe « Al » est posée sur un podatus, hauteurs g puis h (deux notes qui montent)."),
          h.li(k("le(hg)") .. " : la syllabe « le » est posée sur une clivis, hauteurs h puis g (deux notes qui descendent)."),
          h.li(k("lú(h)") .. " : la syllabe « lú » est posée sur un punctum de hauteur h."),
          h.li(k("ia.(g.)") .. " : la syllabe « ia. » est posée sur un punctum de hauteur g avec un point d’augmentation."),
          h.li(k("(::)") .. " : double barre de fin."),
          h.li(k("\\end{gabc}") .. " : ferme le bloc du chant."),
        },
        h.p("Le texte imprimé sous la portée est « Alle-lú-ia. » : « Al », « le », « lú » et « ia. » forment un même mot, sans espace entre eux."),
      },
    },
    {
      id: "gregobase", titre: "Où trouver d’autres chants",
      blocs: {
        h.p("Le site GregoBase (" ..
          h.a({ href: "https://gregobase.selapa.net", target: "_blank", rel: "noopener" },
            "gregobase.selapa.net") ..
          ") offre beaucoup de chants déjà saisis en GABC. Vous pouvez copier le code d’un chant et le coller dans votre document à la place de l’exemple, en gardant la partie qui commence par la clé, comme " ..
          k("(c4)") .. " ou " .. k("(c3)") .. "."),
        h.p("Quand vous modifiez un chant, vous pouvez aussi indiquer son numéro GregoBase (le nombre dans l’adresse du chant sur le site) puis cliquer sur « Récupérer depuis GregoBase ». Le texte reçu remplace celui de l’éditeur, sans être enregistré : relisez-le, puis enregistrez si cela vous convient (Ctrl+Z annule)."),
        h.p("Le bouton " .. k("🔄") .. " « Actualiser les GABC depuis GregoBase », dans la barre d’un document ou d’une partie, compare vos chants à l’export de GregoBase (celui de la nuit précédente). Vous choisissez ensuite les chants à enregistrer ; l’ancienne version de chacun est conservée. Pour l’état immédiat d’un seul chant, utilisez « Récupérer depuis GregoBase » dans son éditeur."),
      },
    },
  }
