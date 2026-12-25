-- Inclusions d'un document SILE découpé en maître et fragments.
--
-- Module pur : le contenu des fichiers est fourni par une fonction de lecture
-- reçue en argument ; seul chemin_valide touche au système (par unix.realpath,
-- remplaçable par un résolveur fourni). Les chemins d'inclusion sont toujours
-- relatifs au dossier du maître.

local M = {}

-- Sépare une ligne en code et commentaire, en tenant compte des commentaires
-- de bloc « %{ … %} » ouverts sur les lignes précédentes (etat_bloc) et des
-- « % » échappés. Rend le code, le commentaire de fin de ligne éventuel et
-- l'état de bloc pour la ligne suivante.
local function decouper_ligne (ligne, en_bloc)
  local code = {}
  local commentaire
  local i = 1
  while i <= #ligne do
    if en_bloc then
      local fin = ligne:find("%}", i, true)
      if not fin then
        i = #ligne + 1
      else
        en_bloc = false
        i = fin + 2
      end
    else
      local c = ligne:sub(i, i)
      if c == "%" then
        local n = 0
        local j = i - 1
        while j >= 1 and ligne:sub(j, j) == "\\" do
          n = n + 1
          j = j - 1
        end
        if n % 2 == 1 then
          code[#code + 1] = c
          i = i + 1
        elseif ligne:sub(i + 1, i + 1) == "{" then
          en_bloc = true
          i = i + 2
        else
          commentaire = ligne:sub(i + 1)
          i = #ligne + 1
        end
      else
        code[#code + 1] = c
        i = i + 1
      end
    end
  end
  return table.concat(code), commentaire, en_bloc
end

local function sans_commentaire (ligne)
  local code, commentaire = decouper_ligne(ligne, false)
  return code, commentaire
end

-- Position du « ] » qui ferme les options ouvertes à « debut », hors
-- guillemets ; nil s'il manque.
local function fermer_options (texte, debut)
  local quote = nil
  local i = debut
  while i <= #texte do
    local c = texte:sub(i, i)
    if quote then
      if c == "\\" then
        i = i + 1
      elseif c == quote then
        quote = nil
      end
    elseif c == '"' or c == "'" then
      quote = c
    elseif c == "]" then
      return i
    end
    i = i + 1
  end
end

-- Découpe les options d'une commande sur les virgules hors guillemets et
-- accolades.
local function champs_options (texte)
  local champs = {}
  local debut, quote, profondeur = 1, nil, 0
  local i = 1
  while i <= #texte do
    local c = texte:sub(i, i)
    if quote then
      if c == "\\" then
        i = i + 1
      elseif c == quote then
        quote = nil
      end
    elseif c == '"' or c == "'" then
      quote = c
    elseif c == "{" then
      profondeur = profondeur + 1
    elseif c == "}" and profondeur > 0 then
      profondeur = profondeur - 1
    elseif c == "," and profondeur == 0 then
      champs[#champs + 1] = texte:sub(debut, i - 1)
      debut = i + 1
    end
    i = i + 1
  end
  champs[#champs + 1] = texte:sub(debut)
  return champs
end

local function nettoyer_valeur (valeur)
  valeur = valeur:match("^%s*(.-)%s*$")
  local debut, fin = valeur:sub(1, 1), valeur:sub(-1)
  if #valeur >= 2 and (debut == '"' or debut == "'") and fin == debut then
    valeur = valeur:sub(2, -2)
  elseif #valeur >= 2 and debut == "{" and fin == "}" then
    valeur = valeur:sub(2, -2)
  end
  return valeur
end

local function option (options, nom)
  for _, champ in ipairs(champs_options(options)) do
    local cle, valeur = champ:match("^%s*([%w_%-]+)%s*=%s*(.-)%s*$")
    if cle == nom then
      return nettoyer_valeur(valeur)
    end
  end
end

-- Liste ordonnée des \include d'un texte : { chemin, src, titre, ligne,
-- options }. Les \include en commentaire sont ignorés ; src peut être entre
-- guillemets et d'autres options peuvent l'entourer. Le titre est le
-- commentaire de fin de ligne, sans le « % » ni les espaces de bord.
function M.lister (texte)
  local r = {}
  texte = texte or ""
  local n = #texte
  local pos = 1
  local numero = 0
  local en_bloc = false
  while pos <= n do
    local fin = texte:find("\n", pos, true)
    local ligne
    if fin then
      ligne = texte:sub(pos, fin - 1)
      pos = fin + 1
    else
      ligne = texte:sub(pos)
      pos = n + 1
    end
    if ligne:sub(-1) == "\r" then
      ligne = ligne:sub(1, -2)
    end
    numero = numero + 1
    local code, commentaire
    code, commentaire, en_bloc = decouper_ligne(ligne, en_bloc)
    local titre = commentaire and commentaire:match("^%s*(.-)%s*$")
    if titre == "" then
      titre = nil
    end
    local depart = 1
    while true do
      local s, e = code:find("\\include", depart, true)
      if not s then
        break
      end
      local avant = s > 1 and code:sub(s - 1, s - 1) == "\\"
      local apres = code:sub(e + 1, e + 1)
      local traite = false
      if not avant and not apres:match("%a") then
        local i = e + 1
        while code:sub(i, i):match("%s") do
          i = i + 1
        end
        if code:sub(i, i) == "[" then
          local j = fermer_options(code, i + 1)
          if j then
            local options = code:sub(i + 1, j - 1)
            local src = option(options, "src")
            if src and src ~= "" then
              r[#r + 1] = { chemin = src, src = src, titre = titre, ligne = numero,
                options = options }
            end
            depart = j + 1
            traite = true
          end
        end
      end
      if not traite then
        depart = e + 1
      end
    end
  end
  return r
end

local function explorer (analyse, vus, en_cours, inspecter, chemin, parent, ligne)
  if en_cours[chemin] then
    analyse.cycles[#analyse.cycles + 1] = { chemin = chemin, depuis = parent,
      fichier = parent, ligne = ligne }
    return
  end
  if vus[chemin] then
    return
  end
  local liste = inspecter(chemin)
  if liste == nil then
    analyse.manquants[#analyse.manquants + 1] = { chemin = chemin, depuis = parent,
      fichier = parent, ligne = ligne }
    return
  end
  vus[chemin] = true
  en_cours[chemin] = true
  analyse.present[chemin] = true
  analyse.ordre[#analyse.ordre + 1] = chemin
  analyse.inclusions[chemin] = liste
  for _, inc in ipairs(liste) do
    explorer(analyse, vus, en_cours, inspecter, inc.chemin, chemin, inc.ligne)
  end
  en_cours[chemin] = nil
end

-- Parcourt les fichiers atteints en appelant inspecter(chemin). inspecter rend
-- la liste des inclusions du fichier, ou nil s'il est absent. Chaque fichier
-- existant n'est visité qu'une fois ; les cycles et les fichiers manquants
-- sont consignés avec le fichier et la ligne qui les incluent.
function M.parcourir_inspecte (depart, inspecter)
  local analyse = { ordre = {}, inclusions = {}, present = {},
    manquants = {}, cycles = {} }
  explorer(analyse, {}, {}, inspecter, depart, nil, nil)
  return analyse
end

-- Même parcours, en lisant les fichiers par lire(chemin) -> texte ou nil.
function M.parcourir (depart, lire)
  return M.parcourir_inspecte(depart, function (chemin)
    local contenu = lire(chemin)
    if contenu == nil then
      return nil
    end
    return M.lister(contenu)
  end)
end

local function hacher_defaut (texte)
  if not (EncodeHex and Sha256) then
    error("inclusions : fonction de hachage requise")
  end
  return EncodeHex(Sha256(texte))
end

-- Empreinte d'un parcours : sans inclusion atteinte, celle de l'unique fichier
-- (même valeur qu'un sha256 de son contenu) ; sinon celle de la liste des
-- fichiers et de leurs empreintes, des manquants et des cycles.
function M.combiner (analyse, hashs, hacher)
  hacher = hacher or hacher_defaut
  if #analyse.ordre == 1 and #analyse.manquants == 0 and #analyse.cycles == 0
    and hashs[analyse.ordre[1]] then
    return hashs[analyse.ordre[1]]
  end
  local morceaux = {}
  for _, chemin in ipairs(analyse.ordre) do
    morceaux[#morceaux + 1] = "fichier\t" .. chemin .. "\t"
      .. (hashs[chemin] or "") .. "\n"
  end
  for _, m in ipairs(analyse.manquants) do
    morceaux[#morceaux + 1] = "manquant\t" .. m.chemin .. "\t"
      .. (m.depuis or "") .. "\t" .. tostring(m.ligne or 0) .. "\n"
  end
  for _, c in ipairs(analyse.cycles) do
    morceaux[#morceaux + 1] = "cycle\t" .. c.chemin .. "\t"
      .. (c.depuis or "") .. "\t" .. tostring(c.ligne or 0) .. "\n"
  end
  return hacher(table.concat(morceaux))
end

-- Empreinte du fichier de départ et de tous ses fragments atteints.
function M.empreinte (depart, lire, hacher)
  hacher = hacher or hacher_defaut
  local contenus = {}
  local analyse = M.parcourir(depart, function (chemin)
    local contenu = lire(chemin)
    if contenu == nil then
      return nil
    end
    contenus[chemin] = contenu
    return contenu
  end)
  local hashs = {}
  for _, chemin in ipairs(analyse.ordre) do
    hashs[chemin] = hacher(contenus[chemin])
  end
  return M.combiner(analyse, hashs, hacher)
end

-- Découpe un texte en lignes, en gardant le saut de ligne d'origine.
local function lignes_de (texte)
  local r = {}
  local pos = 1
  local n = #texte
  while pos <= n do
    local fin = texte:find("\n", pos, true)
    local ligne, brut
    if fin then
      ligne = texte:sub(pos, fin - 1)
      brut = texte:sub(pos, fin)
      pos = fin + 1
    else
      ligne = texte:sub(pos)
      brut = ligne
      pos = n + 1
    end
    r[#r + 1] = { texte = (ligne:gsub("\r$", "")), brut = brut }
  end
  return r
end

local function est_begin_document (code)
  return code:match("^%s*\\begin%s*%b[]%s*{document}") ~= nil
    or code:match("^%s*\\begin%s*{document}") ~= nil
end

local function commande (code)
  return code:match("^%s*\\([%a]+)")
end

-- Lignes d'un texte avec leur code hors commentaires (blocs compris).
local function lignes_decodees (texte)
  local ls = lignes_de(texte or "")
  local en_bloc = false
  for _, l in ipairs(ls) do
    local code, commentaire
    code, commentaire, en_bloc = decouper_ligne(l.texte, en_bloc)
    l.code, l.commentaire = code, commentaire
  end
  return ls
end

-- Dit si un texte est un document maître (il contient \begin{document} hors
-- commentaire), par opposition à un fragment.
function M.est_document (texte)
  for _, l in ipairs(lignes_decodees(texte)) do
    if est_begin_document(l.code) then
      return true
    end
  end
  return false
end

-- Préambule d'un maître : du début jusqu'au dernier \use qui précède le
-- contenu (les lignes vides, commentaires, \begin{document} et \use ne sont
-- pas du contenu). À défaut de \use, jusqu'au \begin{document}.
function M.preamble (texte)
  local ls = lignes_decodees(texte)
  local debut_contenu
  for i, l in ipairs(ls) do
    if not l.code:match("^%s*$") and not est_begin_document(l.code)
      and commande(l.code) ~= "use" then
      debut_contenu = i
      break
    end
  end
  local limite = debut_contenu and (debut_contenu - 1) or #ls
  local dernier_use
  for i = 1, limite do
    if commande(ls[i].code) == "use" then
      dernier_use = i
    end
  end
  local fin = dernier_use
  if not fin then
    for i = 1, limite do
      if est_begin_document(ls[i].code) then
        fin = i
      end
    end
  end
  if not fin then
    fin = limite
  end
  local morceaux = {}
  for i = 1, fin do
    morceaux[#morceaux + 1] = ls[i].brut
  end
  return table.concat(morceaux)
end

local function module_scriptorium (options)
  return option(options, "module") == "packages.scriptorium"
end

local function ajouter_exitus (ligne, dossier)
  local avant, options, apres = ligne:match("^(.-\\use%s*%[)(.-)(%].*)$")
  if not avant or not module_scriptorium(options) then
    return ligne
  end
  local existant = options:match("(exitus%s*=%s*)(\"[^\"]*\"|'[^']*'|[^,]*)")
  if existant then
    local remplacement = (options:gsub("(exitus%s*=%s*)(\"[^\"]*\"|'[^']*'|[^,]*)",
      function (debut)
        return debut .. dossier
      end, 1))
    return avant .. remplacement .. apres
  end
  local corps = options
  if corps:match("^%s*$") then
    corps = corps .. "exitus=" .. dossier
  elseif corps:match(",%s*$") then
    corps = corps .. " exitus=" .. dossier
  else
    corps = corps .. ", exitus=" .. dossier
  end
  return avant .. corps .. apres
end

-- Enveloppe d'un fragment : le préambule du maître avec exitus=dossier ajouté
-- au \use de packages.scriptorium s'il y est, l'inclusion du fragment et la fin
-- du document.
function M.enveloppe (preambule, fragment, dossier)
  local lignes = lignes_de(preambule or "")
  local en_bloc = false
  for i, l in ipairs(lignes) do
    local code, _, suivant = decouper_ligne(l.texte, en_bloc)
    local ligne = l.texte
    if code:find("\\use", 1, true) then
      ligne = ajouter_exitus(ligne, dossier)
    end
    en_bloc = suivant
    lignes[i] = ligne .. (l.brut:sub(-1) == "\n" and "\n" or "")
  end
  local sortie = table.concat(lignes)
  if sortie ~= "" and sortie:sub(-1) ~= "\n" then
    sortie = sortie .. "\n"
  end
  return sortie .. "\\include[src=" .. fragment .. "]\n\\end{document}\n"
end

-- Chemin de sortie d'un fragment : sous « gravures/ », chemin sans le préfixe
-- partes/ et sans l'extension .sil.
function M.chemin_gravure (partie)
  local chemin = partie:match("^partes/(.*)$") or partie
  return (chemin:gsub("%.sil$", ""))
end

-- Nom court d'un fragment (son fichier sans .sil).
function M.nom_partie (partie)
  local base = partie:match("([^/]+)$") or partie
  return (base:gsub("%.sil$", ""))
end

-- Chemin de fragment valide : relatif, segments [A-Za-z0-9._-] sans segment
-- commençant par un point, finit par .sil, et reste dans le dossier racine
-- une fois les liens résolus. Un fichier absent mais dont le dossier existe
-- dans la racine est valide (c'est l'appelant qui répond « absent »).
function M.chemin_valide (racine, chemin, resoudre)
  if type(chemin) ~= "string" or chemin == "" or #chemin > 4096 then
    return false
  end
  if chemin:sub(1, 1) == "/" or chemin:find("\\", 1, true)
    or chemin:find("\0", 1, true) or not chemin:match("%.sil$") then
    return false
  end
  if chemin:find("//", 1, true) or chemin:sub(-1) == "/" then
    return false
  end
  local segments = {}
  for segment in (chemin .. "/"):gmatch("(.-)/") do
    if segment == "" or segment:sub(1, 1) == "."
      or not segment:match("^[A-Za-z0-9._-]+$") then
      return false
    end
    segments[#segments + 1] = segment
  end
  if resoudre == nil then
    if not unix or not unix.realpath then
      return true
    end
    resoudre = unix.realpath
  end
  local racine_reelle = resoudre(racine)
  if not racine_reelle then
    return false
  end
  local prefixe = racine_reelle
  if prefixe:sub(-1) ~= "/" then
    prefixe = prefixe .. "/"
  end
  local function dedans (chemin_reel)
    return chemin_reel == racine_reelle
      or chemin_reel:sub(1, #prefixe) == prefixe
  end
  local cible = racine .. "/" .. chemin
  local reel = resoudre(cible)
  if reel then
    return dedans(reel)
  end
  local parent = cible
  while true do
    local suivant = parent:match("^(.*)/[^/]+$")
    if not suivant or suivant == parent then
      return false
    end
    parent = suivant
    local reel_parent = resoudre(parent)
    if reel_parent then
      return dedans(reel_parent)
    end
  end
end

return M
