-- Guide : saisir un chant grégorien en GABC.

return function (c)
  local h, E = c.h, c.E
  local k = function (texte)
    return h.code(E(texte))
  end
  return {
    {
      id = "principe", titre = "Le principe du GABC",
      blocs = {
        h.p("Un chant grégorien s’écrit avec un texte et des notes en lettres, dans un bloc créé par le bouton « Chant » de la barre. Le bouton ajoute la ligne ",
          k("\\use[module=packages.gabc]") .. " en tête du document si elle manque, puis ouvre le bloc par ",
          k("\\begin[initial=none]{gabc}") .. " et le ferme par " .. k("\\end{gabc}") .. "."),
        h.p("À l’intérieur de ce bloc, chaque syllabe du texte est suivie immédiatement de ses notes entre parenthèses : ",
          k("Al(g)") .. " place la syllabe « Al » sur la note g. Écrivez les syllabes d’un même mot sans espace entre elles ; un espace sépare deux mots. Le texte entre les parenthèses contient les notes ; le texte placé avant les parenthèses est ce qui est imprimé sous la portée."),
        h.p("L’option " .. k("initial=none") .. " supprime la grande lettrine au début du chant. Le bloc se termine par ",
          k("\\end{gabc}") .. "."),
        c.exemple("gabc-cle"),
      },
    },
    {
      id = "cle", titre = "La clé",
      blocs = {
        h.p("Au début du chant, une clé entre parenthèses indique comment lire les lettres : ",
          k("(c4)") .. " est une clé de do placée sur la quatrième ligne de la portée. ",
          k("(c3)") .. " la place sur la troisième ligne, et " .. k("(f3)") ..
          " est une clé de fa sur la troisième ligne. La même lettre de note ne tombe donc pas à la même hauteur si la clé change."),
        h.p("La plupart des chants de ce guide commencent par " .. k("(c4)") .. "."),
      },
    },
    {
      id = "hauteurs", titre = "Les hauteurs a à m",
      blocs = {
        h.p("Les notes s’écrivent avec les lettres de " .. k("a") .. " à " .. k("m") ..
          ". " .. k("a") .. " est la note la plus basse et " .. k("m") .. " la plus haute ; chaque lettre monte d’un cran sur la portée."),
        h.p("Pour écrire une note, mettez sa lettre entre parenthèses après la syllabe : ",
          k("(g)") .. " pour la hauteur g, " .. k("(h)") .. " pour la hauteur h, etc. Plusieurs lettres dans les mêmes parenthèses forment un neume (voir plus bas)."),
        c.exemple("gabc-hauteurs"),
      },
    },
    {
      id = "neumes", titre = "Les neumes courants",
      blocs = {
        h.p("Un neume est un groupe de notes qui se lit d’un seul souffle sur une même syllabe. Voici les plus fréquents ; pour chacun, la lettre de gauche est la première note chantée."),
      },
      sous = {
        {
          id = "punctum", titre = "Punctum",
          blocs = {
            h.p("Une seule note carrée : " .. k("(g)") .. "."),
            c.exemple("gabc-punctum"),
          },
        },
        {
          id = "podatus", titre = "Podatus",
          blocs = {
            h.p("Deux notes qui montent : la première est plus basse, la seconde plus haute, par exemple ",
              k("(gh)") .. "."),
            c.exemple("gabc-podatus"),
          },
        },
        {
          id = "clivis", titre = "Clivis",
          blocs = {
            h.p("Deux notes qui descendent : la première est plus haute, la seconde plus basse, par exemple ",
              k("(hg)") .. "."),
            c.exemple("gabc-clivis"),
          },
        },
        {
          id = "torculus", titre = "Torculus",
          blocs = {
            h.p("Trois notes qui montent puis redescendent : " .. k("(ghg)") .. " par exemple."),
            c.exemple("gabc-torculus"),
          },
        },
        {
          id = "porrectus", titre = "Porrectus",
          blocs = {
            h.p("Trois notes qui descendent puis remontent : " .. k("(hgh)") .. " par exemple."),
            c.exemple("gabc-porrectus"),
          },
        },
        {
          id = "scandicus", titre = "Scandicus",
          blocs = {
            h.p("Trois notes qui montent l’une après l’autre : " .. k("(ghi)") .. " par exemple."),
            c.exemple("gabc-scandicus"),
          },
        },
        {
          id = "quilisma", titre = "Quilisma",
          blocs = {
            h.p("La lettre " .. k("w") .. " placée après la hauteur transforme la note en quilisma, une note ondulée. Elle est suivie de la note plus haute : ",
              k("(gwh)") .. " est un quilisma sur g suivi de h."),
            c.exemple("gabc-quilisma"),
          },
        },
        {
          id = "liquescent", titre = "Liquescente",
          blocs = {
            h.p("Le signe " .. k("~") .. " placé après une note la rend liquescente : la note est plus petite et se termine en pointe, pour les fins de mots ou les diphtongues. Exemple : ",
              k("(h~g~)") .. " pour une clivis liquescente."),
            c.exemple("gabc-liquescent"),
          },
        },
      },
    },
    {
      id = "barres", titre = "Les barres",
      blocs = {
        h.p("Les barres séparent les phrases du chant :"),
        h.ul {
          h.li { k(",") .. " : petite barre, appelée barre de quart." },
          h.li { k(";") .. " : demi-barre." },
          h.li { k(":") .. " : barre pleine." },
          h.li { k("::") .. " : double barre, qui termine le chant." },
        },
        h.p("Écrivez la barre dans les parenthèses après la dernière note de la syllabe, ou dans des parenthèses vides ",
          k("(::)") .. " à la fin."),
        c.exemple("gabc-barres"),
      },
    },
    {
      id = "point-episeme", titre = "Le point et l’épisème",
      blocs = {
        h.p("Le point " .. k(".") .. " placé après une note l’allonge (point d’augmentation) : ",
          k("(g.)") .. " est un punctum avec un point."),
        h.p("L’épisème " .. k("_") .. " placé après une note trace un petit trait horizontal au-dessus d’elle : ",
          k("(h_)") .. ". Pour le placer en dessous, écrivez " .. k("_0") .. " après la note."),
        c.exemple("gabc-point-episeme"),
      },
    },
    {
      id = "bemol", titre = "Le bémol",
      blocs = {
        h.p("Pour un bémol, ajoutez " .. k("x") .. " à la hauteur où il doit se placer. Par exemple ",
          k("fx") .. " place un bémol au niveau du fa (hauteur f) ; dans " .. k("(fxf)") ..
          ", le bémol précède la note fa."),
        c.exemple("gabc-bemol"),
      },
    },
    {
      id = "texte", titre = "Le texte sous la portée",
      blocs = {
        h.p("Écrivez le texte juste avant les parenthèses de ses notes. Séparez les syllabes d’un même mot sans espace ; mettez un espace entre deux mots. La ponctuation reste attachée au mot : ",
          k("Lau(dá)te(hg) Dó(g)mi(h)num.(g)") .. "."),
        h.p("Le graveur place les traits d’union entre les syllabes d’un mot et aligne le texte sous les notes. Les accents et les lettres latines sont acceptés."),
        c.exemple("gabc-texte"),
      },
    },
    {
      id = "erreurs", titre = "Erreurs habituelles",
      blocs = {
        h.ul {
          h.li { "Oubli de " .. k("\\use[module=packages.gabc]") ..
            " : le message dit « Commande inconnue : « \\gabc ». Ajoutez « \\use[module=packages.gabc] » en tête du document. » Utilisez le bouton « Chant », qui l’ajoute." },
          h.li { "Oubli de " .. k("\\end{gabc}") ..
            " : le message dit « Un « \\begin » n'a pas son « \\end », ou une accolade « } » est en trop. ». Ajoutez la ligne " .. k("\\end{gabc}") .. " après les notes." },
          h.li { "Une parenthèse ou une accolade mal fermée : le message dit « Une accolade « { » n'est pas fermée. » ou « Le texte ne peut pas être lu : vérifiez les accolades et les « \\end ». ». Comptez les parenthèses autour des notes et les accolades des commandes." },
          h.li { "Un groupe de notes mal formé : le message commence par « Erreur dans un chant grégorien : … ». Vérifiez que chaque syllabe a ses notes entre parenthèses, avec des lettres de " .. k("a") .. " à " .. k("m") .. " et les signes autorisés (" .. k(",") .. " " .. k(";") .. " " .. k(":") .. " " .. k("w") .. " " .. k("~") .. " " .. k(".") .. " " .. k("_") .. ")." },
          h.li { "Une note ou une barre saisie hors des parenthèses reste du texte : elle s’imprime sous la portée au lieu d’être gravée." },
        },
        h.p("Après une erreur, le message s’affiche dans la page ; « Aller à la ligne N » place le curseur sur la ligne à corriger. La page ",
          h.a({ href = c.lien_page("problemes") }, "Quand quelque chose ne va pas"), " reprend les messages fréquents."),
      },
    },
    {
      id = "complet", titre = "Un exemple complet expliqué mot à mot",
      blocs = {
        h.p("Voici un chant très court, gravé ci-dessous :"),
        c.exemple("gabc-complet"),
        h.ul {
          h.li { k("\\begin[initial=none]{gabc}") .. " : ouvre le bloc du chant, sans lettrine." },
          h.li { k("(c4)") .. " : clé de do sur la quatrième ligne." },
          h.li { k("Al(gh)") .. " : la syllabe « Al » est posée sur un podatus, g puis h (deux notes qui montent)." },
          h.li { k("le(hg)") .. " : la syllabe « le » est posée sur une clivis, h puis g (deux notes qui descendent)." },
          h.li { k("lú(h)") .. " : la syllabe « lú » est posée sur un punctum h." },
          h.li { k("ia.(g.)") .. " : la syllabe « ia. » est posée sur un punctum g avec un point d’augmentation." },
          h.li { k("(::)") .. " : double barre de fin." },
          h.li { k("\\end{gabc}") .. " : ferme le bloc du chant." },
        },
        h.p("Le texte imprimé sous la portée est « Alle-lú-ia. » : « Al », « le », « lú » et « ia. » forment un même mot, sans espace entre eux, et le graveur ajoute les traits d’union."),
      },
    },
    {
      id = "gregobase", titre = "Où trouver d’autres chants",
      blocs = {
        h.p("Le site GregoBase (", h.a({ href = "https://gregobase.selapa.net", target = "_blank",
          rel = "noopener" }, "gregobase.selapa.net"), ") offre beaucoup de chants déjà saisis en GABC. Vous pouvez copier le code d’un chant et le coller dans votre document à la place de l’exemple, en gardant la partie qui commence par la clé, comme ",
          k("(c4)") .. " ou " .. k("(c3)") .. "."),
      },
    },
  }
end
