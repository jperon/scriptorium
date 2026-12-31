-- Page d'accueil : les documents et le formulaire « Nouveau document ».

h = require "scriptorium.web.html"
documents = require "scriptorium.web.documents"
icones = require "scriptorium.web.icones"
modeles = require "scriptorium.web.modeles"
pages = require "scriptorium.web.pages"

E, lien = pages.E, pages.lien

M = {}

genre = (d) ->
  if d.type == "libre"
    return "Document libre"
  if d.editable
    return "Document à modèle"
  "Document à modèle (à créer)"

formulaire = (chemin, d, contenu) ->
  f = { method: "post", action: lien(chemin, d.nom) }
  for _, bloc in ipairs contenu
    f[#f + 1] = bloc
  h.form f

menu = (d) ->
  h.details { class: "menu",
    h.summary { ["aria-label"]: "Autres actions sur « " .. E(d.titre) .. " »", "Autres actions" },
    h.div {
      formulaire("/renommer", d, {
        h.label { "Nouveau titre ",
          h.input { type: "text", name: "titre", value: E(d.titre), required: "required",
            maxlength: "100" } },
        icones.bouton("renommer", { type: "submit" }),
      }),
      formulaire("/dupliquer", d, { icones.bouton("dupliquer", { type: "submit" }) }),
      formulaire("/corbeille", d, { icones.bouton("corbeille", { type: "submit", class: "danger" }) }),
    },
  }

-- Hors de la boucle locale, un document éditable (libre ou document à modèle
-- créé) ne s'ouvre pas.
actions = (d, local_seul) ->
  if d.editable and not local_seul
    return h.p { class: "note", "S’ouvre seulement sur l’ordinateur où tourne Scriptorium." }
  libelle = d.type == "modele" and not d.editable and "Continuer" or "Ouvrir"
  h.div { class: "actions-ligne",
    h.a({ class: "bouton", href: lien("/doc", d.nom), libelle }),
    (d.pdf and h.a({ class: "bouton", href: lien("/pdf", d.nom) .. "&amp;apercu=1", "PDF" }) or ""),
    menu(d),
  }

document = (d, local_seul) ->
  titre = E d.titre
  if not d.editable or local_seul
    titre = h.a { href: lien("/doc", d.nom), titre }
  h.li { class: "document",
    h.h3(titre),
    h.p { class: "note",
      E(genre(d)) .. " · modifié le " .. E(documents.date(d.modifie)) .. " · " .. E(pages.etats[d.etat] or d.etat) },
    actions(d, local_seul),
  }

liste = (d) ->
  if #d.documents == 0
    return h.p "Aucun document pour l’instant : choisissez un modèle ci-dessous et donnez-lui un titre."
  r = { class: "documents" }
  for _, doc in ipairs d.documents
    r[#r + 1] = document doc, d.local_seul
  h.ul r

carte = (modele, coche) ->
  h.label { class: "carte",
    h.input { type: "radio", name: "modele", value: modele.id,
      checked: coche and "checked" or nil,
      ["data-genre"]: modele.genre },
    h.strong(E(modele.nom)),
    h.span { class: "note", E(modele.explication) },
  }

choix_grandeur = (grandeurs) ->
  options = { id: "profil", name: "profil" }
  for _, g in ipairs grandeurs
    options[#options + 1] = h.option { value: E(g[1]), E(g[2]) }
  h.div { class: "choix-grandeur",
    h.label({ ["for"]: "profil", "Grandeur du document" }), h.select(options) }

sans_modele = (racine) ->
  h.div {
    h.p "Les données du modèle n'ont pas été trouvées : le modèle n’est pas proposé.",
    h.details {
      h.summary "Détail",
      h.div { h.p { "Placez les dossiers cache/, ordo/, profils/ et ressources/ dans " .. E(racine) .. ", ou indiquez leur dossier avec l’option --donnees au lancement." } },
    },
  }

nouveau = (d) ->
  avec_modele = #d.grandeurs > 0
  cartes = { class: "cartes" }
  for _, modele in ipairs modeles.liste
    local offert
    if modele.genre == "libre"
      offert = d.local_seul
    else
      offert = avec_modele
    if offert
      cartes[#cartes + 1] = carte modele, #cartes == 0
  if #cartes == 0
    return sans_modele d.racine
  h.div {
    h.form { method: "post", action: "/documents", class: "nouveau",
      h.label { ["for"]: "titre", "Titre" },
      h.input { type: "text", id: "titre", name: "titre", required: "required",
        maxlength: "100", placeholder: "Messe de Noël", autocomplete: "off" },
      h.fieldset { h.legend("Modèle"), h.div(cartes) },
      avec_modele and choix_grandeur(d.grandeurs) or "",
      icones.bouton("creer", { type: "submit", class: "principal", avec_libelle: true }),
    },
    avec_modele and "" or sans_modele(d.racine),
  }

-- d : { documents, grandeurs, local_seul, racine, jete }.
M.accueil = (d) ->
  pages.page "Documents", {
    d.jete and h.p({ class: "message", role: "status",
      "Le document a été mis à la corbeille. Rien n’est effacé : il se trouve dans le dossier " .. E(d.jete) }) or "",
    #d.documents > 0 and h.p({ class: "actions-ligne",
      h.a { class: "bouton", href: "#nouveau-document", "Nouveau document" } }) or "",
    h.h2 "Vos documents",
    liste(d),
    h.h2({ id: "nouveau-document" }, "Nouveau document"),
    nouveau(d),
  }, nil, "documents"

M.confirmer_corbeille = (nom, titre) ->
  pages.page "Mettre à la corbeille ?", {
    h.p "« " .. E(titre) .. " » quittera la liste. Son dossier sera déplacé dans la corbeille, sans rien effacer.",
    h.form { method: "post", action: lien("/corbeille", nom),
      icones.bouton("confirmer_corbeille", { type: "submit", name: "confirme",
        value: "1", class: "danger", avec_libelle: true }) },
    h.p { h.a { href: "/", "Annuler" } },
  }

M
