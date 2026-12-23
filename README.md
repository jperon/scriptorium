# scriptorium.com

Un seul exécutable [redbean](https://redbean.dev) destiné à contenir SILE
0.15.13, sile-gabc, gabc-engine et le paquet scriptorium.

État : partie **native** seulement. L'exécutable sait charger par `require` les
modules C dont SILE a besoin ; le Lua de SILE n'y est pas encore.

Modules : `lpeg`, `lfs`, `lua-utf8`, `lxp`, `zlib`, `justenoughharfbuzz`,
`justenoughlibtexpdf`, `fontmetrics`, `svg`.

## Construire

```sh
nix build --cores 2 -j1      # produit result/bin/scriptorium.com
```

Toutes les sources viennent de `flake.lock` ou d'un téléchargement à somme
fixe. La première construction compile redbean (dérivation `arbre`) ; ensuite,
modifier `cosmo/` ou `scripts/bibliotheques.sh` ne la recompile pas.
Architecture : x86_64-linux seulement.

## Tester

```sh
nix develop --command result/bin/scriptorium.com -i tests/natif.lua
```

Le test charge les neuf modules, mesure « Glória » avec une police OpenType CFF
(Libertinus Serif) et une TrueType (DejaVu Serif), puis écrit
`build/natif.pdf`. Hors de `nix develop` :
`scriptorium.com -i tests/natif.lua police.otf police.ttf [sortie.pdf]`.

La même chose dans le bac à sable de Nix, avec contrôle du PDF :

```sh
nix build .#checks.x86_64-linux.natif --cores 2 -j1
```

## Itérer

```sh
nix develop --command scripts/construire.sh   # produit build/scriptorium.com
```

Le script compile dans `externe/cosmopolitan` (ignoré par git, copié de l'arbre
compilé par Nix s'il manque). `JOBS` règle le nombre de compilations (2 par
défaut).

## Différences avec le SILE de nixpkgs

- zlib : celui de l'arbre cosmopolitan, partagé avec redbean. Les flux
  compressés d'un PDF peuvent différer octet par octet.
- `justenoughicu`, `justenoughfontconfig` et `rusile` ne sont pas fournis.
- freetype n'est pas compilé : aucun des modules fournis ne l'appelle.
