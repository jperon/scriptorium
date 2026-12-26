-- Repères source ↔ PDF pour la synchronisation de l'interface web.
--
-- Chargé dans une gravure SILE (SCRIPTORIUM_SYNC=1). Étiquette les nœuds
-- avec leur source (fichier, ligne) à la réception par le compositeur, puis
-- note la position de chaque boîte verticale dessinée. Écrit
-- <sortie>.sync.json à côté du PDF (écriture atomique).
--
-- Contraintes : n'insère rien dans le flux, ne modifie aucune mesure ; une
-- erreur ici ne doit jamais faire échouer la gravure.

M = {}
actif = false

appel = (obj, nom, ...) ->
  return nil unless type(obj) == "table"
  fn = obj[nom]
  return nil unless type(fn) == "function"
  ok, v = pcall(fn, obj, ...)
  if ok
    return v
  nil

nombre = (x) ->
  if type(x) == "number"
    return x
  if type(x) == "table"
    return appel(x, "tonumber")
  nil

reel = (chemin) ->
  if not chemin or chemin == ""
    return nil
  ok, r = pcall(unix.realpath, chemin)
  if ok and type(r) == "string" and r != ""
    return r
  chemin

preparer_base = (base) ->
  b = reel(base) or base or ""
  if b != "" and b\sub(-1) != "/"
    b = b .. "/"
  b

nouveau_relatif = (base) ->
  b = preparer_base(base)
  cache = {}
  (fichier) ->
    if not fichier or fichier == ""
      return nil
    c = cache[fichier]
    if c != nil
      return c or nil
    local r
    if fichier\match("^/zip/")
      r = false
    else
      f = reel(fichier) or fichier
      if b != "" and f\sub(1, #b) == b
        r = f\sub(#b + 1)
      elseif not fichier\match("^/") and not fichier\match("^%.%.")
        r = fichier
      else
        r = false
    cache[fichier] = r
    r or nil

-- Dernière position vue dans l'AST (le texte nu n'a pas de lno dans la pile).
derniere = { f: nil, l: nil }

noter_derniere = (fichier, lno) ->
  unless lno
    return nil
  f = fichier or (SILE and SILE.currentlyProcessingFile)
  if not f or f == ""
    return nil
  derniere.f = f
  derniere.l = lno
  nil

source_courante = (relatif) ->
  return nil unless SILE
  cpf = SILE.currentlyProcessingFile
  if SILE.traceStack
    pile = SILE.traceStack
    -- Cadre le plus profond appartenant au document (fichier inclus compris).
    for i = #pile, 1, -1
      cadre = pile[i]
      lno = cadre.lno
      fichier = cadre.file or cpf
      if lno and fichier and fichier != ""
        f = relatif(fichier)
        if f
          return { f: f, l: lno }
    -- Fichier en cours connu mais ligne absente de la pile.
    if cpf
      dl = derniere.l
      if dl and derniere.f
        dc = reel(derniere.f) or derniere.f
        cc = reel(cpf) or cpf
        if dc == cc or derniere.f == cpf
          f = relatif(derniere.f)
          if f
            return { f: f, l: dl }
      f = relatif(cpf)
      if f
        return { f: f, l: 1 }
  if derniere.l and derniere.f
    f = relatif(derniere.f)
    if f
      return { f: f, l: derniere.l }
  if cpf
    f = relatif(cpf)
    if f
      return { f: f, l: 1 }
  nil

copier_source = (src) ->
  return nil unless src
  { f: src.f, l: src.l }

source_noeud = (noeud) ->
  return nil unless type(noeud) == "table"
  src = noeud._sync
  if src and src.f and src.l
    return src
  enfants = noeud.nodes
  if type(enfants) == "table"
    for i = 1, #enfants
      s = source_noeud(enfants[i])
      if s
        return s
  for _, cle in ipairs({ "replacement", "postbreak", "prebreak" })
    s = source_noeud(noeud[cle])
    if s
      return s
  if noeud.options and noeud.selected
    return source_noeud(noeud.options[noeud.selected])
  nil

json_chaine = (s) ->
  s = tostring(s)
  s = s\gsub("\\", "\\\\")\gsub('"', '\\"')
  s = s\gsub "[\0-\31]", (c) ->
    string.format("\\u%04x", string.byte(c))
  '"' .. s .. '"'

ecrire_atomique = (chemin, contenu) ->
  tmp = chemin .. ".tmp" .. tostring(unix and unix.getpid and unix.getpid() or math.random(100000))
  f = io.open(tmp, "wb")
  unless f
    return false
  f\write(contenu)
  f\close()
  if unix and unix.rename
    ok = unix.rename(tmp, chemin)
    unless ok
      os.remove(tmp)
      return false
    return true
  os.remove(chemin)
  ok = os.rename(tmp, chemin)
  unless ok
    os.remove(tmp)
    return false
  true

installer = ->
  if actif
    return nil
  actif = true

  relatif = nouveau_relatif((lfs and lfs.currentdir and lfs.currentdir()) or ".")
  reperes = {}
  page = 1

  local cadres_contenu
  cadres_contenu_verifie = false

  cadre_de_contenu = (frame) ->
    unless frame
      return true
    unless cadres_contenu_verifie
      cadres_contenu_verifie = true
      ok_c, res = pcall ->
        classe = SILE.documentState and SILE.documentState.documentClass
        pt = classe and classe.pageTemplate
        premier = pt and pt.firstContentFrame
        if type(premier) == "string"
          premier = pt.frames and pt.frames[premier] or nil
        return nil unless type(premier) == "table"
        ensemble_cadres = {}
        courant = premier
        vu = {}
        while type(courant) == "table"
          id = courant.id
          if type(id) != "string" or vu[id]
            break
          vu[id] = true
          ensemble_cadres[id] = true
          suivant = courant.next
          if type(suivant) == "string"
            courant = pt.frames and pt.frames[suivant] or nil
          elseif type(suivant) == "table"
            courant = suivant
          else
            courant = nil
        if next(ensemble_cadres) == nil
          return nil
        ensemble_cadres
      if ok_c
        cadres_contenu = res
    unless cadres_contenu
      return true
    id = frame.id
    if type(id) != "string"
      return true
    cadres_contenu[id] == true

  enregistrer = (typesetter, boite) ->
    ok, err = pcall ->
      if not boite or type(boite) != "table"
        return nil
      src = source_noeud(boite)
      unless src
        return nil
      frame = typesetter and typesetter.frame
      if not frame or not frame.state
        return nil
      unless cadre_de_contenu(frame)
        return nil
      x = nombre(frame.state.cursorX)
      y = nombre(frame.state.cursorY)
      if not x or not y
        return nil
      h = (nombre(boite.height) or 0) + (nombre(boite.depth) or 0)
      if h <= 0
        return nil
      w = nombre(boite.width)
      if not w or w == 0
        w = nombre(appel(frame, "getLineWidth")) or nombre(appel(frame, "lineWidth"))
      if not w or w <= 0
        left = type(frame.left) == "function" and nombre(appel(frame, "left")) or nombre(frame.left)
        right = type(frame.right) == "function" and nombre(appel(frame, "right")) or nombre(frame.right)
        if left and right
          w = right - left
      if not w or w <= 0
        w = 0
      reperes[#reperes + 1] = { p: page, x: x, y: y, w: w, h: h, f: src.f, l: src.l }
      nil
    unless ok
      SU.debug("sync", "repère ignoré : " .. tostring(err))
    nil

  -- Suivre la dernière position AST (texte nu : pas de lno dans la pile).
  pcall ->
    ancien = SILE.process
    if type(ancien) == "function" and not SILE._sync_wrapped_process
      SILE.process = (ast) ->
        if type(ast) == "table"
          if ast.lno
            noter_derniere(ast.file, ast.lno)
          unless ast.lno
            for i = 1, #ast
              n = ast[i]
              if type(n) == "table" and n.lno
                noter_derniere(n.file, n.lno)
                break
        ancien(ast)
      SILE._sync_wrapped_process = true

  pcall ->
    ancien = SILE.call
    if type(ancien) == "function" and not SILE._sync_wrapped_call
      SILE.call = (command, options, content) ->
        if type(content) == "table" and content.lno
          noter_derniere(content.file, content.lno)
        ancien(command, options, content)
      SILE._sync_wrapped_call = true

  envelopper_poussee = (proto, nom) ->
    if not proto or type(proto[nom]) != "function"
      return nil
    if proto["_sync_wrapped_" .. nom]
      return nil
    ancien = proto[nom]
    proto[nom] = (self, noeud, ...) ->
      ok, src = pcall(source_courante, relatif)
      if ok and src and type(noeud) == "table" and noeud._sync == nil
        noeud._sync = src
      ancien(self, noeud, ...)
    proto["_sync_wrapped_" .. nom] = true
    nil

  envelopper_shape = (proto) ->
    if not proto or type(proto.shape) != "function"
      return nil
    ancien = proto.shape
    proto.shape = (self) ->
      resultat = ancien(self)
      src = self._sync
      if src and type(resultat) == "table"
        for i = 1, #resultat
          if type(resultat[i]) == "table" and resultat[i]._sync == nil
            resultat[i]._sync = copier_source(src)
      resultat
    nil

  pcall -> envelopper_shape(SILE.types.node.unshaped)
  pcall -> envelopper_shape(SILE.types.node.nnode)

  pcall ->
    base_ts = SILE.typesetters.base
    envelopper_poussee(base_ts, "pushHorizontal")
    envelopper_poussee(base_ts, "pushVertical")
    def_ts = SILE.typesetters.default
    if def_ts and def_ts != base_ts
      envelopper_poussee(def_ts, "pushHorizontal")
      envelopper_poussee(def_ts, "pushVertical")

  pcall ->
    sortie = SILE.outputter
    if sortie and type(sortie.newPage) == "function"
      ancien = sortie.newPage
      sortie.newPage = (self, ...) ->
        r = ancien(self, ...)
        page = page + 1
        r

  pcall ->
    vbox = SILE.types.node.vbox
    if vbox and type(vbox.outputYourself) == "function"
      ancien = vbox.outputYourself
      vbox.outputYourself = (self, typesetter, line) ->
        pcall(enregistrer, typesetter, self)
        ancien(self, typesetter, line)

  ecrire_reperes = ->
    ok, err = pcall ->
      sortie_nom = SILE.outputFilename
      if (not sortie_nom or sortie_nom == "") and SILE.outputter
        sortie_nom = appel(SILE.outputter, "getOutputFilename")
      if not sortie_nom or sortie_nom == "" or sortie_nom == "/dev/null"
        return nil
      morceaux = { "[" }
      for i = 1, #reperes
        r = reperes[i]
        if i > 1
          morceaux[#morceaux + 1] = ","
        morceaux[#morceaux + 1] = string.format('{"p":%d,"x":%.3f,"y":%.3f,"w":%.3f,"h":%.3f,"f":%s,"l":%d}',
          r.p, r.x, r.y, r.w, r.h, json_chaine(r.f), r.l)
      morceaux[#morceaux + 1] = "]"
      chemin = sortie_nom .. ".sync.json"
      ecrit = ecrire_atomique(chemin, table.concat(morceaux))
      io.stderr\write("sync : " .. tostring(#reperes) .. " repères -> " .. chemin .. (ecrit and "" or " (échec)") .. "\n")
      nil
    unless ok
      io.stderr\write("sync : écriture des repères impossible : " .. tostring(err) .. "\n")
    nil

  envelopper_finish = (proprietaire, nom) ->
    if not proprietaire or type(proprietaire[nom]) != "function"
      return false
    if proprietaire["_sync_wrapped_" .. nom]
      return true
    ancien = proprietaire[nom]
    proprietaire[nom] = (...) ->
      r = table.pack(pcall(ancien, ...))
      pcall(ecrire_reperes)
      unless r[1]
        error(r[2], 0)
      table.unpack(r, 2, r.n)
    proprietaire["_sync_wrapped_" .. nom] = true
    true

  accroche = envelopper_finish(SILE, "finish")
  pcall ->
    accroche = envelopper_finish(require("core.sile"), "finish") or accroche
  unless accroche
    io.stderr\write("sync : impossible d'accrocher la fin de SILE\n")
  nil

M.activer = ->
  ok, err = pcall(installer)
  unless ok
    io.stderr\write("sync : module désactivé : " .. tostring(err) .. "\n")
  nil

M
