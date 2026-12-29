-- Routes et aides du plan, de l'arbre et de la répartition.
contexte = require("scriptorium.web.contexte")
acces = require("scriptorium.web.cible")
requete = require("scriptorium.web.requete")
donnees = require("scriptorium.web.donnees")
documents = require("scriptorium.web.documents")
inclusions = require("scriptorium.inclusions")
contenu_modele = require("scriptorium.web.contenu")
versions = require("scriptorium.web.versions")
repartir_module = require("scriptorium.repartir")
gravure = require("scriptorium.web.gravure")
pages = require("scriptorium.web.pages")
modeles = require("scriptorium.web.modeles")

M = {}

completer_arbre = (noeud, nom, reglages, ctx) ->
  ctx = ctx or {
    base_gravures: donnees.dossier_editable(contexte.racine, nom, reglages) .. "/gravures/",
    dossier_document: donnees.dossier(contexte.racine, nom),
    pdf_maitre: donnees.pdf(contexte.racine, nom, reglages),
  }
  partie = noeud.partie
  local dossier
  if partie
    dossier = ctx.base_gravures .. inclusions.chemin_gravure(partie)
  else
    dossier = ctx.dossier_document
  local etat
  apercu = false
  if not noeud.manquant
    dossier_etat = unix.stat(dossier)
    if dossier_etat and unix.S_ISDIR(dossier_etat\mode())
      if unix.stat(dossier .. "/dernier.pdf")
        apercu = true
      etat = gravure.etat_fichier(dossier)
      if not apercu and etat.etat == "fini"
        local pdf
        if partie
          pdf = dossier .. "/" .. inclusions.nom_partie(partie) .. ".pdf"
        else
          pdf = ctx.pdf_maitre
        apercu = pdf != nil and unix.stat(pdf) != nil
  if apercu and donnees.est_perime(noeud._empreinte, etat)
    noeud.apercu = "en-retard"
  elseif apercu
    noeud.apercu = "a-jour"
  else
    noeud.apercu = "absent"
  noeud._empreinte = nil
  for _, enfant in ipairs(noeud.enfants)
    completer_arbre(enfant, nom, reglages, ctx)


titre_element_plan = (base, genre, element) ->
  if genre == "cantus"
    return inclusions.titre_cantus(element, element.source or element.id)
  local enfant
  if inclusions.chemin_valide(base, element.chemin)
    enfant = donnees.lire(base .. "/" .. element.chemin)
  return inclusions.titre_niveau(enfant, element.titre, element.chemin)

-- Claviers des \dies déjà présents dans le document atteint depuis le maître.

clavis_du_document = (base, depart) ->
  utilises = {}
  inclusions.parcourir_inspecte(depart, (rel) ->
    if not inclusions.chemin_valide(base, rel)
      return nil
    contenu = donnees.lire(base .. "/" .. rel)
    if contenu == nil
      return nil
    for cle in pairs(inclusions.clavis_jours(contenu))
      utilises[cle] = true
    return inclusions.lister(contenu)
  )
  return utilises

-- Modules du générateur embarqués (liturgie, gabc_ortho) pour le commentaire
-- exact des lignes \cantus ; le chemin SILE n'est ouvert que le temps du
-- premier chargement.

module_liturgie = () ->
  ok, module = pcall(require, "liturgie")
  if ok
    return module
  ancien = package.path
  package.path = "/zip/?.lua;/zip/?/init.lua;/zip/sile/?.lua;" .. "/zip/sile/vendor/gabc/?.lua;" .. ancien
  trouve, resultat = pcall(require, "liturgie")
  if trouve
    pcall(require, "gabc_ortho")
  package.path = ancien
  if not trouve
    return nil
  return resultat

-- Commentaire de fin de ligne d'un \cantus, comme le générateur : genre
-- latin et titre de base du GABC dans l'orthographe du profil.

commentaire_cantus_web = (racine, reglages, gabc, genre_brut) ->
  liturgie = module_liturgie()
  local orthography
  if reglages and reglages.profil
    ok, profil = pcall(donnees.profil, racine, reglages.profil)
    if ok and profil and profil.gabc
      orthography = profil.gabc.orthography
  if not liturgie
    titre = gabc\match("^name:%s*(.-)%s*;")
    genre = genre_brut or ""
    if titre and titre != ""
      return "% " .. genre .. " : " .. titre
    if genre != ""
      return "% " .. genre
    return ""
  genre = liturgie.orthographier(
    liturgie.genre_partie(genre_brut or ""), orthography)
  titre = liturgie.titre_gabc(gabc)
  if titre
    titre = liturgie.orthographier(titre, orthography)
    return "% " .. genre .. " : " .. titre
  if genre != ""
    return "% " .. genre
  return ""


dossier_gabc = (base) ->
  dossier = base .. "/gabc"
  etat = unix.stat(dossier, unix.AT_SYMLINK_NOFOLLOW)
  if etat
    if not unix.S_ISDIR(etat\mode())
      donnees.refus("Le dossier gabc/ du document n’est pas un dossier.", 400)
    return dossier
  ok = unix.makedirs(dossier)
  if not ok
    etat = unix.stat(dossier, unix.AT_SYMLINK_NOFOLLOW)
    if not (etat and unix.S_ISDIR(etat\mode()))
      donnees.refus("Création du dossier gabc/ impossible.", 500)
  return dossier


sans_caractere_genant = (texte) ->
  return not (texte\find("\n", 1, true) or texte\find("\r", 1, true) or texte\find("\0", 1, true) or texte\find(";", 1, true))

-- Ajoute un chant (choisi dans le cache par « id », ou à saisir par « titre »
-- et « genre_chant ») : écrit son GABC seulement s'il manque (jamais
-- écrasé), l'insère après le bloc indiqué ou à la fin du jour, et ouvre le
-- GABC créé pour une saisie.

ajouter_chant_plan = (racine, nom, reglages, p, partie, contenu, base) ->
  local ligne_cible
  ligne_texte = p.ligne[1]
  if ligne_texte and ligne_texte != ""
    if not ligne_texte\match("^%d+$")
      donnees.refus("Numéro de ligne invalide.", 400)
    ligne_cible = tonumber(ligne_texte)
  ligne_apres, erreur = inclusions.point_insertion_cantus(contenu, ligne_cible)
  if not ligne_apres
    donnees.refus(erreur, 400)
  id_cache = p.id[1]
  local source_rel, gabc, genre_brut, titre
  gabc_cree = false
  local ouvrir
  if id_cache and id_cache != ""
    if not id_cache\match("^%d+$")
      donnees.refus("Identifiant de chant invalide.", 400)
    chant = donnees.gabc_du_cache(racine, id_cache)
    if not chant
      donnees.refus("Ce chant n’existe pas dans le cache du modèle : " .. "choisissez-en un autre.", 404)
    gabc = chant.gabc
    source_rel = "gabc/" .. id_cache .. ".gabc"
    genre_brut = chant.usage
    if not genre_brut or genre_brut == ""
      entete = gabc\match("^(.-)\n%%") or gabc
      office = entete\match("office%-part%s*:%s*([^;\n]*)")
      if office
        genre_brut = office\match("^%s*(.-)%s*$")
    if not inclusions.chemin_valide(base, source_rel, nil, ".gabc")
      donnees.refus("Chemin de chant invalide.", 400)
    chemin = base .. "/" .. source_rel
    if not unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
      dossier_gabc(base)
      if donnees.enregistrer_fichier(racine, nom, gabc, reglages, source_rel,
        { brut: true, sans_ecraser: true }) then
        gabc_cree = true
      elseif not unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
        donnees.refus("Écriture du chant impossible.", 500)
    titre = chant.titre
  else
    titre_saisi = p.titre[1]
    genre_saisi = p.genre_chant[1]
    if titre_saisi == nil or titre_saisi\match("^%s*$")
      donnees.refus("Indiquez le titre du chant.", 400)
    if genre_saisi == nil or genre_saisi\match("^%s*$")
      donnees.refus("Indiquez le genre du chant.", 400)
    titre = titre_saisi\match("^%s*(.-)%s*$")
    genre_brut = genre_saisi\match("^%s*(.-)%s*$")
    if not sans_caractere_genant(titre) or not sans_caractere_genant(genre_brut)
      donnees.refus("Le titre et le genre ne peuvent pas contenir ; ni de saut de ligne.", 400)
    gabc = "name:" .. titre .. ";\noffice-part:" .. genre_brut .. ";\n%%\n(c4) A(g) (::)\n"
    dossier_gabc(base)
    local choisi
    for i = 1, 1000
      candidat = i == 1 and "chant" or ("chant-" .. i)
      rel = "gabc/" .. candidat .. ".gabc"
      if inclusions.chemin_valide(base, rel, nil, ".gabc") and donnees.enregistrer_fichier(racine, nom, gabc, reglages, rel,
          { sans_ecraser: true }) then
        choisi = rel
        break
    if not choisi
      donnees.refus("Impossible de créer le chant : aucun nom libre dans gabc/.", 500)
    source_rel = choisi
    gabc_cree = true
    ouvrir = source_rel
  commentaire = commentaire_cantus_web(racine, reglages, gabc, genre_brut)
  nouveau_parent, ligne_inseree = inclusions.inserer_cantus(
    contenu, ligne_apres, source_rel, commentaire)
  if not nouveau_parent
    if gabc_cree
      pcall(unix.unlink, base .. "/" .. source_rel)
      donnees.maj_empreinte(racine, nom, reglages)
    donnees.refus(ligne_inseree, 400)
  ok, err = pcall(donnees.enregistrer_editable, racine, nom,
    nouveau_parent, reglages, partie, { forcer: true, brut: true })
  if not ok
    if gabc_cree
      pcall(unix.unlink, base .. "/" .. source_rel)
      donnees.maj_empreinte(racine, nom, reglages)
    error(err, 0)
  titre_affiche = titre
  liturgie = module_liturgie()
  if liturgie
    local orthography
    if reglages and reglages.profil
      ok_p, profil = pcall(donnees.profil, racine, reglages.profil)
      if ok_p and profil and profil.gabc
        orthography = profil.gabc.orthography
    t = liturgie.titre_gabc(gabc)
    if t
      titre_affiche = liturgie.orthographier(t, orthography)
  if titre_affiche == nil or titre_affiche == ""
    titre_affiche = source_rel
  genre_affiche = (genre_brut and genre_brut != "") and (genre_brut .. " : " .. titre_affiche) or titre_affiche
  corps = {
    message: "« " .. genre_affiche .. " » ajouté.",
    empreinte: donnees.empreinte(nouveau_parent),
    texte: nouveau_parent,
    ligne: ligne_inseree,
  }
  if ouvrir
    corps.ouvrir = ouvrir
  return corps

-- Ajoute un jour : crée son fichier dans le dossier du jour voisin, puis
-- l'inclut dans le parent. Si l'écriture du parent échoue, le fichier qui
-- vient d'être créé est retiré. Rend le corps de réponse de /plan.

ajouter_jour_plan = (racine, nom, reglages, p, partie, contenu, base) ->
  titre = p.titre[1]
  if titre == nil or titre\match("^%s*$")
    donnees.refus("Indiquez le titre du jour.", 400)
  titre = titre\match("^%s*(.-)%s*$")
  if titre\find("\\", 1, true) or titre\find("{", 1, true) or titre\find("}", 1, true) or titre\find("%", 1, true) or titre\find("\n", 1, true) or titre\find("\r", 1, true) or titre\find("\0", 1, true) then
    donnees.refus("Le titre ne peut pas contenir \\, {, } ni % : modifiez-le.", 400)
  local ligne_cible
  ligne_texte = p.ligne[1]
  if ligne_texte and ligne_texte != ""
    if not ligne_texte\match("^%d+$")
      donnees.refus("Numéro de ligne invalide.", 400)
    ligne_cible = tonumber(ligne_texte)
  ligne_apres, voisin = inclusions.point_insertion_include(contenu, ligne_cible)
  if not ligne_apres
    donnees.refus(voisin, 400)
  if not inclusions.chemin_relatif_valide(voisin, ".sil")
    donnees.refus("Chemin du jour voisin invalide.", 400)
  dossier = voisin\match("^(.*)/[^/]*$") or ""
  base_dossier = base .. (dossier != "" and ("/" .. dossier) or "")
  etat_dossier = unix.stat(base_dossier)
  if not etat_dossier or not unix.S_ISDIR(etat_dossier\mode())
    donnees.refus("Le dossier du jour voisin est introuvable : " .. dossier, 400)
  e = donnees.editable(reglages)
  utilises = clavis_du_document(base, e.source)
  local chemin_nouveau, rel_nouveau
  for i = 1, 1000
    candidat = i == 1 and "jour" or ("jour-" .. i)
    rel = (dossier != "" and (dossier .. "/") or "") .. candidat .. ".sil"
    if not utilises[candidat] and inclusions.chemin_valide(base, rel)
      chemin = base .. "/" .. rel
      contenu_jour = "\\dies[clavis=" .. candidat .. "]{" .. titre .. "}\n"
      if donnees.ecrire_exclusif(chemin, contenu_jour)
        chemin_nouveau = chemin
        rel_nouveau = rel
        break
  if not chemin_nouveau
    donnees.refus("Impossible de créer le jour : aucun nom libre dans ce dossier.", 500)
  nouveau_parent, ligne_inseree = inclusions.inserer_include(
    contenu, ligne_apres, rel_nouveau, titre)
  if not nouveau_parent
    pcall(unix.unlink, chemin_nouveau)
    donnees.refus(ligne_inseree, 400)
  ok, erreur = pcall(donnees.enregistrer_editable, racine, nom,
    nouveau_parent, reglages, partie, { forcer: true, brut: true })
  if not ok
    pcall(unix.unlink, chemin_nouveau)
    error(erreur, 0)
  return {
    message: "Jour « " .. titre .. " » ajouté.",
    empreinte: donnees.empreinte(nouveau_parent),
    texte: nouveau_parent,
    partie: rel_nouveau,
    ligne: ligne_inseree,
  }


jour_demande = (p) ->
  ordo = donnees.ordo(contexte.racine)
  _, jours = donnees.index(ordo)
  j = jours[p.jour[1] or ""] or donnees.refus("Ce jour n’existe pas : revenez au document.", 404)
  return j.jour

M.completer_arbre = completer_arbre
M.titre_element_plan = titre_element_plan
M.clavis_du_document = clavis_du_document
M.module_liturgie = module_liturgie
M.commentaire_cantus_web = commentaire_cantus_web
M.dossier_gabc = dossier_gabc
M.sans_caractere_genant = sans_caractere_genant
M.ajouter_chant_plan = ajouter_chant_plan
M.ajouter_jour_plan = ajouter_jour_plan
M.jour_demande = jour_demande

pieces_du_texte = (texte) ->
  pieces = inclusions.cantus_avec_gabcfile(texte)
  blocs = inclusions.blocs_cantus(texte)
  for _, piece in ipairs(pieces)
    piece.type = "gabc"
    if piece.genre != "GABC"
      piece.lignes = blocs[piece.ligne] or 1
    else
      piece.lignes = 1
  for _, c in ipairs(inclusions.citations_ly(texte))
    nom_f = c.source\match("([^/]+)$") or c.source
    pieces[#pieces + 1] = { source: c.source, ligne: c.ligne, lignes: 1,
      id: nom_f\gsub("%.[^.]+$", ""), titre: nom_f, genre: "LilyPond", type: "ly" }
  table.sort(pieces, (a, b) -> return (a.ligne or 0) < (b.ligne or 0))
  if #pieces == 0
    pieces[0] = false
  return pieces

M.routes = () ->
  return {
    GET: {
          ["/arbre"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            partie = acces.valider_partie(nom, reglages, p)
            if partie
              texte = donnees.lire_editable(contexte.racine, nom, reglages, partie)
              requete.reponse_json(EncodeJson(pieces_du_texte(texte)))
              return
            arbre = donnees.arbre_document(contexte.racine, nom, reglages,
              documents.titre(reglages, nom))
            completer_arbre(arbre, nom, reglages)
            autres = donnees.fichiers(contexte.racine, nom, reglages)
            if #autres == 0
              autres[0] = false
            -- Pièces référencées directement par le maître (gabc/ly), pour que
            -- l'arborescence racine les montre même sans \include.
            texte_maitre = donnees.lire_editable(contexte.racine, nom, reglages, nil)
            requete.reponse_json(EncodeJson({ arbre: arbre, autres: autres,
              pieces: pieces_du_texte(texte_maitre) }))
          ,
          ["/chants"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            acces.exiger_libre()
            requete_recherche = p.requete[1] or ""
            if #requete_recherche > 200
              requete_recherche = requete_recherche\sub(1, 200)
            chants = donnees.rechercher_chants(contexte.racine, requete_recherche)
            if chants == nil
              requete.reponse_json(EncodeJson({ disponibles: false, chants: { [0]: false } }))
              return
            if #chants == 0
              chants[0] = false
            requete.reponse_json(EncodeJson({ disponibles: true, chants: chants }))
          ,
          ["/pieces"]: (nom, p) ->
            jour = jour_demande(p)
            reglages = donnees.reglages(contexte.racine, nom)
            requete.html(contenu_modele.pieces({ nom: nom, titre: documents.titre(reglages, nom), jour: jour,
              pieces: donnees.pieces(contexte.racine, jour), exclues: reglages.exclues[jour.key] }))
          ,
    },
    POST: {
          ["/pieces"]: (nom, p) ->
            jour = jour_demande(p)
            reglages = donnees.reglages(contexte.racine, nom)
            gardees, rangs = {}, {}
            for _, v in ipairs(p.piece)
              gardees[v] = true
            pieces = donnees.pieces(contexte.racine, jour)
            for _, piece in ipairs(pieces)
              if not gardees[tostring(piece.rang)]
                rangs[#rangs + 1] = piece.rang
            -- Un titre sans pièce fait échouer le contrôle des titres de scriptorium.
            if #pieces > 0 and #rangs == #pieces
              donnees.refus("Gardez au moins une pièce ; pour retirer tout le jour, décochez-le dans " .. "la liste des jours.")
            reglages.exclues[jour.key] = #rangs > 0 and rangs or nil
            donnees.enregistrer(contexte.racine, nom, reglages)
            requete.rediriger("/doc?nom=" .. nom)
          ,
          ["/plan"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            acces.exiger_libre()
            partie = acces.valider_partie(nom, reglages, p)
            operation = p.operation[1] or ""
            if operation != "monter" and operation != "descendre" and operation != "retirer" and operation != "annuler" and operation != "ajouter-jour" and operation != "ajouter-chant" then
              donnees.refus("Action du plan inconnue : rechargez la page.", 400)
            empreinte = p.empreinte[1]
            if not empreinte or empreinte == ""
              donnees.refus("L’empreinte du texte est absente : rechargez la page.", 400)
            contenu = donnees.lire_editable(contexte.racine, nom, reglages, partie)
            if empreinte != donnees.empreinte(contenu)
              donnees.refus("Le texte a changé entre-temps : rechargez la page.", 409)
            base = donnees.dossier_editable(contexte.racine, nom, reglages)
            if operation == "ajouter-jour"
              corps = ajouter_jour_plan(contexte.racine, nom, reglages, p, partie,
                contenu, base)
              requete.reponse_json(EncodeJson(corps))
              return
            elseif operation == "ajouter-chant"
              corps = ajouter_chant_plan(contexte.racine, nom, reglages, p, partie,
                contenu, base)
              requete.reponse_json(EncodeJson(corps))
              return
            local nouveau, element, message, avant
            if operation == "annuler"
              precedent = p.source[1]
              if precedent == nil
                donnees.refus("Le texte précédent n’a pas été reçu : rechargez la page.", 400)
              nouveau = precedent
              message = "Texte précédent rétabli."
            else
              genre = p.genre[1]
              if genre != "include" and genre != "cantus"
                donnees.refus("Ce genre de ligne n’est pas reconnu.", 400)
              ligne_texte = p.ligne[1] or ""
              local ligne
              if ligne_texte\match("^%d+$")
                ligne = tonumber(ligne_texte)
              if not ligne or ligne < 1
                donnees.refus("Numéro de ligne invalide.", 400)
              local titre
              if operation == "retirer"
                nouveau, element = inclusions.retirer_ligne(contenu, genre, ligne)
                if not nouveau
                  donnees.refus(element, 400)
                avant = contenu
                titre = titre_element_plan(base, genre, element)
                message = "« " .. titre .. " » a été retiré."
              else
                nouveau, element = inclusions.deplacer_ligne(contenu, genre, ligne, operation)
                if not nouveau
                  donnees.refus(element, 400)
                titre = titre_element_plan(base, genre, element)
                message = "« " .. titre .. " » a été " .. (operation == "monter" and "monté." or "descendu.")
            donnees.enregistrer_editable(contexte.racine, nom, nouveau, reglages, partie,
              { forcer: true, brut: true })
            corps = {
              message: message,
              empreinte: donnees.empreinte(nouveau),
              texte: nouveau,
            }
            if avant
              corps.avant = avant
            requete.reponse_json(EncodeJson(corps))
          ,
          ["/repartir"]: (nom, p) ->
            reglages = acces.exiger_editable(nom)
            acces.exiger_libre()
            partie = acces.valider_partie(nom, reglages, p)
            empreinte = p.empreinte[1]
            if not empreinte or empreinte == ""
              donnees.refus("L’empreinte du texte est absente : rechargez la page.", 400)
            local nombre
            gravure.exclusivement(contexte.racine, nom, () ->
              contenu = donnees.lire_editable(contexte.racine, nom, reglages, partie)
              if empreinte != donnees.empreinte(contenu)
                donnees.refus("Le texte a changé entre-temps : rechargez la page.", 409)
              nombre = donnees.repartir(contexte.racine, nom, reglages, partie)
            )
            if GetHeader("X-Scriptorium") == "1"
              requete.reponse_json(EncodeJson({
                message: "Fichier réparti en " .. nombre .. " parties.",
                parties: nombre,
              }))
            else
              requete.rediriger(acces.adresse("/doc", nom, partie) .. "&reparti=" .. nombre)
          ,
    },

  }

return M
