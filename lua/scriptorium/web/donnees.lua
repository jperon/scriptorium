-- Données lues par l'interface web (ordo, périodes, profils) et dossiers des
-- documents : <données>/documents/<nom>/ avec reglages.json, etat.json,
-- gravure.log, donnees/ (données dérivées) et livre/ (document écrit).
-- Les fichiers d'origine (cache/, ordo/, profils/) ne sont que lus.

local inclusions = require("scriptorium.inclusions")
local modeles = require("scriptorium.web.modeles")
local repartir_module = require("scriptorium.repartir")
local versions = require("scriptorium.web.versions")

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

-- Création exclusive d'un fichier (vide ou avec contenu) : échoue si le
-- chemin existe déjà, lien symbolique compris.
function M.ecrire_exclusif (chemin, contenu)
  local fd = unix.open(chemin, unix.O_WRONLY | unix.O_CREAT | unix.O_EXCL, 420)
  if not fd then
    return false
  end
  local ok = true
  local pos = 1
  local contenu = contenu or ""
  while pos <= #contenu do
    local n = unix.write(fd, contenu:sub(pos))
    if not n or n <= 0 then
      ok = false
      break
    end
    pos = pos + n
  end
  local ferme = unix.close(fd)
  if not ferme then
    ok = false
  end
  if not ok then
    pcall(unix.unlink, chemin)
  end
  return ok
end

-- Copie atomique d'un fichier par blocs (sans le charger en mémoire).
function M.copier_atomique (source, destination)
  local entree = assert(io.open(source, "rb"))
  local tmp = destination .. ".tmp" .. unix.getpid()
  local sortie = assert(io.open(tmp, "wb"))
  while true do
    local bloc = entree:read(65536)
    if not bloc then
      break
    end
    assert(sortie:write(bloc))
  end
  assert(sortie:close())
  assert(entree:close())
  assert(unix.rename(tmp, destination))
end

local function table_lua (chemin)
  local f = loadfile(chemin)
  if not f then
    M.refus("Les données du modele sont abîmées (" .. chemin .. ") : "
      .. "recopiez le dossier de données d’origine, puis rechargez la page.", 500)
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
    M.refus("Cette grandeur n’existe pas : choisissez-en une dans la liste.")
  end
  return table_lua(racine .. "/profils/" .. nom .. ".lua")
end

-- Nom et format d'un profil, lus dans son fichier : « lutrin — A3, 297 × 420 mm ».
function M.grandeur (racine, nom)
  local ok, profil = pcall(M.profil, racine, nom)
  if not ok or not profil.format then
    return nom
  end
  local l, h = profil.format.width, profil.format.height
  local format = ""
  for _, f in ipairs(M.formats) do
    if f[2] == l and f[3] == h then
      format = f[1] .. ", "
    end
  end
  return ("%s — %s%.14g × %.14g mm"):format(nom, format, l, h)
end

function M.grandeurs (racine)
  local r = {}
  for _, nom in ipairs(M.profils(racine)) do
    r[#r + 1] = { nom, M.grandeur(racine, nom) }
  end
  return r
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
    M.refus("Les chants du modele sont illisibles : recopiez le dossier de "
      .. "données d’origine, puis rechargez la page.", 500)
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

-- Chants du cache : recherche sur le titre (sans accents ni casse, æ = ae),
-- bornée à 50 ; rend nil si le cache du modele est absent.
function M.rechercher_chants (racine, requete)
  local chemin = racine .. "/cache/gregobase.sqlite"
  if not unix.stat(chemin) then
    return nil
  end
  local sqlite = require("lsqlite3")
  local cache = require("gabc_cache")
  local db = sqlite.open(chemin, sqlite.OPEN_READONLY)
  if not db then
    M.refus("Les chants du modele sont illisibles : recopiez le dossier de "
      .. "données d’origine, puis rechargez la page.", 500)
  end
  local normaliser = require("scriptorium.web.documents").normaliser_recherche
  local requete_normale = normaliser(requete)
  local r = {}
  if requete_normale ~= "" then
    local mots = {}
    for mot in requete_normale:gmatch("%S+") do
      mots[#mots + 1] = mot
    end
    local stmt = assert(db:prepare(
      "SELECT id, title, usage FROM chants WHERE title IS NOT NULL AND title <> '' "
      .. "ORDER BY title COLLATE NOCASE, id"))
    for row in stmt:nrows() do
      if #r < 50 then
        local titre = tostring(row.title or "")
        local net = normaliser(titre)
        local correspond = true
        for _, mot in ipairs(mots) do
          if not net:find(mot, 1, true) then
            correspond = false
            break
          end
        end
        if correspond then
          local genre = row.usage
          if genre == nil or genre == "" then
            local gabc = cache.read_gabc(db, row.id, racine .. "/")
            if gabc then
              local entete = gabc:match("^(.-)\n%%") or gabc
              local office = entete:match("office%-part%s*:%s*([^;\n]*)")
              if office then
                genre = office:match("^%s*(.-)%s*$")
              end
            end
          end
          r[#r + 1] = { id = tostring(row.id), titre = titre, genre = genre or "" }
        end
      end
    end
    stmt:finalize()
  end
  db:close()
  return r
end

-- Chant du cache par identifiant, avec sa correction locale éventuelle
-- (gabc_cache.read_gabc) ; rend nil s'il est absent.
function M.gabc_du_cache (racine, id)
  local chemin = racine .. "/cache/gregobase.sqlite"
  if not unix.stat(chemin) then
    return nil
  end
  local sqlite = require("lsqlite3")
  local cache = require("gabc_cache")
  local db = sqlite.open(chemin, sqlite.OPEN_READONLY)
  if not db then
    M.refus("Les chants du modele sont illisibles : recopiez le dossier de "
      .. "données d’origine, puis rechargez la page.", 500)
  end
  local id_num = tonumber(id) or id
  local trouve = false
  local titre, usage
  local stmt = db:prepare("SELECT title, usage FROM chants WHERE id = ?")
  if stmt then
    stmt:bind_values(id_num)
    for row in stmt:nrows() do
      trouve = true
      titre = row.title
      usage = row.usage
    end
    stmt:finalize()
  end
  if not trouve then
    db:close()
    return nil
  end
  local gabc, source = cache.read_gabc(db, id_num, racine .. "/")
  db:close()
  if not gabc or gabc:match("^%s*$") then
    return nil
  end
  return { gabc = gabc, source = source, titre = titre, usage = usage }
end

-- Documents -----------------------------------------------------------------

function M.nom_valide (nom)
  return type(nom) == "string" and #nom <= 64 and nom:match("^[a-z0-9-]+$") ~= nil
end

function M.dossier (racine, nom)
  if not M.nom_valide(nom) then
    M.refus("nom de document refusé : revenez à l’accueil et ouvrez le document depuis la liste.")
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

-- Supprime un dossier et son contenu, sans suivre les liens symboliques.
function M.supprimer_dossier (chemin)
  local etat = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
  if not etat then
    return
  end
  local mode = etat:mode()
  if unix.S_ISDIR(mode) then
    local dossier = unix.opendir(chemin)
    if dossier then
      for nom in dossier do
        if nom ~= "." and nom ~= ".." then
          M.supprimer_dossier(chemin .. "/" .. nom)
        end
      end
    end
    unix.rmdir(chemin)
  else
    unix.unlink(chemin)
  end
end

local function creer_dossier (chemin)
  if not unix.stat(chemin) then
    assert(unix.makedirs(chemin))
  end
end

-- Copie un dossier (fichiers et sous-dossiers) ; ignorer(relatif, est_dossier)
-- peut écarter une entrée.
function M.copier_arbre (source, cible, ignorer, relatif)
  relatif = relatif or ""
  local etat = unix.stat(source, unix.AT_SYMLINK_NOFOLLOW)
  if not etat then
    return
  end
  local mode = etat:mode()
  if unix.S_ISLNK(mode) then
    local reel = unix.stat(source)
    if not reel then
      return
    end
    mode = reel:mode()
  end
  if unix.S_ISDIR(mode) then
    if ignorer and ignorer(relatif, true) then
      return
    end
    creer_dossier(cible)
    local dossier = unix.opendir(source)
    if not dossier then
      return
    end
    local noms = {}
    for nom in dossier do
      if nom ~= "." and nom ~= ".." then
        noms[#noms + 1] = nom
      end
    end
    table.sort(noms)
    for _, nom in ipairs(noms) do
      local r = relatif == "" and nom or (relatif .. "/" .. nom)
      M.copier_arbre(source .. "/" .. nom, cible .. "/" .. nom, ignorer, r)
    end
  elseif unix.S_ISREG(mode) then
    if ignorer and ignorer(relatif, false) then
      return
    end
    creer_dossier(cible:match("^(.*)/[^/]*$") or ".")
    M.copier_atomique(source, cible)
    unix.chmod(cible, mode & 4095)
  end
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
    M.refus("Le document « " .. nom .. " » n’existe pas ou a été mis à la corbeille : "
      .. "revenez à l’accueil.", 404)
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

local DONNEES_MODELE = { "cache/gregobase.sqlite", "ordo/ordo.lua",
  "ordo/periodes.lua", "ordo/tons-psaume.lua", "profils", "ressources" }

-- Données nécessaires à un document modele, vérifiées avant de créer son
-- dossier ; un document libre n'en a pas besoin.
function M.verifier_donnees (racine)
  local absentes = {}
  for _, chemin in ipairs(DONNEES_MODELE) do
    if not unix.stat(racine .. "/" .. chemin) then
      absentes[#absentes + 1] = chemin
    end
  end
  if #absentes > 0 then
    M.refus("Le modele ne peut pas être composé : données absentes (" .. table.concat(absentes, ", ")
      .. "). Copiez-les dans le dossier de données, ou choisissez un autre modèle.")
  end
end

function M.type (reglages)
  return reglages.type == "libre" and "libre" or "modele"
end

-- Réglages de départ d'un modele.
local function reglages_modele (racine, choix, valeurs)
  local ordo = M.ordo(racine)
  return {
    type = "modele",
    titre = choix.titre,
    profil = choix.profil,
    mode = choix.mode or "sections",
    sections = M.sections_defaut(ordo, valeurs),
    annexes = M.annexes_defaut(ordo, valeurs),
    periodes = {},
    jours = {},
    exclues = {},
    options = {},
  }
end

-- choix : genre (« modele » par défaut ou « libre »), profil et mode
-- (modele), source (libre), titre (facultatif).
function M.creer (racine, nom, choix)
  local dossier = M.dossier(racine, nom)
  local genre = choix.genre or "modele"
  if genre ~= "modele" and genre ~= "libre" then
    M.refus("Ce genre de document n’existe pas : choisissez un modèle dans la liste.")
  end
  local valeurs
  if genre == "modele" then
    M.verifier_donnees(racine)
    valeurs = M.profil(racine, choix.profil)
  end
  assert(unix.makedirs(racine .. "/documents"))
  if not unix.mkdir(dossier) then
    M.refus("Le document « " .. nom .. " » existe déjà : choisissez un autre nom.", 409)
  end
  if genre == "libre" then
    local reglages = { type = "libre", titre = choix.titre }
    local e = M.editable(reglages)
    assert(unix.mkdir(dossier .. "/" .. e.dossier))
    M.enregistrer_editable(racine, nom, choix.source or modeles.exemple, reglages)
    M.enregistrer(racine, nom, reglages)
  else
    M.enregistrer(racine, nom, reglages_modele(racine, choix, valeurs))
  end
end

-- Document éditable (document libre ou modele créé) ------------------------

-- Dit où est le texte d'un document éditable : dossier, source, PDF. Un
-- modele sans « cree » est encore en préparation : il n'a pas de texte
-- modifiable.
function M.editable (reglages)
  if M.type(reglages) == "libre" then
    return { dossier = "libre", source = "document.sil", pdf = "document.pdf" }
  end
  if reglages and reglages.cree == true then
    return { dossier = "livre", source = "livre.sil", pdf = "livre.pdf" }
  end
end

function M.dossier_editable (racine, nom, reglages)
  local e = M.editable(reglages)
  if not e then
    M.refus("Ce modele est encore en préparation : créez-le d’abord.")
  end
  return M.dossier(racine, nom) .. "/" .. e.dossier
end

-- Empreinte du texte enregistré (petit fichier à côté de reglages.json), et
-- de celui qui part à la gravure (etat.json) : pas de relecture du source à
-- chaque interrogation d'état.
function M.empreinte (source)
  return EncodeHex(Sha256(source))
end

function M.fichier_empreinte (racine, nom)
  return M.dossier(racine, nom) .. "/texte.sha256"
end

function M.ecrire_empreinte (racine, nom, empreinte)
  if empreinte then
    M.ecrire(M.fichier_empreinte(racine, nom), empreinte .. "\n")
  end
end

function M.enregistrer_empreinte (racine, nom, source)
  M.ecrire_empreinte(racine, nom, M.empreinte(source))
end

function M.lire_empreinte (racine, nom)
  local texte = M.lire(M.fichier_empreinte(racine, nom))
  return texte and texte:match("^%x+") or nil
end

function M.maj_empreinte (racine, nom, reglages)
  local e = M.editable(reglages)
  if e then
    M.ecrire_empreinte(racine, nom, M.empreinte_editable(racine, nom, reglages))
  end
end

-- Chemin d'un fragment ou du maître dans le dossier éditable.
function M.chemin_editable (racine, nom, reglages, partie)
  local e = M.editable(reglages)
  return M.dossier_editable(racine, nom, reglages) .. "/" .. (partie or e.source)
end

-- Dossier des sorties d'un fragment : gravures/<chemin sous partes/ sans
-- .sil>/ dans le dossier éditable.
function M.dossier_partie (racine, nom, reglages, partie)
  return M.dossier_editable(racine, nom, reglages) .. "/gravures/"
    .. inclusions.chemin_gravure(partie)
end

-- Dossier de l'état, du journal et de l'aperçu : le document pour le maître,
-- le dossier gravures/… pour un fragment.
function M.dossier_etat (racine, nom, partie, reglages)
  if not partie or partie == "" then
    return M.dossier(racine, nom)
  end
  reglages = reglages or M.reglages(racine, nom)
  return M.dossier_partie(racine, nom, reglages, partie)
end

-- Valide le chemin d'un fragment/partition et vérifie qu'il existe.
function M.valider_partie (racine, nom, reglages, partie)
  if not partie or partie == "" then
    return nil
  end
  local e = M.editable(reglages)
  if not e then
    M.refus("Ce document n’a pas de texte à modifier.", 400)
  end
  local base = M.dossier_editable(racine, nom, reglages)
  local ext = partie:match("(%.[^./]+)$")
  local ok_ext = (ext == ".sil" or ext == ".gabc" or ext == ".ly")
  if partie == e.source or not ok_ext or not inclusions.chemin_valide(base, partie, nil, ext) then
    M.refus("Chemin de fragment invalide : il doit être relatif au document, en segments "
      .. "de lettres, chiffres, points, tirets et soulignés sans point initial, finir par "
      .. ".sil, .gabc ou .ly et rester dans le dossier du document.", 400)
  end
  local etat = unix.stat(base .. "/" .. partie)
  if not etat or not unix.S_ISREG(etat:mode()) then
    M.refus("Ce fragment n’existe plus : « " .. partie .. " ». Revenez au livre en retirant "
      .. "« partie » de l’adresse, ou vérifiez que le fichier n’a pas été retiré ou renommé.", 404)
  end
  return partie
end

function M.lire_editable (racine, nom, reglages, partie)
  local e = M.editable(reglages)
  local rel = partie or e.source
  return M.lire(M.dossier_editable(racine, nom, reglages) .. "/" .. rel) or ""
end

local chargeur

local EXTENSIONS_FICHIERS = { [".gabc"] = "chant", [".ly"] = "partition" }

function M.extension_fichier (fichier)
  if type(fichier) ~= "string" then return nil end
  local ext = fichier:match("(%.[^./]+)$")
  if ext and EXTENSIONS_FICHIERS[ext] then return ext end
  return nil
end

-- Valide un fichier source cité (gabc ou ly) d'un niveau. Rend la citation
-- trouvée ; 400 si invalide ou non cité, 404 s'il manque.
function M.valider_fichier (racine, nom, reglages, partie, fichier)
  if not fichier or fichier == "" then
    return nil
  end
  local e = M.editable(reglages)
  if not e then
    M.refus("Ce document n’a pas de texte à modifier.", 400)
  end
  local ext = M.extension_fichier(fichier)
  if not ext then
    M.refus("Chemin de fichier invalide : extension attendue .gabc ou .ly.", 400)
  end
  local base = M.dossier_editable(racine, nom, reglages)
  if not inclusions.chemin_valide(base, fichier, nil, ext) then
    local nom_type = EXTENSIONS_FICHIERS[ext]
    M.refus("Chemin de " .. nom_type .. " invalide : il doit être relatif au document, en segments "
      .. "de lettres, chiffres, points, tirets et soulignés sans point initial, finir par "
      .. ext .. " et rester dans le dossier du document.", 400)
  end
  local source = M.lire_editable(racine, nom, reglages, partie)
  local trouve
  if ext == ".gabc" then
    for _, piece in ipairs(inclusions.cantus(source)) do
      if piece.source == fichier then trouve = piece; break end
    end
    if not trouve then
      M.refus("Ce chant n’est pas cité par le niveau ouvert : ouvrez-le depuis le plan ou le texte.", 400)
    end
  else
    for _, c in ipairs(inclusions.citations_ly(source)) do
      if c.source == fichier then trouve = c; break end
    end
    if not trouve then
      M.refus("Cette partition n’est pas citée par le niveau ouvert : ouvrez-la depuis le plan ou le texte.", 400)
    end
  end
  local etat = unix.stat(base .. "/" .. fichier)
  if not etat or not unix.S_ISREG(etat:mode()) then
    local article = (ext == ".gabc") and "Ce chant" or "Cette partition"
    M.refus(article .. " n’existe plus : « " .. fichier .. " ». Revenez au niveau qui la cite.", 404)
  end
  return trouve
end

-- Citations d'un fichier .gabc ou .ly dans tout le document (maître compris).
-- Rend une liste de { f = chemin_sil, l = ligne } ; le nombre s'en déduit.
function M.citations_fichier (racine, nom, reglages, fichier)
  local e = M.editable(reglages)
  if not e or not fichier or fichier == "" then
    return {}
  end
  local base = M.dossier_editable(racine, nom, reglages)
  local lire_info = chargeur(base)
  local analyse = inclusions.parcourir_inspecte(e.source, function (rel)
    local info = lire_info(rel)
    if not info then
      return nil
    end
    return info.inclusions
  end)
  local est_ly = fichier:match("%.ly$") ~= nil or fichier:match("%.ily$") ~= nil
  local r = {}
  for _, rel in ipairs(analyse.ordre) do
    local info = lire_info(rel)
    if info then
      if est_ly then
        for _, c in ipairs(inclusions.citations_ly(info.contenu or "")) do
          if c.source == fichier then
            r[#r + 1] = { f = rel, l = c.ligne }
          end
        end
      else
        for _, piece in ipairs(inclusions.cantus(info.contenu or "")) do
          if piece.source == fichier then
            r[#r + 1] = { f = rel, l = piece.ligne }
          end
        end
      end
    end
  end
  return r
end

function M.autres_jours_gabc (racine, nom, reglages, partie, fichier)
  local citations = M.citations_fichier(racine, nom, reglages, fichier)
  local courant = partie or (M.editable(reglages) or {}).source
  local n = 0
  for _, c in ipairs(citations) do
    if c.f ~= courant then
      n = n + 1
    end
  end
  return n
end

function M.lire_fichier (racine, nom, reglages, fichier)
  local base = M.dossier_editable(racine, nom, reglages)
  return M.lire(base .. "/" .. fichier) or ""
end

function M.enregistrer_fichier (racine, nom, source, reglages, fichier, options)
  if #source > M.TAILLE_TEXTE_MAX then
    M.refus("Le texte est trop long (1 Mo au plus) : répartissez-le en plusieurs documents.")
  end
  local brut = type(options) == "table" and options.brut == true
  local sans_ecraser = type(options) == "table" and options.sans_ecraser == true
  if not brut then
    source = source:gsub("\r\n", "\n"):gsub("\r", "\n")
  end
  local base = M.dossier_editable(racine, nom, reglages)
  local chemin = base .. "/" .. fichier
  if sans_ecraser and unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW) then
    return false
  end
  local ancien = M.lire(chemin)
  if ancien ~= nil and ancien ~= source then
    pcall(versions.garder, base, fichier, ancien,
      type(options) == "table" and options.forcer == true)
  end
  if sans_ecraser then
    if not M.ecrire_exclusif(chemin, source) then
      if unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW) then
        return false
      end
      M.refus("Écriture du fichier impossible : le dossier du document n’est pas inscriptible.", 500)
    end
  else
    M.ecrire(chemin, source)
  end
  M.maj_empreinte(racine, nom, reglages)
  return true
end

-- Redbean traite chaque connexion dans un processus fils : un cache Lua
-- n'est pas partagé d'une requête à l'autre. On lit donc chaque fichier une
-- seule fois par requête et l'on calcule empreintes et inclusions ensemble.
-- Charge les informations d'un fichier du dossier éditable, une seule fois
-- par appelant ; infos[rel] vaut false quand le fichier est absent ou hors du
-- dossier. Les dossiers parents sont résolus une fois (réels mis en cache) et
-- seuls les fichiers qui sont des liens symboliques sont résolus à leur tour.
-- Les GABC cités par les \cantus sont chargés de même, pour leur empreinte.
chargeur = function (base)
  local infos, gabcs = {}, {}
  local reels = {}
  local function resoudre (chemin)
    local r = reels[chemin]
    if r == nil then
      r = unix.realpath(chemin) or false
      reels[chemin] = r
    end
    return r or nil
  end
  local racine_reelle = resoudre(base)
  local prefixe
  if racine_reelle then
    prefixe = racine_reelle:sub(-1) == "/" and racine_reelle or (racine_reelle .. "/")
  end
  local function dedans (chemin_reel)
    return racine_reelle ~= nil
      and (chemin_reel == racine_reelle or chemin_reel:sub(1, #prefixe) == prefixe)
  end
  local function autorise (rel, extension)
    if not racine_reelle
      or not inclusions.chemin_relatif_valide(rel, extension) then
      return false
    end
    local parent = rel:match("^(.*)/[^/]+$") or ""
    local chemin_parent = parent == "" and base or (base .. "/" .. parent)
    local reel_parent = resoudre(chemin_parent)
    if reel_parent and not dedans(reel_parent) then
      return false
    end
    local chemin = base .. "/" .. rel
    local etat = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
    if not etat then
      return false
    end
    local mode = etat:mode()
    if unix.S_ISLNK(mode) then
      local reel = resoudre(chemin)
      if not reel or not dedans(reel) then
        return false
      end
      etat = unix.stat(chemin)
      if not etat or not unix.S_ISREG(etat:mode()) then
        return false
      end
    elseif not unix.S_ISREG(mode) then
      return false
    end
    return true
  end
  local function lire_info (rel)
    local connu = infos[rel]
    if connu ~= nil then
      return connu or nil
    end
    if not autorise(rel, ".sil") then
      infos[rel] = false
      return nil
    end
    local contenu = M.lire(base .. "/" .. rel)
    if contenu == nil then
      infos[rel] = false
      return nil
    end
    local info = {
      contenu = contenu,
      sha = M.empreinte(contenu),
      inclusions = inclusions.lister(contenu),
      sources = inclusions.sources_cantus(contenu),
    }
    infos[rel] = info
    return info
  end
  local function lire_gabc (rel)
    local connu = gabcs[rel]
    if connu ~= nil then
      return connu or nil
    end
    if not autorise(rel, ".gabc") then
      gabcs[rel] = false
      return nil
    end
    local contenu = M.lire(base .. "/" .. rel)
    if contenu == nil then
      gabcs[rel] = false
      return nil
    end
    local info = { sha = M.empreinte(contenu) }
    gabcs[rel] = info
    return info
  end
  local lys = {}
  local function lire_ly (rel)
    local connu = lys[rel]
    if connu ~= nil then
      return connu or nil
    end
    local ext = rel:match("(%.[^./]+)$")
    if not (ext == ".ly" or ext == ".ily") or not autorise(rel, ext) then
      lys[rel] = false
      return nil
    end
    local contenu = M.lire(base .. "/" .. rel)
    if contenu == nil then
      lys[rel] = false
      return nil
    end
    local info = { sha = M.empreinte(contenu), contenu = contenu, includes = inclusions.includes_ly(contenu) }
    lys[rel] = info
    return info
  end
  return lire_info, lire_gabc, lire_ly
end

-- L'aperçu est en retard quand l'empreinte actuelle diffère de celle que la
-- gravure a retenue (texte_sha256 dans etat.json).
function M.est_perime (empreinte, etat)
  return etat ~= nil and etat.texte_sha256 ~= nil
    and empreinte ~= etat.texte_sha256
end

local function normaliser_chemin_rel (base, rel)
  local chemin = (base ~= "" and (base .. "/" .. rel) or rel)
  local parts = {}
  for seg in chemin:gmatch("[^/]+") do
    if seg == ".." then
      if #parts == 0 then
        return nil
      end
      table.remove(parts)
    elseif seg ~= "." and seg ~= "" then
      parts[#parts + 1] = seg
    end
  end
  return table.concat(parts, "/")
end

-- Empreinte d'un niveau : le fichier lui-même et tous les fragments qu'il
-- atteint ; pour une partie, le préambule du maître compte aussi. Sans
-- inclusion, c'est le SHA-256 du fichier seul.
function M.empreinte_editable (racine, nom, reglages, partie)
  local e = M.editable(reglages)
  local base = M.dossier_editable(racine, nom, reglages)
  local depart = partie or e.source
  local lire_info, lire_gabc, lire_ly = chargeur(base)
  local hashs = {}
  local preambule
  if depart ~= e.source then
    local maitre = lire_info(e.source)
    if maitre then
      preambule = inclusions.preamble(maitre.contenu)
    end
  end
  local function lire_texte (rel)
    local info = lire_info(rel)
    return info and info.contenu or nil
  end
  local function collecter_ly (rel, vus)
    local info = lire_ly(rel)
    if not info or vus[rel] then
      return
    end
    vus[rel] = true
    hashs[rel] = info.sha
    local dir = rel:match("^(.*)/[^/]+$") or ""
    for _, inc in ipairs(info.includes or {}) do
      local cible = normaliser_chemin_rel(dir, inc)
      if cible and inclusions.chemin_valide(base, cible, nil, "." .. (cible:match("%.([^./]+)$") or "")) then
        collecter_ly(cible, vus)
      end
    end
  end
  if inclusions.est_partition_source(depart) then
    local info = depart:match("%.gabc$") and lire_gabc(depart) or lire_ly(depart)
    if info then
      hashs[depart] = info.sha
    end
    if depart:match("%.ly$") then
      collecter_ly(depart, {})
    end
    local commande = inclusions.trouver_commande_partition(e.source, depart, lire_texte, M.type(reglages))
    local morceaux = { preambule or "", "\0partition\0", depart, "\0", (hashs[depart] or ""), "\0cmd\0", (commande or "") }
    local noms = {}
    for k in pairs(hashs) do
      noms[#noms + 1] = k
    end
    table.sort(noms)
    for _, k in ipairs(noms) do
      if k ~= depart then
        morceaux[#morceaux + 1] = "\0" .. k .. "\0" .. hashs[k]
      end
    end
    return M.empreinte(table.concat(morceaux))
  end
  local analyse = inclusions.parcourir_inspecte(depart, function (rel)
    local info = lire_info(rel)
    if not info then
      return nil
    end
    hashs[rel] = info.sha
    return info.inclusions
  end)
  local gabc = inclusions.ajouter_gabc(analyse, function (rel)
    local info = lire_info(rel)
    return info and info.sources or nil
  end)
  for _, source in ipairs(gabc) do
    local info = lire_gabc(source)
    if info then
      hashs[source] = info.sha
    end
  end
  local ly_vus = {}
  for _, rel in ipairs(analyse.ordre) do
    local info = lire_info(rel)
    if info then
      for _, src in ipairs(inclusions.sources_ly(info.contenu)) do
        collecter_ly(src, ly_vus)
      end
    end
  end
  return inclusions.combiner(analyse, hashs, M.empreinte, preambule)
end

-- Arbre des \include depuis le maître, dans leur ordre : nœud { partie, titre,
-- enfants, _empreinte }, sans partie pour le maître ; manquant = true pour un
-- fragment absent ; un cycle s'arrête. Chaque fichier n'est lu qu'une fois
-- par requête et l'empreinte d'un nœud réutilise ces lectures.
function M.arbre_document (racine, nom, reglages, titre_racine)
  local e = M.editable(reglages)
  if not e then
    M.refus("Ce document n’a pas de texte à modifier : créez d’abord le modele.")
  end
  local base = M.dossier_editable(racine, nom, reglages)
  local lire_info, lire_gabc = chargeur(base)
  local hashs = {}
  local function charger (rel)
    local info = lire_info(rel)
    if info then
      hashs[rel] = info.sha
    end
    return info
  end
  local function charger_gabc (sources)
    for _, source in ipairs(sources or {}) do
      local info = lire_gabc(source)
      if info then
        hashs[source] = info.sha
      end
    end
  end
  local maitre = charger(e.source)
  local preambule = maitre and inclusions.preamble(maitre.contenu) or ""
  local empreintes = {}
  local function empreinte_de (rel, avec_preambule)
    local cle = (avec_preambule and "p\0" or "m\0") .. rel
    local valeur = empreintes[cle]
    if valeur == nil then
      local info = charger(rel)
      if not info then
        return nil
      end
      if #info.inclusions == 0 then
        local gabc = info.sources or {}
        charger_gabc(gabc)
        valeur = inclusions.combiner_fichier(rel, info.sha, M.empreinte,
          avec_preambule and preambule or nil, gabc, hashs)
      else
        local analyse = inclusions.parcourir_inspecte(rel, function (r)
          local courant = charger(r)
          if not courant then
            return nil
          end
          return courant.inclusions
        end)
        local gabc = inclusions.ajouter_gabc(analyse, function (r)
          local courant = charger(r)
          return courant and courant.sources or nil
        end)
        charger_gabc(gabc)
        valeur = inclusions.combiner(analyse, hashs, M.empreinte,
          avec_preambule and preambule or nil)
      end
      empreintes[cle] = valeur
    end
    return valeur
  end
  local racine_noeud = { titre = titre_racine or "Livre", enfants = { [0] = false } }
  if not maitre then
    return racine_noeud
  end
  racine_noeud._empreinte = empreinte_de(e.source, false)
  racine_noeud.empreinte = maitre.sha
  local pile = { [e.source] = true }
  local function ajouter (parent, inc)
    local rel = inc.chemin
    local info = charger(rel)
    local noeud = {
      partie = rel,
      ligne = inc.ligne,
      empreinte = info and info.sha or nil,
      jour = (info and inclusions.est_jour(info.contenu)) and true or nil,
      titre = inclusions.titre_niveau(info and info.contenu, inc.titre, rel),
      enfants = { [0] = false },
    }
    if not info then
      noeud.manquant = true
    elseif pile[rel] then
      -- Cycle : le nœud s'arrête là, sans enfants.
      noeud._empreinte = empreinte_de(rel, rel ~= e.source)
    else
      noeud._empreinte = empreinte_de(rel, rel ~= e.source)
      pile[rel] = true
      for _, suivante in ipairs(info.inclusions) do
        ajouter(noeud, suivante)
      end
      pile[rel] = nil
    end
    parent.enfants[#parent.enfants + 1] = noeud
  end
  for _, inc in ipairs(maitre.inclusions) do
    ajouter(racine_noeud, inc)
  end
  return racine_noeud
end

function M.enregistrer_editable (racine, nom, source, reglages, partie, options)
  if #source > M.TAILLE_TEXTE_MAX then
    M.refus("Le texte est trop long (1 Mo au plus) : répartissez-le en plusieurs documents.")
  end
  if not (type(options) == "table" and options.brut == true) then
    source = source:gsub("\r\n", "\n"):gsub("\r", "\n")
  end
  local e = M.editable(reglages)
  local rel = partie or e.source
  local base = M.dossier_editable(racine, nom, reglages)
  local chemin = base .. "/" .. rel
  local ancien = M.lire(chemin)
  if ancien ~= nil and ancien ~= source then
    pcall(versions.garder, base, rel, ancien,
      type(options) == "table" and options.forcer == true)
  end
  M.ecrire(chemin, source)
  -- L'empreinte enregistrée est celle du maître (avec ses fragments atteints).
  M.maj_empreinte(racine, nom, reglages)
end

-- Répartition en parties -----------------------------------------------------
--
-- Regroupement facultatif des jours du temporel sous leur période : les
-- périodes (ordo/periodes.lua) n'ont aucune commande dans le texte, elles
-- sont fournies à l'algorithme générique comme une fonction de la clé du
-- jour à son titre. Même construction que le générateur : périodes de
-- découpage hors essais, bornes dans une même section, sans recouvrement ;
-- clé absente : le jour reste directement sous sa section.
local function regroupement_periodes (racine, reglages)
  if M.type(reglages) == "libre" then
    return nil
  end
  local ok, fabrique = pcall(function ()
    local ordo = M.ordo(racine)
    local periodes = M.periodes(racine)
    local par_cle = {}
    for _, section in ipairs(ordo.sections or {}) do
      for rang, jour in ipairs(section.days or {}) do
        par_cle[jour.key] = { section = section, rang = rang }
      end
    end
    local noms = {}
    for nom in pairs(periodes) do
      noms[#noms + 1] = nom
    end
    table.sort(noms)
    local par_jour, section_periodes = {}, nil
    for _, nom in ipairs(noms) do
      local periode = periodes[nom]
      if type(periode) ~= "table" or not periode.debut or not periode.fin
        or not periode.titre then
        error("période " .. nom .. " : debut, fin et titre obligatoires")
      end
      local debut, fin = par_cle[periode.debut], par_cle[periode.fin]
      if not debut or not fin or debut.section ~= fin.section then
        error("période " .. nom .. " : bornes inconnues ou dans deux sections")
      end
      if section_periodes and section_periodes ~= debut.section then
        error("périodes dans des sections différentes")
      end
      section_periodes = debut.section
      if not periode.essai then
        for rang = debut.rang, fin.rang do
          local cle = debut.section.days[rang].key
          if par_jour[cle] then
            error("périodes de découpage recouvrantes : " .. cle)
          end
          par_jour[cle] = periode.titre
        end
      end
    end
    return function (division, parent)
      if division.commande == "dies" and parent
        and parent.commande == "sectio" and division.clef then
        local titre = par_jour[division.clef]
        if titre then
          return { titre = titre }
        end
      end
      return nil
    end
  end)
  if ok then
    return fabrique
  end
  return nil
end

-- Met à jour les copies du programme dans le dossier d'un modele généré
-- (packages/, grave, vendor/) depuis l'exécutable, avec le code de mise à
-- jour du générateur. La gravure par Scriptorium lit le Lua de
-- l'exécutable, qui prime sur le dossier du document ; ces copies servent
-- au lanceur « grave » autonome du dossier, qui doit rester capable de
-- graver les parties nouvellement découpées.
local function maj_programme (base)
  local function est_dossier (chemin)
    local etat = unix.stat(chemin)
    return etat ~= nil and unix.S_ISDIR(etat:mode())
  end
  if not est_dossier(base .. "/packages/scriptorium")
    and not unix.stat(base .. "/grave") then
    return
  end
  local ok, depot = pcall(require, "scriptorium.depot")
  if not ok then
    return
  end
  local d = depot("")
  for _, dossier in ipairs({ base .. "/packages/scriptorium",
    base .. "/packages/gabc", base .. "/vendor/gabc" }) do
    if not unix.stat(dossier) then
      unix.makedirs(dossier)
    end
  end
  local copie_ok, erreur = pcall(d.copier_programme, base)
  if not copie_ok then
    M.refus("Mise à jour des copies du programme impossible ("
      .. tostring(erreur)
      .. ") : répartition abandonnée, le texte n’a pas été modifié.", 500)
  end
end

-- Répartit le fichier ouvert (maître, ou fragment « partie ») en parties :
-- découpe du texte existant, contrôle par recomposition avant toute
-- écriture, fichiers préparés à part puis mis en place, fichier d'origine
-- remplacé en dernier et atomiquement (sa version précédente est gardée
-- par l'enregistrement). Un échec laisse le document tel qu'il était et ne
-- supprime aucun fichier de l'utilisateur. Rend le nombre de parties
-- créées. À appeler sous le verrou de gravure du document.
function M.repartir (racine, nom, reglages, partie)
  local e = M.editable(reglages)
  if not e then
    M.refus("Ce modele est encore en préparation : créez-le d’abord.")
  end
  local base = M.dossier_editable(racine, nom, reglages)
  local rel = partie or e.source
  local texte = M.lire(base .. "/" .. rel)
  if texte == nil then
    M.refus("Ce fichier n’existe plus : « " .. rel .. " ». Rechargez la page.", 404)
  end
  local resultat, erreur = repartir_module.repartir(texte, rel, {
    niveaux = repartir_module.NIVEAUX,
    regroupement = regroupement_periodes(racine, reglages),
    existe = function (chemin)
      return unix.stat(base .. "/" .. chemin, unix.AT_SYMLINK_NOFOLLOW) ~= nil
    end,
  })
  if not resultat then
    M.refus(erreur, 400)
  end
  local conforme, ecart = repartir_module.verifier(texte, resultat.maitre,
    resultat.fichiers, resultat.ajouts)
  if not conforme then
    M.refus("Répartition abandonnée, le document n’a pas été modifié : le "
      .. "texte recomposé ne correspond pas à l’original (" .. tostring(ecart)
      .. ").", 400)
  end
  if M.type(reglages) ~= "libre" then
    maj_programme(base)
  end
  local tmp = base .. "/.repartir-" .. unix.getpid()
  if unix.stat(tmp, unix.AT_SYMLINK_NOFOLLOW) then
    M.supprimer_dossier(tmp)
  end
  local dossiers_crees = {}
  local function dossiers_absents (chemin)
    local manquants = {}
    local courant = chemin
    while #courant > #base and not unix.stat(courant) do
      manquants[#manquants + 1] = courant
      local parent = courant:match("^(.*)/[^/]+$")
      if not parent or parent == courant then
        break
      end
      courant = parent
    end
    return manquants
  end
  local function creer_dossiers (chemin)
    local manquants = dossiers_absents(chemin)
    for rang = #manquants, 1, -1 do
      dossiers_crees[#dossiers_crees + 1] = manquants[rang]
    end
    if #manquants > 0 then
      assert(unix.makedirs(chemin))
    end
  end
  local deplaces = {}
  local function tout_annuler ()
    for rang = #deplaces, 1, -1 do
      pcall(unix.unlink, base .. "/" .. deplaces[rang])
    end
    M.supprimer_dossier(tmp)
    table.sort(dossiers_crees, function (a, b)
      return #a > #b
    end)
    for _, dossier in ipairs(dossiers_crees) do
      pcall(unix.rmdir, dossier)
    end
  end
  local function abandon (message, code)
    tout_annuler()
    M.refus(message, code)
  end
  local ok_atomique, erreur_atomique = pcall(function ()
    for _, fichier in ipairs(resultat.fichiers) do
      local cible = tmp .. "/" .. fichier.chemin
      creer_dossiers(cible:match("^(.*)/[^/]+$") or tmp)
      M.ecrire(cible, fichier.contenu)
      if M.lire(cible) ~= fichier.contenu then
        error("fichier préparé illisible : " .. fichier.chemin, 0)
      end
    end
  end)
  if not ok_atomique then
    abandon("Préparation des parties impossible (" .. tostring(erreur_atomique)
      .. ") : répartition abandonnée, le document n’a pas été modifié.", 500)
  end
  for _, fichier in ipairs(resultat.fichiers) do
    local destination = base .. "/" .. fichier.chemin
    if unix.stat(destination, unix.AT_SYMLINK_NOFOLLOW) then
      abandon("Répartition abandonnée, le document n’a pas été modifié : un "
        .. "fichier existe déjà à l’emplacement prévu (« " .. fichier.chemin
        .. " »).", 409)
    end
    creer_dossiers(destination:match("^(.*)/[^/]+$") or base)
    if not unix.rename(tmp .. "/" .. fichier.chemin, destination) then
      abandon("Mise en place des parties impossible (« " .. fichier.chemin
        .. " ») : répartition abandonnée, le document n’a pas été modifié.", 500)
    end
    deplaces[#deplaces + 1] = fichier.chemin
  end
  local ok_maitre, erreur_maitre = pcall(function ()
    M.enregistrer_editable(racine, nom, resultat.maitre, reglages, partie,
      { forcer = true, brut = true })
  end)
  M.supprimer_dossier(tmp)
  if not ok_maitre then
    tout_annuler()
    if type(erreur_maitre) == "table" then
      M.refus(erreur_maitre.message, erreur_maitre.code)
    end
    M.refus("Écriture du fichier réparti impossible ("
      .. tostring(erreur_maitre)
      .. ") : répartition abandonnée, le document n’a pas été modifié.", 500)
  end
  return #resultat.fichiers
end

M.TAILLE_TEXTE_MAX = 1024 * 1024
M.TAILLE_FICHIER_MAX = 16 * 1024 * 1024

local extensions = {}
for extension in ("sil gabc ly ily abc mei musicxml mxl mid midi mscz otf ttf "
  .. "png jpg jpeg gif webp pdf svg eps"):gmatch("%S+") do
  extensions[extension] = true
end

-- Fichiers écrits par le générateur ou le lanceur à la racine de livre/ :
-- réservés aux fichiers joints (jamais listés, ni remplacés ni supprimés).
local reserves = {
  "document.sil", "document.pdf", "livre.sil", "livre.pdf", "livre.aux",
  "livre.aux.avant", "livre-rapport.tsv", "livre-sile.log", "sil.etat",
  "fonts.conf", "grave", "versions", "licences", "readme", ".document",
  "occurrences.tsv", "pieces-mesures.tsv", "pieces-mesures.tsv.avant",
  "pieces-pages.tsv", "pages.tsv", "pages.tsv.avant", "retournements.tsv",
  "retournements.tsv.avant", "frises.tsv", "titres.tsv",
  "largeur.tsv", "dernier-recours.tsv", "tournes.tsv", "tmp-gabc",
}
local fichiers_reserves = {}
for _, nom in ipairs(reserves) do
  fichiers_reserves[nom] = true
end

function M.nom_fichier_valide (nom)
  if type(nom) ~= "string" or #nom == 0 or #nom > 100 then
    return false
  end
  if not nom:match("^[A-Za-z0-9_-][A-Za-z0-9._-]*$") then
    return false
  end
  if nom:find("..", 1, true) then
    return false
  end
  local bas = nom:lower()
  if fichiers_reserves[bas] then
    return false
  end
  local extension = bas:match("%.([a-z0-9]+)$")
  return extension ~= nil and extensions[extension] == true
end

function M.verifier_nom_fichier (nom)
  if not M.nom_fichier_valide(nom) then
    M.refus("nom de fichier joint refusé : lettres, chiffres, point, tiret et "
      .. "souligné seulement, sans point initial ni « .. », extension connue (png, jpg, pdf, gabc, ly…). "
      .. "Renommez le fichier sur votre ordinateur, puis envoyez-le de nouveau.")
  end
  return nom
end

function M.fichiers (racine, nom, reglages)
  local r = {}
  local dossier = unix.opendir(M.dossier_editable(racine, nom, reglages))
  if dossier then
    for fichier in dossier do
      if M.nom_fichier_valide(fichier) then
        local etat = unix.stat(M.dossier_editable(racine, nom, reglages) .. "/" .. fichier)
        if etat and unix.S_ISREG(etat:mode()) then
          r[#r + 1] = fichier
        end
      end
    end
  end
  table.sort(r)
  return r
end

function M.ajouter_fichier (racine, nom, fichier, contenu, reglages)
  M.verifier_nom_fichier(fichier)
  if #contenu > M.TAILLE_FICHIER_MAX then
    local mo = math.floor(M.TAILLE_FICHIER_MAX / (1024 * 1024))
    M.refus(("Ce fichier est trop volumineux (%d Mo au plus) : réduisez-le, puis "
      .. "envoyez-le de nouveau."):format(mo))
  end
  M.ecrire(M.dossier_editable(racine, nom, reglages) .. "/" .. fichier, contenu)
end

function M.supprimer_fichier (racine, nom, fichier, reglages)
  M.verifier_nom_fichier(fichier)
  local chemin = M.dossier_editable(racine, nom, reglages) .. "/" .. fichier
  if not unix.stat(chemin) then
    M.refus("Le fichier joint « " .. fichier .. " » n’est plus là : rechargez la page.", 404)
  end
  assert(unix.unlink(chemin))
end

-- Familles de polices qu'aura le document : fichiers joints, puis
-- <données>/polices/ (un même nom de fichier l'emporte sur l'exécutable) et
-- polices de l'exécutable.
function M.polices (racine, nom, reglages)
  local fontes = require("scriptorium.fontes")
  return fontes.familles_choisies({
    M.dossier_editable(racine, nom, reglages),
    racine .. "/polices",
  })
end

-- Copie dans <document éditable>/fonts/ les polices retenues par la règle
-- unique : fichiers joints, puis <données>/polices/, les polices de
-- l'exécutable servant de repli par nom de fichier. Les polices écrites par
-- le générateur viennent des mêmes données du modele : elles sont recopiées,
-- rien de nécessaire ne disparaît.
function M.preparer_polices (racine, nom, reglages)
  local ed = M.dossier_editable(racine, nom, reglages)
  local fonts = ed .. "/fonts"
  local fontes = require("scriptorium.fontes")
  assert(unix.makedirs(fonts))
  local dossier = unix.opendir(fonts)
  if dossier then
    for entree in dossier do
      if entree ~= "." and entree ~= ".." then
        local chemin = fonts .. "/" .. entree
        local etat = unix.stat(chemin, unix.AT_SYMLINK_NOFOLLOW)
        if etat and not unix.S_ISDIR(etat:mode()) then
          unix.unlink(chemin)
        end
      end
    end
  end
  for _, police in ipairs(fontes.choisir({ ed, racine .. "/polices" })) do
    local contenu = M.lire(police.chemin)
    if contenu then
      M.ecrire(fonts .. "/" .. police.nom, contenu)
    end
  end
end

function M.pdf (racine, nom, reglages, partie)
  reglages = reglages or M.reglages(racine, nom)
  local e = M.editable(reglages)
  if not e then
    return nil
  end
  if partie and partie ~= "" then
    return M.dossier_partie(racine, nom, reglages, partie) .. "/"
      .. inclusions.nom_partie(partie) .. ".pdf"
  end
  return M.dossier(racine, nom) .. "/" .. e.dossier .. "/" .. e.pdf
end

-- Dernier PDF réussi, copié à part pour rester affichable pendant une gravure.
function M.apercu_pdf (racine, nom, partie, reglages)
  if partie and partie ~= "" then
    reglages = reglages or M.reglages(racine, nom)
    return M.dossier_partie(racine, nom, reglages, partie) .. "/dernier.pdf"
  end
  return M.dossier(racine, nom) .. "/dernier.pdf"
end

-- Fil d'Ariane du maître jusqu'à un fragment : le titre de chaque niveau est
-- celui que son fichier déclare (\sectio ou \dies), sinon le commentaire de
-- l'\include qui l'appelle, sinon le nom court du fichier.
function M.fil_ariane (racine, nom, reglages, partie)
  local e = M.editable(reglages)
  if not e then
    return {}
  end
  local base = M.dossier_editable(racine, nom, reglages)
  local titre_document = reglages.titre or nom
  if not partie or partie == "" then
    return { { partie = nil, titre = titre_document } }
  end
  local contenus = {}
  local function contenu_de (chemin)
    if contenus[chemin] == nil then
      contenus[chemin] = M.lire(base .. "/" .. chemin) or false
    end
    return contenus[chemin] or nil
  end
  local vus = { [e.source] = true }
  local function chercher (chemin, cible)
    local contenu = contenu_de(chemin)
    if not contenu then
      return nil
    end
    for _, inc in ipairs(inclusions.lister(contenu)) do
      if inc.chemin == cible then
        return { { partie = inc.chemin,
          titre = inclusions.titre_niveau(contenu_de(inc.chemin), inc.titre, inc.chemin) } }
      end
      if not vus[inc.chemin] then
        vus[inc.chemin] = true
        local reste = chercher(inc.chemin, cible)
        if reste then
          table.insert(reste, 1, { partie = inc.chemin,
            titre = inclusions.titre_niveau(contenu_de(inc.chemin), inc.titre, inc.chemin) })
          return reste
        end
      end
    end
    return nil
  end
  local suite = chercher(e.source, partie)
  if not suite then
    suite = { { partie = partie,
      titre = inclusions.titre_niveau(contenu_de(partie), nil, partie) } }
  end
  table.insert(suite, 1, { partie = nil, titre = titre_document })
  return suite
end

-- Réglages de mise en page ----------------------------------------------------

M.formats = {
  { "A3", 297, 420 }, { "A4", 210, 297 }, { "B5", 176, 250 }, { "A5", 148, 210 }, { "B6", 125, 176 },
}

-- Champs numériques : bornes et libellé ; une valeur vide laisse le profil.
M.champs = {
  { nom = "largeur", min = 90, max = 420, libelle = "Largeur de la page (mm, format « autre »)" },
  { nom = "hauteur", min = 120, max = 600, libelle = "Hauteur de la page (mm, format « autre »)" },
  { nom = "haut", min = 5, max = 60, libelle = "Marge du haut (mm)" },
  { nom = "bas", min = 5, max = 60, libelle = "Marge du bas (mm)" },
  { nom = "gauche", min = 5, max = 60, libelle = "Marge de gauche (mm)" },
  { nom = "droite", min = 5, max = 60, libelle = "Marge de droite (mm)" },
  { nom = "corps", min = 7, max = 36, libelle = "Taille des caractères (points) ; les titres suivent" },
  { nom = "notation", min = 50, max = 150, libelle = "Taille des notes et des paroles chantées (%, 100 = habituelle)" },
}

local function nombre (texte, champ)
  local t = texte:gsub(",", ".")
  local n = (t:match("^%d+$") or t:match("^%d+%.%d+$")) and tonumber(t)
  if not n or n < champ.min or n > champ.max then
    M.refus(("%s : nombre de %d à %d attendu. Corrigez la valeur ou laissez le champ vide.")
      :format(champ.libelle, champ.min, champ.max))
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
      M.refus("Ce format de page n’existe pas : choisissez-en un dans la liste.")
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
    M.refus("La page est trop étroite : il reste moins de 70 mm de largeur entre les "
      .. "marges. Réduisez les marges ou prenez un format plus grand.")
  end
  if h - (r.haut or m.top) - (r.bas or m.bottom) < 90 then
    M.refus("La page est trop basse : il reste moins de 90 mm de hauteur entre les "
      .. "marges. Réduisez les marges ou prenez un format plus grand.")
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
      M.refus("Rien à composer : aucun jour choisi. Cochez au moins un jour, puis recommencez.")
    end
    -- Les sections des jours choisis, optionnelles comprises.
    local vues, sections = {}, {}
    for _, cle in ipairs(reglages.jours) do
      local j = jours[cle] or M.refus("Le jour « " .. cle .. " » n’est plus dans le modele : "
        .. "décochez-le, puis recommencez.")
      if not vues[j.section.id] then
        vues[j.section.id] = true
        sections[#sections + 1] = j.section.id
      end
    end
    return { sections = liste(sections), jours = liste(reglages.jours) }
  elseif reglages.mode == "periodes" then
    if #reglages.periodes == 0 then
      M.refus("Rien à composer : aucune période choisie. Cochez au moins une période.")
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
    M.refus("Rien à composer : aucune section choisie. Cochez au moins une partie du modele.")
  end
  return { sections = liste(reglages.sections) }
end

return M
