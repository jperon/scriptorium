-- Modèles proposés à la création d'un document. Les textes latins suivent
-- l'orthographe du missel de 1962. Les chants viennent du cache de scriptorium
-- (GregoBase, Scriptorium Romanum 1961) : Allelúia n° 378, Kýrie XVIII n° 2522,
-- Agnus XVIII n° 2412 ; la mélodie de la partition est un exercice.

local PREAMBULE = [=[
\begin[papersize=a5,class=plain]{document}
\use[module=packages.gabc]
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]
]=]

local function document (corps, preambule)
  return PREAMBULE .. (preambule or "") .. "\n" .. corps .. "\\end{document}\n"
end

local VIDE = document([=[
% Remplacez le titre entre les accolades.
\center{\font[size=16pt,weight=700]{Titre}}
\medskip

% Écrivez votre texte ici ; une ligne vide commence un nouveau paragraphe.
Votre texte.
]=])

local CHANTS = document([=[
% Le titre de la feuille.
\center{\font[size=16pt,weight=700]{Feuille de chants}}
\medskip

% Un chant grégorien : remplacez les lignes entre \begin et \end.
\begin[initial=none]{gabc}
(c4) Al(e)le(gg/higg'g/h_g)lú(gg/hig)ia.(ggh//gjh/ihhg.) (::)
\end{gabc}
\medskip

% Un refrain ou un texte à lire ensemble.
\strong{℟.} Louez le Seigneur, tous les peuples.
\medskip

% Une traduction, en italique.
\em{Allelúia : louez Dieu.}
]=])

local PARTITION = document([=[
% Le titre du morceau.
\center{\font[size=16pt,weight=700]{Mon chant}}
\medskip

% La mélodie (notes anglaises : c = do, d = ré…) puis ses paroles, une
% syllabe par note, « -- » entre les syllabes d'un mot.
\begin[type=lilypond]{raw}
<<
  \new Voice = "chant" \relative c' { \time 4/4 c4 d e f | g2 g | a4 a f a | g1 \bar "|." }
  \new Lyrics \lyricsto "chant" { Chan -- tons tous en -- sem -- ble, chan -- tons a -- vec joie. }
>>
\end{raw}
]=], "\\use[module=packages.lilypond]\n")

local MESSE = document([=[
% Le titre : remplacez la fête et la date.
\center{\font[size=16pt,weight=700]{Messe du dimanche}}
\medskip

\strong{Entrée}

% Une rubrique, en rouge.
\color[color=red]{Tous se lèvent.}
\medskip

% Le texte de cette partie.
In nómine Patris, et Fílii, et Spíritus Sancti. Amen.
\bigskip

\strong{Kýrie}
\medskip

\begin[initial=none]{gabc}
(c3) Ký(hhg)ri(fg)e(f') *() e(e)lé(f_)i(g)son.(g.) <i>iij.</i>(::)
Chri(i)ste(ij) e(ih)lé(i')i(i)son.(g.) <i>iij.</i>(::)
Ký(hhg)ri(fg)e(f') e(e)lé(f_)i(g)son.(g.) <i>ij.</i>(::)
Ký(g!hwi)ri(fg)e(fe) *() e(ih/ijIH)lé(i')i(i)son.(g.) (::)
\end{gabc}
\bigskip

\strong{Agnus Dei}

\color[color=red]{À genoux.}
\medskip

\begin[initial=none]{gabc}
(c4) A(g')gnus(g) De(gh)i,(h.) *(,) qui(h') tol(h)lis(h') pec(g)cá(h)ta(f') mun(g)di :(h.) (,) mi(g')se(h)ré(i')re(g) no(hg)bis.(g.) (::)
A(g')gnus(g) De(gh)i,(h.) *(,) qui(h') tol(h)lis(h') pec(g)cá(h)ta(f') mun(g)di :(h.) (,) do(g')na(h) no(i')bis(g) pa(hg)cem.(g.) (::)
\end{gabc}
]=], "\\use[module=packages.color]\n")

-- Modèle des anciennes demandes sans choix de modèle.
local EXEMPLE = [=[\begin[papersize=a5,class=plain]{document}
\use[module=packages.gabc]
\use[module=packages.lilypond]
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]

\center{\font[size=16pt,weight=700]{Document libre}}
\medskip

Ceci est un paragraphe de texte. Remplacez-le par votre contenu.
\bigskip

\begin[renderer=direct,initial=none]{gabc}
(c4) Al(g)le(gh)lú(hg)ia.(g) (,) Dó(hi)mi(hg)ne(fg) ex(hg)áu(gf)di(fe) o(f)ra(g)ti(gh)ó(hg)nem(fe) me.(e) (::)
\end{gabc}
\bigskip

\begin[type=lilypond]{raw}
\relative c' { c4 d e f g a b c }
\end{raw}
\bigskip

Fin du document.
\end{document}
]=]

local M = { exemple = EXEMPLE }

M.liste = {
  { id = "vide", genre = "libre", nom = "Page blanche",
    explication = "Un titre et un paragraphe.", source = VIDE },
  { id = "chants", genre = "libre", nom = "Feuille de chants",
    explication = "Un titre, un chant grégorien, un refrain et une traduction.", source = CHANTS },
  { id = "partition", genre = "libre", nom = "Partition",
    explication = "Une mélodie en notation moderne, avec ses paroles.", source = PARTITION },
  { id = "messe", genre = "libre", nom = "Feuille de messe",
    explication = "Parties de la messe, rubriques en rouge, deux chants grégoriens.", source = MESSE },
  { id = "modele-jours", genre = "modele", mode = "jours", nom = "Modele : quelques jours",
    explication = "Les chants des messes que vous choisissez." },
  { id = "modele-periodes", genre = "modele", mode = "periodes", nom = "Modele : une période",
    explication = "Les chants de l’Avent, du Carême, du Temps pascal…" },
  { id = "modele-livre", genre = "modele", mode = "sections", nom = "Modele : livre entier",
    explication = "Tout le modele ; la composition dure longtemps." },
}

-- Les caractères que SILE prendrait pour de la syntaxe sont précédés d'une
-- barre oblique inverse, qui les fait afficher tels quels.
local function echapper_titre (titre)
  return (titre:gsub("[\\{}%%]", "\\%0"))
end

-- Remplace dans le source le titre du modèle (la première ligne centrée en
-- gras) par le titre choisi, échappé pour SILE.
function M.avec_titre (source, titre)
  local echappe = echapper_titre(titre)
  local remplace = false
  local resultat = source:gsub("(\\center{\\font%[size=16pt,weight=700%]{)(.-)(}})", function (avant, contenu, apres)
    if remplace then
      return avant .. contenu .. apres
    end
    remplace = true
    return avant .. echappe .. apres
  end, 1)
  return resultat
end

function M.trouver (id)
  for _, modele in ipairs(M.liste) do
    if modele.id == id then
      return modele
    end
  end
end

return M
