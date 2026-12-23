# AGENTS.md

But : un seul redbean contenant SILE 0.15.13, sile-gabc, gabc-engine et le
paquet scriptorium. Fait : une passe SILE (`scriptorium.com sile livre.sil`, voir
`README.md`) ; restent la boucle de `grave` et le web. Tout en français.

## Structure

- `flake.nix` : dérivations `cosmocc`, `sources`, `arbre` (redbean compilé),
  `bibliotheques`, `natif`, `licences`, `contenu` (Lua de /zip), `scriptorium`
  (défaut) ; vérifications `natif` et `document`.
- `cosmo/scriptorium.c` : redbean inclus tel quel, modules ajoutés à
  `package.preload` ; `cosmo/BUILD.mk` : cible `tool/scriptorium` de l'arbre.
- `cosmo/config/` : `config.h` écrits à la main (libtexpdf, expat).
- `scripts/bibliotheques.sh` : toutes les bibliothèques en `libscriptorium.a` ;
  `scripts/construire.sh` : itération hors `nix build`.
- `lua/` : lanceur `scriptorium-sile.lua` et cales ; `scripts/assembler.sh`
  (contenu), `scripts/emballer.sh` (zip reproductible).
- `tests/natif.lua`, `tests/document.sh` ; `externe/`, `build/`, `tmp/` : ignorés par git.

## Commandes

- `nix build --cores 2 -j1` ; `nix build .#checks.x86_64-linux.natif`
- `nix develop --command scripts/construire.sh`
- `nix develop --command result/bin/scriptorium.com -i tests/natif.lua`

## Pièges

- Un fichier non suivi par git est invisible du flake : `git add` d'abord.
- Objets liés à cosmopolitan : mêmes options d'ABI que l'arbre, puis
  `tlscc`/`fixupobj` (déjà fait par `compiler` dans `bibliotheques.sh`).
- `harfbuzz-subset.cc` contient aussi le cœur : ne pas compiler en plus
  `harfbuzz.cc` (symboles en double).
- `lua-utf8` : `luaopen_utf8` est renommé, Lua a déjà ce symbole.
- zlib de l'arbre : `z_off_t` y est remplacé par `int64_t`.
- L'édition des liens inverse l'ordre des prérequis de `BUILD.mk`.
- Le `re` de redbean est déjà dans `package.loaded` : le lanceur le retire.
- Ne pas modifier SILE, sile-gabc, gabc-engine ni scriptorium : cales dans `lua/`.
- Du Lua écrit pour le `bit` de LuaJIT est très lent avec `lua/bit.lua` : le
  SHA-1 de sile-gabc est remplacé par celui de redbean (`package.preload`).
- L'APE se lance par le shell ; en bac à sable, `HOME` doit être inscriptible.
- Ne jamais commiter de binaire ni de source tierce ; ne pas toucher à
  `/opt/cosmo`.
