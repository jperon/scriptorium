-- Remplace justenoughicu.so (ICU) pour le latin, le français et les chiffres.
-- Formes d'appel et de retour relevées dans justenough/justenoughicu.c.
-- Ce qui n'est pas pris en charge est une erreur nommant la fonction.

local unicode = require("scriptorium.unicode")

local icu = {}

local function refus (fonction, quoi)
  error("justenoughicu." .. fonction .. " : non pris en charge : " .. quoi, 3)
end

function icu.breakpoints (texte, langue)
  local nom = "justenoughicu.breakpoints"
  if type(langue) ~= "string" then
    refus("breakpoints", "langue absente")
  end
  if not ({ la = true, fr = true, en = true, und = true })[langue:match("^%a+")] then
    refus("breakpoints", "langue « " .. langue .. " »")
  end
  texte = texte:match("^[^%z]*") -- le module C s'arrête au premier octet nul
  local points, fins = unicode.decoder(texte, nom)
  local lignes = unicode.lignes(points, nom)
  local mots = unicode.mots(points, nom)
  local morceaux, precedent = {}, 0
  for i = 1, #points + 1 do
    local ligne = lignes[i]
    if ligne or mots[i] or i == 1 then
      local index = i == 1 and 0 or fins[i - 1]
      morceaux[#morceaux + 1] = {
        type = ligne and "line" or "word",
        subtype = ligne,
        index = index,
        token = texte:sub(precedent + 1, index),
      }
      precedent = index
    end
  end
  return (table.unpack or unpack)(morceaux)
end

-- Étiquettes connues : forme minimisée que rend ICU.
local etiquettes = {
  la = "la", lat = "la", ["la-Latn"] = "la",
  fr = "fr", fre = "fre", fra = "fr", ["fr-FR"] = "fr",
  en = "en", eng = "en", ["en-US"] = "en", ["en-GB"] = "en-GB",
  und = "en",
}

function icu.canonicalize_language (langue)
  local r = etiquettes[langue]
  if not r then
    refus("canonicalize_language", "langue « " .. tostring(langue) .. " »")
  end
  return r
end

-- Majuscules et minuscules des lettres latines (correspondance simple).
local function paire (c)
  if (c >= 0x41 and c <= 0x5A) then return c, c + 32 end
  if (c >= 0x61 and c <= 0x7A) then return c - 32, c end
  if c >= 0xC0 and c <= 0xDE and c ~= 0xD7 then return c, c + 32 end
  if c >= 0xE0 and c <= 0xFE and c ~= 0xF7 then return c - 32, c end
  if c == 0xFF or c == 0x178 then return 0x178, 0xFF end
  local function alternees (a, b, pairImpair)
    if c >= a and c <= b then
      if c % 2 == pairImpair then return true, c, c + 1 end
      return true, c - 1, c
    end
  end
  for _, p in ipairs({
    { 0x100, 0x12F, 0 }, { 0x132, 0x137, 0 }, { 0x139, 0x148, 1 }, { 0x14A, 0x177, 0 },
    { 0x179, 0x17E, 1 }, { 0x1CD, 0x1DC, 1 }, { 0x1DE, 0x1EF, 0 }, { 0x1F8, 0x21F, 0 },
    { 0x222, 0x233, 0 }, { 0x1E00, 0x1E95, 0 }, { 0x1EA0, 0x1EFF, 0 },
  }) do
    local oui, haut, bas = alternees(p[1], p[2], p[3])
    if oui then return haut, bas end
  end
  return nil
end

-- Lettres dont la conversion par ICU n'est pas une simple paire.
local speciales = { [0xDF] = true, [0x130] = true, [0x131] = true, [0x149] = true, [0x17F] = true }

local function convertir (c, sens)
  local haut, bas = paire(c)
  if haut then
    if sens == "upper" then return haut end
    return bas
  end
  if speciales[c] then
    refus("case", ("casse de U+%04X"):format(c))
  end
  -- Répertoire sans casse : ponctuation, chiffres, diacritiques, signes.
  if c < 0xC0 or c == 0xD7 or c == 0xF7 or (c >= 0x300 and c <= 0x36F) or c >= 0x2000 then
    unicode.classe(c, "justenoughicu.case")
    return c
  end
  refus("case", ("casse de U+%04X"):format(c))
end

function icu.case (texte, langue, casse)
  texte = tostring(texte)
  local base = tostring(langue):match("^%a*")
  if base == "tr" or base == "az" or base == "lt" or base == "el" or base == "nl" then
    refus("case", "règles propres à la langue « " .. langue .. " »")
  end
  if casse ~= "upper" and casse ~= "lower" and casse ~= "title" then
    refus("case", "conversion « " .. tostring(casse) .. " »")
  end
  texte = texte:match("^[^%z]*")
  local points = unicode.decoder(texte, "justenoughicu.case")
  local r = {}
  if casse == "title" then
    local mots = unicode.mots(points, "justenoughicu.case")
    local attente = true
    for i, c in ipairs(points) do
      if mots[i] then
        attente = true
      end
      local _, w = unicode.classe(c, "justenoughicu.case")
      local lettre = paire(c) ~= nil or w == "ALetter"
      if attente and (lettre or w == "Numeric") then
        r[i] = unicode.encoder(lettre and convertir(c, "upper") or c)
        attente = false
      else
        r[i] = unicode.encoder(attente and c or convertir(c, "lower"))
      end
    end
  else
    for i, c in ipairs(points) do
      r[i] = unicode.encoder(convertir(c, casse))
    end
  end
  return table.concat(r)
end

function icu.format_number (nombre, locale, style)
  nombre = tonumber(nombre)
  -- Les chiffres latins (« @numbers=latn ») sont ceux de toutes ces langues.
  local langue = tostring(locale):gsub("@numbers=latn$", "")
  if style ~= 0 then
    refus("format_number", "style " .. tostring(style))
  end
  if not ({ la = true, fr = true, en = true, und = true, [""] = true })[langue] then
    refus("format_number", "locale « " .. langue .. " »")
  end
  if not nombre or nombre ~= math.floor(nombre) or math.abs(nombre) >= 2 ^ 53 then
    refus("format_number", "nombre non entier « " .. tostring(nombre) .. " »")
  end
  return (string.format("%.0f", nombre))
end

-- Sans RTL, un texte forme un seul tronçon de gauche à droite.
function icu.bidi_runs (texte, direction)
  if tostring(direction):upper():match("^RTL") then
    refus("bidi_runs", "direction " .. tostring(direction))
  end
  local points = unicode.decoder(texte, "justenoughicu.bidi_runs")
  for _, c in ipairs(points) do
    if (c >= 0x590 and c <= 0x8FF) or (c >= 0xFB1D and c <= 0xFEFC) or (c >= 0x200E and c <= 0x200F)
        or (c >= 0x202A and c <= 0x202E) or (c >= 0x2066 and c <= 0x2069) or (c >= 0x10800 and c <= 0x10FFF)
        or (c >= 0x1E800 and c <= 0x1EFFF) then
      refus("bidi_runs", ("caractère de droite à gauche ou contrôle bidi U+%04X"):format(c))
    end
  end
  if #points == 0 then
    return
  end
  return { run = texte, start = 0, length = #points, dir = "LTR", level = 0 }
end

function icu.collation_create ()
  refus("collation_create", "tri selon la langue")
end

function icu.compare ()
  refus("compare", "tri selon la langue")
end

function icu.collation_destroy ()
  refus("collation_destroy", "tri selon la langue")
end

function icu.version ()
  return "scriptorium (sans ICU)"
end

return icu
