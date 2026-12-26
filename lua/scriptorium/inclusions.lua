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
  local n = #ligne
  local i = 1
  local commentaire
  while i <= n do
    if en_bloc then
      local fin = ligne:find("%}", i, true)
      if not fin then
        i = n + 1
      else
        en_bloc = false
        i = fin + 2
      end
    else
      local p = ligne:find("%", i, true)
      if not p then
        code[#code + 1] = ligne:sub(i)
        break
      end
      local nbs = 0
      local j = p - 1
      while j >= 1 and ligne:sub(j, j) == "\\" do
        nbs = nbs + 1
        j = j - 1
      end
      if nbs % 2 == 1 then
        code[#code + 1] = ligne:sub(i, p)
        i = p + 1
      elseif ligne:sub(p + 1, p + 1) == "{" then
        code[#code + 1] = ligne:sub(i, p - 1)
        en_bloc = true
        i = p + 2
      else
        code[#code + 1] = ligne:sub(i, p - 1)
        commentaire = ligne:sub(p + 1)
        i = n + 1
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

-- Options simples d'un \include : « src=… » seul ou parmi d'autres champs,
-- sans guillemets ni accolades. Évite le découpage caractère par caractère du
-- cas courant sans changer le résultat du cas général.
local function src_options (code, i)
  local fermant = code:find("]", i + 1, true)
  if fermant then
    local options = code:sub(i + 1, fermant - 1)
    if not options:find('"', 1, true) and not options:find("'", 1, true)
      and not options:find("{", 1, true) and not options:find("}", 1, true) then
      local src = options:match("^%s*src%s*=%s*([^,;%s]+)")
        or options:match("[,;]%s*src%s*=%s*([^,;%s]+)")
      if src == "" then
        src = nil
      end
      return src, options, fermant
    end
  end
  local j = fermer_options(code, i + 1)
  if not j then
    return nil
  end
  local options = code:sub(i + 1, j - 1)
  local src = option(options, "src")
  if src == "" then
    src = nil
  end
  return src, options, j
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
    -- Ligne ordinaire (ni \include ni bloc %{ à ouvrir) : inutile de la
    -- découper caractère par caractère, le gros des fragments est ainsi.
    if not en_bloc and not ligne:find("\\include", 1, true)
      and not ligne:find("%{", 1, true) then
      code = nil
    else
      code, commentaire, en_bloc = decouper_ligne(ligne, en_bloc)
    end
    if code then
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
            local src, options, j = src_options(code, i)
            if j then
              if src then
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

-- Empreinte d'un seul fichier : son SHA-256, ou celle du préambule du maître,
-- du fichier et des GABC cités par ses \cantus réunis.
function M.combiner_fichier (rel, sha, hacher, preambule, gabc, hashs)
  hacher = hacher or hacher_defaut
  if preambule == nil and (not gabc or #gabc == 0) then
    return sha
  end
  local morceaux = {}
  if preambule ~= nil then
    morceaux[#morceaux + 1] = "preambule\t" .. hacher(preambule) .. "\n"
  end
  morceaux[#morceaux + 1] = "fichier\t" .. rel .. "\t" .. sha .. "\n"
  for _, source in ipairs(gabc or {}) do
    morceaux[#morceaux + 1] = "gabc\t" .. source .. "\t"
      .. ((hashs and hashs[source]) or "") .. "\n"
  end
  return hacher(table.concat(morceaux))
end

-- Empreinte d'un parcours : sans inclusion atteinte, celle de l'unique fichier
-- (même valeur qu'un sha256 de son contenu) ; sinon celle de la liste des
-- fichiers, des GABC cités, des manquants et des cycles.
function M.combiner (analyse, hashs, hacher, preambule)
  hacher = hacher or hacher_defaut
  local gabc = analyse.gabc or {}
  if #analyse.ordre == 1 and #analyse.manquants == 0 and #analyse.cycles == 0
    and hashs[analyse.ordre[1]] then
    return M.combiner_fichier(analyse.ordre[1], hashs[analyse.ordre[1]], hacher,
      preambule, gabc, hashs)
  end
  local morceaux = {}
  if preambule ~= nil then
    morceaux[#morceaux + 1] = "preambule\t" .. hacher(preambule) .. "\n"
  end
  for _, chemin in ipairs(analyse.ordre) do
    morceaux[#morceaux + 1] = "fichier\t" .. chemin .. "\t"
      .. (hashs[chemin] or "") .. "\n"
  end
  for _, source in ipairs(gabc) do
    morceaux[#morceaux + 1] = "gabc\t" .. source .. "\t"
      .. (hashs[source] or "") .. "\n"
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

-- Ajoute à une analyse la liste ordonnée (sans doublon) des GABC cités par
-- les \cantus des fichiers visités ; sources_de(chemin) rend les sources de
-- ce fichier (nil s'il est absent).
function M.ajouter_gabc (analyse, sources_de)
  local vus, gabc = {}, {}
  for _, chemin in ipairs(analyse.ordre) do
    local sources = sources_de(chemin)
    if sources then
      for _, source in ipairs(sources) do
        if not vus[source] then
          vus[source] = true
          gabc[#gabc + 1] = source
        end
      end
    end
  end
  analyse.gabc = gabc
  return gabc
end

-- Empreinte du fichier de départ et de tous ses fragments atteints. Avec
-- « preambule », l'empreinte d'une partie couvre aussi le préambule du maître :
-- un changement de profil ou de paquet du maître la rend périmée, sans qu'une
-- modification de son corps ne change rien pour la partie. Les GABC cités par
-- les \cantus comptent aussi.
function M.empreinte (depart, lire, hacher, preambule)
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
  local gabc = M.ajouter_gabc(analyse, function (chemin)
    return M.sources_cantus(contenus[chemin])
  end)
  for _, source in ipairs(gabc) do
    local contenu = lire(source)
    if contenu ~= nil then
      hashs[source] = hacher(contenu)
    end
  end
  return M.combiner(analyse, hashs, hacher, preambule)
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

-- Préambule d'un maître : du début jusqu'au dernier \use (ou réglage de
-- préambule) qui précède le contenu réel. Les \use, \script, \set,
-- \nofolios, \neverindent, \define, \lua, \raw et un \font sans texte
-- entre accolades sont des réglages ; \font{...} ou \font[...]{...}
-- porte du contenu. À défaut de \use, jusqu'au \begin{document}.
function M.preamble (texte)
  local ls = lignes_decodees(texte)
  local dernier_use
  local debut_contenu
  local function reglage (cmd, code)
    if cmd == "use" or cmd == "script" or cmd == "nofolios"
      or cmd == "neverindent" or cmd == "set"
      or cmd == "define" or cmd == "lua" or cmd == "raw" then
      return true
    end
    if cmd == "font" then
      return not (code:match("^%s*\\font%s*%b[]%s*{") or code:match("^%s*\\font%s*{"))
    end
    return false
  end
  for i, l in ipairs(ls) do
    local code = l.code
    if not code:match("^%s*$") and not est_begin_document(l.code) then
      local cmd = commande(code)
      if cmd == "use" then
        dernier_use = i
      elseif not reglage(cmd, code) then
        debut_contenu = i
        break
      end
    end
  end
  local limite = debut_contenu and (debut_contenu - 1) or #ls
  local fin = limite
  if dernier_use then
    fin = dernier_use
    if limite > fin then
      fin = limite
    end
  elseif not debut_contenu then
    for i = 1, #ls do
      if est_begin_document(ls[i].code) then
        fin = i
      end
    end
  end
  local morceaux = {}
  for i = 1, fin do
    morceaux[#morceaux + 1] = ls[i].brut
  end
  return table.concat(morceaux)
end

-- Liste des \cantus d'un texte : { id, genre, titre, ligne, source }.
-- Le commentaire de fin de ligne est « Genre : Titre » ou seulement « Genre ».
-- L'identifiant suit la règle du paquet scriptorium : radical du fichier .gabc,
-- sans le suffixe « -<n> » d'une occurrence.
function M.cantus (texte)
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
    if not en_bloc and not ligne:find("\\cantus", 1, true)
      and not ligne:find("%{", 1, true) then
      code = nil
    else
      code, commentaire, en_bloc = decouper_ligne(ligne, en_bloc)
    end
    if code and code:find("\\cantus", 1, true) then
      local genre, titre
      if commentaire then
        local brut = commentaire:match("^%s*(.-)%s*$")
        if brut ~= "" then
          local g, t = brut:match("^(.-)%s*:%s*(.+)$")
          if g and g ~= "" then
            genre, titre = g, t
          else
            genre = brut
          end
        end
      end
      local depart = 1
      while true do
        local s, e = code:find("\\cantus", depart, true)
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
              i = j + 1
              while code:sub(i, i):match("%s") do
                i = i + 1
              end
              traite = true
            end
          else
            traite = true
          end
          if traite and code:sub(i, i) == "{" then
            local j = code:find("}", i + 1, true)
            if j then
              local source = code:sub(i + 1, j - 1):match("^%s*(.-)%s*$")
              if source ~= "" then
                local radical = source:match("([^/]+)%.gabc$")
                  or source:match("([^/]+)$") or source
                local id = radical:match("^([^-]+)%-%d+$") or radical
                r[#r + 1] = { id = id, genre = genre, titre = titre, ligne = numero,
                  source = source }
              end
              depart = j + 1
            else
              depart = e + 1
            end
          else
            depart = e + 1
          end
        else
          depart = e + 1
        end
      end
    end
  end
  return r
end

-- Argument entre accolades équilibrées ouvertes en « debut » (position du
-- « { ») dans un code déjà privé de ses commentaires : rend le texte brut
-- entre les accolades et la position du « } » fermant, ou nil si le « { »
-- est absent ou jamais fermé. Les accolades échappées ne comptent pas.
local function argument_accolades (code, debut)
  if code:sub(debut, debut) ~= "{" then
    return nil
  end
  local profondeur = 1
  local j = debut + 1
  while j <= #code do
    local c = code:sub(j, j)
    if c == "\\" then
      j = j + 2
    elseif c == "{" then
      profondeur = profondeur + 1
      j = j + 1
    elseif c == "}" then
      profondeur = profondeur - 1
      if profondeur == 0 then
        return code:sub(debut + 1, j - 1), j
      end
      j = j + 1
    else
      j = j + 1
    end
  end
  return nil
end

-- Titre déclaré par un fichier de niveau : premier \sectio[…] ou \dies[…]
-- du code hors commentaires, accolades équilibrées. Un titre vide ou qui
-- contient une commande SILE (barre oblique inverse) est ignoré.
local function titre_et_commande (texte)
  if not texte or texte == "" then
    return nil
  end
  local morceaux = {}
  for _, l in ipairs(lignes_decodees(texte)) do
    morceaux[#morceaux + 1] = l.code
  end
  local code = table.concat(morceaux, "\n")
  local pos = 1
  while true do
    local s = code:find("\\", pos, true)
    if not s then
      return nil
    end
    local n = 0
    local k = s - 1
    while k >= 1 and code:sub(k, k) == "\\" do
      n = n + 1
      k = k - 1
    end
    if n % 2 == 0 then
      local nom = code:sub(s + 1):match("^(%a+)")
      if nom == "sectio" or nom == "dies" then
        local i = s + #nom + 1
        while code:sub(i, i):match("%s") do
          i = i + 1
        end
        if code:sub(i, i) == "[" then
          local j = fermer_options(code, i + 1)
          if not j then
            return nil, nom, nil, code
          end
          i = j + 1
          while code:sub(i, i):match("%s") do
            i = i + 1
          end
        end
        if code:sub(i, i) ~= "{" then
          return nil, nom, nil, code
        end
        local contenu, j = argument_accolades(code, i)
        if not j then
          return nil, nom, nil, code
        end
        local titre = contenu:match("^%s*(.-)%s*$")
        if titre == "" or titre:find("\\", 1, true) then
          return nil, nom, j, code
        end
        return titre, nom, j, code
      end
    end
    pos = s + 1
  end
end

local function titre_declare (texte)
  local titre = titre_et_commande(texte)
  return titre
end

-- Vrai si le fichier est un jour (son premier titre déclaré est un \dies).
function M.est_jour (texte)
  local _, nom = titre_et_commande(texte)
  return nom == "dies"
end

-- Vrai si le texte est un jour (\dies) dont le titre n'est suivi d'aucun
-- contenu hors commentaires et lignes vides.
function M.jour_sans_contenu (texte)
  local _, nom, fin, code = titre_et_commande(texte)
  if nom ~= "dies" or not fin or not code then
    return false
  end
  return code:sub(fin + 1):match("^%s*$") ~= nil
end

-- Titre d'un niveau : titre déclaré par son fichier, sinon commentaire de
-- l'\include qui l'appelle, sinon nom court du fichier.
function M.titre_niveau (texte, commentaire, chemin)
  local titre = titre_declare(texte)
  if titre then
    return titre
  end
  if commentaire then
    local c = commentaire:match("^%s*(.-)%s*$")
    if c ~= "" then
      return c
    end
  end
  return chemin and M.nom_partie(chemin) or ""
end

-- Jours sans contenu d'un document depuis « depart » : liste de
-- { chemin, titre }. lire(chemin) rend le texte du fichier ou nil.
function M.jours_sans_contenu (depart, lire)
  local contenus = {}
  local analyse = M.parcourir_inspecte(depart, function (rel)
    local contenu = lire(rel)
    if contenu == nil then
      return nil
    end
    contenus[rel] = contenu
    return M.lister(contenu)
  end)
  local vides = {}
  for _, rel in ipairs(analyse.ordre) do
    local contenu = contenus[rel]
    if contenu and M.jour_sans_contenu(contenu) then
      vides[#vides + 1] = {
        chemin = rel,
        titre = M.titre_niveau(contenu, nil, rel),
      }
    end
  end
  return vides
end

-- Titre lisible d'un \cantus : « Genre : Titre », à défaut genre, titre ou id.
function M.titre_cantus (piece, defaut)
  if piece.genre and piece.genre ~= "" and piece.titre and piece.titre ~= "" then
    return piece.genre .. " : " .. piece.titre
  elseif piece.titre and piece.titre ~= "" then
    return piece.titre
  elseif piece.genre and piece.genre ~= "" then
    return piece.genre
  end
  return defaut or piece.id or "Chant"
end

-- Chemins source des \cantus d'un texte, dans l'ordre, sans doublon.
local function citations_commandes (texte, noms, accepter)
  local r = {}
  local chercher = {}
  for _, nom in ipairs(noms) do
    chercher[nom] = true
  end
  for _, l in ipairs(lignes_decodees(texte)) do
    local code = l.code
    local pos = 1
    while pos <= #code do
      local s = code:find("\\", pos, true)
      if not s then
        break
      end
      local debut = s + 1
      local fin = code:find("[^%a]", debut) or (#code + 1)
      local nom = code:sub(debut, fin - 1)
      if chercher[nom] then
        local avant = s > 1 and code:sub(s - 1, s - 1) == "\\"
        local apres = code:sub(fin, fin)
        local i = fin
        while code:sub(i, i):match("%s") do
          i = i + 1
        end
        local options = ""
        if code:sub(i, i) == "[" then
          local j = fermer_options(code, i + 1)
          if j then
            options = code:sub(i + 1, j - 1)
            i = j + 1
            while code:sub(i, i):match("%s") do
              i = i + 1
            end
          end
        end
        if not avant and not (apres or ""):match("%a") and code:sub(i, i) == "{" then
          local j = code:find("}", i + 1, true)
          if j then
            local source = code:sub(i + 1, j - 1):match("^%s*(.-)%s*$")
            if source ~= "" and accepter(source, nom) then
              r[#r + 1] = { source = source, commande = nom, options = options, ligne = l.numero }
            end
            pos = j + 1
          else
            pos = fin
          end
        else
          pos = fin
        end
      else
        pos = (fin > debut) and fin or (s + 1)
      end
    end
  end
  return r
end


function M.sources_cantus (texte)
  local r, vus = {}, {}
  for _, piece in ipairs(M.cantus(texte or "")) do
    local source = piece.source
    if source and not vus[source] then
      vus[source] = true
      r[#r + 1] = source
    end
  end
  for _, c in ipairs(citations_commandes(texte or "", { "gabcfile" }, function (src)
    return true
  end)) do
    local source = c.source
    if source and not vus[source] then
      vus[source] = true
      r[#r + 1] = source
    end
  end
  return r
end

function M.est_partition_source (chemin)
  return type(chemin) == "string" and (chemin:match("%.gabc$") ~= nil or chemin:match("%.ly$") ~= nil)
end

local function accepter_ly (source, nom)
  local ext = source:match("(%.[^./]+)$")
  if nom == "musicfile" then
    return ext == ".ly" or ext == ".ily"
  end
  return ext == ".ly" or ext == ".ily"
end

function M.citations_ly (texte)
  return citations_commandes(texte, { "lilypondfile", "includely", "musicfile" }, accepter_ly)
end

function M.sources_ly (texte)
  local r, vus = {}, {}
  for _, c in ipairs(M.citations_ly(texte or "")) do
    if c.source and not vus[c.source] then
      vus[c.source] = true
      r[#r + 1] = c.source
    end
  end
  return r
end

-- Chants et partitions GABC cités par \cantus ou \gabcfile, sous forme de
-- pièces (id, genre, titre, ligne, source), pour l'ouverture et le plan.
function M.cantus_avec_gabcfile (texte)
  local pieces = {}
  local vus = {}
  for _, p in ipairs(M.cantus(texte or "")) do
    pieces[#pieces + 1] = p
    if p.source then vus[p.source] = true end
  end
  for _, c in ipairs(citations_commandes(texte or "", { "gabcfile" }, function (src)
    return true
  end)) do
    if c.source and not vus[c.source] then
      vus[c.source] = true
      local nom_f = c.source:match("([^/]+)$") or c.source
      pieces[#pieces + 1] = {
        id = nom_f:gsub("%.[^.]+$", ""),
        genre = "GABC",
        titre = nom_f,
        ligne = c.ligne,
        source = c.source,
        lignes = 1,
      }
    end
  end
  table.sort(pieces, function (a, b) return (a.ligne or 0) < (b.ligne or 0) end)
  return pieces
end
function M.citation_gabc (texte, source)
  local r = citations_commandes(texte, { "cantus", "gabcfile" }, function (src)
    return src == source
  end)
  return r[1]
end

function M.citation_partition (texte, fichier)
  if fichier:match("%.gabc$") then
    local c = M.citation_gabc(texte, fichier)
    if c then
      local opt = c.options ~= "" and ("[" .. c.options .. "]") or ""
      return "\\" .. c.commande .. opt .. "{" .. c.source .. "}"
    end
    return nil
  end
  if fichier:match("%.ly$") or fichier:match("%.ily$") then
    local r = citations_commandes(texte, { "lilypondfile", "includely", "musicfile" }, function (src)
      return src == fichier
    end)
    local c = r[1]
    if c then
      local opt = c.options ~= "" and ("[" .. c.options .. "]") or ""
      return "\\" .. c.commande .. opt .. "{" .. c.source .. "}"
    end
  end
  return nil
end

function M.commande_partition_defaut (fichier, type_doc)
  if fichier:match("%.gabc$") then
    if type_doc == "libre" then
      return "\\gabcfile{" .. fichier .. "}"
    end
    return "\\cantus{" .. fichier .. "}"
  end
  if M.est_partition_source(fichier) then
    return "\\lilypondfile{" .. fichier .. "}"
  end
  return nil
end

function M.trouver_commande_partition (depart, fichier, lire, type_doc)
  local cite
  M.parcourir_inspecte(depart, function (rel)
    local contenu = lire(rel)
    if contenu == nil then
      return nil
    end
    if not cite then
      cite = M.citation_partition(contenu, fichier)
    end
    return M.lister(contenu)
  end)
  return cite or M.commande_partition_defaut(fichier, type_doc)
end

function M.includes_ly (texte)
  local r, vus = {}, {}
  for chemin in (texte or ""):gmatch('\\include%s+"([^"]+)"') do
    if chemin ~= "" and not chemin:match("^/") and not chemin:match("^%a:") and not vus[chemin] then
      vus[chemin] = true
      r[#r + 1] = chemin
    end
  end
  return r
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
-- du document. Si « corps » est fourni, il remplace le \include.
function M.enveloppe (preambule, fragment, dossier, corps)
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
  local fin = corps or ("\\include[src=" .. fragment .. "]")
  if fin:sub(-1) ~= "\n" then fin = fin .. "\n" end
  return sortie .. fin .. "\\end{document}\n"
end

-- Chemin de sortie d'un fragment : sous « gravures/ ». Les .sil gardent le
-- chemin historique sans extension ; les partitions gardent l'extension pour
-- éviter les collisions (x.gabc et x.ly).
function M.chemin_gravure (partie)
  local chemin = partie:match("^partes/(.*)$") or partie
  if M.est_partition_source(chemin) then
    return chemin
  end
  return (chemin:gsub("%.[^./]+$", ""))
end

-- Nom court d'un fragment (son fichier sans extension).
function M.nom_partie (partie)
  local base = partie:match("([^/]+)$") or partie
  return (base:gsub("%.[^./]+$", ""))
end

-- Syntaxe d'un chemin relatif : segments [A-Za-z0-9._-] sans segment
-- commençant par un point, finit par l'extension donnée (.sil par défaut).
function M.chemin_relatif_valide (chemin, extension)
  extension = extension or ".sil"
  if type(chemin) ~= "string" or chemin == "" or #chemin > 4096 then
    return false
  end
  if chemin:sub(1, 1) == "/" or chemin:find("\\", 1, true)
    or chemin:find("\0", 1, true)
    or #chemin <= #extension or chemin:sub(-#extension) ~= extension then
    return false
  end
  if chemin:find("//", 1, true) or chemin:sub(-1) == "/" then
    return false
  end
  for segment in (chemin .. "/"):gmatch("(.-)/") do
    if segment == "" or segment:sub(1, 1) == "."
      or not segment:match("^[A-Za-z0-9._-]+$") then
      return false
    end
  end
  return true
end

-- Découpe un texte en lignes en gardant la fin de ligne d'origine de chaque
-- ligne : { texte, fin }. Le contenu d'une ligne ne comprend ni « \n » ni le
-- « \r » d'un « \r\n » ; la fin est « \n », « \r\n » ou vide (dernière ligne
-- sans saut de ligne).
local function lignes_avec_fin (texte)
  local r = {}
  local pos = 1
  local n = #texte
  while pos <= n do
    local fin = texte:find("\n", pos, true)
    if fin then
      local contenu = texte:sub(pos, fin - 1)
      local terminaison = "\n"
      if contenu:sub(-1) == "\r" then
        contenu = contenu:sub(1, -2)
        terminaison = "\r\n"
      end
      r[#r + 1] = { texte = contenu, fin = terminaison }
      pos = fin + 1
    else
      r[#r + 1] = { texte = texte:sub(pos), fin = "" }
      pos = n + 1
    end
  end
  return r
end

local function reconstruire_lignes (lignes)
  local morceaux = {}
  for i, l in ipairs(lignes) do
    morceaux[i] = l.texte .. l.fin
  end
  return table.concat(morceaux)
end

local function terminaison_fichier (lignes)
  for _, l in ipairs(lignes) do
    if l.fin ~= "" then
      return l.fin
    end
  end
  return "\n"
end

local function lignes_decodees_avec_fin (texte)
  local lignes = lignes_avec_fin(texte or "")
  local en_bloc = false
  for _, l in ipairs(lignes) do
    local code, commentaire
    code, commentaire, en_bloc = decouper_ligne(l.texte, en_bloc)
    l.code = code
    l.commentaire = commentaire
  end
  return lignes
end

local commandes_structurantes = {
  cantus = true, include = true, dies = true, sectio = true, mensis = true,
}

local function commande_structurante (code)
  local nom = code:match("^%s*\\([%a]+)")
  return nom ~= nil and commandes_structurantes[nom] == true
end

local function ligne_include_seule (code)
  local debut = code:match("^%s*()")
  if code:sub(debut, debut + 7) ~= "\\include" then
    return false
  end
  local j = debut + 8
  if code:sub(j, j):match("%a") then
    return false
  end
  while code:sub(j, j):match("%s") do
    j = j + 1
  end
  if code:sub(j, j) ~= "[" then
    return false
  end
  local fermant = fermer_options(code, j + 1)
  if not fermant then
    return false
  end
  return code:sub(fermant + 1):match("^%s*$") ~= nil
end

local function ligne_cantus_seule (code)
  local debut = code:match("^%s*()")
  if code:sub(debut, debut + 6) ~= "\\cantus" then
    return false
  end
  local j = debut + 7
  if code:sub(j, j):match("%a") then
    return false
  end
  while code:sub(j, j):match("%s") do
    j = j + 1
  end
  if code:sub(j, j) == "[" then
    local fermant = fermer_options(code, j + 1)
    if not fermant then
      return false
    end
    j = fermant + 1
    while code:sub(j, j):match("%s") do
      j = j + 1
    end
  end
  if code:sub(j, j) ~= "{" then
    return false
  end
  local fermant = code:find("}", j + 1, true)
  if not fermant then
    return false
  end
  return code:sub(fermant + 1):match("^%s*$") ~= nil
end

local function verifier_ligne_element (lignes, ligne, genre)
  local l = lignes[ligne]
  if not l then
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  end
  local valide
  if genre == "include" then
    valide = ligne_include_seule(l.code)
  else
    valide = ligne_cantus_seule(l.code)
  end
  if not valide then
    return nil, "Cette ligne contient autre chose : modifiez-la dans le texte."
  end
  return true
end

local function elements_de_ligne (texte, genre)
  if genre == "include" then
    return M.lister(texte)
  elseif genre == "cantus" then
    return M.cantus(texte)
  end
end

local function element_a_ligne (elements, ligne)
  for i, element in ipairs(elements) do
    if element.ligne == ligne then
      return i, element
    end
  end
end

-- Bloc d'un chant : sa ligne et les suivantes jusqu'à la prochaine ligne
-- structurante, sans les lignes vides finales. Rend le numéro de la première
-- et de la dernière ligne du bloc.
local function bloc_cantus (lignes, ligne)
  if not lignes[ligne] then
    return nil
  end
  local debut = ligne
  local fin = ligne
  local i = ligne + 1
  while i <= #lignes do
    if commande_structurante(lignes[i].code) then
      break
    end
    fin = i
    i = i + 1
  end
  while fin > debut and lignes[fin].texte:match("^%s*$") do
    fin = fin - 1
  end
  return debut, fin
end

-- Nombre de lignes du bloc de chaque \cantus, par numéro de ligne de départ.
function M.blocs_cantus (texte)
  local lignes = lignes_decodees_avec_fin(texte or "")
  local r = {}
  for _, piece in ipairs(M.cantus(texte or "")) do
    local debut, fin = bloc_cantus(lignes, piece.ligne)
    if debut then
      r[piece.ligne] = fin - debut + 1
    end
  end
  return r
end

local function elements_et_blocs (texte, genre)
  local elements = elements_de_ligne(texte, genre)
  if not elements then
    return nil
  end
  local lignes = lignes_decodees_avec_fin(texte or "")
  local blocs = {}
  for i, element in ipairs(elements) do
    if genre == "cantus" then
      local debut, fin = bloc_cantus(lignes, element.ligne)
      blocs[i] = { debut = debut, fin = fin }
    else
      blocs[i] = { debut = element.ligne, fin = element.ligne }
    end
  end
  return elements, blocs, lignes
end

local function echanger_blocs (lignes, bloc_1, bloc_2)
  local premier, second = bloc_1, bloc_2
  if premier.debut > second.debut then
    premier, second = second, premier
  end
  local resultat = {}
  local function ajouter (debut, fin)
    for i = debut, fin do
      resultat[#resultat + 1] = lignes[i]
    end
  end
  ajouter(1, premier.debut - 1)
  ajouter(second.debut, second.fin)
  ajouter(premier.fin + 1, second.debut - 1)
  ajouter(premier.debut, premier.fin)
  ajouter(second.fin + 1, #lignes)
  local terminaison = terminaison_fichier(lignes)
  local fichier_finit_par_nl = #lignes == 0 or lignes[#lignes].fin ~= ""
  for i, l in ipairs(resultat) do
    if i < #resultat then
      if l.fin == "" then
        l.fin = terminaison
      end
    elseif not fichier_finit_par_nl then
      l.fin = ""
    end
  end
  return resultat
end

local function retirer_intervalle (lignes, debut, fin)
  local resultat = {}
  for i = 1, debut - 1 do
    resultat[#resultat + 1] = lignes[i]
  end
  for i = fin + 1, #lignes do
    resultat[#resultat + 1] = lignes[i]
  end
  return resultat
end

-- Échange la ligne d'un \include, ou le bloc d'un \cantus (sa ligne et les
-- lignes qui le suivent jusqu'à la prochaine ligne structurante, sans les
-- lignes vides finales), avec le voisin de même nature dans le même fichier.
-- « sens » vaut « monter » ou « descendre ». Rend le nouveau texte et
-- l'élément déplacé, ou nil et un message de refus.
function M.deplacer_ligne (texte, genre, ligne, sens)
  if sens ~= "monter" and sens ~= "descendre" then
    return nil, "Déplacement inconnu."
  end
  if genre ~= "include" and genre ~= "cantus" then
    return nil, "Ce genre de ligne n’est pas reconnu."
  end
  local elements, blocs, lignes = elements_et_blocs(texte, genre)
  if not elements then
    return nil, "Ce genre de ligne n’est pas reconnu."
  end
  local index, element = element_a_ligne(elements, ligne)
  if not index then
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  end
  local ok, message = verifier_ligne_element(lignes, element.ligne, genre)
  if not ok then
    return nil, message
  end
  local voisin = index + (sens == "monter" and -1 or 1)
  if voisin < 1 then
    return nil, "Cet élément est déjà le premier."
  end
  if voisin > #elements then
    return nil, "Cet élément est déjà le dernier."
  end
  local autre = elements[voisin]
  ok, message = verifier_ligne_element(lignes, autre.ligne, genre)
  if not ok then
    return nil, message
  end
  if autre.ligne == element.ligne then
    return texte, element
  end
  if genre == "cantus" then
    local nouveau = echanger_blocs(lignes, blocs[index], blocs[voisin])
    return reconstruire_lignes(nouveau), element
  end
  local a, b = element.ligne, autre.ligne
  if not lignes[a] or not lignes[b] then
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  end
  lignes[a].texte, lignes[b].texte = lignes[b].texte, lignes[a].texte
  return reconstruire_lignes(lignes), element
end

-- Retire la ligne d'un \include ou le bloc d'un \cantus et garde le reste du
-- fichier intact, fins de ligne comprises. Rend le nouveau texte et
-- l'élément retiré, ou nil et un message de refus.
function M.retirer_ligne (texte, genre, ligne)
  if genre ~= "include" and genre ~= "cantus" then
    return nil, "Ce genre de ligne n’est pas reconnu."
  end
  local elements, blocs, lignes = elements_et_blocs(texte, genre)
  if not elements then
    return nil, "Ce genre de ligne n’est pas reconnu."
  end
  local index, element = element_a_ligne(elements, ligne)
  if not index then
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  end
  local ok, message = verifier_ligne_element(lignes, element.ligne, genre)
  if not ok then
    return nil, message
  end
  local bloc = blocs[index]
  if not bloc or not bloc.debut or not bloc.fin then
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  end
  local nouveau = retirer_intervalle(lignes, bloc.debut, bloc.fin)
  return reconstruire_lignes(nouveau), element
end

-- Claviers des \dies d'un texte, hors commentaires, sous forme d'ensemble.
function M.clavis_jours (texte)
  local r = {}
  for _, l in ipairs(lignes_decodees_avec_fin(texte or "")) do
    local depart = 1
    while true do
      local s, e = l.code:find("\\dies", depart, true)
      if not s then
        break
      end
      local avant = s > 1 and l.code:sub(s - 1, s - 1) == "\\"
      local apres = l.code:sub(e + 1, e + 1)
      local traite = false
      if not avant and not apres:match("%a") then
        local i = e + 1
        while l.code:sub(i, i):match("%s") do
          i = i + 1
        end
        if l.code:sub(i, i) == "[" then
          local j = fermer_options(l.code, i + 1)
          if j then
            local clavis = option(l.code:sub(i + 1, j - 1), "clavis")
            if clavis and clavis ~= "" then
              r[clavis] = true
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

-- Ligne d'un \include après laquelle insérer un nouveau jour : celle du jour
-- désigné par « ligne », ou la dernière inclusion du fichier si « ligne » est
-- absente ou nulle. Rend la ligne et le chemin du jour voisin, ou nil et un
-- message de refus.
function M.point_insertion_include (texte, ligne)
  local elements = M.lister(texte or "")
  local lignes = lignes_decodees_avec_fin(texte or "")
  local element
  if not ligne or ligne == 0 then
    if #elements == 0 then
      return nil, "Ce niveau ne contient encore aucun jour."
    end
    element = elements[#elements]
  else
    local _, trouve = element_a_ligne(elements, ligne)
    if not trouve then
      return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
    end
    element = trouve
  end
  local ok, message = verifier_ligne_element(lignes, element.ligne, "include")
  if not ok then
    return nil, message
  end
  return element.ligne, element.chemin
end

-- Insère une ligne contenu après la ligne ligne_apres, en gardant les fins
-- de ligne et la dernière ligne sans saut de ligne.
local function inserer_ligne_apres (lignes, ligne_apres, contenu)
  if ligne_apres == 0 then
    table.insert(lignes, 1, { texte = contenu, fin = "\n" })
    return lignes
  end
  local cible = lignes[ligne_apres]
  if not cible then
    return nil
  end
  local terminaison = terminaison_fichier(lignes)
  local nouvelle
  if cible.fin == "" then
    cible.fin = terminaison
    nouvelle = { texte = contenu, fin = "" }
  else
    nouvelle = { texte = contenu, fin = cible.fin }
  end
  table.insert(lignes, ligne_apres + 1, nouvelle)
  return lignes
end

-- Insère une ligne \include[src=…]% Titre après la ligne ligne_apres.
function M.inserer_include (texte, ligne_apres, src, titre)
  local lignes = lignes_decodees_avec_fin(texte or "")
  local contenu = "\\include[src=" .. src .. "]% " .. titre
  local nouvelle = inserer_ligne_apres(lignes, ligne_apres, contenu)
  if not nouvelle then
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  end
  return reconstruire_lignes(nouvelle), ligne_apres + 1
end

-- Ligne d'un \cantus après laquelle insérer un nouveau chant : la fin de son
-- bloc (versets et invocations compris) s'il est désigné par « ligne », ou la
-- dernière ligne du jour si « ligne » est absente ou nulle.
function M.point_insertion_cantus (texte, ligne)
  local lignes = lignes_decodees_avec_fin(texte or "")
  if not ligne or ligne == 0 then
    return #lignes
  end
  local elements = M.cantus(texte or "")
  local _, element = element_a_ligne(elements, ligne)
  if not element then
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  end
  local ok, message = verifier_ligne_element(lignes, element.ligne, "cantus")
  if not ok then
    return nil, message
  end
  local _, fin = bloc_cantus(lignes, element.ligne)
  if not fin then
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  end
  return fin
end

-- Insère une ligne \cantus{source}commentaire après la ligne ligne_apres.
function M.inserer_cantus (texte, ligne_apres, source, commentaire)
  local lignes = lignes_decodees_avec_fin(texte or "")
  local contenu = "\\cantus{" .. source .. "}" .. (commentaire or "")
  local nouvelle = inserer_ligne_apres(lignes, ligne_apres, contenu)
  if not nouvelle then
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  end
  return reconstruire_lignes(nouvelle), ligne_apres + 1
end

-- Chemin valide : syntaxe ci-dessus et reste dans le dossier racine une fois
-- les liens résolus. Un fichier absent mais dont le dossier existe dans la
-- racine est valide (c'est l'appelant qui répond « absent »).
function M.chemin_valide (racine, chemin, resoudre, extension)
  if not M.chemin_relatif_valide(chemin, extension) then
    return false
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


-- Ajoute \use[module=…] au préambule si le module n'y est pas déjà chargé.
-- Rend le texte modifié (ou identique si déjà présent).
function M.ajouter_module (texte, module)
  texte = texte or ""
  module = module or ""
  local lignes = lignes_decodees_avec_fin(texte)
  -- Module déjà chargé (hors bloc brut) ?
  local en_raw = false
  for _, l in ipairs(lignes) do
    if l.code:match("\\begin[^{]*{raw}") then
      en_raw = true
    end
    if not en_raw then
      if l.code:match("\\use%f[%W]") or l.code:match("\\script%f[%W]") then
        local pat = module:gsub("%.", "%%.")
        if l.code:match("module%s*=%s*[\"']*" .. pat)
          or l.code:match("src%s*=%s*[\"']*" .. pat) then
          return texte
        end
      end
    end
    if l.code:match("\\end%s*{raw}") then
      en_raw = false
    end
  end

  local ls = lignes_avec_fin(texte)
  local n = #ls
  local debut_doc
  for i, l in ipairs(lignes) do
    if not debut_doc and l.code:match("\\begin") and l.code:match("{document}") then
      debut_doc = i
    end
  end
  -- Dernier \use hors bloc brut, dans le préambule.
  local dernier = 0
  local en_raw2 = false
  for i, l in ipairs(lignes) do
    if debut_doc and i >= debut_doc then
      break
    end
    if l.code:match("\\begin[^{]*{raw}") then
      en_raw2 = true
    end
    if not en_raw2 and l.code:match("\\use%f[%W]") then
      dernier = i
    end
    if l.code:match("\\end%s*{raw}") then
      en_raw2 = false
    end
  end
  local ligne_apres
  if dernier > 0 then
    ligne_apres = dernier
  elseif debut_doc then
    ligne_apres = debut_doc
  else
    ligne_apres = 0
  end
  local nouvelle = inserer_ligne_apres(ls, ligne_apres, "\\use[module=" .. module .. "]")
  if not nouvelle then
    return nil, "insertion impossible"
  end
  return reconstruire_lignes(nouvelle)
end

-- Insère une citation (commande complète) au bon endroit. Rend le texte et
-- le numéro de la ligne insérée.
function M.inserer_citation (texte, ligne, commande)
  texte = texte or ""
  commande = commande or ""
  local ls = lignes_avec_fin(texte)
  local n = #ls
  if n == 0 then
    ls = { { texte = "", fin = "\n" } }
    n = 1
  end
  local decoded = lignes_decodees_avec_fin(texte)
  if #decoded == 0 then
    decoded = { { texte = "", fin = "\n", code = "", commentaire = nil } }
  end
  n = #decoded
  if #ls ~= n then
    ls = lignes_avec_fin(texte)
    if #ls == 0 then ls = { { texte = "", fin = "\n" } } end
    n = #ls
  end

  -- Curseur de départ.
  local cursor
  if not ligne or ligne <= 0 then
    cursor = n
  else
    cursor = math.floor(ligne)
    if cursor < 1 then cursor = 1 end
    if cursor > n then cursor = n end
  end
  -- Ajustement pour un bloc \cantus.
  local est_cantus = false
  for _, p in ipairs(M.cantus(texte)) do
    if p.ligne == cursor then est_cantus = true; break end
  end
  if est_cantus then
    local point = M.point_insertion_cantus(texte, cursor)
    if type(point) == "number" then
      cursor = point
    end
  end
  local insertion = cursor + 1
  if insertion < 1 then insertion = 1 end
  if insertion > n + 1 then insertion = n + 1 end

  -- Début et fin du \begin{document}.
  local debut_doc, fin_doc
  for i, l in ipairs(decoded) do
    if not debut_doc and l.code:match("\\begin") and l.code:match("{document}") then
      debut_doc = i
    end
    if not fin_doc and l.code:match("\\end") and l.code:match("{document}") then
      fin_doc = i
    end
  end

  local function evenements (code)
    local ev = {}
    local pos = 1
    while true do
      local b = code:find("\\begin", pos, true)
      local e = code:find("\\end", pos, true)
      if not b and not e then break end
      if b and (not e or b < e) then
        local name = code:sub(b):match("^\\begin[^{]*{(%a+)}")
        if name then ev[#ev + 1] = { kind = "begin", name = name, pos = b } end
        pos = b + 6
      else
        local name = code:sub(e):match("^\\end%s*{(%a+)}")
        if name then ev[#ev + 1] = { kind = "end", name = name, pos = e } end
        pos = e + 4
      end
    end
    table.sort(ev, function (a, b) return a.pos < b.pos end)
    return ev
  end

  -- Fin du bloc non-document englobant le plus extérieur pour chaque ligne.
  local function blocs_externes (decoded, n)
    local outer_end = {}
    local stack = {}
    for i, l in ipairs(decoded) do
      local evs = evenements(l.code)
      for _, ev in ipairs(evs) do
        if ev.kind == "begin" then
          if ev.name ~= "document" then
            stack[#stack + 1] = { name = ev.name, start = i }
          end
        else
          if ev.name ~= "document" then
            for k = #stack, 1, -1 do
              if stack[k].name == ev.name then
                local blk = stack[k]
                for t = #stack, k, -1 do stack[t] = nil end
                for line = blk.start, i do
                  if (outer_end[line] or 0) < i then
                    outer_end[line] = i
                  end
                end
                break
              end
            end
          end
        end
      end
    end
    for _, blk in ipairs(stack) do
      for line = blk.start, n do
        if (outer_end[line] or 0) < n then
          outer_end[line] = n
        end
      end
    end
    return outer_end
  end

  -- Profondeur d'accolades par ligne.
  local function profondeur_accolades (decoded, n)
    local before, after = {}, {}
    local d = 0
    for i, l in ipairs(decoded) do
      before[i] = d
      local delta = 0
      local j = 1
      while j <= #l.code do
        local c = l.code:sub(j, j)
        if c == "\\" then
          j = j + 2
        elseif c == "{" then
          delta = delta + 1
          j = j + 1
        elseif c == "}" then
          delta = delta - 1
          j = j + 1
        else
          j = j + 1
        end
      end
      d = d + delta
      after[i] = d
    end
    return before, after
  end

  -- Dernier réglage de préambule parmi \use \script \nofolios \font.
  local function est_reglage (cmd, code)
    if cmd == "use" or cmd == "script" or cmd == "nofolios"
      or cmd == "neverindent" or cmd == "set"
      or cmd == "define" or cmd == "lua" or cmd == "raw" then
      return true
    end
    if cmd == "font" then
      return not (code:match("^%s*\\font%s*%b[]%s*{") or code:match("^%s*\\font%s*{"))
    end
    return false
  end
  local function fin_preambule (decoded, n, debut_doc)
    local last_special = 0
    for i = 1, n do
      local l = decoded[i]
      if l.code:match("^%s*$") then
      elseif l.code:match("\\begin") and l.code:match("{document}") then
      else
        local cmd = l.code:match("^%s*\\(%a+)")
        if cmd == "use" or cmd == "script" or cmd == "nofolios" or cmd == "font" then
          last_special = i
        end
        if not (cmd and est_reglage(cmd, l.code)) then
          break
        end
      end
    end
    local min_ins = last_special + 1
    if debut_doc and min_ins < debut_doc + 1 then
      min_ins = debut_doc + 1
    end
    if min_ins < 1 then min_ins = 1 end
    return min_ins
  end

  local outer_end = blocs_externes(decoded, n)
  local brace_before, brace_after = profondeur_accolades(decoded, n)
  local min_ins = fin_preambule(decoded, n, debut_doc)

  local function sortir_bloc (ins)
    if ins >= 1 and ins <= n and outer_end[ins] then
      return outer_end[ins] + 1
    elseif ins > 1 and ins - 1 >= 1 and outer_end[ins - 1]
      and outer_end[ins - 1] >= ins - 1 then
      return outer_end[ins - 1] + 1
    end
    return ins
  end
  local function sortir_acc (ins)
    if ins >= 1 and ins <= n and brace_before[ins] and brace_before[ins] > 0 then
      local k = ins
      while k <= n and not (brace_before[k] > 0 and brace_after[k] == 0) do
        k = k + 1
      end
      if k <= n then
        return k + 1
      else
        return n + 1
      end
    elseif ins > 1 and ins <= n + 1 and brace_after[ins - 1] and brace_after[ins - 1] > 0 then
      local k = ins - 1
      while k <= n and brace_after[k] ~= 0 do
        k = k + 1
      end
      if k <= n then
        return k + 1
      else
        return n + 1
      end
    end
    return ins
  end

  insertion = math.max(insertion, min_ins)
  insertion = sortir_bloc(insertion)
  insertion = sortir_acc(insertion)
  if fin_doc and insertion > fin_doc then
    insertion = fin_doc
  end
  if insertion < 1 then insertion = 1 end
  if insertion > n + 1 then insertion = n + 1 end

  local ligne_apres = insertion - 1
  if ligne_apres > n then ligne_apres = n end
  if ligne_apres < 0 then ligne_apres = 0 end
  local nouvelle = inserer_ligne_apres(ls, ligne_apres, commande)
  if not nouvelle then
    return nil, "insertion impossible"
  end
  return reconstruire_lignes(nouvelle), ligne_apres + 1
end

-- Helpers partagés avec la répartition en parties (scriptorium.repartir) :
-- découpage d'une ligne en code et commentaire, fermeture des options
-- d'une commande, valeur d'une option, argument entre accolades équilibrées.
M.decouper_ligne = decouper_ligne
M.fermer_options = fermer_options
M.option = option
M.argument_accolades = argument_accolades

return M
