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

## Contribuer à GregoBase (après la conversion en MoonScript)

- Étape 1, possible dès maintenant : sur une pièce venue de GregoBase, « Comparer avec GregoBase » (lecture de `https://gregobase.net/api/chants/{id}` par le navigateur, CORS ouvert), différences montrées, commentaire, puis « Copier et ouvrir la page de modification » (`/chant/{id}/edit`), où l'utilisateur enregistre avec son compte.
- Ne proposer que la correction de l'utilisateur : ni l'orthographe de 1962, ni les choix propres au livre (coupes, versets ajoutés) ; signaler si la pièce a changé en amont depuis la copie ; suivre la redirection des doublons (301) ; garder les éléments TeX et les pièces à plusieurs éléments.
- Envoi toujours demandé explicitement, pièce par pièce ; rien n'est envoyé en arrière-plan. Hors connexion, tout le reste fonctionne comme avant.
- Étape 2, quand l'API d'écriture sera en service (GregoBase, demande de fusion n° 62, brouillon au 2026-12-26) : jeton personnel gardé hors du document et jamais affiché, essai à blanc (`PATCH /api/chants/{id}?dry_run=1`, avec `revision` et `comment`), puis envoi confirmé. L'écriture n'a pas de CORS : elle doit partir de l'exécutable. L'API refuse toute suppression de signe musical : passer alors par la page de modification.

## Mesures

- Mesurer une gravure entière du livre avec choix automatique des cœurs, puis après la modification d'une seule section.

## Épingles

- Passer `sile-gabc` à `5d90e42` dans `flake.nix` à la prochaine version.
