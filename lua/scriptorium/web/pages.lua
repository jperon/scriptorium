-- Pages HTML. html.moon n'échappe rien : tout texte venu des données ou de
-- l'utilisateur passe par E (EscapeHtml), attributs compris.

local h = require("scriptorium.web.html")
local donnees = require("scriptorium.web.donnees")

local function E (texte)
  return EscapeHtml(tostring(texte))
end

local M = {}
M.E = E

local style = [[
:root{color-scheme:light dark}
body{font-family:serif;max-width:46rem;margin:0 auto;padding:0 1rem 3rem;line-height:1.45;overflow-wrap:anywhere}
h1{font-size:1.6rem}h2{font-size:1.25rem;margin-top:2rem}
fieldset{margin:1rem 0;border:1px solid #888;border-radius:4px}
label{display:block;padding:.15rem 0}
input[type=text],input[type=number],select{font:inherit;max-width:100%}
input[type=number]{width:6rem}
button{font:inherit;padding:.4rem 1rem;margin:.3rem .3rem .3rem 0}
summary{cursor:pointer;padding:.3rem 0}
details>div{padding-left:1rem}
pre{white-space:pre-wrap;font-size:.8rem;background:#8882;padding:.5rem}
.jour label{display:inline;margin-right:.6rem}
.cm-panels label{display:inline-flex;align-items:center;gap:.25rem;padding:0;margin-right:.6rem}
.erreur{border-left:4px solid #c00;padding:.3rem .8rem;white-space:pre-wrap}
.note{font-size:.9rem;opacity:.8}
form:has(input[value=sections][name=mode]:checked) .bloc-periodes{display:none}
form:has(input[value=periodes][name=mode]:checked) .bloc-sections{display:none}
form:has(input[value=jours][name=mode]:checked) .bloc-sections{display:none}
form:has(input[value=jours][name=mode]:checked) .bloc-periodes{display:none}
.quitter{display:inline;margin-left:1rem}
]]

-- Le bouton « Quitter » n'est mis que sur la boucle locale (réglé par init.lua) :
-- ouvert au réseau, n'importe quel visiteur pourrait arrêter le serveur.
M.quitter = false

local function page (titre, corps, tete, avec_nav)
  local contenu = { lang = "fr",
    h.head {
      h.meta { charset = "utf-8" },
      h.meta { name = "viewport", content = "width=device-width, initial-scale=1" },
      h.title(E(titre) .. " — Scriptorium"),
      h.style(style),
      tete or "",
    },
  }
  local body = {}
  if avec_nav then
    local nav = { h.a { href = "/", "Documents" } }
    if M.quitter then
      nav[#nav + 1] = h.form { method = "post", action = "/quitter", class = "quitter",
        h.button { type = "submit", "Quitter" } }
    end
    body[#body + 1] = h.nav(nav)
  end
  body[#body + 1] = h.h1(E(titre))
  for _, bloc in ipairs(corps) do
    body[#body + 1] = bloc
  end
  contenu[#contenu + 1] = h.body(body)
  return "<!DOCTYPE html>\n" .. h.html(contenu)
end

function M.page (titre, corps, tete)
  return page(titre, corps, tete, true)
end

function M.arrete ()
  return page("Scriptorium est arrêté", { h.p("Vous pouvez fermer cet onglet.") }, nil, false)
end

function M.confirmer_quitter (noms)
  local cites = {}
  for _, nom in ipairs(noms) do
    cites[#cites + 1] = "« " .. E(nom) .. " »"
  end
  local pluriel = #noms > 1
  local texte = (pluriel and "Les gravures de " or "La gravure de ")
    .. table.concat(cites, ", ")
    .. (pluriel and " sont en cours." or " est en cours.")
    .. (pluriel and " Quitter Scriptorium les arrêtera." or " Quitter Scriptorium l'arrêtera.")
  return M.page("Une gravure est en cours", {
    h.p(texte),
    h.form { method = "post", action = "/quitter",
      h.button { type = "submit", name = "confirme", value = "1", "Arrêter la gravure et quitter" } },
    h.p { h.a { href = "/", "Retour à l'accueil" } },
  })
end

function M.erreur (message)
  return h.p { class = "erreur", role = "alert", E(message) }
end

local function case (nom, valeur, coche, texte, genre)
  return h.label {
    h.input { type = genre or "checkbox", name = nom, value = E(valeur), checked = coche and "checked" or nil },
    " " .. E(texte),
  }
end

-- Titre d'un jour, espaces insécables ordinaires. Une seule valeur rendue :
-- gsub en rend deux, que la fin d'une liste d'arguments garderait.
local function titre_jour (jour)
  local titre = (jour.title or jour.key):gsub("\194\160", " ")
  return titre
end

local function ensemble (liste)
  local r = {}
  for _, v in ipairs(liste) do
    r[v] = true
  end
  return r
end

local etats = {
  jamais = "Jamais gravé.",
  ["en-cours"] = "Gravure en cours",
  fini = "Gravure terminée.",
  echec = "La gravure a échoué.",
  arrete = "Gravure arrêtée à votre demande.",
  interrompu = "Gravure interrompue.",
}

function M.texte_etat (etat)
  local texte = etats[etat.etat] or etat.etat
  if etat.etat == "en-cours" then
    texte = texte .. " : " .. (etat.phase == "gravure"
      and ("passe " .. (etat.passe or 1) .. (etat.page and (", page " .. etat.page) or ""))
      or "écriture du document") .. "…"
  end
  return texte
end

function M.journal_etat (etat)
  if etat.journal and etat.journal ~= "" and etat.etat ~= "fini" then
    local fin = etat.journal:sub(-1500):gsub("^[\128-\191]*", "")
    return fin
  end
end

local function lien (chemin, nom)
  return chemin .. "?nom=" .. E(nom)
end

function M.accueil (documents, profils, erreur, racine)
  local liste = {}
  for _, d in ipairs(documents) do
    local genre = d.type == "libre" and "document libre" or (d.profil or "modele")
    liste[#liste + 1] = h.li { h.a { href = lien("/doc", d.nom), E(d.nom) },
      " — " .. E(genre) .. ", " .. E(etats[d.etat]) }
  end
  local formulaire
  if #profils == 0 then
    formulaire = h.form { method = "post", action = "/documents",
      h.input { type = "hidden", name = "type", value = "libre" },
      h.label { ["for"] = "nom", "Nom (minuscules sans accent, chiffres, tirets)" },
      h.input { type = "text", id = "nom", name = "nom", required = "required",
        pattern = "[a-z0-9\\-]{1,64}", autocomplete = "off" },
      h.button { type = "submit", "Créer" },
    }
  else
    local options = {}
    for _, p in ipairs(profils) do
      options[#options + 1] = h.option { value = E(p), E(p) }
    end
    options.id, options.name = "profil", "profil"
    formulaire = h.form { method = "post", action = "/documents",
      h.label { ["for"] = "nom", "Nom (minuscules sans accent, chiffres, tirets)" },
      h.input { type = "text", id = "nom", name = "nom", required = "required",
        pattern = "[a-z0-9\\-]{1,64}", autocomplete = "off" },
      h.label { ["for"] = "type", "Type de document" },
      h.select { id = "type", name = "type",
        h.option { value = "modele", "Modele" },
        h.option { value = "libre", "Document libre" },
      },
      h.label { ["for"] = "profil", "Profil de départ (modele)" },
      h.select(options),
      h.button { type = "submit", "Créer" },
    }
  end
  local blocs = {
    erreur and M.erreur(erreur) or "",
    #liste > 0 and h.ul(liste) or h.p("Aucun document."),
  }
  if #profils == 0 then
    blocs[#blocs + 1] = h.p { class = "note",
      "Les données du modele n'ont pas été trouvées. Placez cache/, ordo/, "
        .. "profils/, ressources/ et polices/ dans le dossier de données"
        .. (racine and (" : " .. E(racine)) or "")
        .. ", ou indiquez leur dossier avec l'option --donnees." }
  end
  blocs[#blocs + 1] = h.h2("Nouveau document")
  blocs[#blocs + 1] = formulaire
  return M.page("Documents", blocs)
end

-- Formulaire du contenu : mode, sections, périodes, jours.
function M.contenu (nom, ordo, periodes, reglages)
  local sections, choisis, p = ensemble(reglages.sections), ensemble(reglages.jours), ensemble(reglages.periodes)
  local cases_sections = { h.legend("Sections (choix « les sections cochées »)") }
  for _, s in ipairs(ordo.sections) do
    cases_sections[#cases_sections + 1] = case("section", s.id, sections[s.id], s.title)
  end
  local annexes = ensemble(reglages.annexes)
  local cases_annexes = { h.legend("Sections entières jointes aux périodes") }
  for _, s in ipairs(ordo.sections) do
    if s.id ~= donnees.TEMPS then
      cases_annexes[#cases_annexes + 1] = case("annexe", s.id, annexes[s.id], s.title)
    end
  end
  local noms = {}
  for periode in pairs(periodes) do
    noms[#noms + 1] = periode
  end
  table.sort(noms)
  local cases_periodes = { h.legend("Périodes du temporal") }
  for _, periode in ipairs(noms) do
    local titre = periodes[periode].titre
    cases_periodes[#cases_periodes + 1] = case("periode", periode, p[periode],
      titre and (titre .. " (" .. periode .. ")") or periode)
  end
  local jours = { h.legend("Jours (cochés : mode « jours choisis ») et pièces de chaque jour (tous les modes)") }
  for _, s in ipairs(ordo.sections) do
    local n, cases = 0, {}
    for _, j in ipairs(s.days or {}) do
      if choisis[j.key] then
        n = n + 1
      end
      local exclues = reglages.exclues[j.key]
      cases[#cases + 1] = h.div { class = "jour",
        case("jour", j.key, choisis[j.key], titre_jour(j)),
        h.a { class = "note", href = lien("/pieces", nom) .. "&amp;jour=" .. E(EscapeParam(j.key)),
          "pièces" .. (exclues and #exclues > 0 and (" (" .. #exclues .. " exclue(s))") or "") },
      }
    end
    if #cases > 0 then
      -- Une section où un jour est choisi reste dépliée.
      jours[#jours + 1] = h.details { open = n > 0 and "open" or nil,
        h.summary(E(s.title) .. (n > 0 and (" (" .. n .. " choisi(s))") or "")),
        h.div(cases),
      }
    end
  end
  return {
    h.fieldset {
      h.legend("Contenu du document"),
      case("mode", "sections", reglages.mode == "sections", "Les sections cochées", "radio"),
      case("mode", "periodes", reglages.mode == "periodes", "Des périodes", "radio"),
      case("mode", "jours", reglages.mode == "jours", "Des jours choisis", "radio"),
    },
    h.div { class = "bloc-sections", h.fieldset(cases_sections) },
    h.div { class = "bloc-periodes", h.fieldset(cases_periodes), h.fieldset(cases_annexes) },
    h.fieldset(jours),
  }
end

-- Formulaire des réglages ; les valeurs du profil sont en filigrane.
function M.reglages (profils, profil, reglages)
  local o = reglages.options
  local function liste (nom, choix, choisi)
    local options = { id = nom, name = nom }
    for _, c in ipairs(choix) do
      options[#options + 1] = h.option { value = E(c[1]), selected = c[1] == choisi and "selected" or nil, E(c[2]) }
    end
    return h.select(options)
  end
  local p = {}
  for _, nom in ipairs(profils) do
    p[#p + 1] = { nom, nom }
  end
  local f = { { "", "Celui du profil" } }
  for _, c in ipairs(donnees.formats) do
    f[#f + 1] = { c[1], c[1] .. " (" .. c[2] .. " × " .. c[3] .. " mm)" }
  end
  f[#f + 1] = { "libre", "Libre" }
  local bloc = {
    h.legend("Mise en page"),
    h.label { ["for"] = "profil", "Profil de départ" }, liste("profil", p, reglages.profil),
    h.label { ["for"] = "format", "Format de page" }, liste("format", f, o.format or ""),
    h.p { class = "note", "Un champ vide garde la valeur du profil (en filigrane). Les grands corps d'un profil conviennent mal à une petite page." },
  }
  local m = profil.margins
  local defauts = { largeur = profil.format.width, hauteur = profil.format.height, haut = m.top,
    bas = m.bottom, gauche = m.left, droite = m.right, corps = profil.font.size, notation = 100 }
  for _, c in ipairs(donnees.champs) do
    bloc[#bloc + 1] = h.label { ["for"] = c.nom, E(c.libelle) }
    bloc[#bloc + 1] = h.input { type = "number", id = c.nom, name = c.nom, min = c.min, max = c.max,
      step = "any", value = E(o[c.nom] or ""), placeholder = E(defauts[c.nom]) }
  end
  return h.fieldset(bloc)
end

function M.document (nom, ordo, periodes, reglages, erreur, blocs_reglages)
  -- Un premier bouton en tête : la touche Entrée enregistre, et l'on enregistre
  -- avant de suivre un lien « pièces » sans redescendre.
  local form = { method = "post", action = lien("/doc", nom),
    h.button { type = "submit", "Enregistrer" },
    h.button { type = "submit", name = "graver", value = "1", "Enregistrer et graver" },
    h.span { class = "note", " Enregistrez avant d'ouvrir les pièces d'un jour." },
  }
  for _, bloc in ipairs(M.contenu(nom, ordo, periodes, reglages)) do
    form[#form + 1] = bloc
  end
  for _, bloc in ipairs(blocs_reglages or {}) do
    form[#form + 1] = bloc
  end
  form[#form + 1] = h.button { type = "submit", "Enregistrer" }
  form[#form + 1] = h.button { type = "submit", name = "graver", value = "1", "Enregistrer et graver" }
  return M.page("Document " .. nom, {
    erreur and M.erreur(erreur) or "",
    h.p { h.a { href = lien("/suivi", nom), "Suivi de la gravure et PDF" } },
    h.form(form),
  })
end

function M.pieces (nom, jour, pieces, exclues)
  local hors = {}
  for _, rang in ipairs(exclues or {}) do
    hors[rang] = true
  end
  local bloc = { h.legend("Pièces à intégrer") }
  for _, p in ipairs(pieces) do
    bloc[#bloc + 1] = case("piece", p.rang, not hors[p.rang],
      p.partie .. " — " .. (p.incipit or ("pièce " .. p.id)))
  end
  return M.page(titre_jour(jour), {
    h.p { h.a { href = lien("/doc", nom), "Retour au document " .. E(nom) } },
    h.form { method = "post", action = lien("/pieces", nom) .. "&amp;jour=" .. E(EscapeParam(jour.key)),
      h.fieldset(bloc),
      h.button { type = "submit", "Enregistrer" },
    },
    h.p { class = "note", "Le choix vaut pour ce jour ; gardez au moins une pièce." },
  })
end

-- Bloc d'état, relu par le script de la page.
function M.bloc_etat (nom, etat, pdf)
  local blocs = { id = "etat", ["data-etat"] = E(etat.etat) }
  blocs[#blocs + 1] = h.p { role = "status", E(M.texte_etat(etat)) }
  if etat.message then
    blocs[#blocs + 1] = M.erreur(etat.message)
  end
  if etat.etat == "en-cours" then
    blocs[#blocs + 1] = h.form { method = "post", action = lien("/arreter", nom),
      h.button { type = "submit", "Arrêter" } }
  else
    blocs[#blocs + 1] = h.form { method = "post", action = lien("/graver", nom),
      h.button { type = "submit", "Graver" } }
    if pdf then
      blocs[#blocs + 1] = h.p {
        h.a { href = lien("/pdf", nom), "Voir le PDF" }, " · ",
        h.a { href = lien("/pdf", nom) .. "&amp;telecharger=1", "Télécharger" },
      }
    end
  end
  local journal = M.journal_etat(etat)
  if journal and journal ~= "" then
    blocs[#blocs + 1] = h.details { h.summary("Journal"), h.pre(E(journal)) }
  end
  return h.div(blocs)
end

-- Sans script, la page se recharge ; avec, seul le bloc d'état est relu.
local script = [[
(function () {
  function relire () {
    fetch(location.href).then(function (r) { return r.text(); }).then(function (t) {
      var neuf = new DOMParser().parseFromString(t, "text/html").getElementById("etat");
      var ancien = document.getElementById("etat");
      var ouvert = ancien.querySelector("details[open]");
      if (ouvert && neuf.querySelector("details")) neuf.querySelector("details").open = true;
      ancien.replaceWith(neuf);
      if (neuf.dataset.etat === "en-cours") setTimeout(relire, 2000);
    }).catch(function () { setTimeout(relire, 5000); });
  }
  if (document.getElementById("etat").dataset.etat === "en-cours") setTimeout(relire, 2000);
})();
]]

function M.libre (nom, source, fichiers, etat, pdf, erreur)
  local liste = {}
  for _, fichier in ipairs(fichiers) do
    liste[#liste + 1] = h.li {
      E(fichier), " ",
      h.form { method = "post", action = lien("/fichier/supprimer", nom),
        h.input { type = "hidden", name = "fichier", value = E(fichier) },
        h.button { type = "submit", "Supprimer" },
      },
    }
  end
  return M.page("Document libre " .. nom, {
    erreur and M.erreur(erreur) or "",
    h.p { class = "note", "Un document SILE peut exécuter du Lua avec les droits "
      .. "de l'utilisateur ; le serveur doit rester sur la boucle locale." },
    h.form {
      method = "post", action = lien("/doc", nom),
      h.button { type = "submit", "Enregistrer" },
      h.button { type = "submit", name = "graver", value = "1", "Enregistrer et graver" },
      h.label { ["for"] = "source", "Source SILE (document.sil)" },
      h.textarea({ id = "source", name = "source", rows = "28", cols = "80",
        spellcheck = "false" }, E(source)),
    },
    h.script({ src = "/editeur.js" }, ""),
    h.h2("Fichiers joints"),
    #liste > 0 and h.ul(liste) or h.p("Aucun fichier joint."),
    h.form { method = "post", action = lien("/fichier", nom), enctype = "multipart/form-data",
      h.label { ["for"] = "fichier", "Ajouter un fichier" },
      h.input { type = "file", id = "fichier", name = "fichier", required = "required" },
      h.button { type = "submit", "Envoyer" },
    },
    h.h2("Gravure"),
    M.bloc_etat(nom, etat, pdf),
    h.script(script),
  }, etat.etat == "en-cours" and h.noscript(h.meta { ["http-equiv"] = "refresh", content = "3" }) or nil)
end

function M.suivi (nom, etat, pdf)
  return M.page("Gravure de " .. nom, {
    h.p { h.a { href = lien("/doc", nom), "Contenu et réglages" } },
    M.bloc_etat(nom, etat, pdf),
    h.script(script),
  }, etat.etat == "en-cours" and h.noscript(h.meta { ["http-equiv"] = "refresh", content = "3" }) or nil)
end

return M
