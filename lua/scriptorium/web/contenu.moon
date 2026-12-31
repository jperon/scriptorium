-- Pages d'un document à modèle : choix du contenu, mise en page, pièces d'un jour.

h = require "scriptorium.web.html"
donnees = require "scriptorium.web.donnees"
icones = require "scriptorium.web.icones"
pages = require "scriptorium.web.pages"

E, case, lien = pages.E, pages.case, pages.lien

M = {}

-- Ce que recouvre chaque section de l'ordo ; une section inconnue n'a que son
-- titre latin.
EXPLICATIONS = {
  ["proprium-de-tempore"]: "dimanches et fêtes du temps liturgique (Avent, Noël, Carême, Pâques…)",
  ["commune-sanctorum"]: "chants communs à une même famille de saints (apôtres, martyrs…)",
  ["proprium-sanctorum"]: "fêtes des saints, à date fixe",
  ["missae-votivae"]: "messes de circonstance : mariage, défunts, dévotions…",
  kyriale: "chants de l’ordinaire : Kyrie, Gloria, Credo, Sanctus, Agnus Dei",
  ["toni-gloria-patri"]: "tons du « Gloria Patri » chanté à l’introït",
  ["toni-communes"]: "tons des oraisons, des lectures, des préfaces et des réponses",
  ["missae-pro-aliquibus-locis"]: "messes propres à certains lieux",
}

-- Titre d'un jour, espaces insécables ordinaires. Une seule valeur rendue :
-- gsub en rend deux, que la fin d'une liste d'arguments garderait.
titre_jour = (jour) ->
  titre = (jour.title or jour.key)\gsub "\194\160", " "
  titre

ensemble = (liste) ->
  r = {}
  for _, v in ipairs liste
    r[v] = true
  r

-- Case d'une section ; « data-entier » marque celles du livre entier.
case_section = (nom, section, coche) ->
  explication = EXPLICATIONS[section.id]
  h.label({
    h.input({ type: "checkbox", name: nom, value: E(section.id),
      checked: coche and "checked" or nil,
      ["data-entier"]: not section.optional and "1" or nil }),
    " " .. E(section.title),
    explication and h.span({ class: "note", " — " .. E(explication) }) or "",
  })

bloc_sections = (d) ->
  choisies = ensemble d.reglages.sections
  cases = { h.legend("Parties du livre") }
  for _, s in ipairs d.ordo.sections
    cases[#cases + 1] = case_section "section", s, choisies[s.id]
  h.div({ class: "bloc-sections", h.fieldset(cases) })

bloc_periodes = (d) ->
  choisies, annexes = ensemble(d.reglages.periodes), ensemble(d.reglages.annexes)
  noms = {}
  for periode in pairs d.periodes
    noms[#noms + 1] = periode
  table.sort noms
  cases = { h.legend("Périodes de l’année") }
  for _, periode in ipairs noms
    titre = d.periodes[periode].titre
    cases[#cases + 1] = case("periode", periode, choisies[periode],
      titre and (titre .. " (" .. periode .. ")") or periode)
  jointes = { h.legend("Ajouter aussi, en entier") }
  for _, s in ipairs d.ordo.sections
    if s.id != donnees.TEMPS
      jointes[#jointes + 1] = case_section "annexe", s, annexes[s.id]
  h.div({ class: "bloc-periodes", h.fieldset(cases), h.fieldset(jointes) })

ligne_jour = (jour, coche, exclues) ->
  hors = exclues and #exclues or 0
  h.div({ class: "jour", ["data-recherche"]: E(titre_jour(jour) .. " " .. jour.key),
    case("jour", jour.key, coche, titre_jour(jour)),
    -- Un bouton : le choix en cours est enregistré avant d'ouvrir les pièces.
    h.button({ type: "submit", class: "lien", name: "pieces", value: E(jour.key),
      title: "Enregistre, puis montre les pièces de ce jour",
      "pièces" .. (hors > 0 and (" (" .. hors .. " retirée(s))") or "") }),
  })

section_jours = (section, choisis, exclues) ->
  n, lignes = 0, {}
  for _, j in ipairs section.days or {}
    n = n + (choisis[j.key] and 1 or 0)
    lignes[#lignes + 1] = ligne_jour j, choisis[j.key], exclues[j.key]
  if #lignes == 0
    return
  -- Une section où un jour est choisi reste dépliée.
  h.details({ open: n > 0 and "open" or nil,
    h.summary({ E(section.title),
      h.span({ class: "compte-section", n > 0 and (" (" .. n .. " choisi(s))") or "" }) }),
    h.div(lignes),
  })

bloc_jours = (d) ->
  choisis = ensemble d.reglages.jours
  bloc = { h.legend("Jours"),
    h.div({ id: "recherche-jours", hidden: "hidden",
      h.label({ ["for"]: "chercher-jour", "Chercher un jour" }),
      h.input({ type: "search", id: "chercher-jour", autocomplete: "off",
        placeholder: "Nativitate, Paschæ, Adv…" }),
      h.p({ id: "aucun-jour", class: "note", hidden: "hidden", "Aucun jour ne correspond." }),
    }),
    h.p({ id: "compte-jours", class: "note", role: "status",
      E(M.compte(#d.reglages.jours, "jour", "choisi")) }),
    h.p({ class: "note", "« pièces » permet de retirer des chants d’un jour ; ce retrait vaut aussi pour les parties et les périodes." }),
  }
  for _, s in ipairs d.ordo.sections
    bloc[#bloc + 1] = section_jours s, choisis, d.reglages.exclues
  h.div({ class: "bloc-jours", h.fieldset(bloc) })

-- « 3 jours choisis », « aucune période choisie »… (même règle dans
-- web/src/recherche.js).
M.compte = (n, chose, choisi) ->
  e = chose == "jour" and "" or "e"
  if n == 0
    return (e == "" and "aucun " or "aucune ") .. chose .. " " .. choisi .. e
  s = n > 1 and "s" or ""
  n .. " " .. chose .. s .. " " .. choisi .. e .. s

livre_entier = (d) ->
  choisies = ensemble d.reglages.sections
  for _, s in ipairs d.ordo.sections
    if not s.optional and not choisies[s.id]
      return false
  true

resume_livre = (n, singulier, pluriel, vide) ->
  if n == 0
    return vide
  "Le livre contiendra " .. n .. " " .. (n > 1 and pluriel or singulier) .. "."

-- La ligne qui dit, avant de créer, ce que contiendra le livre.
M.resume = (d) ->
  r = d.reglages
  if r.mode == "jours"
    return resume_livre #r.jours, "jour", "jours", "Aucun jour choisi pour l’instant."
  elseif r.mode == "periodes"
    return resume_livre #r.periodes, "période", "périodes", "Aucune période choisie pour l’instant."
  elseif livre_entier d
    return "Le livre contiendra tout le modèle (première gravure : plusieurs heures)."
  resume_livre #r.sections, "partie", "parties", "Aucune partie choisie pour l’instant."

liste_deroulante = (nom, choix, choisi) ->
  options = { id: nom, name: nom }
  for _, c in ipairs choix
    options[#options + 1] = h.option({ value: E(c[1]), selected: c[1] == choisi and "selected" or nil,
      E(c[2]) })
  h.select(options)

-- Mise en page, repliée tant qu'aucun réglage ne diffère ; les valeurs de la
-- grandeur choisie sont en filigrane.
mise_en_page = (d) ->
  o, profil = d.reglages.options, d.profil
  formats = { { "", "Celui de la grandeur" } }
  for _, c in ipairs donnees.formats
    formats[#formats + 1] = { c[1], c[1] .. " (" .. c[2] .. " × " .. c[3] .. " mm)" }
  formats[#formats + 1] = { "libre", "Autre (à préciser)" }
  bloc = {
    h.p({ class: "note", "Un champ vide garde la valeur habituelle, affichée en gris." }),
    h.label({ ["for"]: "format", "Format de page" }), liste_deroulante("format", formats, o.format or ""),
  }
  m = profil.margins
  defauts = { largeur: profil.format.width, hauteur: profil.format.height, haut: m.top,
    bas: m.bottom, gauche: m.left, droite: m.right, corps: profil.font.size, notation: 100 }
  for _, c in ipairs donnees.champs
    bloc[#bloc + 1] = h.label({ ["for"]: c.nom, E(c.libelle) })
    bloc[#bloc + 1] = h.input({ type: "number", id: c.nom, name: c.nom, min: c.min, max: c.max,
      step: "any", value: E(o[c.nom] or ""), placeholder: E(defauts[c.nom]) })
  h.details({ class: "mise-en-page", open: next(o) and "open" or nil,
    h.summary("Mise en page"), h.div(bloc) })

formulaire = (d) ->
  r = d.reglages
  h.form({ method: "post", action: lien("/doc", d.nom), id: pages.FORMULAIRE,
    class: "modele",
    h.fieldset({
      h.legend("Que mettre dans le livre ?"),
      case("mode", "sections", r.mode == "sections", "Des parties entières du livre", "radio"),
      case("mode", "periodes", r.mode == "periodes", "Des périodes de l’année", "radio"),
      case("mode", "jours", r.mode == "jours", "Des jours choisis", "radio"),
    }),
    bloc_sections(d),
    bloc_periodes(d),
    bloc_jours(d),
    h.label({ ["for"]: "profil", "Grandeur" }),
    liste_deroulante("profil", d.grandeurs, r.profil),
    mise_en_page(d),
    h.div({ class: "actions-formulaire",
      icones.bouton("creer_document", { type: "submit", class: "principal",
        name: "creer", value: "1", avec_libelle: true }),
      icones.bouton("enregistrer_choix", { type: "submit" }),
    }),
  })

-- d : { nom, titre, reglages, ordo, periodes, grandeurs, profil, erreur }.
-- Page de création d'un document à modèle : une seule colonne, sans aperçu ni gravure.
M.document = (d) ->
  tete = h.script({ src: "/confort.js", defer: "defer" }, "")
  pages.page("Nouveau document à modèle : " .. d.titre, {
    (d.erreur and pages.erreur(d.erreur) or ""),
    h.p({ h.a({ href: "/aide?page=modele-document", target: "_blank", rel: "noopener",
      "Aide : composer un document à modèle" }) }),
    h.p({ id: "resume-gravure", class: "resume", E(M.resume(d)) }),
    formulaire(d),
  }, tete)

-- d : { nom, titre, jour, pieces, exclues }.
M.pieces = (d) ->
  hors = ensemble d.exclues or {}
  bloc = { h.legend("Pièces à intégrer") }
  for _, p in ipairs d.pieces
    bloc[#bloc + 1] = case("piece", p.rang, not hors[p.rang],
      p.partie .. " — " .. (p.incipit or ("pièce " .. p.id)))
  pages.page(titre_jour(d.jour), {
    h.p({ h.a({ href: lien("/doc", d.nom), "Retour au document " .. E(d.titre) }) }),
    h.form({ method: "post", action: lien("/pieces", d.nom) .. "&amp;jour=" .. E(EscapeParam(d.jour.key)),
      h.fieldset(bloc),
      icones.bouton("enregistrer", { type: "submit" }),
    }),
    h.p({ class: "note", "Le choix vaut pour ce jour ; gardez au moins une pièce." }),
  })

M
