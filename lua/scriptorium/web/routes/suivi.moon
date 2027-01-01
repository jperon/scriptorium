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

M.routes = () ->
  return {
    GET: {
      ["/suivi/git"]: (nom, p) ->
        acces.exiger_libre()
        reglages = donnees.reglages(contexte.racine, nom)
        d = {
          nom: nom,
          titre: documents.titre(reglages, nom),
          local_seul: acces.sur_boucle_locale(),
          suivi: suivi.suivi(reglages),
          depot: reglages.depot,
          sils: {},
        }
        if d.suivi
          _reglages, _depot, etat, err = suivi.etat_depot(contexte.racine, nom)
          d.fichiers = etat and etat.fichiers or {}
          d.branche = etat and etat.branche or nil
          d.erreur_etat = err
          d.sils = suivi.sources_disponibles(contexte.racine, nom)
        requete.html(pages_suivi.page_suivi(d))
    },
    POST: {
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
        -- n'accepter qu'un .sil existant à la racine du dépôt
        base = donnees.dossier_editable(contexte.racine, nom, reglages)
        st = unix.stat(base .. "/" .. source, unix.AT_SYMLINK_NOFOLLOW)
        if not st or not unix.S_ISREG(st\mode())
          donnees.refus("Ce fichier principal n’existe pas dans le document.")
        d.source = source
        d.confirmer = p.confirmer[1] == "1"
        donnees.enregistrer(contexte.racine, nom, reglages)
        requete.rediriger("/suivi/git?nom=" .. nom)
    },
  }

return M
