-- Exemples de source du guide d'aide : table unique, lue par les pages du
-- guide, par le test web et par le script de captures. Aucun exemple n'est
-- recopié ailleurs.

local M = {}

local function source_document (corps, modules, options)
  options = options or {}
  local lignes = {
    "\\begin[papersize=" .. (options.papersize or "a5") .. ",class=plain]{document}",
  }
  for _, module in ipairs(modules or {}) do
    lignes[#lignes + 1] = "\\use[module=packages." .. module .. "]"
  end
  lignes[#lignes + 1] = "\\nofolios"
  lignes[#lignes + 1] = "\\font[family=Linux Libertine O,size="
    .. (options.taille or "11pt") .. ",language=fr]"
  lignes[#lignes + 1] = ""
  lignes[#lignes + 1] = corps
  lignes[#lignes + 1] = "\\end{document}"
  lignes[#lignes + 1] = ""
  return table.concat(lignes, "\n")
end

local function exemple (id, corps, affiche, modules, image, alt, extras)
  local source = source_document(corps, modules, extras and extras.options or nil)
  local e = {
    id = id,
    source = source,
    affiche = affiche or ((extras and extras.affiche_source) and source or corps),
    image = image,
    alt = alt,
  }
  for cle, valeur in pairs(extras or {}) do
    if cle ~= "options" and cle ~= "affiche_source" then
      e[cle] = valeur
    end
  end
  return e
end

local function gabc (id, code, image, alt, largeur)
  local options = ",width=" .. (largeur or "3cm")
  local corps = "\\begin[initial=none" .. options .. "]{gabc}\n" .. code .. "\n\\end{gabc}"
  return exemple(id, corps, code, { "gabc" }, image, alt)
end

local liste = {
  -- Ecrire et mettre en forme.
  exemple("ecrire-paragraphes", [[
Premier paragraphe.

Deuxième paragraphe.
]], nil, { "gabc" }, "ecrire-paragraphes.webp",
    "Deux paragraphes séparés par une ligne vide, chacun avec un alinéa"),

  exemple("ecrire-titre", [[
\center{\font[size=16pt,weight=700]{Mon titre}}
]], nil, { "gabc" }, "ecrire-titre.webp",
    "Titre centré, en gras et plus grand que le texte"),

  exemple("ecrire-gras", [[
Voici un texte normal et \strong{un passage en gras}.
]], nil, { "gabc" }, "ecrire-gras.webp",
    "Une phrase dont quelques mots sont en gras"),

  exemple("ecrire-italique", [[
Voici un texte normal et \em{un passage en italique}.
]], nil, { "gabc" }, "ecrire-italique.webp",
    "Une phrase dont quelques mots sont en italique"),

  exemple("ecrire-rouge", [[
Voici un texte normal et \color[color=red]{un passage en rouge}.
]], nil, { "gabc", "color" }, "ecrire-rouge.webp",
    "Une phrase dont quelques mots sont imprimés en rouge"),

  exemple("ecrire-saut", [[
Première page
\supereject
Deuxième page
]], [[
\font[family=Linux Libertine O,size=24pt,language=fr]

Première page
\supereject
Deuxième page
]], { "gabc" }, "ecrire-saut.webp",
    "Deux pages encadrées côte à côte : « Première page » et « Deuxième page »",
    { mode = "deux-pages", options = { taille = "24pt" } }),

  exemple("ecrire-image", [[
Image jointe :

\bigskip
\img[src=mon-image.png,width=50%fw]
]], nil, { "gabc", "image" }, "ecrire-image.webp",
    "Une image jointe insérée au milieu du texte", { fichier = "mon-image.png" }),

  exemple("ecrire-signes", [[
Signes : \\ \{ \} \%
% Ce commentaire n'apparaît pas dans le PDF.
]], nil, { "gabc" }, "ecrire-signes.webp",
    "La ligne « Signes : \\ { } % » s'affiche telle quelle ; le commentaire est ignoré"),

  exemple("ecrire-taille-11", [[
Taille du texte
]], [[
\font[family=Linux Libertine O,size=11pt,language=fr]

Taille du texte
]], {}, "ecrire-taille-11.webp",
    "La phrase « Taille du texte » en 11 points",
    { options = { taille = "11pt" } }),

  exemple("ecrire-taille-14", [[
Taille du texte
]], [[
\font[family=Linux Libertine O,size=14pt,language=fr]

Taille du texte
]], {}, "ecrire-taille-14.webp",
    "La phrase « Taille du texte » en 14 points",
    { options = { taille = "14pt" } }),

  -- Chant grégorien.
  gabc("gabc-cle", "(c4) Dó(g)mi(h)ne.(g) (::)", "gabc-cle.webp",
    "Portée commençant par la clé de do sur la quatrième ligne, notée (c4)", "3.2cm"),

  gabc("gabc-hauteurs", "(c4) a(a) b(b) c(c) d(d) e(e) f(f) g(g) h(h) i(i) j(j) k(k) l(l) m(m) (::)",
    "gabc-hauteurs.webp",
    "Les hauteurs a à m en notes montantes sur la portée, avec leur lettre sous chaque note", "6.2cm,orthography=original"),

  gabc("gabc-punctum", "(c4) Punctum(g) (::)", "gabc-punctum.webp",
    "Un punctum : une seule note carrée"),

  gabc("gabc-podatus", "(c4) Podatus(gh) (::)", "gabc-podatus.webp",
    "Un podatus : deux notes, la seconde plus haut que la première"),

  gabc("gabc-clivis", "(c4) Clivis(hg) (::)", "gabc-clivis.webp",
    "Une clivis : deux notes, la seconde plus bas que la première"),

  gabc("gabc-torculus", "(c4) Torculus(ghg) (::)", "gabc-torculus.webp",
    "Un torculus : trois notes, monter puis redescendre"),

  gabc("gabc-porrectus", "(c4) Porrectus(hgh) (::)", "gabc-porrectus.webp",
    "Un porrectus : trois notes, descendre puis remonter"),

  gabc("gabc-scandicus", "(c4) Scandicus(ghi) (::)", "gabc-scandicus.webp",
    "Un scandicus : trois notes montantes"),

  gabc("gabc-quilisma", "(c4) Quilisma(gwh) (::)", "gabc-quilisma.webp",
    "Un quilisma : la note ondulée suivie de la note plus haute"),

  gabc("gabc-liquescent", "(c4) Liquescens(hg~) (::)", "gabc-liquescent.webp",
    "Une note liquescente : clivis dont seule la dernière note est réduite", "2.8cm"),

  gabc("gabc-barres", "(c4) Dó(g)mi(h)ne(g) (,) ex(h)áu(g)di(f) (;) o(f)ra(g)ti(h)ó(g)nem(f) (:) me(g)am.(g) (::)",
    "gabc-barres.webp",
    "Une ligne de chant avec un quart de barre, une demi-barre, une grande barre et une double barre", "8.6cm"),

  gabc("gabc-point-episeme", "(c4) Dó(g.)mi(h_)ne.(g) (::)", "gabc-point-episeme.webp",
    "Un point après la hauteur g, puis un trait horizontal (épisème) au-dessus de la hauteur h", "3.4cm"),

  gabc("gabc-bemol", "(c4) Al(g)le(ixi)lú(h)ia.(g) (::)", "gabc-bemol.webp",
    "Un bémol placé devant la note si (hauteur i), puis la note si", "4cm"),

  gabc("gabc-texte", "(c4) Lau(g)dá(h)te(hg) Dó(g)mi(h)num.(g) (::)", "gabc-texte.webp",
    "Le texte est placé sous les notes ; les traits d'union n'apparaissent que si l'espace entre syllabes le demande", "4.4cm"),

  gabc("gabc-complet", "(c4) Al(gh)le(hg)lú(h)ia.(g.) (::)", "gabc-complet.webp",
    "Exemple complet : clé, syllabes, podatus, clivis, punctum, point et double barre", "3.8cm"),

  -- Partition moderne.
  exemple("partition-notes", [[
\begin[type=lilypond]{raw}
\relative c' { c4 d e f | g2 g | a4 a f a | g1 \bar "|." }
\end{raw}
]], nil, { "gabc", "lilypond" }, "partition-notes.webp",
    "Portée moderne avec des notes de différentes durées, de la noire à la ronde"),

  exemple("partition-alterations", [[
\begin[type=lilypond]{raw}
\relative c' { c4 cis d dis | e f fis gis | a bes b c }
\end{raw}
]], nil, { "gabc", "lilypond" }, "partition-alterations.webp",
    "Portée moderne avec des dièses et un bémol"),

  exemple("partition-mesure", [[
\begin[type=lilypond]{raw}
\relative c' { \time 3/4 c4 d e | f2. | \time 4/4 g4 a b c }
\end{raw}
]], nil, { "gabc", "lilypond" }, "partition-mesure.webp",
    "Portée moderne passant d'une mesure à trois temps à une mesure à quatre temps"),

  exemple("partition-paroles", [[
\begin[type=lilypond]{raw}
<<
  \new Voice = "chant" \relative c' { \time 4/4 c4 d e f | g2 g | a4 a f a | g1 \bar "|." }
  \new Lyrics \lyricsto "chant" { Chan -- tons tous en -- sem -- ble, chan -- tons a -- vec joie. }
>>
\end{raw}
]], nil, { "gabc", "lilypond" }, "partition-paroles.webp",
    "Portée moderne avec des paroles placées sous les notes"),

  -- Police d'un document libre.
  exemple("ranger-police", [[
\font[family=Linux Libertine O,size=14pt,language=fr]{Un texte dans une autre taille.}
]], [[
\font[family=Linux Libertine O,size=14pt,language=fr]{Un texte dans une autre taille.}
]], { "gabc" }, "ranger-police.webp",
    "Un texte composé avec une taille de 14 points"),
}

M.liste = liste

M.par_id = {}
for _, e in ipairs(liste) do
  M.par_id[e.id] = e
end

M.source_document = source_document

return M
