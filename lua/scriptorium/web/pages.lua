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
body.page-document{max-width:none;margin:0;padding:0;height:100vh;height:100dvh;overflow:hidden}
.disposition-document{height:100%;display:flex;flex-direction:column}
.disposition-document.glisse{cursor:col-resize;user-select:none;-webkit-user-select:none}
.disposition-document button{margin:0;padding:.25rem .6rem}
.disposition-document .barre-vue button{font-size:.85rem;padding:.1rem .45rem;white-space:nowrap}
.barre-vue{display:flex;flex-wrap:wrap;align-items:center;gap:.25rem .4rem;padding:.2rem .5rem;font-size:.85rem;border-bottom:1px solid #8886;flex:none}
.barre-vue h1{font-size:.95rem;margin:0;flex:1 1 0;min-width:2rem;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.actions-document,.controles-large,.onglets-vue{display:flex;flex-wrap:wrap;align-items:center;gap:.25rem}
.onglets-vue{display:none}
.onglets-vue button[aria-selected=true]{font-weight:bold;border:2px solid currentColor}
.barre-vue .quitter{margin-left:0}
label.case-auto{display:flex;align-items:center;gap:.2rem;padding:0;white-space:nowrap}
.case-auto input{margin:0;width:.85rem;height:.85rem}
.masque-visuel{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
.panneaux{flex:1;min-height:0;display:flex}
.panneau{min-width:0;min-height:0;box-sizing:border-box;display:flex;flex-direction:column}
.panneau-saisie{flex:0 0 calc(var(--largeur-saisie,50%) - 6px);padding:0 .6rem;overflow:auto}
.panneau-apercu{flex:1 1 0;overflow:hidden}
.panneau-saisie>.erreur,#message-document{flex:none;margin:.3rem 0}
#message-document{min-height:1.45em;font-size:.9rem}
.reglages-document{flex:1 1 0;min-height:10rem;overflow:auto}
.reglages-document>p{margin:.3rem 0}
.saisie-source{flex:1 1 0;min-height:12rem;display:flex;flex-direction:column;margin:0;padding:.25rem 0}
.saisie-source textarea{flex:1;min-height:0;width:100%;box-sizing:border-box;resize:none}
.zone-editeur{flex:1;min-height:0;display:flex;flex-direction:column}
.zone-editeur .cm-editor{flex:1;min-height:0}
.barre-insertion{flex:none;position:relative;margin:0 0 2px}
.barre-insertion [role=toolbar]{display:flex;gap:2px;overflow-x:auto}
.disposition-document .barre-insertion button{font-size:.8rem;line-height:1.2;height:26px;padding:0 .4rem;white-space:nowrap}
.barre-insertion [data-action=gras]{font-weight:700;min-width:1.8rem}
.barre-insertion [data-action=italique]{font-style:italic;min-width:1.8rem}
.barre-insertion [data-action=rouge]{color:light-dark(#b00000,#ff8a8a)}
.cm-ligne-fautive{background:light-dark(#ffe0e0,#5a2020)!important;box-shadow:inset 3px 0 #c00}
#etat-ligne{margin:.2rem 0}
.choix-image{position:absolute;z-index:10;top:100%;right:0;max-width:100%;max-height:14rem;overflow:auto;display:flex;flex-direction:column;background:Canvas;border:1px solid #888;border-radius:4px}
.choix-image[hidden]{display:none}
.disposition-document .choix-image button{flex:none;text-align:left}
.complements{flex:none;max-height:50%;overflow:auto;margin:0 0 .3rem}
.complements h2{font-size:1.1rem;margin:.3rem 0}
.complements>div{padding-left:0}
.separateur{flex:0 0 12px;cursor:col-resize;background:#8883;border-inline:1px solid #8886;position:relative;touch-action:none}
.separateur::after{content:"";position:absolute;top:50%;left:50%;width:6px;height:3.5rem;border-radius:3px;transform:translate(-50%,-50%);background:currentColor;opacity:.6}
.separateur:hover,.separateur.actif{background:#8886}
.separateur:hover::after,.separateur.actif::after,.separateur:focus-visible::after{opacity:1}
.separateur:focus-visible{outline:3px solid currentColor;outline-offset:-3px}
.apercu{display:flex;flex-direction:column;flex:1;min-height:0}
.barre-apercu{display:flex;flex-wrap:wrap;align-items:center;gap:.5rem;padding:.25rem .5rem;border-bottom:1px solid #8884;flex:none}
.groupe-apercu{display:flex;flex-wrap:wrap;align-items:center;gap:.25rem}
.barre-apercu label{display:inline;padding:0}
.barre-apercu input[type=number]{width:4.5rem}
.apercu-defilement{flex:1;min-height:0;overflow:auto;background:#8882;padding:.5rem;box-sizing:border-box}
.apercu-defilement:focus-visible{outline:2px solid currentColor;outline-offset:-2px}
.apercu-pages{display:flex;flex-direction:column;align-items:center}
.apercu-page{position:relative;flex:none;background:#fff;box-shadow:0 1px 4px #0004;margin-bottom:12px;overflow:hidden}
.apercu-canvas{display:block}
.apercu-lien{position:absolute;display:block;background:transparent;border:0;cursor:pointer}
.apercu-lien:hover,.apercu-lien:focus-visible{background:#ff0;outline:2px solid #000}
.apercu-mention{padding:.25rem .5rem;margin:0;border-bottom:1px solid #8884}
.etat-gravure{flex:none;max-height:50%;overflow:auto;border-top:1px solid #8886;padding:.3rem .6rem}
.etat-gravure .etat{display:flex;flex-wrap:wrap;align-items:center;gap:.3rem 1rem}
.etat-gravure p{margin:0}
.etat-gravure .erreur,.etat-gravure details{flex-basis:100%}
.etat-gravure pre{max-height:12rem;overflow:auto;margin:.3rem 0}
[hidden]{display:none!important}
@media (min-width:60rem){
  .disposition-document[data-disposition=masque] .panneau-apercu,
  .disposition-document[data-disposition=masque] .separateur{display:none}
  .disposition-document[data-disposition=masque] .panneau-saisie{flex:1 1 auto}
  .disposition-document[data-disposition=agrandi] .panneau-saisie,
  .disposition-document[data-disposition=agrandi] .separateur{display:none}
}
@media (max-width:59.99rem){
  .onglets-vue{display:flex;order:2;flex-basis:100%}
  .controles-large{display:none}
  .panneaux{display:block;overflow:hidden}
  .panneau{display:none;height:100%}
  .disposition-document[data-vue=saisie] .panneau-saisie,
  .disposition-document[data-vue=apercu] .panneau-apercu{display:flex}
  .separateur{display:none}
}
@media (max-width:39.99rem){
  .actions-document{order:1;flex-basis:100%}
}
@media (prefers-reduced-motion:reduce){
  *{scroll-behavior:auto!important;transition:none!important;animation:none!important}
}
]]

-- Le bouton « Quitter » n'est mis que sur la boucle locale (réglé par init.lua) :
-- ouvert au réseau, n'importe quel visiteur pourrait arrêter le serveur.
M.quitter = false

local function lien_documents ()
  return h.a { href = "/", "Documents" }
end

local function formulaire_quitter ()
  if not M.quitter then
    return ""
  end
  return h.form { method = "post", action = "/quitter", class = "quitter",
    h.button { type = "submit", "Quitter" } }
end

local function nav ()
  return h.nav { lien_documents(), formulaire_quitter() }
end

local function balise (nom, attributs, enfants)
  local bloc = attributs or {}
  for _, enfant in ipairs(enfants or {}) do
    bloc[#bloc + 1] = enfant
  end
  return h[nom](bloc)
end

local function page (titre, corps, tete, avec_nav, classe, sans_titre)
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
    body[#body + 1] = nav()
  end
  if not sans_titre then
    body[#body + 1] = h.h1(E(titre))
  end
  for _, bloc in ipairs(corps) do
    body[#body + 1] = bloc
  end
  local attributs = {}
  if classe then
    attributs.class = classe
  end
  for _, bloc in ipairs(body) do
    attributs[#attributs + 1] = bloc
  end
  contenu[#contenu + 1] = h.body(attributs)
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
    -- Le message d'origine d'une erreur traduite, même loin de la fin.
    if etat.origine then
      return etat.origine .. "\n\n[…]\n" .. fin
    end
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
      h.p { "Type de document : Document libre." },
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

-- Bloc d'état, mis à jour par le script à partir de GET /etat.
function M.bloc_etat (nom, etat, pdf, apercu, graver)
  local en_cours = etat.etat == "en-cours"
  local journal = M.journal_etat(etat)
  local blocs = { id = "etat", class = "etat", ["data-etat"] = E(etat.etat),
    ["data-nom"] = E(nom), ["data-pdf"] = pdf and "1" or "0",
    ["data-apercu"] = apercu and "1" or "0" }
  blocs[#blocs + 1] = h.p({ id = "etat-texte", role = "status" }, E(M.texte_etat(etat)))
  blocs[#blocs + 1] = h.p({ id = "etat-message", class = "erreur", role = "alert",
    hidden = not etat.message and "hidden" or nil }, E(etat.message or ""))
  local ligne = etat.ligne
  blocs[#blocs + 1] = h.p({ id = "etat-ligne", hidden = not ligne and "hidden" or nil },
    h.a({ href = lien("/doc", nom) .. (ligne and ("#ligne-" .. ligne) or ""),
      ["data-ligne"] = ligne and tostring(ligne) or "" },
      ligne and ("Aller à la ligne " .. ligne) or ""))
  blocs[#blocs + 1] = h.form({ id = "etat-arreter", method = "post",
    action = lien("/arreter", nom), hidden = not en_cours and "hidden" or nil },
    h.button { type = "submit", "Arrêter" })
  local actions = { id = "etat-actions", hidden = en_cours and "hidden" or nil }
  if graver then
    actions[#actions + 1] = h.form { id = "etat-graver", method = "post",
      action = lien("/graver", nom), h.button { type = "submit", "Graver" } }
  end
  actions[#actions + 1] = h.p({ id = "etat-liens", hidden = not pdf and "hidden" or nil },
    h.a { id = "etat-voir", href = lien("/pdf", nom), "Voir le PDF" }, " · ",
    h.a { id = "etat-telecharger", href = lien("/pdf", nom) .. "&amp;telecharger=1",
      "Télécharger" })
  blocs[#blocs + 1] = h.div(actions)
  blocs[#blocs + 1] = h.details({ id = "etat-journal",
    hidden = (not journal or journal == "") and "hidden" or nil },
    h.summary("Journal"), h.pre({ id = "etat-journal-texte" }, E(journal or "")))
  return h.div(blocs)
end

-- Sans script, la page se recharge ; avec, l'état vient de GET /etat (JSON).
local script_etat = [[
(function () {
  var bloc = document.getElementById("etat");
  if (!bloc) return;
  var nom = bloc.dataset.nom;
  var minuterie = null;
  function montrer(el, visible) {
    if (el) el.hidden = !visible;
  }
  function appliquer(e) {
    bloc.dataset.etat = e.etat || "jamais";
    bloc.dataset.pdf = e.pdf ? "1" : "0";
    bloc.dataset.apercu = e.apercu ? "1" : "0";
    var texte = document.getElementById("etat-texte");
    if (texte) texte.textContent = e.texte || "";
    var message = document.getElementById("etat-message");
    if (message) {
      message.textContent = e.message || "";
      montrer(message, Boolean(e.message));
    }
    var ligne = document.getElementById("etat-ligne");
    if (ligne) {
      var a = ligne.firstElementChild;
      a.href = "/doc?nom=" + encodeURIComponent(nom) + (e.ligne ? "#ligne-" + e.ligne : "");
      a.dataset.ligne = e.ligne || "";
      a.textContent = e.ligne ? "Aller à la ligne " + e.ligne : "";
      montrer(ligne, Boolean(e.ligne));
    }
    var enCours = e.etat === "en-cours";
    montrer(document.getElementById("etat-arreter"), enCours);
    montrer(document.getElementById("etat-actions"), !enCours);
    montrer(document.getElementById("etat-liens"), !enCours && Boolean(e.pdf));
    var journal = document.getElementById("etat-journal");
    var journalTexte = document.getElementById("etat-journal-texte");
    var contenu = e.journal || "";
    if (journalTexte) journalTexte.textContent = contenu;
    if (journal) {
      if (!contenu && journal.open) journal.open = false;
      montrer(journal, Boolean(contenu));
    }
    document.dispatchEvent(new CustomEvent("scriptorium-etat", { detail: e }));
  }
  function planifier() {
    if (minuterie) clearTimeout(minuterie);
    minuterie = null;
    if (bloc.dataset.etat === "en-cours") {
      minuterie = setTimeout(rafraichir, 1500);
    }
  }
  function rafraichir() {
    return fetch("/etat?nom=" + encodeURIComponent(nom), {
      headers: { Accept: "application/json" },
      credentials: "same-origin",
    })
      .then(function (reponse) {
        if (!reponse.ok) throw new Error("HTTP " + reponse.status);
        return reponse.json();
      })
      .then(function (etat) {
        appliquer(etat);
        planifier();
        return etat;
      })
      .catch(function () {
        planifier();
        return null;
      });
  }
  window.scriptoriumEtat = { rafraichir: rafraichir, planifier: planifier };
  if (bloc.dataset.etat === "en-cours") planifier();
})();
]]

function M.suivi (nom, etat, pdf, apercu)
  return M.page("Gravure de " .. nom, {
    h.p { h.a { href = lien("/doc", nom), "Contenu et réglages" } },
    M.bloc_etat(nom, etat, pdf, apercu, true),
    h.script(script_etat),
  }, etat.etat == "en-cours" and h.noscript(h.meta { ["http-equiv"] = "refresh", content = "3" }) or nil)
end

-- Identifiant du formulaire de la page d'un document : les boutons de la barre
-- s'y rattachent par l'attribut « form », avec ou sans script.
local FORMULAIRE = "formulaire-doc"

-- Barre unique en tête de la page d'un document ; « options » ajoute ce qui
-- suit les boutons d'enregistrement.
local function barre_vue (titre, options)
  local actions = { class = "actions-document",
    h.button { type = "submit", form = FORMULAIRE, "Enregistrer" },
    h.button { type = "submit", form = FORMULAIRE, name = "graver", value = "1",
      "Enregistrer et graver" },
  }
  if options then
    actions[#actions + 1] = options
  end
  return h.header { class = "barre-vue",
    lien_documents(),
    h.h1(E(titre)),
    h.div(actions),
    h.div { class = "onglets-vue", role = "tablist", ["aria-label"] = "Vue",
      h.button { type = "button", role = "tab", id = "onglet-saisie",
        ["aria-controls"] = "panneau-saisie", ["aria-selected"] = "true", "Saisie" },
      h.button { type = "button", role = "tab", id = "onglet-apercu",
        ["aria-controls"] = "panneau-apercu", ["aria-selected"] = "false", "Aperçu" },
    },
    h.div { class = "controles-large",
      h.button { type = "button", id = "bascule-apercu", ["aria-pressed"] = "false", "Masquer l'aperçu" },
      h.button { type = "button", id = "agrandir-apercu", ["aria-pressed"] = "false", "Agrandir l'aperçu" },
    },
    formulaire_quitter(),
  }
end

local function barre_apercu ()
  return h.div { class = "barre-apercu", role = "toolbar", ["aria-label"] = "Navigation dans l'aperçu",
    h.div { class = "groupe-apercu",
      h.button { type = "button", id = "apercu-precedent", ["aria-label"] = "Page précédente",
        title = "Page précédente", "‹" },
      h.label { ["for"] = "apercu-page", "Page" },
      h.input { type = "number", id = "apercu-page", min = "1", value = "1", inputmode = "numeric" },
      h.span { id = "apercu-total", class = "note", "/ 0" },
      h.button { type = "button", id = "apercu-suivant", ["aria-label"] = "Page suivante",
        title = "Page suivante", "›" },
    },
    h.div { class = "groupe-apercu",
      h.button { type = "button", id = "apercu-zoom-moins", ["aria-label"] = "Zoom arrière",
        title = "Zoom arrière", "−" },
      h.button { type = "button", id = "apercu-zoom-plus", ["aria-label"] = "Zoom avant",
        title = "Zoom avant", "+" },
      h.button { type = "button", id = "apercu-largeur", "Largeur" },
      h.button { type = "button", id = "apercu-page-entiere", "Page entière" },
    },
  }
end

local function bloc_apercu (nom, etat, apercu)
  local elements = { barre_apercu() }
  if apercu and etat.etat ~= "fini" and etat.etat ~= "jamais" then
    elements[#elements + 1] = h.p({ id = "apercu-mention", class = "note apercu-mention" },
      "Aperçu de la gravure précédente")
  end
  elements[#elements + 1] = h.p({ id = "apercu-message", class = "note", role = "status",
    ["aria-live"] = "polite" }, "")
  elements[#elements + 1] = h.div { class = "apercu-defilement", id = "apercu-defilement",
    tabindex = "0", ["aria-label"] = "Aperçu du PDF",
    h.div { class = "apercu-pages", id = "apercu-pages" } }
  return balise("div", { class = "apercu", id = "apercu", ["data-nom"] = E(nom),
    ["data-apercu"] = apercu and "1" or "0" }, elements)
end

local function page_document (titre, saisie, apercu, tete, options)
  local panneau_saisie = balise("section", { class = "panneau panneau-saisie",
    id = "panneau-saisie", ["aria-label"] = "Saisie" }, saisie)
  local separateur = h.div { class = "separateur", id = "separateur", role = "separator",
    ["aria-orientation"] = "vertical", ["aria-valuemin"] = "20", ["aria-valuemax"] = "80",
    ["aria-valuenow"] = "50", tabindex = "0",
    title = "Glisser pour ajuster la largeur ; double-clic pour rétablir la moitié",
    ["aria-label"] = "Ajuster la largeur de la saisie et de l'aperçu" }
  local panneau_apercu = balise("section", { class = "panneau panneau-apercu",
    id = "panneau-apercu", ["aria-label"] = "Aperçu du PDF et gravure" }, apercu)
  local disposition = balise("div", { class = "disposition-document", id = "disposition-document",
    ["data-vue"] = "saisie", ["data-disposition"] = "normal" }, {
    barre_vue(titre, options),
    balise("div", { class = "panneaux" }, { panneau_saisie, separateur, panneau_apercu }),
  })
  return page(titre, { disposition, h.script(script_etat) }, tete, false, "page-document", true)
end

local function bloc_etat_gravure (nom, etat, pdf, apercu)
  return h.div { class = "etat-gravure", ["aria-label"] = "Gravure",
    M.bloc_etat(nom, etat, pdf, apercu),
  }
end

local function erreur_document (erreur)
  return (erreur and M.erreur(erreur) or "")
    .. h.p({ id = "erreur-document", class = "erreur", role = "alert", hidden = "hidden" }, "")
end

-- Ligne d'état de l'enregistrement, toujours présente pour ne rien déplacer.
local function message_document ()
  return h.p({ id = "message-document", class = "note", role = "status",
    ["aria-live"] = "polite" }, "")
end

function M.libre (nom, source, fichiers, polices, etat, pdf, erreur, apercu, auto)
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
  local explication = "1,5 s après la dernière frappe, enregistre et lance la gravure."
  -- L'explication : au survol, et lue par les lecteurs d'écran.
  local case_auto = h.span {
    h.label { class = "case-auto", title = explication,
      h.input { type = "checkbox", id = "graver_auto", name = "graver_auto", value = "1",
        form = FORMULAIRE, checked = auto and "checked" or nil,
        ["aria-describedby"] = "explication-auto" },
      " Graver automatiquement" },
    h.span { id = "explication-auto", class = "masque-visuel", explication },
  }
  local saisie = {
    erreur_document(erreur),
    h.form { method = "post", action = lien("/doc", nom), id = FORMULAIRE, class = "saisie-source",
      h.label { ["for"] = "source", class = "masque-visuel", "Source SILE (document.sil)" },
      h.textarea({ id = "source", name = "source", rows = "28", cols = "80",
        spellcheck = "false", ["data-fichiers"] = E(EncodeJson(fichiers)),
        ["data-polices"] = E(EncodeJson(polices)) }, E(source)),
    },
    message_document(),
    h.details { class = "complements",
      h.summary("Fichiers joints (" .. #fichiers .. ") et aide"),
      h.h2("Fichiers joints"),
      #liste > 0 and h.ul(liste) or h.p("Aucun fichier joint."),
      h.form { method = "post", action = lien("/fichier", nom),
        enctype = "multipart/form-data",
        h.label { ["for"] = "fichier", "Ajouter un fichier" },
        h.input { type = "file", id = "fichier", name = "fichier", required = "required" },
        h.button { type = "submit", "Envoyer" },
      },
      h.div({ id = "aide-saisie" }, ""),
    },
  }
  local apercu_elements = {
    bloc_apercu(nom, etat, apercu),
    bloc_etat_gravure(nom, etat, pdf, apercu),
  }
  local tete = h.script({ src = "/editeur.js", defer = "defer" }, "")
    .. h.script({ src = "/apercu.js", defer = "defer" }, "")
    .. (etat.etat == "en-cours" and h.noscript(h.meta { ["http-equiv"] = "refresh", content = "3" }) or "")
  return page_document("Document libre " .. nom, saisie, apercu_elements, tete, case_auto)
end

-- Complète M.document avec l'aperçu et l'état de gravure (défini plus bas).
local function document_page (nom, ordo, periodes, reglages, erreur, blocs_reglages, etat, pdf, apercu)
  -- Les boutons de la barre précèdent le formulaire : la touche Entrée
  -- enregistre.
  local form = { method = "post", action = lien("/doc", nom), id = FORMULAIRE }
  for _, bloc in ipairs(M.contenu(nom, ordo, periodes, reglages)) do
    form[#form + 1] = bloc
  end
  for _, bloc in ipairs(blocs_reglages or {}) do
    form[#form + 1] = bloc
  end
  local saisie = {
    erreur_document(erreur),
    h.div { class = "reglages-document",
      h.p { h.a { href = lien("/suivi", nom), "Suivi de la gravure et PDF" } },
      h.p { class = "note", "Enregistrez avant d'ouvrir les pièces d'un jour." },
      h.form(form),
    },
    message_document(),
  }
  local apercu_elements = {
    bloc_apercu(nom, etat, apercu),
    bloc_etat_gravure(nom, etat, pdf, apercu),
  }
  local tete = h.script({ src = "/apercu.js", defer = "defer" }, "")
  return page_document("Document " .. nom, saisie, apercu_elements, tete)
end

M.document = document_page

return M
