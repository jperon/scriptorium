-- Comparaison et fusion de chants GABC (pur, sans réseau ni fichier).

M = {}

-- Retire les accents latins courants (UTF-8) et met en minuscule ASCII.
accents = {
  ["À"]: "a", ["Á"]: "a", ["Â"]: "a", ["Ã"]: "a", ["Ä"]: "a", ["Å"]: "a",
  ["à"]: "a", ["á"]: "a", ["â"]: "a", ["ã"]: "a", ["ä"]: "a", ["å"]: "a",
  ["Ç"]: "c", ["ç"]: "c",
  ["È"]: "e", ["É"]: "e", ["Ê"]: "e", ["Ë"]: "e",
  ["è"]: "e", ["é"]: "e", ["ê"]: "e", ["ë"]: "e",
  ["Ì"]: "i", ["Í"]: "i", ["Î"]: "i", ["Ï"]: "i",
  ["ì"]: "i", ["í"]: "i", ["î"]: "i", ["ï"]: "i",
  ["Ñ"]: "n", ["ñ"]: "n",
  ["Ò"]: "o", ["Ó"]: "o", ["Ô"]: "o", ["Õ"]: "o", ["Ö"]: "o",
  ["ò"]: "o", ["ó"]: "o", ["ô"]: "o", ["õ"]: "o", ["ö"]: "o",
  ["Ù"]: "u", ["Ú"]: "u", ["Û"]: "u", ["Ü"]: "u",
  ["ù"]: "u", ["ú"]: "u", ["û"]: "u", ["ü"]: "u",
  ["Ý"]: "y", ["ý"]: "y", ["ÿ"]: "y",
  ["Æ"]: "ae", ["æ"]: "ae", ["Œ"]: "oe", ["œ"]: "oe",
}

sans_accent = (c) ->
  a = accents[c]
  if a
    return a
  bas = c\lower()
  return bas

est_lettre = (c) ->
  return c\match("%a") != nil or accents[c] != nil

-- Corps musical (après le premier %%).
corps_musique = (gabc) ->
  s = tostring(gabc or "")
  s = s\gsub("\r", "")
  pos = s\find("%%%%")
  return s unless pos
  -- saute la ligne %% 
  reste = s\sub(pos + 2)
  reste = reste\gsub("^[^\n]*\n", "", 1)
  return reste

-- Itère sur les caractères UTF-8 d'une chaîne.
utf8_chars = (s) ->
  i = 1
  n = #s
  ->
    return nil if i > n
    b = string.byte(s, i)
    local l
    if b < 0x80
      l = 1
    elseif b < 0xE0
      l = 2
    elseif b < 0xF0
      l = 3
    else
      l = 4
    c = s\sub(i, i + l - 1)
    i = i + l
    c

-- Normalise le texte musical pour la comparaison.
M.normaliser = (gabc) ->
  s = corps_musique(gabc)
  -- étoiles
  s = s\gsub("<c>✳</c>", "*")
  s = s\gsub("✳", "*")
  -- tildes en tête de mot : début ou après un espace (hors parens traité après)
  -- On enlève ~ quand il est en tête de mot dans le texte chanté.
  -- Approximation simple : ~ précédé du début, d'un espace ou d'une ponctuation de mot.
  s = s\gsub("(^|[%s])~", "%1")

  chars = [c for c in utf8_chars(s)]

  -- Détecte la fin de la clef initiale : premier groupe (...) au début.
  i = 1
  -- saute espaces initiaux
  while i <= #chars and chars[i]\match("%s")
    i += 1
  -- saute clef initiale si groupe de parens juste au début
  if i <= #chars and chars[i] == "("
    j = i
    while j <= #chars and chars[j] != ")"
      j += 1
    if j <= #chars
      i = j + 1
  -- saute espaces après la clef
  while i <= #chars and chars[i]\match("%s")
    i += 1

  -- Première mot : jusqu'au premier espace hors parenthèses.
  profondeur = 0
  dans_premier = true
  out = {}
  k = 1
  while k <= #chars
    c = chars[k]
    if k < i
      -- avant/après clef initiale non concerné (clef incluse)
      out[#out + 1] = c
      k += 1
      continue
    if c == "("
      profondeur += 1
      out[#out + 1] = c
      k += 1
      continue
    if c == ")" and profondeur > 0
      profondeur -= 1
      out[#out + 1] = c
      k += 1
      continue
    if profondeur == 0 and c\match("%s")
      dans_premier = false
      out[#out + 1] = c
      k += 1
      continue
    if profondeur == 0 and dans_premier and est_lettre(c)
      out[#out + 1] = sans_accent(c)
    else
      out[#out + 1] = c
    k += 1

  res = table.concat(out)
  -- tildes en tête de mot retirés (aussi dans le texte chanté après normalisation)
  -- On refait un passage : ~ en tête de mot = après espace ou début, hors parens.
  res2 = {}
  chars2 = [c for c in utf8_chars(res)]
  profondeur = 0
  debut_mot = true
  for idx = 1, #chars2
    c = chars2[idx]
    if c == "("
      profondeur += 1
      res2[#res2 + 1] = c
      continue
    if c == ")" and profondeur > 0
      profondeur -= 1
      res2[#res2 + 1] = c
      debut_mot = false
      continue
    if profondeur == 0
      if c\match("%s")
        debut_mot = true
        res2[#res2 + 1] = c
        continue
      if c == "~" and debut_mot
        -- retirer tilde de tête de mot
        continue
      debut_mot = false
    res2[#res2 + 1] = c
  res = table.concat(res2)
  -- espaces réduits
  res = res\gsub("%s+", " ")\gsub("^ ", "")\gsub(" $", "")
  return res

-- Sépare en-tête (jusqu'au premier %%) et corps (après la ligne %%).
separer = (gabc) ->
  s = tostring(gabc or "")\gsub("\r", "")
  pos = s\find("%%%%")
  if not pos
    return "", s
  fin = s\find("\n", pos)
  if fin
    return s\sub(1, fin), s\sub(fin + 1)
  return s, ""

-- Première mot (texte hors parens, hors clef initiale) et son indice de fin
-- dans la liste de caractères du corps.
extraire_premier_mot = (corps) ->
  chars = [c for c in utf8_chars(corps)]
  i = 1
  while i <= #chars and chars[i]\match("%s")
    i += 1
  if i <= #chars and chars[i] == "("
    j = i
    while j <= #chars and chars[j] != ")"
      j += 1
    i = j + 1 if j <= #chars
  while i <= #chars and chars[i]\match("%s")
    i += 1
  mot = {}
  positions = {}
  profondeur = 0
  k = i
  while k <= #chars
    c = chars[k]
    if c == "("
      profondeur += 1
      k += 1
      continue
    if c == ")" and profondeur > 0
      profondeur -= 1
      k += 1
      continue
    if profondeur == 0 and c\match("%s")
      break
    if profondeur == 0
      mot[#mot + 1] = c
      positions[#positions + 1] = k
    k += 1
  return mot, positions, chars

egal_casse_accent = (a, b) ->
  return false unless #a == #b
  for i = 1, #a
    return false if sans_accent(a[i]) != sans_accent(b[i])
  return true

-- Fusionne : en-têtes du local, musique du distant, mais premier mot du local
-- si différence seulement de casse/accents ; * garde la forme du local.
M.fusionner = (local_, distant) ->
  entete_l, corps_l = separer(local_)
  _, corps_d = separer(distant)
  -- garde forme d'étoile du local
  corps = corps_d
  a_etoile = (t) -> t\find("<c>✳</c>", 1, true) or t\find("✳", 1, true) or t\find("*", 1, true)
  if a_etoile(corps_l)
    local style
    if corps_l\find("<c>✳</c>", 1, true)
      style = "<c>✳</c>"
    elseif corps_l\find("✳", 1, true)
      style = "✳"
    else
      style = "*"
    corps = corps\gsub("<c>✳</c>", "*")
    corps = corps\gsub("✳", "*")
    if style != "*"
      corps = corps\gsub("%*", style)
  -- premier mot : garder graphie locale si seule casse/accent diffère
  mot_l, _, _ = extraire_premier_mot(corps_l)
  mot_d, positions_d, chars_d = extraire_premier_mot(corps)
  if #mot_l > 0 and egal_casse_accent(mot_l, mot_d)
    for idx = 1, #positions_d
      chars_d[positions_d[idx]] = mot_l[idx]
    corps = table.concat(chars_d)
  entete = entete_l
  if entete == ""
    entete, _ = separer(distant)
  return entete .. corps

return M
