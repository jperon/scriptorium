-- Répartition d'un texte SILE en parties : découpe le texte existant d'un
-- fichier (maître ou fragment) en un maître réécrit avec des \include et
-- les fichiers des divisions qu'il contient, sans régénérer le texte.
--
-- Module pur : texte -> liste de fichiers. Aucun nom de document, de type
-- ni de profil n'entre dans l'algorithme. Il reçoit une table de niveaux
-- (commandes de titre du corps dans l'ordre hiérarchique, avec l'option
-- qui donne le nom de fichier quand il y en a une) et, facultativement, une
-- fonction de regroupement qui joint des divisions voisines sous un
-- fragment sans commande de titre (seule une ligne de commentaire).
--
-- La découpe ne se fait qu'au corps du document : jamais dans des
-- accolades, dans un environnement ouvert, dans un commentaire (ligne ou
-- bloc) ni dans un bloc brut. Le préambule et \begin{document} restent
-- dans le fichier d'origine, ainsi que \end{document} quand il est un
-- document maître complet ; ce qui précède la première division reste en
-- place. Encodage et fins de ligne du texte sont conservés octet pour
-- octet dans les morceaux découpés.

local inclusions = require("scriptorium.inclusions")
local accents = require("scriptorium.web.accents")

local M = {}

-- Commandes de titre dans l'ordre hiérarchique : classes SILE puis paquet
-- scriptorium. Ajouter un paquet à la répartition, c'est ajouter une ligne.
M.NIVEAUX = {
  { commande = "part", decouper_enfants = true },
  { commande = "chapter" },
  { commande = "section" },
  { commande = "subsection" },
  { commande = "sectio", option = "id", decouper_enfants = true },
  { commande = "mensis", decouper_enfants = true },
  { commande = "dies", option = "clavis" },
}

-- Commandes de clôture : au premier plan d'un document maître complet,
-- elles ferment toutes les divisions ouvertes et restent dans le fichier
-- réparti, avec ce qui les suit jusqu'à la prochaine division.
M.CLOTURES = { index = true, tabula = true, tableofcontents = true }

-- Normalisation des noms de fichiers ---------------------------------------
--
-- La table des accents est partagée avec la recherche de documents
-- (scriptorium.web.accents).

local sans_accent_point = {}
local function point_et_longueur (texte, i)
  local b = texte:byte(i)
  if not b then
    return nil, 0
  end
  if b < 128 then
    return b, 1
  end
  local function suite (p)
    local s = texte:byte(p)
    return s and s >= 128 and s < 192 and s or nil
  end
  if b >= 194 and b < 224 then
    local b2 = suite(i + 1)
    if b2 then
      return (b - 192) * 64 + (b2 - 128), 2
    end
  elseif b >= 224 and b < 240 then
    local b2, b3 = suite(i + 1), suite(i + 2)
    if b2 and b3 then
      return (b - 224) * 4096 + (b2 - 128) * 64 + (b3 - 128), 3
    end
  elseif b >= 240 and b < 248 then
    local b2, b3, b4 = suite(i + 1), suite(i + 2), suite(i + 3)
    if b2 and b3 and b4 then
      return (b - 240) * 262144 + (b2 - 128) * 4096 + (b3 - 128) * 64
        + (b4 - 128), 4
    end
  end
  return b, 1
end

for lettres, base in pairs(accents.paires) do
  local i = 1
  while i <= #lettres do
    local point, longueur = point_et_longueur(lettres, i)
    sans_accent_point[point] = base
    i = i + longueur
  end
end

local function caracteres_nettoyes (texte, minuscules)
  local r = {}
  local i = 1
  texte = tostring(texte or ""):gsub("\\[%a][%a:]*", " ")
  while i <= #texte do
    local point, longueur = point_et_longueur(texte, i)
    if point >= 0x300 and point <= 0x36F then
      -- accent combiné (forme décomposée) : rien
    elseif sans_accent_point[point] then
      r[#r + 1] = sans_accent_point[point]
    elseif point < 128 then
      local c = texte:sub(i, i)
      if c:match("[%w_%-]") then
        r[#r + 1] = minuscules and c:lower() or c
      else
        r[#r + 1] = "-"
      end
    else
      r[#r + 1] = "-"
    end
    i = i + longueur
  end
  return (table.concat(r):gsub("%-+", "-"):gsub("^%-+", ""):gsub("%-+$", ""))
end

-- Nom sûr depuis un titre : minuscules, sans accents, tirets simples.
function M.normaliser_titre (texte)
  return caracteres_nettoyes(texte, true)
end

-- Nom sûr depuis une valeur d'option (id, clavis…) : casse conservée,
-- comme le générateur du modele ; « sans-nom » si rien ne reste.
function M.base_sure (texte)
  local base = caracteres_nettoyes(texte, false)
  return base == "" and "sans-nom" or base
end

-- Recherche des divisions ---------------------------------------------------

local function sauter_espaces (texte, i)
  while i <= #texte and texte:sub(i, i):match("%s") do
    i = i + 1
  end
  return i
end

local function nom_commande (texte, i)
  local j = i + 1
  while j <= #texte and texte:sub(j, j):match("[%w:_%-]") do
    j = j + 1
  end
  if j == i + 1 then
    return nil, i + 1
  end
  return texte:sub(i + 1, j - 1), j
end

local function lire_options (texte, i)
  i = sauter_espaces(texte, i)
  if texte:sub(i, i) ~= "[" then
    return nil, i
  end
  local j = inclusions.fermer_options(texte, i + 1)
  if not j then
    return nil, nil
  end
  return texte:sub(i + 1, j - 1), j + 1
end

local function titres_sans_commentaires (texte)
  local morceaux = {}
  local en_bloc = false
  for ligne in (texte .. "\n"):gmatch("(.-)\n") do
    local code
    code, _, en_bloc = inclusions.decouper_ligne(ligne, en_bloc)
    morceaux[#morceaux + 1] = code
  end
  return table.concat(morceaux, " ")
end

local function lire_division (texte, i, niveau)
  local options, suivant = lire_options(texte, i)
  if not suivant then
    return nil
  end
  suivant = sauter_espaces(texte, suivant)
  local titre, fin = inclusions.argument_accolades(texte, suivant)
  if not fin then
    return nil
  end
  local clef
  if niveau.option and options then
    clef = inclusions.option(options, niveau.option)
    if clef == "" then
      clef = nil
    end
  end
  return {
    titre = titres_sans_commentaires(titre),
    clef = clef,
    options = options,
  }
end

local function lire_environnement (texte, i)
  local _, suivant = lire_options(texte, i)
  if not suivant then
    return nil
  end
  suivant = sauter_espaces(texte, suivant)
  local nom = inclusions.argument_accolades(texte, suivant)
  if not nom then
    return nil
  end
  return nom:match("^%s*(.-)%s*$")
end

local function fin_bloc_brut (texte, i)
  local depart = i
  while true do
    local s = texte:find("\\end", depart, true)
    if not s then
      return nil
    end
    local nom, suivant = nom_commande(texte, s)
    if nom == "end" then
      local _, apres = lire_options(texte, suivant)
      if apres then
        apres = sauter_espaces(texte, apres)
        local contenu, fin = inclusions.argument_accolades(texte, apres)
        if fin and contenu and contenu:match("^%s*(.-)%s*$") == "raw" then
          return fin + 1
        end
      end
    end
    depart = s + 4
  end
end

-- Divisions de premier plan d'un texte : { debut, commande, rang, titre,
-- clef } dans l'ordre du texte ; « debut » est l'octet de la barre
-- oblique inverse. Rend aussi les positions des commandes de clôture
-- (index, tabula…) vues au premier plan. Balayage en sautant aux
-- prochains caractères spéciaux.
function M.divisions (texte, niveaux, clotures)
  niveaux = niveaux or M.NIVEAUX
  local par_commande = {}
  for rang, niveau in ipairs(niveaux) do
    par_commande[niveau.commande] = { rang = rang, option = niveau.option }
  end
  local r = {}
  local fermetures = {}
  local profondeur = 0
  local pile = {}
  local en_commentaire = false
  local en_bloc = false
  local brut = false
  local i = 1
  local n = #texte
  while i <= n do
    if brut then
      local suite = fin_bloc_brut(texte, i)
      if not suite then
        break
      end
      i = suite
      brut = false
    elseif en_bloc then
      local fin = texte:find("%}", i, true)
      if not fin then
        break
      end
      i = fin + 2
      en_bloc = false
    elseif en_commentaire then
      local fin = texte:find("\n", i, true)
      if not fin then
        break
      end
      i = fin + 1
      en_commentaire = false
    else
      -- Sauter le texte ordinaire jusqu'au prochain caractère spécial.
      local s = texte:find("[\\%%{}]", i)
      if not s then
        break
      end
      i = s
      local c = texte:sub(i, i)
      if c == "%" then
        if texte:sub(i + 1, i + 1) == "{" then
          en_bloc = true
          i = i + 2
        else
          en_commentaire = true
          i = i + 1
        end
      elseif c == "\\" then
        local nom, suivant = nom_commande(texte, i)
        if not nom then
          i = i + 2
        elseif profondeur == 0 and #pile == 0 and par_commande[nom] then
          local division = lire_division(texte, suivant, par_commande[nom])
          if division then
            r[#r + 1] = {
              debut = i,
              commande = nom,
              rang = par_commande[nom].rang,
              titre = division.titre,
              clef = division.clef,
            }
          end
          i = suivant
        elseif profondeur == 0 and #pile == 0 and clotures and clotures[nom] then
          fermetures[#fermetures + 1] = i
          local _, apres_opts = lire_options(texte, suivant)
          if apres_opts == nil then
            apres_opts = suivant
          end
          apres_opts = sauter_espaces(texte, apres_opts)
          local _, fin_arg = inclusions.argument_accolades(texte, apres_opts)
          if fin_arg then
            i = fin_arg + 1
          else
            i = apres_opts
          end
        elseif profondeur == 0 and nom == "begin" then
          local environnement = lire_environnement(texte, suivant)
          if environnement == "raw" then
            brut = true
          elseif environnement and environnement ~= "document" then
            pile[#pile + 1] = environnement
          end
          i = suivant
        elseif profondeur == 0 and nom == "end" then
          local environnement = lire_environnement(texte, suivant)
          if environnement and environnement ~= "document" then
            for rang = #pile, 1, -1 do
              if pile[rang] == environnement then
                for _ = rang, #pile do
                  pile[#pile] = nil
                end
                break
              end
            end
          end
          i = suivant
        else
          i = suivant
        end
      elseif c == "{" then
        profondeur = profondeur + 1
        i = i + 1
      elseif c == "}" then
        if profondeur > 0 then
          profondeur = profondeur - 1
        end
        i = i + 1
      else
        i = i + 1
      end
    end
  end
  return r, fermetures
end

local function prefixe_vide_de_code (texte)
  local morceaux = {}
  local en_bloc = false
  for ligne in (texte .. "\n"):gmatch("(.-)\n") do
    local code
    code, _, en_bloc = inclusions.decouper_ligne(ligne, en_bloc)
    morceaux[#morceaux + 1] = code
  end
  return table.concat(morceaux):match("^%s*$") ~= nil
end

-- La première division est le titre propre du fichier quand elle est au
-- tout début (aucun code avant, hors préambule et \begin{document}) et
-- qu'aucune division de rang égal ou supérieur (même niveau ou plus haut
-- dans la hiérarchie) ne la suit.
local function titre_propre (divisions, texte)
  local d1 = divisions[1]
  if not d1 then
    return false
  end
  local prefix = (texte or ""):sub(1, d1.debut - 1)
  -- ignorer le préambule et \begin{document}
  local pos = 1
  local dernier
  while true do
    local s = prefix:find("\\begin", pos, true)
    if not s then
      break
    end
    local reste = prefix:sub(s)
    if reste:match("^\\begin%s*%b[]%s*{document}") or reste:match("^\\begin%s*{document}") then
      local nl = prefix:find("\n", s, true)
      dernier = nl and (nl + 1) or (#prefix + 1)
    end
    pos = s + 1
  end
  if dernier then
    prefix = prefix:sub(dernier)
  end
  if not prefixe_vide_de_code(prefix) then
    return false
  end
  for i = 2, #divisions do
    if divisions[i].rang <= d1.rang then
      return false
    end
  end
  return true
end

local function divisions_utiles (texte, niveaux, clotures)
  local divisions, fermetures = M.divisions(texte, niveaux, clotures)
  local debut = 1
  if titre_propre(divisions, texte) then
    debut = 2
  end
  return divisions, debut, fermetures
end

local function debut_fin_document (texte)
  local position = 1
  local en_bloc = false
  while position <= #texte do
    local fin = texte:find("\n", position, true)
    local ligne = fin and texte:sub(position, fin - 1) or texte:sub(position)
    local code
    code, _, en_bloc = inclusions.decouper_ligne(ligne, en_bloc)
    if code:match("^%s*\\end%s*%b[]%s*{document}")
      or code:match("^%s*\\end%s*{document}") then
      return position
    end
    if not fin then
      break
    end
    position = fin + 1
  end
  return nil
end


-- Arbre et génération -------------------------------------------------------

local function terminaison_de (texte)
  local fin = texte:find("\n", 1, true)
  if fin and fin > 1 and texte:sub(fin - 1, fin - 1) == "\r" then
    return "\r\n"
  end
  return "\n"
end

local function commentaire_titre (titre, repli)
  local texte = tostring(titre or ""):gsub("[\r\n]+", " ")
    :match("^%s*(.-)%s*$") or ""
  if texte == "" then
    texte = repli or ""
  end
  return texte
end

local function dossier_enfants (chemin)
  local dossier, radical = chemin:match("^(.*)/([^/]+)$")
  radical = (radical or chemin):gsub("%.sil$", "")
  if not dossier then
    return "partes"
  end
  return dossier .. "/" .. radical
end

local function allouer (dossier, base, etat)
  base = M.base_sure(base)
  local n = 1
  while true do
    local nom = n == 1 and base or (base .. "-" .. n)
    local chemin = dossier .. "/" .. nom .. ".sil"
    if not etat.pris[chemin] and not (etat.existe and etat.existe(chemin)) then
      etat.pris[chemin] = true
      return chemin, nom
    end
    n = n + 1
    if n > 10000 then
      error("répartition : aucun nom de fichier libre dans " .. dossier, 0)
    end
  end
end

local function noeud_info (noeud)
  if noeud.virtuel then
    return { virtuel = true, titre = noeud.titre, nom = noeud.nom }
  end
  return {
    commande = noeud.commande, rang = noeud.rang,
    titre = noeud.titre, clef = noeud.clef,
  }
end

local function construire_arbre (texte, divisions, debut_index, proprietaire, regroupement, fermetures)
  local root = {
    debut = 1, fin = #texte, rang = 0, enfants = {},
    commande = proprietaire and proprietaire.commande or nil,
    titre = proprietaire and proprietaire.titre or nil,
    clef = proprietaire and proprietaire.clef or nil,
  }
  -- Si la première division est le titre propre du fichier, on garde
  -- tout le corps (dont le préambule local et ce titre) et on ne découpe
  -- que les divisions plus basses qu'elle contient.
  if proprietaire and debut_index > 1 then
    root.rang = divisions[1].rang
  end

  local function borne_fermeture (debut, fin)
    for _, pos in ipairs(fermetures or {}) do
      if pos > debut and pos <= fin then
        return pos - 1
      end
    end
    return fin
  end

  -- Liste plate avec bornes absolues.
  local plats = {}
  for i = debut_index, #divisions do
    local d = divisions[i]
    local fin = root.fin
    for j = i + 1, #divisions do
      if divisions[j].rang <= d.rang then
        fin = divisions[j].debut - 1
        break
      end
    end
    fin = borne_fermeture(d.debut, fin)
    plats[#plats + 1] = {
      debut = d.debut, fin = fin, rang = d.rang, commande = d.commande,
      titre = d.titre, clef = d.clef, enfants = {},
    }
  end

  local pile = { root }
  local function rang_pile (noeud)
    if noeud == root then
      return -1
    end
    return noeud.virtuel and (noeud.rang * 2 - 1) or (noeud.rang * 2)
  end

  for _, noeud in ipairs(plats) do
    while #pile > 1 and rang_pile(pile[#pile]) >= noeud.rang * 2 do
      pile[#pile] = nil
    end
    local parent = pile[#pile]
    local groupe = nil
    local garde_groupe = false
    if parent.virtuel then
      local grand_parent = parent.parent
      local demande = regroupement and regroupement(noeud_info(noeud), noeud_info(grand_parent)) or nil
      local titre_demande = demande and (type(demande) == "string" and demande or demande.titre) or nil
      local nom_demande = demande and type(demande) == "table" and demande.nom or nil
      if titre_demande == parent.titre and nom_demande == parent.nom then
        garde_groupe = true
      else
        pile[#pile] = nil
        parent = grand_parent
        groupe = demande
      end
    elseif regroupement then
      groupe = regroupement(noeud_info(noeud), noeud_info(parent))
    end
    if groupe and not garde_groupe then
      local titre = type(groupe) == "string" and groupe or groupe.titre
      local nom = type(groupe) == "table" and groupe.nom or nil
      local dernier = parent.enfants[#parent.enfants]
      if dernier and dernier.virtuel and dernier.titre == titre and dernier.nom == nom then
        if pile[#pile] ~= dernier then
          pile[#pile + 1] = dernier
        end
        parent = dernier
      else
        local virtuel = {
          virtuel = true, titre = titre, nom = nom, rang = noeud.rang,
          debut = noeud.debut, fin = noeud.fin, parent = parent, enfants = {},
        }
        parent.enfants[#parent.enfants + 1] = virtuel
        pile[#pile + 1] = virtuel
        parent = virtuel
      end
    end
    if parent.virtuel then
      parent.fin = noeud.fin
    end
    noeud.parent = parent
    parent.enfants[#parent.enfants + 1] = noeud
    pile[#pile + 1] = noeud
  end
  return root
end

local function corps_et_suffixe (texte)
  local corps, suffixe = texte or "", ""
  if inclusions.est_document(texte) then
    local debut_fin = debut_fin_document(texte)
    if debut_fin then
      corps = texte:sub(1, debut_fin - 1)
      suffixe = texte:sub(debut_fin)
    end
  end
  return corps, suffixe
end

local function preparer (texte, niveaux, options)
  options = options or {}
  niveaux = niveaux or M.NIVEAUX
  local corps, suffixe = corps_et_suffixe(texte)
  local clotures = nil
  if inclusions.est_document(texte) then
    clotures = M.CLOTURES
  end
  local divisions, debut_index, fermetures = divisions_utiles(corps, niveaux, clotures)
  local proprietaire = nil
  if debut_index > 1 then
    local d1 = divisions[1]
    proprietaire = { commande = d1.commande, rang = d1.rang, titre = d1.titre, clef = d1.clef }
  end
  local root = construire_arbre(corps, divisions, debut_index, proprietaire, options.regroupement, fermetures)
  root.racine = true
  local n = 0
  for _, enfant in ipairs(root.enfants) do
    if not enfant.virtuel then
      n = n + 1
    end
  end
  return { root = root, nombre = n, total = #divisions, corps = corps, suffixe = suffixe, niveaux = niveaux }
end

-- Nombre de divisions du premier niveau utile (au moins 2), ou nil.
-- Même règle que la répartition (racine préparée).
function M.compter (texte, niveaux)
  local p = preparer(texte, niveaux)
  if p.nombre >= 2 then
    return p.nombre, p.total
  end
  return nil, p.total
end

local function generer (noeud, texte, chemin_courant, etat)
  if not noeud.racine and noeud.rang > 0 then
    local niveau = etat.niveaux[noeud.rang]
    if not (noeud.virtuel or (niveau and niveau.decouper_enfants)) then
      return texte:sub(noeud.debut, noeud.fin)
    end
  end
  local dossier = dossier_enfants(chemin_courant)
  local morceaux = {}
  local position = noeud.debut
  for _, enfant in ipairs(noeud.enfants) do
    morceaux[#morceaux + 1] = texte:sub(position, enfant.debut - 1)
    local base
    if enfant.virtuel then
      base = enfant.nom or M.normaliser_titre(enfant.titre)
    elseif enfant.clef then
      base = enfant.clef
    else
      base = M.normaliser_titre(enfant.titre)
    end
    local chemin, nom = allouer(dossier, base, etat)
    local contenu
    if enfant.virtuel then
      local corps = generer(enfant, texte, chemin, etat)
      local ligne = "% " .. commentaire_titre(enfant.titre, chemin)
      etat.ajouts[#etat.ajouts + 1] = ligne
      contenu = ligne .. terminaison_de(texte) .. corps
    else
      contenu = generer(enfant, texte, chemin, etat)
    end
    etat.fichiers[#etat.fichiers + 1] = { chemin = chemin, contenu = contenu }
    morceaux[#morceaux + 1] = "\\include[src=" .. chemin .. "]% "
      .. commentaire_titre(enfant.titre, nom) .. terminaison_de(texte)
    position = enfant.fin + 1
  end
  morceaux[#morceaux + 1] = texte:sub(position, noeud.fin)
  return table.concat(morceaux)
end


-- Répartit « texte » (contenu du fichier « chemin_source », relatif au
-- dossier du document). « options » : niveaux (défaut M.NIVEAUX),
-- regroupement (fonction division, parent -> titre ou { titre, nom } ou
-- nil), existe (fonction chemin -> booléen : chemins déjà pris sur le
-- disque). Rend { maitre, fichiers = { { chemin, contenu } }, ajouts =
-- { lignes ajoutées }, divisions = nombre } ou nil et un message.
function M.repartir (texte, chemin_source, options)
  options = options or {}
  texte = texte or ""
  local p = preparer(texte, options.niveaux or M.NIVEAUX, options)
  if p.nombre < 2 then
    return nil, "Ce fichier ne contient pas au moins deux divisions du même "
      .. "niveau : il n’y a rien à répartir."
  end
  local etat = { fichiers = {}, ajouts = {}, pris = {}, existe = options.existe, niveaux = p.niveaux }
  local maitre = generer(p.root, p.corps, chemin_source, etat) .. p.suffixe
  return {
    maitre = maitre,
    fichiers = etat.fichiers,
    ajouts = etat.ajouts,
    divisions = p.nombre,
  }
end

-- Contrôle : en remplaçant récursivement chaque \include par son fichier,
-- on retrouve les lignes non vides de l'original, sauf les lignes
-- ajoutées (« ajouts » : commentaires des fragments de regroupement).
function M.verifier (original, maitre, fichiers, ajouts)
  local par_chemin = {}
  for _, fichier in ipairs(fichiers or {}) do
    par_chemin[fichier.chemin] = fichier.contenu
  end
  local function source_include (code)
    local options = code:match("^%s*\\include%s*%[(.-)%]%s*$")
    if not options then
      return nil
    end
    return inclusions.option(options, "src")
  end
  local etendre
  etendre = function (texte, vus, sortie)
    local position = 1
    local en_bloc = false
    while position <= #texte do
      local fin = texte:find("\n", position, true)
      local ligne
      if fin then
        ligne = texte:sub(position, fin - 1)
        position = fin + 1
      else
        ligne = texte:sub(position)
        position = #texte + 1
      end
      if ligne:sub(-1) == "\r" then
        ligne = ligne:sub(1, -2)
      end
      local code
      code, _, en_bloc = inclusions.decouper_ligne(ligne, en_bloc)
      local src = source_include(code)
      if src and par_chemin[src] and not vus[src] then
        vus[src] = true
        etendre(par_chemin[src], vus, sortie)
        vus[src] = nil
      else
        sortie[#sortie + 1] = ligne
      end
    end
  end
  local function lignes_non_vides (texte)
    local r = {}
    for ligne in (texte .. "\n"):gmatch("(.-)\n") do
      if ligne:sub(-1) == "\r" then
        ligne = ligne:sub(1, -2)
      end
      if ligne:match("%S") then
        r[#r + 1] = ligne
      end
    end
    return r
  end
  local attendu = lignes_non_vides(original)
  local etendu = {}
  etendre(maitre, {}, etendu)
  local restants = {}
  for _, ligne in ipairs(ajouts or {}) do
    restants[ligne] = (restants[ligne] or 0) + 1
  end
  local obtenu = {}
  for _, ligne in ipairs(etendu) do
    if ligne:match("%S") then
      if restants[ligne] and restants[ligne] > 0 then
        restants[ligne] = restants[ligne] - 1
      else
        obtenu[#obtenu + 1] = ligne
      end
    end
  end
  local borne = math.max(#attendu, #obtenu)
  for rang = 1, borne do
    if attendu[rang] ~= obtenu[rang] then
      local function extrait (ligne)
        if not ligne then
          return "(fin du texte)"
        end
        ligne = ligne:gsub("^%s*(.-)%s*$", "%1")
        if #ligne > 120 then
          ligne = ligne:sub(1, 120) .. "…"
        end
        return "« " .. ligne .. " »"
      end
      return false, "ligne " .. rang .. " : attendu "
        .. extrait(attendu[rang]) .. ", obtenu " .. extrait(obtenu[rang])
    end
  end
  return true
end

return M
