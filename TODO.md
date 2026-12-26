# À faire

Uniquement ce qui reste à faire ; une ligne faite est retirée. Le livre et le
moteur sont dans `../scriptorium/TODO.md`.

## Qualité du code MoonScript

- Simplifier les fonctions trop longues (`inserer_citation` d'abord), puis `grave` et `pages` ; lignes de plus de 160 caractères ; `local _` superflu dans `inclusions.moon`.
- Ajouter aux contrôles permanents la recherche de noms globaux non déclarés.

## Interface

- Message doublé : « La partition LilyPond est refusée : Erreur : … ».
- Refaire les images du guide (`scripts/captures-aide.py`).

## Mesures

- Mesurer une gravure entière du livre avec choix automatique des cœurs, puis après la modification d'une seule section.

## Épingles

- Passer `sile-gabc` à `5d90e42` dans `flake.nix` à la prochaine version.
