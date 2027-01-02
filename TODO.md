# À faire

Uniquement ce qui reste à faire ; une ligne faite est retirée.

## Modèle complet pour `tests/web.sh`

Les fixtures de `tests/fixtures` ne suffisent pas (un seul jour d'ordo, aucune
pièce, aucune police de modèle). Il manque :

- ordo de plus de 100 jours (l. 300-308), avec « Credo I » (l. 429), « Sep15 »
  (l. 520), « Quad5f_sd » (l. 528) et un renvoi vers Sep15 (l. 531) ;
- jour Sep15 : au moins six pièces dont « sequentia — Stabat Mater »
  (l. 520-527), `gabc/681.gabc` cité une fois (l. 532), titre
  « Septem Dolorum B. Mariae V. » (l. 1403) et `\cantus{gabc/149.gabc}`
  (l. 1404) ;
- chants GABC (149, 12-2, 681…), cache GregoBase `cache/gregobase.sqlite`
  (241, 447, 132, 917, 19928…) et `gabc_cache.lua` dans le dossier du
  générateur (l. 2555-2568, 2573, 2593, 2597, 2609-2611, 2631-2633,
  2702-2705) ;
- profils `manuel.lua` (l. 402, 3261) et `lutrin.lua`, A3 297 × 420 mm
  (l. 1372, 1377) ;
- polices du modèle `MinionPro-Regular.otf` et `EBGaramond-Regular.otf`
  (l. 471-472, 1393, 1423-1425) ;
- sections proprium-de-tempore, commune-sanctorum, proprium-sanctorum,
  missae-votivae, kyriale, toni-gloria-patri, toni-communes,
  missae-pro-aliquibus-locis (l. 1379-1382) et période `avent` (l. 1368) ;
- générateur qui écrit un livre complet (partes, `\dies`, commentaires
  `\cantus … % genre : titre`, `livre-rapport.tsv`, sans ligne `\lua{`) et
  rend le même `livre.sil` que la commande `document` (l. 468-469, 532-534,
  1354-1358) ;
- paquet SILE du modèle utilisable par `\use[module=…, forma=profils/…]`
  (l. 3264-3270), au-delà du seul `modeleEssai` de la fixture.

## Échec très rare de gravure sous Windows

Environ une gravure sur dix mille finit encore par un signal 11 sans message ;
cause à trouver. Le message manque peut-être parce que `__sig_death`
(`libc/intrin/sig.c` du fork de cosmopolitan) écrit sans `OVERLAPPED`, ce qui
échoue sur `gravure.log`, ouvert en mode asynchrone : le plantage aurait alors
lieu pendant que les signaux sont bloqués.
