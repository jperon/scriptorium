# À faire

Uniquement ce qui reste à faire ; une ligne faite est retirée.

## Flake

- Généraliser `flake.nix` et `flake.lock` : retirer l’entrée et les noms hérités du projet privé, employer les noms de Scriptorium pour les dérivations, paquets, attributs, chemins et variables d’environnement, et adapter les contrôles.
- Passer `sile-gabc` à `5d90e42` dans `flake.nix` à la prochaine version.

## Modèle de document

- Transmettre aux autres commandes et à l’interface web le paquet SILE du modèle lu depuis le manifeste par `depot.copier_programme` ; la copie du programme du lanceur `document` utilise déjà le paquet du manifeste.
- Créer les fixtures neutres du modèle de document, écrites from scratch dans scriptorium (avec leur `manifeste.json`), pour remplacer les sources du projet privé dans les tests.

## Validation

- Lancer les contrôles et les tests (`nix build`, `nix build .#checks.x86_64-linux.natif`, puis `document`, `document-ecrire`, `grave`, `lilypond`, `scoretk`, `web`, `globales`) et vérifier une gravure réelle avec un modèle de document choisi par un chemin, les erreurs de manifeste et la priorité de `--donnees`.
