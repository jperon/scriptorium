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

function M.reglages (racine, nom)
  local texte = lire(M.dossier(racine, nom) .. "/reglages.json")
  if not texte then
    M.refus("document inconnu : " .. nom, 404)
  end
  local r = assert(DecodeJson(texte))
  for _, cle in ipairs({ "sections", "periodes", "jours", "exclues", "options" }) do
    r[cle] = r[cle] or {}
  end
  return r
end

function M.enregistrer (racine, nom, reglages)
  M.ecrire(M.dossier(racine, nom) .. "/reglages.json", assert(EncodeJson(reglages)))
end

function M.creer (racine, nom, profil)
  local dossier = M.dossier(racine, nom)
  local connu = false
  for _, p in ipairs(M.profils(racine)) do
    connu = connu or p == profil
  end
  if not connu then
    M.refus("profil inconnu.")
  end
  assert(unix.makedirs(racine .. "/documents"))
  if not unix.mkdir(dossier) then
    M.refus("le document « " .. nom .. " » existe déjà.", 409)
  end
  M.enregistrer(racine, nom, {
    profil = profil,
    mode = "sections",
    sections = M.sections_defaut(M.ordo(racine), M.profil(racine, profil)),
    periodes = {},
    jours = {},
    exclues = {},
    options = {},
  })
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
    for _, id in ipairs(reglages.sections) do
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
