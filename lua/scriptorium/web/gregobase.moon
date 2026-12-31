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
        if i == 1
          parties[#parties + 1] = texte\gsub("\n$", "")
        else
          suite = suite_element(texte)
          if suite
            parties[#parties + 1] = suite\gsub("^\n+", "")\gsub("\n$", "")
      texte = table.concat(parties, "\n") .. "\n"
      return valider_reponse(texte, id)
  if status != 200
    donnees.refus("GregoBase a refusé la demande (réponse " .. tostring(status) .. ").", 502)
  texte = nettoyer(body or "")
  return valider_reponse(texte, id)

return M
