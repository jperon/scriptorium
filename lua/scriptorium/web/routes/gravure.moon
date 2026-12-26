-- Routes de gravure, suivi et service du PDF.
contexte = require("scriptorium.web.contexte")
acces = require("scriptorium.web.cible")
requete = require("scriptorium.web.requete")
donnees = require("scriptorium.web.donnees")
inclusions = require("scriptorium.inclusions")
gravure = require("scriptorium.web.gravure")
pages = require("scriptorium.web.pages")
documents = require("scriptorium.web.documents")

M = {}

graver_document = (nom, cible, partie_redir, fichier_redir) ->
  ok_lancer, erreur_lancer = pcall(gravure.lancer, contexte.racine, nom, contexte.serveur, cible)
  if not ok_lancer
    if type(erreur_lancer) == "table" and erreur_lancer.code == 409
      donnees.refus("Texte enregistré. Une gravure est déjà en cours : attendez qu’elle " .. "finisse ou arrêtez-la, puis recommencez.", 409)
    error(erreur_lancer, 0)
  requete.succes_ou_redirection(acces.adresse("/suivi", nom, partie_redir or cible, fichier_redir))

-- Titre lisible de la ligne du plan retirée ou déplacée : titre déclaré du
-- niveau pour un \include, « Genre : Titre » pour un \cantus.

M.graver_document = graver_document

M.routes = () ->
  return {
    GET: {
          ["/suivi"]: (nom, p) ->
            reglages = donnees.reglages(contexte.racine, nom)
            partie, fichier, cible = acces.cible_de(nom, reglages, p)
            titre = documents.titre(reglages, nom)
            etat = gravure.etat(contexte.racine, nom, cible)
            e = donnees.editable(reglages)
            requete.html(pages.suivi(nom, titre, etat, acces.pdf_present(nom, etat, reglages, cible),
              acces.chemin_apercu(nom, etat, reglages, cible) != nil,
              { partie: partie, source: partie or (e and e.source),
                maitre: e and e.source,
                fichier: (fichier and fichier != "") and fichier or nil }))
          ,
          ["/etat"]: (nom, p) ->
            reglages = donnees.reglages(contexte.racine, nom)
            partie, fichier, cible = acces.cible_de(nom, reglages, p)
            etat = gravure.etat(contexte.racine, nom, cible)
            copie = unix.stat(donnees.apercu_pdf(contexte.racine, nom, cible, reglages)) != nil
            courant = acces.pdf_present(nom, etat, reglages, cible)
            apercu = copie or courant
            precedent = apercu and etat.etat != "fini" and etat.etat != "jamais" or false
            perime = acces.apercu_est_perime(nom, etat, apercu, reglages, cible)
            corps = EncodeJson({
              etat: etat.etat,
              phase: etat.phase,
              passe: etat.passe,
              page: etat.page,
              message: etat.message,
              ligne: etat.ligne,
              colonne: etat.colonne,
              fichier: etat.fichier,
              journal: pages.journal_etat(etat),
              texte: pages.texte_etat(etat),
              pdf: courant,
              apercu: apercu,
              apercu_precedent: precedent,
              apercu_perime: perime,
            })
            requete.reponse_json(corps)
          ,
          ["/sync"]: (nom, p) ->
            reglages = donnees.reglages(contexte.racine, nom)
            partie = acces.valider_partie(nom, reglages, p)
            mode = acces.mode_apercu(p, partie, false)
            partie_ap = acces.partie_apercu(mode, partie)
            etat = gravure.etat(contexte.racine, nom, partie_ap)
            chemin = acces.chemin_sync(nom, etat, reglages, partie_ap)
            if not chemin
              SetStatus(200)
              SetHeader("Content-Type", "application/json; charset=utf-8")
              SetHeader("Cache-Control", "no-store")
              SetHeader("X-Content-Type-Options", "nosniff")
              Write("[]")
              return
            texte = donnees.lire(chemin)
            if not texte or texte == ""
              texte = "[]"
            texte = acces.rapporter_enveloppe(texte, nom, reglages, partie_ap)
            SetStatus(200)
            SetHeader("Content-Type", "application/json; charset=utf-8")
            SetHeader("Cache-Control", "no-store")
            SetHeader("X-Content-Type-Options", "nosniff")
            Write(texte)
          ,
          ["/pdf"]: (nom, p) ->
            reglages = donnees.reglages(contexte.racine, nom)
            partie, fichier, cible = acces.cible_de(nom, reglages, p)
            mode = acces.mode_apercu(p, cible, true)
            partie_ap = acces.partie_apercu(mode, cible)
            etat_ap = gravure.etat(contexte.racine, nom, partie_ap)
            local chemin
            demande_apercu = p.apercu[1] and p.apercu[1] != ""
            if demande_apercu
              chemin = acces.chemin_apercu(nom, etat_ap, reglages, partie_ap)
            else
              etat = gravure.etat(contexte.racine, nom, cible)
              if acces.pdf_present(nom, etat, reglages, cible)
                chemin = donnees.pdf(contexte.racine, nom, reglages, cible)
            partie_servie = cible
            if demande_apercu then partie_servie = partie_ap
            if not chemin and demande_apercu and cible != partie and mode != "maitre"
              etat_partie = gravure.etat(contexte.racine, nom, partie)
              chemin = acces.chemin_apercu(nom, etat_partie, reglages, partie)
              if chemin then partie_servie = partie
            if not chemin
              donnees.refus(requete.PAS_DE_PDF, 404)
            nom_fichier = partie_servie and inclusions.nom_partie(partie_servie) or nom
            requete.servir_pdf(chemin, nom_fichier, p.telecharger[1])
          ,
    },
    POST: {
          ["/graver"]: (nom, p) ->
            reglages = donnees.reglages(contexte.racine, nom)
            partie = acces.valider_partie(nom, reglages, p)
            fichier = p.fichier[1]
            if fichier and fichier != "" and inclusions.est_partition_source(fichier)
              donnees.valider_fichier(contexte.racine, nom, reglages, partie, fichier)
              graver_document(nom, fichier, partie, fichier)
            else
              graver_document(nom, partie)
          ,
          ["/arreter"]: (nom, p) ->
            reglages = donnees.reglages(contexte.racine, nom)
            partie, fichier, cible = acces.cible_de(nom, reglages, p)
            gravure.arreter(contexte.racine, nom, cible)
            requete.succes_ou_redirection(acces.adresse("/suivi", nom, partie, (fichier and fichier != "" and fichier or nil)))
          ,
    },

  }

return M
