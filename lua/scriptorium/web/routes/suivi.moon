-- Routes du suivi git.

contexte = require("scriptorium.web.contexte")
acces = require("scriptorium.web.cible")
requete = require("scriptorium.web.requete")
donnees = require("scriptorium.web.donnees")
documents = require("scriptorium.web.documents")
pages = require("scriptorium.web.pages")
pages_suivi = require("scriptorium.web.pages_suivi")
suivi = require("scriptorium.web.suivi")

M = {}

erreur_recuperation = (message, adresse) ->
  requete.html(pages_suivi.erreur_recuperation(message, adresse), 400)

recuperer_chemins = (p) ->
  chemins = {}
  bruts = p.chemin
  if type(bruts) == "table"
    for _, c in ipairs(bruts)
      if type(c) == "string" and c != ""
        chemins[#chemins + 1] = c
  chemins

lire_auteur_p = (p) ->
  { nom_auteur: p.nom_auteur[1] or "", courriel: p.courriel[1] or "" }

page_suivi = (nom, opts) ->
  reglages = donnees.reglages(contexte.racine, nom)
  dep = suivi.suivi(reglages)
  d = {
    nom: nom,
    titre: documents.titre(reglages, nom),
    local_seul: acces.sur_boucle_locale(),
    suivi: dep,
    depot: reglages.depot,
    sils: {},
    auteur: suivi.lire_auteur(contexte.racine),
  }
  if opts
    for k, v in pairs(opts)
      d[k] = v
  if dep
    _reglages, _depot, etat, err = suivi.etat_depot(contexte.racine, nom)
    d.fichiers = etat and etat.fichiers or {}
    d.branche = etat and etat.branche or nil
    d.erreur_etat = err
    d.sils = suivi.sources_disponibles(contexte.racine, nom)
    page = tonumber(opts and opts.page or 1) or 1
    _r2, _d2, h, herr = suivi.lister_historique(contexte.racine, nom, page)
    if h
      d.commits = h.commits
      d.page = h.page
      d.suite = h.suite
    elseif not d.erreur_etat
      d.erreur_etat = herr
  requete.html(pages_suivi.page_suivi(d))

M.routes = () ->
  return {
    GET: {
      ["/suivi/git"]: (nom, p) ->
        acces.exiger_libre()
        page_suivi(nom, { page: p.page[1], message: p.message_ok[1] })

      ["/suivi/version"]: (nom, p) ->
        acces.exiger_libre()
        reglages = donnees.reglages(contexte.racine, nom)
        id = suivi.exiger_id(p.id[1])
        _r, _d, res, err = suivi.montrer_version(contexte.racine, nom, id)
        if not res
          donnees.refus(err or "Impossible de lire cette version.", 404)
        auteur = suivi.lire_auteur(contexte.racine)
        requete.html(pages_suivi.page_version({
          nom: nom,
          titre: documents.titre(reglages, nom),
          id: id,
          commit: res.commit,
          diff: res.diff,
          auteur_nom: auteur.nom,
          auteur_courriel: auteur.courriel,
        }))

      ["/suivi/differences"]: (nom, p) ->
        acces.exiger_libre()
        reglages = donnees.reglages(contexte.racine, nom)
        de = p.de[1]
        a = p.a[1]
        chemin = p.chemin[1]
        if chemin == ""
          chemin = nil
        if chemin
          if chemin\find("..", 1, true) or chemin\find("\0", 1, true) or chemin\sub(1, 1) == "/"
            donnees.refus("Chemin de fichier invalide.")
          -- pour les différences en cours, le chemin doit venir de l'état
          if not (de and de != "" and a and a != "")
            _r0, _d0, etat0 = suivi.etat_depot(contexte.racine, nom)
            if not etat0 or not suivi.chemin_dans_etat(chemin, etat0)
              donnees.refus("Fichier inconnu dans les modifications en cours.")
        d = {
          nom: nom,
          titre: documents.titre(reglages, nom),
          de: (de and de != "") and de or nil,
          a: (a and a != "") and a or nil,
          chemin: chemin,
        }
        -- historique pour le sélecteur
        _r, _dep, h = suivi.lister_historique(contexte.racine, nom, 1)
        if h
          d.commits = h.commits
        local res, err
        if d.de and d.a
          _r2, _d2, res, err = suivi.diff_versions(contexte.racine, nom, d.de, d.a, chemin)
        else
          _r2, _d2, res, err = suivi.diff_travail(contexte.racine, nom, chemin)
        if res
          d.diff = res
        else
          d.erreur_diff = err
        requete.html(pages_suivi.page_differences(d))

    },
    POST: {
      ["/suivi/reculer-confirmer"]: (nom, p) ->
        acces.exiger_libre()
        reglages = donnees.reglages(contexte.racine, nom)
        id = suivi.exiger_id(p.id[1])
        _r, _d, res = suivi.montrer_version(contexte.racine, nom, id)
        commit = res and res.commit or nil
        requete.html(pages_suivi.page_confirmer_reculer({
          nom: nom,
          titre: documents.titre(reglages, nom),
          id: id,
          commit: commit,
        }))

      ["/suivi/recuperer"]: (_, p) ->
        acces.exiger_libre()
        adresse = p.adresse[1] or ""
        ok, resultat = pcall(suivi.recuperer, contexte.racine, {
          adresse: adresse,
          titre: p.titre[1] or "",
          jeton: p.jeton[1] or "",
          utilisateur: p.utilisateur[1] or "",
          confirmer: p.confirmer[1] == "1",
          nom_auteur: p.nom_auteur[1] or "",
          courriel: p.courriel[1] or "",
        })
        if not ok
          message = (type(resultat) == "table" and resultat.message) or tostring(resultat)
          erreur_recuperation(message, adresse)
          return
        nom = resultat.nom or resultat
        suffixe = ""
        if type(resultat) == "table" and resultat.avertissement == "source-exemple"
          suffixe = "&avis=source-exemple"
        requete.rediriger("/doc?nom=" .. nom .. suffixe)

      ["/suivi/commencer"]: (nom, _p) ->
        acces.exiger_libre()
        suivi.suivre(contexte.racine, nom)
        requete.rediriger("/suivi/git?nom=" .. nom)

      ["/suivi/confirmer"]: (nom, _p) ->
        acces.exiger_libre()
        reglages, d = suivi.exiger_suivi(nom)
        d.a_confirmer = false
        donnees.enregistrer(contexte.racine, nom, reglages)
        requete.rediriger("/doc?nom=" .. nom)

      ["/suivi/reglages"]: (nom, p) ->
        acces.exiger_libre()
        reglages, d = suivi.exiger_suivi(nom)
        source = p.source[1] or d.source
        if not suivi.nom_source_valide(source)
          donnees.refus("Nom de fichier principal invalide.")
        base = donnees.dossier_editable(contexte.racine, nom, reglages)
        st = unix.stat(base .. "/" .. source, unix.AT_SYMLINK_NOFOLLOW)
        if not st or not unix.S_ISREG(st\mode())
          donnees.refus("Ce fichier principal n’existe pas dans le document.")
        d.source = source
        d.confirmer = p.confirmer[1] == "1"
        donnees.enregistrer(contexte.racine, nom, reglages)
        requete.rediriger("/suivi/git?nom=" .. nom)

      ["/suivi/enregistrer"]: (nom, p) ->
        acces.exiger_libre()
        chemins = recuperer_chemins(p)
        message = (p.message[1] or "")
        detail = (p.detail[1] or "")
        if detail != ""
          message = (message\gsub("%s+$", "")) .. "\n\n" .. detail
        auteur = lire_auteur_p(p)
        suivi.enregistrer_version(contexte.racine, nom, {
          chemins: chemins,
          message: message,
          nom_auteur: auteur.nom_auteur,
          courriel: auteur.courriel,
        })
        requete.rediriger("/suivi/git?nom=" .. nom)

      ["/suivi/abandonner-confirmer"]: (nom, p) ->
        acces.exiger_libre()
        reglages = donnees.reglages(contexte.racine, nom)
        -- un seul fichier via le bouton par ligne
        chemins = recuperer_chemins(p)
        un = p.abandonner_un[1]
        if un and un != ""
          chemins = { un }
        if #chemins == 0
          donnees.refus("Choisissez au moins un fichier à abandonner.")
        -- valider les chemins contre l'état
        _r, _d, etat, err = suivi.etat_depot(contexte.racine, nom)
        if not etat
          donnees.refus(err or "Impossible de lire l’état du dépôt.", 500)
        chemins = suivi.filtrer_chemins(chemins, etat)
        for _, f in ipairs(etat.fichiers or {})
          if f.genre == "nouveau"
            for _, c in ipairs(chemins)
              if c == f.chemin
                donnees.refus("Ce fichier est nouveau (pas encore enregistré) et ne peut pas être abandonné ici : " .. c .. ".")
        requete.html(pages_suivi.page_confirmer_abandon({
          nom: nom,
          titre: documents.titre(reglages, nom),
          chemins: chemins,
        }))

      ["/suivi/abandonner"]: (nom, p) ->
        acces.exiger_libre()
        chemins = recuperer_chemins(p)
        if #chemins == 0
          donnees.refus("Choisissez au moins un fichier à abandonner.")
        _r, _d, etat, err = suivi.etat_depot(contexte.racine, nom)
        if not etat
          donnees.refus(err or "Impossible de lire l’état du dépôt.", 500)
        chemins = suivi.filtrer_chemins(chemins, etat)
        for _, f in ipairs(etat.fichiers or {})
          if f.genre == "nouveau"
            for _, c in ipairs(chemins)
              if c == f.chemin
                donnees.refus("Ce fichier est nouveau (pas encore enregistré) et ne peut pas être abandonné ici : " .. c .. ".")
        suivi.abandonner_modifications(contexte.racine, nom, { chemins: chemins })
        requete.rediriger("/suivi/git?nom=" .. nom)

      ["/suivi/annuler"]: (nom, p) ->
        acces.exiger_libre()
        id = suivi.exiger_id(p.id[1])
        auteur = lire_auteur_p(p)
        -- confirmation : si pas confirmé, afficher la page de confirmation
        if p.confirme[1] != "1"
          reglages = donnees.reglages(contexte.racine, nom)
          _r, _d, res = suivi.montrer_version(contexte.racine, nom, id)
          commit = res and res.commit or nil
          requete.html(pages_suivi.page_confirmer_annuler({
            nom: nom,
            titre: documents.titre(reglages, nom),
            id: id,
            commit: commit,
            auteur_nom: auteur.nom_auteur != "" and auteur.nom_auteur or suivi.lire_auteur(contexte.racine).nom,
            auteur_courriel: auteur.courriel != "" and auteur.courriel or suivi.lire_auteur(contexte.racine).courriel,
          }))
          return
        ok, err = suivi.annuler_version(contexte.racine, nom, {
          id: id,
          nom_auteur: auteur.nom_auteur,
          courriel: auteur.courriel,
        })
        if not ok
          reglages = donnees.reglages(contexte.racine, nom)
          _r, _d, res = suivi.montrer_version(contexte.racine, nom, id)
          commit = res and res.commit or nil
          requete.html(pages_suivi.page_confirmer_annuler({
            nom: nom,
            titre: documents.titre(reglages, nom),
            id: id,
            commit: commit,
            auteur_nom: auteur.nom_auteur,
            auteur_courriel: auteur.courriel,
            conflit: err,
          }), 409)
          return
        requete.rediriger("/suivi/git?nom=" .. nom)

      ["/suivi/reculer"]: (nom, p) ->
        acces.exiger_libre()
        id = suivi.exiger_id(p.id[1])
        suivi.reculer_version(contexte.racine, nom, { id: id })
        requete.rediriger("/suivi/git?nom=" .. nom)
    },
  }

return M
