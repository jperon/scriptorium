-- Pages HTML du suivi git (sans logique de dépôt).

h = require("scriptorium.web.html")
pages = require("scriptorium.web.pages")
icones = require("scriptorium.web.icones")
suivi = require("scriptorium.web.suivi")

E = pages.E

M = {}

formulaire_publier = (nom, jeton_retenu, utilisateur) ->
  form = { method: "post", action: "/suivi/publier?nom=" .. E(nom) }
  unless jeton_retenu
    form[#form + 1] = h.label { ["for"]: "jeton-pub", "Jeton d’accès (si le site le demande)" }
    form[#form + 1] = h.input { type: "password", id: "jeton-pub", name: "jeton", autocomplete: "off" }
    form[#form + 1] = h.label { ["for"]: "util-pub", "Nom d’utilisateur (si nécessaire)" }
    form[#form + 1] = h.input { type: "text", id: "util-pub", name: "utilisateur", value: E(utilisateur or "") }
  else
    form[#form + 1] = h.p { class: "note", "Un jeton est retenu pour ce site." }
    form[#form + 1] = h.input { type: "hidden", name: "jeton_retenu", value: "1" }
  form[#form + 1] = h.label {
    h.input { type: "checkbox", name: "retenir", value: "1", checked: "checked" },
    " Retenir le jeton jusqu’à la fermeture de Scriptorium"
  }
  form[#form + 1] = h.div {
    h.button { type: "submit", class: "principal", "Publier le document" }
  }
  form

lien_doc = (nom) ->
  "/doc?nom=" .. E(nom)

lien_suivi = (nom) ->
  "/suivi/git?nom=" .. E(nom)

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

M.encart_confirmation = (nom) ->
  h.div { class: "erreur confirmation-gravure", role: "alert",
    h.p { h.strong("Confirmation demandée avant de graver.") },
    h.p "Ce document a été récupéré depuis un dépôt partagé. Un document peut contenir des programmes qui s’exécutent à la gravure. N’acceptez que si vous faites confiance à sa provenance.",
    h.form { method: "post", action: "/suivi/confirmer?nom=" .. E(nom),
      icones.bouton("confirmer_gravure", { type: "submit", class: "principal", avec_libelle: true }) },
  }

libelle_genre = (genre) ->
  switch genre
    when "nouveau"
      "nouveau"
    when "supprime"
      "supprimé"
    when "renomme"
      "renommé"
    when "conflit"
      "conflit"
    else
      "modifié"

genre_classe = (genre) ->
  switch genre
    when "nouveau"
      "genre-nouveau"
    when "supprime"
      "genre-supprime"
    when "renomme"
      "genre-renomme"
    when "conflit"
      "genre-conflit"
    else
      "genre-modifie"

peut_abandonner = (genre) ->
  genre != "nouveau"

date_locale = (temps) ->
  if type(temps) != "number" or temps <= 0
    return "date inconnue"
  t = os.date("*t", temps)
  string.format("%04d-%02d-%02d %02d:%02d", t.year, t.month, t.day, t.hour, t.min)

rendu_diff = (diff) ->
  texte = diff and diff.texte or ""
  fichiers = diff and diff.fichiers or {}
  if texte == "" and #fichiers == 0
    return h.p { class: "note", "Aucune différence." }
  blocs = {}
  if diff and diff.tronque
    blocs[#blocs + 1] = h.p { class: "note", "Affichage tronqué : le détail est trop grand." }
  if #fichiers > 0
    resume = { class: "diff-resume" }
    for _, f in ipairs(fichiers)
      nom = f.chemin or ""
      etiquette = if f.ancien and f.ancien != "" and f.ancien != nom
        (f.ancien .. " → " .. nom)
      else
        nom
      meta = if f.binaire
        " (fichier binaire)"
      else
        " (+" .. tostring(f.ajouts or 0) .. " / -" .. tostring(f.retraits or 0) .. ")"
      resume[#resume + 1] = h.li(h.code(E(etiquette)) .. E(meta))
    blocs[#blocs + 1] = h.ul(resume)
  if texte != ""
    lignes = { class: "diff" }
    dans_entete = false
    for ligne in (texte .. "\n")\gmatch("(.-)\n")
      cls = "diff-ctx"
      prefixe = ligne\sub(1, 1)
      if ligne\match("^diff ")
        dans_entete = true
        cls = "diff-meta"
      elseif ligne\match("^@@")
        dans_entete = false
        cls = "diff-hunk"
      elseif dans_entete and ((ligne\match("^%+%+%+") or ligne\match("^%-%-%-") or ligne\match("^index ") or ligne\match("^Binary ") or ligne\match("^new file ") or ligne\match("^deleted file ") or ligne\match("^rename ") or ligne\match("^old mode ") or ligne\match("^new mode ") or ligne\match("^similarity ") or ligne\match("^dissimilarity ")))
        cls = "diff-meta"
      elseif prefixe == "+"
        cls = "diff-add"
      elseif prefixe == "-"
        cls = "diff-del"
      elseif ligne\match("^Binary ") or ligne\match("^\\ No newline")
        cls = "diff-meta"
      lignes[#lignes + 1] = h.div { class: cls, E(ligne) }
    blocs[#blocs + 1] = h.div(lignes)
  return h.div(blocs)

style_diff = [[
.diff{border:1px solid var(--bordure);border-radius:var(--rayon-petit);overflow:auto;background:var(--fond-champ);font-family:var(--police-chasse);font-size:.8rem;line-height:1.45;margin:var(--espace-3) 0}
.diff>div{padding:0 .5rem;white-space:pre-wrap;overflow-wrap:anywhere;border-left:4px solid transparent}
.diff>div.diff-add{background:light-dark(#eaf6ea,#1f3a24);border-left-color:#3a8a3a;color:var(--texte)}
.diff>div.diff-del{background:light-dark(#fdeaea,#3a2020);border-left-color:#c44;color:var(--texte)}
.diff>div.diff-hunk{background:var(--fond-doux);color:var(--texte-doux);border-left-color:transparent}
.diff>div.diff-meta{color:var(--texte-doux);border-left-color:transparent}
.diff-resume{margin:var(--espace-2) 0}
.genre-nouveau{color:light-dark(#256b2b,#7bc47f);font-weight:600}
.genre-supprime{color:light-dark(#9b1c1c,#f19595);font-weight:600}
.genre-renomme{color:light-dark(#8a5100,#e0a44a);font-weight:600}
.genre-conflit{color:light-dark(#9b1c1c,#f19595);font-weight:700}
.genre-modifie{color:var(--texte-doux);font-weight:600}
.liste-fichiers{list-style:none;padding:0;margin:var(--espace-2) 0}
.liste-fichiers li{padding:.2rem 0;border-bottom:1px solid var(--fond-doux);display:flex;flex-wrap:wrap;gap:.3rem .6rem;align-items:baseline}
.liste-fichiers .chemin{font-family:var(--police-chasse);font-size:.9rem}
.actions-ligne{margin-left:auto;display:flex;gap:.4rem;flex-wrap:wrap;align-items:baseline}
.form-ligne{display:inline;margin:0}
.bloc-conflit{border:1px solid var(--erreur);border-left:4px solid var(--erreur);background:var(--erreur-fond);padding:var(--espace-3);border-radius:var(--rayon-petit);margin:var(--espace-3) 0}
.historique-versions li{padding:.2rem 0}
]]

M.style_diff = style_diff

M.page_suivi = (d) ->
  corps = {
    h.style(style_diff),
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
      auteur = d.auteur or { nom: "", courriel: "" }
      corps[#corps + 1] = h.form { method: "post", action: "/suivi/commencer?nom=" .. E(d.nom),
        h.p { class: "note", "L’état actuel du document deviendra la première version." },
        h.label { ["for"]: "nom-auteur-suivi", "Votre nom" },
        h.input { type: "text", id: "nom-auteur-suivi", name: "nom_auteur", value: E(auteur.nom or ""), autocomplete: "name" },
        h.label { ["for"]: "courriel-auteur-suivi", "Votre courriel" },
        h.input { type: "text", id: "courriel-auteur-suivi", name: "courriel", value: E(auteur.courriel or ""), autocomplete: "email" },
        h.p { class: "note", "Ce nom et ce courriel seront publics dans l’historique du document." },
        h.details {
          h.summary "Réglages avancés",
          h.label { ["for"]: "principale-suivi", "Nom de la branche principale" },
          h.input { type: "text", id: "principale-suivi", name: "principale", value: "main" },
        },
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

  corps[#corps + 1] = h.h2 "Modifications en cours"
  fichiers = d.fichiers or {}
  if #fichiers == 0
    corps[#corps + 1] = h.p { class: "note", "Aucun fichier modifié." }
  else
    id_form_enregistrement = "form-enregistrement"
    abandonnables = {}
    corps[#corps + 1] = (() ->
      liste = { class: "liste-fichiers" }
      for _, f in ipairs(fichiers)
        chemin = f.chemin or ""
        actions = { class: "actions-ligne" }
        actions[#actions + 1] = h.a { href: "/suivi/differences?nom=" .. E(d.nom) .. "&chemin=" .. encoder_url(chemin), "Voir les différences" }
        if peut_abandonner(f.genre)
          abandonnables[#abandonnables + 1] = chemin
          actions[#actions + 1] = h.form { method: "post", action: "/suivi/abandonner-confirmer?nom=" .. E(d.nom), class: "form-ligne",
            h.input { type: "hidden", name: "chemin", value: E(chemin) }
            h.button { type: "submit", class: "discret danger", "Abandonner" }
          }
        else
          actions[#actions + 1] = h.span { class: "note", "Nouveau : abandon impossible (pas encore enregistré)." }
        contenu_label = {
          h.input { type: "checkbox", name: "chemin", value: E(chemin), checked: "checked", form: id_form_enregistrement },
          " ",
          h.span { class: "chemin", E((f.ancien and f.ancien != "" and (f.ancien .. " → " .. chemin) or chemin)) },
          " ",
          h.span { class: genre_classe(f.genre), E(libelle_genre(f.genre)) },
        }
        liste[#liste + 1] = h.li {
          h.label(contenu_label),
          h.span(actions),
        }
      h.ul(liste)
    )()
    corps[#corps + 1] = h.p { h.a { href: "/suivi/differences?nom=" .. E(d.nom), "Voir toutes les différences" } }
    corps[#corps + 1] = h.form { id: id_form_enregistrement, method: "post", action: "/suivi/enregistrer?nom=" .. E(d.nom),
      h.fieldset {
        h.legend "Enregistrer une version (commit)"
        h.p { class: "note", "Enregistre les fichiers cochés dans l’historique du dépôt. Rien n’est envoyé automatiquement." }
        h.label { ["for"]: "message-version", "Message (obligatoire, une ligne, 200 caractères au plus)" }
        h.input { type: "text", id: "message-version", name: "message", maxlength: "200", required: "required", value: E(d.message_brouillon or "") }
        h.label { ["for"]: "detail-version", "Détail (facultatif)" }
        h.textarea { id: "detail-version", name: "detail", rows: "3", cols: "60", E(d.detail_brouillon or "") }
        h.label { ["for"]: "auteur-nom", "Votre nom (public dans l’historique)" }
        h.input { type: "text", id: "auteur-nom", name: "nom_auteur", value: E(d.auteur and d.auteur.nom or ""), required: "required" }
        h.label { ["for"]: "auteur-courriel", "Votre courriel (public dans l’historique)" }
        h.input { type: "text", id: "auteur-courriel", name: "courriel", value: E(d.auteur and d.auteur.courriel or ""), required: "required" }
        h.p { class: "note", "Le nom et le courriel seront visibles par les personnes qui ont accès au dépôt." }
        h.button { type: "submit", class: "principal", title: "Enregistrer une version (commit)", "Enregistrer une version" }
      }
    }
    if #abandonnables > 0
      corps[#corps + 1] = h.form { method: "post", action: "/suivi/abandonner-confirmer?nom=" .. E(d.nom),
        h.fieldset {
          h.legend "Abandonner les modifications"
          h.p { class: "note", "Remet tous les fichiers modifiés (sauf les nouveaux jamais enregistrés) à l’état de la dernière version enregistrée. C’est définitif." }
          (() ->
            champs = {}
            for _, chemin in ipairs(abandonnables)
              champs[#champs + 1] = h.input { type: "hidden", name: "chemin", value: E(chemin) }
            h.div(champs)
          )(),
          h.button { type: "submit", class: "danger", "Abandonner toutes les modifications…" }
        }
      }

  -- Branches
  corps[#corps + 1] = h.h2 "Branches"
  corps[#corps + 1] = h.p { class: "note", "Une branche est une variante du document, pour essayer sans toucher au reste." }
  if d.erreur_branches
    corps[#corps + 1] = pages.erreur(d.erreur_branches)
  else
    branches = d.branches or {}
    if #branches > 0
      liste_b = { class: "historique-versions" }
      for _, b in ipairs(branches)
        marque = ""
        if b.courante
          marque = " (branche courante)"
        if d.branche_defaut and b.nom == d.branche_defaut
          marque = marque .. " — branche principale"
        if b.avance and b.avance > 0
          marque = marque .. " — " .. tostring(b.avance) .. " version(s) pas encore envoyée(s)"
        ligne = {
          h.code(E(b.nom)),
          h.span { class: "note", " — " .. E(date_locale(b.temps)) .. " — " .. E(b.sujet or "") .. E(marque) },
        }
        unless b.courante
          form_pass = { method: "post", action: "/suivi/branche-changer?nom=" .. E(d.nom) }
          form_pass[#form_pass + 1] = h.input { type: "hidden", name: "branche", value: E(b.nom) }
          form_pass[#form_pass + 1] = h.button { type: "submit", class: "discret", "Passer sur cette branche" }
          ligne[#ligne + 1] = " "
          ligne[#ligne + 1] = h.form(form_pass)
        if not b.courante and not (d.branche_defaut and b.nom == d.branche_defaut)
          form_sup = { method: "post", action: "/suivi/branche-supprimer-confirmer?nom=" .. E(d.nom) }
          form_sup[#form_sup + 1] = h.input { type: "hidden", name: "branche", value: E(b.nom) }
          form_sup[#form_sup + 1] = h.button { type: "submit", class: "discret danger", "Supprimer…" }
          ligne[#ligne + 1] = " "
          ligne[#ligne + 1] = h.form(form_sup)
        liste_b[#liste_b + 1] = h.li(ligne)
      corps[#corps + 1] = h.ul(liste_b)

    form_creer = { method: "post", action: "/suivi/branche-creer?nom=" .. E(d.nom) }
    form_creer[#form_creer + 1] = h.label { ["for"]: "nouvelle-branche", "Nom de la nouvelle branche" }
    form_creer[#form_creer + 1] = h.input { type: "text", id: "nouvelle-branche", name: "branche", value: "" }
    form_creer[#form_creer + 1] = h.button { type: "submit", class: "principal", "Créer une branche" }
    corps[#corps + 1] = h.form(form_creer)

    -- comparer
    if #(d.branches or {}) >= 2
      form_cmp = { method: "get", action: "/suivi/comparer" }
      form_cmp[#form_cmp + 1] = h.input { type: "hidden", name: "nom", value: E(d.nom) }
      form_cmp[#form_cmp + 1] = h.p "Comparer deux branches (ce que B change par rapport à A)."
      opts_a = {}
      opts_b = {}
      for i, b in ipairs(d.branches or {})
        opts_a[#opts_a + 1] = h.option { value: E(b.nom), selected: (i == 1) and "selected" or nil, E(b.nom) }
        opts_b[#opts_b + 1] = h.option { value: E(b.nom), selected: (i == 2 or (i == 1 and #(d.branches or {}) == 1)) and "selected" or nil, E(b.nom) }
      form_cmp[#form_cmp + 1] = h.label { ["for"]: "cmp-de", "Branche A" }
      form_cmp[#form_cmp + 1] = h.select({ id: "cmp-de", name: "de" }, opts_a)
      form_cmp[#form_cmp + 1] = h.label { ["for"]: "cmp-a", "Branche B" }
      form_cmp[#form_cmp + 1] = h.select({ id: "cmp-a", name: "a" }, opts_b)
      form_cmp[#form_cmp + 1] = h.button { type: "submit", "Comparer" }
      corps[#corps + 1] = h.form(form_cmp)

  -- Échanges (distant)
  corps[#corps + 1] = h.h2 "Échanges"
  if not d.origine
    -- Section 1 : créer le dépôt partagé sur une forge.
    corps[#corps + 1] = h.h3 "Créer le dépôt partagé"
    corps[#corps + 1] = h.p { class: "note", "Crée le dépôt sur un site (GitHub, GitLab, Forgejo/Gitea), puis y publie la branche principale et votre branche de travail." }
    nom_propose = suivi.nom_propose(d.titre or d.nom)
    form_creer = { method: "post", action: "/suivi/creer-distant?nom=" .. E(d.nom) }
    form_creer[#form_creer + 1] = h.label { ["for"]: "type-forge", "Site" }
    form_creer[#form_creer + 1] = h.select({ id: "type-forge", name: "type" }, {
      h.option { value: "github", selected: "selected", "GitHub" },
      h.option { value: "gitlab", "GitLab" },
      h.option { value: "gitea", "Forgejo ou Gitea (Codeberg…)" },
    })
    form_creer[#form_creer + 1] = h.details {
      h.summary "Adresse du site (si c’est votre propre site)"
      h.label { ["for"]: "site-forge", "Adresse du site" }
      h.input { type: "text", id: "site-forge", name: "site", value: "" }
      h.p { class: "note", "Laisser vide pour utiliser le site officiel de l’hébergeur choisi." }
    }
    form_creer[#form_creer + 1] = h.label { ["for"]: "nom-depot", "Nom du dépôt" }
    form_creer[#form_creer + 1] = h.input { type: "text", id: "nom-depot", name: "nom_depot", value: E(nom_propose) }
    form_creer[#form_creer + 1] = h.label {
      h.input { type: "radio", name: "visibilite", value: "prive", checked: "checked" },
      " Dépôt privé"
    }
    form_creer[#form_creer + 1] = h.label {
      h.input { type: "radio", name: "visibilite", value: "public" },
      " Dépôt public"
    }
    form_creer[#form_creer + 1] = h.label { ["for"]: "jeton-forge", "Jeton d’accès" }
    form_creer[#form_creer + 1] = h.input { type: "password", id: "jeton-forge", name: "jeton", autocomplete: "off" }
    form_creer[#form_creer + 1] = h.label { ["for"]: "util-forge", "Nom d’utilisateur (si nécessaire)" }
    form_creer[#form_creer + 1] = h.input { type: "text", id: "util-forge", name: "utilisateur", value: "" }
    form_creer[#form_creer + 1] = h.p { class: "note", "GitHub : jeton classique avec le droit « repo », ou jeton à granularité fine avec « Administration » et « Contents » en écriture. GitLab : droits « api » et « write_repository ». Gitea : droits de création de dépôt." }
    form_creer[#form_creer + 1] = h.label {
      h.input { type: "checkbox", name: "retenir", value: "1", checked: "checked" },
      " Retenir le jeton jusqu’à la fermeture de Scriptorium"
    }
    form_creer[#form_creer + 1] = h.div {
      h.button { type: "submit", class: "principal", "Créer le dépôt partagé" }
    }
    corps[#corps + 1] = h.form(form_creer)

    -- Section 2 : dépôt déjà existant.
    corps[#corps + 1] = h.h3 "J’ai déjà un dépôt"
    corps[#corps + 1] = h.p "Indiquez l’adresse d’un dépôt partagé existant pour envoyer ou recevoir des versions."
    corps[#corps + 1] = h.form { method: "post", action: "/suivi/origine?nom=" .. E(d.nom),
      h.label { ["for"]: "adresse-origine", "Adresse du dépôt partagé (https)" }
      h.input { type: "text", id: "adresse-origine", name: "adresse", value: "" }
      h.button { type: "submit", class: "principal", "Enregistrer l’adresse" }
    }
  else
    if not d.publie and not d.fourche
      corps[#corps + 1] = h.h3 "Publier le document"
      corps[#corps + 1] = h.p { class: "note", "Le dépôt partagé est neuf et vide : publiez la branche principale et votre branche de travail pour la première fois." }
      corps[#corps + 1] = h.form(formulaire_publier(d.nom, d.jeton_origine, d.utilisateur_origine))
    corps[#corps + 1] = h.dl {
      h.dt("Adresse du dépôt partagé"),
      h.dd(h.code(E(d.origine))),
      h.dt("Branche de travail"),
      h.dd(d.branche and h.code(E(d.branche)) or h.em("aucune")),
      h.dt("Versions pas encore envoyées"),
      h.dd(E(tostring(d.non_envoyees or 0))),
    }
    if d.fourche
      corps[#corps + 1] = h.p { "Copie personnelle (fourche) : ", h.code(E(d.fourche)) }

    -- formulaire recevoir
    corps[#corps + 1] = h.h3 "Recevoir les nouveautés"
    corps[#corps + 1] = h.p { class: "note", "Récupère les nouveautés du dépôt partagé. Vos modifications non enregistrées doivent être enregistrées ou abandonnées avant." }
    form_recevoir = { method: "post", action: "/suivi/recevoir?nom=" .. E(d.nom) }
    unless d.jeton_origine
      form_recevoir[#form_recevoir + 1] = h.label { ["for"]: "jeton-recv", "Jeton d’accès (si le dépôt le demande)" }
      form_recevoir[#form_recevoir + 1] = h.input { type: "password", id: "jeton-recv", name: "jeton", autocomplete: "off" }
      form_recevoir[#form_recevoir + 1] = h.label { ["for"]: "util-recv", "Nom d’utilisateur (si nécessaire)" }
      form_recevoir[#form_recevoir + 1] = h.input { type: "text", id: "util-recv", name: "utilisateur", value: E(d.utilisateur_origine or "") }
    else
      form_recevoir[#form_recevoir + 1] = h.p { class: "note", "Un jeton est retenu pour ce dépôt (jusqu’à la fermeture de Scriptorium)." }
      form_recevoir[#form_recevoir + 1] = h.input { type: "hidden", name: "jeton_retenu", value: "1" }
    form_recevoir[#form_recevoir + 1] = h.label {
      h.input { type: "checkbox", name: "retenir", value: "1", checked: "checked" },
      " Retenir le jeton jusqu’à la fermeture de Scriptorium"
    }
    if d.fourche
      form_recevoir[#form_recevoir + 1] = h.p { class: "note", "Copie personnelle : " .. E(d.fourche) }
      if d.meme_origine_fourche
        form_recevoir[#form_recevoir + 1] = h.p { class: "note", "Le même jeton sert pour le dépôt partagé et la copie personnelle (même site)." }
      else
        unless d.jeton_fourche
          form_recevoir[#form_recevoir + 1] = h.label { ["for"]: "jeton-recv-fourche", "Jeton de la copie personnelle (si nécessaire)" }
          form_recevoir[#form_recevoir + 1] = h.input { type: "password", id: "jeton-recv-fourche", name: "jeton_fourche", autocomplete: "off" }
          form_recevoir[#form_recevoir + 1] = h.label { ["for"]: "util-recv-fourche", "Nom d’utilisateur (copie personnelle)" }
          form_recevoir[#form_recevoir + 1] = h.input { type: "text", id: "util-recv-fourche", name: "utilisateur_fourche", value: E(d.utilisateur_fourche or "") }
          form_recevoir[#form_recevoir + 1] = h.label {
            h.input { type: "checkbox", name: "retenir_fourche", value: "1", checked: "checked" },
            " Retenir le jeton de la copie personnelle"
          }
        else
          form_recevoir[#form_recevoir + 1] = h.p { class: "note", "Un jeton est retenu pour la copie personnelle." }
    form_recevoir[#form_recevoir + 1] = h.div {
      h.button { type: "submit", class: "principal", onclick: "this.disabled=true;this.textContent='En cours…';this.form.submit()", "Recevoir les nouveautés" }
    }
    corps[#corps + 1] = h.form(form_recevoir)
    if d.jeton_origine
      corps[#corps + 1] = h.form { method: "post", action: "/suivi/jeton-oublier?nom=" .. E(d.nom),
        h.input { type: "hidden", name: "adresse", value: E(d.origine) }
        h.button { type: "submit", class: "discret", "Oublier le jeton" }
      }

    -- formulaire envoyer
    corps[#corps + 1] = h.h3 "Envoyer mes versions"
    corps[#corps + 1] = h.p { class: "note", "Envoie votre branche de travail vers le dépôt. La branche principale n’est jamais envoyée directement." }
    adresse_env = d.adresse_envoi or d.origine
    jeton_env_retenu = d.fourche and d.jeton_fourche or d.jeton_origine
    utilisateur_env = d.fourche and d.utilisateur_fourche or d.utilisateur_origine
    form_envoyer = { method: "post", action: "/suivi/envoyer?nom=" .. E(d.nom) }
    unless jeton_env_retenu
      form_envoyer[#form_envoyer + 1] = h.label { ["for"]: "jeton-env", "Jeton d’accès (si le dépôt le demande)" }
      form_envoyer[#form_envoyer + 1] = h.input { type: "password", id: "jeton-env", name: "jeton", autocomplete: "off" }
      form_envoyer[#form_envoyer + 1] = h.label { ["for"]: "util-env", "Nom d’utilisateur (si nécessaire)" }
      form_envoyer[#form_envoyer + 1] = h.input { type: "text", id: "util-env", name: "utilisateur", value: E(utilisateur_env or "") }
    else
      form_envoyer[#form_envoyer + 1] = h.p { class: "note", "Un jeton est retenu pour ce dépôt (jusqu’à la fermeture de Scriptorium)." }
      form_envoyer[#form_envoyer + 1] = h.input { type: "hidden", name: "jeton_retenu", value: "1" }
    form_envoyer[#form_envoyer + 1] = h.label {
      h.input { type: "checkbox", name: "retenir", value: "1", checked: "checked" },
      " Retenir le jeton jusqu’à la fermeture de Scriptorium"
    }
    form_envoyer[#form_envoyer + 1] = h.div {
      h.button { type: "submit", class: "principal", onclick: "this.disabled=true;this.textContent='En cours…';this.form.submit()", "Envoyer mes versions" }
    }
    corps[#corps + 1] = h.form(form_envoyer)
    if jeton_env_retenu
      corps[#corps + 1] = h.form { method: "post", action: "/suivi/jeton-oublier?nom=" .. E(d.nom),
        h.input { type: "hidden", name: "adresse", value: E(adresse_env or "") }
        h.button { type: "submit", class: "discret", "Oublier le jeton" }
      }

    -- fourche
    corps[#corps + 1] = h.h3 "Ma copie personnelle (fourche)"
    corps[#corps + 1] = h.p { class: "note", "Si vous n’avez pas le droit d’écrire sur le dépôt partagé, créez votre copie personnelle (une « fourche », fork) sur le site du dépôt, puis collez ici son adresse. Les envois iront vers votre copie ; les nouveautés continueront à venir du dépôt partagé." }
    corps[#corps + 1] = h.form { method: "post", action: "/suivi/fourche?nom=" .. E(d.nom),
      h.label { ["for"]: "adresse-fourche", "Adresse de ma copie personnelle (https)" }
      h.input { type: "text", id: "adresse-fourche", name: "adresse", value: E(d.fourche or "") }
      h.button { type: "submit", "Enregistrer la copie personnelle" }
    }
    if d.fourche
      corps[#corps + 1] = h.form { method: "post", action: "/suivi/fourche-retirer?nom=" .. E(d.nom),
        h.button { type: "submit", class: "discret danger", "Retirer la copie personnelle" }
      }

  corps[#corps + 1] = h.h2 "Historique des versions"
  commits = d.commits or {}
  if #commits == 0
    corps[#corps + 1] = h.p { class: "note", "Aucune version enregistrée pour le moment." }
  else
    liste = { class: "historique-versions" }
    for _, c in ipairs(commits)
      marque = c.pousse and "" or " — pas encore envoyée"
      liste[#liste + 1] = h.li {
        h.a { href: "/suivi/version?nom=" .. E(d.nom) .. "&id=" .. E(c.id), h.code(E(c.court or c.id\sub(1, 7))) },
        " ",
        h.span(E(c.sujet or "")),
        h.span { class: "note", " — " .. E(c.auteur or "?") .. ", " .. E(date_locale(c.temps)) .. E(marque) },
      }
    corps[#corps + 1] = h.ul(liste)
    nav = {}
    page = d.page or 1
    if page > 1
      nav[#nav + 1] = h.a { href: lien_suivi(d.nom) .. "&page=" .. tostring(page - 1), "← Plus récentes" }
      nav[#nav + 1] = " "
    if d.suite
      nav[#nav + 1] = h.a { href: lien_suivi(d.nom) .. "&page=" .. tostring(page + 1), "Plus anciennes →" }
    if #nav > 0
      corps[#corps + 1] = h.p(nav)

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

M.page_version = (d) ->
  corps = {
    h.style(style_diff),
    h.p { h.a { href: lien_suivi(d.nom), "Retour au suivi" } },
  }
  c = d.commit
  if c
    corps[#corps + 1] = h.dl {
      h.dt("Version"), h.dd(h.code(E(c.id))),
      h.dt("Auteur"), h.dd(E((c.auteur or "?") .. " <" .. (c.courriel or "") .. ">")),
      h.dt("Date"), h.dd(E(date_locale(c.temps))),
      h.dt("Message"), h.dd(h.pre(E((c.sujet or "") .. ((c.corps and c.corps != "") and ("\n\n" .. c.corps) or "")))),
      h.dt("État"), h.dd(c.pousse and "déjà envoyée" or "pas encore envoyée"),
    }
  else
    corps[#corps + 1] = h.p { "Détails indisponibles pour l’identifiant ", h.code(E(d.id)), "." }
  corps[#corps + 1] = h.h2 "Différences de cette version"
  corps[#corps + 1] = rendu_diff(d.diff)

  corps[#corps + 1] = h.h2 "Actions"
  corps[#corps + 1] = h.form { method: "post", action: "/suivi/annuler?nom=" .. E(d.nom) .. "&id=" .. E(d.id),
    h.p "« Annuler cette version » crée une nouvelle version qui inverse ses changements. L’historique est conservé."
    h.label { ["for"]: "auteur-nom-ann", "Votre nom" }
    h.input { type: "text", id: "auteur-nom-ann", name: "nom_auteur", value: E(d.auteur_nom or ""), required: "required" }
    h.label { ["for"]: "auteur-courriel-ann", "Votre courriel" }
    h.input { type: "text", id: "auteur-courriel-ann", name: "courriel", value: E(d.auteur_courriel or ""), required: "required" }
    h.button { type: "submit", class: "principal", title: "Annuler cette version (revert)", "Annuler cette version" }
  }

  corps[#corps + 1] = h.form { method: "post", action: "/suivi/reculer-confirmer?nom=" .. E(d.nom) .. "&id=" .. E(d.id),
    h.p "« Revenir à cette version » remet le document à cet état et retire de l’historique les versions plus récentes. Les modifications non enregistrées seront perdues."
    h.p { class: "note", "Possible seulement si aucune version déjà envoyée ne serait retirée. Sinon, utilisez « Annuler cette version »." }
    h.button { type: "submit", class: "danger", title: "Revenir à cette version (reset)", "Revenir à cette version…" }
  }

  pages.page("Version — " .. d.titre, corps)

M.page_confirmer_abandon = (d) ->
  fichiers = d.chemins or {}
  corps = {
    h.style(style_diff),
    h.p { h.a { href: lien_suivi(d.nom), "Retour au suivi" } },
    h.p "Vous allez abandonner les modifications de ces fichiers. Les modifications seront perdues définitivement.",
    h.ul((() ->
      r = {}
      for _, chemin in ipairs(fichiers)
        r[#r + 1] = h.li(h.code(E(chemin)))
      r
    )()),
    h.p { class: "note", "Un fichier nouveau qui n’a jamais été enregistré dans une version ne peut pas être abandonné ici (git refuse cet abandon) : il faudrait le supprimer vous-même si vous ne le voulez plus." },
    h.form { method: "post", action: "/suivi/abandonner?nom=" .. E(d.nom),
      (() ->
        inputs = {}
        for _, chemin in ipairs(fichiers)
          inputs[#inputs + 1] = h.input { type: "hidden", name: "chemin", value: E(chemin) }
        h.div(inputs)
      )(),
      h.button { type: "submit", class: "danger", "Abandonner définitivement" },
      " ",
      h.a { href: lien_suivi(d.nom), "Ne rien faire" },
    },
  }
  pages.page("Abandonner des modifications — " .. d.titre, corps)

M.page_confirmer_reculer = (d) ->
  c = d.commit
  corps = {
    h.style(style_diff),
    h.p { h.a { href: "/suivi/version?nom=" .. E(d.nom) .. "&id=" .. E(d.id), "Retour à la version" } },
    h.p { h.strong "Attention : retour en arrière définitif." },
    h.p "Le document sera remis à l’état de cette version :",
    h.p { h.code(E(d.id)) .. (c and (" — " .. E(c.sujet or "")) or "") },
    h.p "Les versions plus récentes seront retirées de l’historique, et les modifications non enregistrées seront perdues. Cette action est refusée si des versions déjà envoyées seraient retirées.",
    h.form { method: "post", action: "/suivi/reculer?nom=" .. E(d.nom) .. "&id=" .. E(d.id),
      h.button { type: "submit", class: "danger", title: "Revenir à cette version (reset)", "Revenir définitivement à cette version" },
      " ",
      h.a { href: "/suivi/version?nom=" .. E(d.nom) .. "&id=" .. E(d.id), "Ne rien faire" },
    },
  }
  pages.page("Revenir à une version — " .. d.titre, corps)

M.page_confirmer_annuler = (d) ->
  c = d.commit
  corps = {
    h.style(style_diff),
    h.p { h.a { href: "/suivi/version?nom=" .. E(d.nom) .. "&id=" .. E(d.id), "Retour à la version" } },
    h.p "Vous allez créer une nouvelle version qui annule les changements de cette version :",
    h.p { h.code(E(d.id)) .. (c and (" — " .. E(c.sujet or "")) or "") },
    h.p "L’historique existant est conservé (une version inverse est ajoutée).",
  }
  if d.conflit
    corps[#corps + 1] = h.div { class: "bloc-conflit",
      h.p { h.strong "Conflit : l’annulation n’a pas été appliquée." },
      h.p(E(d.conflit.message or "Cette version entre en conflit avec des changements plus récents.")),
      if d.conflit.fichiers and #d.conflit.fichiers > 0
        h.div {
          h.p "Fichiers concernés :"
          h.ul((() ->
            r = {}
            for _, f in ipairs(d.conflit.fichiers)
              r[#r + 1] = h.li(h.code(E(f)))
            r
          )()),
        }
      else
        nil,
      h.p "Aucun changement n’a été fait au document.",
    }
  corps[#corps + 1] = h.form { method: "post", action: "/suivi/annuler?nom=" .. E(d.nom) .. "&id=" .. E(d.id),
    h.input { type: "hidden", name: "confirme", value: "1" }
    h.label { ["for"]: "auteur-nom-ann2", "Votre nom" }
    h.input { type: "text", id: "auteur-nom-ann2", name: "nom_auteur", value: E(d.auteur_nom or ""), required: "required" }
    h.label { ["for"]: "auteur-courriel-ann2", "Votre courriel" }
    h.input { type: "text", id: "auteur-courriel-ann2", name: "courriel", value: E(d.auteur_courriel or ""), required: "required" }
    h.button { type: "submit", class: "principal", "Annuler cette version (créer une version inverse)" },
    " ",
    h.a { href: "/suivi/version?nom=" .. E(d.nom) .. "&id=" .. E(d.id), "Retour" },
  }
  pages.page("Annuler une version — " .. d.titre, corps)

M.page_differences = (d) ->
  corps = {
    h.style(style_diff),
    h.p { h.a { href: lien_suivi(d.nom), "Retour au suivi" } },
  }
  if d.de and d.a
    corps[#corps + 1] = h.p { "Différences entre ", h.code(E(d.de)), " et ", h.code(E(d.a)), (d.chemin and d.chemin != "") and (" — fichier " .. h.code(E(d.chemin))) or "" }
  else
    suffixe = if (d.chemin and d.chemin != "") then (" — fichier " .. h.code(E(d.chemin))) else " (par rapport à la dernière version enregistrée)."
    corps[#corps + 1] = h.p { "Modifications en cours", suffixe }
  if d.erreur_diff
    corps[#corps + 1] = pages.erreur(d.erreur_diff)
  else
    corps[#corps + 1] = rendu_diff(d.diff)

  commits = d.commits or {}
  if #commits >= 2
    corps[#corps + 1] = h.h2 "Comparer deux versions"
    corps[#corps + 1] = h.form { method: "get", action: "/suivi/differences",
      h.input { type: "hidden", name: "nom", value: E(d.nom) }
      h.p "Choisissez une version « avant » et une version « après », puis affichez les différences."
      h.div {
        h.div {
          h.p(h.strong("Avant"))
          h.ul((() ->
            r = {}
            for i, c in ipairs(commits)
              r[#r + 1] = h.li(h.label {
                h.input { type: "radio", name: "de", value: E(c.id), checked: (d.de == c.id or (not d.de and i == 2)) and "checked" or nil },
                " ", h.code(E(c.court or c.id\sub(1, 7))), " ", E(c.sujet or ""), h.span { class: "note", " — " .. E(date_locale(c.temps)) }
              })
            r
          )()),
        }
        h.div {
          h.p(h.strong("Après"))
          h.ul((() ->
            r = {}
            for i, c in ipairs(commits)
              r[#r + 1] = h.li(h.label {
                h.input { type: "radio", name: "a", value: E(c.id), checked: (d.a == c.id or (not d.a and i == 1)) and "checked" or nil },
                " ", h.code(E(c.court or c.id\sub(1, 7))), " ", E(c.sujet or ""), h.span { class: "note", " — " .. E(date_locale(c.temps)) }
              })
            r
          )()),
        }
      }
      h.button { type: "submit", class: "principal", "Voir les différences entre ces deux versions" }
    }

  pages.page("Différences — " .. d.titre, corps)


M.page_envoi = (d) ->
  corps = {
    h.p { h.a { href: lien_suivi(d.nom), "Retour au suivi" } },
    h.p "Vos versions ont été envoyées."
  }
  if d.lien
    hote = d.lien\match("^https?://([^/]+)") or d.lien
    corps[#corps + 1] = h.p {
      h.a { href: E(d.lien), target: "_blank", rel: "noopener noreferrer", "Terminer la proposition sur " .. E(hote) }
    }
    corps[#corps + 1] = h.p { class: "note", "La proposition se relit et se fusionne sur le site du dépôt. Vous pouvez la vérifier là-bas avant de la terminer." }
  else
    corps[#corps + 1] = h.p { class: "note", "La branche a été envoyée. Vous pouvez terminer la proposition sur le site du dépôt." }
  pages.page("Versions envoyées — " .. d.titre, corps)

M.page_conflit_reception = (d) ->
  err = d.conflit or {}
  recus = d.recus or 0
  corps = {
    h.style(style_diff),
    h.p { h.a { href: lien_suivi(d.nom), "Retour au suivi" } },
    h.div { class: "bloc-conflit",
      h.p { h.strong "Conflit : certaines nouveautés n’ont pas pu être appliquées." },
      h.p "Vos changements et les nouveautés reçues se contredisent."
    }
  }
  if recus > 0
    corps[#corps + 1] = h.p "Des nouveautés ont déjà été reçues (" .. tostring(recus) .. " version(s)), mais la suite n’a pas pu être appliquée."
  else
    corps[#corps + 1] = h.p "Aucun changement n’a été fait à votre document."
  fichiers = err.fichiers or {}
  if #fichiers > 0
    liste = {}
    for _, f in ipairs(fichiers)
      liste[#liste + 1] = h.li(h.code(E(f)))
    corps[#corps + 1] = h.p "Fichiers concernés :"
    corps[#corps + 1] = h.ul(liste)
  if d.avertissement_fourche
    corps[#corps + 1] = pages.erreur(d.avertissement_fourche)
  corps[#corps + 1] = h.p "Conseil : envoyez votre branche de travail, puis réglez le conflit sur le site du dépôt."
  pages.page("Conflit — " .. d.titre, corps)

M.page_acces_origine = (d) ->
  corps = {
    h.p { h.a { href: lien_suivi(d.nom), "Retour au suivi" } },
  }
  if d.jeton_fourni
    corps[#corps + 1] = h.p { h.strong "L’envoi a été refusé : le jeton a été refusé." }
    corps[#corps + 1] = h.p "Vérifiez le jeton, puis réessayez."
  else
    corps[#corps + 1] = h.p { h.strong "L’envoi a été refusé : un jeton est nécessaire." }
    corps[#corps + 1] = h.p "Ce dépôt demande un jeton d’accès. Saisissez-le, puis réessayez."
  -- formulaire pour réessayer avec jeton ; d.action vise /suivi/publier
  -- quand on vient de la publication, /suivi/envoyer par défaut.
  cible = d.action or "/suivi/envoyer"
  est_publication = cible == "/suivi/publier"
  action_form = ((cible\find("?", 1, true)) and cible) or (cible .. "?nom=" .. E(d.nom))
  form_retry = { method: "post", action: action_form }
  form_retry[#form_retry + 1] = h.label { ["for"]: "jeton-retry", "Jeton d’accès" }
  form_retry[#form_retry + 1] = h.input { type: "password", id: "jeton-retry", name: "jeton", autocomplete: "off" }
  form_retry[#form_retry + 1] = h.label { ["for"]: "util-retry", "Nom d’utilisateur (si nécessaire)" }
  form_retry[#form_retry + 1] = h.input { type: "text", id: "util-retry", name: "utilisateur", value: "" }
  form_retry[#form_retry + 1] = h.label {
    h.input { type: "checkbox", name: "retenir", value: "1", checked: "checked" },
    " Retenir le jeton jusqu’à la fermeture de Scriptorium"
  }
  libelle_bouton = est_publication and "Publier le document" or "Réessayer l’envoi"
  form_retry[#form_retry + 1] = h.div {
    h.button { type: "submit", class: "principal", libelle_bouton }
  }
  corps[#corps + 1] = h.form(form_retry)

  unless est_publication
    corps[#corps + 1] = h.h2 "Si vous n’avez pas le droit d’écrire sur ce dépôt"
    corps[#corps + 1] = h.p "Créez votre copie personnelle du dépôt (une « fourche », fork) sur le site du dépôt partagé. C’est votre espace à vous."
    corps[#corps + 1] = h.p "Ensuite, collez l’adresse de votre copie personnelle ci-dessous. Les envois iront vers votre copie ; les nouveautés continueront à venir du dépôt partagé."
    corps[#corps + 1] = h.form { method: "post", action: "/suivi/fourche?nom=" .. E(d.nom),
      h.label { ["for"]: "adresse-fourche2", "Adresse de ma copie personnelle (https)" }
      h.input { type: "text", id: "adresse-fourche2", name: "adresse", value: "" }
      h.button { type: "submit", class: "principal", "Enregistrer la copie personnelle" }
    }
  pages.page("Envoi refusé — " .. d.titre, corps)

M.page_pousse_refusee = (d) ->
  corps = {
    h.p { h.a { href: lien_suivi(d.nom), "Retour au suivi" } },
  }
  if d.cause == "retard"
    corps[#corps + 1] = h.p { h.strong "L’envoi a été refusé parce que le dépôt distant a avancé." }
    corps[#corps + 1] = h.p "Recevez d’abord les nouveautés, puis réessayez d’envoyer."
  else
    corps[#corps + 1] = h.p { h.strong "L’envoi a été refusé par le serveur." }
    if d.message and d.message != ""
      corps[#corps + 1] = h.p(E(d.message))
    corps[#corps + 1] = h.p { class: "note", "Le serveur a refusé cette mise à jour. Si la branche distante a avancé, recevez d’abord les nouveautés." }
  pages.page("Envoi refusé — " .. d.titre, corps)

M.page_reception = (d) ->
  corps = {
    h.p { h.a { href: lien_suivi(d.nom), "Retour au suivi" } },
  }
  if d.recus and d.recus > 0
    corps[#corps + 1] = h.p "Nouveautés reçues : " .. tostring(d.recus) .. " version(s)."
  else
    corps[#corps + 1] = h.p "Déjà à jour : aucune nouveauté à recevoir."
  if d.avertissement_fourche
    corps[#corps + 1] = pages.erreur(d.avertissement_fourche)
  pages.page("Réception — " .. d.titre, corps)


M.page_comparer = (d) ->
  corps = {
    h.style(style_diff),
    h.p { h.a { href: lien_suivi(d.nom), "Retour au suivi" } },
    h.p { "Comparaison : ce que ", h.code(E(d.a or "")), " change par rapport à ", h.code(E(d.de or "")), "." },
    h.p { h.a { href: "/suivi/comparer?nom=" .. E(d.nom) .. "&de=" .. encoder_url(d.a or "") .. "&a=" .. encoder_url(d.de or ""), "Inverser le sens" } },
  }
  if d.erreur_diff
    corps[#corps + 1] = pages.erreur(d.erreur_diff)
  else
    corps[#corps + 1] = rendu_diff(d.diff)
  pages.page("Comparer des branches — " .. d.titre, corps)

M.page_confirmer_supprimer_branche = (d) ->
  corps = {
    h.p { h.a { href: lien_suivi(d.nom), "Retour au suivi" } },
    h.p { "Supprimer la branche ", h.code(E(d.branche)), " ?" },
  }
  erreur_affichee = d.erreur
  if not erreur_affichee and type(d.unique) != "number"
    erreur_affichee = "Impossible de compter les versions de cette branche."
  if not erreur_affichee and (d.tete == nil or d.tete == "")
    erreur_affichee = "Cette branche n’a pas d’identifiant de version."
  if erreur_affichee
    corps[#corps + 1] = pages.erreur(erreur_affichee)
  else
    n = d.unique
    if n > 0
      corps[#corps + 1] = h.p { class: "erreur", "Attention : cette branche contient " .. tostring(n) .. " version(s) qui ne sont présentes nulle part ailleurs. Elles seront perdues si vous la supprimez." }
    else
      corps[#corps + 1] = h.p { class: "note", "Cette branche ne contient pas de version propre à elle seule (ou ses versions sont déjà ailleurs)." }
    corps[#corps + 1] = h.p { class: "note", "La copie sur le dépôt partagé (si elle existe) n’est pas supprimée." }
    action = "/suivi/branche-supprimer?nom=" .. E(d.nom)
    form = { method: "post", action: action }
    form[#form + 1] = h.input { type: "hidden", name: "branche", value: E(d.branche) }
    if d.tete
      form[#form + 1] = h.input { type: "hidden", name: "tete", value: E(d.tete) }
    form[#form + 1] = h.button { type: "submit", class: "danger", "Supprimer la branche" }
    form[#form + 1] = " "
    form[#form + 1] = h.a { href: lien_suivi(d.nom), "Ne rien faire" }
    corps[#corps + 1] = h.form(form)
  pages.page("Supprimer une branche — " .. d.titre, corps)

M.page_refus_enregistrement_principal = (d) ->
  corps = {
    h.p { h.a { href: lien_suivi(d.nom), "Retour au suivi" } },
    pages.erreur("Vous êtes sur la branche principale. Créez une branche pour enregistrer vos changements."),
    h.form({
      method: "post",
      action: "/suivi/branche-creer?nom=" .. E(d.nom),
    }, {
      h.label { ["for"]: "nouvelle-branche", "Nom de la nouvelle branche" },
      h.input { type: "text", id: "nouvelle-branche", name: "branche", value: "" },
      h.button { type: "submit", class: "principal", "Créer une branche" },
    }),
  }
  pages.page("Enregistrement impossible — " .. (d.titre or d.nom), corps)

M.page_publication = (d) ->
  corps = {
    h.p { h.a { href: "/suivi/git?nom=" .. E(d.nom), "Retour au suivi" } },
  }
  if d.lien
    hote = d.lien\match("^https?://([^/]+)") or d.lien
    corps[#corps + 1] = h.p {
      h.a { href: E(d.lien), target: "_blank", rel: "noopener noreferrer", "Dépôt partagé : " .. E(hote) }
    }
  if d.publie
    if d.creation
      corps[#corps + 1] = h.p "Le dépôt partagé a été créé et publié."
    else
      corps[#corps + 1] = h.p "Le document est publié."
    if d.principale
      corps[#corps + 1] = h.p { "Branche principale suivie : ", h.code(E(d.principale)) }
    if d.travail
      corps[#corps + 1] = h.p { "Branche de travail suivie : ", h.code(E(d.travail)) }
  else
    if d.origine_non_reglee
      corps[#corps + 1] = pages.erreur("Le dépôt a peut-être été créé sur le site, mais il n’a pas pu être relié à ce document. Collez son adresse ci-dessous pour le relier.")
      if d.adresse
        corps[#corps + 1] = h.p { h.code(E(d.adresse)) }
      corps[#corps + 1] = h.form { method: "post", action: "/suivi/origine?nom=" .. E(d.nom),
        h.input { type: "hidden", name: "adresse", value: E(d.adresse or "") }
        h.button { type: "submit", class: "principal", "Relier ce dépôt" }
      }
    else
      corps[#corps + 1] = h.p "Le dépôt partagé a été créé."
    if d.erreur_publication
      msg = (type(d.erreur_publication) == "table" and d.erreur_publication.message) or tostring(d.erreur_publication)
      corps[#corps + 1] = pages.erreur("La publication n’a pas réussi : " .. msg)
    unless d.origine_non_reglee
      corps[#corps + 1] = h.h3 "Publier le document"
      corps[#corps + 1] = h.form(formulaire_publier(d.nom, d.jeton_retenu, nil))
  pages.page("Dépôt partagé — " .. (d.titre or d.nom), corps)

return M
