-- Routes et pages des documents.
contexte = require("scriptorium.web.contexte")
acces = require("scriptorium.web.cible")
requete = require("scriptorium.web.requete")
donnees = require("scriptorium.web.donnees")
documents = require("scriptorium.web.documents")
inclusions = require("scriptorium.inclusions")
contenu_modele = require("scriptorium.web.contenu")
versions = require("scriptorium.web.versions")
gravure = require("scriptorium.web.gravure")
routes_gravure = require("scriptorium.web.routes.gravure")
plan = require("scriptorium.web.routes.plan")
pages = require("scriptorium.web.pages")
h = require("scriptorium.web.html")
page_accueil = require("scriptorium.web.accueil")
modeles = require("scriptorium.web.modeles")
repartir_module = require("scriptorium.repartir")
suivi = require("scriptorium.web.suivi")
depot_git = require("scriptorium.depot_git")

M = {}

choisies = (recues, connues) ->
  vues = {}
  for _, v in ipairs(recues)
    vues[v] = true
  r = {}
  for _, v in ipairs(connues)
    if vues[v]
      r[#r + 1] = v
      vues[v] = nil
  inconnue = next(vues)
  if inconnue
    donnees.refus("Choix inconnu : " .. inconnue .. ". Rechargez la page, puis recommencez.")
  return r

-- Champs du formulaire de préparation d'un document à modèle (ancien formulaire renvoyé
-- après la création, ou double clic sur « Créer le document »).
champs_preparation = { "creer", "mode", "profil", "section", "annexe",
  "periode", "jour", "pieces", "format" }

est_preparation = (p) ->
  for _, cle in ipairs(champs_preparation)
    if #p[cle] > 0
      return true
  for _, champ in ipairs(donnees.champs)
    if #p[champ.nom] > 0
      return true
  return false

M.choisies = choisies
M.est_preparation = est_preparation

creer_par_nom = (p) ->
  nom = p.nom[1] or ""
  genre = p.type[1] or "modele"
  if genre == "libre"
    acces.exiger_libre()
  elseif genre != "modele"
    donnees.refus("Ce genre de document n’existe pas : choisissez un modèle dans la liste.")
  donnees.creer(contexte.racine, nom, { profil: p.profil[1], genre: genre })
  return nom

creer_depuis_modele = (p) ->
  titre = documents.titre_valide(p.titre[1])
  modele = modeles.trouver(p.modele[1]) or donnees.refus("Choisissez un modèle dans la liste.")
  if modele.genre == "libre"
    acces.exiger_libre()
  source = modele.source
  if source
    source = modeles.avec_titre(source, titre)
  return documents.creer(contexte.racine, { titre: titre, genre: modele.genre, mode: modele.mode,
    source: source, profil: p.profil[1] })



accueil = (jete, adresse_git) ->
  liste = documents.liste(contexte.racine)
  for _, d in ipairs(liste)
    reglages = donnees.reglages(contexte.racine, d.nom)
    etat = gravure.etat(contexte.racine, d.nom)
    d.etat = etat.etat
    d.pdf = acces.chemin_apercu(d.nom, etat, reglages) != nil
  auteur = suivi.lire_auteur(contexte.racine)
  requete.html(page_accueil.accueil({
    documents: liste,
    grandeurs: (contexte.depot and donnees.grandeurs(contexte.racine)) or {},
    local_seul: acces.sur_boucle_locale(),
    racine: contexte.racine,
    jete: documents.jete(contexte.racine, jete),
    auteur: auteur,
    adresse_git: adresse_git,
  }))



enregistrer = (nom, p) ->
  reglages = donnees.reglages(contexte.racine, nom)
  ordo = donnees.ordo(contexte.racine)
  sections, periodes, jours = {}, {}, {}
  for _, s in ipairs(ordo.sections)
    sections[#sections + 1] = s.id
    for _, j in ipairs(s.days or {})
      jours[#jours + 1] = j.key
  for periode in pairs(donnees.periodes(contexte.racine))
    periodes[#periodes + 1] = periode
  table.sort(periodes)
  mode = p.mode[1]
  if mode != "sections" and mode != "periodes" and mode != "jours"
    donnees.refus("Indiquez ce que le livre doit contenir : parties, périodes ou jours.")
  reglages.mode = mode
  reglages.sections = choisies(p.section, sections)
  reglages.annexes = choisies(p.annexe, sections)
  reglages.periodes = choisies(p.periode, periodes)
  reglages.jours = choisies(p.jour, jours)
  reglages.profil = p.profil[1] or reglages.profil
  valeurs = { format: p.format[1] }
  for _, champ in ipairs(donnees.champs)
    valeurs[champ.nom] = p[champ.nom][1]
  reglages.options = donnees.options(valeurs, donnees.profil(contexte.racine, reglages.profil))
  donnees.enregistrer(contexte.racine, nom, reglages)


page_document = (nom, erreur, code, partie, fichier, message, apercu_mode) ->
  reglages = donnees.reglages(contexte.racine, nom)
  local piece
  if fichier
    piece = donnees.valider_fichier(contexte.racine, nom, reglages, partie, fichier)
  cible = (fichier and donnees.extension_fichier(fichier)) and fichier or partie
  etat_cible = gravure.etat(contexte.racine, nom, cible)
  e = donnees.editable(reglages)
  apercu_propre = acces.chemin_apercu(nom, etat_cible, reglages, cible) != nil
  apercu_propre_perime = acces.apercu_est_perime(nom, etat_cible, apercu_propre, reglages, cible)
  etat_maitre = cible and gravure.etat(contexte.racine, nom, nil) or etat_cible
  apercu_maitre = cible and (acces.chemin_apercu(nom, etat_maitre, reglages, nil) != nil) or false
  mode = "partie"
  auto_graver_partie = false
  if cible
    if apercu_mode == "maitre"
      mode = "maitre"
    elseif apercu_propre and not apercu_propre_perime
      mode = "partie"
    else
      feuille = true
      if not fichier and cible == partie
        source_partie = donnees.lire_editable(contexte.racine, nom, reglages, partie) or ""
        feuille = #inclusions.lister(source_partie) == 0
      if apercu_propre
        mode = "partie" -- PDF propre périmé : l'afficher en attendant
      elseif apercu_maitre
        mode = "maitre"
      if feuille and apercu_mode != "maitre" and not gravure.en_cours(contexte.racine, nom) then
        empreinte = donnees.empreinte_editable(contexte.racine, nom, reglages, cible)
        echec_meme_texte = etat_cible.etat == "echec" and etat_cible.texte_sha256 == empreinte
        if not echec_meme_texte
          auto_graver_partie = true
  partie_ap = acces.partie_apercu(mode, cible)
  etat_ap, apercu = etat_cible, apercu_propre
  if mode == "maitre"
    etat_ap, apercu = etat_maitre, apercu_maitre
  d = { nom: nom, titre: documents.titre(reglages, nom), reglages: reglages,
    etat: etat_ap, pdf: acces.pdf_present(nom, etat_ap, reglages, partie_ap), partie: partie,
    cible_apercu: cible, partie_doc: partie,
    fichier: fichier, piece: piece,
    apercu: apercu, apercu_perime: acces.apercu_est_perime(nom, etat_ap, apercu, reglages, partie_ap),
    apercu_mode: mode, apercu_propre: apercu_propre, apercu_maitre: apercu_maitre,
    auto_graver_partie: auto_graver_partie,
    erreur: erreur, message: message, local_seul: acces.sur_boucle_locale() }
  if e
    d.editable = e
    d.modele = donnees.type(reglages) != "libre"
    d.suivi = donnees.type(reglages) == "libre" and type(reglages.depot) == "table" and reglages.depot or nil
    base_edit = donnees.dossier_editable(contexte.racine, nom, reglages)
    source_principale = base_edit .. "/" .. e.source
    st_source = unix.stat(source_principale)
    if not st_source or not unix.S_ISREG(st_source\mode())
      titre = documents.titre(reglages, nom)
      corps = {
        pages.erreur("Le fichier principal du document (« " .. e.source .. " ») est introuvable. Il a peut-être été supprimé ou déplacé lors d’une opération de suivi."),
        h.p { h.a { href: "/suivi/git?nom=" .. EscapeHtml(nom), "Ouvrir la page de suivi" } },
        h.p { h.a { href: "/", "Retour à l’accueil" } },
      }
      requete.html(pages.page("Document — " .. titre, corps), 200)
      return
    if fichier
      d.source_nom = fichier
      d.source = donnees.lire_fichier(contexte.racine, nom, reglages, fichier)
      ext = donnees.extension_fichier(fichier)
      if ext == ".ly"
        nom_f = fichier\match("([^/]+)$") or fichier
        d.titre_piece = nom_f
      else
        d.titre_piece = inclusions.titre_cantus(piece or {}, fichier)
      d.fil = donnees.fil_ariane(contexte.racine, nom, reglages, partie)
      d.fil[#d.fil + 1] = { titre: d.titre_piece }
      d.titre_niveau = d.titre_piece
    else
      d.source_nom = partie or e.source
      d.source = donnees.lire_editable(contexte.racine, nom, reglages, partie)
      if partie
        d.fil = donnees.fil_ariane(contexte.racine, nom, reglages, partie)
        d.titre_niveau = d.fil[#d.fil].titre
    -- Chant ouvert depuis un niveau (fichier) ou seul (partie).
    if d.source_nom\match("%.gabc$")
      base = donnees.dossier_editable(contexte.racine, nom, reglages)
      d.grego_id = require("scriptorium.web.gregobase").identifiant(base, d.source_nom, d.source or "")
    d.fichiers = donnees.fichiers(contexte.racine, nom, reglages)
    d.polices = donnees.polices(contexte.racine, nom, reglages)
    -- Le panneau de gauche est disponible pour tout document éditable,
    -- avec ou sans \include : le maître y figure, puis les fichiers.
    d.avec_plan = true
    d.empreinte = donnees.empreinte(d.source or "")
    if not fichier
      nombre = repartir_module.compter(d.source or "")
      if nombre
        d.repartir_nombre = nombre
        d.repartir_empreinte = d.empreinte
    if fichier
      citations = donnees.citations_fichier(contexte.racine, nom, reglages, fichier)
      d.citations_fichier = citations
      courant = partie or d.editable.source
      vu = {}
      n = 0
      for _, c in ipairs(citations)
        if c.f != courant and not vu[c.f]
          vu[c.f] = true
          n = n + 1
      d.autres_jours = n
    requete.html(pages.libre(d), code)
  else
    d.ordo = donnees.ordo(contexte.racine)
    d.periodes = donnees.periodes(contexte.racine)
    d.grandeurs = donnees.grandeurs(contexte.racine)
    d.profil = donnees.profil(contexte.racine, reglages.profil)
    requete.html(contenu_modele.document(d), code)


M.accueil = accueil
M.enregistrer = enregistrer
M.page_document = page_document

M.routes = () ->
  return {
    GET: {
          ["/doc"]: (nom, p) ->
            reglages = donnees.reglages(contexte.racine, nom)
            partie = acces.valider_partie(nom, reglages, p)
            fichier = p.fichier[1]
            if fichier == ""
              fichier = nil
            local message
            retablie = p.retablie[1]
            if retablie and retablie != ""
              temps = versions.temps(retablie)
              if not temps
                donnees.refus("Identifiant de version invalide : le lien est abîmé ou a été modifié.", 400)
              message = "Version du " .. versions.date_complete(temps) .. " rétablie."
            reparti = p.reparti[1]
            if not message and reparti and reparti\match("^%d+$")
              message = "Fichier réparti en " .. reparti .. " parties."
            avis = p.avis[1]
            if not message and avis == "source-exemple"
              message = "Aucun fichier .sil utilisable n’a été trouvé à la racine du dépôt récupéré (les noms avec espaces ou accents ne sont pas acceptés). Un document d’exemple a été ajouté : vous pouvez choisir le bon fichier depuis « Suivi »."
            mode = acces.mode_apercu(p, partie, false)
            page_document(nom, nil, nil, partie, fichier, message, mode)
          ,
          ["/joint"]: (nom, p) ->
            reglages = donnees.reglages(contexte.racine, nom)
            partie = acces.valider_partie(nom, reglages, p)
            fichier = p.fichier[1] or ""
            if fichier == ""
              donnees.refus("Nom de fichier manquant.", 400)
            chemin = donnees.lire_joint(contexte.racine, nom, fichier, reglages)
            requete.servir_fichier(chemin, fichier, p.telecharger[1])
          ,
          ["/versions"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            acces.exiger_libre()
            partie = acces.valider_partie(nom, reglages, p)
            fichier = p.fichier[1]
            if fichier == ""
              fichier = nil
            local piece
            if fichier
              piece = donnees.valider_fichier(contexte.racine, nom, reglages, partie, fichier)
            e = donnees.editable(reglages)
            rel = fichier or partie or e.source
            local titre_niveau
            if fichier
              titre_niveau = inclusions.titre_cantus(piece, fichier)
            elseif partie
              fil = donnees.fil_ariane(contexte.racine, nom, reglages, partie)
              titre_niveau = fil[#fil] and fil[#fil].titre
            base = donnees.dossier_editable(contexte.racine, nom, reglages)
            liste = versions.lister(base, rel)
            for _, version in ipairs(liste)
              version.date = versions.date_fr(version.temps)
            choisi = p.version[1]
            local selection, lignes, changees, identique
            if choisi and choisi != ""
              temps = versions.temps(choisi)
              if not temps
                donnees.refus("Identifiant de version invalide : le lien est abîmé ou a été modifié.", 400)
              texte = versions.lire(base, rel, choisi)
              if texte == nil
                donnees.refus("Cette version n’existe plus : choisissez-en une dans la liste.", 404)
              local actuel
              if fichier
                actuel = donnees.lire_fichier(contexte.racine, nom, reglages, fichier)
              else
                actuel = donnees.lire_editable(contexte.racine, nom, reglages, partie)
              identique = actuel == texte
              if not identique
                lignes, changees = versions.diff_lignes(actuel, texte)
              selection = {
                id: choisi,
                texte: texte,
                date_complete: versions.date_complete(temps),
              }
            requete.html(pages.versions({
              nom: nom, titre: documents.titre(reglages, nom), titre_niveau: titre_niveau,
              partie: partie, fichier: fichier, rel: rel,
              versions: liste, selection: selection,
              lignes: lignes, changees: changees, identique: identique,
            }))
          ,
    },
    POST: {
          ["/documents"]: (_, p) ->
            -- Validation de la branche principale AVANT la creation si suivi demande.
            suivre = p.suivre and p.suivre[1] == "1"
            principale = "main"
            if suivre
              principale = suivi.valider_principale(suivi.git(), (p.principale and p.principale[1]) or "")
            -- Sans titre : l'ancienne demande, par identifiant.
            nom = p.titre[1] and creer_depuis_modele(p) or creer_par_nom(p)
            if suivre
              modele = nil
              if p.modele and p.modele[1]
                modele = modeles.trouver(p.modele[1])
              if modele and modele.genre == "libre"
                opts = {
                  principale: principale,
                  nom_auteur: (p.nom_auteur and p.nom_auteur[1]) or "",
                  courriel: (p.courriel and p.courriel[1]) or "",
                }
                ok_s, res_s = pcall(suivi.suivre, contexte.racine, nom, opts)
                if not ok_s
                  err = res_s
                  message = (type(err) == "table" and err.message) or tostring(err)
                  requete.html(pages.page("Document créé", {
                    h.p("Le document « " .. pages.E(nom) .. " » est créé, mais son historique n’a pas pu commencer : " .. pages.E(message)),
                    h.p { h.a { href: "/doc?nom=" .. pages.E(nom), "Ouvrir le document" } },
                    h.p { h.a { href: "/suivi/git?nom=" .. pages.E(nom), "Page Suivi" } },
                  }), 200)
                  return
            requete.rediriger("/doc?nom=" .. nom)
          ,
          ["/renommer"]: (nom, p) ->
            documents.renommer(contexte.racine, nom, p.titre[1])
            requete.rediriger("/")
          ,
          ["/dupliquer"]: (nom) ->
            documents.dupliquer(contexte.racine, nom)
            requete.rediriger("/")
          ,
          ["/corbeille"]: (nom, p) ->
            reglages = donnees.reglages(contexte.racine, nom)
            titre = documents.titre(reglages, nom)
            cible = gravure.exclusivement(contexte.racine, nom, () ->
              return p.confirme[1] and documents.jeter(contexte.racine, nom)
            )
            if not cible
              requete.html(page_accueil.confirmer_corbeille(nom, titre))
              return
            requete.rediriger("/?corbeille=" .. cible)
          ,
          ["/joint"]: (nom, p) ->
            reglages = donnees.reglages(contexte.racine, nom)
            partie = acces.valider_partie(nom, reglages, p)
            fichier = p.fichier[1] or ""
            if fichier == ""
              donnees.refus("Nom de fichier manquant.", 400)
            chemin = donnees.lire_joint(contexte.racine, nom, fichier, reglages)
            requete.servir_fichier(chemin, fichier, p.telecharger[1])
          ,
          ["/versions"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            acces.exiger_libre()
            partie = acces.valider_partie(nom, reglages, p)
            fichier = p.fichier[1]
            if fichier == ""
              fichier = nil
            if fichier
              donnees.valider_fichier(contexte.racine, nom, reglages, partie, fichier)
            id = p.version[1]
            temps = versions.temps(id)
            if not temps
              donnees.refus("Identifiant de version invalide : le lien est abîmé ou a été modifié.", 400)
            e = donnees.editable(reglages)
            rel = fichier or partie or e.source
            base = donnees.dossier_editable(contexte.racine, nom, reglages)
            texte = versions.lire(base, rel, id)
            if texte == nil
              donnees.refus("Cette version n’existe plus : choisissez-en une dans la liste.", 404)
            if fichier
              donnees.enregistrer_fichier(contexte.racine, nom, texte, reglages, fichier, { forcer: true })
            else
              donnees.enregistrer_editable(contexte.racine, nom, texte, reglages, partie, { forcer: true })
            requete.succes_ou_redirection(acces.adresse("/doc", nom, partie, fichier) .. "&retablie=" .. id)
          ,
          ["/doc"]: (nom, p) ->
            reglages = donnees.reglages(contexte.racine, nom)
            partie = acces.valider_partie(nom, reglages, p)
            fichier = p.fichier[1]
            if fichier == ""
              fichier = nil
            if donnees.editable(reglages)
              if fichier
                donnees.valider_fichier(contexte.racine, nom, reglages, partie, fichier)
                source = p.source[1]
                if source == nil
                  donnees.refus("Le texte n’a pas été reçu : rechargez la page, puis recommencez.", 400)
                empreinte_recue = p.empreinte[1]
                if empreinte_recue and empreinte_recue != ""
                  actuel = donnees.lire_fichier(contexte.racine, nom, reglages, fichier)
                  if empreinte_recue != donnees.empreinte(actuel)
                    donnees.refus("Le fichier a été modifié pendant votre édition : rechargez la page pour voir la version actuelle, puis refaites votre changement.", 412)
                donnees.enregistrer_fichier(contexte.racine, nom, source, reglages, fichier)
                reglages.graver_auto = p.graver_auto[1] != nil
                donnees.enregistrer(contexte.racine, nom, reglages)
                if p.graver[1]
                  if inclusions.est_partition_source(fichier)
                    routes_gravure.graver_document(nom, fichier, partie, fichier)
                  else
                    routes_gravure.graver_document(nom, partie)
                else
                  requete.succes_ou_redirection(acces.adresse("/doc", nom, partie, fichier))
                return
              source = p.source[1]
              if source == nil
                if est_preparation(p)
                  -- Ancien formulaire de préparation renvoyé après la création :
                  -- le document existe déjà, ne rien écrire.
                  requete.succes_ou_redirection(acces.adresse("/doc", nom, partie))
                else
                  donnees.refus("Le texte n’a pas été reçu : rechargez la page, puis recommencez.", 400)
                return
              empreinte_recue = p.empreinte[1]
              if empreinte_recue and empreinte_recue != ""
                actuel = donnees.lire_editable(contexte.racine, nom, reglages, partie)
                if empreinte_recue != donnees.empreinte(actuel)
                  donnees.refus("Le texte a été modifié pendant votre édition : rechargez la page pour voir la version actuelle, puis refaites votre changement.", 412)
              donnees.enregistrer_editable(contexte.racine, nom, source, reglages, partie)
              reglages.graver_auto = p.graver_auto[1] != nil
              donnees.enregistrer(contexte.racine, nom, reglages)
              if p.graver[1]
                routes_gravure.graver_document(nom, partie)
              else
                requete.succes_ou_redirection(acces.adresse("/doc", nom, partie))
              return
            if p.creer[1]
              acces.exiger_libre()
              ok, resultat, code = pcall(() ->
                enregistrer(nom, p)
                choix = donnees.reglages(contexte.racine, nom)
                -- Un choix vide est refusé avant toute écriture du document.
                donnees.selection(donnees.ordo(contexte.racine), choix)
                ok_creation, message = gravure.exclusivement(contexte.racine, nom, () ->
                  return gravure.creer_document(contexte.racine, nom, choix)
                )
                if not ok_creation
                  return "Création du document impossible : " .. message, 500
                choix.cree = true
                donnees.enregistrer(contexte.racine, nom, choix)
                donnees.maj_empreinte(contexte.racine, nom, choix)
                return nil
              )
              if not ok
                if type(resultat) == "table"
                  page_document(nom, resultat.message, 400)
                  return
                error(resultat, 0)
              if resultat
                page_document(nom, resultat, code or 400)
                return
              requete.rediriger("/doc?nom=" .. nom)
              return
            if p.graver[1]
              donnees.refus("Ce document à modèle est encore en préparation : cliquez sur « Créer le document ».")
            enregistrer(nom, p)
            if p.pieces[1]
              -- Le choix des pièces d'un jour, après avoir enregistré.
              jour = plan.jour_demande({ jour: p.pieces })
              requete.rediriger("/pieces?nom=" .. nom .. "&jour=" .. EscapeParam(jour.key))
            else
              requete.succes_ou_redirection("/doc?nom=" .. nom)
          ,
          ["/fichier"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            partie = acces.valider_partie(nom, reglages, p)
            nom_fichier, contenu, champs = requete.televersement()
            destination = (champs and champs.chemin) or ""
            fichier = if destination != ""
              (destination\gsub("\\", "/"))
            else
              -- sans destination explicite : nom de fichier simple (pas de chemin).
              -- un chemin complet navigateur est réduit au basename.
              brut = nom_fichier
              if brut\find("..", 1, true) or brut\sub(1, 1) == "/"
                brut
              elseif brut\find("/", 1, true) or brut\find("\\", 1, true)
                (brut\gsub(".*[/\\]", ""))
              else
                brut
            donnees.ajouter_fichier(contexte.racine, nom, fichier, contenu, reglages)
            requete.rediriger(acces.adresse("/doc", nom, partie))
          ,
          ["/refaire"]: (nom) ->
            acces.exiger_libre()
            nouveau = documents.refaire(contexte.racine, nom)
            requete.rediriger("/doc?nom=" .. nouveau)
          ,
          ["/fichier/supprimer"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            partie = acces.valider_partie(nom, reglages, p)
            donnees.supprimer_fichier(contexte.racine, nom, p.fichier[1] or "", reglages)
            requete.rediriger(acces.adresse("/doc", nom, partie))
          ,
    },

  }

return M
