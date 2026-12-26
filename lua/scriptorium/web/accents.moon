-- Correspondance des lettres latines accentuées et ligatures vers l'ASCII,
-- partagée (recherche de documents, noms de fichiers répartis).
paires = {
  ["àáâãäåāăÀÁÂÃÄÅĀĂ"]: "a", ["çćčÇĆČ"]: "c", ["èéêëēĕėęÈÉÊËĒĔĖĘ"]: "e",
  ["ìíîïīĭįÌÍÎÏĪĬĮ"]: "i", ["ñńňÑŃŇ"]: "n", ["òóôõöøōŏőÒÓÔÕÖØŌŎŐ"]: "o",
  ["ùúûüūŭůűÙÚÛÜŪŬŮŰ"]: "u", ["ýÿÝŸ"]: "y", ["æǽÆǼ"]: "ae", ["œŒ"]: "oe", ["ß"]: "ss",
}

par_caractere = {}
if utf8 and utf8.charpattern
  for lettres, base in pairs paires
    for lettre in lettres\gmatch utf8.charpattern
      par_caractere[lettre] = base

{ :paires, :par_caractere }
