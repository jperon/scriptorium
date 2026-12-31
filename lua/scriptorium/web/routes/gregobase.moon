-- Route POST /gregobase/recuperer : récupère un chant GABC depuis GregoBase.
contexte = require("scriptorium.web.contexte")
acces = require("scriptorium.web.cible")
requete = require("scriptorium.web.requete")
donnees = require("scriptorium.web.donnees")
gregobase = require("scriptorium.web.gregobase")

M = {}

M.routes = () ->
  return {
    POST: {
          ["/gregobase/recuperer"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            partie = acces.valider_partie(nom, reglages, p)
            -- Chant ouvert depuis un niveau (fichier) ou seul (partie).
            fichier = p.fichier[1]
            seul = not fichier or fichier == ""
            fichier = partie or "" if seul
            if not fichier\match("%.gabc$")
              donnees.refus("Ce n’est pas un chant GABC.", 400)
            donnees.valider_fichier(contexte.racine, nom, reglages, partie, fichier) unless seul
            id = gregobase.valider_id(p.id[1])
            texte = gregobase.telecharger(id)
            base = donnees.dossier_editable(contexte.racine, nom, reglages)
            gregobase.memoriser(base, fichier, id, donnees.empreinte(texte))
            requete.reponse_json(EncodeJson({ texte: texte, id: tonumber(id) }))
          ,
    },
  }

return M
