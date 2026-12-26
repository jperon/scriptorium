-- Point d'entrée de « scriptorium.com document » : écrit un dossier de document
-- autonome, comme « make document » du dépôt scriptorium.

aide = [[
Écrit le dossier d'un document scriptorium autonome.

  scriptorium.com document --profil NOM -o DOSSIER [--sections a,b]
      [--jours a,b | --periode a,b] [--donnees DOSSIER]

--donnees (défaut : dossier courant) contient cache/, ordo/, profils/ et
ressources/ ; polices/ est facultatif (un fichier du même nom y remplace
celui de l'exécutable). Le générateur, le paquet scriptorium, sile-gabc et le
moteur viennent de l'exécutable. Le dossier se grave ensuite avec
« scriptorium.com grave DOSSIER/livre.sil ».
]]

echec = (message) ->
  io.stderr\write "document : ", message, "\n"
  os.exit 2

reglages = {}
options = {
  ["--profil"]: "profil", ["--sections"]: "sections", ["--jours"]: "jours",
  ["--periode"]: "periode", ["--donnees"]: "donnees", ["-o"]: "sortie",
  ["--sortie"]: "sortie",
}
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
  reglages[cle] = valeur
  i += 1

if not reglages.profil or reglages.profil == ""
  echec "--profil requis (voir --help)"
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
reglages.sortie = (reglages.sortie\gsub "(.)/+$", "%1")

-- Le générateur vient de l'exécutable ; il lit les noms des parties dans le
-- paquet embarqué (« sile.packages.scriptorium.parties »).
package.path = "/zip/.lua/?.lua;/zip/?.lua"
package.cpath = ""
reglages.depot = require("scriptorium.depot") racine

ok, message = pcall -> require("livre").ecrire reglages
unless ok
  -- Les erreurs du générateur sont destinées à l'utilisateur : la position
  -- dans le code est retirée, sauf SCRIPTORIUM_TRACE.
  message = tostring message
  unless os.getenv "SCRIPTORIUM_TRACE"
    message = message\gsub "^[^\n]-%.lua:%d+: ", ""
  io.stderr\write "document : ", message, "\n"
  os.exit 1
os.exit 0
