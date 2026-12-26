# À faire

Uniquement ce qui reste à faire ; une ligne faite est retirée. Le livre et le
moteur sont dans `../scriptorium/TODO.md`.

## Conversion en MoonScript (worktree `../wt-moonscript`, branche `moonscript`)

- Convertir `lua/scriptorium/web/gravure.lua` et `lua/scriptorium/inclusions.lua`, sans laisser de `.lua` à côté du `.moon`.
- Simplifier ensuite les fonctions trop longues (`inserer_citation` d'abord), puis `grave` et `pages`.
- Ajouter aux contrôles permanents la recherche de noms globaux non déclarés.
- Avant de fusionner : 7 contrôles, essai réel en navigateur (nouvelle partition, double-clic, Ctrl+clic), extrait de 212 pages identique, durée comparée.
- Installer seulement si tout fonctionne comme avant, en gardant la version précédente ; donner à l'utilisateur les lignes et durées avant/après.

## Interface

- Message doublé : « La partition LilyPond est refusée : Erreur : … ».
- Refaire les images du guide (`scripts/captures-aide.py`).

## Contribuer à GregoBase

- Partition venue de GregoBase ouverte dans l'éditeur (`gabc/<id>.gabc`) : un lien « Corriger sur GregoBase » copie la partition et ouvre `https://gregobase.net/chant/<id>/edit`. Pas de lien pour les pièces locales. Scriptorium n'envoie rien et ne demande aucun mot de passe : la connexion se fait sur le site.

## Mesures

- Mesurer une gravure entière du livre avec choix automatique des cœurs, puis après la modification d'une seule section.

## Épingles

- Passer `sile-gabc` à `5d90e42` dans `flake.nix` à la prochaine version.
