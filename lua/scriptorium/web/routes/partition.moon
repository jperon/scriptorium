-- Route POST /partition (création de partition GABC ou LilyPond).
contexte = require("scriptorium.web.contexte")
acces = require("scriptorium.web.cible")
requete = require("scriptorium.web.requete")
donnees = require("scriptorium.web.donnees")
documents = require("scriptorium.web.documents")
inclusions = require("scriptorium.inclusions")

M = {}

module_charge = (texte, module) ->
  pat = module\gsub("%.", "%%.")
  for ligne in ((texte or "") .. "\n")\gmatch("([^\n]*)\n")
    sans = ligne\gsub("%%.*", "")
    if sans\match("\\use%f[%W]") or sans\match("\\script%f[%W]")
      if sans\match("module%s*=%s*[\"']*" .. pat) or sans\match("src%s*=%s*[\"']*" .. pat) then
        return true
  return false

ajouter_use = (texte, module) ->
  ligne_use = "\\use[module=" .. module .. "]"
  ls = {}
  for l in ((texte or "") .. "\n")\gmatch("([^\n]*)\n")
    ls[#ls + 1] = l
  local dernier
  for i, l in ipairs(ls)
    sans = l\gsub("%%.*", "")
    if sans\match("\\use%f[%W]")
      dernier = i
  local pos
  if dernier
    pos = dernier + 1
  else
    for i, l in ipairs(ls)
      sans = l\gsub("%%.*", "")
      if sans\match("\\begin%f[%W]") and sans\match("{document}")
        pos = i
        break
  if not pos then pos = 1
  table.insert(ls, pos, ligne_use)
  return table.concat(ls, "\n")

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

            ls = {}
            for l in (source .. "\n")\gmatch("([^\n]*)\n")
              ls[#ls + 1] = l
            if #ls == 0 then ls[1] = ""
            ligne = tonumber(p.ligne[1] or "")
            ligne_apres = #ls
            if ligne and ligne > 0
              ligne_apres = math.max(1, math.min(math.floor(ligne), #ls))
              point = inclusions.point_insertion_cantus(source, ligne_apres)
              if type(point) == "number"
                ligne_apres = point
            insertion = ligne_apres + 1
            local debut_doc, fin_doc
            for i, l in ipairs(ls)
              sans = l\gsub("%%.*", "")
              if not debut_doc and sans\match("\\begin%f[%W]") and sans\match("{document}")
                debut_doc = i
              if not fin_doc and sans\match("\\end%s*{document}")
                fin_doc = i
            if debut_doc and insertion <= debut_doc then insertion = debut_doc + 1
            if fin_doc and insertion > fin_doc then insertion = fin_doc
            if insertion < 1 then insertion = 1
            if insertion > #ls + 1 then insertion = #ls + 1
            table.insert(ls, insertion, cfg.commande(rel, reglages))
            nouveau = table.concat(ls, "\n")

            module_requis = cfg.module and cfg.module(reglages) or nil
            e = donnees.editable(reglages)
            maitre = e.source
            rel_edite = partie or maitre
            local ancien_maitre
            if module_requis
              texte_maitre = (rel_edite == maitre) and nouveau or donnees.lire_editable(contexte.racine, nom, reglages, nil)
              if not module_charge(texte_maitre, module_requis)
                avec_use = ajouter_use(texte_maitre, module_requis)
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
