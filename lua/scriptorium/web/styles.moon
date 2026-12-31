-- Styles de l'accueil et de la page d'un document à modèle, à la suite de ceux de pages.
[[
input[type=search]{font:inherit;max-width:100%;box-sizing:border-box}
:focus-visible{outline:3px solid var(--accent);outline-offset:2px}
.documents{list-style:none;padding:0;margin:0}
.document,.carte{border:1px solid var(--bordure);border-radius:var(--rayon);background:var(--fond-carte);box-shadow:var(--ombre);transition:border-color .12s ease,box-shadow .12s ease,background-color .12s ease}
.document{padding:var(--espace-3) var(--espace-4);margin:var(--espace-3) 0}
.document:hover,.document:focus-within{border-color:var(--accent);box-shadow:var(--ombre-survol)}
.document h3{font-size:1.15rem;margin:0}
.document h3 a{color:var(--texte);text-decoration:none}
.document h3 a:hover{color:var(--accent);text-decoration:underline}
.document p{margin:.2rem 0}
.actions-ligne{display:flex;flex-wrap:wrap;align-items:flex-start;gap:var(--espace-2)}
.menu{flex:1 1 8rem;min-width:0}
.menu>div{padding:0}
.menu summary{font-size:.9rem;color:var(--texte-doux);text-align:right}
.menu summary:hover{color:var(--accent)}
.menu[open]{flex-basis:100%}
.menu[open] summary{text-align:left}
.menu form{margin:.3rem 0}
.message{border:1px solid var(--bordure);border-left:4px solid var(--accent);border-radius:var(--rayon-petit);background:var(--fond-carte);padding:var(--espace-2) var(--espace-3)}
.nouveau>label{margin-top:var(--espace-2)}
#titre{width:100%;box-sizing:border-box}
.cartes{display:grid;grid-template-columns:repeat(auto-fill,minmax(13rem,1fr));gap:var(--espace-3)}
.carte{display:grid;grid-template-columns:auto 1fr;gap:.1rem .5rem;align-content:start;padding:var(--espace-3);cursor:pointer}
.carte:hover{border-color:var(--accent);background:var(--fond-doux)}
.carte input{grid-row:span 2;align-self:start;margin-top:.35rem}
.carte:has(input:checked){border-color:var(--accent);background:var(--accent-fond);box-shadow:0 0 0 2px var(--accent-fond)}
.nouveau:not(:has(input[data-genre=modele]:checked)) .choix-grandeur{display:none}
.actions-formulaire{display:flex;flex-wrap:wrap;align-items:center;gap:var(--espace-2);margin-top:var(--espace-4)}
.jour{display:flex;flex-wrap:wrap;align-items:center;gap:.2rem .5rem}
.jour .note{margin:0}
.mise-en-page{margin:var(--espace-3) 0}
.mise-en-page summary{font-weight:600}
form:has(input[value=sections][name=mode]:checked) .bloc-jours{display:none}
form:has(input[value=periodes][name=mode]:checked) .bloc-jours{display:none}
.modele fieldset{min-width:0}
.disposition-document button.lien{border:0;background:none;padding:0 .2rem;font-size:.9rem;text-decoration:underline;cursor:pointer;color:var(--accent);border-radius:var(--rayon-petit)}
.disposition-document button.lien:hover{color:var(--accent-fonce)}
.resume{font-weight:bold}
.mise-en-page input,.mise-en-page select{display:block}
#recherche-jours input{width:100%}
button.icone,.bouton.icone{--cote-icone:2.2rem;box-sizing:border-box;padding:0;line-height:1;white-space:nowrap;flex:none;text-align:center}
.disposition-document button.icone,.disposition-document .bouton.icone{--cote-icone:1.75rem;margin:0}
button.icone,.bouton.icone,.entete .quitter button.icone,.disposition-document .barre-insertion button.icone,.disposition-document .barre-apercu button.icone{width:var(--cote-icone);height:var(--cote-icone);min-width:0;min-height:0;padding:0;font-size:1rem}
.entete .quitter button.icone{font-size:1.35rem}
.options-barre{display:inline-flex;align-items:center;gap:.4rem}
#bloc-gregobase{display:inline-flex;align-items:center;gap:.2rem}
#bloc-gregobase input{width:4.6rem;height:1.75rem;box-sizing:border-box;margin:0;padding:0 .3rem;font-size:.85rem}
a.bouton.icone:not([hidden]){display:inline-flex;align-items:center;justify-content:center}
button.icone:focus-visible,.bouton.icone:focus-visible{outline:3px solid var(--accent);outline-offset:2px}
]]
