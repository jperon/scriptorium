-- Pages HTML. html.moon n'échappe rien : tout texte venu des données ou de
-- l'utilisateur passe par E (EscapeHtml), attributs compris.

h = require("scriptorium.web.html")
icones = require("scriptorium.web.icones")

E = (texte) ->
  return EscapeHtml(tostring(texte))

M = {}
M.E = E

styles_pages = require("scriptorium.web.styles")

style = [[
:root{
  color-scheme:light dark;
  --police-interface:system-ui,-apple-system,"Segoe UI",Roboto,"Helvetica Neue",Arial,sans-serif;
  --police-titres:Georgia,"Times New Roman",serif;
  --police-chasse:ui-monospace,"SFMono-Regular",Menlo,Consolas,"Liberation Mono",monospace;
  --fond:light-dark(#faf7f2,#171614);
  --fond-carte:light-dark(#fffdf9,#201e1b);
  --fond-doux:light-dark(#f3eee6,#26231f);
  --fond-champ:light-dark(#ffffff,#1c1a17);
  --texte:light-dark(#1c1a17,#ece7df);
  --texte-doux:light-dark(#5c544a,#b6ada0);
  --bordure:light-dark(#918575,#7a7063);
  --bordure-forte:light-dark(#7c7061,#958a7b);
  --accent:light-dark(#9b1c1c,#f19595);
  --accent-fonce:light-dark(#7a1414,#ffb0b0);
  --sur-accent:light-dark(#ffffff,#1a1614);
  --accent-fond:light-dark(#f7e4e4,#3a2222);
  --accent-bordure:light-dark(#d7a6a6,#7a4444);
  --selection:light-dark(#f1d4d4,#5a3030);
  --vert:light-dark(#256b2b,#7bc47f);
  --orange:light-dark(#8a5100,#e0a44a);
  --erreur:light-dark(#9b1c1c,#f19595);
  --erreur-fond:light-dark(#fbeeee,#3a2020);
  --papier:#ffffff;
  --ombre:0 1px 2px light-dark(rgba(40,30,20,.12),rgba(0,0,0,.5)),0 4px 12px light-dark(rgba(40,30,20,.06),rgba(0,0,0,.3));
  --ombre-survol:0 2px 4px light-dark(rgba(40,30,20,.16),rgba(0,0,0,.55)),0 6px 16px light-dark(rgba(40,30,20,.08),rgba(0,0,0,.4));
  --rayon:6px;
  --rayon-petit:4px;
  --espace-1:.25rem;
  --espace-2:.5rem;
  --espace-3:.75rem;
  --espace-4:1rem;
  --espace-5:1.5rem;
  --espace-6:2rem;
  --editeur-fond:light-dark(#fffdf9,#1e1c19);
  --editeur-gouttiere:light-dark(#f3eee6,#252320);
  --editeur-ligne-active:light-dark(#f4efe7,#282521);
  --editeur-gouttiere-active:light-dark(#ece4d8,#2f2b26);
  --editeur-crochet:light-dark(#cfe8d8,#2e5e3c);
  --editeur-crochet-bord:var(--vert);
  --editeur-crochet-ko:light-dark(#f8d7d7,#642626);
  --editeur-recherche:light-dark(#ffe9a8,#5c4910);
  --editeur-recherche-active:light-dark(#ffd070,#7a5f12);
  --editeur-occurrence:light-dark(#e2efd8,#35473f);
  --editeur-panneau:var(--fond-doux);
  --editeur-champ:var(--fond-champ);
  --editeur-bouton:light-dark(#ebe4d8,#3a3530);
  --syntaxe-commentaire:light-dark(#6b6258,#b8b0a4);
  --syntaxe-mot-cle:light-dark(#0b4f8a,#8ab4f8);
  --syntaxe-chaine:light-dark(#7a3a10,#f0b47e);
  --syntaxe-nombre:light-dark(#5b2a86,#c9a7ff);
  --syntaxe-atome:light-dark(#1a5e2e,#a5d6a7);
  --syntaxe-operateur:light-dark(#4a4a4a,#d4d4d4);
  --syntaxe-ponctuation:light-dark(#333333,#e0e0e0);
  --syntaxe-propriete:light-dark(#6a3d00,#ffd580);
  --syntaxe-type:light-dark(#14532d,#a5d6a7);
  --syntaxe-variable:light-dark(#1f3a5f,#cfe2ff);
  --syntaxe-balise:light-dark(#005a5a,#80cbc4);
  --syntaxe-meta:light-dark(#5b2a86,#c9a7ff);
  --syntaxe-echappement:light-dark(#7a3a10,#f8c58a);
  --syntaxe-invalide:light-dark(#b00020,#ff8a8a);
}
html{background:var(--fond)}
body{font-family:var(--police-interface);background:var(--fond);color:var(--texte);max-width:46rem;margin:0 auto;padding:0 1rem 3rem;line-height:1.55;overflow-wrap:anywhere;accent-color:var(--accent)}
::selection{background:var(--selection);color:var(--texte)}
a{color:var(--accent);text-underline-offset:.15em}
::placeholder{color:var(--texte-doux);opacity:1}
a:hover{color:var(--accent-fonce)}
:focus-visible{outline:3px solid var(--accent);outline-offset:2px}
h1,h2,h3{line-height:1.25;color:var(--texte)}
h1{font-size:1.65rem;margin:1.2rem 0 .8rem}
h2{font-size:1.3rem;margin-top:var(--espace-6)}
body:not(.page-document) h1,body:not(.page-document) h2,body:not(.page-document) h3{font-family:var(--police-titres)}
.entete,.barre-vue{display:flex;flex-wrap:wrap;align-items:center;gap:var(--espace-1) var(--espace-2);background:var(--fond-carte);border-bottom:1px solid var(--bordure);color:var(--texte);min-width:0}
.entete{margin:0 -1rem var(--espace-5);padding:.2rem 1rem;font-size:.9rem;line-height:1.35;border-image:linear-gradient(var(--fond-carte) calc(100% - 1px),var(--bordure) 0) fill 0/0/0 100vmax}
.entete .quitter button{font-size:.85rem;padding:.1rem .35rem}
.marque{font-family:var(--police-titres);font-weight:700;font-size:1.05rem;line-height:1.2;color:var(--texte);text-decoration:none;white-space:nowrap;flex:none}
.marque:hover{color:var(--accent);text-decoration:none}
.entete-liens,.barre-vue>.entete-liens{display:flex;align-items:center;gap:var(--espace-3);font-size:.9rem;white-space:nowrap;flex:none}
.entete-liens a{color:var(--texte);text-decoration:none;padding:.05rem .1rem;border-radius:var(--rayon-petit)}
.entete-liens a:hover{color:var(--accent);background:var(--fond-doux)}
.entete-liens a[aria-current=page]{color:var(--accent);font-weight:600;text-decoration:underline;text-underline-offset:.2em}
.quitter{display:flex;margin-left:auto;flex:none}
.quitter button{margin:0}
button,.bouton{font:inherit;font-family:var(--police-interface);color:var(--texte);background:var(--fond-carte);border:1px solid var(--bordure-forte);border-radius:var(--rayon);padding:.35rem .85rem;margin:var(--espace-1) var(--espace-1) var(--espace-1) 0;line-height:1.25;cursor:pointer;text-decoration:none;display:inline-flex;align-items:center;justify-content:center;gap:.3rem;transition:background-color .12s ease,border-color .12s ease,color .12s ease,box-shadow .12s ease}
button:hover,.bouton:hover{background:var(--fond-doux);border-color:var(--texte-doux);color:var(--texte)}
button:active,.bouton:active{background:var(--accent-fond);border-color:var(--accent)}
button:focus-visible,.bouton:focus-visible{outline:3px solid var(--accent);outline-offset:2px}
button:disabled,.bouton[aria-disabled=true]{opacity:.55;cursor:not-allowed}
button[aria-pressed=true],.bouton[aria-pressed=true]{background:var(--accent-fond);border-color:var(--accent);color:var(--accent);box-shadow:inset 0 0 0 1px var(--accent)}
button.principal,.bouton.principal{background:var(--accent);border-color:var(--accent);color:var(--sur-accent);font-weight:600}
button.principal:hover,.bouton.principal:hover{background:var(--accent-fonce);border-color:var(--accent-fonce);color:var(--sur-accent)}
button.principal:active,.bouton.principal:active{background:var(--accent-fonce);border-color:var(--accent-fonce)}
button.danger,.bouton.danger{color:var(--accent);border-color:var(--accent);background:var(--fond-carte)}
button.danger:hover,.bouton.danger:hover{background:var(--accent-fond);border-color:var(--accent);color:var(--accent-fonce)}
button.discret,.quitter button{background:none;border-color:transparent;color:var(--texte-doux);padding:.2rem .45rem;font-weight:400}
button.discret:hover,.quitter button:hover{background:var(--fond-doux);border-color:var(--bordure);color:var(--accent)}
fieldset{margin:var(--espace-4) 0;border:1px solid var(--bordure);border-radius:var(--rayon);padding:var(--espace-3) var(--espace-4);background:var(--fond-carte);min-width:0}
legend{font-weight:600;padding:0 var(--espace-1)}
label{display:block;padding:var(--espace-1) 0}
input[type=text],input[type=number],input[type=search],select,textarea{font:inherit;max-width:100%;color:var(--texte);background:var(--fond-champ);border:1px solid var(--bordure-forte);border-radius:var(--rayon-petit)}
input[type=text],input[type=number],input[type=search],select{padding:.35rem .45rem}
input[type=file]{max-width:100%;font:inherit;color:var(--texte)}
input[type=number]{width:6rem}
input[type=checkbox],input[type=radio]{accent-color:var(--accent);width:1rem;height:1rem;vertical-align:middle}
input:focus-visible,select:focus-visible,textarea:focus-visible{outline:3px solid var(--accent);outline-offset:1px}
summary{cursor:pointer;padding:.3rem 0}
details>div{padding-left:1rem}
.versions-liste{margin:var(--espace-3) 0;padding-left:1.2rem}
.versions-liste a[aria-current="true"]{font-weight:600}
.version-texte .ligne-changee,.version-texte mark{background:var(--accent-fond);color:var(--texte);border-bottom:2px solid var(--accent);padding:0 .05em}
pre{white-space:pre-wrap;font-size:.8rem;background:var(--fond-doux);border:1px solid var(--bordure);border-radius:var(--rayon-petit);padding:var(--espace-2)}
.jour label{display:inline;margin-right:.6rem}
.cm-panels label{display:inline-flex;align-items:center;gap:var(--espace-1);padding:0;margin-right:.6rem}
.erreur{border:1px solid var(--erreur);border-left:4px solid var(--erreur);border-radius:var(--rayon-petit);background:var(--erreur-fond);color:var(--texte);padding:var(--espace-2) var(--espace-3);white-space:pre-wrap}
.note{font-size:.9rem;color:var(--texte-doux)}
form:has(input[value=sections][name=mode]:checked) .bloc-periodes{display:none}
form:has(input[value=periodes][name=mode]:checked) .bloc-sections{display:none}
form:has(input[value=jours][name=mode]:checked) .bloc-sections{display:none}
form:has(input[value=jours][name=mode]:checked) .bloc-periodes{display:none}
body.page-document{max-width:none;margin:0;padding:0;height:100vh;height:100dvh;overflow:hidden}
.disposition-document{height:100%;display:flex;flex-direction:column}
.disposition-document.glisse{cursor:col-resize;user-select:none;-webkit-user-select:none}
.disposition-document button{margin:0;padding:.25rem .6rem}
.disposition-document .barre-vue button{font-size:.8rem;padding:.08rem .3rem;line-height:1.2;white-space:nowrap}
.disposition-document .barre-apercu button{font-size:.85rem;padding:.1rem .35rem;line-height:1.2;white-space:nowrap}
.barre-vue{flex:none;padding:.15rem .4rem;font-size:.8rem;line-height:1.35;gap:.2rem .3rem}
.barre-vue>h1{font-size:.95rem;margin:0;flex:1 1 0;min-width:2rem;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.barre-vue .marque{font-size:.95rem}
.barre-vue .entete-liens{font-size:.8rem;gap:.35rem}
.fil-ariane{display:flex;align-items:center;gap:var(--espace-1);white-space:nowrap;overflow:hidden;font-size:.8rem;min-width:0;flex:1 1 0}
.fil-ariane a,.fil-ariane h1{font-size:inherit;margin:0;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;flex:0 1 auto}
.fil-ariane a{color:var(--texte-doux);text-decoration:none}
.fil-ariane a:hover{color:var(--accent);text-decoration:underline}
.fil-ariane .fil-document{flex:0 0 auto;max-width:min(12em, 30vw);min-width:0}
.fil-ariane h1{font-size:.95rem;color:var(--texte);flex:1 1 auto;min-width:0}
.fil-ariane .separateur-fil{color:var(--texte-doux);flex:none}
.fil-milieu{flex:0 99999 auto;min-width:1em;max-width:max-content;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:var(--texte-doux)}
.fil-milieu a,.fil-milieu .separateur-fil{display:inline;overflow:visible;text-overflow:clip}
.actions-document,.controles-large,.onglets-vue{display:flex;flex-wrap:wrap;align-items:center;gap:.15rem}
.onglets-vue{display:none}
.onglets-vue button[aria-selected=true]{font-weight:bold;background:var(--accent-fond);border-color:var(--accent);color:var(--accent)}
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
.plan-entete{padding:var(--espace-1) 0}
.plan-entete input{width:100%;box-sizing:border-box;font:inherit;padding:.2rem .35rem}
.plan-niveau,.plan-pieces{list-style:none;margin:0;padding:0}
.plan-niveau .plan-niveau,.plan-niveau .plan-pieces{padding-left:.85rem}
.plan-ligne{display:flex;align-items:center;gap:.15rem;min-width:0;font-size:.85rem;line-height:1.55;border-radius:var(--rayon-petit)}
.plan-ligne:hover{background:var(--fond-doux)}
.plan-bascule{flex:none;width:1.1rem;border:0;background:none;padding:0;margin:0;font:inherit;line-height:1;cursor:pointer;color:inherit;border-radius:var(--rayon-petit)}
a.plan-titre,.plan-titre{flex:1 1 auto;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:inherit;text-decoration:none}
a.plan-titre:hover,a.plan-titre:focus-visible{text-decoration:underline}
.plan-titre[aria-disabled=true]{color:var(--texte-doux);font-style:italic}
.plan-piece .plan-titre{font-size:.8rem;opacity:.9}
.plan-crayon{flex:none;color:var(--texte-doux);text-decoration:none;padding:0 .1rem;font-size:.85rem}
.plan-crayon:hover,.plan-crayon:focus-visible{color:var(--accent)}
.plan-actions{position:relative;flex:none;display:flex}
.disposition-document .plan-menu-bouton{opacity:0;width:1.2rem;height:1.3rem;padding:0;margin:0;border:0;background:none;color:var(--texte-doux);font-size:.9rem;line-height:1;border-radius:var(--rayon-petit)}
.plan-ligne:hover .plan-menu-bouton,.plan-ligne:focus-within .plan-menu-bouton,.plan-menu-bouton:focus-visible,.plan-menu-bouton[aria-expanded=true]{opacity:1}
.plan-menu-bouton:hover,.plan-menu-bouton:focus-visible{color:var(--accent);background:var(--fond-doux)}
@media (hover:none),(pointer:coarse){.plan-menu-bouton{opacity:1}}
.plan-menu{position:absolute;right:0;top:100%;z-index:30;box-sizing:border-box;width:max-content;max-width:calc(100vw - 1rem);display:flex;flex-direction:column;padding:.15rem;background:var(--fond-carte);border:1px solid var(--bordure);border-radius:var(--rayon);box-shadow:var(--ombre)}
.plan-menu.plan-menu-haut{top:auto;bottom:100%}
.plan-menu[hidden]{display:none}
.disposition-document .plan-menu-item{font-size:.8rem;text-align:left;justify-content:flex-start;border:0;border-radius:var(--rayon-petit);padding:.25rem .45rem;margin:0;background:none;white-space:normal}
.plan-menu-item:hover,.plan-menu-item:focus-visible{background:var(--accent-fond);color:var(--accent)}
.plan-menu-item:disabled{opacity:.5}
.plan-message{display:flex;flex-wrap:wrap;align-items:center;gap:.25rem;margin:.2rem 0;font-size:.8rem}
.plan-message:empty{display:none}
.plan-message-erreur{color:var(--accent);font-weight:600}
dialog.plan-confirmation{border:1px solid var(--bordure);border-radius:var(--rayon);background:var(--fond-carte);color:var(--texte);box-shadow:var(--ombre);padding:var(--espace-4);max-width:min(90vw,22rem)}
dialog.plan-confirmation::backdrop{background:rgba(0,0,0,.35)}
.plan-ajout-jour input[type=text]{width:100%;box-sizing:border-box;margin-top:.2rem}
.plan-saisie-chant{border:1px solid var(--bordure);border-radius:var(--rayon-petit);padding:.3rem .45rem .4rem;margin:.3rem 0}
.plan-saisie-chant legend{font-weight:600;padding:0 .2rem}
.plan-saisie-chant label,.plan-recherche-chant label{display:block;font-size:.8rem;padding:.15rem 0 0}
.plan-saisie-chant input,.plan-recherche-chant input{width:100%;box-sizing:border-box}
.plan-saisie-chant button{margin:.35rem 0 0}
.plan-recherche-chant{margin:.3rem 0}
.plan-recherche-etat{margin:.15rem 0}
.plan-resultats-chants{list-style:none;margin:.2rem 0 0;padding:0;max-height:12rem;overflow:auto;border:1px solid var(--bordure);border-radius:var(--rayon-petit);background:var(--fond-champ)}
.plan-resultat-chant{display:flex;justify-content:space-between;gap:.5rem;padding:.3rem .45rem;font-size:.85rem;cursor:pointer}
.plan-resultat-chant:hover,.plan-resultat-chant:focus-visible,.plan-resultat-chant[aria-selected=true]{background:var(--accent-fond);color:var(--accent);outline:none}
.plan-chant-titre{min-width:0;overflow-wrap:anywhere}
.plan-chant-genre{flex:none;color:var(--texte-doux);font-size:.8rem}
.plan-confirmation-actions{display:flex;justify-content:flex-end;gap:.3rem;margin-top:.6rem}
[role=treeitem][aria-current=page]>.plan-ligne{background:var(--accent-fond);color:var(--accent)}
[role=treeitem][aria-current=page]>.plan-ligne .plan-titre{font-weight:bold}
.plan-niveau-courant>.plan-ligne .plan-titre{font-weight:bold}
[role=treeitem]:focus-visible{outline:2px solid var(--accent);outline-offset:-2px}
.plan-marque{flex:none;font-size:.75rem;line-height:1;color:var(--texte-doux);cursor:help}
.plan-marque[data-etat=a-jour]{color:var(--vert)}
.plan-marque[data-etat=en-retard]{color:var(--orange)}
.plan-marque[data-etat=absent]{color:var(--texte-doux)}
[role=treeitem][aria-current=page]>.plan-ligne .plan-marque{color:inherit;opacity:1}
.plan-repartir{margin-top:.6rem;font-size:.85rem}
.plan-repartir p{margin:.2rem 0 .4rem}
.plan-autres{margin-top:.6rem;font-size:.85rem}
.plan-autres summary{cursor:pointer}
.plan-autres ul{list-style:none;margin:.2rem 0;padding-left:0}
.plan-fichier-joint>.plan-ligne{padding:.05rem 0}
.plan-joint-nom{font-size:.8rem}
.plan-joint-actions{display:inline-flex;gap:.1rem;align-items:center;margin-left:.2rem;flex:none}
.plan-joint-action{font-size:.9rem;line-height:1;padding:.05rem .2rem;text-decoration:none;cursor:pointer;color:inherit;background:none;border:0}
.plan-joint-action:hover,.plan-joint-action:focus-visible{opacity:.7}
.plan-joint-supprimer{display:inline;margin:0}
.plan-joint-supprimer button{font-size:.9rem;line-height:1;padding:.05rem .2rem}
.plan-joint-dossier-nom{background:none;border:0;padding:0;font:inherit;cursor:pointer;text-align:left}
.plan-joint-ajout{display:flex;flex-direction:column;gap:.2rem;margin-top:.5rem;padding-top:.4rem;border-top:1px solid var(--bordure)}
.plan-joint-ajout label{font-size:.8rem}
.plan-joint-ajout input[type="file"],.plan-joint-ajout input[type="text"]{max-width:100%;font-size:.8rem}
.plan-chargement,.plan-vide{font-size:.8rem;color:var(--texte-doux);padding:.1rem 0 .1rem 1.1rem}
.cm-chemin-include,.cm-chemin-chant{text-decoration:underline dotted;text-underline-offset:2px}
.panneau-saisie>.erreur,#message-document{flex:none;margin:.3rem 0}
#message-document{font-size:.9rem;min-height:0}
#message-document:empty{margin:0}
.saisie-source{flex:1 1 0;min-height:12rem;display:flex;flex-direction:column;margin:0;padding:.25rem 0 0}
.saisie-source textarea{flex:1;min-height:0;width:100%;box-sizing:border-box;resize:none}
.zone-editeur{flex:1;min-height:0;display:flex;flex-direction:column}
.zone-editeur .cm-editor{flex:1;min-height:0}
.barre-insertion{flex:none;position:relative;margin:0 0 2px}
.barre-insertion [role=toolbar]{display:flex;gap:2px;flex-wrap:wrap}
.disposition-document .barre-insertion button{font-size:.8rem;line-height:1.2;height:26px;padding:0 .25rem;white-space:nowrap}
.barre-insertion [data-action=gras]{font-weight:700;min-width:1.8rem}
.barre-insertion [data-action=italique]{font-style:italic;min-width:1.8rem}
.barre-insertion [data-action=rouge]{color:var(--accent)}
.cm-ligne-fautive{background:var(--erreur-fond)!important;box-shadow:inset 3px 0 var(--erreur)}
#etat-ligne{margin:.2rem 0}
.choix-image{position:absolute;z-index:10;top:100%;right:0;max-width:100%;max-height:14rem;overflow:auto;display:flex;flex-direction:column;background:var(--fond-carte);border:1px solid var(--bordure);border-radius:var(--rayon);box-shadow:var(--ombre)}
.choix-image[hidden]{display:none}
.disposition-document .choix-image button{flex:none;text-align:left}
.complements{flex:none;max-height:50%;overflow:auto;margin:0}
.complements h2{font-size:1.1rem;margin:.3rem 0}
.complements>div{padding-left:0}
.separateur{flex:0 0 12px;cursor:col-resize;background:var(--fond-doux);border-inline:1px solid var(--bordure);position:relative;touch-action:none;color:var(--texte-doux)}
.separateur::after{content:"";position:absolute;top:50%;left:50%;width:6px;height:3.5rem;border-radius:var(--rayon-petit);transform:translate(-50%,-50%);background:currentColor;opacity:.6}
.separateur:hover,.separateur.actif{background:var(--accent-fond);color:var(--accent)}
.separateur:hover::after,.separateur.actif::after,.separateur:focus-visible::after{opacity:1}
.separateur:focus-visible{outline:3px solid var(--accent);outline-offset:-3px}
.apercu{position:relative;display:flex;flex-direction:column;flex:1;min-height:0}
.barre-apercu{display:flex;flex-wrap:wrap;align-items:center;gap:.2rem .4rem;padding:.2rem .4rem;border-bottom:1px solid var(--bordure);flex:none;font-size:.85rem;line-height:1.35}
.groupe-apercu{display:flex;flex-wrap:nowrap;align-items:center;gap:.2rem;flex:none}
.groupe-apercu-disposition{margin-left:auto}
.barre-apercu label{display:inline;padding:0}
.barre-apercu input[type=number]{width:3rem;padding:.05rem .2rem}
.apercu-defilement{flex:1;min-height:0;overflow:auto;background:var(--fond-doux);padding:var(--espace-2);box-sizing:border-box}
.apercu-defilement:focus-visible{outline:2px solid var(--accent);outline-offset:-2px}
.apercu-pages{display:flex;flex-direction:column;align-items:center}
.apercu-page{position:relative;flex:none;background:var(--papier);box-shadow:var(--ombre);margin-bottom:var(--espace-3);overflow:hidden}
.apercu-canvas{display:block}
.apercu-lien{position:absolute;display:block;background:transparent;border:0;cursor:pointer}
.apercu-lien:hover,.apercu-lien:focus-visible{background:var(--accent-fond);outline:2px solid var(--accent)}
.apercu-mention{padding:.25rem .5rem;margin:0;border-bottom:1px solid var(--accent-bordure);background:var(--accent-fond);color:var(--texte)}
.choix-apercu{padding:.1rem .5rem;margin:0;font-size:.8rem;border-bottom:1px solid var(--accent-bordure);background:var(--fond-carte);color:var(--texte-doux)}
.choix-apercu-actif{font-weight:600;color:var(--texte)}
.choix-apercu-lien{color:var(--accent);text-decoration:none}
.choix-apercu-lien:hover{text-decoration:underline}
.choix-apercu-sep{margin:0 .35rem;color:var(--texte-doux)}
#apercu-avis{padding:.15rem .5rem;margin:0;font-size:.85rem;color:var(--texte);background:var(--accent-fond);border-bottom:1px solid var(--accent-bordure)}
.sync-surbrillance{position:absolute;background:rgba(255,220,0,.28);border:1px solid rgba(180,140,0,.45);border-radius:2px;pointer-events:none;z-index:2}
#apercu-message{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);z-index:1;margin:0;max-width:min(80%,24rem);width:max-content;text-align:center;padding:var(--espace-3) var(--espace-4);background:var(--fond-carte);border:1px solid var(--bordure);border-radius:var(--rayon);box-shadow:var(--ombre);pointer-events:none}
.etat-gravure{flex:none;max-height:50%;overflow:auto;border-top:1px solid var(--bordure);padding:.3rem .6rem;background:var(--fond-carte)}
.etat-gravure .etat{display:flex;flex-wrap:wrap;align-items:center;gap:.3rem 1rem}
.etat-gravure p{margin:0}
.etat-gravure .erreur,.etat-gravure details{flex-basis:100%}
.etat-gravure pre{max-height:12rem;overflow:auto;margin:.3rem 0}
[hidden]{display:none!important}
@media (min-width:75rem){
  .barre-vue{flex-wrap:nowrap}
  .barre-vue>.marque,.barre-vue>.entete-liens,.barre-vue>.quitter,.barre-vue .actions-document,.barre-vue .controles-large{flex:none}
  .barre-vue>h1,.barre-vue>.fil-ariane{flex:1 1 0;min-width:2rem}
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
  .fil-ariane .fil-document,.fil-ariane .fil-milieu,.fil-ariane .separateur-fil{display:none}
  .separateur{display:none}
  .panneau-plan{display:none;position:absolute;top:0;bottom:0;left:0;width:min(85vw,22rem);height:auto;z-index:20;background:var(--fond-carte);border-right:1px solid var(--bordure);box-shadow:var(--ombre);padding:.3rem .5rem;overflow:auto}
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

lien_documents = (actif) ->
  return h.a { href: "/",
    ["aria-current"]: actif and "page" or nil,
    "Documents" }

-- Le guide s'ouvre dans un nouvel onglet pour ne pas perdre la saisie.
lien_aide = (page, actif) ->
  href = "/aide"
  if page
    href = "/aide?page=" .. page
  return h.a { href: href, target: "_blank", rel: "noopener",
    ["aria-current"]: actif and "page" or nil,
    "Aide" }

formulaire_quitter = () ->
  if not M.quitter
    return ""
  return h.form { method: "post", action: "/quitter", class: "quitter",
    icones.bouton("quitter", { type: "submit", class: "discret" }) }

lien_marque = () ->
  return h.a { class: "marque", href: "/", "Scriptorium" }

liens_entete = (actif, page_aide) ->
  return h.nav { class: "entete-liens", ["aria-label"]: "Navigation principale",
    lien_documents(actif == "documents"),
    lien_aide(page_aide, actif == "aide"),
  }

nav = (actif) ->
  return h.header { class: "entete",
    lien_marque(),
    liens_entete(actif),
    formulaire_quitter(),
  }

balise = (nom, attributs, enfants) ->
  bloc = attributs or {}
  for _, enfant in ipairs(enfants or {})
    bloc[#bloc + 1] = enfant
  return h[nom](bloc)

page = (titre, corps, tete, avec_nav, classe, sans_titre, actif) ->
  contenu = { lang: "fr",
    h.head {
      h.meta { charset: "utf-8" },
      h.meta { name: "viewport", content: "width=device-width, initial-scale=1" },
      h.title(E(titre) .. " — Scriptorium"),
      h.style(style .. styles_pages),
      tete or "",
    },
  }
  body = {}
  if avec_nav
    body[#body + 1] = nav(actif)
  if not sans_titre
    body[#body + 1] = h.h1(E(titre))
  for _, bloc in ipairs(corps)
    body[#body + 1] = bloc
  attributs = {}
  if classe
    attributs.class = classe
  for _, bloc in ipairs(body)
    attributs[#attributs + 1] = bloc
  contenu[#contenu + 1] = h.body(attributs)
  return "<!DOCTYPE html>\n" .. h.html(contenu)

M.page = (titre, corps, tete, actif) ->
  return page(titre, corps, tete, true, nil, nil, actif)

M.arrete = () ->
  return page("Scriptorium est arrêté", { h.p("Vous pouvez fermer cet onglet.") }, nil, false)

-- concernes : liste de { titre = …, nombre = … } par document actif.
M.confirmer_quitter = (concernes) ->
  cites = {}
  total = 0
  for _, g in ipairs(concernes)
    total = total + g.nombre
    cite = "« " .. E(g.titre) .. " »"
    if g.nombre > 1
      cite = cite .. " (" .. g.nombre .. " gravures)"
    cites[#cites + 1] = cite
  pluriel = total > 1
  texte = (pluriel and "Les gravures de " or "La gravure de ") ..
    table.concat(cites, ", ") ..
    (pluriel and " sont en cours." or " est en cours.") ..
    (pluriel and " Quitter Scriptorium les arrêtera." or " Quitter Scriptorium l'arrêtera.")
  return M.page("Une gravure est en cours", {
    h.p(texte),
    h.form { method: "post", action: "/quitter",
      icones.bouton("confirmer_quitter", { type: "submit", name: "confirme",
        value: "1", class: "danger", avec_libelle: true }) },
    h.p { h.a { href: "/", "Retour à l'accueil" } },
  })

M.erreur = (message) ->
  return h.p { class: "erreur", role: "alert", E(message) }

M.case = (nom, valeur, coche, texte, genre) ->
  return h.label {
    h.input { type: genre or "checkbox", name: nom, value: E(valeur), checked: coche and "checked" or nil },
    " " .. E(texte),
  }

BULLE_GRAVER = "Compose le document et crée le PDF"
M.APERCU_VIDE = "Cliquez sur 🖨 (« Enregistrer et graver ») : votre document apparaîtra ici."

-- Identifiant du formulaire de la page d'un document : les boutons de la barre
-- s'y rattachent par l'attribut « form », avec ou sans script.
FORMULAIRE = "formulaire-doc"
M.FORMULAIRE = FORMULAIRE

etats = {
  jamais: "Jamais gravé.",
  ["en-cours"]: "Gravure en cours",
  fini: "Gravure terminée.",
  echec: "La gravure a échoué.",
  arrete: "Gravure arrêtée à votre demande.",
  interrompu: "Gravure interrompue.",
}

M.texte_etat = (etat) ->
  texte = etats[etat.etat] or etat.etat
  if etat.etat == "en-cours"
    local detail
    if etat.phase == "sections"
      faites = etat.sections_faites or 0
      total = etat.sections_total or 0
      detail = "calcul des sections, " .. faites .. " sur " .. total
    elseif etat.phase == "gravure"
      detail = "passe " .. (etat.passe or 1)
      if etat.page
        detail = detail .. ", page " .. etat.page
    else
      detail = "écriture du document"
    texte = texte .. " : " .. detail .. "…"
  return texte

M.journal_etat = (etat) ->
  if etat.journal and etat.journal != "" and etat.etat != "fini"
    fin = etat.journal\sub(-1500)\gsub("^[\128-\191]*", "")
    -- Le message d'origine d'une erreur traduite, même loin de la fin.
    if etat.origine
      return etat.origine .. "\n\n[…]\n" .. fin
    return fin

lien = (chemin, nom, partie, fichier, apercu) ->
  adresse = chemin .. "?nom=" .. E(nom)
  if partie and partie != ""
    adresse = adresse .. "&amp;partie=" .. E(partie)
  if fichier and fichier != ""
    adresse = adresse .. "&amp;fichier=" .. E(fichier)
  if apercu and apercu != "" and partie and partie != ""
    adresse = adresse .. "&amp;apercu=" .. E(apercu)
  return adresse
M.lien = lien
M.etats = etats

est_gabc = (chemin) ->
  return type(chemin) == "string" and chemin\match("%.gabc$") != nil

est_partition_fichier = (chemin) ->
  return type(chemin) == "string" and (chemin\match("%.gabc$") or chemin\match("%.ly$") or chemin\match("%.ily$")) != nil

-- Cible du lien « Aller à la ligne » : la page courante si l'erreur désigne
-- le fichier édité, le maître sans partie s'il désigne le maître, sinon la
-- page du fragment désigné. Un GABC s'ouvre dans le niveau courant.
cible_erreur = (fichier, source, maitre, partie) ->
  if not fichier or fichier == "" or fichier == source
    return partie
  if maitre and fichier == maitre
    return nil
  return fichier

etat_erreur = (etat) ->
  erreur = etat.message and etat.message != ""
  h.div({ id: "etat-erreur", class: "erreur", role: "alert",
    hidden: not erreur and "hidden" or nil },
    h.span({ id: "etat-message" }, E(etat.message or "")),
    " ",
    h.a({ href: "/aide?page=problemes", target: "_blank", rel: "noopener", class: "aide-erreur",
      "Que faire ?" }))

etat_ligne = (ligne, fichier, href) ->
  h.p({ id: "etat-ligne", hidden: not ligne and "hidden" or nil },
    h.a({ href: href,
      ["data-ligne"]: ligne and tostring(ligne) or "",
      ["data-fichier"]: E(fichier) },
      ligne and ("Aller à la ligne " .. ligne) or ""))

etat_actions = (etat, graver, pdf, nom, partie, cible_partition) ->
  en_cours = etat.etat == "en-cours"
  actions = { id: "etat-actions", hidden: en_cours and "hidden" or nil }
  if graver
    actions[#actions + 1] = h.form { id: "etat-graver", method: "post",
      action: lien("/graver", nom, partie, cible_partition),
      icones.bouton("graver", { type: "submit", title: BULLE_GRAVER }) }
  actions[#actions + 1] = h.p({ id: "etat-liens", hidden: not pdf and "hidden" or nil },
    h.a({ id: "etat-voir", href: lien("/pdf", nom, partie, cible_partition), "Voir le PDF" }), " · ",
    h.a({ id: "etat-telecharger", href: lien("/pdf", nom, partie, cible_partition) .. "&amp;telecharger=1",
      "Télécharger" }))
  h.div(actions)

etat_journal = (journal) ->
  h.details({ id: "etat-journal",
    hidden: (not journal or journal == "") and "hidden" or nil },
    h.summary("Journal"), h.pre({ id: "etat-journal-texte" }, E(journal or "")))

-- Bloc d'état, mis à jour par le script à partir de GET /etat. partie, source
-- et maitre désignent le niveau édité et le maître du document.
M.bloc_etat = (nom, etat, pdf, apercu, graver, partie, source, maitre, fichier_ouvert) ->
  en_cours = etat.etat == "en-cours"
  journal = M.journal_etat(etat)
  source = source or maitre or "livre.sil"
  cible_partition = fichier_ouvert and est_partition_fichier(fichier_ouvert) and fichier_ouvert or nil

  blocs = { id: "etat", class: "etat", ["data-etat"]: E(etat.etat),
    ["data-nom"]: E(nom), ["data-partie"]: E(partie or ""),
    ["data-source"]: E(source), ["data-maitre"]: E(maitre or ""),
    ["data-cible-fichier"]: E(cible_partition or ""),
    ["data-pdf"]: pdf and "1" or "0",
    ["data-apercu"]: apercu and "1" or "0" }
  blocs[#blocs + 1] = h.p({ id: "etat-texte", role: "status" }, E(M.texte_etat(etat)))
  blocs[#blocs + 1] = etat_erreur(etat)
  ligne = etat.ligne
  fichier = etat.fichier or source
  local href
  if est_partition_fichier(fichier)
    href = lien("/doc", nom, partie, fichier)
  else
    href = lien("/doc", nom, cible_erreur(etat.fichier, source, maitre, partie))
  if ligne
    href = href .. "#ligne-" .. ligne
  blocs[#blocs + 1] = etat_ligne(ligne, fichier, href)
  cible_pdf = cible_partition or partie
  blocs[#blocs + 1] = h.form({ id: "etat-arreter", method: "post",
    action: lien("/arreter", nom, partie, cible_partition), hidden: not en_cours and "hidden" or nil },
    icones.bouton("arreter", { type: "submit", class: "danger" }))
  blocs[#blocs + 1] = etat_actions(etat, graver, pdf, nom, partie, cible_partition)
  blocs[#blocs + 1] = etat_journal(journal)
  return h.div(blocs)

-- Sans script, la page se recharge ; avec, l'état vient de GET /etat (JSON).
script_etat = [[
(function () {
  var bloc = document.getElementById("etat");
  if (!bloc) return;
  var nom = bloc.dataset.nom;
  var partie = bloc.dataset.partie || "";
  var partieDoc = bloc.dataset.partieDoc || partie;
  var source = bloc.dataset.source || "";
  var maitre = bloc.dataset.maitre || "";
  var cibleFichier = bloc.dataset.cibleFichier || "";
  var minuterie = null;
  function suffixePartie(p) {
    return p ? "&partie=" + encodeURIComponent(p) : "";
  }
  function suffixeCible() {
    var s = suffixePartie(partie);
    if (cibleFichier) s += "&fichier=" + encodeURIComponent(cibleFichier);
    return s;
  }
  function montrer(el, visible) {
    if (el) el.hidden = !visible;
  }
  function lienDoc(fichier, ligne) {
    var href;
    if (fichier && (/\.gabc$/.test(fichier) || /\.ly$|\.ily$/.test(fichier))) {
      href = "/doc?nom=" + encodeURIComponent(nom) + suffixePartie(partieDoc)
        + "&fichier=" + encodeURIComponent(fichier);
    } else {
      var cible;
      if (!fichier || fichier === source) cible = partieDoc;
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
    return fetch("/etat?nom=" + encodeURIComponent(nom) + suffixeCible(), {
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

M.suivi = (nom, titre, etat, pdf, apercu, options) ->
  options = options or {}
  return M.page("Gravure de " .. titre, {
    h.p { h.a { href: lien("/doc", nom, options.partie, options.fichier), "Contenu et réglages" } },
    M.bloc_etat(nom, etat, pdf, apercu, true, options.partie, options.source, options.maitre, options.fichier),
    h.script(script_etat),
  }, etat.etat == "en-cours" and h.noscript(h.meta { ["http-equiv"]: "refresh", content: "3" }) or nil)

fil_ariane = (fil, nom, apercu) ->
  if not fil or #fil <= 1
    return ""
  elements = { class: "fil-ariane", ["aria-label"]: "Fil d’Ariane" }
  dernier = #fil
  -- Nom du document : toujours lisible, lien conservé.
  elements[#elements + 1] = h.a {
    href: lien("/doc", nom, fil[1].partie, nil, apercu),
    title: E(fil[1].titre),
    class: "fil-document",
    E(fil[1].titre),
  }
  -- Niveaux intermédiaires : un seul bloc, réduit à « … » quand la place manque.
  if dernier > 2
    milieu = { class: "fil-milieu" }
    titres = {}
    for i = 2, dernier - 1
      titres[#titres + 1] = fil[i].titre
      if i > 2
        milieu[#milieu + 1] = h.span({ class: "separateur-fil", ["aria-hidden"]: "true" }, " › ")
      milieu[#milieu + 1] = h.a {
        href: lien("/doc", nom, fil[i].partie, nil, apercu),
        title: E(fil[i].titre),
        E(fil[i].titre),
      }
    milieu.title = E(table.concat(titres, " › "))
    elements[#elements + 1] = h.span({ class: "separateur-fil", ["aria-hidden"]: "true" }, " › ")
    elements[#elements + 1] = h.span(milieu)
  -- Dernier élément (partie ouverte), toujours lisible.
  elements[#elements + 1] = h.span({ class: "separateur-fil", ["aria-hidden"]: "true" }, " › ")
  elements[#elements + 1] = h.h1({ title: E(fil[dernier].titre) }, E(fil[dernier].titre))
  return h.nav(elements)

-- Barre unique en tête de la page d'un document ; « options » ajoute ce qui
-- suit les boutons d'enregistrement, « fil » le fil d'Ariane d'un niveau.
barre_vue = (nom, titre, options, aide_page, fil, avec_plan, apercu) ->
  actions = { class: "actions-document",
    icones.bouton("enregistrer", { type: "submit", form: FORMULAIRE }),
    icones.bouton("enregistrer_graver", { type: "submit", form: FORMULAIRE,
      name: "graver", value: "1", class: "principal", title: BULLE_GRAVER }),
  }
  if avec_plan
    actions[#actions + 1] = icones.bouton("plan", { type: "button", id: "bascule-plan",
      ["aria-pressed"]: "true", ["aria-controls"]: "panneau-plan",
      title: "Afficher ou masquer le plan" })
  if options
    actions[#actions + 1] = options
  fil_html = fil_ariane(fil or {}, nom, apercu)
  titre_barre = fil_html != "" and fil_html or h.h1(E(titre))
  return h.header { class: "barre-vue",
    lien_marque(),
    liens_entete("document", aide_page),
    titre_barre,
    h.div(actions),
    h.div { class: "onglets-vue", role: "tablist", ["aria-label"]: "Vue",
      icones.bouton("saisie", { type: "button", role: "tab", id: "onglet-saisie",
        ["aria-controls"]: "panneau-saisie", ["aria-selected"]: "true" }),
      icones.bouton("apercu", { type: "button", role: "tab", id: "onglet-apercu",
        ["aria-controls"]: "panneau-apercu", ["aria-selected"]: "false" }),
    },
    h.div { class: "controles-large",
      icones.bouton("afficher_apercu", { type: "button", id: "afficher-apercu",
        ["aria-pressed"]: "true", ["aria-controls"]: "panneau-apercu", hidden: "hidden" }),
    },
    formulaire_quitter(),
  }

barre_apercu = () ->
  return h.div { class: "barre-apercu", role: "toolbar", ["aria-label"]: "Navigation dans l'aperçu",
    h.div { class: "groupe-apercu",
      h.button { type: "button", id: "apercu-precedent", ["aria-label"]: "Page précédente",
        title: "Page précédente", "‹" },
      h.label { ["for"]: "apercu-page", class: "masque-visuel", "Page" },
      h.input { type: "number", id: "apercu-page", min: "1", value: "1", inputmode: "numeric",
        ["aria-label"]: "Page", title: "Page" },
      h.span { id: "apercu-total", class: "note", "/ 0" },
      h.button { type: "button", id: "apercu-suivant", ["aria-label"]: "Page suivante",
        title: "Page suivante", "›" },
    },
    h.div { class: "groupe-apercu",
      h.button { type: "button", id: "apercu-zoom-moins", ["aria-label"]: "Zoom arrière",
        title: "Zoom arrière", "−" },
      h.button { type: "button", id: "apercu-zoom-plus", ["aria-label"]: "Zoom avant",
        title: "Zoom avant", "+" },
      icones.bouton("largeur", { type: "button", id: "apercu-largeur" }),
      icones.bouton("page_entiere", { type: "button", id: "apercu-page-entiere" }),
    },
    h.div { class: "groupe-apercu groupe-apercu-disposition",
      h.button { type: "button", id: "bascule-apercu", ["aria-pressed"]: "false",
        ["aria-controls"]: "panneau-apercu", ["aria-label"]: "Masquer l'aperçu",
        title: "Masquer l'aperçu", "✕" },
      h.button { type: "button", id: "agrandir-apercu", ["aria-pressed"]: "false",
        ["aria-label"]: "Agrandir l'aperçu", title: "Agrandir l'aperçu", "⤢" },
    },
  }

bloc_apercu = (nom, etat, apercu, perime, partie, apercu_mode, apercu_propre, apercu_maitre, modele, auto_graver, partie_doc, fichier, citations) ->
  elements = { barre_apercu() }
  if partie and apercu_maitre
    lib_maitre = modele and "Livre entier" or "Document entier"
    href_partie = lien("/doc", nom, partie_doc or partie, fichier)
    href_maitre = lien("/doc", nom, partie_doc or partie, fichier, "maitre")
    lib_partie = fichier and "Cette partition" or "Cette partie"
    elements[#elements + 1] = h.p { class: "choix-apercu", role: "group", ["aria-label"]: "Aperçu affiché",
      (apercu_mode == "maitre") and h.span({ class: "choix-apercu-actif", lib_maitre }) or
        h.a({ href: href_maitre, class: "choix-apercu-lien", ["data-apercu-choix"]: "maitre" }, lib_maitre),
      h.span({ class: "choix-apercu-sep", ["aria-hidden"]: "true" }, " | "),
      (apercu_mode != "maitre") and h.span({ class: "choix-apercu-actif", lib_partie }) or
        h.a({ href: href_partie, class: "choix-apercu-lien", ["data-apercu-choix"]: "partie" }, lib_partie),
    }
  local mention
  if perime
    mention = "Aperçu antérieur à vos dernières modifications"
  elseif apercu and etat.etat != "fini" and etat.etat != "jamais"
    mention = "Aperçu de la gravure précédente"
  if mention
    elements[#elements + 1] = h.p({ id: "apercu-mention", class: "note apercu-mention" }, mention)
  elements[#elements + 1] = h.p({ id: "apercu-avis", class: "note", role: "status",
    ["aria-live"]: "polite", hidden: "hidden" }, "")
  elements[#elements + 1] = h.p({ id: "apercu-message", class: "note", role: "status",
    ["aria-live"]: "polite" }, apercu and "" or M.APERCU_VIDE)
  elements[#elements + 1] = h.div { class: "apercu-defilement", id: "apercu-defilement",
    tabindex: "0", ["aria-label"]: "Aperçu du PDF",
    h.div { class: "apercu-pages", id: "apercu-pages" } }
  attrs = { class: "apercu", id: "apercu", ["data-nom"]: E(nom),
    ["data-partie"]: E(partie or ""),
    ["data-partie-doc"]: E(partie_doc or ""),
    ["data-fichier"]: E(fichier or ""),
    ["data-apercu-mode"]: E(apercu_mode or "partie"),
    ["data-apercu"]: apercu and "1" or "0",
    ["data-auto-graver"]: auto_graver and "1" or nil }
  if citations and #citations > 0
    attrs["data-citations"] = E(EncodeJson(citations))
  return balise("div", attrs, elements)

bloc_etat_gravure = (nom, etat, pdf, apercu, partie, source, maitre, fichier_ouvert) ->
  return h.div { class: "etat-gravure", ["aria-label"]: "Gravure",
    M.bloc_etat(nom, etat, pdf, apercu, false, partie, source, maitre, fichier_ouvert),
  }

bloc_repartir = (d) ->
  return "" unless d.repartir_nombre
  h.div { class: "plan-repartir",
    h.p({ class: "note" },
      "Ce fichier contient " .. d.repartir_nombre .. " divisions. Répartissez-le en parties pour naviguer plus vite et graver une partie seule."),
    h.form { method: "post", action: lien("/repartir", d.nom, d.partie),
      id: "formulaire-repartir",
      h.input { type: "hidden", name: "empreinte",
        value: E(d.repartir_empreinte or "") },
      icones.bouton("repartir", { type: "submit" }),
    },
  }

panneaux_plan = (d, bloc_repartir) ->
  return {} unless d.avec_plan
  {
    balise("section", { class: "panneau panneau-plan",
      id: "panneau-plan", ["aria-label"]: "Plan", ["data-nom"]: E(d.nom),
      ["data-maitre"]: E(d.editable and d.editable.source or ""),
      ["data-fichier"]: E(d.fichier or ""),
      ["data-partie"]: E(d.partie or "") }, {
      h.div { class: "plan-entete",
        h.label({ ["for"]: "plan-filtre", class: "masque-visuel" }, "Filtrer le plan"),
        h.input { type: "search", id: "plan-filtre", placeholder: "Filtrer…",
          autocomplete: "off", spellcheck: "false" },
      },
      h.div { id: "plan-message", class: "note plan-message", role: "status",
        ["aria-live"]: "polite" },
      h.div { class: "plan-arbre", id: "plan-arbre", role: "tree",
        ["aria-label"]: "Plan du document" },
      bloc_repartir,
      h.details { class: "plan-autres", id: "plan-autres",
        h.summary("Fichiers joints"),
        h.ul({ id: "plan-autres-liste", class: "plan-niveau plan-joints-liste",
          role: "tree", ["aria-label"]: "Fichiers joints" }),
        h.form { method: "post", action: lien("/fichier", d.nom, d.partie),
          enctype: "multipart/form-data", class: "plan-joint-ajout",
          h.label { ["for"]: "fichier-joint-plan", "Ajouter un fichier" },
          h.input { type: "file", id: "fichier-joint-plan", name: "fichier", required: "required" },
          h.label { ["for"]: "chemin-joint-plan", "Chemin de destination (optionnel)" },
          h.input { type: "text", id: "chemin-joint-plan", name: "chemin", placeholder: "illustrations/photo.jpg" },
          icones.bouton("envoyer", { type: "submit" }),
        },
      },
    }),
    h.div { class: "separateur", id: "separateur-plan",
      role: "separator", ["aria-orientation"]: "vertical",
      ["aria-valuemin"]: "12", ["aria-valuemax"]: "45", ["aria-valuenow"]: "22",
      tabindex: "0",
      title: "Glisser pour ajuster la largeur du plan ; double-clic pour rétablir la largeur par défaut",
      ["aria-label"]: "Ajuster la largeur du plan" },
  }

-- d : { nom, etat, pdf, apercu, partie, source_nom, fil, avec_plan } ;
-- saisie : blocs du panneau de gauche.
M.page_document = (titre, saisie, d, tete, options) ->
  maitre = d.editable and d.editable.source
  source = d.source_nom or maitre
  cible = d.cible_apercu or d.partie
  apercu = {
    bloc_apercu(d.nom, d.etat, d.apercu, d.apercu_perime, cible,
      d.apercu_mode, d.apercu_propre, d.apercu_maitre, d.modele, d.auto_graver_partie, d.partie, d.fichier, d.citations_fichier),
    bloc_etat_gravure(d.nom, d.etat, d.pdf, d.apercu, d.partie, source, maitre, d.fichier),
  }
  panneau_saisie = balise("section", { class: "panneau panneau-saisie",
    id: "panneau-saisie", ["aria-label"]: "Saisie" }, saisie)
  separateur = h.div { class: "separateur", id: "separateur", role: "separator",
    ["aria-orientation"]: "vertical", ["aria-valuemin"]: "20", ["aria-valuemax"]: "80",
    ["aria-valuenow"]: "50", tabindex: "0",
    title: "Glisser pour ajuster la largeur ; double-clic pour rétablir la moitié",
    ["aria-label"]: "Ajuster la largeur de la saisie et de l'aperçu" }
  panneau_apercu = balise("section", { class: "panneau panneau-apercu",
    id: "panneau-apercu", ["aria-label"]: "Aperçu du PDF et gravure" }, apercu)
  panneaux = {}

  repartir_html = bloc_repartir(d)
  for _, n in ipairs(panneaux_plan(d, repartir_html))
    panneaux[#panneaux + 1] = n
  panneaux[#panneaux + 1] = balise("div", { class: "panneaux-edition" },
    { panneau_saisie, separateur, panneau_apercu })
  aide_page = d.reglages and d.reglages.type == "libre" and "ecrire" or "modele-document"
  disposition = balise("div", { class: "disposition-document", id: "disposition-document",
    ["data-vue"]: "saisie", ["data-disposition"]: "normal",
    ["data-plan"]: d.avec_plan and "visible" or nil }, {
    barre_vue(d.nom, titre, options, aide_page, d.fil, d.avec_plan,
      (d.apercu_mode == "maitre" and d.partie) and "maitre" or nil),
    balise("div", { class: "panneaux" }, panneaux),
  })
  return page(titre, { disposition, h.script(script_etat) }, tete, false, "page-document", true)

M.erreur_document = (erreur) ->
  return (erreur and M.erreur(erreur) or "") .. h.p({ id: "erreur-document", class: "erreur", role: "alert", hidden: "hidden" }, "")

-- Ligne d'état de l'enregistrement, toujours présente pour ne rien déplacer.
M.message_document = (texte) ->
  return h.p({ id: "message-document", class: "note", role: "status",
    ["aria-live"]: "polite" }, E(texte or ""))

message_autres = (fichier, autres_jours) ->
  return "" unless fichier and autres_jours and autres_jours > 0
  if autres_jours == 1
    return "Ce chant figure aussi dans un autre jour : la correction y vaudra aussi."
  return "Ce chant figure aussi dans " .. autres_jours .. " autres jours : la correction y vaudra aussi."

bloc_refaire = (nom, modele) ->
  return "" unless modele
  h.div({ class: "refaire" },
    h.p({ class: "note" }, "La grandeur et la mise en page se choisissent à la création et ne changent plus ensuite."),
    h.form { method: "post", action: lien("/refaire", nom),
      icones.bouton("refaire", { type: "submit" }),
    })

M.libre = (d) ->
  nom, source, fichiers = d.nom, d.source, d.fichiers
  polices, etat, erreur = d.polices, d.etat, d.erreur
  auto = d.reglages.graver_auto == true
  partie = d.partie
  fichier = d.fichier
  source_nom = d.source_nom or d.editable.source
  texte_autres = message_autres(fichier, d.autres_jours)
  message = texte_autres
  if d.message and d.message != ""
    message = d.message .. (message != "" and (" " .. message) or "")
  explication = "1,5 s après la dernière frappe, enregistre et lance la gravure."
  -- L'explication : au survol, et lue par les lecteurs d'écran.
  case_auto = h.span {
    h.label { class: "case-auto", title: explication,
      h.input { type: "checkbox", id: "graver_auto", name: "graver_auto", value: "1",
        form: FORMULAIRE, checked: auto and "checked" or nil,
        ["aria-describedby"]: "explication-auto" },
      " Graver automatiquement" },
    h.span { id: "explication-auto", class: "masque-visuel", explication },
  }
  est_fichier_gabc = est_gabc(source_nom)
  grego_id = est_fichier_gabc and d.grego_id or nil
  options = case_auto
  if est_fichier_gabc
    champ_id = h.input { type: "number", min: "1", id: "id-gregobase",
      class: "id-gregobase",
      value: grego_id and tostring(grego_id) or "",
      title: "Identifiant GregoBase (le nombre de l’adresse gregobase.net/chant/…)",
      ["aria-label"]: "Identifiant GregoBase (le nombre de l’adresse gregobase.net/chant/…)" }
    bouton = icones.bouton("recuperer_gregobase", { type: "button", id: "recuperer-gregobase" })
    lien_g = icones.lien("corriger_gregobase", { id: "corriger-gregobase",
      href: grego_id and "https://gregobase.net/chant/" .. grego_id .. "/edit" or nil,
      hidden: not grego_id and "hidden" or nil, target: "_blank", rel: "noopener noreferrer",
      title: "Copie la partition et ouvre sa page de modification sur GregoBase. La connexion se fait sur le site." })
    options = h.span({ class: "options-barre" }, case_auto,
      h.span({ id: "bloc-gregobase", class: "bloc-gregobase" },
        champ_id, bouton, lien_g))
  else
    href = "/gregobase/actualiser?nom=" .. E(nom)
    if partie and partie != ""
      href = href .. "&amp;partie=" .. E(partie)
    options = h.span({ class: "options-barre" }, case_auto, icones.lien("actualiser_gregobase", { href: href }))
  if d.local_seul
    suivi_lien = icones.lien("suivi", { href: "/suivi/git?nom=" .. E(nom) })
    options = h.span({ class: "options-barre" }, options, suivi_lien)
  refaire = bloc_refaire(nom, d.modele)
  confirmation = ""
  if d.suivi and d.suivi.a_confirmer
    pages_suivi = require("scriptorium.web.pages_suivi")
    confirmation = pages_suivi.encart_confirmation(nom)
  saisie = {
    M.erreur_document(erreur),
    confirmation,
    h.form { method: "post", action: lien("/doc", nom, partie, fichier), id: FORMULAIRE, class: "saisie-source",
      h.input { type: "hidden", name: "empreinte", id: "empreinte-doc",
        value: E(d.empreinte or "") },
      h.label { ["for"]: "source", class: "masque-visuel",
        fichier and ("Chant GABC (" .. E(d.titre_piece or source_nom) .. ")") or ("Source SILE (" .. E(source_nom) .. ")") },
      h.textarea({ id: "source", name: "source", rows: "28", cols: "80",
        spellcheck: "false", ["data-fichiers"]: E(EncodeJson(fichiers)),
        ["data-polices"]: E(EncodeJson(polices)),
        ["data-source"]: E(source_nom),
        ["data-nom"]: E(nom),
        ["data-partie"]: partie and E(partie) or nil,
        ["data-fichier"]: fichier and E(fichier) or nil,
        ["data-gabc"]: fichier and "1" or nil,
        ["data-modele"]: d.modele and "1" or nil }, E(source)),
    },
    M.message_document(message),
    h.details { class: "complements",
      h.summary("Versions précédentes, aide"),
      h.p { h.a { href: lien("/versions", nom, partie, fichier), "Versions précédentes" } },
      refaire,
      h.div({ id: "aide-saisie" }, ""),
    },
  }
  tete = h.script({ src: "/editeur.js", defer: "defer" }, "") ..
    h.script({ src: "/apercu.js", defer: "defer" }, "") ..
    (etat.etat == "en-cours" and h.noscript(h.meta { ["http-equiv"]: "refresh", content: "3" }) or "")
  local titre_page
  if partie or fichier
    titre_page = (d.titre_niveau or fichier or partie) .. " — " .. d.titre
  else
    titre_page = d.titre
  return M.page_document(titre_page, saisie, d, tete, options)

-- Page « Versions précédentes » d'un fichier éditable : liste des versions,
-- texte en lecture seule de celle choisie avec les lignes changées mises en
-- évidence, et formulaire de rétablissement sans script.
M.versions = (d) ->
  nom, partie, fichier = d.nom, d.partie, d.fichier
  adresse_versions = lien("/versions", nom, partie, fichier)
  titre_document = d.titre or nom
  titre_fragment = d.titre_niveau
  titre_page = "Versions précédentes"
  if titre_fragment and titre_fragment != ""
    titre_page = titre_page .. " — " .. titre_fragment
  if titre_document and titre_document != ""
    titre_page = titre_page .. " — " .. titre_document
  elements = {
    h.p { h.a { href: lien("/doc", nom, partie, fichier), "Retour au document" } },
  }
  if d.rel
    elements[#elements + 1] = h.p({ class: "note" }, "Fichier : ", h.code(E(d.rel)))
  if #(d.versions or {}) == 0
    elements[#elements + 1] = h.p("Aucune version précédente pour ce fichier.")
  else
    elements[#elements + 1] = h.p("Choisissez une version pour afficher son texte :")
    items = {}
    for _, version in ipairs(d.versions)
      courante = d.selection and d.selection.id == version.id
      items[#items + 1] = h.li {
        h.a {
          href: adresse_versions .. "&amp;version=" .. E(version.id),
          ["aria-current"]: courante and "true" or nil,
          E(version.date),
        },
      }
    elements[#elements + 1] = h.ul({ class: "versions-liste" }, items)
  if d.selection
    selection = d.selection
    elements[#elements + 1] = h.h2("Version du " .. E(selection.date_complete))
    identique = d.identique == true
    local legende
    if identique
      legende = "Identique au texte actuel."
    elseif not (d.lignes and d.changees)
      legende = "Texte trop long pour montrer les différences."
    else
      changee = false
      for _, marquee in ipairs(d.changees)
        if marquee
          changee = true
          break
      if not changee
        legende = "Cette version ne contient aucune ligne nouvelle ; le texte actuel en a seulement en plus."
      else
        legende = "Les lignes sur fond coloré diffèrent du texte actuel."
    elements[#elements + 1] = h.p({ class: "note version-legende" }, E(legende))
    if not identique
      elements[#elements + 1] = h.form {
        method: "post",
        action: adresse_versions,
        h.input { type: "hidden", name: "version", value: E(selection.id) },
        icones.bouton("revenir", { type: "submit", class: "principal" }),
      }
    local contenu
    if d.lignes and d.changees
      morceaux = {}
      for i, ligne in ipairs(d.lignes)
        morceau = E(ligne)
        if d.changees[i]
          morceau = '<mark class="ligne-changee">' .. morceau .. "</mark>"
        morceaux[#morceaux + 1] = morceau
      contenu = table.concat(morceaux, "\n")
    else
      contenu = E(selection.texte)
    elements[#elements + 1] = h.pre({
      class: "version-texte",
      ["aria-label"]: "Texte de la version en lecture seule",
    }, contenu)
  return M.page(titre_page, elements, nil)


-- Actualisation GregoBase ---------------------------------------------------

M.gregobase_actualiser = (d) ->
  nom = d.nom
  titre_page = "Actualiser les GABC depuis GregoBase — " .. (d.titre or nom)
  retour = h.p { h.a { href: lien("/doc", nom, d.partie), "Retour au document" } }
  texte = if d.total == 0
    "Aucun chant GABC n’est cité par ce niveau."
  else
    "Ce niveau cite " .. d.total .. " chant(s) GABC, dont " .. d.avec_id .. " avec un identifiant GregoBase" .. (d.sans_id > 0 and (" (" .. d.sans_id .. " sans identifiant)") or "") .. "."
  elements = {
    retour,
    h.p(texte),
    h.p({ class: "note" }, "La comparaison lit l’export de GregoBase (mis à jour la nuit précédente). Pour l’état immédiat d’un seul chant, utilisez « Récupérer depuis GregoBase » dans son éditeur."),
  }
  if d.total > 0
    elements[#elements + 1] = h.form {
      method: "post",
      action: "/gregobase/comparer?nom=" .. E(nom) .. (d.partie and "&amp;partie=" .. E(d.partie) or ""),
      icones.bouton("comparer_gregobase", { type: "submit", class: "principal", avec_libelle: true }),
    }
  M.page(titre_page, elements)

-- Texte d'un chant dont les mots changés sont surlignés.
texte_marque = (mots, changes) ->
  return h.p({ class: "note" }, "Texte trop long pour montrer les différences.") unless mots
  morceaux = {}
  for i, mot in ipairs(mots)
    morceaux[i] = changes[i] and mot != "\n" and "<mark>" .. E(mot) .. "</mark>" or E(mot)
  h.pre({ class: "version-texte" }, (table.concat(morceaux, " ")\gsub(" ?\n ?", "\n")))

M.gregobase_comparer = (d) ->
  nom = d.nom
  titre_page = "Actualiser les GABC depuis GregoBase — " .. (d.titre or nom)
  retour = h.p { h.a { href: lien("/doc", nom, d.partie), "Retour au document" } }
  elements = { retour }
  if #d.differences == 0
    elements[#elements + 1] = h.p("Aucune différence trouvée avec GregoBase.")
  else
    elements[#elements + 1] = h.p(#d.differences .. " chant(s) différent(s) par rapport à GregoBase. Les mots surlignés sont ceux qui changent.")
    items = {}
    for _, diff in ipairs(d.differences)
      coche = diff.coche and "checked" or nil
      mention = diff.statut and h.span({ class: "note" }, " — " .. E(diff.statut)) or ""
      details = h.details {
        h.summary("Voir les différences"),
        h.p("Ici :"),
        texte_marque(diff.ici[1], diff.ici[2]),
        h.p("GregoBase (ce qui sera enregistré) :"),
        texte_marque(diff.gregobase[1], diff.gregobase[2]),
      }
      items[#items + 1] = h.li {
        h.label {
          h.input { type: "checkbox", name: "fichier", value: E(diff.fichier), checked: coche },
          " ",
          h.strong(E(diff.incipit)),
        },
        " ",
        h.span({ class: "note" }, "(" .. E(diff.fichier) .. ", GregoBase " .. E(tostring(diff.id)) .. ")"),
        mention,
        " ",
        icones.lien("ouvrir", { href: lien("/doc", nom, d.partie, diff.fichier) }),
        h.input { type: "hidden", name: "vu", value: E(diff.fichier .. "|" .. diff.empreinte) },
        details,
      }
    action = "/gregobase/appliquer?nom=" .. E(nom) .. (d.partie and "&amp;partie=" .. E(d.partie) or "")
    elements[#elements + 1] = h.form { method: "post", action: action,
      h.ul({ class: "versions-liste" }, items),
      icones.bouton("enregistrer_coches", { type: "submit", class: "principal", avec_libelle: true }),
    }
  if #(d.sans_id or {}) > 0
    elements[#elements + 1] = h.p({ class: "note" }, "Sans identifiant GregoBase (" .. #d.sans_id .. ") : " .. E(table.concat(d.sans_id, ", ")) .. ".")
  if #(d.absents or {}) > 0
    abs = [ (a.fichier .. " (" .. tostring(a.id) .. ")") for a in *d.absents ]
    elements[#elements + 1] = h.p({ class: "note" }, "Absent(s) de l’export GregoBase : " .. E(table.concat(abs, ", ")) .. ".")
  M.page(titre_page, elements)

M.gregobase_appliquer = (d) ->
  nom = d.nom
  titre_page = "Actualisation GregoBase — " .. (d.titre or nom)
  retour = h.p { h.a { href: lien("/doc", nom, d.partie), "Retour au document" } }
  elements = { retour }
  n = #(d.actualises or {})
  elements[#elements + 1] = h.p(n .. " chant(s) actualisé(s), " .. #(d.ignores or {}) .. " ignoré(s).")
  if n > 0
    items = [ h.li(E(f)) for f in *d.actualises ]
    elements[#elements + 1] = h.h2("Actualisés")
    elements[#elements + 1] = h.ul(items)
    elements[#elements + 1] = h.p({ class: "note" },
      "L’ancienne version de chaque chant est conservée : ouvrez un chant puis « Versions précédentes » pour revenir en arrière.")
  if #(d.ignores or {}) > 0
    items = [ h.li(E(it.fichier) .. " — " .. E(it.raison)) for it in *d.ignores ]
    elements[#elements + 1] = h.h2("Ignorés")
    elements[#elements + 1] = h.ul(items)
  M.page(titre_page, elements)

return M
