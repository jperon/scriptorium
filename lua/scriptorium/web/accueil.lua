-- Page d'accueil : les documents et le formulaire « Nouveau document ».

local h = require("scriptorium.web.html")
local documents = require("scriptorium.web.documents")
local modeles = require("scriptorium.web.modeles")
local pages = require("scriptorium.web.pages")

local E, lien = pages.E, pages.lien

local M = {}

local function genre (d)
  if d.type == "libre" then
    return "Document libre"
  end
  if d.editable then
    return "Modele"
  end
  return "Modele (à créer)"
end

local function formulaire (chemin, d, contenu)
  local f = { method = "post", action = lien(chemin, d.nom) }
  for _, bloc in ipairs(contenu) do
    f[#f + 1] = bloc
  end
  return h.form(f)
end

local function menu (d)
  return h.details { class = "menu",
    h.summary { ["aria-label"] = "Autres actions sur « " .. E(d.titre) .. " »", "Autres actions" },
    h.div {
      formulaire("/renommer", d, {
        h.label { "Nouveau titre ",
          h.input { type = "text", name = "titre", value = E(d.titre), required = "required",
            maxlength = "100" } },
        h.button { type = "submit", "Renommer" },
      }),
      formulaire("/dupliquer", d, { h.button { type = "submit", "Dupliquer" } }),
      formulaire("/corbeille", d, { h.button { type = "submit", class = "danger",
        "Mettre à la corbeille" } }),
    },
  }
end

-- Hors de la boucle locale, un document éditable (libre ou modele créé) ne
-- s'ouvre pas.
local function actions (d, local_seul)
  if d.editable and not local_seul then
    return h.p { class = "note", "S’ouvre seulement sur l’ordinateur où tourne Scriptorium." }
  end
  local libelle = d.type == "modele" and not d.editable and "Continuer" or "Ouvrir"
  return h.div { class = "actions-ligne",
    h.a { class = "bouton", href = lien("/doc", d.nom), libelle },
    d.pdf and h.a { class = "bouton", href = lien("/pdf", d.nom) .. "&amp;apercu=1", "PDF" } or "",
    menu(d),
  }
end

local function document (d, local_seul)
  local titre = E(d.titre)
  if not d.editable or local_seul then
    titre = h.a { href = lien("/doc", d.nom), titre }
  end
  return h.li { class = "document",
    h.h3(titre),
    h.p { class = "note",
      E(genre(d)) .. " · modifié le " .. E(documents.date(d.modifie)) .. " · "
        .. E(pages.etats[d.etat] or d.etat) },
    actions(d, local_seul),
  }
end

local function liste (d)
  if #d.documents == 0 then
    return h.p("Aucun document pour l’instant : choisissez un modèle ci-dessous et donnez-lui un titre.")
  end
  local r = { class = "documents" }
  for _, doc in ipairs(d.documents) do
    r[#r + 1] = document(doc, d.local_seul)
  end
  return h.ul(r)
end

local function carte (modele, coche)
  return h.label { class = "carte",
    h.input { type = "radio", name = "modele", value = modele.id,
      checked = coche and "checked" or nil,
      ["data-genre"] = modele.genre },
    h.strong(E(modele.nom)),
    h.span { class = "note", E(modele.explication) },
  }
end

local function choix_grandeur (grandeurs)
  local options = { id = "profil", name = "profil" }
  for _, g in ipairs(grandeurs) do
    options[#options + 1] = h.option { value = E(g[1]), E(g[2]) }
  end
  return h.div { class = "choix-grandeur",
    h.label { ["for"] = "profil", "Grandeur du modele" }, h.select(options) }
end

local function sans_modele (racine)
  return h.div {
    h.p("Les données du modele n'ont pas été trouvées : le modele n’est pas proposé."),
    h.details {
      h.summary("Détail"),
      h.div { h.p { "Placez les dossiers cache/, ordo/, profils/ et ressources/ dans "
        .. E(racine) .. ", ou indiquez leur dossier avec l’option --donnees au lancement." } },
    },
  }
end

local function nouveau (d)
  local modele = #d.grandeurs > 0
  local cartes = { class = "cartes" }
  for _, modele in ipairs(modeles.liste) do
    local offert
    if modele.genre == "libre" then
      offert = d.local_seul
    else
      offert = modele
    end
    if offert then
      cartes[#cartes + 1] = carte(modele, #cartes == 0)
    end
  end
  if #cartes == 0 then
    return sans_modele(d.racine)
  end
  return h.div {
    h.form { method = "post", action = "/documents", class = "nouveau",
      h.label { ["for"] = "titre", "Titre" },
      h.input { type = "text", id = "titre", name = "titre", required = "required",
        maxlength = "100", placeholder = "Messe de Noël", autocomplete = "off" },
      h.fieldset { h.legend("Modèle"), h.div(cartes) },
      modele and choix_grandeur(d.grandeurs) or "",
      h.button { type = "submit", class = "principal", "Créer" },
    },
    modele and "" or sans_modele(d.racine),
  }
end

-- d : { documents, grandeurs, local_seul, racine, jete }.
function M.accueil (d)
  return pages.page("Documents", {
    d.jete and h.p { class = "message", role = "status",
      "Le document a été mis à la corbeille. Rien n’est effacé : il se trouve dans le dossier "
        .. E(d.jete) } or "",
    #d.documents > 0 and h.p { class = "actions-ligne",
      h.a { class = "bouton", href = "#nouveau-document", "Nouveau document" } } or "",
    h.h2("Vos documents"),
    liste(d),
    h.h2({ id = "nouveau-document" }, "Nouveau document"),
    nouveau(d),
  }, nil, "documents")
end

function M.confirmer_corbeille (nom, titre)
  return pages.page("Mettre à la corbeille ?", {
    h.p("« " .. E(titre) .. " » quittera la liste. Son dossier sera déplacé dans la corbeille, "
      .. "sans rien effacer."),
    h.form { method = "post", action = lien("/corbeille", nom),
      h.button { type = "submit", name = "confirme", value = "1", class = "danger",
        "Mettre à la corbeille" } },
    h.p { h.a { href = "/", "Annuler" } },
  })
end

return M
