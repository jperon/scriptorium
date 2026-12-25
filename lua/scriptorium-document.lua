-- Point d'entrée de « scriptorium.com document » : écrit un dossier de document
-- autonome, comme « make document » du dépôt scriptorium.

local aide = [[
Écrit le dossier d'un document scriptorium autonome.

  scriptorium.com document --profil NOM -o DOSSIER [--sections a,b]
      [--jours a,b | --periode a,b] [--donnees DOSSIER]

--donnees (défaut : dossier courant) contient cache/, ordo/, profils/ et
ressources/ ; polices/ est facultatif (un fichier du même nom y remplace
celui de l'exécutable). Le générateur, le paquet scriptorium, sile-gabc et le
moteur viennent de l'exécutable. Le dossier se grave ensuite avec
« scriptorium.com grave DOSSIER/livre.sil ».
]]

local function echec (message)
  io.stderr:write("document : ", message, "\n")
  os.exit(2)
end

local reglages = {}
local options = {
  ["--profil"] = "profil", ["--sections"] = "sections", ["--jours"] = "jours",
  ["--periode"] = "periode", ["--donnees"] = "donnees", ["-o"] = "sortie",
  ["--sortie"] = "sortie",
}
local i = 1
while arg[i] do
  local a = arg[i]
  if a == "-h" or a == "--help" then
    io.write(aide)
    os.exit(0)
  end
  local nom, valeur = a:match("^(%-%-[%a%-]+)=(.*)$")
  nom = nom or a
  local cle = options[nom]
  if not cle then
    echec("option inconnue : " .. a .. " (voir --help)")
  end
  if not valeur then
    i = i + 1
    valeur = arg[i] or echec("valeur manquante pour " .. a)
  end
  reglages[cle] = valeur
  i = i + 1
end
if not reglages.profil or reglages.profil == "" then
  echec("--profil requis (voir --help)")
end
if not reglages.sortie or reglages.sortie == "" then
  echec("-o DOSSIER requis (voir --help)")
end
if (reglages.jours or "") ~= "" and (reglages.periode or "") ~= "" then
  echec("--periode et --jours sont exclusifs")
end

local racine = ""
if reglages.donnees then
  if not unix.stat(reglages.donnees) then
    echec("données absentes : " .. reglages.donnees)
  end
  racine = (reglages.donnees:gsub("/*$", "")) .. "/"
  reglages.donnees = nil
end
reglages.racine = racine
reglages.sortie = (reglages.sortie:gsub("(.)/+$", "%1"))

-- Le générateur vient de l'exécutable ; il lit les noms des parties dans le
-- paquet embarqué (« sile.packages.scriptorium.parties »).
package.path = "/zip/.lua/?.lua;/zip/?.lua"
package.cpath = ""
reglages.depot = require("scriptorium.depot")(racine)

local ok, message = pcall(function () require("livre").ecrire(reglages) end)
if not ok then
  -- Les erreurs du générateur sont destinées à l'utilisateur : la position
  -- dans le code est retirée, sauf SCRIPTORIUM_TRACE.
  message = tostring(message)
  if not os.getenv("SCRIPTORIUM_TRACE") then
    message = message:gsub("^[^\n]-%.lua:%d+: ", "")
  end
  io.stderr:write("document : ", message, "\n")
  os.exit(1)
end
os.exit(0)
