# À faire

Uniquement ce qui reste à faire ; une ligne faite est retirée.

## Flake

- Généraliser `flake.nix` et `flake.lock` : retirer l’entrée et les noms hérités du projet privé, employer les noms de Scriptorium pour les dérivations, paquets, attributs, chemins et variables d’environnement, et adapter les contrôles.
- Passer `sile-gabc` à `5d90e42` dans `flake.nix` à la prochaine version.

## Modèle de document

- Valider le manifeste `manifeste.json` du dossier `--modele` avant exécution (schéma `{ "generateur": "chemin/vers/generateur.lua", "paquet_sile": "chemin/vers/paquet", "donnees_requises": ["chemin/vers/donnee"] }`, chemins présents et sûrs) avec des erreurs claires ; rendre `--modele` obligatoire pour `document`, sans repli sur un générateur privé embarqué.
- Charger au runtime le générateur et le paquet SILE du dossier `--modele` (comme `<donnees>/polices/`), et transmettre ce choix aux commandes et à l’interface web.
- Fusionner les données : les fichiers de `--donnees` priment sur ceux du dossier `--modele`, le modèle servant de repli en lecture seule pour les fichiers absents.
- Adapter `scripts/assembler.sh` et `flake.nix` : ne plus copier de sources de modèle dans l’exécutable ; le contenu embarqué ne contient que SILE, sile-gabc et gabc-engine (sources publiques).
- Créer les fixtures neutres du modèle de document, écrites from scratch dans scriptorium (avec leur `manifeste.json`), pour remplacer les sources du projet privé dans les tests.

## Validation

- Lancer les contrôles et les tests (`nix build`, `nix build .#checks.x86_64-linux.natif`, puis `document`, `document-ecrire`, `grave`, `lilypond`, `scoretk`, `web`, `globales`) et vérifier une gravure réelle avec un modèle de document choisi par un chemin, les erreurs de manifeste et la priorité de `--donnees`.
