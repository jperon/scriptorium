-- Repères source ↔ PDF pour la synchronisation de l'interface web.
--
-- Chargé dans une gravure SILE (SCRIPTORIUM_SYNC=1). Étiquette les nœuds
-- avec leur source (fichier, ligne) à la réception par le compositeur, puis
-- note la position de chaque boîte verticale dessinée. Écrit
-- <sortie>.sync.json à côté du PDF (écriture atomique).
--
-- Contraintes : n'insère rien dans le flux, ne modifie aucune mesure ; une
-- erreur ici ne doit jamais faire échouer la gravure.

local M = {}
local actif = false

local function appel (obj, nom, ...)
  if type(obj) ~= "table" then return nil end
  local fn = obj[nom]
  if type(fn) ~= "function" then return nil end
  local ok, v = pcall(fn, obj, ...)
  if ok then return v end
  return nil
end

local function nombre (x)
  if type(x) == "number" then return x end
  if type(x) == "table" then return appel(x, "tonumber") end
  return nil
end

local function reel (chemin)
  if not chemin or chemin == "" then return nil end
  local ok, r = pcall(unix.realpath, chemin)
  if ok and type(r) == "string" and r ~= "" then return r end
  return chemin
end

local function preparer_base (base)
  local b = reel(base) or base or ""
  if b ~= "" and b:sub(-1) ~= "/" then b = b .. "/" end
  return b
end

local function nouveau_relatif (base)
  local b = preparer_base(base)
  local cache = {}
  return function (fichier)
    if not fichier or fichier == "" then return nil end
    local c = cache[fichier]
    if c ~= nil then return c or nil end
    local r
    if fichier:match("^/zip/") then
      r = false
    else
      local f = reel(fichier) or fichier
      if b ~= "" and f:sub(1, #b) == b then
        r = f:sub(#b + 1)
      elseif not fichier:match("^/") and not fichier:match("^%.%.") then
        r = fichier
      else
        r = false
      end
    end
    cache[fichier] = r
    return r or nil
  end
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

local function source_courante (relatif)
  if not SILE then return nil end
  local cpf = SILE.currentlyProcessingFile
  if SILE.traceStack then
    local pile = SILE.traceStack
    -- Cadre le plus profond appartenant au document (fichier inclus compris).
    for i = #pile, 1, -1 do
      local cadre = pile[i]
      local lno = cadre.lno
      local fichier = cadre.file or cpf
      if lno and fichier and fichier ~= "" then
        local f = relatif(fichier)
        if f then return { f = f, l = lno } end
      end
    end
    -- Fichier en cours connu mais ligne absente de la pile.
    if cpf then
      local dl = derniere.l
      if dl and derniere.f then
        local dc = reel(derniere.f) or derniere.f
        local cc = reel(cpf) or cpf
        if dc == cc or derniere.f == cpf then
          local f = relatif(derniere.f)
          if f then return { f = f, l = dl } end
        end
      end
      local f = relatif(cpf)
      if f then return { f = f, l = 1 } end
    end
  end
  if derniere.l and derniere.f then
    local f = relatif(derniere.f)
    if f then return { f = f, l = derniere.l } end
  end
  if cpf then
    local f = relatif(cpf)
    if f then return { f = f, l = 1 } end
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
  local enfants = noeud.nodes
  if type(enfants) == "table" then
    for i = 1, #enfants do
      local s = source_noeud(enfants[i])
      if s then return s end
    end
  end
  for _, cle in ipairs({ "replacement", "postbreak", "prebreak" }) do
    local s = source_noeud(noeud[cle])
    if s then return s end
  end
  if noeud.options and noeud.selected then
    return source_noeud(noeud.options[noeud.selected])
  end
  return nil
end

local function json_chaine (s)
  s = tostring(s)
  s = s:gsub("\\", "\\\\"):gsub('"', '\\"')
  s = s:gsub("[\0-\31]", function (c)
    return string.format("\\u%04x", string.byte(c))
  end)
  return '"' .. s .. '"'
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

  local relatif = nouveau_relatif((lfs and lfs.currentdir and lfs.currentdir()) or ".")
  local reperes = {}
  local page = 1

  local cadres_contenu
  local cadres_contenu_verifie = false

  local function cadre_de_contenu (frame)
    if not frame then return true end
    if not cadres_contenu_verifie then
      cadres_contenu_verifie = true
      local ok_c, res = pcall(function ()
        local classe = SILE.documentState and SILE.documentState.documentClass
        local pt = classe and classe.pageTemplate
        local premier = pt and pt.firstContentFrame
        if type(premier) == "string" then
          premier = pt.frames and pt.frames[premier] or nil
        end
        if type(premier) ~= "table" then return nil end
        local ensemble = {}
        local courant = premier
        local vu = {}
        while type(courant) == "table" do
          local id = courant.id
          if type(id) ~= "string" or vu[id] then break end
          vu[id] = true
          ensemble[id] = true
          local suivant = courant.next
          if type(suivant) == "string" then
            courant = pt.frames and pt.frames[suivant] or nil
          elseif type(suivant) == "table" then
            courant = suivant
          else
            courant = nil
          end
        end
        if next(ensemble) == nil then return nil end
        return ensemble
      end)
      if ok_c then cadres_contenu = res end
    end
    if not cadres_contenu then return true end
    local id = frame.id
    if type(id) ~= "string" then return true end
    return cadres_contenu[id] == true
  end

  local function enregistrer (typesetter, boite)
    local ok, err = pcall(function ()
      if not boite or type(boite) ~= "table" then return end
      local src = source_noeud(boite)
      if not src then return end
      local frame = typesetter and typesetter.frame
      if not frame or not frame.state then return end
      if not cadre_de_contenu(frame) then return end
      local x = nombre(frame.state.cursorX)
      local y = nombre(frame.state.cursorY)
      if not x or not y then return end
      local h = (nombre(boite.height) or 0) + (nombre(boite.depth) or 0)
      if h <= 0 then return end
      local w = nombre(boite.width)
      if not w or w == 0 then
        w = nombre(appel(frame, "getLineWidth")) or nombre(appel(frame, "lineWidth"))
      end
      if not w or w <= 0 then
        local left = type(frame.left) == "function" and nombre(appel(frame, "left")) or nombre(frame.left)
        local right = type(frame.right) == "function" and nombre(appel(frame, "right")) or nombre(frame.right)
        if left and right then w = right - left end
      end
      if not w or w <= 0 then w = 0 end
      reperes[#reperes + 1] = { p = page, x = x, y = y, w = w, h = h, f = src.f, l = src.l }
    end)
    if not ok then SU.debug("sync", "repère ignoré : " .. tostring(err)) end
  end

  -- Suivre la dernière position AST (texte nu : pas de lno dans la pile).
  pcall(function ()
    local ancien = SILE.process
    if type(ancien) == "function" and not SILE._sync_wrapped_process then
      SILE.process = function (ast)
        if type(ast) == "table" then
          if ast.lno then noter_derniere(ast.file, ast.lno) end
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
        return ancien(ast)
      end
      SILE._sync_wrapped_process = true
    end
  end)

  pcall(function ()
    local ancien = SILE.call
    if type(ancien) == "function" and not SILE._sync_wrapped_call then
      SILE.call = function (command, options, content)
        if type(content) == "table" and content.lno then
          noter_derniere(content.file, content.lno)
        end
        return ancien(command, options, content)
      end
      SILE._sync_wrapped_call = true
    end
  end)

  local function envelopper_poussee (proto, nom)
    if not proto or type(proto[nom]) ~= "function" then return end
    if proto["_sync_wrapped_" .. nom] then return end
    local ancien = proto[nom]
    proto[nom] = function (self, noeud, ...)
      local ok, src = pcall(source_courante, relatif)
      if ok and src and type(noeud) == "table" and noeud._sync == nil then
        noeud._sync = src
      end
      return ancien(self, noeud, ...)
    end
    proto["_sync_wrapped_" .. nom] = true
  end

  local function envelopper_shape (proto)
    if not proto or type(proto.shape) ~= "function" then return end
    local ancien = proto.shape
    proto.shape = function (self)
      local resultat = ancien(self)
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

  pcall(function () envelopper_shape(SILE.types.node.unshaped) end)
  pcall(function () envelopper_shape(SILE.types.node.nnode) end)

  pcall(function ()
    local base_ts = SILE.typesetters.base
    envelopper_poussee(base_ts, "pushHorizontal")
    envelopper_poussee(base_ts, "pushVertical")
    local def_ts = SILE.typesetters.default
    if def_ts and def_ts ~= base_ts then
      envelopper_poussee(def_ts, "pushHorizontal")
      envelopper_poussee(def_ts, "pushVertical")
    end
  end)

  pcall(function ()
    local sortie = SILE.outputter
    if sortie and type(sortie.newPage) == "function" then
      local ancien = sortie.newPage
      sortie.newPage = function (self, ...)
        local r = ancien(self, ...)
        page = page + 1
        return r
      end
    end
  end)

  pcall(function ()
    local vbox = SILE.types.node.vbox
    if vbox and type(vbox.outputYourself) == "function" then
      local ancien = vbox.outputYourself
      vbox.outputYourself = function (self, typesetter, line)
        pcall(enregistrer, typesetter, self)
        return ancien(self, typesetter, line)
      end
    end
  end)

  local function ecrire_reperes ()
    local ok, err = pcall(function ()
      local sortie_nom = SILE.outputFilename
      if (not sortie_nom or sortie_nom == "") and SILE.outputter then
        sortie_nom = appel(SILE.outputter, "getOutputFilename")
      end
      if not sortie_nom or sortie_nom == "" or sortie_nom == "/dev/null" then return end
      local morceaux = { "[" }
      for i = 1, #reperes do
        local r = reperes[i]
        if i > 1 then morceaux[#morceaux + 1] = "," end
        morceaux[#morceaux + 1] = string.format(
          '{"p":%d,"x":%.3f,"y":%.3f,"w":%.3f,"h":%.3f,"f":%s,"l":%d}',
          r.p, r.x, r.y, r.w, r.h, json_chaine(r.f), r.l)
      end
      morceaux[#morceaux + 1] = "]"
      local chemin = sortie_nom .. ".sync.json"
      local ecrit = ecrire_atomique(chemin, table.concat(morceaux))
      io.stderr:write("sync : " .. tostring(#reperes) .. " repères -> " .. chemin .. (ecrit and "" or " (échec)") .. "\n")
    end)
    if not ok then
      io.stderr:write("sync : écriture des repères impossible : " .. tostring(err) .. "\n")
    end
  end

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

  local accroche = envelopper_finish(SILE, "finish")
  pcall(function ()
    accroche = envelopper_finish(require("core.sile"), "finish") or accroche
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
