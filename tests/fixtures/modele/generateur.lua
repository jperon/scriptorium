-- Générateur minimal d'un modèle de document d'essai.
-- Retourne une table dont la fonction ecrire(reglages) écrit un dossier de
-- document simple à partir des données fusionnées (modèle, puis --donnees).

local M = {}

local POLICES = {
  "Linux Libertine O",
  "Linux Libertine O:style=Italic",
  "Linux Libertine O:style=Bold",
  "Linux Libertine O:style=Bold Italic",
  "EB Garamond",
}

local marque = "# Versions des fichiers copiés dans ce document\n"

local function lire(chemin)
  local f, erreur = io.open(chemin, "rb")
  if not f then
    return nil, erreur
  end
  local contenu = f:read("a")
  f:close()
  return contenu
end

local function ecrire(chemin, contenu)
  local f, erreur = io.open(chemin, "wb")
  if not f then
    error("écriture impossible : " .. tostring(erreur), 0)
  end
  f:write(contenu)
  f:close()
end

local function charger(chemin, nom)
  local morceau, erreur = loadfile(chemin)
  if not morceau then
    error(nom .. " illisible : " .. chemin .. " (" .. tostring(erreur) .. ")", 0)
  end
  local ok, resultat = pcall(morceau)
  if not ok then
    error(nom .. " en erreur : " .. tostring(resultat), 0)
  end
  return resultat
end

local function liste(valeur)
  local r = {}
  for mot in tostring(valeur or ""):gmatch("[^,]+") do
    local propre = mot:match("^%s*(.-)%s*$")
    if propre ~= "" then
      r[#r + 1] = propre
    end
  end
  return r
end

function M.ecrire(reglages)
  local depot = reglages.depot
  if type(depot) ~= "table" then
    error("dépôt absent", 0)
  end
  depot.verifier(reglages)

  local racine = reglages.racine
  local sortie = reglages.sortie
  local nom_profil = reglages.profil

  local chemin_profil = racine .. "profils/" .. nom_profil .. ".lua"
  if not lire(chemin_profil) then
    error("profil absent : " .. tostring(nom_profil), 0)
  end
  local profil = charger(chemin_profil, "profil " .. tostring(nom_profil))
  local ordo = charger(racine .. "ordo/ordo.lua", "ordo")
  local periodes = charger(racine .. "ordo/periodes.lua", "périodes")

  local texte = lire(racine .. "ressources/texte.txt")
  if not texte then
    error("texte du modèle absent : " .. racine .. "ressources/texte.txt", 0)
  end
  texte = texte:gsub("%s+$", "")

  local jours = {}
  for _, section in ipairs(ordo.sections or {}) do
    for _, jour in ipairs(section.days or {}) do
      jours[jour.key] = jour
    end
  end

  local lignes = {}
  if reglages.periode and reglages.periode ~= "" then
    for _, nom in ipairs(liste(reglages.periode)) do
      if not periodes[nom] then
        error("période inconnue : " .. nom, 0)
      end
      lignes[#lignes + 1] = "Période : " .. (periodes[nom].titre or periodes[nom].title or nom)
    end
  end
  if reglages.jours and reglages.jours ~= "" then
    for _, nom in ipairs(liste(reglages.jours)) do
      local jour = jours[nom]
      if not jour then
        error("jour inconnu : " .. nom, 0)
      end
      lignes[#lignes + 1] = "Jour : " .. (jour.title or jour.titre or nom)
    end
  end
  if reglages.sections and reglages.sections ~= "" then
    local sections = {}
    for _, section in ipairs(ordo.sections or {}) do
      sections[section.id] = section
    end
    for _, nom in ipairs(liste(reglages.sections)) do
      local section = sections[nom]
      if not section then
        error("section inconnue : " .. nom, 0)
      end
      lignes[#lignes + 1] = "Section : " .. (section.title or section.titre or nom)
    end
  end

  depot.preparer(sortie, sortie .. "/tmp-gabc")
  depot.copier_programme(sortie)
  depot.copier_donnees(sortie, racine, nom_profil)
  for _, police in ipairs(POLICES) do
    depot.copier_police(police, sortie)
  end

  local sil = {
    "\\begin[papersize=a6,class=plain]{document}",
    "\\use[module=packages.scriptorium]",
    "\\nofolios",
    "\\font[family=Linux Libertine O,size=11pt,language=fr]",
    "\\center{" .. (profil.titre or nom_profil) .. "}",
    "",
    texte,
  }
  for _, ligne in ipairs(lignes) do
    sil[#sil + 1] = ""
    sil[#sil + 1] = ligne
  end
  -- Fichier de passe minimal, écrit à chaque passage : grave atteint le point
  -- fixe en deux passes.
  sil[#sil + 1] = ""
  sil[#sil + 1] = "\\lua{ local f = assert(io.open(\"livre.aux\", \"w\")) "
    .. "assert(f:write(\"return {}\\n\")) assert(f:close()) }"
  sil[#sil + 1] = "\\end{document}"
  ecrire(sortie .. "/livre.sil", table.concat(sil, "\n") .. "\n")

  local versions = depot.versions(sortie)
  ecrire(sortie .. "/VERSIONS", table.concat({
    marque:gsub("\n$", ""),
    "sile\t" .. tostring(versions.sile),
    "sile-gabc\t" .. tostring(versions.gabc),
    "sile-gabc-rev\t" .. tostring(versions.rev),
    "empreinte\t" .. tostring(versions.empreinte),
  }, "\n") .. "\n")

  print("dossier de document : " .. sortie)
end

return M
