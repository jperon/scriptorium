-- Routes GregoBase : récupération d'un chant et actualisation en lot.
contexte = require("scriptorium.web.contexte")
acces = require("scriptorium.web.cible")
requete = require("scriptorium.web.requete")
donnees = require("scriptorium.web.donnees")
documents = require("scriptorium.web.documents")
inclusions = require("scriptorium.inclusions")
versions = require("scriptorium.web.versions")
pages = require("scriptorium.web.pages")
gregobase = require("scriptorium.web.gregobase")
compare = require("scriptorium.web.gregobase_compare")

M = {}

-- Fichiers .gabc cités par le document/partie et ses sous-parties.
gabc_cites = (racine, nom, reglages, partie) ->
  e = donnees.editable(reglages)
  depart = partie or e.source
  base = donnees.dossier_editable(racine, nom, reglages)
  contenus = {}
  analyse = inclusions.parcourir_inspecte(depart, (rel) ->
    return nil unless rel and inclusions.chemin_relatif_valide(rel, ".sil")
    contenu = donnees.lire(base .. "/" .. rel)
    if contenu == nil
      return nil
    contenus[rel] = contenu
    return inclusions.lister(contenu)
  )
  vus = {}
  r = {}
  for _, rel in ipairs(analyse.ordre)
    contenu = contenus[rel]
    if contenu
      for _, piece in ipairs(inclusions.cantus_avec_gabcfile(contenu))
        src = piece.source
        if src and type(src) == "string" and src\match("%.gabc$") and not vus[src]
          if inclusions.chemin_relatif_valide(src, ".gabc")
            vus[src] = true
            r[#r + 1] = src
  return r, base, depart

empreinte_memorisee = (base, fichier) ->
  chemin = base .. "/gregobase.json"
  contenu = donnees.lire(chemin)
  return nil unless contenu
  ok, info = pcall(DecodeJson, contenu)
  return nil unless ok and type(info) == "table" and type(info.chants) == "table"
  entree = info.chants[fichier]
  if type(entree) == "table"
    return entree.empreinte
  nil

M.routes = () ->
  return {
    GET: {
          ["/gregobase/actualiser"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            acces.exiger_libre()
            partie = acces.valider_partie(nom, reglages, p)
            fichiers, base = gabc_cites(contexte.racine, nom, reglages, partie)
            avec_id = 0
            sans_id = 0
            for _, src in ipairs(fichiers)
              texte = donnees.lire(base .. "/" .. src)
              id = gregobase.identifiant(base, src, texte)
              if id
                avec_id += 1
              else
                sans_id += 1
            requete.html(pages.gregobase_actualiser({
              nom: nom,
              titre: documents.titre(reglages, nom),
              partie: partie,
              total: #fichiers,
              avec_id: avec_id,
              sans_id: sans_id,
            }))
          ,
    },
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
          ["/gregobase/comparer"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            acces.exiger_libre()
            partie = acces.valider_partie(nom, reglages, p)
            fichiers, base = gabc_cites(contexte.racine, nom, reglages, partie)
            export_index = gregobase.charger_export(contexte.racine)
            differences = {}
            sans_id = {}
            absents = {}
            for _, src in ipairs(fichiers)
              texte_local = donnees.lire(base .. "/" .. src)
              if texte_local == nil
                continue
              id = gregobase.identifiant(base, src, texte_local)
              if not id
                sans_id[#sans_id + 1] = src
                continue
              distant = gregobase.gabc_export(export_index, id)
              if not distant
                absents[#absents + 1] = { fichier: src, id: id }
                continue
              if compare.normaliser(texte_local) != compare.normaliser(distant)
                fusion = compare.fusionner(texte_local, distant)
                retires, marques_retires = versions.diff_mots(fusion, texte_local)
                ajoutes, marques_ajoutes = versions.diff_mots(texte_local, fusion)
                emp_local = donnees.empreinte(texte_local)
                emp_memo = empreinte_memorisee(base, src)
                local statut, coche
                if not emp_memo
                  statut = "peut contenir vos corrections"
                  coche = false
                elseif emp_memo == emp_local
                  statut = nil
                  coche = true
                else
                  statut = "modifié ici"
                  coche = false
                incipit = texte_local\match("name%s*:%s*([^;\n]*)") or src
                differences[#differences + 1] = {
                  fichier: src,
                  id: id,
                  incipit: incipit\match("^%s*(.-)%s*$") or incipit,
                  fusion: fusion,
                  ici: { retires, marques_retires },
                  gregobase: { ajoutes, marques_ajoutes },
                  empreinte: emp_local,
                  statut: statut,
                  coche: coche,
                }
            requete.html(pages.gregobase_comparer({
              nom: nom,
              titre: documents.titre(reglages, nom),
              partie: partie,
              differences: differences,
              sans_id: sans_id,
              absents: absents,
              total: #fichiers,
            }))
          ,
          ["/gregobase/appliquer"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            acces.exiger_libre()
            partie = acces.valider_partie(nom, reglages, p)
            -- fichiers cochés
            coches = {}
            if type(p.fichier) == "table"
              for i = 1, #p.fichier
                v = p.fichier[i]
                if type(v) == "string" and v != ""
                  coches[v] = true
            -- empreintes vues (fichier\tsha256)
            vus = {}
            if type(p.vu) == "table"
              for i = 1, #p.vu
                v = p.vu[i]
                if type(v) == "string"
                  f, emp = v\match("^(.-)|([%x]+)$")
                  if f and emp
                    vus[f] = emp
            -- recalculer la liste autorisée
            fichiers, base = gabc_cites(contexte.racine, nom, reglages, partie)
            autorise = {}
            for _, src in ipairs(fichiers)
              autorise[src] = true
            export_index = gregobase.charger_export(contexte.racine)
            actualises = {}
            ignores = {}
            for fichier in pairs(coches)
              if not autorise[fichier]
                ignores[#ignores + 1] = { fichier: fichier, raison: "fichier non autorisé" }
                continue
              unless inclusions.chemin_relatif_valide(fichier, ".gabc")
                ignores[#ignores + 1] = { fichier: fichier, raison: "fichier non autorisé" }
                continue
              texte_local = donnees.lire(base .. "/" .. fichier)
              if texte_local == nil
                ignores[#ignores + 1] = { fichier: fichier, raison: "fichier absent" }
                continue
              emp_vue = vus[fichier]
              if not emp_vue or donnees.empreinte(texte_local) != emp_vue
                ignores[#ignores + 1] = { fichier: fichier, raison: "modifié entre-temps" }
                continue
              id = gregobase.identifiant(base, fichier, texte_local)
              if not id
                ignores[#ignores + 1] = { fichier: fichier, raison: "sans identifiant GregoBase" }
                continue
              distant = gregobase.gabc_export(export_index, id)
              if not distant
                ignores[#ignores + 1] = { fichier: fichier, raison: "absent de l’export GregoBase" }
                continue
              fusion = compare.fusionner(texte_local, distant)
              ok, err = pcall(donnees.enregistrer_fichier, contexte.racine, nom, fusion, reglages, fichier, { forcer: true })
              if not ok
                ignores[#ignores + 1] = { fichier: fichier, raison: "enregistrement refusé" }
                continue
              gregobase.memoriser(base, fichier, id, donnees.empreinte(fusion))
              actualises[#actualises + 1] = fichier
            requete.html(pages.gregobase_appliquer({
              nom: nom,
              titre: documents.titre(reglages, nom),
              partie: partie,
              actualises: actualises,
              ignores: ignores,
            }))
          ,
    },
  }

return M
