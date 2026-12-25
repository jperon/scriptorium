-- Pages d'un modele : choix du contenu, mise en page, pièces d'un jour.

local h = require("scriptorium.web.html")
local donnees = require("scriptorium.web.donnees")
local pages = require("scriptorium.web.pages")

local E, case, lien = pages.E, pages.case, pages.lien

local M = {}

-- Ce que recouvre chaque section de l'ordo ; une section inconnue n'a que son
-- titre latin.
local EXPLICATIONS = {
  ["proprium-de-tempore"] = "dimanches et fêtes du temps liturgique (Avent, Noël, Carême, Pâques…)",
  ["commune-sanctorum"] = "chants communs à une même famille de saints (apôtres, martyrs…)",
  ["proprium-sanctorum"] = "fêtes des saints, à date fixe",
  ["missae-votivae"] = "messes de circonstance : mariage, défunts, dévotions…",
  kyriale = "chants de l’ordinaire : Kyrie, Gloria, Credo, Sanctus, Agnus Dei",
  ["toni-gloria-patri"] = "tons du « Gloria Patri » chanté à l’introït",
  ["toni-communes"] = "tons des oraisons, des lectures, des préfaces et des réponses",
  ["missae-pro-aliquibus-locis"] = "messes propres à certains lieux",
}

-- Titre d'un jour, espaces insécables ordinaires. Une seule valeur rendue :
-- gsub en rend deux, que la fin d'une liste d'arguments garderait.
local function titre_jour (jour)
  local titre = (jour.title or jour.key):gsub("\194\160", " ")
  return titre
end

local function ensemble (liste)
  local r = {}
  for _, v in ipairs(liste) do
    r[v] = true
  end
  return r
end

-- Case d'une section ; « data-entier » marque celles du livre entier.
local function case_section (nom, section, coche)
  local explication = EXPLICATIONS[section.id]
  return h.label {
    h.input { type = "checkbox", name = nom, value = E(section.id),
      checked = coche and "checked" or nil,
      ["data-entier"] = not section.optional and "1" or nil },
    " " .. E(section.title),
    explication and h.span { class = "note", " — " .. E(explication) } or "",
  }
end

local function bloc_sections (d)
  local choisies = ensemble(d.reglages.sections)
  local cases = { h.legend("Parties du modele") }
  for _, s in ipairs(d.ordo.sections) do
    cases[#cases + 1] = case_section("section", s, choisies[s.id])
  end
  return h.div { class = "bloc-sections", h.fieldset(cases) }
end

local function bloc_periodes (d)
  local choisies, annexes = ensemble(d.reglages.periodes), ensemble(d.reglages.annexes)
  local noms = {}
  for periode in pairs(d.periodes) do
    noms[#noms + 1] = periode
  end
  table.sort(noms)
  local cases = { h.legend("Périodes de l’année") }
  for _, periode in ipairs(noms) do
    local titre = d.periodes[periode].titre
    cases[#cases + 1] = case("periode", periode, choisies[periode],
      titre and (titre .. " (" .. periode .. ")") or periode)
  end
  local jointes = { h.legend("Ajouter aussi, en entier") }
  for _, s in ipairs(d.ordo.sections) do
    if s.id ~= donnees.TEMPS then
      jointes[#jointes + 1] = case_section("annexe", s, annexes[s.id])
    end
  end
  return h.div { class = "bloc-periodes", h.fieldset(cases), h.fieldset(jointes) }
end

local function ligne_jour (jour, coche, exclues)
  local hors = exclues and #exclues or 0
  return h.div { class = "jour", ["data-recherche"] = E(titre_jour(jour) .. " " .. jour.key),
    case("jour", jour.key, coche, titre_jour(jour)),
    -- Un bouton : le choix en cours est enregistré avant d'ouvrir les pièces.
    h.button { type = "submit", class = "lien", name = "pieces", value = E(jour.key),
      title = "Enregistre, puis montre les pièces de ce jour",
      "pièces" .. (hors > 0 and (" (" .. hors .. " retirée(s))") or "") },
  }
end

local function section_jours (section, choisis, exclues)
  local n, lignes = 0, {}
  for _, j in ipairs(section.days or {}) do
    n = n + (choisis[j.key] and 1 or 0)
    lignes[#lignes + 1] = ligne_jour(j, choisis[j.key], exclues[j.key])
  end
  if #lignes == 0 then
    return
  end
  -- Une section où un jour est choisi reste dépliée.
  return h.details { open = n > 0 and "open" or nil,
    h.summary { E(section.title),
      h.span { class = "compte-section", n > 0 and (" (" .. n .. " choisi(s))") or "" } },
    h.div(lignes),
  }
end

local function bloc_jours (d)
  local choisis = ensemble(d.reglages.jours)
  local bloc = { h.legend("Jours"),
    h.div { id = "recherche-jours", hidden = "hidden",
      h.label { ["for"] = "chercher-jour", "Chercher un jour" },
      h.input { type = "search", id = "chercher-jour", autocomplete = "off",
        placeholder = "Nativitate, Paschæ, Adv…" },
      h.p { id = "aucun-jour", class = "note", hidden = "hidden", "Aucun jour ne correspond." },
    },
    h.p { id = "compte-jours", class = "note", role = "status",
      E(M.compte(#d.reglages.jours, "jour", "choisi")) },
    h.p { class = "note", "« pièces » permet de retirer des chants d’un jour ; "
      .. "ce retrait vaut aussi pour les parties et les périodes." },
  }
  for _, s in ipairs(d.ordo.sections) do
    bloc[#bloc + 1] = section_jours(s, choisis, d.reglages.exclues)
  end
  return h.div { class = "bloc-jours", h.fieldset(bloc) }
end

-- « 3 jours choisis », « aucune période choisie »… (même règle dans
-- web/src/recherche.js).
function M.compte (n, chose, choisi)
  local e = chose == "jour" and "" or "e"
  if n == 0 then
    return (e == "" and "aucun " or "aucune ") .. chose .. " " .. choisi .. e
  end
  local s = n > 1 and "s" or ""
  return n .. " " .. chose .. s .. " " .. choisi .. e .. s
end

local function livre_entier (d)
  local choisies = ensemble(d.reglages.sections)
  for _, s in ipairs(d.ordo.sections) do
    if not s.optional and not choisies[s.id] then
      return false
    end
  end
  return true
end

local function resume_livre (n, singulier, pluriel, vide)
  if n == 0 then
    return vide
  end
  return "Le livre contiendra " .. n .. " " .. (n > 1 and pluriel or singulier) .. "."
end

-- La ligne qui dit, avant de créer, ce que contiendra le livre.
function M.resume (d)
  local r = d.reglages
  if r.mode == "jours" then
    return resume_livre(#r.jours, "jour", "jours", "Aucun jour choisi pour l’instant.")
  elseif r.mode == "periodes" then
    return resume_livre(#r.periodes, "période", "périodes",
      "Aucune période choisie pour l’instant.")
  elseif livre_entier(d) then
    return "Le livre contiendra tout le modele (première gravure : plusieurs heures)."
  end
  return resume_livre(#r.sections, "partie", "parties", "Aucune partie choisie pour l’instant.")
end

local function liste_deroulante (nom, choix, choisi)
  local options = { id = nom, name = nom }
  for _, c in ipairs(choix) do
    options[#options + 1] = h.option { value = E(c[1]), selected = c[1] == choisi and "selected" or nil,
      E(c[2]) }
  end
  return h.select(options)
end

-- Mise en page, repliée tant qu'aucun réglage ne diffère ; les valeurs de la
-- grandeur choisie sont en filigrane.
local function mise_en_page (d)
  local o, profil = d.reglages.options, d.profil
  local formats = { { "", "Celui de la grandeur" } }
  for _, c in ipairs(donnees.formats) do
    formats[#formats + 1] = { c[1], c[1] .. " (" .. c[2] .. " × " .. c[3] .. " mm)" }
  end
  formats[#formats + 1] = { "libre", "Autre (à préciser)" }
  local bloc = {
    h.p { class = "note", "Un champ vide garde la valeur habituelle, affichée en gris." },
    h.label { ["for"] = "format", "Format de page" }, liste_deroulante("format", formats, o.format or ""),
  }
  local m = profil.margins
  local defauts = { largeur = profil.format.width, hauteur = profil.format.height, haut = m.top,
    bas = m.bottom, gauche = m.left, droite = m.right, corps = profil.font.size, notation = 100 }
  for _, c in ipairs(donnees.champs) do
    bloc[#bloc + 1] = h.label { ["for"] = c.nom, E(c.libelle) }
    bloc[#bloc + 1] = h.input { type = "number", id = c.nom, name = c.nom, min = c.min, max = c.max,
      step = "any", value = E(o[c.nom] or ""), placeholder = E(defauts[c.nom]) }
  end
  return h.details { class = "mise-en-page", open = next(o) and "open" or nil,
    h.summary("Mise en page"), h.div(bloc) }
end

local function formulaire (d)
  local r = d.reglages
  return h.form { method = "post", action = lien("/doc", d.nom), id = pages.FORMULAIRE,
    class = "modele",
    h.fieldset {
      h.legend("Que mettre dans le livre ?"),
      case("mode", "sections", r.mode == "sections", "Des parties entières du modele", "radio"),
      case("mode", "periodes", r.mode == "periodes", "Des périodes de l’année", "radio"),
      case("mode", "jours", r.mode == "jours", "Des jours choisis", "radio"),
    },
    bloc_sections(d),
    bloc_periodes(d),
    bloc_jours(d),
    h.label { ["for"] = "profil", "Grandeur" },
    liste_deroulante("profil", d.grandeurs, r.profil),
    mise_en_page(d),
    h.div { class = "actions-formulaire",
      h.button { type = "submit", class = "principal", name = "creer", value = "1",
        "Créer le document" },
      h.button { type = "submit", "Enregistrer les choix" },
    },
  }
end

-- d : { nom, titre, reglages, ordo, periodes, grandeurs, profil, erreur }.
-- Page de création d'un modele : une seule colonne, sans aperçu ni gravure.
function M.document (d)
  local tete = h.script({ src = "/confort.js", defer = "defer" }, "")
  return pages.page("Nouveau modele : " .. d.titre, {
    d.erreur and pages.erreur(d.erreur) or "",
    h.p { h.a { href = "/aide?page=modele", target = "_blank", rel = "noopener",
      "Aide : composer un modele" } },
    h.p { id = "resume-gravure", class = "resume", E(M.resume(d)) },
    formulaire(d),
  }, tete)
end

-- d : { nom, titre, jour, pieces, exclues }.
function M.pieces (d)
  local hors = ensemble(d.exclues or {})
  local bloc = { h.legend("Pièces à intégrer") }
  for _, p in ipairs(d.pieces) do
    bloc[#bloc + 1] = case("piece", p.rang, not hors[p.rang],
      p.partie .. " — " .. (p.incipit or ("pièce " .. p.id)))
  end
  return pages.page(titre_jour(d.jour), {
    h.p { h.a { href = lien("/doc", d.nom), "Retour au document " .. E(d.titre) } },
    h.form { method = "post", action = lien("/pieces", d.nom) .. "&amp;jour=" .. E(EscapeParam(d.jour.key)),
      h.fieldset(bloc),
      h.button { type = "submit", "Enregistrer" },
    },
    h.p { class = "note", "Le choix vaut pour ce jour ; gardez au moins une pièce." },
  })
end

return M
