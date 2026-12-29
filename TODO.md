# À faire

Uniquement ce qui reste à faire ; une ligne faite est retirée. Le livre et le
moteur sont dans `../scriptorium/TODO.md`.

## Interface

- Refaire les images du guide (`scripts/captures-aide.py`).
- Cache `tmp-gabc` encore partagé par les gravures parallèles d’un même document : sile-gabc n’écrit pas ses manifestes atomiquement, d’où perte de cache ou pagination instable sur un cache froid (`../scriptorium/docs/agents/cache-gabc-concurrence.md`) ; risque accepté, une solution propre serait un cache par gravure ou un préchauffage.

## Mesures

- Mesurer une gravure entière du livre avec choix automatique des cœurs, puis après la modification d'une seule section.

## Épingles

- Passer `sile-gabc` à `5d90e42` dans `flake.nix` à la prochaine version.
