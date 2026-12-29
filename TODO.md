# À faire

Uniquement ce qui reste à faire ; une ligne faite est retirée.

## Flake

- Généraliser `flake.nix` et `flake.lock` : retirer l’entrée et les noms hérités du projet privé, employer les noms de Scriptorium pour les dérivations, paquets, attributs, chemins et variables d’environnement, et adapter les contrôles.
- Passer `sile-gabc` à `5d90e42` dans `flake.nix` à la prochaine version.

## Modèle de document

- Sélectionner le modèle de document externe par un chemin : charger son générateur et son paquet depuis le chemin choisi au lieu du seul modèle embarqué à la construction, et exposer ce choix dans les commandes et l’interface web.

## Documentation

- Mettre à jour `docs/technique.md` (et les autres documents nécessaires) pour retirer les références au projet privé et employer partout la notion générique de modèle de document, cohérente avec Scriptorium et `lua/scriptorium`.

## Validation

- Lancer les contrôles et les tests (`nix build`, `nix build .#checks.x86_64-linux.natif`, puis `document`, `document-ecrire`, `grave`, `lilypond`, `scoretk`, `web`, `globales`) et vérifier une gravure réelle avec un modèle de document choisi par un chemin.
