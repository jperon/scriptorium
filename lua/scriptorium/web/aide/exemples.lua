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
  local e = {
    id = id,
    source = source_document(corps, modules, extras and extras.options or nil),
    affiche = affiche or corps,
    image = image,
    alt = alt,
  }
  for cle, valeur in pairs(extras or {}) do
    if cle ~= "options" then
      e[cle] = valeur
    end
  end
  return e
end

local function gabc (id, code, image, alt, largeur)
  local options = ",width=" .. (largeur or "6cm")
  local corps = "\\begin[initial=none" .. options .. "]{gabc}\n" .. code .. "\n\\end{gabc}"
  return exemple(id, corps, code, { "gabc" }, image, alt)
end

local liste = {
  -- Ecrire et mettre en forme.
  exemple("ecrire-paragraphes", [[
Premier paragraphe.

Second paragraphe : la ligne vide entre les deux commence un nouveau paragraphe.
]], [[
\begin[papersize=a5,class=plain]{document}
\use[module=packages.gabc]
\nofolios
\font[family=Linux Libertine O,size=11pt,language=fr]

Premier paragraphe.

Second paragraphe : la ligne vide entre les deux commence un nouveau paragraphe.
\end{document}
]], { "gabc" }, "ecrire-paragraphes.webp",
    "Deux paragraphes séparés par une ligne vide, gravés l'un sous l'autre"),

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
]], [[
\use[module=packages.color]

\color[color=red]{Ce passage est en rouge.}
]], { "gabc", "color" }, "ecrire-rouge.webp",
    "Une phrase dont quelques mots sont imprimés en rouge"),

  exemple("ecrire-saut", [[
Page un : ce texte reste sur la première page.
\supereject
Page deux : ce texte passe sur la page suivante.
]], nil, { "gabc" }, "ecrire-saut.webp",
    "Deux pages côte à côte : le texte après \\supereject commence sur la seconde",
    { mode = "deux-pages" }),

  exemple("ecrire-image", [[
Image jointe :

\bigskip
\img[src=mon-image.png,width=50%fw]
]], [[
\use[module=packages.image]

\img[src=mon-image.png,width=50%fw]
]], { "gabc", "image" }, "ecrire-image.webp",
    "Une image jointe insérée au milieu du texte", { fichier = "mon-image.png" }),

  exemple("ecrire-signes", [[
Signes : \\ \{ \} \%
% Ce commentaire n'apparaît pas dans le PDF.
]], nil, { "gabc" }, "ecrire-signes.webp",
    "La ligne « Signes : \\ { } % » s'affiche telle quelle ; le commentaire est ignoré"),

  exemple("ecrire-taille", [[
Ce texte est écrit sur une page A4 avec des caractères de 14 points.
]], [[
\begin[papersize=a4,class=plain]{document}
\use[module=packages.gabc]
\nofolios
\font[family=Linux Libertine O,size=14pt,language=fr]

Ce texte est écrit sur une page A4 avec des caractères de 14 points.
\end{document}
]], { "gabc" }, "ecrire-taille.webp",
    "Page A4 avec un texte en 14 points", { options = { papersize = "a4", taille = "14pt" }, pleine_page = true }),

  -- Chant grégorien.
  gabc("gabc-cle", "(c4) Dó(g)mi(h)ne.(g) (::)", "gabc-cle.webp",
    "Portée commençant par la clé de do sur la quatrième ligne, notée (c4)"),

  gabc("gabc-hauteurs", "(c4) a(a) b(b) c(c) d(d) e(e) f(f) g(g) h(h) i(i) j(j) k(k) l(l) m(m) (::)",
    "gabc-hauteurs.webp",
    "Les hauteurs a à m en notes montantes sur la portée, avec leur lettre sous chaque note", "14cm,orthography=original"),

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

  gabc("gabc-liquescent", "(c4) Liquescens(h~g~) (::)", "gabc-liquescent.webp",
    "Une clivis liquescente : deux notes plus petites terminées en pointe"),

  gabc("gabc-barres", "(c4) Dó(g)mi(h)ne,(i) ex(h)áu(g)di;(f) o(f)ra(g)ti:(h) ó(i)nem.(j) (::)",
    "gabc-barres.webp",
    "Une ligne de chant avec une barre , une demi-barre ; une barre pleine : et une double barre ::", "12cm"),

  gabc("gabc-point-episeme", "(c4) Dó(g.)mi(h_)ne.(g) (::)", "gabc-point-episeme.webp",
    "Un point après la note g, puis un trait horizontal (épisème) au-dessus de la note h"),

  gabc("gabc-bemol", "(c4) Al(fxf)le(g)lú(h)ia.(g) (::)", "gabc-bemol.webp",
    "Un bémol placé devant la note fa, puis la suite du chant"),

  gabc("gabc-texte", "(c4) Lau(dá)te(hg) Dó(g)mi(h)num.(g) (::)", "gabc-texte.webp",
    "Les syllabes du texte sont placées sous les notes, avec les traits d'union entre syllabes d'un même mot", "9cm"),

  gabc("gabc-complet", "(c4) Al(gh)le(hg)lú(h)ia.(g.) (::)", "gabc-complet.webp",
    "Exemple complet : clé, syllabes, podatus, clivis, punctum, point et double barre", "7cm"),

  -- Partition moderne.
  exemple("partition-notes", [[
\begin[type=lilypond]{raw}
\relative c' { c4 d e f | g2 g | a4 a f a | g1 \bar "|." }
\end{raw}
]], nil, { "gabc", "lilypond" }, "partition-notes.webp",
    "Portée moderne avec des notes de différentes durées, de la noire à la ronde",
    { affiche_complete = true }),

  exemple("partition-alterations", [[
\begin[type=lilypond]{raw}
\relative c' { c4 cis d dis | e f fis gis | a bes b c }
\end{raw}
]], nil, { "gabc", "lilypond" }, "partition-alterations.webp",
    "Portée moderne avec des dièses et un bémol",
    { affiche_complete = true }),

  exemple("partition-mesure", [[
\begin[type=lilypond]{raw}
\relative c' { \time 3/4 c4 d e | f2. | \time 4/4 g4 a b c }
\end{raw}
]], nil, { "gabc", "lilypond" }, "partition-mesure.webp",
    "Portée moderne passant d'une mesure à trois temps à une mesure à quatre temps",
    { affiche_complete = true }),

  exemple("partition-paroles", [[
\begin[type=lilypond]{raw}
<<
  \new Voice = "chant" \relative c' { \time 4/4 c4 d e f | g2 g | a4 a f a | g1 \bar "|." }
  \new Lyrics \lyricsto "chant" { Chan -- tons tous en -- sem -- ble, chan -- tons a -- vec joie. }
>>
\end{raw}
]], nil, { "gabc", "lilypond" }, "partition-paroles.webp",
    "Portée moderne avec des paroles placées sous les notes", { affiche_complete = true }),

  -- Police d'un document libre.
  exemple("ranger-police", [[
\font[family=Linux Libertine O,size=14pt,language=fr]{Un texte dans une autre taille.}
]], [[
\font[family=Linux Libertine O,size=14pt,language=fr]{Un texte dans une autre taille.}
]], { "gabc" }, "ranger-police.webp",
    "Un texte composé avec une taille de 14 points"),
}

-- Pour les exemples de partition, le bloc LilyPond complet est montré.
for _, e in ipairs(liste) do
  if e.affiche_complete then
    e.affiche = e.source
    e.affiche_complete = nil
  end
end

M.liste = liste

M.par_id = {}
for _, e in ipairs(liste) do
  M.par_id[e.id] = e
end

M.source_document = source_document

return M
