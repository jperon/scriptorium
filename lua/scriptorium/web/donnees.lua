-- Données lues par l'interface web (ordo, périodes, profils) et dossiers des
-- documents : <données>/documents/<nom>/ avec reglages.json, etat.json,
-- gravure.log, donnees/ (données dérivées) et livre/ (document écrit).
-- Les fichiers d'origine (cache/, ordo/, profils/) ne sont que lus.

local M = {}

M.TEMPS = "proprium-de-tempore"

-- Erreur destinée à l'utilisateur.
function M.refus (message, code)
  error({ message = message, code = code or 400 }, 0)
end

local function lire (chemin)
  local f = io.open(chemin, "rb")
  if not f then
    return nil
  end
  local s = f:read("a")
  f:close()
  return s
end
M.lire = lire

-- Écriture atomique : un lecteur voit l'ancien contenu ou le nouveau.
function M.ecrire (chemin, contenu)
  local tmp = chemin .. ".tmp" .. unix.getpid()
  local f = assert(io.open(tmp, "wb"))
  assert(f:write(contenu))
  assert(f:close())
  assert(unix.rename(tmp, chemin))
end

local function table_lua (chemin)
  local f = loadfile(chemin)
  if not f then
    M.refus("données illisibles : " .. chemin, 500)
  end
  return f()
end

function M.ordo (racine)
  return table_lua(racine .. "/ordo/ordo.lua")
end

function M.periodes (racine)
  return table_lua(racine .. "/ordo/periodes.lua")
end

function M.profils (racine)
  local r = {}
  local dossier = unix.opendir(racine .. "/profils")
  if dossier then
    for nom in dossier do
      local profil = nom:match("^([%w_-]+)%.lua$")
      if profil then
        r[#r + 1] = profil
      end
    end
  end
  table.sort(r)
  return r
end

function M.profil (racine, nom)
  local connu = false
  for _, p in ipairs(M.profils(racine)) do
    connu = connu or p == nom
  end
  if not connu then
    M.refus("profil inconnu.")
  end
  return table_lua(racine .. "/profils/" .. nom .. ".lua")
end

-- Index de l'ordo : sections et jours par identifiant.
function M.index (ordo)
  local sections, jours = {}, {}
  for _, section in ipairs(ordo.sections) do
    sections[section.id] = section
    for _, jour in ipairs(section.days or {}) do
      jours[jour.key] = { jour = jour, section = section }
    end
  end
  return sections, jours
end

-- Pièces d'un jour : partie et incipit (en-tête « name: » du GABC).
function M.pieces (racine, jour)
  local sqlite = require("lsqlite3")
  local cache = require("gabc_cache")
  local db = sqlite.open(racine .. "/cache/gregobase.sqlite", sqlite.OPEN_READONLY)
  if not db then
    M.refus("cache illisible.", 500)
  end
  local r = {}
  for rang, partie in ipairs(jour.parts or {}) do
    if partie.id then
      local gabc = cache.read_gabc(db, partie.id, racine .. "/") or ""
      local incipit = gabc:match("^name:%s*(.-)%s*;") or gabc:match("\nname:%s*(.-)%s*;")
      r[#r + 1] = { rang = rang, partie = partie.part, id = partie.id, incipit = incipit }
    end
  end
  db:close()
  return r
end

-- Documents -----------------------------------------------------------------

function M.nom_valide (nom)
  return type(nom) == "string" and #nom <= 64 and nom:match("^[a-z0-9-]+$") ~= nil
end

function M.dossier (racine, nom)
  if not M.nom_valide(nom) then
    M.refus("nom de document refusé : lettres minuscules sans accent, chiffres et tirets (64 au plus).")
  end
  return racine .. "/documents/" .. nom
end

function M.documents (racine)
  local r = {}
  local dossier = unix.opendir(racine .. "/documents")
  if dossier then
    for nom in dossier do
      if M.nom_valide(nom) and unix.stat(racine .. "/documents/" .. nom .. "/reglages.json") then
        r[#r + 1] = nom
      end
    end
  end
  table.sort(r)
  return r
end

-- Sections que grave un profil quand rien n'est précisé (règle de livre).
function M.sections_defaut (ordo, profil)
  local r = {}
  for _, section in ipairs(ordo.sections) do
    if not section.optional
      or (section.id == "toni-communes" and (profil.sections or {}).toni_communes == true) then
      r[#r + 1] = section.id
    end
  end
  return r
end

-- Sections jointes d'office à des périodes : Kyriale et tons du Gloria Patri,
-- et les Toni communes si le profil les demande.
function M.annexes_defaut (ordo, profil)
  local r = {}
  for _, id in ipairs(M.sections_defaut(ordo, profil)) do
    if id == "kyriale" or id == "toni-gloria-patri" or id == "toni-communes" then
      r[#r + 1] = id
    end
  end
  return r
end

function M.reglages (racine, nom)
  local texte = lire(M.dossier(racine, nom) .. "/reglages.json")
  if not texte then
    M.refus("document inconnu : " .. nom, 404)
  end
  local r = assert(DecodeJson(texte))
  for _, cle in ipairs({ "sections", "annexes", "periodes", "jours", "exclues", "options" }) do
    r[cle] = r[cle] or {}
  end
  return r
end

function M.enregistrer (racine, nom, reglages)
  M.ecrire(M.dossier(racine, nom) .. "/reglages.json", assert(EncodeJson(reglages)))
end

function M.creer (racine, nom, profil)
  local dossier = M.dossier(racine, nom)
  local valeurs = M.profil(racine, profil)
  assert(unix.makedirs(racine .. "/documents"))
  if not unix.mkdir(dossier) then
    M.refus("le document « " .. nom .. " » existe déjà.", 409)
  end
  local ordo = M.ordo(racine)
  M.enregistrer(racine, nom, {
    profil = profil,
    mode = "sections",
    sections = M.sections_defaut(ordo, valeurs),
    annexes = M.annexes_defaut(ordo, valeurs),
    periodes = {},
    jours = {},
    exclues = {},
    options = {},
  })
end

-- Réglages de mise en page ----------------------------------------------------

M.formats = {
  { "A3", 297, 420 }, { "A4", 210, 297 }, { "B5", 176, 250 }, { "A5", 148, 210 }, { "B6", 125, 176 },
}

-- Champs numériques : bornes et libellé ; une valeur vide laisse le profil.
M.champs = {
  { nom = "largeur", min = 90, max = 420, libelle = "Largeur (mm, format libre)" },
  { nom = "hauteur", min = 120, max = 600, libelle = "Hauteur (mm, format libre)" },
  { nom = "haut", min = 5, max = 60, libelle = "Marge de tête (mm)" },
  { nom = "bas", min = 5, max = 60, libelle = "Marge de pied (mm)" },
  { nom = "gauche", min = 5, max = 60, libelle = "Marge gauche (mm)" },
  { nom = "droite", min = 5, max = 60, libelle = "Marge droite (mm)" },
  { nom = "corps", min = 7, max = 36, libelle = "Corps du texte (pt), titres et index en proportion" },
  { nom = "notation", min = 50, max = 150, libelle = "Taille de la notation et des paroles (% du profil)" },
}

local function nombre (texte, champ)
  local t = texte:gsub(",", ".")
  local n = (t:match("^%d+$") or t:match("^%d+%.%d+$")) and tonumber(t)
  if not n or n < champ.min or n > champ.max then
    M.refus(("%s : nombre de %d à %d attendu."):format(champ.libelle, champ.min, champ.max))
  end
  return n
end

-- Largeur et hauteur du format demandé, ou celles du profil.
function M.format (options, profil)
  if options.format == "libre" then
    return options.largeur or profil.format.width, options.hauteur or profil.format.height
  end
  for _, f in ipairs(M.formats) do
    if f[1] == options.format then
      return f[2], f[3]
    end
  end
  return profil.format.width, profil.format.height
end

-- valeurs : textes reçus, par nom. Rend les options à conserver.
function M.options (valeurs, profil)
  local r = {}
  local format = valeurs.format or ""
  if format ~= "" then
    local connu = format == "libre"
    for _, f in ipairs(M.formats) do
      connu = connu or f[1] == format
    end
    if not connu then
      M.refus("format inconnu.")
    end
    r.format = format
  end
  for _, champ in ipairs(M.champs) do
    local v = valeurs[champ.nom]
    if v and v ~= "" then
      r[champ.nom] = nombre(v, champ)
    end
  end
  if r.format ~= "libre" then
    r.largeur, r.hauteur = nil, nil
  end
  local m = profil.margins
  local l, h = M.format(r, profil)
  if l - (r.gauche or m.left) - (r.droite or m.right) < 70 then
    M.refus("il reste moins de 70 mm de largeur entre les marges.")
  end
  if h - (r.haut or m.top) - (r.bas or m.bottom) < 90 then
    M.refus("il reste moins de 90 mm de hauteur entre les marges.")
  end
  return r
end

-- Réglages de livre.ecrire (sections, jours, periode) pour ce choix.
function M.selection (ordo, reglages)
  local _, jours = M.index(ordo)
  local function liste (t)
    return table.concat(t, ",")
  end
  if reglages.mode == "jours" then
    if #reglages.jours == 0 then
      M.refus("aucun jour choisi.")
    end
    -- Les sections des jours choisis, optionnelles comprises.
    local vues, sections = {}, {}
    for _, cle in ipairs(reglages.jours) do
      local j = jours[cle] or M.refus("jour absent de l'ordo : " .. cle)
      if not vues[j.section.id] then
        vues[j.section.id] = true
        sections[#sections + 1] = j.section.id
      end
    end
    return { sections = liste(sections), jours = liste(reglages.jours) }
  elseif reglages.mode == "periodes" then
    if #reglages.periodes == 0 then
      M.refus("aucune période choisie.")
    end
    local sections = { M.TEMPS }
    for _, id in ipairs(reglages.annexes) do
      if id ~= M.TEMPS then
        sections[#sections + 1] = id
      end
    end
    return {
      periode = liste(reglages.periodes),
      sections = #sections > 1 and liste(sections) or nil,
    }
  end
  if #reglages.sections == 0 then
    M.refus("aucune section choisie.")
  end
  return { sections = liste(reglages.sections) }
end

return M
