# À faire

Uniquement ce qui reste à faire ; une ligne faite est retirée.

## Flake

- Généraliser `flake.nix` et `flake.lock` : retirer l’entrée et les noms hérités du projet privé, employer les noms de Scriptorium pour les dérivations, paquets, attributs, chemins et variables d’environnement, et adapter les contrôles.
- Passer `sile-gabc` à `5d90e42` dans `flake.nix` à la prochaine version.

## Modèle de document

Architecture retenue : un modèle de document est un dossier externe fourni par l’utilisateur via `--modele CHEMIN` ou une configuration, contenant le générateur compilé en Lua, le paquet SILE et les données. Scriptorium lit ce dossier au runtime, comme `<donnees>/polices/`. `scripts/assembler.sh` ne doit plus copier de sources de modèle dans l’exécutable : le contenu embarqué ne contient que SILE, sile-gabc et gabc-engine, sources publiques. Les tests utilisent des fixtures neutres écrites from scratch dans scriptorium.

- Finaliser le chargement runtime du modèle externe : lire le dossier fourni (`--modele CHEMIN` ou configuration) comme un dossier de données externe (générateur Lua compilé, paquet SILE, données), comme `<donnees>/polices/`, et transmettre ce choix aux commandes et à l’interface web.
- Adapter `scripts/assembler.sh` et `flake.nix` : ne plus copier de sources de modèle dans l’exécutable ; le contenu embarqué ne contient que SILE, sile-gabc et gabc-engine (sources publiques).
- Créer les fixtures neutres du modèle de document, écrites from scratch dans scriptorium, pour remplacer les sources du projet privé dans les tests.

## Validation

- Lancer les contrôles et les tests (`nix build`, `nix build .#checks.x86_64-linux.natif`, puis `document`, `document-ecrire`, `grave`, `lilypond`, `scoretk`, `web`, `globales`) et vérifier une gravure réelle avec un modèle de document choisi par un chemin.
