-- Guide d'aide de Scriptorium : sommaire, pages et images embarquées.
-- Lecture seule, sans script et sans donnée de l'utilisateur.

h = require("scriptorium.web.html")
pages = require("scriptorium.web.pages")
exemples = require("scriptorium.web.aide.exemples")
dimensions = require("scriptorium.web.aide.dimensions")

E = pages.E

M = {}

-- Pages du guide, dans l'ordre de « précédent / suivant ».
PAGES = {
  { id: "premier", titre: "Votre premier document",
    resume: "Ouvrir Scriptorium, créer un document, le graver et l'imprimer." },
  { id: "ecrire", titre: "Écrire et mettre en forme",
    resume: "Paragraphes, titre, gras, italique, rouge, image, tailles et raccourcis." },
  { id: "gregorien", titre: "Saisir un chant grégorien",
    resume: "Le GABC : clé, hauteurs, neumes, barres, bémol et texte sous la portée." },
  { id: "partition", titre: "Partition moderne",
    resume: "Notes, durées, altérations, mesure et paroles avec LilyPond." },
  { id: "modele-document", titre: "Composer un document à modèle",
    resume: "Créer le livre, modifier son texte, ajouter un chant et le graver." },
  { id: "ranger", titre: "Retrouver, copier, sauvegarder",
    resume: "Renommer, dupliquer, corbeille, dossiers, sauvegarde et police jointe." },
  { id: "suivi", titre: "Partager et travailler à plusieurs",
    resume: "Récupérer un document, enregistrer des versions, recevoir, envoyer et essayer une variante." },
  { id: "problemes", titre: "Quand quelque chose ne va pas",
    resume: "Les messages fréquents, leur cause et ce qu'il faut faire." },
  { id: "lexique", titre: "Lexique",
    resume: "Gravure, aperçu, modèle, police, neume, GABC, corps, marge…" },
}

M.liste = PAGES

-- Images du guide : description. Les dimensions (largeur, hauteur) sont
-- écrites par scripts/captures-aide.py dans aide/dimensions.lua.
images = {
  ["accueil.webp"]: {
    alt: "Page d’accueil de Scriptorium avec deux documents et le formulaire Nouveau document",
  },
  ["document-libre.webp"]: {
    alt: "Page d’un document libre : barre d’outils, texte à gauche et aperçu du PDF à droite",
  },
  ["modele-document.webp"]: {
    alt: "Page de création d’un document à modèle : parties, périodes ou jours, grandeur et mise en page",
  },
  ["pieces.webp"]: {
    alt: "Page des pièces d’un jour avec des cases à cocher",
  },
  ["plan.webp"]: {
    alt: "Plan du livre à gauche : un jour déplié avec ses chants, le texte du jour dans l’éditeur et l’aperçu du jour à droite",
  },
  ["chant.webp"]: {
    alt: "Un chant ouvert : son texte GABC dans l’éditeur, le plan à gauche et l’aperçu du jour à droite",
  },
  ["ranger.webp"]: {
    alt: "Menu Autres actions d’un document : Nouveau titre, Renommer, Dupliquer et Mettre à la corbeille",
  },
  ["erreur.webp"]: {
    alt: "Encadré d’erreur de gravure avec le lien Que faire ? et le lien Aller à la ligne",
  },
}

for _, e in ipairs(exemples.liste)
  if e.image
    images[e.image] = { alt: e.alt }


M.images = images

STYLE_AIDE = [[
body:has(.aide-page){max-width:54rem;line-height:1.6}
.aide-page h2{margin-top:1.8rem}
.aide-page h3{margin-top:1.3rem}
.aide-navigation{display:flex;flex-wrap:wrap;gap:.4rem 1.2rem;align-items:baseline;margin:.4rem 0 1rem;font-size:.95rem}
.aide-navigation .sommaire{font-weight:bold}
.aide-sommaire{border:1px solid var(--bordure);border-radius:var(--rayon);padding:var(--espace-2) var(--espace-4);margin:0 0 var(--espace-5);background:var(--fond-carte);box-shadow:var(--ombre)}
.aide-sommaire>p{margin:.1rem 0 .3rem;font-weight:bold}
.aide-sommaire ul{margin:.1rem 0;padding-left:1.2rem}
.aide-sommaire ul ul{font-size:.95rem}
.aide-figure{margin:1.25rem 0}
.aide-figure img,.exemple-resultat img,.aide-page table img{max-width:100%;height:auto;border:1px solid var(--bordure);border-radius:var(--rayon);background:var(--papier);box-shadow:var(--ombre)}
.aide-figure figcaption{font-size:.85rem;color:var(--texte-doux);margin-top:var(--espace-1)}
.aide-page table.aide-neumes td{vertical-align:middle}
.exemple{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:1rem;align-items:start;margin:1rem 0}
.exemple-source pre.source{margin:0;overflow:auto}
.exemple-resultat{margin:0}
.exemple-resultat img{max-width:100%}
.aide-page pre.source{white-space:pre-wrap;font-size:.85rem;font-family:var(--police-chasse);background:var(--fond-doux);border:1px solid var(--bordure);padding:var(--espace-2) var(--espace-3);border-radius:var(--rayon-petit)}
.aide-page code{font-family:var(--police-chasse);font-size:.9em}
.aide-page table{border-collapse:collapse;width:100%;font-size:.92rem;margin:var(--espace-3) 0}
.aide-page th,.aide-page td{border:1px solid var(--bordure);padding:.35rem .5rem;vertical-align:top;text-align:left}
.aide-page th{background:var(--fond-doux)}
.aide-page td code{overflow-wrap:anywhere}
.aide-page .note{margin:.15rem 0}
.aide-page p.note{margin:var(--espace-3) 0;padding:var(--espace-2) var(--espace-3);border:1px solid var(--bordure);border-left:4px solid var(--accent);border-radius:var(--rayon-petit);background:var(--fond-carte);color:var(--texte)}
.table-defilement{max-width:100%;overflow-x:auto;-webkit-overflow-scrolling:touch}
.aide-page table.aide-hauteurs{width:auto;min-width:30rem}
.aide-page table.aide-hauteurs th,.aide-page table.aide-hauteurs td{text-align:center;white-space:nowrap;padding:.25rem .4rem}
.aide-page table.aide-neumes{min-width:46rem}
.aide-page table.aide-neumes th:nth-child(1),.aide-page table.aide-neumes td:nth-child(1),.aide-page table.aide-neumes th:nth-child(2),.aide-page table.aide-neumes td:nth-child(2){white-space:nowrap}
.aide-page table.aide-neumes th:nth-child(3),.aide-page table.aide-neumes td:nth-child(3){width:15rem;min-width:15rem;white-space:nowrap}
.aide-page table.aide-neumes td.nom-long{white-space:normal}
@media (max-width:45rem){
  .exemple{grid-template-columns:1fr}
}
@media print{
  :root{color-scheme:light}
  .entete,nav,.quitter,.barre-vue,.aide-navigation,.aide-sommaire{display:none!important}
  body,body:has(.aide-page){max-width:none;margin:0;padding:0}
  .exemple{display:block;break-inside:avoid}
  .exemple-resultat{margin-top:.5rem}
  img{max-width:100%!important;height:auto!important}
  a{color:inherit;text-decoration:none}
  .aide-figure,.exemple{break-inside:avoid}
}
]]

img = (nom, alt) ->
  meta = images[nom]
  if not meta
    return ""

  d = dimensions[nom]
  if not d
    error("dimensions absentes pour l’image du guide : " .. tostring(nom))

  return h.img({
    src: "/aide/" .. E(nom),
    alt: E(alt or meta.alt),
    width: tostring(d[1]),
    height: tostring(d[2]),
    loading: "lazy",
  })

figure = (nom, legende) ->
  contenu = { img(nom) }
  if legende and legende != ""
    contenu[#contenu + 1] = h.figcaption(E(legende))

  return h.figure({ class: "aide-figure" }, contenu)

code = (texte) ->
  return h.pre({ class: "source" }, h.code(E(texte)))

exemple = (id) ->
  e = exemples.par_id[id]
  if not e
    return ""

  return h.div({ class: "exemple", id: "ex-" .. id },
    h.div({ class: "exemple-source" }, code(e.affiche)),
    h.figure({ class: "exemple-resultat" }, img(e.image, e.alt)))

etape = (...) ->
  args = { ... }
  faire, voir = args[1], args[2]
  li = { h.p(faire) }
  if voir
    li[#li + 1] = h.p({ class: "note" }, "Vous voyez : ", voir)

  return h.li(li)

lien_page = (id) ->
  return "/aide?page=" .. id

navigation = (rang) ->
  p = PAGES[rang]
  elements = { h.a({ href: "/aide", class: "sommaire", "Sommaire de l’aide" }) }
  precedent = rang > 1 and PAGES[rang - 1] or nil
  suivant = rang < #PAGES and PAGES[rang + 1] or nil
  if precedent
    elements[#elements + 1] = h.a({ href: lien_page(precedent.id), rel: "prev" },
      "Précédent : " .. E(precedent.titre))

  if suivant
    elements[#elements + 1] = h.a({ href: lien_page(suivant.id), rel: "next" },
      "Suivant : " .. E(suivant.titre))

  return h.nav({ class: "aide-navigation", ["aria-label"]: "Navigation dans l’aide" }, elements)

sommaire_page = (titre) ->
  elements = {}
  for _, p in ipairs(PAGES)
    elements[#elements + 1] = h.li(
      h.a({ href: lien_page(p.id) }, E(p.titre)) .. " — " ..
      h.span({ class: "note", E(p.resume) }))

  return { h.p("Ce guide explique comment se servir de Scriptorium, sans connaissance de la programmation."),
    h.p("Si vous débutez, commencez par " ..
      h.a({ href: lien_page("premier") }, "Votre premier document") ..
      " ; en cas de message d’erreur, ouvrez " ..
      h.a({ href: lien_page("problemes") }, "Quand quelque chose ne va pas") .. "."),
    h.h2("Les pages du guide"),
    h.ul({ class: "aide-liste" }, elements) }

contenu_page = (rang, sections) ->
  corps = {}
  toc_items = {}
  for _, s in ipairs(sections)
    corps[#corps + 1] = h.h2({ id: s.id }, E(s.titre))
    for _, b in ipairs(s.blocs or {})
      corps[#corps + 1] = b

    sous_items = {}
    for _, sous in ipairs(s.sous or {})
      corps[#corps + 1] = h.h3({ id: sous.id }, E(sous.titre))
      for _, b in ipairs(sous.blocs or {})
        corps[#corps + 1] = b

      sous_items[#sous_items + 1] = h.li({
        h.a({ href: "#" .. sous.id }, E(sous.titre)),
      })

    item = { h.a({ href: "#" .. s.id }, E(s.titre)) }
    if #sous_items > 0
      item[#item + 1] = h.ul(sous_items)

    toc_items[#toc_items + 1] = h.li(item)

  toc = h.nav({ class: "aide-sommaire", ["aria-label"]: "Titres de la page" },
    h.p("Sur cette page"),
    h.ul(toc_items))
  debut = { navigation(rang) }
  resultat = {}
  for _, b in ipairs(debut)
    resultat[#resultat + 1] = b

  resultat[#resultat + 1] = toc
  for _, b in ipairs(corps)
    resultat[#resultat + 1] = b

  resultat[#resultat + 1] = navigation(rang)
  return resultat

-- Espaces insécables de la typographie française, hors code, pré et attributs.
espaces_insecables = (html) ->
  morceaux = {}
  i, n = 1, #html
  dans_code, dans_pre, dans_muet = 0, 0, 0
  while i <= n
    debut = html\find("<", i, true)
    fin_texte = (debut and debut - 1) or n
    if fin_texte >= i
      texte = html\sub(i, fin_texte)
      if dans_code == 0 and dans_pre == 0 and dans_muet == 0
        texte = texte\gsub("«([ \t\n]+)", "«\194\160")
        texte = texte\gsub("([ \t\n]+)»", "\194\160»")
        texte = texte\gsub("([ \t\n]+)([:;?!])", "\194\160%2")

      morceaux[#morceaux + 1] = texte

    if not debut
      break

    fin = html\find(">", debut + 1, true)
    if not fin
      morceaux[#morceaux + 1] = html\sub(debut)
      break

    balise = html\sub(debut, fin)
    morceaux[#morceaux + 1] = balise
    nom = balise\match("^<%s*/?%s*([%a%d]+)")
    if nom
      nom = nom\lower()
      fermante = balise\match("^<%s*/") != nil
      auto = balise\match("/%s*>$") != nil
      if nom == "code" or nom == "pre" or nom == "style" or nom == "script"
        delta = fermante and -1 or (auto and 0 or 1)
        if nom == "code"
          dans_code = math.max(0, dans_code + delta)
        elseif nom == "pre"
          dans_pre = math.max(0, dans_pre + delta)
        else
          dans_muet = math.max(0, dans_muet + delta)



    i = fin + 1

  return table.concat(morceaux)

-- Renvoie le HTML de la page, son code HTTP et son titre.
M.page = (id) ->
  local rang
  local page
  for i, p in ipairs(PAGES)
    if p.id == id
      rang, page = i, p


  tete = h.style(STYLE_AIDE)
  if not page
    if id == nil or id == ""
      return espaces_insecables(pages.page("Aide", sommaire_page(), tete, "aide")), 200, "Aide"

    return espaces_insecables(pages.page("Page d’aide introuvable", {
      h.p("Cette page d’aide n’existe pas ou son adresse comporte une erreur."),
      h.p({ h.a({ href: "/aide", "Retour au sommaire de l’aide" }) }),
    }, tete, "aide")), 404, "Page d’aide introuvable"

  module = require("scriptorium.web.aide." .. page.id)
  ctx = {
    h: h, E: E, ex: exemples, images: images,
    img: img, figure: figure, code: code, exemple: exemple,
    etape: etape, lien_page: lien_page,
  }
  sections = module(ctx)
  corps = {
    h.div({ class: "aide-page" }, contenu_page(rang, sections)),
  }
  return espaces_insecables(pages.page(page.titre, corps, tete, "aide")), 200, page.titre

-- Image autorisée : renvoie son type, ou nil si le nom n'est pas dans la liste.
M.image = (nom) ->
  if not images[nom]
    return nil

  if nom\match("%.webp$")
    return { type: "image/webp" }
  elseif nom\match("%.png$")
    return { type: "image/png" }

  return nil

return M
