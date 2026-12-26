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

inclusions = require("scriptorium.inclusions")
accents = require("scriptorium.web.accents")

M = {}

-- Commandes de titre dans l'ordre hiérarchique : classes SILE puis paquet
-- scriptorium. Ajouter un paquet à la répartition, c'est ajouter une ligne.
M.NIVEAUX = {
  { commande: "part", decouper_enfants: true },
  { commande: "chapter" },
  { commande: "section" },
  { commande: "subsection" },
  { commande: "sectio", option: "id", decouper_enfants: true },
  { commande: "mensis", decouper_enfants: true },
  { commande: "dies", option: "clavis" },
}

-- Commandes de clôture : au premier plan d'un document maître complet,
-- elles ferment toutes les divisions ouvertes et restent dans le fichier
-- réparti, avec ce qui les suit jusqu'à la prochaine division.
M.CLOTURES = { index: true, tabula: true, tableofcontents: true }

-- Normalisation des noms de fichiers ---------------------------------------
--
-- La table des accents est partagée avec la recherche de documents
-- (scriptorium.web.accents).

sans_accent_point = {}
point_et_longueur = (texte, i) ->
  b = texte\byte(i)
  if not b 
    return nil, 0
  if b < 128 
    return b, 1
  suite = (p) ->
    s = texte\byte(p)
    return s and s >= 128 and s < 192 and s or nil
  if b >= 194 and b < 224 
    b2 = suite(i + 1)
    if b2 
      return (b - 192) * 64 + (b2 - 128), 2
  elseif b >= 224 and b < 240 
    b2, b3 = suite(i + 1), suite(i + 2)
    if b2 and b3 
      return (b - 224) * 4096 + (b2 - 128) * 64 + (b3 - 128), 3
  elseif b >= 240 and b < 248 
    b2, b3, b4 = suite(i + 1), suite(i + 2), suite(i + 3)
    if b2 and b3 and b4 
      return (b - 240) * 262144 + (b2 - 128) * 4096 + (b3 - 128) * 64 + (b4 - 128), 4
  return b, 1

for lettres, base in pairs(accents.paires) 
  i = 1
  while i <= #lettres 
    point, longueur = point_et_longueur(lettres, i)
    sans_accent_point[point] = base
    i = i + longueur

caracteres_nettoyes = (texte, minuscules) ->
  r = {}
  i = 1
  texte = tostring(texte or "")\gsub("\\[%a][%a:]*", " ")
  while i <= #texte 
    point, longueur = point_et_longueur(texte, i)
    if point >= 0x300 and point <= 0x36F
      nil -- accent combiné (forme décomposée) : rien
    elseif sans_accent_point[point] 
      r[#r + 1] = sans_accent_point[point]
    elseif point < 128 
      c = texte\sub(i, i)
      if c\match("[%w_%-]") 
        r[#r + 1] = minuscules and c\lower() or c
      else
        r[#r + 1] = "-"
    else
      r[#r + 1] = "-"
    i = i + longueur
  return (table.concat(r)\gsub("%-+", "-")\gsub("^%-+", "")\gsub("%-+$", ""))

-- Nom sûr depuis un titre : minuscules, sans accents, tirets simples.
M.normaliser_titre = (texte) ->
  return caracteres_nettoyes(texte, true)

-- Nom sûr depuis une valeur d'option (id, clavis…) : casse conservée,
-- comme le générateur du modele ; « sans-nom » si rien ne reste.
M.base_sure = (texte) ->
  base = caracteres_nettoyes(texte, false)
  return base == "" and "sans-nom" or base

-- Recherche des divisions ---------------------------------------------------

sauter_espaces = (texte, i) ->
  while i <= #texte and texte\sub(i, i)\match("%s") 
    i = i + 1
  return i

nom_commande = (texte, i) ->
  j = i + 1
  while j <= #texte and texte\sub(j, j)\match("[%w:_%-]") 
    j = j + 1
  if j == i + 1 
    return nil, i + 1
  return texte\sub(i + 1, j - 1), j

lire_options = (texte, i) ->
  i = sauter_espaces(texte, i)
  if texte\sub(i, i) != "[" 
    return nil, i
  j = inclusions.fermer_options(texte, i + 1)
  if not j 
    return nil, nil
  return texte\sub(i + 1, j - 1), j + 1

titres_sans_commentaires = (texte) ->
  morceaux = {}
  en_bloc = false
  for ligne in (texte .. "\n")\gmatch("(.-)\n") 
    local code
    code, _, en_bloc = inclusions.decouper_ligne(ligne, en_bloc)
    morceaux[#morceaux + 1] = code
  return table.concat(morceaux, " ")

lire_division = (texte, i, niveau) ->
  options, suivant = lire_options(texte, i)
  if not suivant 
    return nil
  suivant = sauter_espaces(texte, suivant)
  titre, fin = inclusions.argument_accolades(texte, suivant)
  if not fin 
    return nil
  local clef
  if niveau.option and options 
    clef = inclusions.option(options, niveau.option)
    if clef == "" 
      clef = nil
  return { titre: titres_sans_commentaires(titre), clef: clef, options: options,
  }

lire_environnement = (texte, i) ->
  _, suivant = lire_options(texte, i)
  if not suivant 
    return nil
  suivant = sauter_espaces(texte, suivant)
  nom = inclusions.argument_accolades(texte, suivant)
  if not nom 
    return nil
  return nom\match("^%s*(.-)%s*$")

fin_bloc_brut = (texte, i) ->
  depart = i
  while true 
    s = texte\find("\\end", depart, true)
    if not s 
      return nil
    nom, suivant = nom_commande(texte, s)
    if nom == "end" 
      _, apres = lire_options(texte, suivant)
      if apres 
        apres = sauter_espaces(texte, apres)
        contenu, fin = inclusions.argument_accolades(texte, apres)
        if fin and contenu and contenu\match("^%s*(.-)%s*$") == "raw" 
          return fin + 1
    depart = s + 4

-- Divisions de premier plan d'un texte : { debut, commande, rang, titre,
-- clef } dans l'ordre du texte ; « debut » est l'octet de la barre
-- oblique inverse. Rend aussi les positions des commandes de clôture
-- (index, tabula…) vues au premier plan. Balayage en sautant aux
-- prochains caractères spéciaux.
M.divisions = (texte, niveaux, clotures) ->
  niveaux = niveaux or M.NIVEAUX
  par_commande = {}
  for rang, niveau in ipairs(niveaux) 
    par_commande[niveau.commande] = { rang: rang, option: niveau.option }
  r = {}
  fermetures = {}
  profondeur = 0
  pile = {}
  en_commentaire = false
  en_bloc = false
  brut = false
  i = 1
  n = #texte
  while i <= n 
    if brut 
      suite = fin_bloc_brut(texte, i)
      if not suite 
        break
      i = suite
      brut = false
    elseif en_bloc 
      fin = texte\find("%}", i, true)
      if not fin 
        break
      i = fin + 2
      en_bloc = false
    elseif en_commentaire 
      fin = texte\find("\n", i, true)
      if not fin 
        break
      i = fin + 1
      en_commentaire = false
    else
      -- Sauter le texte ordinaire jusqu'au prochain caractère spécial.
      s = texte\find("[\\%%{}]", i)
      if not s 
        break
      i = s
      c = texte\sub(i, i)
      if c == "%" 
        if texte\sub(i + 1, i + 1) == "{" 
          en_bloc = true
          i = i + 2
        else
          en_commentaire = true
          i = i + 1
      elseif c == "\\" 
        nom, suivant = nom_commande(texte, i)
        if not nom 
          i = i + 2
        elseif profondeur == 0 and #pile == 0 and par_commande[nom] 
          division = lire_division(texte, suivant, par_commande[nom])
          if division 
            r[#r + 1] = { debut: i, commande: nom, rang: par_commande[nom].rang, titre: division.titre, clef: division.clef,
            }
          i = suivant
        elseif profondeur == 0 and #pile == 0 and clotures and clotures[nom] 
          fermetures[#fermetures + 1] = i
          _, apres_opts = lire_options(texte, suivant)
          if apres_opts == nil 
            apres_opts = suivant
          apres_opts = sauter_espaces(texte, apres_opts)
          _, fin_arg = inclusions.argument_accolades(texte, apres_opts)
          if fin_arg 
            i = fin_arg + 1
          else
            i = apres_opts
        elseif profondeur == 0 and nom == "begin" 
          environnement = lire_environnement(texte, suivant)
          if environnement == "raw" 
            brut = true
          elseif environnement and environnement != "document" 
            pile[#pile + 1] = environnement
          i = suivant
        elseif profondeur == 0 and nom == "end" 
          environnement = lire_environnement(texte, suivant)
          if environnement and environnement != "document" 
            for rang = #pile, 1, -1 
              if pile[rang] == environnement 
                for _ = rang, #pile 
                  pile[#pile] = nil
                break
          i = suivant
        else
          i = suivant
      elseif c == "{" 
        profondeur = profondeur + 1
        i = i + 1
      elseif c == "}" 
        if profondeur > 0 
          profondeur = profondeur - 1
        i = i + 1
      else
        i = i + 1
  return r, fermetures

prefixe_vide_de_code = (texte) ->
  morceaux = {}
  en_bloc = false
  for ligne in (texte .. "\n")\gmatch("(.-)\n") 
    local code
    code, _, en_bloc = inclusions.decouper_ligne(ligne, en_bloc)
    morceaux[#morceaux + 1] = code
  return table.concat(morceaux)\match("^%s*$") != nil

-- La première division est le titre propre du fichier quand elle est au
-- tout début (aucun code avant, hors préambule et \begin{document}) et
-- qu'aucune division de rang égal ou supérieur (même niveau ou plus haut
-- dans la hiérarchie) ne la suit.
titre_propre = (divisions, texte) ->
  d1 = divisions[1]
  if not d1 
    return false
  prefix = (texte or "")\sub(1, d1.debut - 1)
  -- ignorer le préambule et \begin{document}
  pos = 1
  local dernier
  while true 
    s = prefix\find("\\begin", pos, true)
    if not s 
      break
    reste = prefix\sub(s)
    if reste\match("^\\begin%s*%b[]%s*{document}") or reste\match("^\\begin%s*{document}") 
      nl = prefix\find("\n", s, true)
      dernier = nl and (nl + 1) or (#prefix + 1)
    pos = s + 1
  if dernier 
    prefix = prefix\sub(dernier)
  if not prefixe_vide_de_code(prefix) 
    return false
  for i = 2, #divisions 
    if divisions[i].rang <= d1.rang 
      return false
  return true

divisions_utiles = (texte, niveaux, clotures) ->
  divisions, fermetures = M.divisions(texte, niveaux, clotures)
  debut = 1
  if titre_propre(divisions, texte) 
    debut = 2
  return divisions, debut, fermetures

debut_fin_document = (texte) ->
  position = 1
  en_bloc = false
  while position <= #texte 
    fin = texte\find("\n", position, true)
    ligne = fin and texte\sub(position, fin - 1) or texte\sub(position)
    local code
    code, _, en_bloc = inclusions.decouper_ligne(ligne, en_bloc)
    if code\match("^%s*\\end%s*%b[]%s*{document}") or code\match("^%s*\\end%s*{document}")
      return position
    if not fin 
      break
    position = fin + 1
  return nil


-- Arbre et génération -------------------------------------------------------

terminaison_de = (texte) ->
  fin = texte\find("\n", 1, true)
  if fin and fin > 1 and texte\sub(fin - 1, fin - 1) == "\r" 
    return "\r\n"
  return "\n"

commentaire_titre = (titre, repli) ->
  texte = tostring(titre or "")\gsub("[\r\n]+", " ")\match("^%s*(.-)%s*$") or ""
  if texte == "" 
    texte = repli or ""
  return texte

dossier_enfants = (chemin) ->
  dossier, radical = chemin\match("^(.*)/([^/]+)$")
  radical = (radical or chemin)\gsub("%.sil$", "")
  if not dossier 
    return "partes"
  return dossier .. "/" .. radical

allouer = (dossier, base, etat) ->
  base = M.base_sure(base)
  n = 1
  while true 
    nom = n == 1 and base or (base .. "-" .. n)
    chemin = dossier .. "/" .. nom .. ".sil"
    if not etat.pris[chemin] and not (etat.existe and etat.existe(chemin)) 
      etat.pris[chemin] = true
      return chemin, nom
    n = n + 1
    if n > 10000 
      error("répartition : aucun nom de fichier libre dans " .. dossier, 0)

noeud_info = (noeud) ->
  if noeud.virtuel 
    return { virtuel: true, titre: noeud.titre, nom: noeud.nom }
  return { commande: noeud.commande, rang: noeud.rang, titre: noeud.titre, clef: noeud.clef,
  }

construire_arbre = (texte, divisions, debut_index, proprietaire, regroupement, fermetures) ->
  root = { debut: 1, fin: #texte, rang: 0, enfants: {}, commande: proprietaire and proprietaire.commande or nil, titre: proprietaire and proprietaire.titre or nil, clef: proprietaire and proprietaire.clef or nil,
  }
  -- Si la première division est le titre propre du fichier, on garde
  -- tout le corps (dont le préambule local et ce titre) et on ne découpe
  -- que les divisions plus basses qu'elle contient.
  if proprietaire and debut_index > 1 
    root.rang = divisions[1].rang

  borne_fermeture = (debut, fin) ->
    for _, pos in ipairs(fermetures or {}) 
      if pos > debut and pos <= fin 
        return pos - 1
    return fin

  -- Liste plate avec bornes absolues.
  plats = {}
  for i = debut_index, #divisions 
    d = divisions[i]
    fin = root.fin
    for j = i + 1, #divisions 
      if divisions[j].rang <= d.rang 
        fin = divisions[j].debut - 1
        break
    fin = borne_fermeture(d.debut, fin)
    plats[#plats + 1] = { debut: d.debut, fin: fin, rang: d.rang, commande: d.commande, titre: d.titre, clef: d.clef, enfants: {},
    }

  pile = { root }
  rang_pile = (noeud) ->
    if noeud == root 
      return -1
    return noeud.virtuel and (noeud.rang * 2 - 1) or (noeud.rang * 2)

  for _, noeud in ipairs(plats) 
    while #pile > 1 and rang_pile(pile[#pile]) >= noeud.rang * 2 
      pile[#pile] = nil
    parent = pile[#pile]
    groupe = nil
    garde_groupe = false
    if parent.virtuel 
      grand_parent = parent.parent
      demande = regroupement and regroupement(noeud_info(noeud), noeud_info(grand_parent)) or nil
      titre_demande = demande and (type(demande) == "string" and demande or demande.titre) or nil
      nom_demande = demande and type(demande) == "table" and demande.nom or nil
      if titre_demande == parent.titre and nom_demande == parent.nom 
        garde_groupe = true
      else
        pile[#pile] = nil
        parent = grand_parent
        groupe = demande
    elseif regroupement 
      groupe = regroupement(noeud_info(noeud), noeud_info(parent))
    if groupe and not garde_groupe 
      titre = type(groupe) == "string" and groupe or groupe.titre
      nom = type(groupe) == "table" and groupe.nom or nil
      dernier = parent.enfants[#parent.enfants]
      if dernier and dernier.virtuel and dernier.titre == titre and dernier.nom == nom 
        if pile[#pile] != dernier 
          pile[#pile + 1] = dernier
        parent = dernier
      else
        virtuel = { virtuel: true, titre: titre, nom: nom, rang: noeud.rang, debut: noeud.debut, fin: noeud.fin, parent: parent, enfants: {},
        }
        parent.enfants[#parent.enfants + 1] = virtuel
        pile[#pile + 1] = virtuel
        parent = virtuel
    if parent.virtuel 
      parent.fin = noeud.fin
    noeud.parent = parent
    parent.enfants[#parent.enfants + 1] = noeud
    pile[#pile + 1] = noeud
  return root

corps_et_suffixe = (texte) ->
  corps, suffixe = texte or "", ""
  if inclusions.est_document(texte) 
    debut_fin = debut_fin_document(texte)
    if debut_fin 
      corps = texte\sub(1, debut_fin - 1)
      suffixe = texte\sub(debut_fin)
  return corps, suffixe

preparer = (texte, niveaux, options) ->
  options = options or {}
  niveaux = niveaux or M.NIVEAUX
  corps, suffixe = corps_et_suffixe(texte)
  clotures = nil
  if inclusions.est_document(texte) 
    clotures = M.CLOTURES
  divisions, debut_index, fermetures = divisions_utiles(corps, niveaux, clotures)
  proprietaire = nil
  if debut_index > 1 
    d1 = divisions[1]
    proprietaire = { commande: d1.commande, rang: d1.rang, titre: d1.titre, clef: d1.clef }
  root = construire_arbre(corps, divisions, debut_index, proprietaire, options.regroupement, fermetures)
  root.racine = true
  n = 0
  for _, enfant in ipairs(root.enfants) 
    if not enfant.virtuel 
      n = n + 1
  return { root: root, nombre: n, total: #divisions, corps: corps, suffixe: suffixe, niveaux: niveaux }

-- Nombre de divisions du premier niveau utile (au moins 2), ou nil.
-- Même règle que la répartition (racine préparée).
M.compter = (texte, niveaux) ->
  p = preparer(texte, niveaux)
  if p.nombre >= 2 
    return p.nombre, p.total
  return nil, p.total

generer = (noeud, texte, chemin_courant, etat) ->
  if not noeud.racine and noeud.rang > 0 
    niveau = etat.niveaux[noeud.rang]
    if not (noeud.virtuel or (niveau and niveau.decouper_enfants)) 
      return texte\sub(noeud.debut, noeud.fin)
  dossier = dossier_enfants(chemin_courant)
  morceaux = {}
  position = noeud.debut
  for _, enfant in ipairs(noeud.enfants) 
    morceaux[#morceaux + 1] = texte\sub(position, enfant.debut - 1)
    local base
    if enfant.virtuel 
      base = enfant.nom or M.normaliser_titre(enfant.titre)
    elseif enfant.clef 
      base = enfant.clef
    else
      base = M.normaliser_titre(enfant.titre)
    chemin, nom = allouer(dossier, base, etat)
    local contenu
    if enfant.virtuel 
      corps = generer(enfant, texte, chemin, etat)
      ligne = "% " .. commentaire_titre(enfant.titre, chemin)
      etat.ajouts[#etat.ajouts + 1] = ligne
      contenu = ligne .. terminaison_de(texte) .. corps
    else
      contenu = generer(enfant, texte, chemin, etat)
    etat.fichiers[#etat.fichiers + 1] = { chemin: chemin, contenu: contenu }
    morceaux[#morceaux + 1] = "\\include[src=" .. chemin .. "]% "       .. commentaire_titre(enfant.titre, nom) .. terminaison_de(texte)
    position = enfant.fin + 1
  morceaux[#morceaux + 1] = texte\sub(position, noeud.fin)
  return table.concat(morceaux)


-- Répartit « texte » (contenu du fichier « chemin_source », relatif au
-- dossier du document). « options » : niveaux (défaut M.NIVEAUX),
-- regroupement (fonction division, parent -> titre ou { titre, nom } ou
-- nil), existe (fonction chemin -> booléen : chemins déjà pris sur le
-- disque). Rend { maitre, fichiers: { { chemin, contenu } }, ajouts: -- { lignes ajoutées }, divisions: nombre } ou nil et un message.
M.repartir = (texte, chemin_source, options) ->
  options = options or {}
  texte = texte or ""
  p = preparer(texte, options.niveaux or M.NIVEAUX, options)
  if p.nombre < 2 
    return nil, "Ce fichier ne contient pas au moins deux divisions du même "       .. "niveau : il n’y a rien à répartir."
  etat = { fichiers: {}, ajouts: {}, pris: {}, existe: options.existe, niveaux: p.niveaux }
  maitre = generer(p.root, p.corps, chemin_source, etat) .. p.suffixe
  return { maitre: maitre, fichiers: etat.fichiers, ajouts: etat.ajouts, divisions: p.nombre,
  }

-- Contrôle : en remplaçant récursivement chaque \include par son fichier,
-- on retrouve les lignes non vides de l'original, sauf les lignes
-- ajoutées (« ajouts » : commentaires des fragments de regroupement).
M.verifier = (original, maitre, fichiers, ajouts) ->
  par_chemin = {}
  for _, fichier in ipairs(fichiers or {}) 
    par_chemin[fichier.chemin] = fichier.contenu
  source_include = (code) ->
    options = code\match("^%s*\\include%s*%[(.-)%]%s*$")
    if not options 
      return nil
    return inclusions.option(options, "src")
  local etendre
  etendre = (texte, vus, sortie) ->
    position = 1
    en_bloc = false
    while position <= #texte 
      fin = texte\find("\n", position, true)
      local ligne
      if fin 
        ligne = texte\sub(position, fin - 1)
        position = fin + 1
      else
        ligne = texte\sub(position)
        position = #texte + 1
      if ligne\sub(-1) == "\r" 
        ligne = ligne\sub(1, -2)
      local code
      code, _, en_bloc = inclusions.decouper_ligne(ligne, en_bloc)
      src = source_include(code)
      if src and par_chemin[src] and not vus[src] 
        vus[src] = true
        etendre(par_chemin[src], vus, sortie)
        vus[src] = nil
      else
        sortie[#sortie + 1] = ligne
  lignes_non_vides = (texte) ->
    r = {}
    for ligne in (texte .. "\n")\gmatch("(.-)\n") 
      if ligne\sub(-1) == "\r" 
        ligne = ligne\sub(1, -2)
      if ligne\match("%S") 
        r[#r + 1] = ligne
    return r
  attendu = lignes_non_vides(original)
  etendu = {}
  etendre(maitre, {}, etendu)
  restants = {}
  for _, ligne in ipairs(ajouts or {}) 
    restants[ligne] = (restants[ligne] or 0) + 1
  obtenu = {}
  for _, ligne in ipairs(etendu) 
    if ligne\match("%S") 
      if restants[ligne] and restants[ligne] > 0 
        restants[ligne] = restants[ligne] - 1
      else
        obtenu[#obtenu + 1] = ligne
  borne = math.max(#attendu, #obtenu)
  for rang = 1, borne 
    if attendu[rang] != obtenu[rang] 
      extrait = (ligne) ->
        if not ligne 
          return "(fin du texte)"
        ligne = ligne\gsub("^%s*(.-)%s*$", "%1")
        if #ligne > 120 
          ligne = ligne\sub(1, 120) .. "…"
        return "« " .. ligne .. " »"
      return false, "ligne " .. rang .. " : attendu "         .. extrait(attendu[rang]) .. ", obtenu " .. extrait(obtenu[rang])
  return true

return M
