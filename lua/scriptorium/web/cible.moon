-- Résolution de la cible, chemins, aperçu, contrôles d'accès.
contexte = require("scriptorium.web.contexte")
donnees = require("scriptorium.web.donnees")
inclusions = require("scriptorium.inclusions")

M = {}

MESSAGE_LIBRE = "Les documents dont le texte se modifie ne s’ouvrent que sur "   .. "l’ordinateur où tourne Scriptorium (boucle locale) : faites-le depuis cet ordinateur."

sur_boucle_locale = () ->
  return contexte.adresse_ecoute\match("^127%.") != nil

partie_demandee = (p) ->
  partie = p.partie[1]
  if partie == nil or partie == ""
    return nil
  return partie


valider_partie = (nom, reglages, p) ->
  return donnees.valider_partie(contexte.racine, nom, reglages, partie_demandee(p))

-- Cible d'une route qui peut viser un fragment ou une partition : le fragment
-- demandé, ou la partition si son chemin est valide dans le document.

cible_de = (nom, reglages, p) ->
  partie = valider_partie(nom, reglages, p)
  fichier = p.fichier[1]
  cible = partie
  if fichier and fichier != "" and inclusions.est_partition_source(fichier)
    ext = fichier\match("(%.[^./]+)$")
    base = donnees.dossier_editable(contexte.racine, nom, reglages)
    if inclusions.chemin_valide(base, fichier, nil, ext)
      cible = fichier
  return partie, fichier, cible

-- Adresse d'une route du document en conservant le niveau demandé et, pour
-- l'édition d'un chant, le fichier GABC.

adresse = (chemin, nom, partie, fichier) ->
  r = chemin .. "?nom=" .. nom
  if partie
    r = r .. "&partie=" .. partie
  if fichier
    r = r .. "&fichier=" .. fichier
  return r


pdf_present = (nom, etat, reglages, partie) ->
  -- Après un échec ou un arrêt, le PDF d'une passe n'est pas le document.
  chemin = donnees.pdf(contexte.racine, nom, reglages, partie)
  return etat.etat == "fini" and chemin != nil and unix.stat(chemin) != nil

-- Mode d'aperçu demandé : "maitre" (PDF du document entier) ou "partie".

mode_apercu = (p, partie, accepte_un) ->
  v = p.apercu[1] or ""
  if v == "" then return "partie"
  if v == "maitre"
    if not partie
      donnees.refus("Le choix d’aperçu « maitre » ne s’utilise qu’avec une partie.", 400)
    return "maitre"
  if accepte_un and v == "1" then return "partie"
  donnees.refus("Choix d’aperçu invalide.", 400)

-- Partie dont le PDF sert d'aperçu : aucune (document entier) en mode "maitre".

partie_apercu = (mode, partie) ->
  if mode == "maitre" then return nil
  return partie

-- Dernier PDF réussi : la copie faite à la fin de la gravure, ou à défaut le
-- PDF courant s'il est le document fini.

chemin_apercu = (nom, etat, reglages, partie) ->
  copie = donnees.apercu_pdf(contexte.racine, nom, partie, reglages)
  if unix.stat(copie)
    return copie
  if pdf_present(nom, etat, reglages, partie)
    return donnees.pdf(contexte.racine, nom, reglages, partie)

-- Repères de synchronisation du PDF affiché : à côté de la copie d'aperçu si
-- elle existe, sinon à côté du PDF courant fini. nil s'il n'y en a pas.

chemin_sync = (nom, etat, reglages, partie) ->
  apercu = donnees.apercu_pdf(contexte.racine, nom, partie, reglages)
  if unix.stat(apercu)
    s = apercu .. ".sync.json"
    if unix.stat(s)
      return s
    return nil
  if pdf_present(nom, etat, reglages, partie)
    pdf = donnees.pdf(contexte.racine, nom, reglages, partie)
    s = pdf and (pdf .. ".sync.json")
    if s and unix.stat(s)
      return s
  return nil


apercu_est_perime = (nom, etat, apercu, reglages, partie) ->
  if not apercu or etat.texte_sha256 == nil
    return false
  empreinte = donnees.empreinte_editable(contexte.racine, nom, reglages, partie)
  return donnees.est_perime(empreinte, etat)

-- Ajoute l'état d'aperçu de chaque nœud de l'arbre et retire l'empreinte
-- interne. Un nœud manquant n'a jamais d'aperçu. Les dossiers d'état et de
-- PDF sont calculés une fois par nœud.

exiger_libre = () ->
  if not sur_boucle_locale()
    donnees.refus(MESSAGE_LIBRE, 403)

-- Un document qui a un texte modifiable (document libre ou modele créé) ;
-- rend ses réglages. Un modele en préparation n'en a pas encore.

exiger_editable = (nom) ->
  reglages = donnees.reglages(contexte.racine, nom)
  if not donnees.editable(reglages)
    donnees.refus("Ce document n’a pas encore de texte à modifier : créez d’abord le modele.")
  return reglages

-- Ne retient d'une liste reçue que les valeurs connues, dans l'ordre connu.

M.sur_boucle_locale = sur_boucle_locale
M.partie_demandee = partie_demandee
M.valider_partie = valider_partie
M.cible_de = cible_de
M.adresse = adresse
M.pdf_present = pdf_present
M.mode_apercu = mode_apercu
M.partie_apercu = partie_apercu
M.chemin_apercu = chemin_apercu
M.chemin_sync = chemin_sync
M.apercu_est_perime = apercu_est_perime
M.exiger_libre = exiger_libre
M.exiger_editable = exiger_editable

return M
