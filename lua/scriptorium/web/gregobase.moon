-- Récupération d'un chant GABC depuis GregoBase, sur demande explicite.
-- Aucun accès réseau ailleurs que M.telecharger.

donnees = require("scriptorium.web.donnees")
processus = require("scriptorium.processus")

M = {}

M.ADRESSE = "https://gregobase.net"

-- Identifiant strict : entier décimal de 1 à 7 chiffres, sans zéro initial.
valider_id = (id) ->
  if type(id) == "number"
    return nil if id != math.floor(id) or id < 1 or id > 9999999
    s = tostring(id)
    return nil if s\match("^0")
    return s
  if type(id) != "string"
    return nil
  return nil unless id\match("^[1-9]%d?%d?%d?%d?%d?%d?$")
  return id

M.valider_id = (id) ->
  s = valider_id(id)
  if not s
    donnees.refus("Identifiant GregoBase invalide : donnez le nombre de l’adresse (par exemple 356).", 400)
  return s

-- Identifiant depuis le nom du fichier : gabc/<id>.gabc, id < 900000.
id_gregobase = (fichier) ->
  id = fichier and fichier\match("^gabc/([1-9]%d*)%.gabc$")
  return id and tonumber(id) < 900000 and id or nil

M.id_gregobase = id_gregobase

lire_json = (chemin) ->
  contenu = donnees.lire(chemin)
  return nil unless contenu
  ok, valeur = pcall(DecodeJson, contenu)
  if ok and type(valeur) == "table"
    return valeur
  return nil

-- Identifiant connu d'un fichier GABC du document :
-- 1) gregobase.json, 2) commentaire d'en-tête, 3) nom du fichier.
M.identifiant = (base, fichier, texte) ->
  if base and fichier
    info = lire_json(base .. "/gregobase.json")
    entree = info and type(info.chants) == "table" and info.chants[fichier]
    if type(entree) == "table"
      id = valider_id(entree.id)
      return id if id
  if type(texte) == "string"
    entete = texte\match("^(.-\n%%%%)") or texte
    id = entete\match("https://gregobase%.net/chant/(%d+)")
    if id
      id = valider_id(id)
      return id if id
  return id_gregobase(fichier)

-- Mémorise l'identifiant récupéré (écriture atomique).
M.memoriser = (base, fichier, id, empreinte) ->
  id = valider_id(id)
  return nil unless id and base and fichier
  chemin = base .. "/gregobase.json"
  info = lire_json(chemin) or {}
  info.chants = {} unless type(info.chants) == "table"
  info.chants[fichier] = { id: tonumber(id), empreinte: empreinte }
  donnees.ecrire(chemin, EncodeJson(info) .. "\n")
  nil

nettoyer = (texte) ->
  texte = texte\gsub("\r\n", "\n")\gsub("\r", "\n")
  -- redbean peut renvoyer le port dans l'URL de l'en-tête.
  texte = texte\gsub("(https://gregobase%.net):443(/chant/)", "%1%2", 1)
  return texte

a_separateur = (texte) ->
  return type(texte) == "string" and (texte\match("\n%%%%") != nil or texte\match("^%%%%") != nil)

suite_element = (texte) ->
  -- Ce qui suit le premier %% d'un élément suivant.
  corps = texte\match("\n%%%%[^\n]*\n(.*)$")
  if corps
    return corps
  corps = texte\match("^%%%%[^\n]*\n(.*)$")
  return corps

-- Seconde majuscule d'un début de pièce ramenée en minuscule (comme
-- gabc_cache.read_gabc) : « SAn(g)ctus » -> « San(g)ctus ».
minuscule_debut = (chunk) ->
  (chunk\gsub("^(%s*%b()%s*)(%u)(%u)", ((avant, a, b) -> avant .. a .. b\lower!), 1))

-- Remplace les astérisques de division du texte chanté par ✳ (U+2733).
-- Port de gabc_cache.remplacer_etoiles_paroles (réutilisé si exporté).
remplacer_etoiles_paroles_local = (gabc) ->
  local entete, corps
  if gabc\sub(1, 2) == "%%"
    entete = "%%"
    corps = gabc\sub(3)
  else
    separation = gabc\find("\n%%", 1, true)
    return gabc unless separation
    entete = gabc\sub(1, separation + 2)
    corps = gabc\sub(separation + 3)
  sortie = {}
  i = 1
  profondeur = 0
  dans_c = false
  commentaire = false
  debut_ligne = 1
  while i <= #corps
    c = corps\sub(i, i)
    if c == "\n"
      commentaire = false
      debut_ligne = i + 1
      sortie[#sortie + 1] = c
      i += 1
    elseif commentaire
      sortie[#sortie + 1] = c
      i += 1
    elseif c == "\\"
      sortie[#sortie + 1] = c
      if i < #corps
        sortie[#sortie + 1] = corps\sub(i + 1, i + 1)
        i += 2
      else
        i += 1
    elseif c == "%"
      commentaire = true
      sortie[#sortie + 1] = c
      i += 1
    elseif c == "<" and profondeur == 0
      reste = corps\sub(i)
      tag = reste\match("^<([%a]+)>")
      fermeture = reste\match("^</([%a]+)>")
      nom = (tag or fermeture) and (tag or fermeture)\lower()
      if fermeture and nom == "c"
        dans_c = false
        sortie[#sortie + 1] = c
        i += 1
      elseif tag and nom == "c"
        dans_c = true
        sortie[#sortie + 1] = c
        i += 1
      elseif tag and (nom == "sp" or nom == "v" or nom == "alt")
        _, fin = corps\find("</" .. nom .. ">", i + 1, true)
        if fin
          bloc = corps\sub(i, fin)
          sortie[#sortie + 1] = bloc
          dernier_saut = nil
          for p in bloc\gmatch("()\n")
            dernier_saut = p
          if dernier_saut
            debut_ligne = i + dernier_saut
          i = fin + 1
        else
          sortie[#sortie + 1] = corps\sub(i)
          i = #corps + 1
      else
        sortie[#sortie + 1] = c
        i += 1
    elseif c == "("
      profondeur += 1
      sortie[#sortie + 1] = c
      i += 1
    elseif c == ")" and profondeur > 0
      profondeur -= 1
      sortie[#sortie + 1] = c
      i += 1
    elseif c == "*"
      run = 0
      while i + run <= #corps and corps\sub(i + run, i + run) == "*"
        run += 1
      fin_ligne = corps\find("\n", i, true) or (#corps + 1)
      ligne = corps\sub(debut_ligne, fin_ligne - 1)
      ligne = ligne\gsub("%%.*", "")
      if profondeur == 0 and ligne\find("(", 1, true)
        if dans_c
          sortie[#sortie + 1] = string.rep("✳", run)
        else
          sortie[#sortie + 1] = "<c>" .. string.rep("✳", run) .. "</c>"
      else
        sortie[#sortie + 1] = string.rep("*", run)
      i += run
    else
      sortie[#sortie + 1] = c
      i += 1
  entete .. table.concat(sortie)

ok_cache, cache_gabc = pcall(require, "gabc_cache")
remplacer_etoiles_paroles = if ok_cache and type(cache_gabc) == "table" and type(cache_gabc.remplacer_etoiles_paroles) == "function"
  cache_gabc.remplacer_etoiles_paroles
else
  remplacer_etoiles_paroles_local

-- Assemble des éléments GABC (chacun avec son en-tête) comme read_gabc :
-- seul l'en-tête du premier est gardé, les suivants sont décapités puis
-- leur début à double majuscule est ramené en minuscule.
assembler_elements = (elements) ->
  parties = {}
  for i, texte in ipairs(elements)
    if i == 1
      parties[#parties + 1] = texte\gsub("\n$", "")
    else
      suite = suite_element(texte)
      if suite
        suite = minuscule_debut(suite)
        parties[#parties + 1] = suite\gsub("^\n+", "")\gsub("\n$", "")
  table.concat(parties, "\n") .. "\n"

M.assembler_elements = assembler_elements
M.remplacer_etoiles_paroles = remplacer_etoiles_paroles

valider_reponse = (texte, id) ->
  if type(texte) != "string" or texte\match("^%s*$") or not a_separateur(texte)
    donnees.refus("La réponse de GregoBase ne ressemble pas à un chant GABC.", 502)
  if #texte > 1048576
    donnees.refus("La réponse de GregoBase est trop volumineuse.", 502)
  return texte

-- Rend l'état et le corps, ou nil. Le serveur n'a pas TLS : la requête part
-- d'un processus fils.
appeler = (url) ->
  morceaux = {}
  processus.executer(SCRIPTORIUM_EXE,
    { SCRIPTORIUM_EXE, "-i", "--", "/zip/.lua/scriptorium-web-telecharger.lua", url },
    unix.environ(), false, (morceau) -> morceaux[#morceaux + 1] = morceau)
  etat, corps = table.concat(morceaux)\match("^(%d+)\n(.*)$")
  etat = tonumber(etat)
  if etat and etat != 0
    return etat, corps
  Log(kLogWarn, "GregoBase : " .. tostring(corps))
  nil

M.telecharger = (id) ->
  id = M.valider_id(id)
  adresse = os.getenv("SCRIPTORIUM_GREGOBASE") or M.ADRESSE
  url = adresse .. "/chant/" .. id .. "/gabc"
  status, body = appeler(url)
  if status == nil
    donnees.refus("GregoBase est injoignable : vérifiez la connexion à Internet.", 502)
  if status == 404
    donnees.refus("GregoBase n’a pas de chant " .. id .. ".", 404)
  if status == 400 and type(body) == "string"
    n = body\match("has (%d+) GABC elements")
    if n
      n = math.min(tonumber(n) or 1, 40)
      parties = {}
      for i = 1, n
        s, b = appeler(url .. "?elem=" .. i)
        if s == nil
          donnees.refus("GregoBase est injoignable : vérifiez la connexion à Internet.", 502)
        if s != 200
          donnees.refus("GregoBase n’a pas pu fournir l’élément " .. i .. " du chant " .. id .. ".", 502)
        texte = nettoyer(b or "")
        texte = valider_reponse(texte, id)
        parties[#parties + 1] = texte
      texte = remplacer_etoiles_paroles(assembler_elements(parties))
      return valider_reponse(texte, id)
  if status != 200
    donnees.refus("GregoBase a refusé la demande (réponse " .. tostring(status) .. ").", 502)
  texte = remplacer_etoiles_paroles(nettoyer(body or ""))
  return valider_reponse(texte, id)


-- Export GregoBase (index nightly), mis en cache localement.
chemin_export = (racine) ->
  racine .. "/gregobase/gregobase.json.gz"

export_frais = (chemin) ->
  st = unix.stat(chemin)
  return false unless st and unix.S_ISREG(st\mode())
  s, _ = st\mtim()
  age = os.time() - (s or 0)
  return age >= 0 and age < 21600

lire_export = (chemin) ->
  f = io.open(chemin, "rb")
  return nil unless f
  corps = f\read("a")
  f\close()
  return corps

decompresser = (corps) ->
  if #corps > 60 * 1024 * 1024
    donnees.refus("L’export GregoBase est trop volumineux.", 502)
  ok, zlib = pcall(require, "zlib")
  if not ok
    donnees.refus("La décompression de l’export GregoBase est impossible.", 502)
  ok2, inflate = pcall(zlib.inflate)
  if not ok2
    donnees.refus("La décompression de l’export GregoBase est impossible.", 502)
  ok3, texte = pcall(inflate, corps)
  if not ok3 or type(texte) != "string"
    donnees.refus("L’export GregoBase est illisible (décompression).", 502)
  return texte

-- Construit la table id -> éléments GABC à partir du JSON décompressé.
index_export = (texte) ->
  ok, doc = pcall(DecodeJson, texte)
  if not ok or type(doc) != "table" or type(doc.chants) != "table"
    donnees.refus("L’export GregoBase a un format inattendu.", 502)
  r = {}
  for _, chant in ipairs(doc.chants)
    if type(chant) == "table"
      id = tonumber(chant.id)
      gabc = chant.gabc
      if id and type(gabc) == "table" and type(gabc.elements) == "table"
        morceaux = {}
        for _, el in ipairs(gabc.elements)
          if type(el) == "table" and el.type == "gabc" and type(el.content) == "string"
            -- La plupart des éléments de l'export n'ont ni en-tête ni « %% ».
            contenu = nettoyer(el.content)
            morceaux[#morceaux + 1] = contenu\find("%%", 1, true) and contenu or "%%\n" .. contenu
        if #morceaux > 0
          r[id] = morceaux
  return r

M.charger_export = (racine) ->
  chemin = chemin_export(racine)
  corps = nil
  if export_frais(chemin)
    corps = lire_export(chemin)
  if not corps
    adresse = os.getenv("SCRIPTORIUM_GREGOBASE") or M.ADRESSE
    url = adresse .. "/downloads/gregobase.json.gz"
    status, body = appeler(url)
    if status == nil
      donnees.refus("GregoBase est injoignable : vérifiez la connexion à Internet.", 502)
    if status != 200
      donnees.refus("GregoBase a refusé la demande (réponse " .. tostring(status) .. ").", 502)
    corps = body or ""
    if #corps > 60 * 1024 * 1024
      donnees.refus("L’export GregoBase est trop volumineux.", 502)
    -- Mis en cache seulement après lecture : un export illisible n'y reste pas.
    index = index_export(decompresser(corps))
    unix.makedirs(racine .. "/gregobase")
    donnees.ecrire(chemin, corps)
    return index
  return index_export(decompresser(corps))

M.gabc_export = (export_index, id) ->
  idn = tonumber(id)
  return nil unless idn
  morceaux = export_index[idn]
  return nil unless morceaux
  remplacer_etoiles_paroles(assembler_elements(morceaux))

return M
