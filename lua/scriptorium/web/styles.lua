-- Styles de l'accueil et de la page d'un modele, à la suite de ceux de pages.
return [[
input[type=search]{font:inherit;max-width:100%;box-sizing:border-box}
:focus-visible{outline:2px solid Highlight;outline-offset:2px}
.documents{list-style:none;padding:0}
.document{border:1px solid #8886;border-radius:6px;padding:.5rem .8rem;margin:.6rem 0}
.document h3{font-size:1.1rem;margin:0}
.document p{margin:.2rem 0}
.actions-ligne{display:flex;flex-wrap:wrap;align-items:flex-start;gap:.5rem}
.bouton{display:inline-block;border:1px solid currentColor;border-radius:4px;padding:.15rem .8rem;text-decoration:none}
.menu{flex:1 1 8rem;min-width:0}
.menu>div{padding:0}
.menu summary{font-size:.9rem;opacity:.8;text-align:right}
.menu[open]{flex-basis:100%}
.menu[open] summary{text-align:left}
.menu form{margin:.3rem 0}
.message{border-left:4px solid #888;padding:.3rem .8rem}
.nouveau>label{margin-top:.5rem}
#titre{width:100%;box-sizing:border-box;padding:.3rem}
.cartes{display:grid;grid-template-columns:repeat(auto-fill,minmax(13rem,1fr));gap:.6rem}
.carte{display:grid;grid-template-columns:auto 1fr;gap:.1rem .5rem;align-content:start;border:1px solid #8886;border-radius:6px;padding:.6rem;cursor:pointer}
.carte input{grid-row:span 2;align-self:start;margin-top:.35rem}
.carte:has(input:checked){border-color:Highlight;box-shadow:0 0 0 2px Highlight}
.nouveau:not(:has(input[data-genre=modele]:checked)) .choix-grandeur{display:none}
.principal{font-weight:bold}
form:has(input[value=sections][name=mode]:checked) .bloc-jours{display:none}
form:has(input[value=periodes][name=mode]:checked) .bloc-jours{display:none}
.modele fieldset{min-width:0}
.disposition-document button.lien{border:0;background:none;padding:0 .2rem;font-size:.9rem;text-decoration:underline;cursor:pointer;color:LinkText}
.resume{font-weight:bold}
.mise-en-page input,.mise-en-page select{display:block}
#recherche-jours input{width:100%}
]]
