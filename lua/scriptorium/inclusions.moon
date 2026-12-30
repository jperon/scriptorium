-- Inclusions d'un document SILE découpé en maître et fragments.
--
-- Module pur : le contenu des fichiers est fourni par une fonction de lecture
-- reçue en argument ; seul chemin_valide touche au système (par unix.realpath,
-- remplaçable par un résolveur fourni). Les chemins d'inclusion sont toujours
-- relatifs au dossier du maître.

M = {}

-- Sépare une ligne en code et commentaire, en tenant compte des commentaires
-- de bloc « %{ … %} » ouverts sur les lignes précédentes (etat_bloc) et des
-- « % » échappés. Rend le code, le commentaire de fin de ligne éventuel et
-- l'état de bloc pour la ligne suivante.
decouper_ligne = (ligne, en_bloc) ->
  code = {}
  n = #ligne
  i = 1
  local commentaire
  while i <= n
    if en_bloc
      fin = ligne\find("%}", i, true)
      if not fin
        i = n + 1
      else
        en_bloc = false
        i = fin + 2
    else
      p = ligne\find("%", i, true)
      if not p
        code[#code + 1] = ligne\sub(i)
        break
      nbs = 0
      j = p - 1
      while j >= 1 and ligne\sub(j, j) == "\\"
        nbs = nbs + 1
        j = j - 1
      if nbs % 2 == 1
        code[#code + 1] = ligne\sub(i, p)
        i = p + 1
      elseif ligne\sub(p + 1, p + 1) == "{"
        code[#code + 1] = ligne\sub(i, p - 1)
        en_bloc = true
        i = p + 2
      else
        code[#code + 1] = ligne\sub(i, p - 1)
        commentaire = ligne\sub(p + 1)
        i = n + 1
  return table.concat(code), commentaire, en_bloc

sans_commentaire = (ligne) ->
  code, commentaire = decouper_ligne(ligne, false)
  return code, commentaire

-- Position du « ] » qui ferme les options ouvertes à « debut », hors
-- guillemets ; nil s'il manque.
fermer_options = (texte, debut) ->
  quote = nil
  i = debut
  while i <= #texte
    c = texte\sub(i, i)
    if quote
      if c == "\\"
        i = i + 1
      elseif c == quote
        quote = nil
    elseif c == '"' or c == "'"
      quote = c
    elseif c == "]"
      return i
    i = i + 1

-- Découpe les options d'une commande sur les virgules hors guillemets et
-- accolades.
champs_options = (texte) ->
  champs = {}
  debut, quote, profondeur = 1, nil, 0
  i = 1
  while i <= #texte
    c = texte\sub(i, i)
    if quote
      if c == "\\"
        i = i + 1
      elseif c == quote
        quote = nil
    elseif c == '"' or c == "'"
      quote = c
    elseif c == "{"
      profondeur = profondeur + 1
    elseif c == "}" and profondeur > 0
      profondeur = profondeur - 1
    elseif c == "," and profondeur == 0
      champs[#champs + 1] = texte\sub(debut, i - 1)
      debut = i + 1
    i = i + 1
  champs[#champs + 1] = texte\sub(debut)
  return champs

nettoyer_valeur = (valeur) ->
  valeur = valeur\match("^%s*(.-)%s*$")
  debut, fin = valeur\sub(1, 1), valeur\sub(-1)
  if #valeur >= 2 and (debut == '"' or debut == "'") and fin == debut
    valeur = valeur\sub(2, -2)
  elseif #valeur >= 2 and debut == "{" and fin == "}"
    valeur = valeur\sub(2, -2)
  return valeur

option = (options, nom) ->
  for _, champ in ipairs(champs_options(options))
    cle, valeur = champ\match("^%s*([%w_%-]+)%s*=%s*(.-)%s*$")
    if cle == nom
      return nettoyer_valeur(valeur)

-- Options simples d'un \include : « src=… » seul ou parmi d'autres champs,
-- sans guillemets ni accolades. Évite le découpage caractère par caractère du
-- cas courant sans changer le résultat du cas général.
src_options = (code, i) ->
  fermant = code\find("]", i + 1, true)
  if fermant
    options = code\sub(i + 1, fermant - 1)
    if not options\find('"', 1, true) and not options\find("'", 1, true) and
      not options\find("{", 1, true) and not options\find("}", 1, true)
      src = options\match("^%s*src%s*=%s*([^,;%s]+)") or
        options\match("[,;]%s*src%s*=%s*([^,;%s]+)")
      if src == ""
        src = nil
      return src, options, fermant
  j = fermer_options(code, i + 1)
  if not j
    return nil
  options = code\sub(i + 1, j - 1)
  src = option(options, "src")
  if src == ""
    src = nil
  return src, options, j

-- Liste ordonnée des \include d'un texte : { chemin, src, titre, ligne,
-- options }. Les \include en commentaire sont ignorés ; src peut être entre
-- guillemets et d'autres options peuvent l'entourer. Le titre est le
-- commentaire de fin de ligne, sans le « % » ni les espaces de bord.
M.lister = (texte) ->
  r = {}
  texte = texte or ""
  n = #texte
  pos = 1
  numero = 0
  en_bloc = false
  while pos <= n
    fin = texte\find("\n", pos, true)
    local ligne
    if fin
      ligne = texte\sub(pos, fin - 1)
      pos = fin + 1
    else
      ligne = texte\sub(pos)
      pos = n + 1
    if ligne\sub(-1) == "\r"
      ligne = ligne\sub(1, -2)
    numero = numero + 1
    local code, commentaire
    -- Ligne ordinaire (ni \include ni bloc %{ à ouvrir) : inutile de la
    -- découper caractère par caractère, le gros des fragments est ainsi.
    if not en_bloc and not ligne\find("\\include", 1, true) and
      not ligne\find("%{", 1, true)
      code = nil
    else
      code, commentaire, en_bloc = decouper_ligne(ligne, en_bloc)
    if code
      titre = commentaire and commentaire\match("^%s*(.-)%s*$")
      if titre == ""
        titre = nil
      depart = 1
      while true
        s, e = code\find("\\include", depart, true)
        if not s
          break
        avant = s > 1 and code\sub(s - 1, s - 1) == "\\"
        apres = code\sub(e + 1, e + 1)
        traite = false
        if not avant and not apres\match("%a")
          i = e + 1
          while code\sub(i, i)\match("%s")
            i = i + 1
          if code\sub(i, i) == "["
            src, options, j = src_options(code, i)
            if j
              if src
                r[#r + 1] = { chemin: src, src: src, titre: titre, ligne: numero,
                  options: options }
              depart = j + 1
              traite = true
        if not traite
          depart = e + 1
  return r

explorer = (analyse, vus, en_cours, inspecter, chemin, parent, ligne) ->
  if en_cours[chemin]
    analyse.cycles[#analyse.cycles + 1] = { chemin: chemin, depuis: parent,
      fichier: parent, ligne: ligne }
    return
  if vus[chemin]
    return
  liste = inspecter(chemin)
  if liste == nil
    analyse.manquants[#analyse.manquants + 1] = { chemin: chemin, depuis: parent,
      fichier: parent, ligne: ligne }
    return
  vus[chemin] = true
  en_cours[chemin] = true
  analyse.present[chemin] = true
  analyse.ordre[#analyse.ordre + 1] = chemin
  analyse.inclusions[chemin] = liste
  for _, inc in ipairs(liste)
    explorer(analyse, vus, en_cours, inspecter, inc.chemin, chemin, inc.ligne)
  en_cours[chemin] = nil

-- Parcourt les fichiers atteints en appelant inspecter(chemin). inspecter rend
-- la liste des inclusions du fichier, ou nil s'il est absent. Chaque fichier
-- existant n'est visité qu'une fois ; les cycles et les fichiers manquants
-- sont consignés avec le fichier et la ligne qui les incluent.
M.parcourir_inspecte = (depart, inspecter) ->
  analyse = { ordre: {}, inclusions: {}, present: {},
    manquants: {}, cycles: {} }
  explorer(analyse, {}, {}, inspecter, depart, nil, nil)
  return analyse

-- Même parcours, en lisant les fichiers par lire(chemin) -> texte ou nil.
M.parcourir = (depart, lire) ->
  return M.parcourir_inspecte(depart, (chemin) ->
    contenu = lire(chemin)
    if contenu == nil
      return nil
    return M.lister(contenu)
  )

hacher_defaut = (texte) ->
  if not (EncodeHex and Sha256)
    error("inclusions : fonction de hachage requise")
  return EncodeHex(Sha256(texte))

-- Empreinte d'un seul fichier : son SHA-256, ou celle du préambule du maître,
-- du fichier et des GABC cités par ses \cantus réunis.
M.combiner_fichier = (rel, sha, hacher, preambule, gabc, hashs) ->
  hacher = hacher or hacher_defaut
  if preambule == nil and (not gabc or #gabc == 0)
    return sha
  morceaux = {}
  if preambule != nil
    morceaux[#morceaux + 1] = "preambule\t" .. hacher(preambule) .. "\n"
  morceaux[#morceaux + 1] = "fichier\t" .. rel .. "\t" .. sha .. "\n"
  for _, source in ipairs(gabc or {})
    morceaux[#morceaux + 1] = "gabc\t" .. source .. "\t" ..
      ((hashs and hashs[source]) or "") .. "\n"
  return hacher(table.concat(morceaux))

-- Empreinte d'un parcours : sans inclusion atteinte, celle de l'unique fichier
-- (même valeur qu'un sha256 de son contenu) ; sinon celle de la liste des
-- fichiers, des GABC cités, des manquants et des cycles.
M.combiner = (analyse, hashs, hacher, preambule) ->
  hacher = hacher or hacher_defaut
  gabc = analyse.gabc or {}
  if #analyse.ordre == 1 and #analyse.manquants == 0 and #analyse.cycles == 0 and
    hashs[analyse.ordre[1]]
    return M.combiner_fichier(analyse.ordre[1], hashs[analyse.ordre[1]], hacher,
      preambule, gabc, hashs)
  morceaux = {}
  if preambule != nil
    morceaux[#morceaux + 1] = "preambule\t" .. hacher(preambule) .. "\n"
  for _, chemin in ipairs(analyse.ordre)
    morceaux[#morceaux + 1] = "fichier\t" .. chemin .. "\t" ..
      (hashs[chemin] or "") .. "\n"
  for _, source in ipairs(gabc)
    morceaux[#morceaux + 1] = "gabc\t" .. source .. "\t" ..
      (hashs[source] or "") .. "\n"
  for _, m in ipairs(analyse.manquants)
    morceaux[#morceaux + 1] = "manquant\t" .. m.chemin .. "\t" ..
      (m.depuis or "") .. "\t" .. tostring(m.ligne or 0) .. "\n"
  for _, c in ipairs(analyse.cycles)
    morceaux[#morceaux + 1] = "cycle\t" .. c.chemin .. "\t" ..
      (c.depuis or "") .. "\t" .. tostring(c.ligne or 0) .. "\n"
  return hacher(table.concat(morceaux))

-- Ajoute à une analyse la liste ordonnée (sans doublon) des GABC cités par
-- les \cantus des fichiers visités ; sources_de(chemin) rend les sources de
-- ce fichier (nil s'il est absent).
M.ajouter_gabc = (analyse, sources_de) ->
  vus, gabc = {}, {}
  for _, chemin in ipairs(analyse.ordre)
    sources = sources_de(chemin)
    if sources
      for _, source in ipairs(sources)
        if not vus[source]
          vus[source] = true
          gabc[#gabc + 1] = source
  analyse.gabc = gabc
  return gabc

-- Empreinte du fichier de départ et de tous ses fragments atteints. Avec
-- « preambule », l'empreinte d'une partie couvre aussi le préambule du maître :
-- un changement de profil ou de paquet du maître la rend périmée, sans qu'une
-- modification de son corps ne change rien pour la partie. Les GABC cités par
-- les \cantus comptent aussi.
M.empreinte = (depart, lire, hacher, preambule) ->
  hacher = hacher or hacher_defaut
  contenus = {}
  analyse = M.parcourir(depart, (chemin) ->
    contenu = lire(chemin)
    if contenu == nil
      return nil
    contenus[chemin] = contenu
    return contenu
  )
  hashs = {}
  for _, chemin in ipairs(analyse.ordre)
    hashs[chemin] = hacher(contenus[chemin])
  gabc = M.ajouter_gabc(analyse, (chemin) ->
    return M.sources_cantus(contenus[chemin])
  )
  for _, source in ipairs(gabc)
    contenu = lire(source)
    if contenu != nil
      hashs[source] = hacher(contenu)
  return M.combiner(analyse, hashs, hacher, preambule)

-- Découpe un texte en lignes, en gardant le saut de ligne d'origine.
lignes_de = (texte) ->
  r = {}
  pos = 1
  n = #texte
  while pos <= n
    fin = texte\find("\n", pos, true)
    local ligne, brut
    if fin
      ligne = texte\sub(pos, fin - 1)
      brut = texte\sub(pos, fin)
      pos = fin + 1
    else
      ligne = texte\sub(pos)
      brut = ligne
      pos = n + 1
    r[#r + 1] = { texte: (ligne\gsub("\r$", "")), brut: brut }
  return r

est_begin_document = (code) ->
  return code\match("^%s*\\begin%s*%b[]%s*{document}") != nil or
    code\match("^%s*\\begin%s*{document}") != nil

commande = (code) ->
  return code\match("^%s*\\([%a]+)")

-- Lignes d'un texte avec leur code hors commentaires (blocs compris).
lignes_decodees = (texte) ->
  ls = lignes_de(texte or "")
  en_bloc = false
  for _, l in ipairs(ls)
    local code, commentaire
    code, commentaire, en_bloc = decouper_ligne(l.texte, en_bloc)
    l.code, l.commentaire = code, commentaire
  return ls

-- Dit si un texte est un document maître (il contient \begin{document} hors
-- commentaire), par opposition à un fragment.
M.est_document = (texte) ->
  for _, l in ipairs(lignes_decodees(texte))
    if est_begin_document(l.code)
      return true
  return false

-- Préambule d'un maître : du début jusqu'au dernier \use (ou réglage de
-- préambule) qui précède le contenu réel. Les \use, \script, \set,
-- \nofolios, \neverindent, \define, \lua, \raw et un \font sans texte
-- entre accolades sont des réglages ; \font{...} ou \font[...]{...}
-- porte du contenu. À défaut de \use, jusqu'au \begin{document}.
M.preamble = (texte) ->
  ls = lignes_decodees(texte)
  local dernier_use
  local debut_contenu
  reglage = (cmd, code) ->
    if cmd == "use" or cmd == "script" or cmd == "nofolios" or
      cmd == "neverindent" or cmd == "set" or
      cmd == "define" or cmd == "lua" or cmd == "raw"
      return true
    if cmd == "font"
      return not (code\match("^%s*\\font%s*%b[]%s*{") or code\match("^%s*\\font%s*{"))
    return false
  for i, l in ipairs(ls)
    code = l.code
    if not code\match("^%s*$") and not est_begin_document(l.code)
      cmd = commande(code)
      if cmd == "use"
        dernier_use = i
      elseif not reglage(cmd, code)
        debut_contenu = i
        break
  limite = debut_contenu and (debut_contenu - 1) or #ls
  fin = limite
  if dernier_use
    fin = dernier_use
    if limite > fin
      fin = limite
  elseif not debut_contenu
    for i = 1, #ls
      if est_begin_document(ls[i].code)
        fin = i
  morceaux = {}
  for i = 1, fin
    morceaux[#morceaux + 1] = ls[i].brut
  return table.concat(morceaux)

extraire_genre_titre = (commentaire) ->
  genre, titre = nil, nil
  if commentaire
    brut = commentaire\match("^%s*(.-)%s*$")
    if brut != ""
      g, t = brut\match("^(.-)%s*:%s*(.+)$")
      if g and g != ""
        genre, titre = g, t
      else
        genre = brut
  return genre, titre

id_de_source = (source) ->
  radical = source\match("([^/]+)%.gabc$") or source\match("([^/]+)$") or source
  return radical\match("^([^-]+)%-%d+$") or radical

-- Liste des \cantus d'un texte : { id, genre, titre, ligne, source }.
-- Le commentaire de fin de ligne est « Genre : Titre » ou seulement « Genre ».
-- L'identifiant suit la règle du paquet scriptorium : radical du fichier .gabc,
-- sans le suffixe « -<n> » d'une occurrence.
M.cantus = (texte) ->
  r = {}
  texte = texte or ""
  n = #texte
  pos = 1
  numero = 0
  en_bloc = false
  while pos <= n
    fin = texte\find("\n", pos, true)
    local ligne
    if fin
      ligne = texte\sub(pos, fin - 1)
      pos = fin + 1
    else
      ligne = texte\sub(pos)
      pos = n + 1
    if ligne\sub(-1) == "\r"
      ligne = ligne\sub(1, -2)
    numero = numero + 1
    local code, commentaire
    if not en_bloc and not ligne\find("\\cantus", 1, true) and
      not ligne\find("%{", 1, true)
      code = nil
    else
      code, commentaire, en_bloc = decouper_ligne(ligne, en_bloc)
    if code and code\find("\\cantus", 1, true)
      genre, titre = extraire_genre_titre(commentaire)
      depart = 1
      while true
        s, e = code\find("\\cantus", depart, true)
        if not s
          break
        avant = s > 1 and code\sub(s - 1, s - 1) == "\\"
        apres = code\sub(e + 1, e + 1)
        traite = false
        if not avant and not apres\match("%a")
          i = e + 1
          while code\sub(i, i)\match("%s")
            i = i + 1
          if code\sub(i, i) == "["
            j = fermer_options(code, i + 1)
            if j
              i = j + 1
              while code\sub(i, i)\match("%s")
                i = i + 1
              traite = true
          else
            traite = true
          if traite and code\sub(i, i) == "{"
            j = code\find("}", i + 1, true)
            if j
              source = code\sub(i + 1, j - 1)\match("^%s*(.-)%s*$")
              if source != ""
                id = id_de_source(source)
                r[#r + 1] = { id: id, genre: genre, titre: titre, ligne: numero,
                  source: source }
              depart = j + 1
            else
              depart = e + 1
          else
            depart = e + 1
        else
          depart = e + 1
  return r

-- Argument entre accolades équilibrées ouvertes en « debut » (position du
-- « { ») dans un code déjà privé de ses commentaires : rend le texte brut
-- entre les accolades et la position du « } » fermant, ou nil si le « { »
-- est absent ou jamais fermé. Les accolades échappées ne comptent pas.
argument_accolades = (code, debut) ->
  if code\sub(debut, debut) != "{"
    return nil
  profondeur = 1
  j = debut + 1
  while j <= #code
    c = code\sub(j, j)
    if c == "\\"
      j = j + 2
    elseif c == "{"
      profondeur = profondeur + 1
      j = j + 1
    elseif c == "}"
      profondeur = profondeur - 1
      if profondeur == 0
        return code\sub(debut + 1, j - 1), j
      j = j + 1
    else
      j = j + 1
  return nil

-- Titre déclaré par un fichier de niveau : premier \sectio[…] ou \dies[…]
-- du code hors commentaires, accolades équilibrées. Un titre vide ou qui
-- contient une commande SILE (barre oblique inverse) est ignoré.
titre_et_commande = (texte) ->
  if not texte or texte == ""
    return nil
  morceaux = {}
  for _, l in ipairs(lignes_decodees(texte))
    morceaux[#morceaux + 1] = l.code
  code = table.concat(morceaux, "\n")
  pos = 1
  while true
    s = code\find("\\", pos, true)
    if not s
      return nil
    n = 0
    k = s - 1
    while k >= 1 and code\sub(k, k) == "\\"
      n = n + 1
      k = k - 1
    if n % 2 == 0
      nom = code\sub(s + 1)\match("^(%a+)")
      if nom == "sectio" or nom == "dies"
        i = s + #nom + 1
        while code\sub(i, i)\match("%s")
          i = i + 1
        if code\sub(i, i) == "["
          j = fermer_options(code, i + 1)
          if not j
            return nil, nom, nil, code
          i = j + 1
          while code\sub(i, i)\match("%s")
            i = i + 1
        if code\sub(i, i) != "{"
          return nil, nom, nil, code
        contenu, j = argument_accolades(code, i)
        if not j
          return nil, nom, nil, code
        titre = contenu\match("^%s*(.-)%s*$")
        if titre == "" or titre\find("\\", 1, true)
          return nil, nom, j, code
        return titre, nom, j, code
    pos = s + 1

titre_declare = (texte) ->
  titre = titre_et_commande(texte)
  return titre

-- Vrai si le fichier est un jour (son premier titre déclaré est un \dies).
M.est_jour = (texte) ->
  _, nom = titre_et_commande(texte)
  return nom == "dies"

-- Vrai si le texte est un jour (\dies) dont le titre n'est suivi d'aucun
-- contenu hors commentaires et lignes vides.
M.jour_sans_contenu = (texte) ->
  _, nom, fin, code = titre_et_commande(texte)
  if nom != "dies" or not fin or not code
    return false
  return code\sub(fin + 1)\match("^%s*$") != nil

-- Titre d'un niveau : titre déclaré par son fichier, sinon commentaire de
-- l'\include qui l'appelle, sinon nom court du fichier.
M.titre_niveau = (texte, commentaire, chemin) ->
  titre = titre_declare(texte)
  if titre
    return titre
  if commentaire
    c = commentaire\match("^%s*(.-)%s*$")
    if c != ""
      return c
  return chemin and M.nom_partie(chemin) or ""

-- Jours sans contenu d'un document depuis « depart » : liste de
-- { chemin, titre }. lire(chemin) rend le texte du fichier ou nil.
M.jours_sans_contenu = (depart, lire) ->
  contenus = {}
  analyse = M.parcourir_inspecte(depart, (rel) ->
    contenu = lire(rel)
    if contenu == nil
      return nil
    contenus[rel] = contenu
    return M.lister(contenu)
  )
  vides = {}
  for _, rel in ipairs(analyse.ordre)
    contenu = contenus[rel]
    if contenu and M.jour_sans_contenu(contenu)
      vides[#vides + 1] = {
        chemin: rel,
        titre: M.titre_niveau(contenu, nil, rel),
      }
  return vides

-- Titre lisible d'un \cantus : « Genre : Titre », à défaut genre, titre ou id.
M.titre_cantus = (piece, defaut) ->
  if piece.genre and piece.genre != "" and piece.titre and piece.titre != ""
    return piece.genre .. " : " .. piece.titre
  elseif piece.titre and piece.titre != ""
    return piece.titre
  elseif piece.genre and piece.genre != ""
    return piece.genre
  return defaut or piece.id or "Chant"

-- Chemins source des \cantus d'un texte, dans l'ordre, sans doublon.
citations_commandes = (texte, noms, accepter) ->
  r = {}
  chercher = {}
  for _, nom in ipairs(noms)
    chercher[nom] = true
  for _, l in ipairs(lignes_decodees(texte))
    code = l.code
    pos = 1
    while pos <= #code
      s = code\find("\\", pos, true)
      if not s
        break
      debut = s + 1
      fin = code\find("[^%a]", debut) or (#code + 1)
      nom = code\sub(debut, fin - 1)
      if chercher[nom]
        avant = s > 1 and code\sub(s - 1, s - 1) == "\\"
        apres = code\sub(fin, fin)
        i = fin
        while code\sub(i, i)\match("%s")
          i = i + 1
        options = ""
        if code\sub(i, i) == "["
          j = fermer_options(code, i + 1)
          if j
            options = code\sub(i + 1, j - 1)
            i = j + 1
            while code\sub(i, i)\match("%s")
              i = i + 1
        if not avant and not (apres or "")\match("%a") and code\sub(i, i) == "{"
          j = code\find("}", i + 1, true)
          if j
            source = code\sub(i + 1, j - 1)\match("^%s*(.-)%s*$")
            if source != "" and accepter(source, nom)
              r[#r + 1] = { source: source, commande: nom, options: options, ligne: l.numero }
            pos = j + 1
          else
            pos = fin
        else
          pos = fin
      else
        pos = (fin > debut) and fin or (s + 1)
  return r


M.sources_cantus = (texte) ->
  r, vus = {}, {}
  for _, piece in ipairs(M.cantus(texte or ""))
    source = piece.source
    if source and not vus[source]
      vus[source] = true
      r[#r + 1] = source
  for _, c in ipairs(citations_commandes(texte or "", { "gabcfile" }, (src) ->
    return true
  ))
    source = c.source
    if source and not vus[source]
      vus[source] = true
      r[#r + 1] = source
  return r

M.est_partition_source = (chemin) ->
  return type(chemin) == "string" and (chemin\match("%.gabc$") != nil or chemin\match("%.ly$") != nil)

accepter_ly = (source, nom) ->
  ext = source\match("(%.[^./]+)$")
  if nom == "musicfile"
    return ext == ".ly" or ext == ".ily"
  return ext == ".ly" or ext == ".ily"

M.citations_ly = (texte) ->
  return citations_commandes(texte, { "lilypondfile", "includely", "musicfile" }, accepter_ly)

M.sources_ly = (texte) ->
  r, vus = {}, {}
  for _, c in ipairs(M.citations_ly(texte or ""))
    if c.source and not vus[c.source]
      vus[c.source] = true
      r[#r + 1] = c.source
  return r

-- Chants et partitions GABC cités par \cantus ou \gabcfile, sous forme de
-- pièces (id, genre, titre, ligne, source), pour l'ouverture et le plan.
M.cantus_avec_gabcfile = (texte) ->
  pieces = {}
  vus = {}
  for _, p in ipairs(M.cantus(texte or ""))
    pieces[#pieces + 1] = p
    if p.source
      vus[p.source] = true
  for _, c in ipairs(citations_commandes(texte or "", { "gabcfile" }, (src) ->
    return true
  ))
    if c.source and not vus[c.source]
      vus[c.source] = true
      nom_f = c.source\match("([^/]+)$") or c.source
      pieces[#pieces + 1] = {
        id: nom_f\gsub("%.[^.]+$", ""),
        genre: "GABC",
        titre: nom_f,
        ligne: c.ligne,
        source: c.source,
        lignes: 1,
      }
  table.sort(pieces, (a, b) -> (a.ligne or 0) < (b.ligne or 0))
  return pieces
M.citation_gabc = (texte, source) ->
  r = citations_commandes(texte, { "cantus", "gabcfile" }, (src) ->
    return src == source
  )
  return r[1]

M.citation_partition = (texte, fichier) ->
  if fichier\match("%.gabc$")
    c = M.citation_gabc(texte, fichier)
    if c
      opt = c.options != "" and ("[" .. c.options .. "]") or ""
      return "\\" .. c.commande .. opt .. "{" .. c.source .. "}"
    return nil
  if fichier\match("%.ly$") or fichier\match("%.ily$")
    r = citations_commandes(texte, { "lilypondfile", "includely", "musicfile" }, (src) ->
      return src == fichier
    )
    c = r[1]
    if c
      opt = c.options != "" and ("[" .. c.options .. "]") or ""
      return "\\" .. c.commande .. opt .. "{" .. c.source .. "}"
  return nil

M.commande_partition_defaut = (fichier, type_doc) ->
  if fichier\match("%.gabc$")
    if type_doc == "libre"
      return "\\gabcfile{" .. fichier .. "}"
    return "\\cantus{" .. fichier .. "}"
  if M.est_partition_source(fichier)
    return "\\lilypondfile{" .. fichier .. "}"
  return nil

M.trouver_commande_partition = (depart, fichier, lire, type_doc) ->
  local cite
  M.parcourir_inspecte(depart, (rel) ->
    contenu = lire(rel)
    if contenu == nil
      return nil
    if not cite
      cite = M.citation_partition(contenu, fichier)
    return M.lister(contenu)
  )
  return cite or M.commande_partition_defaut(fichier, type_doc)

M.includes_ly = (texte) ->
  r, vus = {}, {}
  for chemin in (texte or "")\gmatch('\\include%s+"([^"]+)"')
    if chemin != "" and not chemin\match("^/") and not chemin\match("^%a:") and not vus[chemin]
      vus[chemin] = true
      r[#r + 1] = chemin
  return r

-- Nom du paquet SILE d'un dossier de document : unique sous-dossier de
-- packages/ autre que gabc, en préférant celui qui porte amorce_sections.lua
-- ou init.lua. Rend nil si packages/ n'a aucun paquet.
M.nom_paquet_document = (racine) ->
  dossier = ((racine or ".")\gsub("/+$", "")) .. "/packages"
  ok, repertoire = pcall(unix.opendir, dossier)
  if not ok or not repertoire
    return nil
  trouves = {}
  for nom in repertoire
    continue if nom == "." or nom == ".." or nom == "gabc"
    etat = unix.stat(dossier .. "/" .. nom)
    if etat and unix.S_ISDIR(etat\mode())
      trouves[#trouves + 1] = nom
  table.sort(trouves)
  if #trouves == 0
    return nil
  for _, nom in ipairs(trouves)
    etat = unix.stat(dossier .. "/" .. nom .. "/amorce_sections.lua")
    if etat and unix.S_ISREG(etat\mode())
      return nom
  for _, nom in ipairs(trouves)
    etat = unix.stat(dossier .. "/" .. nom .. "/init.lua")
    if etat and unix.S_ISREG(etat\mode())
      return nom
  trouves[1]

-- Nom du module Lua du paquet SILE d'un document (« packages.<nom> »), ou nil.
M.module_paquet_document = (racine) ->
  nom = M.nom_paquet_document(racine)
  nom and ("packages." .. nom) or nil

module_du_paquet = (options, module) ->
  return option(options, "module") == (module or "packages.scriptorium")

ajouter_exitus = (ligne, dossier, module) ->
  avant, options, apres = ligne\match("^(.-\\use%s*%[)(.-)(%].*)$")
  if not avant or not module_du_paquet(options, module)
    return ligne
  existant = options\match("(exitus%s*=%s*)(\"[^\"]*\"|'[^']*'|[^,]*)")
  if existant
    remplacement = (options\gsub("(exitus%s*=%s*)(\"[^\"]*\"|'[^']*'|[^,]*)",
      ((debut) -> debut .. dossier), 1))
    return avant .. remplacement .. apres
  corps = options
  if corps\match("^%s*$")
    corps = corps .. "exitus=" .. dossier
  elseif corps\match(",%s*$")
    corps = corps .. " exitus=" .. dossier
  else
    corps = corps .. ", exitus=" .. dossier
  return avant .. corps .. apres

-- Enveloppe d'un fragment : le préambule du maître avec exitus=dossier ajouté
-- au \use du paquet du modèle (« module », par défaut packages.scriptorium)
-- s'il y est, l'inclusion du fragment et la fin du document. Si « corps » est
-- fourni, il remplace le \include.
M.enveloppe = (preambule, fragment, dossier, corps, module) ->
  lignes = lignes_de(preambule or "")
  en_bloc = false
  for i, l in ipairs(lignes)
    code, _, suivant = decouper_ligne(l.texte, en_bloc)
    ligne = l.texte
    if code\find("\\use", 1, true)
      ligne = ajouter_exitus(ligne, dossier, module)
    en_bloc = suivant
    lignes[i] = ligne .. (l.brut\sub(-1) == "\n" and "\n" or "")
  sortie = table.concat(lignes)
  if sortie != "" and sortie\sub(-1) != "\n"
    sortie = sortie .. "\n"
  fin = corps or ("\\include[src=" .. fragment .. "]")
  if fin\sub(-1) != "\n"
    fin = fin .. "\n"
  return sortie .. fin .. "\\end{document}\n"

-- Chemin de sortie d'un fragment : sous « gravures/ ». Les .sil gardent le
-- chemin historique sans extension ; les partitions gardent l'extension pour
-- éviter les collisions (x.gabc et x.ly).
M.chemin_gravure = (partie) ->
  chemin = partie\match("^partes/(.*)$") or partie
  if M.est_partition_source(chemin)
    return chemin
  return (chemin\gsub("%.[^./]+$", ""))

-- Nom court d'un fragment (son fichier sans extension).
M.nom_partie = (partie) ->
  base = partie\match("([^/]+)$") or partie
  return (base\gsub("%.[^./]+$", ""))

-- Syntaxe d'un chemin relatif : segments [A-Za-z0-9._-] sans segment
-- commençant par un point, finit par l'extension donnée (.sil par défaut).
M.chemin_relatif_valide = (chemin, extension) ->
  extension = extension or ".sil"
  if type(chemin) != "string" or chemin == "" or #chemin > 4096
    return false
  if chemin\sub(1, 1) == "/" or chemin\find("\\", 1, true) or
    chemin\find("\0", 1, true) or
    #chemin <= #extension or chemin\sub(-#extension) != extension
    return false
  if chemin\find("//", 1, true) or chemin\sub(-1) == "/"
    return false
  for segment in (chemin .. "/")\gmatch("(.-)/")
    if segment == "" or segment\sub(1, 1) == "." or
      not segment\match("^[A-Za-z0-9._-]+$")
      return false
  return true

-- Découpe un texte en lignes en gardant la fin de ligne d'origine de chaque
-- ligne : { texte, fin }. Le contenu d'une ligne ne comprend ni « \n » ni le
-- « \r » d'un « \r\n » ; la fin est « \n », « \r\n » ou vide (dernière ligne
-- sans saut de ligne).
lignes_avec_fin = (texte) ->
  r = {}
  pos = 1
  n = #texte
  while pos <= n
    fin = texte\find("\n", pos, true)
    if fin
      contenu = texte\sub(pos, fin - 1)
      terminaison = "\n"
      if contenu\sub(-1) == "\r"
        contenu = contenu\sub(1, -2)
        terminaison = "\r\n"
      r[#r + 1] = { texte: contenu, fin: terminaison }
      pos = fin + 1
    else
      r[#r + 1] = { texte: texte\sub(pos), fin: "" }
      pos = n + 1
  return r

reconstruire_lignes = (lignes) ->
  morceaux = {}
  for i, l in ipairs(lignes)
    morceaux[i] = l.texte .. l.fin
  return table.concat(morceaux)

terminaison_fichier = (lignes) ->
  for _, l in ipairs(lignes)
    if l.fin != ""
      return l.fin
  return "\n"

lignes_decodees_avec_fin = (texte) ->
  lignes = lignes_avec_fin(texte or "")
  en_bloc = false
  for _, l in ipairs(lignes)
    local code, commentaire
    code, commentaire, en_bloc = decouper_ligne(l.texte, en_bloc)
    l.code = code
    l.commentaire = commentaire
  return lignes

commandes_structurantes = {
  cantus: true, include: true, dies: true, sectio: true, mensis: true,
}

commande_structurante = (code) ->
  nom = code\match("^%s*\\([%a]+)")
  return nom != nil and commandes_structurantes[nom] == true

ligne_include_seule = (code) ->
  debut = code\match("^%s*()")
  if code\sub(debut, debut + 7) != "\\include"
    return false
  j = debut + 8
  if code\sub(j, j)\match("%a")
    return false
  while code\sub(j, j)\match("%s")
    j = j + 1
  if code\sub(j, j) != "["
    return false
  fermant = fermer_options(code, j + 1)
  if not fermant
    return false
  return code\sub(fermant + 1)\match("^%s*$") != nil

ligne_cantus_seule = (code) ->
  debut = code\match("^%s*()")
  if code\sub(debut, debut + 6) != "\\cantus"
    return false
  j = debut + 7
  if code\sub(j, j)\match("%a")
    return false
  while code\sub(j, j)\match("%s")
    j = j + 1
  if code\sub(j, j) == "["
    fermant = fermer_options(code, j + 1)
    if not fermant
      return false
    j = fermant + 1
    while code\sub(j, j)\match("%s")
      j = j + 1
  if code\sub(j, j) != "{"
    return false
  fermant = code\find("}", j + 1, true)
  if not fermant
    return false
  return code\sub(fermant + 1)\match("^%s*$") != nil

verifier_ligne_element = (lignes, ligne, genre) ->
  l = lignes[ligne]
  if not l
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  local valide
  if genre == "include"
    valide = ligne_include_seule(l.code)
  else
    valide = ligne_cantus_seule(l.code)
  if not valide
    return nil, "Cette ligne contient autre chose : modifiez-la dans le texte."
  return true

elements_de_ligne = (texte, genre) ->
  if genre == "include"
    return M.lister(texte)
  elseif genre == "cantus"
    return M.cantus(texte)
  nil

element_a_ligne = (elements, ligne) ->
  for i, element in ipairs(elements)
    if element.ligne == ligne
      return i, element

-- Bloc d'un chant : sa ligne et les suivantes jusqu'à la prochaine ligne
-- structurante, sans les lignes vides finales. Rend le numéro de la première
-- et de la dernière ligne du bloc.
bloc_cantus = (lignes, ligne) ->
  if not lignes[ligne]
    return nil
  debut = ligne
  fin = ligne
  i = ligne + 1
  while i <= #lignes
    if commande_structurante(lignes[i].code)
      break
    fin = i
    i = i + 1
  while fin > debut and lignes[fin].texte\match("^%s*$")
    fin = fin - 1
  return debut, fin

-- Nombre de lignes du bloc de chaque \cantus, par numéro de ligne de départ.
M.blocs_cantus = (texte) ->
  lignes = lignes_decodees_avec_fin(texte or "")
  r = {}
  for _, piece in ipairs(M.cantus(texte or ""))
    debut, fin = bloc_cantus(lignes, piece.ligne)
    if debut
      r[piece.ligne] = fin - debut + 1
  return r

elements_et_blocs = (texte, genre) ->
  elements = elements_de_ligne(texte, genre)
  if not elements
    return nil
  lignes = lignes_decodees_avec_fin(texte or "")
  blocs = {}
  for i, element in ipairs(elements)
    if genre == "cantus"
      debut, fin = bloc_cantus(lignes, element.ligne)
      blocs[i] = { debut: debut, fin: fin }
    else
      blocs[i] = { debut: element.ligne, fin: element.ligne }
  return elements, blocs, lignes

echanger_blocs = (lignes, bloc_1, bloc_2) ->
  premier, second = bloc_1, bloc_2
  if premier.debut > second.debut
    premier, second = second, premier
  resultat = {}
  ajouter = (debut, fin) ->
    for i = debut, fin
      resultat[#resultat + 1] = lignes[i]
  ajouter(1, premier.debut - 1)
  ajouter(second.debut, second.fin)
  ajouter(premier.fin + 1, second.debut - 1)
  ajouter(premier.debut, premier.fin)
  ajouter(second.fin + 1, #lignes)
  terminaison = terminaison_fichier(lignes)
  fichier_finit_par_nl = #lignes == 0 or lignes[#lignes].fin != ""
  for i, l in ipairs(resultat)
    if i < #resultat
      if l.fin == ""
        l.fin = terminaison
    elseif not fichier_finit_par_nl
      l.fin = ""
  return resultat

retirer_intervalle = (lignes, debut, fin) ->
  resultat = {}
  for i = 1, debut - 1
    resultat[#resultat + 1] = lignes[i]
  for i = fin + 1, #lignes
    resultat[#resultat + 1] = lignes[i]
  return resultat

-- Échange la ligne d'un \include, ou le bloc d'un \cantus (sa ligne et les
-- lignes qui le suivent jusqu'à la prochaine ligne structurante, sans les
-- lignes vides finales), avec le voisin de même nature dans le même fichier.
-- « sens » vaut « monter » ou « descendre ». Rend le nouveau texte et
-- l'élément déplacé, ou nil et un message de refus.
M.deplacer_ligne = (texte, genre, ligne, sens) ->
  if sens != "monter" and sens != "descendre"
    return nil, "Déplacement inconnu."
  if genre != "include" and genre != "cantus"
    return nil, "Ce genre de ligne n’est pas reconnu."
  elements, blocs, lignes = elements_et_blocs(texte, genre)
  if not elements
    return nil, "Ce genre de ligne n’est pas reconnu."
  index, element = element_a_ligne(elements, ligne)
  if not index
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  ok, message = verifier_ligne_element(lignes, element.ligne, genre)
  if not ok
    return nil, message
  voisin = index + (sens == "monter" and -1 or 1)
  if voisin < 1
    return nil, "Cet élément est déjà le premier."
  if voisin > #elements
    return nil, "Cet élément est déjà le dernier."
  autre = elements[voisin]
  ok, message = verifier_ligne_element(lignes, autre.ligne, genre)
  if not ok
    return nil, message
  if autre.ligne == element.ligne
    return texte, element
  if genre == "cantus"
    nouveau = echanger_blocs(lignes, blocs[index], blocs[voisin])
    return reconstruire_lignes(nouveau), element
  a, b = element.ligne, autre.ligne
  if not lignes[a] or not lignes[b]
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  lignes[a].texte, lignes[b].texte = lignes[b].texte, lignes[a].texte
  return reconstruire_lignes(lignes), element

-- Retire la ligne d'un \include ou le bloc d'un \cantus et garde le reste du
-- fichier intact, fins de ligne comprises. Rend le nouveau texte et
-- l'élément retiré, ou nil et un message de refus.
M.retirer_ligne = (texte, genre, ligne) ->
  if genre != "include" and genre != "cantus"
    return nil, "Ce genre de ligne n’est pas reconnu."
  elements, blocs, lignes = elements_et_blocs(texte, genre)
  if not elements
    return nil, "Ce genre de ligne n’est pas reconnu."
  index, element = element_a_ligne(elements, ligne)
  if not index
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  ok, message = verifier_ligne_element(lignes, element.ligne, genre)
  if not ok
    return nil, message
  bloc = blocs[index]
  if not bloc or not bloc.debut or not bloc.fin
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  nouveau = retirer_intervalle(lignes, bloc.debut, bloc.fin)
  return reconstruire_lignes(nouveau), element

-- Claviers des \dies d'un texte, hors commentaires, sous forme d'ensemble.
M.clavis_jours = (texte) ->
  r = {}
  for _, l in ipairs(lignes_decodees_avec_fin(texte or ""))
    depart = 1
    while true
      s, e = l.code\find("\\dies", depart, true)
      if not s
        break
      avant = s > 1 and l.code\sub(s - 1, s - 1) == "\\"
      apres = l.code\sub(e + 1, e + 1)
      traite = false
      if not avant and not apres\match("%a")
        i = e + 1
        while l.code\sub(i, i)\match("%s")
          i = i + 1
        if l.code\sub(i, i) == "["
          j = fermer_options(l.code, i + 1)
          if j
            clavis = option(l.code\sub(i + 1, j - 1), "clavis")
            if clavis and clavis != ""
              r[clavis] = true
            depart = j + 1
            traite = true
      if not traite
        depart = e + 1
  return r

-- Ligne d'un \include après laquelle insérer un nouveau jour : celle du jour
-- désigné par « ligne », ou la dernière inclusion du fichier si « ligne » est
-- absente ou nulle. Rend la ligne et le chemin du jour voisin, ou nil et un
-- message de refus.
M.point_insertion_include = (texte, ligne) ->
  elements = M.lister(texte or "")
  lignes = lignes_decodees_avec_fin(texte or "")
  local element
  if not ligne or ligne == 0
    if #elements == 0
      return nil, "Ce niveau ne contient encore aucun jour."
    element = elements[#elements]
  else
    _, trouve = element_a_ligne(elements, ligne)
    if not trouve
      return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
    element = trouve
  ok, message = verifier_ligne_element(lignes, element.ligne, "include")
  if not ok
    return nil, message
  return element.ligne, element.chemin

-- Insère une ligne contenu après la ligne ligne_apres, en gardant les fins
-- de ligne et la dernière ligne sans saut de ligne.
inserer_ligne_apres = (lignes, ligne_apres, contenu) ->
  if ligne_apres == 0
    table.insert(lignes, 1, { texte: contenu, fin: "\n" })
    return lignes
  cible = lignes[ligne_apres]
  if not cible
    return nil
  terminaison = terminaison_fichier(lignes)
  local nouvelle
  if cible.fin == ""
    cible.fin = terminaison
    nouvelle = { texte: contenu, fin: "" }
  else
    nouvelle = { texte: contenu, fin: cible.fin }
  table.insert(lignes, ligne_apres + 1, nouvelle)
  return lignes

-- Insère une ligne \include[src=…]% Titre après la ligne ligne_apres.
M.inserer_include = (texte, ligne_apres, src, titre) ->
  lignes = lignes_decodees_avec_fin(texte or "")
  contenu = "\\include[src=" .. src .. "]% " .. titre
  nouvelle = inserer_ligne_apres(lignes, ligne_apres, contenu)
  if not nouvelle
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  return reconstruire_lignes(nouvelle), ligne_apres + 1

-- Ligne d'un \cantus après laquelle insérer un nouveau chant : la fin de son
-- bloc (versets et invocations compris) s'il est désigné par « ligne », ou la
-- dernière ligne du jour si « ligne » est absente ou nulle.
M.point_insertion_cantus = (texte, ligne) ->
  lignes = lignes_decodees_avec_fin(texte or "")
  if not ligne or ligne == 0
    return #lignes
  elements = M.cantus(texte or "")
  _, element = element_a_ligne(elements, ligne)
  if not element
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  ok, message = verifier_ligne_element(lignes, element.ligne, "cantus")
  if not ok
    return nil, message
  _, fin = bloc_cantus(lignes, element.ligne)
  if not fin
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  return fin

-- Insère une ligne \cantus{source}commentaire après la ligne ligne_apres.
M.inserer_cantus = (texte, ligne_apres, source, commentaire) ->
  lignes = lignes_decodees_avec_fin(texte or "")
  contenu = "\\cantus{" .. source .. "}" .. (commentaire or "")
  nouvelle = inserer_ligne_apres(lignes, ligne_apres, contenu)
  if not nouvelle
    return nil, "Cette ligne n’est plus un élément du plan : rechargez la page."
  return reconstruire_lignes(nouvelle), ligne_apres + 1

-- Chemin valide : syntaxe ci-dessus et reste dans le dossier racine une fois
-- les liens résolus. Un fichier absent mais dont le dossier existe dans la
-- racine est valide (c'est l'appelant qui répond « absent »).
M.chemin_valide = (racine, chemin, resoudre, extension) ->
  if not M.chemin_relatif_valide(chemin, extension)
    return false
  if resoudre == nil
    if not unix or not unix.realpath
      return true
    resoudre = unix.realpath
  racine_reelle = resoudre(racine)
  if not racine_reelle
    return false
  prefixe = racine_reelle
  if prefixe\sub(-1) != "/"
    prefixe = prefixe .. "/"
  dedans = (chemin_reel) ->
    return chemin_reel == racine_reelle or
      chemin_reel\sub(1, #prefixe) == prefixe
  cible = racine .. "/" .. chemin
  reel = resoudre(cible)
  if reel
    return dedans(reel)
  parent = cible
  while true
    suivant = parent\match("^(.*)/[^/]+$")
    if not suivant or suivant == parent
      return false
    parent = suivant
    reel_parent = resoudre(parent)
    if reel_parent
      return dedans(reel_parent)


-- Ajoute \use[module=…] au préambule si le module n'y est pas déjà chargé.
-- Rend le texte modifié (ou identique si déjà présent).
M.ajouter_module = (texte, module) ->
  texte = texte or ""
  module = module or ""
  lignes = lignes_decodees_avec_fin(texte)
  -- Module déjà chargé (hors bloc brut) ?
  en_raw = false
  for _, l in ipairs(lignes)
    if l.code\match("\\begin[^{]*{raw}")
      en_raw = true
    if not en_raw
      if l.code\match("\\use%f[%W]") or l.code\match("\\script%f[%W]")
        pat = module\gsub("%.", "%%.")
        if l.code\match("module%s*=%s*[\"']*" .. pat) or
          l.code\match("src%s*=%s*[\"']*" .. pat)
          return texte
    if l.code\match("\\end%s*{raw}")
      en_raw = false

  ls = lignes_avec_fin(texte)
  n = #ls
  local debut_doc
  for i, l in ipairs(lignes)
    if not debut_doc and l.code\match("\\begin") and l.code\match("{document}")
      debut_doc = i
  -- Dernier \use hors bloc brut, dans le préambule.
  dernier = 0
  en_raw2 = false
  for i, l in ipairs(lignes)
    if debut_doc and i >= debut_doc
      break
    if l.code\match("\\begin[^{]*{raw}")
      en_raw2 = true
    if not en_raw2 and l.code\match("\\use%f[%W]")
      dernier = i
    if l.code\match("\\end%s*{raw}")
      en_raw2 = false
  local ligne_apres
  if dernier > 0
    ligne_apres = dernier
  elseif debut_doc
    ligne_apres = debut_doc
  else
    ligne_apres = 0
  nouvelle = inserer_ligne_apres(ls, ligne_apres, "\\use[module=" .. module .. "]")
  if not nouvelle
    return nil, "insertion impossible"
  return reconstruire_lignes(nouvelle)

calculer_insertion = (texte, ligne, n) ->
  local cursor
  if not ligne or ligne <= 0
    cursor = n
  else
    cursor = math.max(1, math.min(n, math.floor(ligne)))
  est_cantus = false
  for _, p in ipairs(M.cantus(texte))
    if p.ligne == cursor
      est_cantus = true
      break
  if est_cantus
    point = M.point_insertion_cantus(texte, cursor)
    if type(point) == "number"
      cursor = point
  insertion = math.max(1, math.min(n + 1, cursor + 1))
  return insertion

-- Insère une citation (commande complète) au bon endroit. Rend le texte et
-- le numéro de la ligne insérée.
M.inserer_citation = (texte, ligne, commande) ->
  texte = texte or ""
  commande = commande or ""
  ls = lignes_avec_fin(texte)
  n = #ls
  if n == 0
    ls = { { texte: "", fin: "\n" } }
    n = 1
  decoded = lignes_decodees_avec_fin(texte)
  if #decoded == 0
    decoded = { { texte: "", fin: "\n", code: "", commentaire: nil } }
  n = #decoded
  if #ls != n
    ls = lignes_avec_fin(texte)
    if #ls == 0
      ls = { { texte: "", fin: "\n" } }
    n = #ls

  insertion = calculer_insertion(texte, ligne, n)

  -- Début et fin du \begin{document}.
  local debut_doc, fin_doc
  for i, l in ipairs(decoded)
    if not debut_doc and l.code\match("\\begin") and l.code\match("{document}")
      debut_doc = i
    if not fin_doc and l.code\match("\\end") and l.code\match("{document}")
      fin_doc = i

  evenements = (code) ->
    ev = {}
    pos = 1
    while true
      b = code\find("\\begin", pos, true)
      e = code\find("\\end", pos, true)
      if not b and not e
        break
      if b and (not e or b < e)
        name = code\sub(b)\match("^\\begin[^{]*{(%a+)}")
        if name
          ev[#ev + 1] = { kind: "begin", name: name, pos: b }
        pos = b + 6
      else
        name = code\sub(e)\match("^\\end%s*{(%a+)}")
        if name
          ev[#ev + 1] = { kind: "end", name: name, pos: e }
        pos = e + 4
    table.sort(ev, (a, b) -> a.pos < b.pos)
    return ev

  -- Fin du bloc non-document englobant le plus extérieur pour chaque ligne.
  blocs_externes = (decoded, n) ->
    outer_end = {}
    stack = {}
    for i, l in ipairs(decoded)
      evs = evenements(l.code)
      for _, ev in ipairs(evs)
        if ev.kind == "begin"
          if ev.name != "document"
            stack[#stack + 1] = { name: ev.name, start: i }
        else
          if ev.name != "document"
            for k = #stack, 1, -1
              if stack[k].name == ev.name
                blk = stack[k]
                for t = #stack, k, -1
                  stack[t] = nil
                for line = blk.start, i
                  if (outer_end[line] or 0) < i
                    outer_end[line] = i
                break
    for _, blk in ipairs(stack)
      for line = blk.start, n
        if (outer_end[line] or 0) < n
          outer_end[line] = n
    return outer_end

  -- Profondeur d'accolades par ligne.
  profondeur_accolades = (decoded, n) ->
    before, after = {}, {}
    d = 0
    for i, l in ipairs(decoded)
      before[i] = d
      delta = 0
      j = 1
      while j <= #l.code
        c = l.code\sub(j, j)
        if c == "\\"
          j = j + 2
        elseif c == "{"
          delta = delta + 1
          j = j + 1
        elseif c == "}"
          delta = delta - 1
          j = j + 1
        else
          j = j + 1
      d = d + delta
      after[i] = d
    return before, after

  -- Dernier réglage de préambule parmi \use \script \nofolios \font.
  est_reglage = (cmd, code) ->
    if cmd == "use" or cmd == "script" or cmd == "nofolios" or
      cmd == "neverindent" or cmd == "set" or
      cmd == "define" or cmd == "lua" or cmd == "raw"
      return true
    if cmd == "font"
      return not (code\match("^%s*\\font%s*%b[]%s*{") or code\match("^%s*\\font%s*{"))
    return false
  fin_preambule = (decoded, n, debut_doc) ->
    last_special = 0
    for i = 1, n
      l = decoded[i]
      unless l.code\match("^%s*$") or (l.code\match("\\begin") and l.code\match("{document}"))
        cmd = l.code\match("^%s*\\(%a+)")
        if cmd == "use" or cmd == "script" or cmd == "nofolios" or cmd == "font"
          last_special = i
        if not (cmd and est_reglage(cmd, l.code))
          break
    min_ins = last_special + 1
    if debut_doc and min_ins < debut_doc + 1
      min_ins = debut_doc + 1
    if min_ins < 1
      min_ins = 1
    return min_ins

  outer_end = blocs_externes(decoded, n)
  brace_before, brace_after = profondeur_accolades(decoded, n)
  min_ins = fin_preambule(decoded, n, debut_doc)

  sortir_bloc = (ins) ->
    if ins >= 1 and ins <= n and outer_end[ins]
      return outer_end[ins] + 1
    elseif ins > 1 and ins - 1 >= 1 and outer_end[ins - 1] and
      outer_end[ins - 1] >= ins - 1
      return outer_end[ins - 1] + 1
    return ins
  sortir_acc = (ins) ->
    if ins >= 1 and ins <= n and brace_before[ins] and brace_before[ins] > 0
      k = ins
      while k <= n and not (brace_before[k] > 0 and brace_after[k] == 0)
        k = k + 1
      if k <= n
        return k + 1
      else
        return n + 1
    elseif ins > 1 and ins <= n + 1 and brace_after[ins - 1] and brace_after[ins - 1] > 0
      k = ins - 1
      while k <= n and brace_after[k] != 0
        k = k + 1
      if k <= n
        return k + 1
      else
        return n + 1
    return ins

  insertion = math.max(insertion, min_ins)
  insertion = sortir_bloc(insertion)
  insertion = sortir_acc(insertion)
  if fin_doc and insertion > fin_doc
    insertion = fin_doc
  if insertion < 1
    insertion = 1
  if insertion > n + 1
    insertion = n + 1

  ligne_apres = insertion - 1
  if ligne_apres > n
    ligne_apres = n
  if ligne_apres < 0
    ligne_apres = 0
  nouvelle = inserer_ligne_apres(ls, ligne_apres, commande)
  if not nouvelle
    return nil, "insertion impossible"
  return reconstruire_lignes(nouvelle), ligne_apres + 1

-- Helpers partagés avec la répartition en parties (scriptorium.repartir) :
-- découpage d'une ligne en code et commentaire, fermeture des options
-- d'une commande, valeur d'une option, argument entre accolades équilibrées.
M.decouper_ligne = decouper_ligne
M.fermer_options = fermer_options
M.option = option
M.argument_accolades = argument_accolades

return M
