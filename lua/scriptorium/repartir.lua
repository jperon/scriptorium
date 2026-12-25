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

local M = {}

-- Commandes de titre dans l'ordre hiérarchique : classes SILE puis paquet
-- scriptorium. Ajouter un paquet à la répartition, c'est ajouter une ligne.
M.NIVEAUX = {
  { commande = "part" },
  { commande = "chapter" },
  { commande = "section" },
  { commande = "subsection" },
  { commande = "sectio", option = "id" },
  { commande = "mensis" },
  { commande = "dies", option = "clavis" },
}

-- Normalisation des noms de fichiers ---------------------------------------
--
-- Décodeur UTF-8 minimal (les octets >= 128 ne sont jamais spéciaux pour
-- le scanner, mais les titres accentués doivent donner des noms sûrs).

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

-- Lettres latines accentuées et ligatures, ramenées à l'ASCII (même table
-- que la recherche de documents, par point de code).
local sans_accent = {}
for lettres, base in pairs({
  ["àáâãäåāăÀÁÂÃÄÅĀĂ"] = "a", ["çćčÇĆČ"] = "c", ["èéêëēĕėęÈÉÊËĒĖĘ"] = "e",
  ["ìíîïīĭįÌÍÎÏĪĬĮ"] = "i", ["ñńňÑŃŇ"] = "n", ["òóôõöøōŏőÒÓÔÕÖØŌŎŐ"] = "o",
  ["ùúûüūŭůűÙÚÛÜŪŬŮŰ"] = "u", ["ýÿÝŸ"] = "y", ["æǽÆǼ"] = "ae",
  ["œŒ"] = "oe", ["ß"] = "ss",
}) do
  local i = 1
  while i <= #lettres do
    local point, longueur = point_et_longueur(lettres, i)
    sans_accent[point] = base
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
    elseif sans_accent[point] then
      r[#r + 1] = sans_accent[point]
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
--
-- Balayage caractère par caractère : profondeur d'accolades, pile des
-- environnements \begin…\end (hors document), commentaires de ligne et
-- de bloc, blocs bruts \begin{raw}…\end{raw}. Une division n'est retenue
-- qu'à profondeur nulle, hors de tout environnement, commentaire et bloc
-- brut, et avec un argument entre accolades.

local function sauter_espaces (texte, i)
  while i <= #texte and texte:sub(i, i):match("%s") do
    i = i + 1
  end
  return i
end

local function nom_commande (texte, i)
  -- i est la position de la barre oblique inverse.
  local j = i + 1
  while j <= #texte and texte:sub(j, j):match("%a") do
    j = j + 1
  end
  if j == i + 1 then
    return nil, i + 1
  end
  return texte:sub(i + 1, j - 1), j
end

local function lire_options (texte, i)
  -- Options éventuelles après un nom de commande ; rend les options entre
  -- crochets (sans les crochets) et la position suivante, ou nil si les
  -- crochets ne sont pas fermés.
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
  -- Retire les commentaires (ligne et bloc) d'un titre éventuellement
  -- coupé en plusieurs lignes, pour n'en garder que le texte visible.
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
  -- i est juste après le nom de la commande de titre.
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
  -- i est juste après \begin ou \end ; rend le nom de l'environnement.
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
  -- Position juste après le \end{raw} qui ferme le bloc brut, ou nil.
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
-- clef, options } dans l'ordre du texte ; « debut » est l'octet de la
-- barre oblique inverse.
function M.divisions (texte, niveaux)
  niveaux = niveaux or M.NIVEAUX
  local par_commande = {}
  for rang, niveau in ipairs(niveaux) do
    par_commande[niveau.commande] = { rang = rang, option = niveau.option }
  end
  local r = {}
  local profondeur = 0
  local pile = {}
  local en_commentaire = false
  local en_bloc = false
  local brut = false
  local i = 1
  local n = #texte
  while i <= n do
    local c = texte:sub(i, i)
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
      if c == "\n" then
        en_commentaire = false
      end
      i = i + 1
    elseif c == "%" then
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
        -- Caractère échappé (\%, \{, \\…) : jamais spécial.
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
            options = division.options,
          }
        end
        i = suivant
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
  return r
end

local function prefixe_vide_de_code (texte)
  -- Vrai si un préfixe ne contient que des blancs et des commentaires.
  local morceaux = {}
  local en_bloc = false
  for ligne in (texte .. "\n"):gmatch("(.-)\n") do
    local code
    code, _, en_bloc = inclusions.decouper_ligne(ligne, en_bloc)
    morceaux[#morceaux + 1] = code
  end
  return table.concat(morceaux):match("^%s*$") ~= nil
end

-- Nombre de divisions de même niveau du premier niveau qui en compte au
-- moins deux, ou nil s'il n'y a rien à répartir. La division qui ouvre
-- le fichier lui-même (fragment commençant par son titre) ne compte pas.
function M.compter (texte, niveaux)
  local divisions = M.divisions(texte, niveaux)
  if divisions[1]
    and prefixe_vide_de_code((texte or ""):sub(1, divisions[1].debut - 1)) then
    table.remove(divisions, 1)
  end
  local comptes = {}
  for _, division in ipairs(divisions) do
    comptes[division.rang] = (comptes[division.rang] or 0) + 1
  end
  for rang = 1, #(niveaux or M.NIVEAUX) do
    if comptes[rang] and comptes[rang] >= 2 then
      return comptes[rang], rang
    end
  end
  return nil
end

-- Arbre des morceaux --------------------------------------------------------
--
-- Un segment (texte d'un fichier ou d'une division) se décompose en un
-- préfixe (jusqu'à sa première division fille) suivi des segments des
-- filles. Les filles sont les divisions de premier plan du segment,
-- rangées par la pile de leurs rangs ; le regroupement facultatif peut
-- envelopper des filles voisines dans un nœud virtuel sans commande.

local function infos (noeud)
  if not noeud then
    return nil
  end
  if noeud.virtuel then
    return { virtuel = true, titre = noeud.titre, nom = noeud.nom }
  end
  return {
    commande = noeud.commande,
    rang = noeud.rang,
    titre = noeud.titre,
    clef = noeud.clef,
  }
end

local construire -- fonction récursive, déclarée avant usage

local function completer (segment, niveaux, options)
  for _, enfant in ipairs(segment.enfants) do
    if enfant.virtuel then
      completer(enfant, niveaux, options)
    else
      local sous = construire(enfant.texte, infos(enfant), niveaux, options)
      enfant.enfants = sous.enfants
      completer(enfant, niveaux, options)
    end
  end
end

construire = function (texte, proprietaire, niveaux, options)
  local segment = {
    texte = texte,
    commande = proprietaire and proprietaire.commande or nil,
    rang = proprietaire and proprietaire.rang or nil,
    titre = proprietaire and proprietaire.titre or nil,
    clef = proprietaire and proprietaire.clef or nil,
    virtuel = proprietaire and proprietaire.virtuel or nil,
    nom = proprietaire and proprietaire.nom or nil,
    enfants = {},
  }
  local divisions = M.divisions(texte, niveaux)
  if proprietaire and proprietaire.commande and divisions[1]
    and divisions[1].rang == proprietaire.rang
    and prefixe_vide_de_code(texte:sub(1, divisions[1].debut - 1)) then
    table.remove(divisions, 1)
  end
  -- Fin du segment de chaque division : la division suivante de rang
  -- égal ou supérieur (hiérarchiquement), ou la fin du segment.
  local plats = {}
  for rang = 1, #divisions do
    local division = divisions[rang]
    local fin = #texte
    for suivant = rang + 1, #divisions do
      if divisions[suivant].rang <= division.rang then
        fin = divisions[suivant].debut - 1
        break
      end
    end
    plats[rang] = {
      texte = texte:sub(division.debut, fin),
      debut = division.debut,
      fin = fin,
      commande = division.commande,
      rang = division.rang,
      titre = division.titre,
      clef = division.clef,
      enfants = {},
    }
  end
  -- Rang effectif doublé : les nœuds virtuels tiennent entre le rang du
  -- parent et celui de leurs filles (2 × rang − 1).
  local pile = { segment }
  local function rang_effectif (noeud)
    if noeud == segment then
      return -1
    end
    return noeud.virtuel and noeud.rang * 2 - 1 or noeud.rang * 2
  end
  for _, noeud in ipairs(plats) do
    while #pile > 1
      and rang_effectif(pile[#pile]) >= noeud.rang * 2 do
      pile[#pile] = nil
    end
    local parent = pile[#pile]
    local groupe = nil
    local garde_groupe = false
    if parent.virtuel then
      -- Le haut de la pile est un groupe virtuel : on le garde seulement
      -- si le regroupement demande le même groupe pour cette division,
      -- sinon on le ferme et la division repart sous son parent.
      local grand_parent = parent.parent
      local demande = nil
      if options.regroupement then
        demande = options.regroupement(infos(noeud), infos(grand_parent))
      end
      local titre_demande = demande
        and (type(demande) == "string" and demande or demande.titre) or nil
      local nom_demande = demande and type(demande) == "table"
        and demande.nom or nil
      if titre_demande == parent.titre and nom_demande == parent.nom then
        garde_groupe = true
      else
        pile[#pile] = nil
        parent = grand_parent
        groupe = demande
      end
    elseif options.regroupement then
      groupe = options.regroupement(infos(noeud), infos(parent))
    end
    if groupe and not garde_groupe then
      local titre = type(groupe) == "string" and groupe or groupe.titre
      local nom = type(groupe) == "table" and groupe.nom or nil
      local dernier = parent.enfants[#parent.enfants]
      if dernier and dernier.virtuel and dernier.titre == titre
        and dernier.nom == nom then
        if pile[#pile] ~= dernier then
          pile[#pile + 1] = dernier
        end
        parent = dernier
      else
        local virtuel = {
          virtuel = true,
          titre = titre,
          nom = nom,
          rang = noeud.rang,
          debut = noeud.debut,
          fin = noeud.fin,
          parent = parent,
          enfants = {},
        }
        parent.enfants[#parent.enfants + 1] = virtuel
        parent = virtuel
        pile[#pile + 1] = virtuel
      end
    end
    if parent.virtuel then
      parent.fin = noeud.fin
    end
    noeud.parent = parent
    parent.enfants[#parent.enfants + 1] = noeud
    pile[#pile + 1] = noeud
  end
  completer(segment, niveaux, options)
  return segment
end

-- Génération des fichiers ---------------------------------------------------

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
    -- Fichier maître à la racine du document : dossier « partes ».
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
    if not etat.pris[chemin]
      and not (etat.existe and etat.existe(chemin)) then
      etat.pris[chemin] = true
      return chemin, nom
    end
    n = n + 1
    if n > 10000 then
      error("répartition : aucun nom de fichier libre dans " .. dossier, 0)
    end
  end
end

local generer -- fonction récursive

local function generer_enfant (enfant, segment_parent, chemin, etat)
  if enfant.virtuel then
    local texte = segment_parent:sub(enfant.debut, enfant.fin)
    local enfants = {}
    for rang, petit in ipairs(enfant.enfants) do
      local copie = {}
      for cle, valeur in pairs(petit) do
        copie[cle] = valeur
      end
      copie.debut = petit.debut - enfant.debut + 1
      copie.fin = petit.fin - enfant.debut + 1
      enfants[rang] = copie
    end
    local segment = { texte = texte, enfants = enfants }
    local contenu = generer(segment, chemin, etat)
    local ligne = "% " .. commentaire_titre(enfant.titre, chemin)
    etat.ajouts[#etat.ajouts + 1] = ligne
    return ligne .. terminaison_de(texte) .. contenu
  end
  local segment = { texte = enfant.texte, enfants = enfant.enfants }
  return generer(segment, chemin, etat)
end

generer = function (segment, chemin_courant, etat)
  local dossier = dossier_enfants(chemin_courant)
  local terminaison = terminaison_de(segment.texte)
  local morceaux = {}
  local position = 1
  for _, enfant in ipairs(segment.enfants) do
    morceaux[#morceaux + 1] = segment.texte:sub(position, enfant.debut - 1)
    local base
    if enfant.virtuel then
      base = enfant.nom or M.normaliser_titre(enfant.titre)
    elseif enfant.clef then
      base = enfant.clef
    else
      base = M.normaliser_titre(enfant.titre)
    end
    local chemin, nom = allouer(dossier, base, etat)
    local contenu = generer_enfant(enfant, segment.texte, chemin, etat)
    etat.fichiers[#etat.fichiers + 1] = { chemin = chemin, contenu = contenu }
    morceaux[#morceaux + 1] = "\\include[src=" .. chemin .. "]% "
      .. commentaire_titre(enfant.titre, nom) .. terminaison
    position = enfant.fin + 1
  end
  morceaux[#morceaux + 1] = segment.texte:sub(position)
  return table.concat(morceaux)
end

local function debut_fin_document (texte)
  -- Octet de début de la ligne \end{document} de premier plan, ou nil.
  local position = 1
  local en_bloc = false
  while position <= #texte do
    local fin = texte:find("\n", position, true)
    local ligne = fin and texte:sub(position, fin - 1)
      or texte:sub(position)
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

-- Répartit « texte » (contenu du fichier « chemin_source », relatif au
-- dossier du document). « options » : niveaux (défaut M.NIVEAUX),
-- regroupement (fonction division, parent -> titre ou { titre, nom } ou
-- nil), existe (fonction chemin -> booléen : chemins déjà pris sur le
-- disque). Rend { maitre, fichiers = { { chemin, contenu } }, ajouts =
-- { lignes ajoutées }, divisions = nombre } ou nil et un message.
function M.repartir (texte, chemin_source, options)
  options = options or {}
  local niveaux = options.niveaux or M.NIVEAUX
  texte = texte or ""
  local nombre = M.compter(texte, niveaux)
  if not nombre then
    return nil, "Ce fichier ne contient pas au moins deux divisions du même "
      .. "niveau : il n’y a rien à répartir."
  end
  local corps, suffixe = texte, ""
  if inclusions.est_document(texte) then
    local debut_fin = debut_fin_document(texte)
    if debut_fin then
      corps = texte:sub(1, debut_fin - 1)
      suffixe = texte:sub(debut_fin)
    end
  end
  local proprietaire
  local premieres = M.divisions(corps, niveaux)
  if premieres[1]
    and prefixe_vide_de_code(corps:sub(1, premieres[1].debut - 1)) then
    proprietaire = {
      commande = premieres[1].commande,
      rang = premieres[1].rang,
      titre = premieres[1].titre,
      clef = premieres[1].clef,
    }
  end
  local segment = construire(corps, proprietaire, niveaux, options)
  local etat = { fichiers = {}, ajouts = {}, pris = {}, existe = options.existe }
  local maitre = generer(segment, chemin_source, etat) .. suffixe
  return {
    maitre = maitre,
    fichiers = etat.fichiers,
    ajouts = etat.ajouts,
    divisions = nombre,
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
