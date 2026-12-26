-- Repères source ↔ PDF pour la synchronisation de l'interface web.
--
-- Chargé dans une gravure SILE (variable d'environnement SCRIPTORIUM_SYNC=1).
-- Étiquette les nœuds avec leur source (fichier, ligne) au moment où le
-- compositeur les reçoit, puis note la position de chaque boîte verticale
-- dessinée. Écrit <sortie>.sync.json à côté du PDF (écriture atomique).
--
-- Contraintes : n'insère rien dans le flux (aucun nœud, aucune colle), ne
-- modifie aucune mesure ; une erreur ici ne doit jamais faire échouer la
-- gravure.

local M = {}

local actif = false

local function nombre (x)
  if type(x) == "number" then return x end
  if type(x) == "table" and type(x.tonumber) == "function" then
    local ok, v = pcall(function () return x:tonumber() end)
    if ok and type(v) == "number" then return v end
  end
  return nil
end

local function reel (chemin)
  if not chemin or chemin == "" then return nil end
  local ok, r = pcall(unix.realpath, chemin)
  if ok and type(r) == "string" and r ~= "" then return r end
  return chemin
end

local function relatif (fichier, base)
  if not fichier or fichier == "" then return nil end
  -- ignorer les sources internes à l'exécutable
  if fichier:match("^/zip/") then return nil end
  local f = reel(fichier) or fichier
  if base and base ~= "" then
    local b = reel(base) or base
    if b:sub(-1) ~= "/" then b = b .. "/" end
    if f:sub(1, #b) == b then
      return f:sub(#b + 1)
    end
  end
  -- chemin relatif : le garder s'il ne remonte pas
  if not fichier:match("^/") and not fichier:match("^%.%.") then
    return fichier
  end
  -- hors du document : pas de repère (évite les fichiers de SILE /nix/store)
  return nil
end

-- Dernière position vue dans l'AST (le texte nu n'a pas de lno dans la pile).
local derniere = { f = nil, l = nil }

local function noter_derniere (fichier, lno)
  if not lno then return end
  local f = fichier or (SILE and SILE.currentlyProcessingFile)
  if not f or f == "" then return end
  derniere.f = f
  derniere.l = lno
end

local function source_courante (base)
  if not SILE then return nil end
  local cpf = SILE.currentlyProcessingFile
  if SILE.traceStack then
    local pile = SILE.traceStack
    -- Préférer un cadre du fichier en cours (cas d'un \include).
    for i = #pile, 1, -1 do
      local cadre = pile[i]
      local lno = cadre.lno
      local fichier = cadre.file or cpf
      if lno and fichier and fichier ~= "" then
        if (not cpf) or fichier == cpf or cadre.file == cpf then
          local f = relatif(fichier, base)
          if f and f ~= "" then
            return { f = f, l = lno }
          end
        end
      end
    end
    -- Sinon prendre le dernier lno AST du fichier en cours.
    if derniere.l and derniere.f then
      local f = relatif(derniere.f, base)
      if f and f ~= "" then
        local dc = reel(derniere.f) or derniere.f
        local cc = reel(cpf) or cpf
        if (not cpf) or dc == cc or derniere.f == cpf then
          return { f = f, l = derniere.l }
        end
      end
    end
    -- Fichier en cours connu mais sans lno : début du fichier.
    if cpf then
      local f = relatif(cpf, base)
      if f and f ~= "" then
        return { f = f, l = 1 }
      end
    end
    -- En dernier recours, un cadre d'un autre fichier (ex. commande parente).
    for i = #pile, 1, -1 do
      local cadre = pile[i]
      local lno = cadre.lno
      local fichier = cadre.file or cpf
      if lno and fichier and fichier ~= "" then
        local f = relatif(fichier, base)
        if f and f ~= "" then
          return { f = f, l = lno }
        end
      end
    end
  end
  if derniere.l and derniere.f then
    local f = relatif(derniere.f, base)
    if f and f ~= "" then
      return { f = f, l = derniere.l }
    end
  end
  local fichier = cpf
  if fichier and fichier ~= "" then
    local f = relatif(fichier, base)
    if f and f ~= "" then return { f = f, l = 1 } end
  end
  return nil
end

local function copier_source (src)
  if not src then return nil end
  return { f = src.f, l = src.l }
end

local function source_noeud (noeud)
  if type(noeud) ~= "table" then return nil end
  local src = noeud._sync
  if src and src.f and src.l then return src end
  -- chercher dans les enfants (nnode contient des nœuds glyphes/colle)
  local enfants = noeud.nodes
  if type(enfants) == "table" then
    for i = 1, #enfants do
      local s = source_noeud(enfants[i])
      if s then return s end
    end
  end
  -- discretionary
  if noeud.replacement then
    local s = source_noeud(noeud.replacement)
    if s then return s end
  end
  if noeud.postbreak then
    local s = source_noeud(noeud.postbreak)
    if s then return s end
  end
  if noeud.prebreak then
    local s = source_noeud(noeud.prebreak)
    if s then return s end
  end
  -- alternative
  if noeud.options and noeud.selected then
    local s = source_noeud(noeud.options[noeud.selected])
    if s then return s end
  end
  return nil
end

local function ecrire_atomique (chemin, contenu)
  local tmp = chemin .. ".tmp" .. tostring(unix and unix.getpid and unix.getpid() or math.random(100000))
  local f = io.open(tmp, "wb")
  if not f then return false end
  f:write(contenu)
  f:close()
  if unix and unix.rename then
    local ok = unix.rename(tmp, chemin)
    if not ok then os.remove(tmp); return false end
    return true
  end
  os.remove(chemin)
  local ok = os.rename(tmp, chemin)
  if not ok then os.remove(tmp); return false end
  return true
end

local function installer ()
  if actif then return end
  actif = true

  local base = reel((lfs and lfs.currentdir and lfs.currentdir()) or ".") or "."
  local reperes = {}
  local page = 1
  local fichier_page = nil

  local function noter_page ()
    -- le compteur de page PDF : on suit les appels newPage du sortie
  end

  local function enregistrer (typesetter, boite)
    local ok, err = pcall(function ()
      if not boite or type(boite) ~= "table" then return end
      local src = source_noeud(boite)
      if not src then return end
      local frame = typesetter and typesetter.frame
      if not frame or not frame.state then return end
      local x = nombre(frame.state.cursorX)
      local y = nombre(frame.state.cursorY)
      if not x or not y then return end
      local h = (nombre(boite.height) or 0) + (nombre(boite.depth) or 0)
      local w = nombre(boite.width)
      if not w or w == 0 then
        -- largeur de la ligne : largeur du cadre
        local ok2, l = pcall(function ()
          if type(frame.getLineWidth) == "function" then
            return nombre(frame:getLineWidth())
          end
          return nombre(frame:lineWidth())
        end)
        if ok2 and l and l > 0 then w = l end
      end
      if not w or w <= 0 then
        local ok3, l = pcall(function ()
          local left = nombre(type(frame.left) == "function" and frame:left() or frame.left)
          local right = nombre(type(frame.right) == "function" and frame:right() or frame.right)
          if left and right then return right - left end
        end)
        if ok3 and l and l > 0 then w = l end
      end
      if not w then w = 0 end
      if h < 0 then h = 0 end
      reperes[#reperes + 1] = {
        p = page,
        x = x,
        y = y,
        w = w,
        h = h,
        f = src.f,
        l = src.l,
      }
    end)
    -- jamais d'erreur vers la gravure
    if not ok then
      SU.debug("sync", "repère ignoré : " .. tostring(err))
    end
  end

  -- Suivre la dernière position AST (texte nu : pas de lno dans la pile).
  pcall(function ()
    local ancien_process = SILE.process
    if type(ancien_process) == "function" and not SILE._sync_wrapped_process then
      SILE.process = function (ast)
        if type(ast) == "table" then
          if ast.lno then noter_derniere(ast.file, ast.lno) end
          -- Pour une liste de nœuds, noter le lno du premier nœud texte/commande
          if not ast.lno then
            for i = 1, #ast do
              local n = ast[i]
              if type(n) == "table" and n.lno then
                noter_derniere(n.file, n.lno)
                break
              end
            end
          end

        end
        return ancien_process(ast)
      end
      SILE._sync_wrapped_process = true
    end
  end)
  pcall(function ()
    local ancien_call = SILE.call
    if type(ancien_call) == "function" and not SILE._sync_wrapped_call then
      SILE.call = function (command, options, content)
        if type(content) == "table" and content.lno then
          noter_derniere(content.file, content.lno)
        end
        return ancien_call(command, options, content)
      end
      SILE._sync_wrapped_call = true
    end
  end)

  -- Étiquetage à la réception par le compositeur (sur le prototype).
  local function envelopper_poussee (proto, nom)
    if not proto or type(proto[nom]) ~= "function" then return end
    if proto["_sync_wrapped_" .. nom] then return end
    local ancien = proto[nom]
    proto[nom] = function (self, noeud, ...)
      local ok, src = pcall(source_courante, base)
      if ok and src and type(noeud) == "table" and noeud._sync == nil then
        noeud._sync = src
      end
      return ancien(self, noeud, ...)
    end
    proto["_sync_wrapped_" .. nom] = true
  end

  -- Propager le repère au façonnage (shape) des nœuds non mis en forme.
  local ok_unshaped, unshaped = pcall(function ()
    return SILE.types and SILE.types.node and SILE.types.node.unshaped
  end)
  if ok_unshaped and unshaped and type(unshaped.shape) == "function" then
    local ancien_shape = unshaped.shape
    unshaped.shape = function (self)
      local resultat = ancien_shape(self)
      local src = self._sync
      if src and type(resultat) == "table" then
        for i = 1, #resultat do
          if type(resultat[i]) == "table" and resultat[i]._sync == nil then
            resultat[i]._sync = copier_source(src)
          end
        end
      end
      return resultat
    end
  end

  -- Aussi propager sur nnode:shape si présent (sécurité).
  local ok_nnode, nnode = pcall(function ()
    return SILE.types and SILE.types.node and SILE.types.node.nnode
  end)
  if ok_nnode and nnode and type(nnode.shape) == "function" then
    local ancien_shape_n = nnode.shape
    nnode.shape = function (self)
      local resultat = ancien_shape_n(self)
      local src = self._sync
      if src and type(resultat) == "table" then
        for i = 1, #resultat do
          if type(resultat[i]) == "table" and resultat[i]._sync == nil then
            resultat[i]._sync = copier_source(src)
          end
        end
      end
      return resultat
    end
  end

  local ok_ts, base_ts = pcall(function () return SILE.typesetters.base end)
  if ok_ts and base_ts then
    envelopper_poussee(base_ts, "pushHorizontal")
    envelopper_poussee(base_ts, "pushVertical")
  end
  -- Au cas où un compositeur concret surcharge sans appeler la base.
  local ok_def, def_ts = pcall(function () return SILE.typesetters.default end)
  if ok_def and def_ts and def_ts ~= base_ts then
    envelopper_poussee(def_ts, "pushHorizontal")
    envelopper_poussee(def_ts, "pushVertical")
  end

  -- Suivi de la page physique.
  local function envelopper_page (obj, nom)
    if not obj or type(obj[nom]) ~= "function" then return end
    local ancien = obj[nom]
    obj[nom] = function (self, ...)
      local r = ancien(self, ...)
      if nom == "newPage" then
        page = page + 1
      end
      return r
    end
  end

  local ok_out, sortie = pcall(function () return SILE.outputter end)
  if ok_out and sortie then
    envelopper_page(sortie, "newPage")
  end

  -- Note la position au dessin d'une boîte verticale.
  local ok_vbox, vbox = pcall(function ()
    return SILE.types and SILE.types.node and SILE.types.node.vbox
  end)
  if ok_vbox and vbox and type(vbox.outputYourself) == "function" then
    local ancien_vbox = vbox.outputYourself
    vbox.outputYourself = function (self, typesetter, line)
      pcall(enregistrer, typesetter, self)
      return ancien_vbox(self, typesetter, line)
    end
  end

  -- Écriture à la fin.
  local function ecrire_reperes ()
    local ok, err = pcall(function ()
      local sortie_nom = SILE.outputFilename
      if (not sortie_nom or sortie_nom == "") and SILE.outputter and SILE.outputter.getOutputFilename then
        local okn, n = pcall(function () return SILE.outputter:getOutputFilename() end)
        if okn then sortie_nom = n end
      end
      if not sortie_nom or sortie_nom == "" or sortie_nom == "/dev/null" then
        io.stderr:write("sync : pas de nom de sortie, repères ignorés\n")
        return
      end
      local chemin = sortie_nom .. ".sync.json"
      local morceaux = { "[" }
      for i = 1, #reperes do
        local r = reperes[i]
        if i > 1 then morceaux[#morceaux + 1] = "," end
        morceaux[#morceaux + 1] = string.format(
          '{"p":%d,"x":%.3f,"y":%.3f,"w":%.3f,"h":%.3f,"f":%q,"l":%d}',
          r.p, r.x, r.y, r.w, r.h, r.f, r.l)
      end
      morceaux[#morceaux + 1] = "]"
      local ecrit = ecrire_atomique(chemin, table.concat(morceaux))
      io.stderr:write("sync : " .. tostring(#reperes) .. " repères -> " .. chemin .. (ecrit and "" or " (échec)") .. "\n")
    end)
    if not ok then
      io.stderr:write("sync : écriture des repères impossible : " .. tostring(err) .. "\n")
    end
  end

  -- S'accrocher à la fin de SILE (SILE.finish est le point d'appel réel).
  local accroche = false
  local function envelopper_finish (proprietaire, nom)
    if not proprietaire or type(proprietaire[nom]) ~= "function" then return false end
    if proprietaire["_sync_wrapped_" .. nom] then return true end
    local ancien = proprietaire[nom]
    proprietaire[nom] = function (...)
      local r = table.pack(pcall(ancien, ...))
      pcall(ecrire_reperes)
      if not r[1] then error(r[2], 0) end
      return table.unpack(r, 2, r.n)
    end
    proprietaire["_sync_wrapped_" .. nom] = true
    return true
  end
  accroche = envelopper_finish(SILE, "finish") or accroche
  pcall(function ()
    local coeur = require("core.sile")
    accroche = envelopper_finish(coeur, "finish") or accroche
  end)
  if not accroche then
    io.stderr:write("sync : impossible d'accrocher la fin de SILE\n")
  end
end

function M.activer ()
  local ok, err = pcall(installer)
  if not ok then
    io.stderr:write("sync : module désactivé : " .. tostring(err) .. "\n")
  end
end

return M
