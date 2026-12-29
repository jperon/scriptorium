# À faire

Uniquement ce qui reste à faire ; une ligne faite est retirée.

## Flake

- Passer `sile-gabc` à `5d90e42` dans `flake.nix` à la prochaine version.

## Modèle de document

- Créer les fixtures neutres du modèle de document, écrites from scratch dans scriptorium (avec leur `manifeste.json`), pour remplacer les sources du projet privé dans les tests.

## Validation

- Réactiver les checks `document-ecrire` et `web` commentés dans `flake.nix` une fois les fixtures créées.
- Lancer les contrôles et les tests (`nix build`, `nix build .#checks.x86_64-linux.natif`, puis `document`, `document-ecrire`, `grave`, `lilypond`, `scoretk`, `web`, `globales`) et vérifier une gravure réelle avec un modèle de document choisi par un chemin, les erreurs de manifeste et la priorité de `--donnees`.
