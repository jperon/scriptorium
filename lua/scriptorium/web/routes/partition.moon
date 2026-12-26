-- Route POST /partition (création de partition GABC ou LilyPond).
contexte = require("scriptorium.web.contexte")
acces = require("scriptorium.web.cible")
requete = require("scriptorium.web.requete")
donnees = require("scriptorium.web.donnees")
documents = require("scriptorium.web.documents")
inclusions = require("scriptorium.inclusions")

M = {}

TYPES = {
  gabc: {
    dossier: "gabc",
    ext: ".gabc",
    modele: (t) ->
      nom_chant = t != "" and t or "Chant"
      return "name:" .. nom_chant\gsub("[;\r\n%%]", " ") .. ";\n%%\n(c4) A(g) (::)\n"
    ,
    commande: (rel, reglages) ->
      if donnees.type(reglages) == "libre"
        return "\\gabcfile{" .. rel .. "}"
      return "\\cantus{" .. rel .. "}"
    ,
    module: (reglages) ->
      if donnees.type(reglages) == "libre"
        return "packages.gabc"
      return nil
    ,
  },
  ly: {
    dossier: "partitions",
    ext: ".ly",
    modele: (t) ->
      entete = t != "" and ('\\header { title = "' .. t\gsub('[\\"]', '') .. '" }\n') or ""
      return '\\version "2.24.0"\n' .. entete .. "\\relative c' {\n  c4 d e f | g2 g |\n}\n"
    ,
    commande: (rel, reglages) ->
      return "\\lilypondfile{" .. rel .. "}"
    ,
    module: (reglages) -> return "packages.lilypond",
  },
}

M.routes = () ->
  return {
    POST: {
          ["/partition"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            partie = acces.valider_partie(nom, reglages, p)
            type_p = p.type[1] or "gabc"
            titre = (p.titre[1] or "")\gsub("[\r\n%z]", " ")\match("^%s*(.-)%s*$")
            source = p.source[1]
            if source == nil
              donnees.refus("Le texte n’a pas été reçu : rechargez la page, puis recommencez.", 400)
            empreinte = p.empreinte[1]
            if empreinte and empreinte != ""
              actuel = donnees.lire_editable(contexte.racine, nom, reglages, partie)
              if empreinte != donnees.empreinte(actuel)
                donnees.refus("Le texte a changé entre-temps : rechargez la page.", 409)
            base = donnees.dossier_editable(contexte.racine, nom, reglages)

            cfg = TYPES[type_p]
            if not cfg
              donnees.refus("Type de partition inconnu.", 400)
            repli = type_p == "ly" and "partition" or "chant"
            nom_base = documents.identifiant(titre, repli)
            dossier = base .. "/" .. cfg.dossier
            etatd = unix.stat(dossier, unix.AT_SYMLINK_NOFOLLOW)
            if not etatd
              assert(unix.makedirs(dossier))
            local rel
            for i = 1, 1000
              suffixe = i == 1 and "" or ("-" .. i)
              candidat = cfg.dossier .. "/" .. nom_base .. suffixe .. cfg.ext
              if inclusions.chemin_valide(base, candidat, nil, cfg.ext) and donnees.ecrire_exclusif(base .. "/" .. candidat, cfg.modele(titre)) then
                rel = candidat
                break
            if not rel
              donnees.refus("Impossible de créer la partition.", 500)

            ligne = tonumber(p.ligne[1] or "")
            nouveau, err_ins = inclusions.inserer_citation(source, ligne, cfg.commande(rel, reglages))
            if not nouveau
              error(err_ins or "insertion impossible", 0)

            module_requis = cfg.module and cfg.module(reglages) or nil
            e = donnees.editable(reglages)
            maitre = e.source
            rel_edite = partie or maitre
            local ancien_maitre
            if module_requis
              texte_maitre = (rel_edite == maitre) and nouveau or donnees.lire_editable(contexte.racine, nom, reglages, nil)
              avec_use, err_am = inclusions.ajouter_module(texte_maitre, module_requis)
              if not avec_use
                error(err_am or "insertion impossible", 0)
              if avec_use != texte_maitre
                if rel_edite == maitre
                  nouveau = avec_use
                else
                  ancien_maitre = texte_maitre
                  ok_m, err_m = pcall(donnees.enregistrer_editable, contexte.racine, nom, avec_use, reglages, nil, { forcer: true })
                  if not ok_m
                    pcall(unix.unlink, base .. "/" .. rel)
                    error(err_m, 0)

            ok_e, err_e = pcall(donnees.enregistrer_editable, contexte.racine, nom, nouveau, reglages, partie)
            if not ok_e
              pcall(unix.unlink, base .. "/" .. rel)
              if ancien_maitre
                pcall(donnees.enregistrer_editable, contexte.racine, nom, ancien_maitre, reglages, nil, { forcer: true })
              error(err_e, 0)
            url = acces.adresse("/doc", nom, partie, rel)
            requete.reponse_json(EncodeJson({ url: url, fichier: rel }))
          ,
    },

  }

return M
