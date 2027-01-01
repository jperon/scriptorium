# AGENTS.md

But : un seul redbean contenant SILE 0.15.13, sile-gabc, gabc-engine et
l'application Scriptorium, qui grave des documents libres ou des documents
basés sur un modèle de document externe désigné par un chemin. Fait :
`scriptorium.com document` (écrit un dossier de document), `scriptorium.com sile
livre.sil` (une passe), `scriptorium.com grave livre.sil` (boucle jusqu'au point
fixe) et `scriptorium.com web` (interface), voir `README.md`. Tout en français.

## Structure

- `flake.nix` : dérivations `cosmocc`, `sources`, `arbrePourArch`/`arbre`
  (redbean compilé), `bibliothequesPourArch`/`bibliotheques`,
  `scoretkLibPourArch`/`scoretk-lib` (Rust, conversion et gravure),
  `scoretk-programme` (vérifications seules), `natifPourArch`, `natif`
  (apelink x86_64 et aarch64), `licences`, `contenu` (Lua de /zip),
  `scriptorium` (défaut, application Scriptorium) ; vérifications
  `natif`, `document`, `document-ecrire`, `grave`, `scoretk`, `lilypond` et
  `globales` (le test `web`, `tests/web.sh`, exige un modèle de document
  complet désigné par un chemin et se lance hors flake).
- `cosmo/scriptorium.c` : redbean inclus tel quel, modules ajoutés à
  `package.preload` ; `cosmo/BUILD.mk` : cible `tool/scriptorium` de l'arbre.
- `cosmo/scoretk/` : liaison C de scoretk (`src/lib.rs`, `Cargo.lock`),
  module Lua (`module.c`, conversion et gravure de secours) et TLS émulé
  (`emutls.c`).
- `cosmo/config/` : `config.h` écrits à la main (libtexpdf, expat).
- `scripts/bibliotheques.sh` : toutes les bibliothèques en `libscriptorium.a` ;
  `scripts/construire.sh` : itération hors `nix build`.
- `lua/` : lanceurs `scriptorium-document.moon`, `scriptorium-sile.moon`,
  `scriptorium-grave.moon`, `scriptorium-web-gravure.moon` et cales ;
  `lua/scriptorium/` : boucle (`grave`), calcul des contrôles (`controles`,
  sans effet), sous-processus (`processus`), accès au système du générateur
  (`depot`), cale de sile-lilypond (`lilypond`) ; `scripts/assembler.sh`
  (contenu), `scripts/emballer.sh` (zip reproductible).
- Un modèle de document est un dossier externe décrit par `manifeste.json`
  (`generateur`, `paquet_sile`, `module_sile` facultatif, `donnees_requises`)
  ou, à défaut, par la disposition conventionnelle `src/livre.lua` ou
  `build/livre.lua`, `sile/packages/<nom>`, données `cache/`, `ordo/`,
  `profils/`, `ressources/` ; désigné par `--modele` (`document`, `grave`,
  `sile`, `web`) ou par la clé `modele` de `<donnees>/scriptorium.json` (web).
  Aucune partie du modèle n'est embarquée dans l'exécutable.
- `web/` : éditeur CodeMirror 6 (`src/editeur.js`, `src/langage.js`,
  `tests/langage.test.js`), afficheur PDF.js (`src/apercu.js`, `src/calcul.js`,
  `src/auto.js`, `tests/calcul.test.js`, `tests/auto.test.js`) ; la dérivation
  `editeur` (esbuild, `buildNpmPackage`) produit `editeur.js`, `apercu.js` et
  `pdf.worker.js`, assemblés dans /zip et servis à `/editeur.js`, `/apercu.js`
  et `/pdf.worker.js` (licence Apache-2.0 de PDF.js dans les licences).
- `lua/web-init.moon` (devient `/.init.lua`) et `lua/scriptorium/web/` :
  serveur (`init`), pages (`pages`, `html.moon` copié de custos), lecture des
  données et des documents (`donnees`), profil et ordo dérivés (`derive`),
  gravure en arrière-plan (`gravure`, relancée par `scriptorium.com
  web-gravure`). Deux types : document libre (`libre/document.sil`) et document
  à modèle, basé sur un modèle de document externe désigné par un chemin ;
  d'abord en préparation (formulaire, sans aperçu), puis créé (`cree` dans
  `reglages.json`, `livre/livre.sil` éditable comme un libre ;
  `editable(reglages)` dit dossier, source et PDF ; « Créer le document » écrit
  `livre/` avec la commande `document` puis le renomme, la gravure ne fait que
  lancer `scriptorium.grave` sans réécrire le texte). `/doc` d'un document
  éditable montre saisie et aperçu côte à côte (séparateur mémorisé, panneaux
  masquables, sélecteur sur écran étroit) ; `/etat?nom=…` rend l'état en JSON,
  `/pdf` accepte Range et `apercu=1` sert la copie `dernier.pdf` du dernier PDF
  réussi, faite à la fin d'une gravure réussie. « Graver automatiquement » est
  mémorisé dans `reglages.json` ; un document à modèle créé propose « Nouveau
  document à modèle avec les mêmes choix ».
- `tests/natif.moon`, `tests/document.sh`,
  `tests/document-ecrire.sh`, `tests/grave.sh`, `tests/lilypond.sh`,
  `tests/scoretk.sh`, `tests/web.sh`, `tests/parallele.sh` ; `externe/`,
  `build/`, `tmp/` : ignorés par git.
- Guide d'aide (`lua/scriptorium/web/aide.moon`,
  `lua/scriptorium/web/aide/*.moon`, `web/aide/`,
  `scripts/captures-aide.py`) et partie technique (commandes, interface web,
  sécurité, LilyPond, construction, tests) : lire `docs/technique.md` avant d'y
  toucher.
- `TODO.md` : exclusivement ce qui reste à faire, jamais un historique ; le tenir à jour à chaque tâche finie ou découverte.

## Commandes

- `nix build --cores 2 -j1` ; `nix build .#checks.x86_64-linux.natif`
- `nix develop --command scripts/construire.sh`
- `nix develop --command sh -c 'moonc -o /tmp/natif.lua tests/natif.moon && result/bin/scriptorium.com -i /tmp/natif.lua'`

## Pièges

- Le générateur est celui du modèle de document externe désigné par un chemin
  (fichier Lua chargé au runtime depuis `--modele`), jamais une copie : ce qui
  touche au système passe par `lua/scriptorium/depot.moon`, pendant de
  `src/depot.moon`.
- Le paquet SILE du modèle est copié dans `<document>/packages/<nom>` (`<nom>` =
  dernier élément de `module_sile`, défaut `scriptorium`) et détecté par
  `inclusions.nom_paquet_document` ; les polices demandées par le générateur
  (`Famille[:style=…]`) sont résolues par les tables `name` des fichiers
  (`fontes.face`).
- Un fichier non suivi par git est invisible du flake : `git add` d'abord.
- Objets liés à cosmopolitan : mêmes options d'ABI que l'arbre, puis
  `tlscc`/`fixupobj` (déjà fait par `compiler` dans `bibliotheques.sh`).
- aarch64 : x18/x28 réservés par cosmopolitan, pas de `tlscc`.
- `harfbuzz-subset.cc` contient aussi le cœur : ne pas compiler en plus
  `harfbuzz.cc` (symboles en double).
- `lua-utf8` : `luaopen_utf8` est renommé, Lua a déjà ce symbole.
- zlib de l'arbre : `z_off_t` y est remplacé par `int64_t`.
- lua-zlib est retouché à la construction (`bibliotheques.sh`) : sans cela,
  toute sortie plus longue que le tampon de lauxlib avorte sous Lua 5.4.
- L'édition des liens inverse l'ordre des prérequis de `BUILD.mk`.
- Le `re` de redbean est déjà dans `package.loaded` : le lanceur le retire.
- Ne pas modifier SILE, sile-gabc, sile-lilypond, gabc-engine ni le modèle de
  document externe désigné par un chemin : cales dans `lua/`.
- LilyPond : ajouter des polices par la configuration fontconfig ;
  `ly:font-config-add-directory` est oublié au `set-global-staff-size` suivant.
- LilyPond absent : repli scoretk dans `lua/scriptorium/graveur.moon` (ses SVG
  sont en mm justes et sa lecture de `line-width`, `indent`, `ragged-right` et
  `ragged-last` fait foi) ; ne jamais écrire le manifeste `.files` d'une
  gravure de scoretk.
- Du Lua écrit pour le `bit` de LuaJIT est très lent avec `lua/bit.lua` : le
  SHA-1 de sile-gabc est remplacé par celui de redbean (`package.preload`).
- Le `os.execute` de redbean passe par un shell réduit (ni `rm -r` ni tâches
  de fond fiables) : la passe asynchrone utilise `/bin/sh`.
- Un ouvrier de sile-gabc relance l'exécutable sans le mot `sile` : `main` le
  reconnaît à son environnement.
- L'APE se lance par le shell ; en bac à sable, `HOME` doit être inscriptible.
- Rust (cible musl) lié à cosmopolitan : sans zone rouge, `relocation-model=
  static`, `tls-model=emulated` (`__emutls_get_address` est le nôtre),
  `build-std` avec `RUSTC_BOOTSTRAP`, libunwind de l'arbre. La bibliothèque ne
  doit toucher ni aux fichiers ni aux fils : constantes et structures de musl
  ne sont pas celles de cosmopolitan.
- Changer de révision de scoretk : reprendre `cosmo/scoretk/Cargo.lock`
  (`cargo metadata` à côté de ses sources, en partant de son `Cargo.lock`), la
  liste des crates de `std` dans `licences`, et comparer `lib.rs` à
  `scoretk-cli/src/main.rs`.
- Ne jamais commiter de binaire ni de source tierce ; ne pas toucher à
  `/opt/cosmo`.
- Web : un `livre.sil` créé n'a plus `occurrences.tsv`, pour que le contrôle des
  pièces suive le texte modifié ; quand un ancien `livre/` est remplacé à la
  création, son cache `tmp-gabc` est renommé dans le nouveau. `html.moon`
  n'échappe rien (`EscapeHtml` partout, attributs compris),
  n'autoferme que les éléments vides de HTML et l'ordre de ses attributs varie
  (ne pas le tester). Les fichiers d'origine ne
  sont jamais écrits ; aucun texte reçu n'entre dans du Lua. Un document SILE
  éditable (libre ou document à modèle créé) peut exécuter du Lua avec les
  droits de l'utilisateur : tout ce qui le concerne, création comprise, est
  refusé (403) hors de la boucle locale (la préparation reste permise) ; noms
  des fichiers joints en liste blanche stricte, `document.sil`, `livre.sil`,
  `livre.pdf` et les fichiers du générateur dans `livre/` réservés, taille du
  texte bornée à 1 Mo.
- `/pdf` : la copie `dernier.pdf` n'est mise à jour qu'à la fin d'une gravure
  réussie ; `/pdf` sans `apercu=1` exige l'état « fini ».
- redbean signale son groupe de processus à l'arrêt (`SIGTERM`, `SIGHUP`), et
  refuse un POST sans `Content-Length` (curl : `-d ''`).
