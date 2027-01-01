-- Pages HTML du suivi git (sans logique de dépôt).

h = require("scriptorium.web.html")
pages = require("scriptorium.web.pages")
icones = require("scriptorium.web.icones")

E = pages.E

M = {}

lien_doc = (nom) ->
  "/doc?nom=" .. E(nom)

M.page_suivi = (d) ->
  corps = {
    h.p { h.a { href: lien_doc(d.nom), "Retour au document" } },
  }
  if d.erreur
    corps[#corps + 1] = pages.erreur(d.erreur)
  if d.message
    corps[#corps + 1] = h.p { class: "message", role: "status", E(d.message) }

  if not d.suivi
    corps[#corps + 1] = h.p "Ce document n’est pas encore suivi par git."
    corps[#corps + 1] = h.p "Le suivi garde l’historique des changements et permet de partager le document avec un dépôt git."
    if d.local_seul
      corps[#corps + 1] = h.form { method: "post", action: "/suivi/commencer?nom=" .. E(d.nom),
        icones.bouton("commencer_suivi", { type: "submit", class: "principal", avec_libelle: true }) }
    return pages.page("Suivi — " .. d.titre, corps)

  corps[#corps + 1] = h.dl {
    h.dt("Adresse d’origine"),
    h.dd(d.depot.adresse and d.depot.adresse != "" and E(d.depot.adresse) or h.em("aucune (dépôt local)")),
    h.dt("Branche"),
    h.dd(d.branche and E(d.branche) or h.em("aucune")),
    h.dt("Fichier principal"),
    h.dd(h.code(E(d.depot.source or "document.sil"))),
  }

  corps[#corps + 1] = h.h2 "Fichiers modifiés depuis le dernier enregistrement"
  fichiers = d.fichiers or {}
  if #fichiers == 0
    corps[#corps + 1] = h.p { class: "note", "Aucun fichier modifié." }
  else
    liste = { class: "fichiers-modifies" }
    for _, f in ipairs(fichiers)
      liste[#liste + 1] = h.li(h.code(E(f.chemin)) .. " — " .. E(f.genre or "modifié"))
    corps[#corps + 1] = h.ul(liste)

  if d.local_seul
    corps[#corps + 1] = h.h2 "Réglages"
    corps[#corps + 1] = h.form { method: "post", action: "/suivi/reglages?nom=" .. E(d.nom),
      h.label { ["for"]: "source-suivie", "Fichier principal" },
      h.select({ id: "source-suivie", name: "source" }, (() ->
        options = {}
        sils = d.sils or {}
        source = d.depot.source or "document.sil"
        vu = false
        for _, nom in ipairs(sils)
          if nom == source
            vu = true
          options[#options + 1] = h.option { value: E(nom), selected: nom == source and "selected" or nil, E(nom) }
        if not vu
          options[#options + 1] = h.option { value: E(source), selected: "selected", E(source) }
        return options
      )()),
      h.label {
        h.input { type: "checkbox", name: "confirmer", value: "1", checked: d.depot.confirmer and "checked" or nil },
        " Me demander confirmation avant de graver une version récupérée" },
      icones.bouton("enregistrer_reglages", { type: "submit", class: "principal", avec_libelle: true }),
    }

  if d.erreur_etat
    corps[#corps + 1] = h.p { class: "note", "État du dépôt illisible : " .. E(d.erreur_etat) }

  pages.page("Suivi — " .. d.titre, corps)

M.encart_confirmation = (nom) ->
  h.div { class: "erreur confirmation-gravure", role: "alert",
    h.p { h.strong("Confirmation demandée avant de graver.") },
    h.p "Ce document a été récupéré depuis un dépôt partagé. Un document peut contenir des programmes qui s’exécutent à la gravure. N’acceptez que si vous faites confiance à sa provenance.",
    h.form { method: "post", action: "/suivi/confirmer?nom=" .. E(nom),
      icones.bouton("confirmer_gravure", { type: "submit", class: "principal", avec_libelle: true }) },
  }

encoder_url = (s) ->
  (tostring(s)\gsub("([^%w%-%._~])", (c) -> string.format("%%%02X", string.byte(c))))

M.erreur_recuperation = (message, adresse) ->
  href = "/"
  if type(adresse) == "string" and adresse != ""
    href = "/?adresse=" .. encoder_url(adresse)
  pages.page("Récupération impossible", {
    pages.erreur(message),
    h.p { h.a { href: href, "Retour à l’accueil" } },
  }, nil, "documents")

return M
