# AGENTS.md

But : un seul redbean contenant SILE 0.15.13, sile-gabc, gabc-engine et le
paquet scriptorium. Fait : `scriptorium.com document` (écrit un dossier de document), `scriptorium.com sile livre.sil` (une passe) et
`scriptorium.com grave livre.sil` (boucle jusqu'au point fixe), voir `README.md` ;
reste le web. Tout en français.

## Structure

- `flake.nix` : dérivations `cosmocc`, `sources`, `arbre` (redbean compilé),
  `bibliotheques`, `natif`, `licences`, `contenu` (Lua de /zip), `scriptorium`
  (défaut) ; vérifications `natif`, `document`, `document-ecrire`, `grave` et
  `lilypond`.
- `cosmo/scriptorium.c` : redbean inclus tel quel, modules ajoutés à
  `package.preload` ; `cosmo/BUILD.mk` : cible `tool/scriptorium` de l'arbre.
- `cosmo/config/` : `config.h` écrits à la main (libtexpdf, expat).
- `scripts/bibliotheques.sh` : toutes les bibliothèques en `libscriptorium.a` ;
  `scripts/construire.sh` : itération hors `nix build`.
- `lua/` : lanceurs `scriptorium-document.lua`, `scriptorium-sile.lua`,
  `scriptorium-grave.lua` et cales ;
  `lua/scriptorium/` : boucle (`grave`), calcul des contrôles (`controles`, sans
  effet), sous-processus (`processus`), accès au système du générateur
  (`depot`), cale de sile-lilypond (`lilypond`) ; `scripts/assembler.sh`
  (contenu), `scripts/emballer.sh` (zip reproductible).
- `tests/natif.lua`, `tests/document.sh`,
  `tests/document-ecrire.sh`, `tests/grave.sh`, `tests/lilypond.sh` ; `externe/`, `build/`, `tmp/` : ignorés par git.

## Commandes

- `nix build --cores 2 -j1` ; `nix build .#checks.x86_64-linux.natif`
- `nix develop --command scripts/construire.sh`
- `nix develop --command result/bin/scriptorium.com -i tests/natif.lua`

## Pièges

- Le générateur est celui de scriptorium (`src/*.moon`, compilés dans `.lua/`),
  jamais une copie : ce qui touche au système passe par `lua/scriptorium/depot.lua`,
  pendant de `src/depot.moon`.
- Un fichier non suivi par git est invisible du flake : `git add` d'abord.
- Objets liés à cosmopolitan : mêmes options d'ABI que l'arbre, puis
  `tlscc`/`fixupobj` (déjà fait par `compiler` dans `bibliotheques.sh`).
- `harfbuzz-subset.cc` contient aussi le cœur : ne pas compiler en plus
  `harfbuzz.cc` (symboles en double).
- `lua-utf8` : `luaopen_utf8` est renommé, Lua a déjà ce symbole.
- zlib de l'arbre : `z_off_t` y est remplacé par `int64_t`.
- lua-zlib est retouché à la construction (`bibliotheques.sh`) : sans cela,
  toute sortie plus longue que le tampon de lauxlib avorte sous Lua 5.4.
- L'édition des liens inverse l'ordre des prérequis de `BUILD.mk`.
- Le `re` de redbean est déjà dans `package.loaded` : le lanceur le retire.
- Ne pas modifier SILE, sile-gabc, sile-lilypond, gabc-engine ni scriptorium :
  cales dans `lua/`.
- LilyPond : ajouter des polices par la configuration fontconfig ;
  `ly:font-config-add-directory` est oublié au `set-global-staff-size` suivant.
- Du Lua écrit pour le `bit` de LuaJIT est très lent avec `lua/bit.lua` : le
  SHA-1 de sile-gabc est remplacé par celui de redbean (`package.preload`).
- Le `os.execute` de redbean passe par un shell réduit (ni `rm -r` ni tâches
  de fond fiables) : la passe asynchrone utilise `/bin/sh`.
- Un ouvrier de sile-gabc relance l'exécutable sans le mot `sile` : `main` le
  reconnaît à son environnement.
- L'APE se lance par le shell ; en bac à sable, `HOME` doit être inscriptible.
- Ne jamais commiter de binaire ni de source tierce ; ne pas toucher à
  `/opt/cosmo`.
