-- Guide d'aide de Scriptorium : sommaire, pages et images embarquées.
-- Lecture seule, sans script et sans donnée de l'utilisateur.

local h = require("scriptorium.web.html")
local pages = require("scriptorium.web.pages")
local exemples = require("scriptorium.web.aide.exemples")

local E = pages.E

local M = {}

-- Pages du guide, dans l'ordre de « précédent / suivant ».
local PAGES = {
  { id = "premier", titre = "Votre premier document",
    resume = "Ouvrir Scriptorium, créer un document, le graver et l'imprimer." },
  { id = "ecrire", titre = "Écrire et mettre en forme",
    resume = "Paragraphes, titre, gras, italique, rouge, image, tailles et raccourcis." },
  { id = "gregorien", titre = "Saisir un chant grégorien",
    resume = "Le GABC : clé, hauteurs, neumes, barres, bémol et texte sous la portée." },
  { id = "partition", titre = "Partition moderne",
    resume = "Notes, durées, altérations, mesure et paroles avec LilyPond." },
  { id = "modele", titre = "Composer un modele",
    resume = "Parties, périodes ou jours choisis, pièces, grandeur et mise en page." },
  { id = "ranger", titre = "Retrouver, copier, sauvegarder",
    resume = "Renommer, dupliquer, corbeille, dossiers, sauvegarde et police jointe." },
  { id = "problemes", titre = "Quand quelque chose ne va pas",
    resume = "Les messages fréquents, leur cause et ce qu'il faut faire." },
  { id = "lexique", titre = "Lexique",
    resume = "Gravure, aperçu, modèle, police, neume, GABC, corps, marge…" },
}

M.liste = PAGES

-- Images du guide : nom, dimension (pour width et height) et description.
local images = {
  ["accueil.webp"] = {
    alt = "Page d’accueil de Scriptorium avec deux documents et le formulaire Nouveau document",
    largeur = 756, hauteur = 1018,
  },
  ["document-libre.webp"] = {
    alt = "Page d’un document libre : barre d’outils, texte à gauche et aperçu du PDF à droite",
    largeur = 1200, hauteur = 800,
  },
  ["modele.webp"] = {
    alt = "Page d’un modele : choix des parties, périodes ou jours, grandeur et mise en page",
    largeur = 1200, hauteur = 800,
  },
  ["pieces.webp"] = {
    alt = "Page des pièces d’un jour avec des cases à cocher",
    largeur = 756, hauteur = 453,
  },
  ["ranger.webp"] = {
    alt = "Menu Autres actions d’un document : Nouveau titre, Renommer, Dupliquer et Mettre à la corbeille",
    largeur = 756, hauteur = 361,
  },
  ["erreur.webp"] = {
    alt = "Encadré d’erreur de gravure avec le lien Que faire ? et le lien Aller à la ligne",
    largeur = 612, hauteur = 193,
  },
}

-- Dimensions des images des exemples (largeur, hauteur en pixels).
local dimensions_exemples = {
  ["ecrire-gras.webp"] = { 538, 51 },
  ["ecrire-image.webp"] = { 481, 331 },
  ["ecrire-italique.webp"] = { 548, 51 },
  ["ecrire-paragraphes.webp"] = { 967, 117 },
  ["ecrire-rouge.webp"] = { 535, 51 },
  ["ecrire-saut.webp"] = { 899, 39 },
  ["ecrire-signes.webp"] = { 177, 51 },
  ["ecrire-taille.webp"] = { 562, 794 },
  ["ecrire-titre.webp"] = { 193, 52 },
  ["gabc-barres.webp"] = { 852, 129 },
  ["gabc-bemol.webp"] = { 427, 126 },
  ["gabc-cle.webp"] = { 427, 126 },
  ["gabc-clivis.webp"] = { 427, 126 },
  ["gabc-complet.webp"] = { 498, 126 },
  ["gabc-hauteurs.webp"] = { 994, 178 },
  ["gabc-liquescent.webp"] = { 427, 131 },
  ["gabc-podatus.webp"] = { 427, 126 },
  ["gabc-point-episeme.webp"] = { 427, 126 },
  ["gabc-porrectus.webp"] = { 427, 126 },
  ["gabc-punctum.webp"] = { 427, 126 },
  ["gabc-quilisma.webp"] = { 427, 131 },
  ["gabc-scandicus.webp"] = { 427, 126 },
  ["gabc-texte.webp"] = { 640, 128 },
  ["gabc-torculus.webp"] = { 427, 126 },
  ["partition-alterations.webp"] = { 582, 120 },
  ["partition-mesure.webp"] = { 501, 109 },
  ["partition-notes.webp"] = { 633, 109 },
  ["partition-paroles.webp"] = { 741, 140 },
  ["ranger-police.webp"] = { 451, 50 },
}

for _, e in ipairs(exemples.liste) do
  if e.image then
    local d = dimensions_exemples[e.image] or { 100, 100 }
    images[e.image] = { alt = e.alt, largeur = d[1], hauteur = d[2] }
  end
end

M.images = images

local STYLE_AIDE = [[
body:has(.aide-page){max-width:58rem}
.aide-page h2{margin-top:1.8rem}
.aide-page h3{margin-top:1.3rem}
.aide-navigation{display:flex;flex-wrap:wrap;gap:.4rem 1.2rem;align-items:baseline;margin:.4rem 0 1rem;font-size:.95rem}
.aide-navigation .sommaire{font-weight:bold}
.aide-sommaire{border:1px solid #8886;border-radius:6px;padding:.4rem .8rem;margin:0 0 1.5rem}
.aide-sommaire>p{margin:.1rem 0 .3rem;font-weight:bold}
.aide-sommaire ul{margin:.1rem 0;padding-left:1.2rem}
.aide-sommaire ul ul{font-size:.95rem}
.aide-figure{margin:1rem 0}
.aide-figure img,.exemple-resultat img{max-width:100%;height:auto;border:1px solid #8883;border-radius:4px;background:#fff}
.aide-figure figcaption,.exemple-resultat figcaption{font-size:.85rem;opacity:.8;margin-top:.25rem}
.exemple{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:1rem;align-items:start;margin:1rem 0}
.exemple-source pre.source{margin:0;overflow:auto}
.exemple-resultat{margin:0}
.exemple-resultat img{max-width:100%}
.aide-page pre.source{white-space:pre-wrap;font-size:.85rem;background:#8881;padding:.5rem;border-radius:4px}
.aide-page code{font-family:monospace;font-size:.9em}
.aide-page table{border-collapse:collapse;width:100%;font-size:.92rem;margin:.8rem 0}
.aide-page th,.aide-page td{border:1px solid #8886;padding:.35rem .5rem;vertical-align:top;text-align:left}
.aide-page th{background:#8881}
.aide-page td code{overflow-wrap:anywhere}
.aide-page .note{margin:.15rem 0}
@media (max-width:45rem){
  .exemple{grid-template-columns:1fr}
}
@media print{
  nav,.quitter,.barre-vue,.aide-navigation,.aide-sommaire{display:none!important}
  body,body:has(.aide-page){max-width:none;margin:0;padding:0}
  .exemple{display:block;break-inside:avoid}
  .exemple-resultat{margin-top:.5rem}
  img{max-width:100%!important;height:auto!important}
  a{color:inherit;text-decoration:none}
  .aide-figure,.exemple{break-inside:avoid}
}
]]

local function img (nom, alt)
  local meta = images[nom]
  if not meta then
    return ""
  end
  return h.img {
    src = "/aide/" .. E(nom),
    alt = E(alt or meta.alt),
    width = tostring(meta.largeur),
    height = tostring(meta.hauteur),
    loading = "lazy",
  }
end

local function figure (nom, legende)
  local contenu = { img(nom) }
  if legende and legende ~= "" then
    contenu[#contenu + 1] = h.figcaption(E(legende))
  end
  return h.figure({ class = "aide-figure" }, contenu)
end

local function code (texte)
  return h.pre({ class = "source" }, h.code(E(texte)))
end

local function exemple (id)
  local e = exemples.par_id[id]
  if not e then
    return ""
  end
  return h.div({ class = "exemple", id = "ex-" .. id },
    h.div({ class = "exemple-source" }, code(e.affiche)),
    h.figure({ class = "exemple-resultat" }, img(e.image, e.alt), h.figcaption(E(e.alt))))
end

local function etape (...)
  local args = { ... }
  local faire, voir = args[1], args[2]
  local li = { h.p(faire) }
  if voir then
    li[#li + 1] = h.p({ class = "note" }, "Vous voyez : ", voir)
  end
  return h.li(li)
end

local function lien_page (id)
  return "/aide?page=" .. id
end

local function navigation (rang)
  local p = PAGES[rang]
  local elements = { h.a({ href = "/aide", class = "sommaire", "Sommaire de l’aide" }) }
  local precedent = rang > 1 and PAGES[rang - 1] or nil
  local suivant = rang < #PAGES and PAGES[rang + 1] or nil
  if precedent then
    elements[#elements + 1] = h.a({ href = lien_page(precedent.id), rel = "prev" },
      "Précédent : " .. E(precedent.titre))
  end
  if suivant then
    elements[#elements + 1] = h.a({ href = lien_page(suivant.id), rel = "next" },
      "Suivant : " .. E(suivant.titre))
  end
  return h.nav({ class = "aide-navigation", ["aria-label"] = "Navigation dans l’aide" }, elements)
end

local function sommaire_page (titre)
  local elements = {}
  for _, p in ipairs(PAGES) do
    elements[#elements + 1] = h.li {
      h.a({ href = lien_page(p.id) }, E(p.titre)),
      " — ",
      h.span({ class = "note", E(p.resume) }),
    }
  end
  return { h.p("Ce guide explique comment se servir de Scriptorium, sans connaissance de la programmation."),
    h.p { "Si vous débutez, commencez par ", h.a({ href = lien_page("premier") }, "Votre premier document"),
      " ; en cas de message d’erreur, ouvrez ", h.a({ href = lien_page("problemes") },
        "Quand quelque chose ne va pas"), "." },
    h.h2("Les pages du guide"),
    h.ul({ class = "aide-liste" }, elements) }
end

local function contenu_page (rang, sections)
  local corps = {}
  local toc_items = {}
  for _, s in ipairs(sections) do
    corps[#corps + 1] = h.h2({ id = s.id }, E(s.titre))
    for _, b in ipairs(s.blocs or {}) do
      corps[#corps + 1] = b
    end
    local sous_items = {}
    for _, sous in ipairs(s.sous or {}) do
      corps[#corps + 1] = h.h3({ id = sous.id }, E(sous.titre))
      for _, b in ipairs(sous.blocs or {}) do
        corps[#corps + 1] = b
      end
      sous_items[#sous_items + 1] = h.li {
        h.a({ href = "#" .. sous.id }, E(sous.titre)),
      }
    end
    local item = { h.a({ href = "#" .. s.id }, E(s.titre)) }
    if #sous_items > 0 then
      item[#item + 1] = h.ul(sous_items)
    end
    toc_items[#toc_items + 1] = h.li(item)
  end
  local toc = h.nav({ class = "aide-sommaire", ["aria-label"] = "Titres de la page" },
    h.p("Sur cette page"),
    h.ul(toc_items))
  local debut = { navigation(rang) }
  local resultat = {}
  for _, b in ipairs(debut) do
    resultat[#resultat + 1] = b
  end
  resultat[#resultat + 1] = toc
  for _, b in ipairs(corps) do
    resultat[#resultat + 1] = b
  end
  resultat[#resultat + 1] = navigation(rang)
  return resultat
end

-- Renvoie le HTML de la page, son code HTTP et son titre.
function M.page (id)
  local rang
  local page
  for i, p in ipairs(PAGES) do
    if p.id == id then
      rang, page = i, p
    end
  end
  local tete = h.style(STYLE_AIDE)
  if not page then
    if id == nil or id == "" then
      return pages.page("Aide", sommaire_page(), tete), 200, "Aide"
    end
    return pages.page("Page d’aide introuvable", {
      h.p("Cette page d’aide n’existe pas ou son adresse comporte une erreur."),
      h.p { h.a({ href = "/aide", "Retour au sommaire de l’aide" }) },
    }, tete), 404, "Page d’aide introuvable"
  end
  local module = require("scriptorium.web.aide." .. page.id)
  local ctx = {
    h = h, E = E, ex = exemples, images = images,
    img = img, figure = figure, code = code, exemple = exemple,
    etape = etape, lien_page = lien_page,
  }
  local sections = module(ctx)
  local corps = {
    h.div({ class = "aide-page" }, contenu_page(rang, sections)),
  }
  return pages.page(page.titre, corps, tete), 200, page.titre
end

-- Image autorisée : renvoie son type, ou nil si le nom n'est pas dans la liste.
function M.image (nom)
  if not images[nom] then
    return nil
  end
  if nom:match("%.webp$") then
    return { type = "image/webp" }
  elseif nom:match("%.png$") then
    return { type = "image/png" }
  end
  return nil
end

return M
