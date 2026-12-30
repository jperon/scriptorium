# Scriptorium

Scriptorium est un fichier unique, `scriptorium.com`, qui contient SILE 0.15.13,
sile-gabc, gabc-engine et l'application Scriptorium (namespace Lua
`lua/scriptorium`). Il sert à composer et imprimer des documents de l'église :
feuilles de chants, partitions, feuilles de messe et documents basés sur un
modèle de document externe désigné par un chemin, pour quelques jours ou pour
l'année, avec une interface dans le navigateur.

## Lancer Scriptorium

```sh
sh scriptorium.com
```

L'interface démarre et le navigateur s'ouvre sur `http://127.0.0.1:<port>/`.
Sans option, le premier port libre de 8080 à 8099 est pris. On peut aussi
préciser le dossier de données, le port et l'adresse :

```sh
sh scriptorium.com web --donnees DOSSIER --port 8080 --sans-navigateur
```

Trois gravures peuvent tourner en même temps, y compris plusieurs parties d'un
même document et le maître en parallèle ; `--gravures=N` fixe un autre nombre
(entier ≥ 1, voir `docs/technique.md`).

Sur Linux, si le double-clic affiche « Exec format error », lancez le fichier
avec `sh scriptorium.com` (voir le guide et `docs/technique.md`).

## Modèle de document

Un document à modèle se compose à partir d'un modèle de document externe désigné
par son dossier : `--modele DOSSIER` pour `document`, `grave`, `sile` et `web`,
ou la clé `"modele"` de `<donnees>/scriptorium.json` pour l'interface web. Le
dossier est décrit par un `manifeste.json` (générateur Lua, paquet SILE et
données requises) ou, à défaut, par une disposition conventionnelle
(`src/livre.lua` ou `build/livre.lua`, `sile/packages/<nom>`, données
`cache/`, `ordo/`, `profils/`, `ressources/`) ; le détail est dans
[docs/technique.md](docs/technique.md). Aucun modèle n'est embarqué dans
l'exécutable.

## L'aide

Le guide illustré est dans l'interface : cliquez sur le lien **Aide** dans le
bandeau de n'importe quelle page, ou ouvrez `http://127.0.0.1:<port>/aide`.
Il explique la création d'un premier document, la mise en forme du texte, la
saisie d'un chant grégorien (GABC), les partitions modernes, la composition d'un
document basé sur un modèle de document externe désigné par un chemin, le
rangement et la sauvegarde, les messages d'erreur et le vocabulaire employé.
Dans un tel document, le plan à gauche de l'éditeur permet de parcourir les
sections, les périodes et les jours, et d'ouvrir un chant à corriger. Il
s'ouvre sans script et reste consultable hors de l'ordinateur où tourne
Scriptorium.

## Documentation technique

Les commandes `document`, `grave` et `sile`, l'interface web, LilyPond, la
construction, les tests, la sécurité et les différences avec SILE sont décrits
dans [docs/technique.md](docs/technique.md).

## Licence

scoretk est sous GPL-3.0-only : l'exécutable distribué, qui le contient, est
donc sous **GPL v3**. Les licences de tout ce qui est embarqué sont dans
`/zip/LICENCES` (`scoretk/`, `crates/` pour Rust et ses bibliothèques).
