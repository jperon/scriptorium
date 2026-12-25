-- Pages HTML. html.moon n'échappe rien : tout texte venu des données ou de
-- l'utilisateur passe par E (EscapeHtml), attributs compris.

local h = require("scriptorium.web.html")

local function E (texte)
  return EscapeHtml(tostring(texte))
end

local M = {}
M.E = E

local styles_pages = require("scriptorium.web.styles")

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
.disposition-document .barre-vue button,.disposition-document .barre-apercu button{font-size:.85rem;padding:.1rem .45rem;white-space:nowrap}
.barre-vue{display:flex;flex-wrap:wrap;align-items:center;gap:.25rem .4rem;padding:.2rem .5rem;font-size:.85rem;border-bottom:1px solid #8886;flex:none;min-width:0}
.barre-vue>h1{font-size:.95rem;margin:0;flex:1 1 0;min-width:2rem;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.fil-ariane{display:flex;align-items:center;gap:.25rem;white-space:nowrap;overflow:hidden;font-size:.8rem;min-width:0;flex:1 1 0}
.fil-ariane a,.fil-ariane h1{color:inherit;font-size:inherit;margin:0;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;flex:0 1 auto}
.fil-ariane h1{font-size:.95rem}
.fil-ariane a{opacity:.75}
.fil-ariane .separateur-fil{opacity:.6;flex:none}
.actions-document,.controles-large,.onglets-vue{display:flex;flex-wrap:wrap;align-items:center;gap:.25rem}
.onglets-vue{display:none}
.onglets-vue button[aria-selected=true]{font-weight:bold;border:2px solid currentColor}
.barre-vue .quitter{margin-left:0}
label.case-auto{display:flex;align-items:center;gap:.2rem;padding:0;white-space:nowrap}
.case-auto input{margin:0;width:.85rem;height:.85rem}
.masque-visuel{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
.panneaux{flex:1;min-height:0;display:flex;min-width:0}
.panneaux-edition{flex:1 1 0;min-width:0;min-height:0;display:flex}
.panneau{min-width:0;min-height:0;box-sizing:border-box;display:flex;flex-direction:column}
.panneau-saisie{flex:0 0 calc(var(--largeur-saisie,50%) - 6px);padding:0 .6rem;overflow:auto}
.panneau-plan{flex:0 0 calc(var(--largeur-plan,22%) - 6px);padding:0 .4rem;overflow:auto}
.panneau-apercu{flex:1 1 0;overflow:hidden}
.disposition-document[data-plan=cache] .panneau-plan,
.disposition-document[data-plan=cache] #separateur-plan{display:none}
.plan-entete{padding:.25rem 0}
.plan-entete input{width:100%;box-sizing:border-box;font:inherit}
.plan-niveau,.plan-pieces{list-style:none;margin:0;padding:0}
.plan-niveau .plan-niveau,.plan-niveau .plan-pieces{padding-left:.85rem}
.plan-ligne{display:flex;align-items:center;gap:.15rem;min-width:0;font-size:.85rem;line-height:1.55;border-radius:3px}
.plan-ligne:hover{background:#8881}
.plan-bascule{flex:none;width:1.1rem;border:0;background:none;padding:0;margin:0;font:inherit;line-height:1;cursor:pointer;color:inherit}
a.plan-titre,.plan-titre{flex:1 1 auto;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:inherit;text-decoration:none}
a.plan-titre:hover,a.plan-titre:focus-visible{text-decoration:underline}
.plan-titre[aria-disabled=true]{opacity:.6;font-style:italic}
.plan-piece .plan-titre{font-size:.8rem;opacity:.9}
.plan-crayon{flex:none;color:inherit;text-decoration:none;opacity:.6;padding:0 .1rem;font-size:.85rem}
.plan-crayon:hover,.plan-crayon:focus-visible{opacity:1}
[role=treeitem][aria-current=page]>.plan-ligne{background:Highlight;color:HighlightText}
[role=treeitem][aria-current=page]>.plan-ligne .plan-titre{font-weight:bold}
.plan-niveau-courant>.plan-ligne .plan-titre{font-weight:bold}
[role=treeitem]:focus-visible{outline:2px solid Highlight;outline-offset:-2px}
.plan-marque{flex:none;font-size:.75rem;line-height:1;opacity:.7;cursor:help}
.plan-marque[data-etat=a-jour]{color:#2e7d32}
.plan-marque[data-etat=en-retard]{color:#b26a00}
.plan-marque[data-etat=absent]{color:#888}
[role=treeitem][aria-current=page]>.plan-ligne .plan-marque{color:inherit;opacity:1}
.plan-autres{margin-top:.6rem;font-size:.85rem}
.plan-autres summary{cursor:pointer}
.plan-autres ul{list-style:none;margin:.2rem 0;padding-left:.8rem}
.plan-chargement,.plan-vide{font-size:.8rem;opacity:.7;padding:.1rem 0 .1rem 1.1rem}
.cm-chemin-include,.cm-chemin-chant{text-decoration:underline dotted;text-underline-offset:2px}
.panneau-saisie>.erreur,#message-document{flex:none;margin:.3rem 0}
#message-document{min-height:1.45em;font-size:.9rem}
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
@media (min-width:81.25rem){
  .barre-vue,.barre-vue .actions-document,.barre-vue .controles-large{flex-wrap:nowrap}
  .barre-vue>a,.barre-vue>.quitter,.barre-vue .actions-document,.barre-vue .controles-large{flex:none}
}
@media (min-width:60rem){
  .disposition-document[data-disposition=masque] .panneau-apercu,
  .disposition-document[data-disposition=masque] #separateur{display:none}
  .disposition-document[data-disposition=masque] .panneau-saisie{flex:1 1 auto}
  .disposition-document[data-disposition=agrandi] .panneau-saisie,
  .disposition-document[data-disposition=agrandi] #separateur,
  .disposition-document[data-disposition=agrandi] .panneau-plan,
  .disposition-document[data-disposition=agrandi] #separateur-plan{display:none}
}
@media (max-width:59.99rem){
  .onglets-vue{display:flex;order:2;flex-basis:100%}
  .controles-large{display:none}
  .panneaux{display:block;overflow:hidden;position:relative}
  .panneaux-edition{display:block;height:100%;overflow:hidden}
  .panneau{display:none;height:100%}
  .disposition-document[data-vue=saisie] .panneau-saisie,
  .disposition-document[data-vue=apercu] .panneau-apercu{display:flex}
  .separateur{display:none}
  .panneau-plan{display:none;position:absolute;top:0;bottom:0;left:0;width:min(85vw,22rem);height:auto;z-index:20;background:Canvas;border-right:1px solid #8886;box-shadow:0 0 8px #0004;padding:.3rem .5rem;overflow:auto}
  .disposition-document[data-plan=visible] .panneau-plan{display:flex;flex-direction:column}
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

-- Le guide s'ouvre dans un nouvel onglet pour ne pas perdre la saisie.
local function lien_aide (page)
  local href = "/aide"
  if page then
    href = "/aide?page=" .. page
  end
  return h.a { href = href, target = "_blank", rel = "noopener", "Aide" }
end

local function formulaire_quitter ()
  if not M.quitter then
    return ""
  end
  return h.form { method = "post", action = "/quitter", class = "quitter",
    h.button { type = "submit", "Quitter" } }
end

local function nav ()
  return h.nav { lien_documents(), lien_aide(), formulaire_quitter() }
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
      h.style(style .. styles_pages),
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

function M.case (nom, valeur, coche, texte, genre)
  return h.label {
    h.input { type = genre or "checkbox", name = nom, value = E(valeur), checked = coche and "checked" or nil },
    " " .. E(texte),
  }
end

local BULLE_GRAVER = "Compose le document et crée le PDF"
M.APERCU_VIDE = "Cliquez sur « Enregistrer et graver » : votre document apparaîtra ici."

-- Identifiant du formulaire de la page d'un document : les boutons de la barre
-- s'y rattachent par l'attribut « form », avec ou sans script.
local FORMULAIRE = "formulaire-doc"
M.FORMULAIRE = FORMULAIRE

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

local function lien (chemin, nom, partie, fichier)
  local adresse = chemin .. "?nom=" .. E(nom)
  if partie and partie ~= "" then
    adresse = adresse .. "&amp;partie=" .. E(partie)
  end
  if fichier and fichier ~= "" then
    adresse = adresse .. "&amp;fichier=" .. E(fichier)
  end
  return adresse
end
M.lien = lien
M.etats = etats

local function est_gabc (chemin)
  return type(chemin) == "string" and chemin:match("%.gabc$") ~= nil
end

-- Cible du lien « Aller à la ligne » : la page courante si l'erreur désigne
-- le fichier édité, le maître sans partie s'il désigne le maître, sinon la
-- page du fragment désigné. Un GABC s'ouvre dans le niveau courant.
local function cible_erreur (fichier, source, maitre, partie)
  if not fichier or fichier == "" or fichier == source then
    return partie
  end
  if maitre and fichier == maitre then
    return nil
  end
  return fichier
end

-- Bloc d'état, mis à jour par le script à partir de GET /etat. partie, source
-- et maitre désignent le niveau édité et le maître du document.
function M.bloc_etat (nom, etat, pdf, apercu, graver, partie, source, maitre)
  local en_cours = etat.etat == "en-cours"
  local journal = M.journal_etat(etat)
  source = source or maitre or "livre.sil"
  local blocs = { id = "etat", class = "etat", ["data-etat"] = E(etat.etat),
    ["data-nom"] = E(nom), ["data-partie"] = E(partie or ""),
    ["data-source"] = E(source), ["data-maitre"] = E(maitre or ""),
    ["data-pdf"] = pdf and "1" or "0",
    ["data-apercu"] = apercu and "1" or "0" }
  blocs[#blocs + 1] = h.p({ id = "etat-texte", role = "status" }, E(M.texte_etat(etat)))
  local erreur = etat.message and etat.message ~= ""
  blocs[#blocs + 1] = h.div({ id = "etat-erreur", class = "erreur", role = "alert",
    hidden = not erreur and "hidden" or nil },
    h.span({ id = "etat-message" }, E(etat.message or "")),
    " ",
    h.a({ href = "/aide?page=problemes", target = "_blank", rel = "noopener", class = "aide-erreur",
      "Que faire ?" }))
  local ligne = etat.ligne
  local fichier = etat.fichier or source
  local href
  if est_gabc(fichier) then
    href = lien("/doc", nom, partie, fichier)
  else
    href = lien("/doc", nom, cible_erreur(etat.fichier, source, maitre, partie))
  end
  if ligne then
    href = href .. "#ligne-" .. ligne
  end
  blocs[#blocs + 1] = h.p({ id = "etat-ligne", hidden = not ligne and "hidden" or nil },
    h.a({ href = href,
      ["data-ligne"] = ligne and tostring(ligne) or "",
      ["data-fichier"] = E(fichier) },
      ligne and ("Aller à la ligne " .. ligne) or ""))
  blocs[#blocs + 1] = h.form({ id = "etat-arreter", method = "post",
    action = lien("/arreter", nom, partie), hidden = not en_cours and "hidden" or nil },
    h.button { type = "submit", "Arrêter" })
  local actions = { id = "etat-actions", hidden = en_cours and "hidden" or nil }
  if graver then
    actions[#actions + 1] = h.form { id = "etat-graver", method = "post",
      action = lien("/graver", nom, partie),
      h.button { type = "submit", title = BULLE_GRAVER, "Graver" } }
  end
  actions[#actions + 1] = h.p({ id = "etat-liens", hidden = not pdf and "hidden" or nil },
    h.a { id = "etat-voir", href = lien("/pdf", nom, partie), "Voir le PDF" }, " · ",
    h.a { id = "etat-telecharger", href = lien("/pdf", nom, partie) .. "&amp;telecharger=1",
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
  var partie = bloc.dataset.partie || "";
  var source = bloc.dataset.source || "";
  var maitre = bloc.dataset.maitre || "";
  var minuterie = null;
  function suffixePartie(p) {
    return p ? "&partie=" + encodeURIComponent(p) : "";
  }
  function montrer(el, visible) {
    if (el) el.hidden = !visible;
  }
  function lienDoc(fichier, ligne) {
    var href;
    if (fichier && /\.gabc$/.test(fichier)) {
      href = "/doc?nom=" + encodeURIComponent(nom) + suffixePartie(partie)
        + "&fichier=" + encodeURIComponent(fichier);
    } else {
      var cible;
      if (!fichier || fichier === source) cible = partie;
      else if (maitre && fichier === maitre) cible = "";
      else cible = fichier;
      href = "/doc?nom=" + encodeURIComponent(nom) + suffixePartie(cible);
    }
    if (ligne) href += "#ligne-" + ligne;
    return href;
  }
  function appliquer(e) {
    bloc.dataset.etat = e.etat || "jamais";
    bloc.dataset.pdf = e.pdf ? "1" : "0";
    bloc.dataset.apercu = e.apercu ? "1" : "0";
    var texte = document.getElementById("etat-texte");
    if (texte) texte.textContent = e.texte || "";
    var message = document.getElementById("etat-message");
    var erreur = document.getElementById("etat-erreur");
    if (message) message.textContent = e.message || "";
    if (erreur) montrer(erreur, Boolean(e.message));
    var ligne = document.getElementById("etat-ligne");
    if (ligne) {
      var a = ligne.firstElementChild;
      var fichier = e.fichier || source;
      a.href = lienDoc(fichier, e.ligne);
      a.dataset.ligne = e.ligne || "";
      a.dataset.fichier = fichier || "";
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
    return fetch("/etat?nom=" + encodeURIComponent(nom) + suffixePartie(partie), {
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

function M.suivi (nom, titre, etat, pdf, apercu, options)
  options = options or {}
  return M.page("Gravure de " .. titre, {
    h.p { h.a { href = lien("/doc", nom, options.partie), "Contenu et réglages" } },
    M.bloc_etat(nom, etat, pdf, apercu, true, options.partie, options.source, options.maitre),
    h.script(script_etat),
  }, etat.etat == "en-cours" and h.noscript(h.meta { ["http-equiv"] = "refresh", content = "3" }) or nil)
end

local function fil_ariane (fil, nom)
  if not fil or #fil <= 1 then
    return ""
  end
  local elements = { class = "fil-ariane", ["aria-label"] = "Fil d’Ariane" }
  local dernier = #fil
  for i, noeud in ipairs(fil) do
    if i > 1 then
      elements[#elements + 1] = h.span({ class = "separateur-fil", ["aria-hidden"] = "true" }, " › ")
    end
    if i == dernier then
      elements[#elements + 1] = h.h1({ title = E(noeud.titre) }, E(noeud.titre))
    else
      elements[#elements + 1] = h.a {
        href = lien("/doc", nom, noeud.partie),
        title = E(noeud.titre),
        E(noeud.titre),
      }
    end
  end
  return h.nav(elements)
end

-- Barre unique en tête de la page d'un document ; « options » ajoute ce qui
-- suit les boutons d'enregistrement, « fil » le fil d'Ariane d'un niveau.
local function barre_vue (nom, titre, options, aide_page, fil, avec_plan)
  local actions = { class = "actions-document",
    h.button { type = "submit", form = FORMULAIRE, "Enregistrer" },
    h.button { type = "submit", form = FORMULAIRE, name = "graver", value = "1",
      title = BULLE_GRAVER, "Enregistrer et graver" },
  }
  if avec_plan then
    actions[#actions + 1] = h.button { type = "button", id = "bascule-plan",
      ["aria-pressed"] = "true", ["aria-controls"] = "panneau-plan",
      title = "Afficher ou masquer le plan", "Plan" }
  end
  if options then
    actions[#actions + 1] = options
  end
  local fil_html = fil_ariane(fil or {}, nom)
  local titre_barre = fil_html ~= "" and fil_html or h.h1(E(titre))
  return h.header { class = "barre-vue",
    lien_documents(),
    lien_aide(aide_page),
    titre_barre,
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

local function bloc_apercu (nom, etat, apercu, perime, partie)
  local elements = { barre_apercu() }
  local mention
  if perime then
    mention = "Aperçu antérieur à vos dernières modifications"
  elseif apercu and etat.etat ~= "fini" and etat.etat ~= "jamais" then
    mention = "Aperçu de la gravure précédente"
  end
  if mention then
    elements[#elements + 1] = h.p({ id = "apercu-mention", class = "note apercu-mention" }, mention)
  end
  elements[#elements + 1] = h.p({ id = "apercu-message", class = "note", role = "status",
    ["aria-live"] = "polite" }, apercu and "" or M.APERCU_VIDE)
  elements[#elements + 1] = h.div { class = "apercu-defilement", id = "apercu-defilement",
    tabindex = "0", ["aria-label"] = "Aperçu du PDF",
    h.div { class = "apercu-pages", id = "apercu-pages" } }
  return balise("div", { class = "apercu", id = "apercu", ["data-nom"] = E(nom),
    ["data-partie"] = E(partie or ""),
    ["data-apercu"] = apercu and "1" or "0" }, elements)
end

local function bloc_etat_gravure (nom, etat, pdf, apercu, partie, source, maitre)
  return h.div { class = "etat-gravure", ["aria-label"] = "Gravure",
    M.bloc_etat(nom, etat, pdf, apercu, false, partie, source, maitre),
  }
end

-- d : { nom, etat, pdf, apercu, partie, source_nom, fil, avec_plan } ;
-- saisie : blocs du panneau de gauche.
function M.page_document (titre, saisie, d, tete, options)
  local maitre = d.editable and d.editable.source
  local source = d.source_nom or maitre
  local apercu = {
    bloc_apercu(d.nom, d.etat, d.apercu, d.apercu_perime, d.partie),
    bloc_etat_gravure(d.nom, d.etat, d.pdf, d.apercu, d.partie, source, maitre),
  }
  local panneau_saisie = balise("section", { class = "panneau panneau-saisie",
    id = "panneau-saisie", ["aria-label"] = "Saisie" }, saisie)
  local separateur = h.div { class = "separateur", id = "separateur", role = "separator",
    ["aria-orientation"] = "vertical", ["aria-valuemin"] = "20", ["aria-valuemax"] = "80",
    ["aria-valuenow"] = "50", tabindex = "0",
    title = "Glisser pour ajuster la largeur ; double-clic pour rétablir la moitié",
    ["aria-label"] = "Ajuster la largeur de la saisie et de l'aperçu" }
  local panneau_apercu = balise("section", { class = "panneau panneau-apercu",
    id = "panneau-apercu", ["aria-label"] = "Aperçu du PDF et gravure" }, apercu)
  local panneaux = {}
  if d.avec_plan then
    panneaux[#panneaux + 1] = balise("section", { class = "panneau panneau-plan",
      id = "panneau-plan", ["aria-label"] = "Plan", ["data-nom"] = E(d.nom),
      ["data-maitre"] = E(d.editable and d.editable.source or ""),
      ["data-fichier"] = E(d.fichier or ""),
      ["data-partie"] = E(d.partie or "") }, {
      h.div { class = "plan-entete",
        h.label({ ["for"] = "plan-filtre", class = "masque-visuel" }, "Filtrer le plan"),
        h.input { type = "search", id = "plan-filtre", placeholder = "Filtrer…",
          autocomplete = "off", spellcheck = "false" },
      },
      h.div { class = "plan-arbre", id = "plan-arbre", role = "tree",
        ["aria-label"] = "Plan du document" },
      h.details { class = "plan-autres", id = "plan-autres",
        h.summary("Autres fichiers"),
        h.ul({ id = "plan-autres-liste", class = "plan-niveau" }),
      },
    })
    panneaux[#panneaux + 1] = h.div { class = "separateur", id = "separateur-plan",
      role = "separator", ["aria-orientation"] = "vertical",
      ["aria-valuemin"] = "12", ["aria-valuemax"] = "45", ["aria-valuenow"] = "22",
      tabindex = "0",
      title = "Glisser pour ajuster la largeur du plan ; double-clic pour rétablir la largeur par défaut",
      ["aria-label"] = "Ajuster la largeur du plan" }
  end
  panneaux[#panneaux + 1] = balise("div", { class = "panneaux-edition" },
    { panneau_saisie, separateur, panneau_apercu })
  local aide_page = d.reglages and d.reglages.type == "libre" and "ecrire" or "modele"
  local disposition = balise("div", { class = "disposition-document", id = "disposition-document",
    ["data-vue"] = "saisie", ["data-disposition"] = "normal",
    ["data-plan"] = d.avec_plan and "visible" or nil }, {
    barre_vue(d.nom, titre, options, aide_page, d.fil, d.avec_plan),
    balise("div", { class = "panneaux" }, panneaux),
  })
  return page(titre, { disposition, h.script(script_etat) }, tete, false, "page-document", true)
end

function M.erreur_document (erreur)
  return (erreur and M.erreur(erreur) or "")
    .. h.p({ id = "erreur-document", class = "erreur", role = "alert", hidden = "hidden" }, "")
end

-- Ligne d'état de l'enregistrement, toujours présente pour ne rien déplacer.
function M.message_document (texte)
  return h.p({ id = "message-document", class = "note", role = "status",
    ["aria-live"] = "polite" }, E(texte or ""))
end

function M.libre (d)
  local nom, source, fichiers = d.nom, d.source, d.fichiers
  local polices, etat, erreur = d.polices, d.etat, d.erreur
  local auto = d.reglages.graver_auto == true
  local partie = d.partie
  local fichier = d.fichier
  local source_nom = d.source_nom or d.editable.source
  local liste = {}
  for _, nom_fichier in ipairs(fichiers) do
    liste[#liste + 1] = h.li {
      E(nom_fichier), " ",
      h.form { method = "post", action = lien("/fichier/supprimer", nom, partie),
        h.input { type = "hidden", name = "fichier", value = E(nom_fichier) },
        h.button { type = "submit", "Supprimer" },
      },
    }
  end
  local message_autres = ""
  if fichier and d.autres_jours and d.autres_jours > 0 then
    if d.autres_jours == 1 then
      message_autres = "Ce chant figure aussi dans un autre jour : la correction y vaudra aussi."
    else
      message_autres = "Ce chant figure aussi dans " .. d.autres_jours
        .. " autres jours : la correction y vaudra aussi."
    end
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
  local refaire = ""
  if d.modele then
    refaire = h.div({ class = "refaire" },
      h.p({ class = "note" }, "La grandeur et la mise en page se choisissent à la création et ne changent plus ensuite."),
      h.form { method = "post", action = lien("/refaire", nom),
        h.button { type = "submit", "Nouveau modele avec les mêmes choix" },
      })
  end
  local saisie = {
    M.erreur_document(erreur),
    h.form { method = "post", action = lien("/doc", nom, partie, fichier), id = FORMULAIRE, class = "saisie-source",
      h.label { ["for"] = "source", class = "masque-visuel",
        fichier and ("Chant GABC (" .. E(d.titre_piece or source_nom) .. ")")
          or ("Source SILE (" .. E(source_nom) .. ")") },
      h.textarea({ id = "source", name = "source", rows = "28", cols = "80",
        spellcheck = "false", ["data-fichiers"] = E(EncodeJson(fichiers)),
        ["data-polices"] = E(EncodeJson(polices)),
        ["data-source"] = E(source_nom),
        ["data-nom"] = E(nom),
        ["data-partie"] = partie and E(partie) or nil,
        ["data-fichier"] = fichier and E(fichier) or nil,
        ["data-gabc"] = fichier and "1" or nil,
        ["data-modele"] = d.modele and "1" or nil }, E(source)),
    },
    M.message_document(message_autres),
    h.details { class = "complements",
      h.summary("Fichiers joints (" .. #fichiers .. ") et aide"),
      h.h2("Fichiers joints"),
      #liste > 0 and h.ul(liste) or h.p("Aucun fichier joint."),
      h.form { method = "post", action = lien("/fichier", nom, partie),
        enctype = "multipart/form-data",
        h.label { ["for"] = "fichier", "Ajouter un fichier" },
        h.input { type = "file", id = "fichier", name = "fichier", required = "required" },
        h.button { type = "submit", "Envoyer" },
      },
      refaire,
      h.div({ id = "aide-saisie" }, ""),
    },
  }
  local tete = h.script({ src = "/editeur.js", defer = "defer" }, "")
    .. h.script({ src = "/apercu.js", defer = "defer" }, "")
    .. (etat.etat == "en-cours" and h.noscript(h.meta { ["http-equiv"] = "refresh", content = "3" }) or "")
  local titre_page
  if partie or fichier then
    titre_page = (d.titre_niveau or fichier or partie) .. " — " .. d.titre
  else
    titre_page = d.modele and ("Modele " .. d.titre) or ("Document libre " .. d.titre)
  end
  return M.page_document(titre_page, saisie, d, tete, case_auto)
end

return M
