-- Routes du suivi git.

contexte = require("scriptorium.web.contexte")
acces = require("scriptorium.web.cible")
requete = require("scriptorium.web.requete")
donnees = require("scriptorium.web.donnees")
documents = require("scriptorium.web.documents")
pages = require("scriptorium.web.pages")
pages_suivi = require("scriptorium.web.pages_suivi")
h = require("scriptorium.web.html")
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
    _reglages_b, _depot_b, brs, berr = suivi.lister_branches(contexte.racine, nom)
    if brs
      d.branches = brs.locales
      d.branche_defaut = brs.defaut
    else
      d.erreur_branches = berr
    _reglages, _depot, infos, err = suivi.infos_echange(contexte.racine, nom)
    if infos
      d.fichiers = infos.etat and infos.etat.fichiers or {}
      d.branche = infos.etat and infos.etat.branche or nil
      d.origine = infos.origine
      d.fourche = infos.fourche
      d.publie = infos.publie
      d.adresse_envoi = infos.adresse_envoi
      d.distant_envoi = infos.distant_envoi
      d.non_envoyees = infos.non_envoyees
      d.jeton_origine = infos.jeton_origine
      d.utilisateur_origine = infos.utilisateur_origine
      d.jeton_fourche = infos.jeton_fourche
      d.utilisateur_fourche = infos.utilisateur_fourche
      d.meme_origine_fourche = infos.meme_origine
    else
      d.erreur_etat = err
    d.sils = suivi.sources_disponibles(contexte.racine, nom)
    page = tonumber(opts and opts.page or 1) or 1
    _r2, _d2, hist, herr = suivi.lister_historique(contexte.racine, nom, page)
    if hist
      d.commits = hist.commits
      d.page = hist.page
      d.suite = hist.suite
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
        _r, _dep, histo = suivi.lister_historique(contexte.racine, nom, 1)
        if histo
          d.commits = histo.commits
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

      ["/suivi/comparer"]: (nom, p) ->
        acces.exiger_libre()
        reglages = donnees.reglages(contexte.racine, nom)
        de = p.de[1] or ""
        a = p.a[1] or ""
        d = { nom: nom, titre: documents.titre(reglages, nom), de: de, a: a }
        if de == "" or a == ""
          d.erreur_diff = "Choisissez deux branches à comparer."
        else
          res, err = suivi.comparer_branches(contexte.racine, nom, de, a)
          if res
            d.diff = res
          else
            d.erreur_diff = err
        requete.html(pages_suivi.page_comparer(d))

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
        jeton = p.jeton[1] or ""
        utilisateur = p.utilisateur[1] or ""
        retenir = p.retenir[1] == "1"
        ok, resultat = pcall(suivi.recuperer, contexte.racine, {
          adresse: adresse,
          titre: p.titre[1] or "",
          jeton: jeton,
          utilisateur: utilisateur,
          confirmer: p.confirmer[1] == "1",
          nom_auteur: p.nom_auteur[1] or "",
          courriel: p.courriel[1] or "",
        })
        if not ok
          err = resultat
          if type(err) == "table" and err.cause == "acces" and adresse != ""
            suivi.oublier_jeton(adresse)
          message = (type(err) == "table" and err.message) or tostring(err)
          erreur_recuperation(message, adresse)
          return
        nom = resultat.nom or resultat
        -- retenir le jeton (origine connue après validation par recuperer)
        if retenir and jeton != "" and adresse != ""
          suivi.retenir_jeton(adresse, utilisateur, jeton, true)
        elseif adresse != ""
          suivi.oublier_jeton(adresse)
        suffixe = ""
        if type(resultat) == "table" and resultat.avertissement == "source-exemple"
          suffixe = "&avis=source-exemple"
        requete.rediriger("/doc?nom=" .. nom .. suffixe)

      ["/suivi/commencer"]: (nom, p) ->
        acces.exiger_libre()
        p = p or {}
        principale = (p.principale and p.principale[1]) or ""
        g = suivi.git()
        principale = suivi.valider_principale(g, principale)
        opts = {
          principale: principale,
          nom_auteur: (p.nom_auteur and p.nom_auteur[1]) or "",
          courriel: (p.courriel and p.courriel[1]) or "",
        }
        suivi.suivre(contexte.racine, nom, opts)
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
        ok, res, err = pcall(suivi.enregistrer_version, contexte.racine, nom, {
          chemins: chemins,
          message: message,
          nom_auteur: auteur.nom_auteur,
          courriel: auteur.courriel,
        })
        if not ok
          e = res
          if type(e) == "table" and e.cause == "principale"
            reglages = donnees.reglages(contexte.racine, nom)
            titre = documents.titre(reglages, nom)
            requete.html(pages_suivi.page_refus_enregistrement_principal({ nom: nom, titre: titre }), 409)
            return
          if type(e) == "table"
            requete.html(pages.page("Enregistrement impossible", { pages.erreur(e.message or "L’enregistrement a échoué."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), e.code or 400)
            return
          error(e, 0)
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

      ["/suivi/recevoir"]: (nom, p) ->
        acces.exiger_libre()
        reglages = donnees.reglages(contexte.racine, nom)
        titre = documents.titre(reglages, nom)
        jeton = p.jeton[1]
        utilisateur = p.utilisateur[1]
        retenir = p.retenir[1] == "1"
        jeton_fourche = p.jeton_fourche[1]
        utilisateur_fourche = p.utilisateur_fourche[1]
        retenir_fourche = p.retenir_fourche[1] == "1"
        ok, res = pcall(suivi.recevoir, contexte.racine, nom, { jeton: jeton, utilisateur: utilisateur, retenir: retenir, jeton_fourche: jeton_fourche, utilisateur_fourche: utilisateur_fourche, retenir_fourche: retenir_fourche })
        if not ok
          err = res
          if type(err) == "table"
            requete.html(pages.page("Réception impossible", { pages.erreur(err.message or "La réception a échoué."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), err.code or 400)
            return
          error(err, 0)
        if res.conflit
          requete.html(pages_suivi.page_conflit_reception({ nom: nom, titre: titre, conflit: res.conflit, recus: res.recus, avertissement_fourche: res.avertissement_fourche }), 409)
          return
        if res.principal_inconnu
          corps = { h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } }, h.p("La branche principale du dépôt partagé est inconnue. Le dépôt partagé est peut-être encore vide."), h.p("Si c’est le cas, envoyez d’abord vos versions.") }
          if res.avertissement_fourche
            corps[#corps + 1] = pages.erreur(res.avertissement_fourche)
          requete.html(pages.page("Réception — " .. titre, corps), 200)
          return
        requete.html(pages_suivi.page_reception({ nom: nom, titre: titre, recus: res.recus, avertissement_fourche: res.avertissement_fourche }))

      ["/suivi/envoyer"]: (nom, p) ->
        acces.exiger_libre()
        reglages = donnees.reglages(contexte.racine, nom)
        titre = documents.titre(reglages, nom)
        jeton = p.jeton[1]
        utilisateur = p.utilisateur[1]
        retenir = p.retenir[1] == "1"
        ok, res, err = pcall(suivi.envoyer, contexte.racine, nom, { jeton: jeton, utilisateur: utilisateur, retenir: retenir })
        if not ok
          e = res
          if type(e) == "table"
            if e.cause == "principale"
              requete.html(pages.page("Envoi impossible", { pages.erreur(e.message), h.p("Créez une branche pour envoyer vos changements."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), 409)
              return
            requete.html(pages.page("Envoi impossible", { pages.erreur(e.message or "L’envoi a échoué."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), e.code or 400)
            return
          error(e, 0)
        -- res, err from pcall of function returning (res, err)
        resultat = res
        erreur = err
        if not resultat
          if type(erreur) == "table" and erreur.cause == "acces_origin"
            requete.html(pages_suivi.page_acces_origine({ nom: nom, titre: titre, jeton_fourni: erreur.jeton_fourni, jeton_refuse: erreur.jeton_refuse }), 403)
            return
          if type(erreur) == "table" and (erreur.cause == "pousse" or erreur.cause == "retard")
            requete.html(pages_suivi.page_pousse_refusee({ nom: nom, titre: titre, cause: erreur.cause, message: erreur.message }), 409)
            return
          if type(erreur) == "table"
            code = 400
            if erreur.cause == "acces"
              code = 403
            requete.html(pages.page("Envoi impossible", { pages.erreur(erreur.message or "L’envoi a échoué."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), code)
            return
          donnees.refus("L’envoi a échoué.", 500)
        requete.html(pages_suivi.page_envoi({ nom: nom, titre: titre, lien: resultat.lien, branche: resultat.branche }))

      ["/suivi/creer-distant"]: (nom, p) ->
        acces.exiger_libre()
        reglages = donnees.reglages(contexte.racine, nom)
        titre = documents.titre(reglages, nom)
        type_forge = (p.type and p.type[1]) or "github"
        site = (p.site and p.site[1]) or ""
        nom_depot = (p.nom_depot and p.nom_depot[1]) or ""
        visibilite = (p.visibilite and p.visibilite[1]) or "prive"
        utilisateur = (p.utilisateur and p.utilisateur[1]) or ""
        jeton = (p.jeton and p.jeton[1]) or ""
        retenir = (p.retenir and p.retenir[1]) == "1"
        ok, res, err = pcall(suivi.creer_distant, contexte.racine, nom, {
          type: type_forge,
          site: site,
          nom_depot: nom_depot,
          visibilite: visibilite,
          utilisateur: utilisateur,
          jeton: jeton,
          retenir: retenir,
        })
        if not ok
          e = res
          if type(e) == "table"
            code = 400
            if e.cause == "acces"
              code = 403
            elseif e.cause == "droits"
              code = 403
            elseif e.cause == "nom"
              code = 409
            elseif e.cause == "occupe"
              code = 409
            elseif e.cause == "reseau"
              code = 502
            requete.html(pages.page("Création impossible", { pages.erreur(e.message or "La création a échoué."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), code)
            return
          error(e, 0)
        if not res
          if type(err) == "table"
            code = 400
            if err.cause == "acces"
              code = 403
            elseif err.cause == "droits"
              code = 403
            elseif err.cause == "nom"
              code = 409
            elseif err.cause == "occupe"
              code = 409
            elseif err.cause == "reseau"
              code = 502
            requete.html(pages.page("Création impossible", { pages.erreur(err.message or "La création a échoué."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), code)
            return
          donnees.refus("La création a échoué.", 500)
        -- lien vers le dépôt (http(s) seulement)
        lien = res.page
        if type(lien) != "string" or not lien\match("^https?://")
          lien = res.adresse
        if type(lien) == "string"
          unless lien\match("^https?://")
            lien = nil
        branches = nil
        if res.publie
          branches = { principale: res.principale, travail: res.travail }
        requete.html(pages_suivi.page_publication({
          nom: nom,
          titre: titre,
          lien: lien,
          adresse: res.adresse,
          publie: res.publie,
          principale: res.principale,
          travail: res.travail,
          erreur_publication: res.erreur_publication,
        }), 200)

      ["/suivi/publier"]: (nom, p) ->
        acces.exiger_libre()
        reglages = donnees.reglages(contexte.racine, nom)
        titre = documents.titre(reglages, nom)
        jeton = (p.jeton and p.jeton[1]) or ""
        utilisateur = (p.utilisateur and p.utilisateur[1]) or ""
        retenir = (p.retenir and p.retenir[1]) == "1"
        ok, res, err = pcall(suivi.publier, contexte.racine, nom, { jeton: jeton, utilisateur: utilisateur, retenir: retenir })
        if not ok
          e = res
          if type(e) == "table"
            code = 400
            if e.cause == "acces"
              code = 403
            elseif e.cause == "droits"
              code = 403
            elseif e.cause == "occupe"
              code = 409
            elseif e.cause == "nom"
              code = 409
            elseif e.cause == "reseau"
              code = 502
            requete.html(pages.page("Publication impossible", { pages.erreur(e.message or "La publication a échoué."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), code)
            return
          error(e, 0)
        if not res
          if type(err) == "table"
            code = 400
            if err.cause == "acces"
              code = 403
            elseif err.cause == "droits"
              code = 403
            elseif err.cause == "occupe"
              code = 409
            elseif err.cause == "nom"
              code = 409
            elseif err.cause == "reseau"
              code = 502
            if err.cause == "acces"
              requete.html(pages_suivi.page_acces_origine({ nom: nom, titre: titre, jeton_fourni: err.jeton_fourni, jeton_refuse: err.jeton_refuse }), 403)
              return
            requete.html(pages.page("Publication impossible", { pages.erreur(err.message or "La publication a échoué."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), code)
            return
          donnees.refus("La publication a échoué.", 500)
        lien = res.adresse
        if type(lien) == "string"
          unless lien\match("^https?://")
            lien = nil
        requete.html(pages_suivi.page_publication({
          nom: nom,
          titre: titre,
          lien: lien,
          adresse: res.adresse,
          publie: true,
          principale: res.principale,
          travail: res.travail,
        }), 200)

      ["/suivi/origine"]: (nom, p) ->
        acces.exiger_libre()
        adresse = p.adresse[1] or ""
        suivi.regler_origine(contexte.racine, nom, adresse)
        requete.rediriger("/suivi/git?nom=" .. nom)

      ["/suivi/fourche"]: (nom, p) ->
        acces.exiger_libre()
        adresse = p.adresse[1] or ""
        suivi.regler_fourche(contexte.racine, nom, adresse)
        requete.rediriger("/suivi/git?nom=" .. nom)

      ["/suivi/fourche-retirer"]: (nom, _p) ->
        acces.exiger_libre()
        suivi.retirer_fourche(contexte.racine, nom)
        requete.rediriger("/suivi/git?nom=" .. nom)

      ["/suivi/jeton-oublier"]: (nom, p) ->
        acces.exiger_libre()
        adresse = p.adresse[1] or ""
        if adresse == ""
          _reglages, d = suivi.exiger_suivi(nom)
          adresse = suivi.adresse_envoi(d) or suivi.adresse_origine(d) or ""
        if adresse != ""
          suivi.oublier_jeton(adresse)
        requete.rediriger("/suivi/git?nom=" .. nom)

      ["/suivi/branche-creer"]: (nom, p) ->
        acces.exiger_libre()
        branche = p.branche[1] or ""
        ok, res = pcall(suivi.creer_branche, contexte.racine, nom, branche)
        if not ok
          err = res
          if type(err) == "table"
            requete.html(pages.page("Branche impossible", { pages.erreur(err.message or "Impossible de créer la branche."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), err.code or 400)
            return
          error(err, 0)
        requete.rediriger("/suivi/git?nom=" .. nom)

      ["/suivi/branche-changer"]: (nom, p) ->
        acces.exiger_libre()
        branche = p.branche[1] or ""
        ok, err = pcall(suivi.changer_branche, contexte.racine, nom, branche)
        if not ok
          e = err
          if type(e) == "table"
            requete.html(pages.page("Changement de branche impossible", { pages.erreur(e.message or "Impossible de changer de branche."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), e.code or 400)
            return
          error(e, 0)
        requete.rediriger("/suivi/git?nom=" .. nom)

      ["/suivi/branche-supprimer-confirmer"]: (nom, p) ->
        acces.exiger_libre()
        branche = p.branche[1] or ""
        -- refuser courante/principale tôt
        _r, _d, brs = suivi.lister_branches(contexte.racine, nom)
        if brs
          courante = nil
          for _, b in ipairs(brs.locales or {})
            if b.courante
              courante = b.nom
          defaut = brs.defaut
          if branche == courante
            donnees.refus("Impossible de supprimer la branche sur laquelle vous êtes.")
          if defaut and branche == defaut
            donnees.refus("Impossible de supprimer la branche principale.")
        -- tete actuelle
        tete_actuelle = nil
        ok_info, info = pcall(suivi.info_branche, contexte.racine, nom, branche)
        if ok_info and type(info) == "table"
          tete_actuelle = info.tete
        ok_c, uniques, err_c = pcall(suivi.compter_versions_uniques, contexte.racine, nom, branche)
        erreur_compte = nil
        if not ok_c
          e = uniques
          erreur_compte = (type(e) == "table" and e.message) or tostring(e)
          uniques = nil
        elseif uniques == nil
          e = err_c
          erreur_compte = (type(e) == "table" and e.message) or tostring(e)
        if tete_actuelle == nil
          erreur_compte = erreur_compte or "Cette branche n’a pas d’identifiant de version."
        reglages = donnees.reglages(contexte.racine, nom)
        titre = documents.titre(reglages, nom)
        requete.html(pages_suivi.page_confirmer_supprimer_branche({
          nom: nom,
          titre: titre,
          branche: branche,
          tete: tete_actuelle,
          unique: (type(uniques) == "number") and uniques or nil,
          erreur: erreur_compte,
        }), 200)

      ["/suivi/branche-supprimer"]: (nom, p) ->
        acces.exiger_libre()
        branche = p.branche[1] or ""
        tete = p.tete[1]
        if tete == ""
          tete = nil
        ok, res, err = pcall(suivi.supprimer_branche, contexte.racine, nom, branche, { tete: tete })
        if not ok
          e = res
          if type(e) == "table"
            requete.html(pages.page("Suppression impossible", { pages.erreur(e.message or "Impossible de supprimer la branche."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), e.code or 400)
            return
          error(e, 0)
        if not res
          e = err
          if type(e) == "table" and (e.cause == "confirmation" or e.cause == "deplacee")
            reglages = donnees.reglages(contexte.racine, nom)
            titre = documents.titre(reglages, nom)
            tete_actuelle = e.tete
            erreur_compte = nil
            uniques = e.unique
            if e.erreur_compte
              erreur_compte = (type(e.erreur_compte) == "table" and e.erreur_compte.message) or tostring(e.erreur_compte)
            requete.html(pages_suivi.page_confirmer_supprimer_branche({
              nom: nom,
              titre: titre,
              branche: branche,
              tete: tete_actuelle,
              unique: (type(uniques) == "number") and uniques or nil,
              erreur: erreur_compte,
            }), 409)
            return
          if type(e) == "table"
            requete.html(pages.page("Suppression impossible", { pages.erreur(e.message or "Impossible de supprimer la branche."), h.p { h.a { href: "/suivi/git?nom=" .. nom, "Retour au suivi" } } }), e.code or 400)
            return
        requete.rediriger("/suivi/git?nom=" .. nom)
    },
  }

return M
