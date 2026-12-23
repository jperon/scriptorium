# scriptorium.com

Un seul exécutable [redbean](https://redbean.dev) destiné à contenir SILE
0.15.13, sile-gabc, gabc-engine et le paquet scriptorium.

```sh
cd dossier-de-document        # livre.sil, profils/, gabc/, fonts/…
sh scriptorium.com sile livre.sil
```

Cela fait **une** passe SILE et écrit `livre.pdf`. La boucle jusqu'au point fixe
(script `grave` du dossier de document) et l'interface web ne sont pas faites.

- Options : `-o sortie.pdf`, `-u module`, `-d drapeau`, `-q`, `-t`,
  `--fonts=DOSSIER`, `-h`.
- Polices : uniquement celles du dossier `fonts/` à côté du document (ou
  `--fonts`) ; aucune police de l'hôte.
- Le Lua vient de l'exécutable et prime sur celui du dossier de document.
- Outils externes, attendus dans le `PATH` : `rsvg-convert` (gabc hors moteur
  `direct`, frises) et `gs` (frises, paroles condensées). Sans `rsvg-convert`,
  les frises manquent (avertissement) et la mise en page diffère.
- Langues : latin, français, anglais. Une fonction ou une écriture non prise en
  charge arrête la gravure avec son nom.
- Les autres invocations sont celles de redbean (serveur, `-i script.lua`).

## Contenu

- Natif (`cosmo/`) : `lpeg`, `lfs`, `lua-utf8`, `lxp`, `zlib`,
  `justenoughharfbuzz`, `justenoughlibtexpdf`, `fontmetrics`, `svg`.
- Lua (dérivation `contenu`, ajoutée au zip à dates fixes) : SILE 0.15.13 et sa
  fermeture Lua, sile-gabc et gabc-engine, le paquet scriptorium, les licences
  (`/zip/LICENCES`) ; aucune police ni donnée.
- `lua/` : ce qui remplace le binaire Rust et les modules absents
  (`justenoughicu`, `justenoughfontconfig`, `rusile`, `bit`, cales Lua 5.4).

Les révisions de sile-gabc et de scriptorium sont fixées dans `flake.nix` ; pour en
essayer d'autres : `--override-input scriptorium-source git+file:///…`.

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

Le document minuscule de `tests/document` (une passe complète) :

```sh
nix build .#checks.x86_64-linux.document --cores 2 -j1
```

La même chose, pour le test natif, dans le bac à sable de Nix, avec contrôle du PDF :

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

Sur le document de référence (Avent 1, 9 pages, profil lutrin) : mêmes
positions (`pages.tsv`, `tournes.tsv`, `pieces-pages.tsv`, `livre.aux`,
`retournements.tsv`), mêmes images à 100 ppp, même texte extrait.

- Le `Producer` du PDF dit « (Lua 5.4) [scriptorium] ».
- Les noms du cache `tmp-gabc` diffèrent (les SVG sont identiques) : Lua 5.4
  écrit un flottant entier `1.0` et LuaJIT `1`, dans la clé de cache
  (`packages/gabc/gabc_util.lua:86`). Les deux ne partagent donc pas leur cache.
- zlib : celui de l'arbre cosmopolitan ; la taille du PDF diffère de quelques
  dizaines d'octets (elle varie aussi d'une passe à l'autre).
- freetype n'est pas compilé : aucun des modules fournis ne l'appelle.
