-- Point d'entrée de « scriptorium.com document » : écrit un dossier de document
-- autonome, comme « make document » du dépôt scriptorium.

aide = [[
Écrit le dossier d'un document scriptorium autonome.

  scriptorium.com document --profil NOM --modele CHEMIN -o DOSSIER
      [--sections a,b] [--jours a,b | --periode a,b] [--donnees DOSSIER]

--donnees (défaut : dossier courant) contient cache/, ordo/, profils/ et
ressources/ ; polices/ est facultatif (un fichier du même nom y remplace
celui de l'exécutable). --modele (obligatoire) est le dossier d'un modèle de
document externe : son manifeste.json décrit le générateur, le paquet SILE et
les données requises. Le dossier se grave ensuite avec
« scriptorium.com grave DOSSIER/livre.sil ».
]]

echec = (message) ->
  io.stderr\write "document : ", message, "\n"
  os.exit 2

reglages = {}
options = {
  ["--profil"]: "profil", ["--sections"]: "sections", ["--jours"]: "jours",
  ["--periode"]: "periode", ["--donnees"]: "donnees", ["--modele"]: "modele",
  ["-o"]: "sortie", ["--sortie"]: "sortie",
}
systeme = require "scriptorium.systeme"

i = 1
while arg[i]
  a = arg[i]
  if a == "-h" or a == "--help"
    io.write aide
    os.exit 0
  nom, valeur = a\match "^(%-%-[%a%-]+)=(.*)$"
  nom = nom or a
  cle = options[nom]
  unless cle
    echec "option inconnue : " .. a .. " (voir --help)"
  if not valeur
    i += 1
    valeur = arg[i] or echec "valeur manquante pour " .. a
  if cle == "donnees" or cle == "modele" or cle == "sortie"
    reglages[cle] = systeme.chemin(valeur)
  else
    reglages[cle] = valeur
  i += 1

if not reglages.profil or reglages.profil == ""
  echec "--profil requis (voir --help)"
if not reglages.modele or reglages.modele == ""
  echec "--modele DOSSIER requis : fournissez le dossier du modèle de document (voir --help)"
if not reglages.sortie or reglages.sortie == ""
  echec "-o DOSSIER requis (voir --help)"
if (reglages.jours or "") != "" and (reglages.periode or "") != ""
  echec "--periode et --jours sont exclusifs"

racine = ""
if reglages.donnees
  unless unix.stat reglages.donnees
    echec "données absentes : " .. reglages.donnees
  racine = (reglages.donnees\gsub "/*$", "") .. "/"
  reglages.donnees = nil
reglages.racine = racine
reglages.racine_original = racine
if reglages.modele
  etat = unix.stat reglages.modele
  unless etat
    echec "modèle absent : " .. reglages.modele
  unless unix.S_ISDIR etat\mode()
    echec "le modèle n'est pas un dossier : " .. reglages.modele
  reel = unix.realpath reglages.modele
  unless reel
    echec "modèle illisible : " .. reglages.modele
  reglages.modele = (reel\gsub "(.)/+$", "%1")
reglages.sortie = (reglages.sortie\gsub "(.)/+$", "%1")

-- Le générateur est chargé au runtime depuis le dossier --modele, avec ses
-- dépendances dans ce dossier ; il lit le paquet SILE du modèle (par exemple
-- « sile.packages.<nom>.parties ») sous le chemin du modèle.
package.path = "/zip/.lua/?.lua;/zip/?.lua"
package.cpath = ""
ok, depot = pcall -> require("scriptorium.depot") racine, reglages.modele
unless ok
  echec tostring depot
reglages.depot = depot

ok, message = pcall ->
  reglages.depot.preparer_donnees reglages
  reglages.racine = (reglages.depot.donnees_temp\gsub "/+$", "") .. "/"
  generateur = reglages.depot.charger_generateur reglages.modele, reglages.depot.generateur
  generateur.ecrire reglages
reglages.depot.nettoyer_donnees reglages
unless ok
  -- Les erreurs du générateur sont destinées à l'utilisateur : la position
  -- dans le code est retirée, sauf SCRIPTORIUM_TRACE.
  message = tostring message
  unless os.getenv "SCRIPTORIUM_TRACE"
    message = message\gsub "^[^\n]-%.lua:%d+: ", ""
  io.stderr\write "document : ", message, "\n"
  os.exit 1
os.exit 0
