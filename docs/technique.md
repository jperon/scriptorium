# Partie technique

Ce document rassemble les informations pour les développeurs et les
administrateurs de Scriptorium : commandes, interface web, LilyPond, contenu,
construction, tests et différences avec SILE. Le guide d'utilisation est dans
l'interface, à `/aide` (voir `README.md`).

> **Avertissement de sécurité.** Un document SILE peut exécuter du Lua
> (`\script`, `\use`) avec les droits de l'utilisateur. Aussi tout ce qui
> concerne un document éditable (document libre, ou document à modèle créé,
> c'est-à-dire basé sur un modèle de document externe désigné par un chemin :
> création, enregistrement, fichiers joints, gravure, page et PDF) est refusé
> (403) si le serveur n'écoute pas uniquement sur la boucle locale ; la
> préparation d'un document à modèle reste permise. Le serveur doit rester sur
> la boucle locale ; ne l'ouvrez au réseau avec `--adresse` qu'en connaissance
> de cause.

Scriptorium est le fichier unique `scriptorium.com` : un exécutable
[redbean](https://redbean.dev) destiné à contenir SILE 0.15.13, sile-gabc,
gabc-engine et l'application Scriptorium (namespace Lua `lua/scriptorium`),
qui grave des documents libres ou des documents basés sur un modèle de
document externe désigné par un chemin.

```sh
sh ./scriptorium.com document --modele /chemin/vers/modele --profil lutrin --periode avent -o avent   # écrire
sh ./scriptorium.com grave avent/livre.sil                 # jusqu'au point fixe
```

`document` écrit un dossier de document autonome en appelant le générateur Lua
du modèle de document externe désigné par `--modele <dossier>` (obligatoire), sans
shell ni outil externe. Options :
`--modele <dossier>`, `--profil`, `--sections`, `--jours`, `--periode`,
`--donnees <dossier>` (défaut : le dossier courant), `-o <dossier>`. Les données
sont `cache/`, `ordo/`, `profils/`, `ressources/` ; `polices/` est facultatif.
Les données du modèle sont cherchées d'abord dans `--donnees`, puis dans le
dossier du modèle (voir « Modèle de document »). Le moteur SILE, sile-gabc et
gabc-engine viennent de l'exécutable ; le paquet SILE et le générateur viennent du
modèle désigné par `--modele`. Les polices nécessaires (`LinLibertine_R.otf`,
`LinLibertine_RI.otf`, `LinLibertine_RB.otf`, `LinLibertine_RBI.otf`,
`EBGaramond-Regular.otf`) sont embarquées dans l'exécutable ; un fichier du même
nom dans `<données>/polices/` l'emporte sur celle de l'exécutable. Un dossier de
sortie non vide qui n'est pas un document est refusé sans rien y toucher.
Les liens symboliques de `ressources/` (le dossier lui-même ou dedans) sont
suivis : le document reçoit leur contenu, jamais un lien. Un lien cassé, en
boucle ou menant dans le dossier de sortie arrête la commande avant toute
écriture. Les originaux des lettrines dont la paire gravée (PNG et PDF) existe
et des illustrations dont le PDF gravé existe ne sont pas copiés ; les autres
originaux le sont.

`grave` remplace le script `grave` du dossier de document : mêmes options
(`--passes-max N`, `--async`, `--sections-paralleles N|auto`, `--help`), messages,
codes de sortie, fichiers écrits, contrôles de fin et `SCRIPTORIUM_TRACE`, sans
shell ni awk/grep/sed. `--sections-paralleles` vaut `auto` par défaut : juste
avant les amorces, un bref profilage (charge mémoire, ≤ 2 s) mesure les cœurs
physiques permis et choisit le nombre de processus (au plus le nombre de cœurs,
de sections et la mémoire disponible / 700 Mo) ; chaque processus est fixé sur
un cœur. Un nombre N l'impose au plus (affectation si possible) ; 0 ou 1
désactive. Sans topologie lisible, repli : 3 au plus, sans affectation. Les
amorces gravent les sections en parallèle après la première passe séquentielle,
puis la boucle reprend en séquentiel jusqu'au point fixe ; une amorce n'est
relancée que si les débuts de section ont changé et si elle a duré moins de la
moitié de la dernière passe. Les sections terminées (code 0) sont gardées
sous `.tmp/amorce-sections/` avec une empreinte (contenu, paquets/profils,
fichiers de passe du lancement, folio), écriture atomique du marqueur en
dernier ; à la relance, si l'empreinte correspond, la passe 1 est sautée et
seules les sections manquantes sont recalculées, puis fusion et passes
séquentielles (dossier supprimé après fusion ou empreinte différente ; section
interrompue refaite). Au redémarrage après point fixe (`sil.pointfixe` et
`livre.aux` présents), `sil.empreintes` (écrit au point fixe) garde une
empreinte commune (maître hors sections `partes/<id>.sil`, préambule,
profils/paquets/ressources, version, polices) et une empreinte par section
(`partes/<id>.sil`, fragments et GABC atteints). Si l'empreinte commune
change, si la liste/l'ordre des sections change, si toutes les sections
réelles sont touchées, si les empreintes manquent ou si `amorce_sections.lua`
n'a pas la fusion partielle, repli chemin A (passe 1 séquentielle). Sinon la
première passe est sautée : seules les sections réelles modifiées (et
`__tete__`) sont recalculées puis fusion partielle (sections absentes
conservées, pages décalées), avant les passes séquentielles jusqu'au point
fixe. Règle prudente : en cas de doute sur la pagination conservée, pas de
calcul partiel. Les passes séquentielles sont fixées au cœur le
plus rapide quand le cache de gravure est chaud. Le cache n'est tenu pour
chaud que si `sil.cache-ok` porte la révision de sile-gabc embarquée (marque
écrite après un préchauffage ou une passe entière réussie, jamais par un
fragment) ; cache non vide sans marque : un seul préchauffage. Un document
ancien sans `packages/<paquet>/amorce_sections.lua` reste gravé séquentiellement.
Pendant
les amorces, l'interface web affiche « calcul des sections, N sur M »
(état `phase = "sections"`). `sile livre.sil` (dans le dossier) fait **une**
seule passe.

Un document découpé en fragments (`livre.sil` et ses `\include`, sans
`\begin{document}` dans les fragments) se grave aussi niveau par niveau :
`sh ./scriptorium.com grave partes/…/Adv1.sil` (éventuellement `--maitre AUTRE`
pour un autre maître que `livre.sil`). La racine est le premier dossier
ascendant qui contient un dossier `packages/<paquet>` (autre que `packages/gabc`) ;
une enveloppe temporaire y est écrite avec le préambule du maître (jusqu'au
dernier `\use` qui précède le contenu), `exitus=` ajouté au `\use` du paquet du
modèle, l'inclusion du fragment et `\end{document}`, puis effacée à la fin,
erreur ou interruption comprise. Ses sorties, auxiliaires, journal (`livre-sile.log` et
`gravure.log`), état (`etat.json`, `sil.etat`) et PDF `<nom>.pdf` vont dans
`gravures/<chemin sous partes/ sans .sil>/` ; `tmp-gabc` reste commun et les
sorties du maître ne sont jamais touchées. `sil.etat` couvre le document et
tous les fragments atteints.

Différences avec le script :

- `sil.etat` porte une empreinte SHA-256 du contenu ; un état écrit par le
  script (lignes `cksum`) pour le même document vaut contenu changé. Dans ce cas, `livre.aux`,
  `pieces-mesures.tsv` et `retournements.tsv` sont gardés comme point de départ
  (effacés seulement s'ils sont vides/illisibles ou si le fragment change) ; en
  cas d'échec SILE ou de non-point-fixe parti d'un autre contenu, une seule
  reprise à froid est faite. Le dernier point fixe est noté dans
  `sil.pointfixe` (sert aussi après arrêt puis relance).
- Une interruption (SIGINT, SIGTERM, SIGHUP) arrête la passe et ses ouvriers,
  code 128 + signal.
- `--async` demande `/bin/sh` (bassin d'ouvriers de sile-gabc) ; la page web
  l'emploie d'office si ce shell existe.

- Options de `sile` : `-o sortie.pdf`, `-u module`, `-d drapeau`, `-q`, `-t`,
  `--fonts=DOSSIER`, `--modele=CHEMIN`, `-h`.
- Polices : uniquement celles du dossier `fonts/` à côté du document (ou
  `--fonts`) ; aucune police de l'hôte. Sans `\font`, si « Gentium Plus » (le
  défaut de SILE) n'y est pas : Linux Libertine O, sinon la première.
- Le Lua vient de l'exécutable et prime sur celui du dossier de document.
- Outils externes de sile-gabc : le rendu `renderer=direct` dessine lui-même
  notes, paroles et lettrines, sans outil ; c'est le défaut sous Scriptorium
  (réglage `gabc.renderer`). Un autre rendu demandé par le document, et
  `direct` quand il se rabat sur un autre avec un avertissement (NABC, par
  exemple), demandent `rsvg-convert` et `gs` dans le `PATH`. `pdftotext`, s'il est là, sert au contrôle des « ?? ».
- Langues : latin, français, anglais. Une fonction ou une écriture non prise en
  charge arrête la gravure avec son nom.
- Hors lancement sans argument et commandes ci-dessus, les autres invocations
  sont celles de redbean (serveur, `-i script.lua`).

## Modèle de document

Un modèle de document est un dossier quelconque fourni à l'exécution ; aucune
partie d'un modèle n'est embarquée dans l'exécutable. Il est désigné par :

- `--modele CHEMIN` pour les commandes `document`, `grave`, `sile` et `web` ;
- à défaut, pour `web` seulement, la clé `"modele"` de
  `<donnees>/scriptorium.json` (objet JSON `{ "modele": "/chemin/vers/modele" }`) ;
  `--modele` l'emporte sur ce fichier.

`document` exige un modèle. `web` reste utilisable sans modèle pour les
documents libres : les modèles de document sont alors cachés.

Le dossier du modèle contient un fichier `manifeste.json` :

```json
{
  "generateur": "src/livre.lua",
  "paquet_sile": "sile/packages/monpaquet",
  "module_sile": "packages.monpaquet",
  "donnees_requises": ["cache", "ordo", "profils", "ressources"]
}
```

- `generateur` (obligatoire) : fichier Lua du générateur, chargé au runtime par
  `loadfile` et dont la fonction `ecrire(reglages)` écrit le document. Un projet
  écrit en MoonScript doit donc fournir son générateur compilé en Lua (par
  exemple le dossier `build/` produit par son `make`). Ses modules voisins sont
  cherchés dans `<modele>/src/`, à la racine du modèle et dans le paquet SILE. `reglages` porte
  notamment `racine` (les données fusionnées, terminée par « / »), `profil`,
  `sortie`, `sections`, `jours`, `periode` et `depot` (l'accès système de
  `lua/scriptorium/depot.moon` : `verifier`, `preparer`, `copier_programme`,
  `copier_donnees`, `copier_police`, `versions`, `creer_dossier`,
  `terminer`).
- `paquet_sile` (obligatoire) : dossier du paquet SILE du modèle (modules `.lua`
  et fichier `grave` facultatif), copié dans chaque document écrit sous
  `packages/<nom>`, où `<nom>` est le dernier élément de `module_sile`.
- `module_sile` (facultatif, défaut `packages.scriptorium`) : nom du module Lua
  sous lequel SILE charge ce paquet ; il doit commencer par `packages.` suivi
  d'un identifiant. Un modèle dont le paquet s'appelle `packages.monpaquet` le
  déclare ainsi.
- `donnees_requises` (obligatoire) : liste de chemins relatifs (sans `..`)
  cherchés d'abord dans `--donnees`, puis dans le dossier du modèle ; les
  fichiers de `--donnees` l'emportent sur ceux du modèle. En mode web,
  l'absence de ces données n'empêche pas le serveur de démarrer : les documents
  libres restent disponibles et la création d'un document à modèle est refusée
  avec la liste des données absentes.

À défaut de `manifeste.json`, un projet de disposition conventionnelle est
accepté tel quel : générateur Lua dans `src/livre.lua` ou `build/livre.lua`,
paquet SILE dans `sile/packages/<nom>` (un seul sous-dossier, ou celui qui
porte `init.lua`), module `packages.<nom>`, et données `cache/`, `ordo/`,
`profils/` et `ressources/`. Un dépôt existant de cette forme se désigne donc
directement par son chemin, sans y ajouter de fichier ; un manifeste reste
nécessaire pour une autre disposition.

Les chemins du manifeste sont relatifs au dossier du modèle et sans `..` ; le
dossier du modèle doit exister et être lisible. Le manifeste est validé (JSON,
champs, fichiers présents) avant toute exécution du générateur. Les polices
demandées par le générateur (`Famille` ou `Famille:style=Italic|Bold|Bold Italic|Semibold…`)
sont résolues par les tables « name » des fichiers `.otf`/`.ttf` de
`<données>/polices/`, puis des polices embarquées dans l'exécutable (Linux
Libertine O, EB Garamond). Un document généré contient les modules du paquet SILE
du modèle et se grave ensuite par `sile` ou `grave` sans modèle.

## Interface web

```sh
sh ./scriptorium.com web [--donnees DOSSIER] [--modele CHEMIN] [--port N] [--gravures N] [--adresse ADRESSE] [--sans-navigateur]
```

ou simplement `sh ./scriptorium.com` : l'interface démarre et le navigateur s'ouvre
sur `http://127.0.0.1:<port>/` (`--sans-navigateur` ne l'ouvre pas). Sans
`--port`, le premier port libre de 8080 à 8099 est pris ; avec `--port`, le
port demandé. On y crée un document en lui donnant un titre libre et en
choisissant un modèle (page blanche, feuille de chants, partition, feuille de
messe, ou document à modèle : jours, période, livre entier). Un modèle de
document externe ouvre une page de préparation en une colonne (parties,
périodes ou jours, pièces, grandeur, mise en page) ; « Créer le document »
écrit le dossier `livre/` dans la requête même avec la commande `document`, puis
la page commune du document s'ouvre sur `livre/livre.sil`. On le grave en arrière-plan et l'on récupère le
PDF. L'identifiant du dossier est déduit du titre
(`messe-de-noel`, puis `-2`…). L'accueil liste les documents et permet de les
renommer, dupliquer (sans le PDF) ou mettre à la corbeille ; un document à
modèle en préparation porte « Document à modèle (à créer) » et « Continuer »,
un document à modèle créé « Document à modèle » et « Ouvrir ». Sur la boucle
locale, un bouton « Quitter » dans le bandeau arrête proprement le serveur
(avec confirmation si une gravure est en cours) ; il n'est pas proposé quand le
serveur écoute au réseau.

Double-clic sous Linux : le format portable (APE) n'est exécutable directement
que si le système l'enregistre (binfmt) ; sinon, « Exec format error ». Convertir
une copie locale en ELF, à placer à côté de `donnees/` (elle ne tourne alors
plus que sous Linux) : `sh ./scriptorium.com --assimilate`.

- Modèle : `--modele CHEMIN`, ou à défaut la clé `"modele"` de
  `<donnees>/scriptorium.json` (voir « Modèle de document »). Sans modèle
  configuré, seuls les documents libres sont proposés.
- Données : `cache/`, `ordo/`, `profils/`, `ressources/` et, facultatif,
  `polices/` (comme pour `document` ; un même nom de fichier l'emporte sur les
  polices embarquées) dans `--donnees` ; par défaut le dossier `donnees/` du dossier
  courant s'il existe (jamais créé là), sinon `donnees/` à côté de
  l'exécutable, créé s'il n'existe pas. Si ce dossier n'est pas inscriptible
  (exécutable dans `/nix/store`), créer `donnees/` dans le dossier courant ou
  passer `--donnees DOSSIER` ; un dossier `--donnees` explicite absent est une
  erreur. Elles sont seulement lues ; les documents vont dans
  `documents/<nom>/` (`reglages.json`, `etat.json`, `gravure.log`, `donnees/`
  dérivées, `livre/` avec le PDF). Le type est dans `reglages.json` ; un
  document sans type est un document à modèle ; un document à modèle sans `cree`
  est en préparation et garde son ancien `dernier.pdf` accessible depuis
  l'accueil.
  Un document libre se crée même sans `ordo/` ni `cache/`. La corbeille
  de l'interface déplace le dossier vers
  `corbeille/<identifiant>-<date>-<heure>/` : rien n'est effacé ; pour
  restaurer, remettre le dossier dans `documents/` sous son identifiant.
- Documents éditables : `donnees.editable(reglages)` dit où est le texte
  (`libre/` et `document.sil`/`document.pdf` pour un document libre, `livre/`
  et `livre.sil`/`livre.pdf` pour un document à modèle créé). Le dossier
  contient le source, les fichiers joints et `fonts/` (copie des polices jointes
  `.otf`/`.ttf`, de `<données>/polices/` et des polices embarquées, chaque nom
  de fichier présent dans les données ou joint l'emportant), et le PDF. Un fragment (chemin relatif
  sous le dossier du document, `partie=` sur `/doc`, `/etat`, `/pdf`,
  `/graver`, `/arreter`, `/suivi`) s'ouvre dans la même page, avec un fil
  d'Ariane dont le premier élément porte le titre du document et le dernier,
  sans lien, est le titre courant (le `h1` de la barre) ; quand la place manque,
  les niveaux intermédiaires se réduisent à un seul « … » (titre complet au
  survol) et le nom du document comme le titre courant restent lisibles, sur une
  seule ligne dès 1300 px. Le niveau a ses propres état, journal et
  aperçu dans `gravures/<chemin sous partes/ sans .sil>/` ;
  son empreinte couvre le fragment et ses propres fragments atteints ainsi que
  le préambule du maître (`inclusions.preamble`), sans dépendre du corps du
  maître : modifier un jour rend périmés les aperçus de ce jour, de ses
  ancêtres et du livre, pas ceux des jours voisins, et changer le profil ou
  un paquet du maître périme aussi les parties. Le titre d'un niveau est celui
  que son fichier déclare (premier `\sectio[…]` ou `\dies[…]` hors
  commentaires, accolades équilibrées ; un titre vide ou contenant une commande
  SILE est ignoré), sinon le commentaire de l'`\include` qui l'appelle, sinon
  le nom court du fichier (`inclusions.titre_niveau`, utilisé par l'arbre, le
  fil d'Ariane et le titre de page ; l'arbre réutilise le contenu déjà lu).
  L'empreinte couvre aussi le
  contenu des GABC cités par les `\cantus` des fichiers atteints, dans
  `donnees` (état, arbre) comme dans `grave.moon` (état de reprise et
  `texte_sha256`) : modifier un chant marque le jour, ses ancêtres et le livre
  en retard, ainsi que les autres jours qui citent le même GABC et leurs
  ancêtres, pas les jours qui ne le citent pas. Les empreintes enregistrées
  avant cette prise en compte ne
  correspondent plus : un aperçu existant est dit « en retard » une fois, ce
  qui est accepté. Un fragment de document libre
  se grave en une passe, comme le document libre. La page donne le source SILE
  (prérempli d'un modèle texte, GABC et LilyPond pour un libre), permet
  d'enregistrer (texte de 1 Mo au plus), d'envoyer et de supprimer des
  fichiers joints (noms en lettres, chiffres, `.`, `-`, `_`, sans point
  initial ni `..`, extensions connues de SILE, 16 Mo au plus ; noms réservés :
  `document.sil`, `document.pdf`, `livre.sil`, `livre.pdf` et tout fichier de
  la racine de `livre/` écrit par le générateur ou le lanceur), puis grave
  avec `sile` dans ce dossier pour un libre, et par `scriptorium.grave` sur
  `livre/livre.sil` pour un document à modèle créé (le texte n'est jamais
  réécrit par le générateur ; le livre créé n'a plus `occurrences.tsv`, et le
  remplacement d'un ancien `livre/` à la création transmet son cache `tmp-gabc`
  au nouveau). En cas d'échec, les erreurs les plus fréquentes sont dites en
  français, avec « Aller à la ligne N » quand SILE donne la ligne dans le
  source (marquée dans l'éditeur jusqu'à la gravure suivante) ; le message
  d'origine reste dans le journal. Au-dessus de l'éditeur, une barre d'une
  ligne insère titre, gras, italique, rouge, chant grégorien, musique, image
  jointe et saut de page. La saisie de « \ » (ou Ctrl+Espace) propose
  commandes, environnements, polices et fichiers joints ; pour un document à
  modèle, elle propose aussi `\sectio`, `\dies`, `\cantus` et `\versus` avec
  leurs options vues dans un `livre.sil`, et `\cantus{` propose les fichiers
  GABC joints.
  Le source s'édite dans CodeMirror 6 embarqué (`/editeur.js`, servi par
  l'exécutable, aucun accès réseau, sauf la récupération d’un chant
  GregoBase sur clic explicite) : numéros de lignes, historique, recherche
  et remplacement en français, appariement et fermeture des accolades, retrait
  visuel, sélections multiples, coloration SILE avec GABC, LilyPond et Lua,
  thème clair ou sombre. Ctrl+S enregistre sans quitter la page, Ctrl+Entrée
  enregistre et grave, un avertissement signale les modifications non
  enregistrées avant de quitter. Tab indente ; Échap puis Tab rend le focus au
  navigateur. Sans script, le formulaire et son `<textarea>` fonctionnent comme
  avant.
- Versions précédentes : avant qu'un enregistrement remplace un texte par un
  texte différent (`donnees.enregistrer_editable` pour le maître et les
  fragments, `donnees.enregistrer_gabc` pour un chant), l'ancien texte est
  conservé dans `<dossier éditable>/versions/<chemin relatif>/<horodatage
  UTC>.txt` (format `AAAAMMJJTHHMMSSZ`, trié). Texte identique : rien. Au plus
  une version par tranche de 5 minutes (sauf rétablissement, toujours gardé),
  et les 30 plus récentes par fichier ; une version manquée n'empêche jamais
  l'enregistrement. Le dossier `versions/` n'est ni gravé, ni listé dans
  « Fichiers joints » du plan, ni compté dans les empreintes, ni copié par
  « Dupliquer ». Le lien « Versions précédentes » est dans le bloc
  « Versions précédentes, aide » sous l'éditeur (pas dans
  la barre du haut). `GET /versions?nom=…&partie=…&fichier=…` liste les
  versions en français (« aujourd’hui à 14 h 32 », date complète sinon, de la
  plus récente à la plus ancienne) ; seul `version=<identifiant>` choisit une
  version (`id` n'est pas accepté) et montre son texte en lecture seule, avec
  au-dessus la légende et le bouton « Revenir à cette version » (sauf texte
  identique, où « Identique au texte actuel. » s'affiche sans bouton). Les
  lignes changées portent un fond coloré avec « Les lignes sur fond coloré
  diffèrent du texte actuel. » ; sans ligne nouvelle alors que le texte actuel
  diffère : « Cette version ne contient aucune ligne nouvelle ; le texte
  actuel en a seulement en plus. » ; diff par lignes simple côté serveur,
  borné en taille : au-delà, « Texte trop long pour montrer les différences. »
  et le texte seul. Le bouton (`POST /versions` avec `version=…`) enregistre
  par la fonction de l'éditeur avec conservation forcée du texte actuel, puis
  revient à l'éditeur avec le message « Version du … rétablie. ». Sans script.
  Mêmes contrôles que l'édition : boucle locale seulement (403),
  `Host`/`Origin`, `partie=` et `fichier=` validés par les fonctions
  existantes, identifiant de version validé par motif strict (jamais un
  chemin), tout texte affiché échappé par `pages.E`.
- Chants GABC : depuis un jour d'un document à modèle,
  `/doc?nom=…&partie=<niveau>&fichier=gabc/<x>.gabc`
  (partie facultative : l'aperçu est alors celui du maître) ouvre le GABC cité
  par un `\cantus` du niveau dans la même page (plan, éditeur, aperçu du
  niveau, Enregistrer, Enregistrer et graver, gravure automatique). Le fichier
  est refusé (400) s'il n'est pas cité, si son chemin n'est pas relatif en
  `.gabc` dans le dossier éditable ou s'il sort par un lien symbolique, et 404
  s'il manque ; mêmes contrôles d'accès que `/doc`. « Enregistrer et graver »
  grave le niveau, pas le chant. Le dernier élément du fil d'Ariane est le
  titre du chant (sans lien), le jour redevient un lien. L'éditeur colorie le
  GABC avec le mode des blocs de chant de `langage.js` et n'affiche pas la
  barre d'outils SILE ; le chant est enregistré tel quel (UTF-8, fins de ligne
  normalisées). Dans le plan, chaque pièce garde son lien vers sa ligne et
  porte à droite un crayon « Modifier ce chant » ; la pièce ouverte est
  marquée courante. Ctrl+clic (ou Cmd+clic) sur un chemin de `\cantus` dans
  l'éditeur d'un jour ouvre le chant, avec info-bulle. Une erreur de gravure
  dont `etat.fichier` désigne un GABC ouvre ce chant à la ligne. Quand le même
  GABC est cité par d'autres parties du livre, la page affiche sous l'éditeur
  « Ce chant figure aussi dans N autres jours : la correction y vaudra aussi. »
  (singulier pour un seul), compté avec le chargeur du livre. Le générateur
  actuel partage `gabc/<id>.gabc` pour toutes les occurrences d'un même
  identifiant : le suffixe `-<n>` n'est pas un autre emplacement et aucune
  ligne sur d'autres fichiers `-<n>` n'est affichée. Un champ d'identifiant et
  le bouton « Récupérer depuis GregoBase » (à côté du lien « Corriger sur
  GregoBase ») permettent, sur clic explicite seulement, de télécharger le GABC
  depuis GregoBase (`SCRIPTORIUM_GREGOBASE` remplace l'adresse pour les tests) :
  le texte reçu remplace le contenu de l'éditeur en une transaction annulable
  (Ctrl+Z), sans être enregistré, et l'identifiant est mémorisé dans
  `gregobase.json`. Le lien « Corriger sur GregoBase » copie la partition sans
  son en-tête (jusqu'à la ligne `%%` comprise) et ouvre
  `https://gregobase.net/chant/<id>/edit` ; il utilise l'identifiant connu
  (mémorisé, commentaire d'en-tête, ou nom `gabc/<id>.gabc`). Le bouton « ⟳
  Actualiser les GABC depuis GregoBase » (barre d'un document ou d'une partie,
  pas sur un GABC) compare les chants cités à l'export nocturne de GregoBase
  (`/downloads/gregobase.json.gz`, mis en cache dans
  `<données>/gregobase/gregobase.json.gz` pour 6 h ; > 60 Mo ou JSON inattendu =
  refus 502) : la page de préparation n'accède pas au réseau, « Comparer » lit
  l'export et n'affiche que les différences après normalisation (musique seule,
  casse/accents du premier mot, étoiles, tildes de tête de mot ignorés) ;
  l'application n'écrit que les fichiers cochés, membres de la liste recalculée
  et inchangés depuis la comparaison (empreinte), en conservant une version
  précédente. L'export date de la nuit précédente ; la récupération d'un seul
  chant donne l'état immédiat.
- Vue côte à côte (écran ≥ 60 rem) de la saisie et de l'aperçu PDF sur la page
  d'un document éditable (libre ou document à modèle créé) : moitié-moitié au
  départ, séparateur déplaçable à la souris et au clavier, double-clic pour
  rétablir la moitié (position mémorisée par `localStorage`), une seule barre
  d'actions en tête (« Enregistrer », « Enregistrer et graver »), boutons pour
  masquer ou agrandir l'aperçu ; sur écran étroit, panneaux empilés avec
  sélecteur « Saisie / Aperçu ». Quand le plan est ouvert, la largeur de la
  saisie reste un pourcentage de l'espace restant à droite du plan (50 % = saisie
  et aperçu égaux, plan ouvert ou fermé). L'aperçu PDF.js (`/apercu.js`,
  `/pdf.worker.js`,
  licence Apache-2.0 embarquée) défile en continu, ne dessine que les pages
  proches de la vue, se règle en pages et en zoom, suit `devicePixelRatio` et
  rend les liens internes cliquables. `GET /pdf` accepte `Range` (206, 416 si
  plage invalide) ; `GET /pdf?nom=…&apercu=1` sert la copie `dernier.pdf` du
  dernier PDF réussi, conservée pendant et après une gravure ou un échec, avec
  la mention « Aperçu de la gravure précédente ». Ouverture d'une partie sans
  `apercu=maitre` : PDF propre à jour affiché ; sinon, si la partie ne
  contient aucun `\include`, le navigateur lance une fois la gravure (POST
  `/graver`) et affiche en attendant le PDF propre périmé ou le PDF du maître
  placé au premier repère de la partie, puis bascule sur la partie à la fin ;
  une partie contenant des `\include` affiche le maître au premier repère sans
  lancement. Pas de lancement si une gravure est en cours, si le dernier échec
  porte sur la même empreinte (`texte_sha256`) ou si un fichier GABC est
  ouvert. Le choix « Livre entier » / « Document entier » est proposé dès qu'un
  PDF maître existe. À la fin d'une gravure,
  l'aperçu se recharge en gardant page, position et zoom. « Enregistrer »,
  « Enregistrer et graver » et Ctrl+Entrée agissent par `fetch` sans quitter
  la page ; l'état suit par `GET /etat?nom=…` (JSON), qui signale aussi
  `apercu_perime` quand le texte enregistré diffère de l'empreinte retenue au
  début de la gravure (`texte_sha256` dans `etat.json`) ; l'aperçu affiche
  alors « Aperçu antérieur à vos dernières modifications ». Pour un document
  éditable, la case « Graver automatiquement » (éteinte par défaut, mémorisée
  par document) enregistre et grave 1,5 s après la dernière frappe, en
  attendant la fin d'une gravure en cours sans jamais lancer deux gravures
  pour le même texte. Une demande de gravure manuelle pendant une gravure
  enregistre le texte et la relance une fois à la fin. Sans script,
  redirections et `/suivi` restent comme avant. La page d'un document à modèle
  créé ajoute dans le volet replié le bouton « Nouveau document à modèle avec
  les mêmes choix », qui crée un autre document en préparation avec les choix
  recopiés et un titre suivi de « (copie) ».
- Plan du document : sur la page d'un document qui a des `\include`, un
  panneau « Plan » à gauche de l'éditeur (bouton « Plan » dans la barre du
  haut, état et largeur mémorisés pour l'écran large, séparateur réglable à la
  souris et au clavier) montre l'arbre des niveaux : titres déclarés par
  leur fichier (`\sectio` ou `\dies`), sinon commentaires de `\include`, sinon
  nom court du fichier, ordre du document, fichiers
  manquants, cycles arrêtés, filtre sans accents ni casse (un niveau dont le
  titre correspond garde tous ses descendants ; un ancêtre gardé seulement
  pour un descendant ne montre que les branches retenues), rubrique repliée
  « Autres fichiers » (mêmes fichiers joints que `donnees.fichiers` : fichiers
  réguliers à la racine du dossier éditable, nom valide et extension reconnue,
  hors noms réservés au livre ; ni sous-dossiers ni extensions inconnues) et
  une marque d'aperçu par niveau (à jour, en retard,
  jamais gravé) rafraîchie sur `scriptorium-etat`. Déplier un niveau charge
  ses pièces (`\cantus`) et un clic ouvre le jour à la ligne voulue
  (`#ligne-N`), y compris par `hashchange` ou un second clic sur la même pièce
  sans recharger ni quitter la page ; le filtre ne déclenche aucune requête et
  un jour ne se déplie qu'au clic. Les liens sont de vrais `<a href>` ;
  Ctrl+clic (ou Cmd+clic) sur le chemin d'un `\include` ou d'un `\cantus` dans
  l'éditeur ouvre le niveau ou le chant, une info-bulle le signale. Sous 60 rem le plan est fermé à
  l'ouverture, se superpose, s'ouvre par le bouton « Plan », se ferme par
  Échap ou après un choix, et son état local ne modifie pas la préférence
  large ; `aria-pressed` suit l'état réel, y compris au changement de seuil.
  Le module est `web/src/arbre.js`, importé par `editeur.js` ; le séparateur
  de la saisie et celui du plan partagent `initialiserSeparateur`. Données JSON :
  `GET /arbre?nom=…` rend `{ arbre = nœud, autres = [fichiers joints de la racine] }`,
  chaque nœud `{ partie (absent pour le maître), titre, ligne, empreinte,
  jour, enfants = [...], apercu = "a-jour" | "en-retard" | "absent" }`, avec
  `manquant = true` pour un fragment absent ; `ligne` est la ligne de
  l'`\include` dans le fichier parent, `empreinte` le SHA-256 du fichier du
  nœud (celui du maître pour la racine) et `jour = true` pour un fichier de
  jour (`\dies`). `GET /arbre?nom=…&partie=<niveau>`
  rend la liste `[ { id, genre, titre, ligne, lignes, source } ]` des
  `\cantus` du fichier (`[]` s'il n'y en a pas) ; `lignes` est le nombre de
  lignes du bloc du chant. Mêmes contrôles d'accès et validation de
  `partie=` que `/doc`. Un document sans `\include` n'a ni panneau ni bouton.
  Chaque ligne du plan (niveaux et chants) porte un bouton « ⋯ » (visible au
  survol et au focus, toujours visible sur écran tactile, avec `aria-label`)
  qui ouvre un menu clavier (Entrée, flèches, Échap) : « Monter »,
  « Descendre », « Ajouter un jour après… » sur un jour,
  « Ajouter un jour… » à la fin d'un niveau qui contient des jours, et, pour
  un niveau, « Retirer du livre… », pour un chant, « Retirer du jour… ».
  Un jour porte aussi « Ajouter un chant… » (à la fin du jour) et un chant
  « Ajouter un chant après… » (après son bloc entier, versets et invocations
  compris). « Ajouter un jour » demande le titre dans une boîte de dialogue
  de la page, crée un fichier libre (nom `jour`, puis `jour-2`…) dans le
  dossier du jour voisin, sans jamais écraser un fichier existant, contenant
  `\dies[clavis=<nom libre>]{Titre}` (titre refusé s'il contient `\`, `{`,
  `}`, `%` ou un saut de ligne), l'inclut après le jour choisi ou après la
  dernière inclusion du niveau, puis ouvre le nouveau jour. Si l'écriture du
  parent échoue, le fichier de jour qui vient d'être créé est retiré.
  « Ajouter un chant » ouvre une fenêtre avec, d'abord, « Un chant à saisir »
  (titre, genre), puis une recherche serveur sur le titre des chants du cache
  (`GET /chants?nom=…&requete=…`, sans accents ni casse, `æ` = `ae`, genre
  affiché, 50 résultats au plus, réponse `{ disponibles, chants }`, 200 ms
  après la frappe). Les flèches parcourent les résultats, Entrée ajoute,
  Échap ferme. Sans cache du modèle, seule la saisie est proposée. L'ajout
  (`POST /plan` `operation=ajouter-chant`, `id` du cache ou `titre` et
  `genre_chant`, `ligne` facultative) écrit `gabc/<id>.gabc` seulement s'il
  manque (jamais écrasé, par `donnees.enregistrer_gabc` avec
  `sans_ecraser`, contenu brut de `gabc_cache.read_gabc`, corrections
  comprises), ajoute la ligne `\cantus{gabc/<id>.gabc}` avec le commentaire
  du générateur (`liturgie`, orthographe du profil), ou pour une saisie crée
  un GABC minimal valide (`name:…;`, `office-part:…;`, `%%`, `(c4) A(g) (::)`)
  et l'ouvre dans l'éditeur ; si l'écriture du parent échoue, le GABC créé
  par cet ajout est retiré. Le menu s'ouvre vers le haut quand la place manque
  dessous et reste dans la largeur du plan. Monter et descendre échangent la
  ligne entière d'un `\include` (commentaire compris) ou le bloc entier d'un
  `\cantus` avec le voisin de même nature dans le même fichier parent, les
  autres lignes restant intactes octet pour octet y compris leurs fins de
  ligne. Le bloc d'un chant comprend sa ligne et les suivantes jusqu'à la
  prochaine ligne structurante (`\cantus`, `\include`, `\dies`, `\sectio`,
  `\mensis`) ou la fin du fichier, sans les lignes vides finales ; retirer
  enlève la ligne ou le bloc entier du parent et laisse le fichier sur le
  disque. Une ligne qui porte deux éléments ou un autre texte que l'élément
  et son commentaire est refusée : « Cette ligne contient autre chose :
  modifiez-la dans le texte. ». La confirmation est une boîte de dialogue
  dans la page qui nomme l'élément, et ajoute « avec les versets qui le
  suivent » quand le bloc du chant a plus d'une ligne ; après le retrait, le
  message « … a été retiré. » porte un bouton « Annuler » qui remet le texte
  précédent. Le focus revient au bouton « ⋯ » de l'élément déplacé ou rétabli,
  et au bouton « Annuler » après un retrait. Toutes ces écritures passent par
  la route unique `POST /plan` (champs `operation` = `monter` | `descendre` |
  `retirer` | `annuler` | `ajouter-jour` | `ajouter-chant`, `genre` =
  `include` | `cantus`, `ligne`, `partie` du parent, `empreinte` de ce parent
  telle que la page la connaît, `source` pour annuler, `titre`, `genre_chant`
  et `id` pour les ajouts), puis par `donnees.enregistrer_editable` avec conservation
  forcée de la version précédente et sans normaliser les fins de ligne ; une
  empreinte différente répond 409 « Le texte a changé entre-temps :
  rechargez la page. ». Les lignes d'un commentaire ou d'un bloc de
  commentaire ne sont jamais touchées (liste issue de `inclusions.moon`). Si
  le fichier touché est ouvert dans l'éditeur avec des modifications non
  enregistrées, l'action demande de l'enregistrer d'abord ; sinon l'éditeur
  affiche le nouveau texte. Pendant une gravure, l'écriture se comporte comme
  un enregistrement ordinaire.
  Un jour sans contenu (`inclusions.jour_sans_contenu`, `\dies` sans `\cantus`,
  `\include`, `\versus` ni autre contenu sous son titre) n'est pas gravé :
  `gravure.lancer` et la commande `grave` répondent un message clair, en
  nommant les jours vides pour le document entier. Après l'ajout d'un jour,
  l'adresse du nouveau jour porte `ajouter-chant=1`, retiré par
  `history.replaceState`, et la fenêtre « Ajouter un chant » s'ouvre.
- Répartition en parties : `POST /repartir` (champs `partie`, `empreinte`
  du fichier ouvert) découpe le texte existant du maître ou d'un fragment en
  fichiers plus petits, sous le verrou de gravure du document. Le module pur
  `lua/scriptorium/repartir.lua` reçoit le texte et une table de niveaux
  (commandes de titre dans l'ordre hiérarchique, avec l'option qui donne le
  nom : `part`, `chapter`, `section`, `subsection`, puis `sectio`/`id`,
  `mensis`, `dies`/`clavis` du modèle de document externe désigné par un
  chemin) ; il ne connaît ni le nom du document, ni son type, ni son profil. Il
  ne coupe qu'au corps du document, à profondeur d'accolades nulle, hors
  environnement ouvert, commentaire (ligne ou bloc) et bloc brut ; le préambule,
  `\begin{document}` et `\end{document}`
  restent dans le fichier d'origine. Le nom d'un fichier vient de l'option, sinon
  du titre normalisé, rendu unique dans son dossier. Pour un document à modèle,
  l'appelant fournit un regroupement facultatif (clé du jour -> titre de
  période) calculé depuis `ordo/periodes.lua`, sans commande dans le texte ;
  une clé inconnue reste directement sous sa section. Avant toute écriture, la
  recomposition récursive des `\include` doit redonner exactement les lignes non
  vides de l'original, sauf les lignes de commentaire ajoutées pour les groupes
  virtuels ;
  sinon la répartition est abandonnée avec un message clair. Les nouveaux
  fichiers sont préparés dans un dossier temporaire puis déplacés ; le fichier
  d'origine est enregistré en dernier (`enregistrer_editable`, version précédente
  gardée, empreinte du maître recalculée) ; en cas d'échec, les fichiers déjà
  déplacés et les dossiers créés sont retirés. Les copies du programme dans le
  dossier du document (`packages/`, `grave`, `vendor/`) sont remises à jour par
  `scriptorium.depot` quand elles existent : la gravure par Scriptorium lit le
  Lua de l'exécutable, mais le lanceur autonome `grave` du dossier lit ces
  copies.
- Aperçu d'une partition (`.gabc` ou `.ly`) : la cible d'aperçu est le fichier
  cité (`fichier`/`partie`), gravé seul dans une enveloppe SILE réutilisant le
  préambule du maître (`inclusions.preamble`) et la commande de citation trouvée
  dans le document (`inclusions.trouver_commande_partition`, parcours du maître
  et des inclusions). L'empreinte d'une partition inclut le préambule, le
  contenu du fichier (et les `\include` LilyPond locaux normalisés), et la
  commande de citation. Les sorties vont sous `gravures/<chemin>.gabc/` ou
  `gravures/<chemin>.ly/` (l'extension est gardée pour éviter les collisions ;
  les `.sil` gardent le chemin historique). `POST /partition` crée un fichier
  modèle (nom tiré du titre) et insère la commande de citation dans le source,
  sans écrire avant `\begin{document}` ni après `\end{document}` ; en cas
  d'échec d'enregistrement du source, le fichier créé est retiré.
- Guide d'aide : `GET /aide` (sommaire), `GET /aide?page=<id>` (pages
  `premier`, `ecrire`, `gregorien`, `partition`, `modele-document`, `ranger`,
  `problemes`, `lexique`), page inconnue 404 avec lien vers le sommaire, et
  `GET /aide/<nom>` pour les images de `web/aide/` contre une liste blanche
  dans `lua/scriptorium/web/aide.moon` (aucun chemin libre). Le guide est en
  lecture seule, sans script, sans donnée de l'utilisateur, et reste accessible
  hors de la boucle locale. Le contenu est dans `lua/scriptorium/web/aide.moon`
  et `lua/scriptorium/web/aide/<page>.moon` ; les exemples de source sont dans la
  table unique `lua/scriptorium/web/aide/exemples.moon`, lue par les pages, le
  test web et `scripts/captures-aide.py`, qui refait captures (dont `plan.webp`
  et `chant.webp`) et exemples gravés.
- Sécurité : un document SILE peut exécuter du Lua (`\script`, `\use`) avec
  les droits de l'utilisateur. Aussi tout ce qui concerne un document éditable
  (document libre, ou document à modèle créé : création, enregistrement,
  fichiers joints, gravure, page et PDF) est refusé (403) si le serveur n'écoute
  pas uniquement sur la boucle locale ; l'accueil l'indique comme pour un
  document libre et la préparation reste permise.
- Contenu : des sections entières, des périodes du temporal (avec des sections
  jointes, par défaut Kyriale et tons du Gloria Patri) ou des jours choisis ;
  les pièces d'un jour se décochent (au moins une reste). Un renvoi vers une
  pièce écartée disparaît : la pièce est gravée là où on la demande. Ces choix
  servent à la création du document ; ensuite le texte de `livre/livre.sil`
  s'édite directement. Dupliquer un document à modèle créé copie `livre/` (texte
  modifié et chants compris) sans PDF, journal ni `tmp-gabc`.
- Mise en page : profil de départ, format, marges, corps du texte (titres et
  index en proportion), taille de la notation. Ce qui change va dans un profil
  dérivé ; titre courant et folio suivent le format et les marges. Les valeurs
  sont bornées, mais toute combinaison n'a pas été essayée : une gravure peut
  échouer aux contrôles de Scriptorium (le message est affiché). La grandeur et
  la mise en page se fixent à la création.
- Jusqu'à trois gravures à la fois (`--gravures=N`, entier ≥ 1, 3 par défaut) :
  N verrous fcntl `<données>/documents/.verrou-1…N` bornent le nombre de
  processus de gravure ; au-delà, une demande reçoit 409 « Trois gravures sont
  déjà en cours : attendez qu'elles finissent ou arrêtez-les, puis recommencez. »
  (message adapté à N). Plusieurs fragments d'un même document et le maître
  peuvent tourner en parallèle : chaque gravure tient un verrou partagé sur
  `<document>/.verrou` (les modifications prennent ce même verrou en écriture,
  ce qui les exclut de toutes les gravures du document), son propre verrou
  `<cible>/.verrou-gravure` et son fichier « arreter » dans son dossier d'état
  (`etat.json`, `gravure.log`) ; `M.etat` y détecte une gravure interrompue.
  Les verrous sont pris par le processus détaché avant `execve` ; sous Windows,
  quand le parent est déjà mort (double fork), l'ancien processus reste attardé
  après `execve` jusqu'à la fin du nouveau et garderait ses descripteurs
  ouverts : le lanceur ferme donc les verrous juste avant `execve` et le
  processus de gravure les reprend (entre les deux, une autre gravure peut
  prendre la place). `SCRIPTORIUM_GRAVURES=N` est transmis au processus de
  gravure.
  `M.preparer_polices` réécrit chaque police de `fonts/` par remplacement
  atomique et sans effacement, et les enveloppes `.partie-<pid>.sil` portent le
  pid du fils de chaque gravure. Le cache `tmp-gabc` reste partagé entre
  gravures d'un même document : sile-gabc y écrit ses manifestes sans
  atomicité, si bien qu'un cache encore froid peut perdre des entrées ou
  produire une pagination instable ; risque accepté, les
  SVG/PDF de systèmes n'étant pas corrompus. `/arreter` ne stoppe que la gravure
  de la cible suivie ; `/quitter` arrête toutes les gravures de tous les
  documents et sa confirmation liste les documents concernés. Une demande
  manuelle pour une
  cible déjà en cours enregistre le texte et la relance une fois cette gravure
  finie ; chaque gravure s'arrête sur demande ou avec le serveur, est dite
  arrêtée ou interrompue, et se relance.
- Accès : boucle locale seulement par défaut, en-têtes `Host` et `Origin`
  vérifiés. Pas de mot de passe : `--adresse` ouvre l'interface au réseau.
  Aucun accès réseau sortant, sauf la récupération d’un chant GregoBase ou de
  son export sur clic explicite.
- Présentation : un seul jeu de variables CSS dans le `:root` du style commun
  de `lua/scriptorium/web/pages.lua` (couleurs en `light-dark()`,
  `color-scheme: light dark`, polices système, rayons, espacements, ombres) ;
  `styles.lua`, `aide.lua` et les thèmes injectés par `web/src/editeur.js` les
  réutilisent. Aucune ressource externe.
- À l'arrêt par `SIGTERM` ou `SIGHUP`, redbean signale tout son groupe de
  processus : un script qui lance le serveur doit lui donner le sien
  (`setsid`, ou `set -m` en bash).

## Suivi git

Le suivi git (interface web, documents libres) est porté par `lua/scriptorium/web/suivi.moon` (logique), `lua/scriptorium/web/pages_suivi.moon` (HTML), `lua/scriptorium/web/routes/suivi.moon` (routes `/suivi/...`, boucle locale, POST pour toute écriture/réseau), `lua/scriptorium/web/forges.moon` et `lua/scriptorium-web-forge.moon` (création du dépôt partagé) et `lua/scriptorium/depot_git.moon` (git portable, sans shell).

- Récupération d’un dépôt (`cloner`) et démarrage du suivi d’un document existant (`initialiser`) ; réglages dans `reglages.json` (`depot.source`, `adresse`, `confirmer`/`a_confirmer`, `adresse_fourche`).
- Versions : état, différences, enregistrement (`valider`), historique, annulation (`revenir`) et retour (`reculer`). Les opérations qui changent les fichiers passent par `gravure.exclusivement` (refus 409 pendant une gravure) et mettent à jour l’empreinte.
- Échanges : `recevoir` fait un `fetch` origin (puis de la copie personnelle si réglée, avec son jeton ; un échec de la copie n’empêche pas les nouveautés d’origin), puis fusionne la branche de travail de la copie, la branche de travail d’origin et la branche principale d’origin. Refus avant tout si modifications non enregistrées ; en cas de conflit la fusion est annulée (les fusions déjà réussies sont conservées, empreinte/confirmation mises à jour, et la page le dit). `envoyer` pousse la branche de travail seulement (jamais la principale, jamais de force) vers `origin` ou la `fourche` ; lien de proposition (`lien_demande`, https/http seulement). Un refus d’accès demande d’abord le jeton (ou le redemande) puis propose la copie personnelle.
- Jeton : gardé en mémoire partagée (`lua/scriptorium/web/jetons.moon`, `unix.mapshared` créé au démarrage, clé = origine schéma/hôte/port, taille bornée, verrou atomique cmpxchg avec reprise stale) ; jamais sur disque/URL/journal/page/argument/message ; redemandé si `mapshared` absent ou refus d’accès (jeton oublié). Si l’origine et la copie personnelle ont la même origine (même schéma, hôte et port), le jeton saisi pour l’une sert pour l’autre.
- Branches manuelles : routes `branche-creer`, `branche-changer`, `branche-supprimer-confirmer`, `branche-supprimer` et `comparer` (GET). La création bascule sur la nouvelle branche et emporte les modifications en cours ; le passage exige un arbre propre (refus 409 sinon) ; la suppression exige la confirmation par l’identifiant de version (`tete`) et refuse la branche courante et la principale ; la comparaison valide deux branches locales. La branche principale est déterminée par `origin/HEAD`, puis par la clé locale `scriptorium.principale` si une branche locale de ce nom existe, puis par `main`, puis par `master` : elle n’est ni modifiable (enregistrement, envoi, annulation, retour refusés) ni supprimable. Le nombre de versions propres à une branche est annoncé avant suppression (zéro si déjà envoyées ou présentes ailleurs).
- Création du suivi local (`suivre`) : la clé locale `scriptorium.principale` est posée par `depot_git.initialiser(git, dossier, { branche = principale })` (`git init -b <principale>`, exclusions par défaut, puis `git config --local scriptorium.principale <branche>` ; défaut `main`) et lue par `depot_git.principale_locale`. L’ordre de choix de la principale dans `depot_git.branches` est : `refs/remotes/origin/HEAD` (`branche_defaut_connue`), à défaut la clé locale si une branche locale de ce nom existe, puis `main`, puis `master`. `suivi.suivre(racine, nom, opts)` valide d’abord la principale (`suivi.valider_principale` : vide = `main`, espaces rognés, refus du préfixe `scriptorium/` et des noms invalides, 400), choisit l’auteur (fourni, alors mémorisé dans `scriptorium-auteur.json` en mode 0600, sinon l’auteur mémorisé ou le défaut), puis travaille sous `gravure.exclusivement`. Si `.git` existe déjà : exclusions, branche de travail assurée si `HEAD` existe, réglages `depot` écrits, aucune nouvelle version. Sinon : le drapeau `nous_avons_initialise` est posé avant `initialiser`, puis exclusions du document, une version « Première version » de tous les fichiers de l’état s’il y en a, branche de travail assurée et réglages. Nettoyage : si le bloc protégé échoue après ce drapeau, `libre/.git` est supprimé en `pcall` avant de relancer l’erreur ; un dépôt préexistant n’est jamais effacé. `POST /documents` (case `suivre=1`) valide la principale avant de créer le document, puis appelle `suivre` en `pcall` pour un modèle libre : en échec le document créé est conservé et une page 200 le dit ; `POST /suivi/commencer` valide, appelle `suivre` et redirige vers `/suivi/git?nom=…`. Rien de ce parcours ne contacte un distant.
- Lanceur de forge (`lua/scriptorium-web-forge.moon`) : `forges.appeler` lance l’exécutable en fils (`-i -- /zip/.lua/scriptorium-web-forge.lua`) avec un environnement construit depuis celui du serveur, sans l’ancienne valeur, plus `SCRIPTORIUM_FORGE_REQUETE=<JSON {adresse, methode, entetes, corps}>`. Le fils décode cette variable d’environnement (`os.getenv`), fait `Fetch(adresse, { method, body, headers, followredirect = false })` et imprime le code HTTP en première ligne puis le corps (ou `0` et un message en échec). Aucune redirection n’est suivie : le serveur web tourne sans TLS, la requête part donc dans ce fils (comme le téléchargeur GregoBase), pour ne jamais envoyer le jeton dans une redirection ; `forges.creer` classe un 3xx en erreur `reseau` non suivie.
- Forges (`forges.creer`) : trois types, `github` (défaut `https://github.com`, libellé « GitHub »), `gitlab` (`https://gitlab.com`), `gitea` (`https://codeberg.org`, libellé « Forgejo ou Gitea (Codeberg…) »). Un site vide prend le défaut ; sinon il est validé (`https://hôte[:port]`, sans chemin, identifiants ni `?`/`#` ; `http` seulement en `127.0.0.1`/`localhost`). Le nom du dépôt est validé (100 caractères au plus, commence par une lettre ou un chiffre, puis lettres, chiffres, points, tirets et traits bas, sans suffixe `.git`) et le dépôt est privé par défaut. GitHub : `POST https://api.github.com/user/repos` si l’hôte est `github.com` sans port, sinon `POST <site>/api/v3/user/repos`, en-têtes `Authorization: Bearer …`, `Accept: application/vnd.github+json`, `X-GitHub-Api-Version: 2022-11-28`, corps `{ name, private, auto_init = false }`. Gitea : `POST <site>/api/v1/user/repos`, `Authorization: token …`, même corps. GitLab : `POST <site>/api/v4/projects`, en-tête `PRIVATE-TOKEN`, corps `{ name, path = name, visibility = "private"|"public", initialize_with_readme = false }`. Seul un 201 réussit : l’adresse de clonage rendue (`clone_url`, ou `http_url_to_repo` pour GitLab) est validée et son origine (`jetons.origine` : schéma, hôte, port) doit être celle du site, sinon refus ; l’adresse de page n’est gardée que si son origine est aussi celle du site. Erreurs classées : 401 `acces` (« Le jeton a été refusé par le site. »), 403 `droits` (GitHub : jeton classique « repo » ou granularité fine « Administration » et « Contents » en écriture ; GitLab : « api » et « write_repository » ; Gitea : droits de création de dépôt), nom pris ou invalide (`nom` : GitHub 422, Gitea 409/422, GitLab 400 « has already been taken »), quota Gitea 413 `refuse`, 404/405 `adresse`, 5xx et échec réseau `reseau` (avec « Vérifiez sur le site si le dépôt n’a pas été créé quand même. »), reste `refuse` avec le code.
- Publication (`depot_git.publier`) : exige les noms de principale et de travail et l’URL du distant déjà réglé. Elle liste le distant (`ls-remote --heads`) : aucune branche distante → pousse la principale une fois, avec l’exception `meme_principale = true` au refus d’envoi direct de la principale dans `pousser` ; principale distante au même commit que la principale locale → reprise, sans repousser la principale ; sinon (principale distante absente ou commit différent, dépôt déjà non vide) → cause `occupe` (« Ce dépôt contient déjà des versions… »), sans rien pousser. Puis elle pousse la branche de travail et pose `refs/remotes/<distant>/HEAD` sur la principale. `pousser` fait `push --set-upstream <distant> <branche>:<branche>` : jamais de force. L’emballage `suivi.publier` refuse une copie personnelle (409) et l’absence de `HEAD` (409), prend pour principale `brs.defaut`, à défaut la clé locale, à défaut `main`, assure une branche de travail si la courante est la principale, règle `origin` et retient ou oublie le jeton selon `retenir`. `suivi.creer_distant` refuse une origine déjà réglée ou l’absence de `HEAD` (409), crée le dépôt par `forges`, retient le jeton sur la nouvelle adresse si demandé, règle l’origine en `pcall` (échec : `origine_non_reglee = true` avec l’adresse rendue, bouton « Relier ce dépôt »), puis publie en `pcall` (échec : `publie = false` et `erreur_publication`, formulaire « Publier le document » reproposé ; succès : `publie = true` avec principale et travail).
- Routes et codes : `POST /suivi/creer-distant?nom=…` (`type`, `site`, `nom_depot`, `visibilite` `prive`/`public` — autre valeur refusée en 400 avant l’appel —, `utilisateur`, `jeton`, `retenir`) et `POST /suivi/publier?nom=…` (`jeton`, `utilisateur`, `retenir`) appellent tous deux `acces.exiger_libre()` (403 hors boucle locale), comme les autres écritures POST du suivi. Leurs erreurs passent par `rendre_erreur()` de `routes/suivi.moon` : code `err.code` si c’est un nombre, sinon 403 pour les causes `acces`/`droits`, 409 pour `nom`/`occupe`, 502 pour `reseau`, 400 sinon, avec le message de l’erreur. En succès les deux rendent `page_publication` en 200 (pas de redirection) ; un `acces` de `publier` rend plutôt `page_acces_origine` en 403 avec un formulaire visant `/suivi/publier` (bouton « Publier le document »). Sur la page Suivi, le formulaire « Publier le document » n’apparaît que si une origine est réglée, qu’aucune référence `refs/remotes/origin/*` n’existe localement (`suivi.infos_echange`) et qu’il n’y a pas de copie personnelle ; « J’ai déjà un dépôt » (bouton « Enregistrer l’adresse ») et « Relier ce dépôt » passent par le `POST /suivi/origine` existant, qui redirige vers `/suivi/git?nom=…`.
- Nouveaux essais : `tests/suivi-creer.sh scriptorium.com [DOSSIER_GIT]` et `tests/suivi-publier.sh scriptorium.com [DOSSIER_GIT]` (même dossier git optionnel que `suivi-branches.sh`). `suivi-creer` couvre la création avec la case (un commit « Première version », arbre propre, branche de travail `scriptorium/…`), une principale personnalisée (enregistrement sur la principale refusé en 409), l’absence de `.git` sans la case, une principale invalide en création (400, aucun document) et au `commencer` (400, aucun `.git` laissé), le `commencer` sur un document existant et sur un dépôt déjà validé (nombre de commits inchangé), et l’auteur du journal. `suivi-publier` lance la fausse forge ci-dessous (Python et un `git-http-backend` cherché via `GIT_HTTP_BACKEND`, `git --exec-path` ou les chemins usuels) et couvre les trois forges en création puis publication (200, deux branches distantes aux commits locaux, corps JSON privé et sans auto-initialisation, `origin/HEAD`), une principale personnalisée, un corps public, une visibilité invalide (400, journal inchangé pour ce cas), un nom pris (409), de mauvais jetons (403) et un jeton vide (400), une adresse d’un autre site (400) et une redirection non suivie (502), un mauvais type de site (400), une origine déjà réglée (409), un dépôt nu vide collé manuellement (mauvais jeton 403 visant la publication, puis bon jeton 200), un dépôt distant non vide d’une autre histoire (409, références inchangées), une reprise où seule la principale est déjà au même commit, un envoi ordinaire après publication, la page Suivi avant et après (l’action `creer-distant` avant, ni elle ni `publier` après), et l’absence du jeton dans les données, le journal du serveur, les réponses gardées et le journal de la forge.
- Fausse forge (`tests/forge-fausse.py GIT_HTTP_BACKEND RACINE FICHIER_PORT [FICHIER_JOURNAL]`) : serveur Python d’essai (jeton lu dans `FORGE_JETON`) qui sert les chemins `.git` par le vrai `git-http-backend` après contrôle de l’en-tête `Authorization: Basic`, et les trois API (`/api/v3/user/repos`, `/api/v1/user/repos`, `/api/v4/projects`) avec leurs en-têtes attendus. Les noms spéciaux forcent les cas : `absent` (404), `pris` (erreur propre à chaque forge), `ailleurs` (201 vers `other.example.com`), `redirige` (302 vers `/other`) ; sinon il crée un dépôt nu (`git init --bare`, `http.receivepack = true`) et rend ses adresses de clonage et de page sur son propre port. Il journalise méthode, chemin et corps des POST d’API tels quels (et le `GET /other`), jamais les en-têtes : un jeton glissé dans le corps JSON serait donc visible par le dernier contrôle de `suivi-publier.sh`.

> **Avertissement.** redbean rouvre son fichier en lecture-écriture s’il est remplacé pendant qu’il tourne, d’où « Text file busy » : arrêter les serveurs avant de remplacer l’exécutable.

## LilyPond

Le paquet [sile-lilypond](https://github.com/jperon/sile-lilypond) est embarqué :
`\use[module=packages.lilypond]`, puis `sile document.sil`. Écrire un bloc
`\begin[type=lilypond]{raw}` … `\end{raw}` : dans `\begin{lilypond}`, SILE lit
les accolades et `\relative` se perd sans message. LilyPond reste un
programme externe facultatif, cherché dans le `PATH`. La conversion des autres
formats (ABC, MEI, MusicXML, MXL, MIDI, MuseScore) et la gravure de secours
sont faites par l'exécutable lui-même : [scoretk](https://github.com/jperon/scoretk)
y est lié, aucun programme `scoretk` n'est nécessaire.

- Un `converter` nommé autrement que `scoretk` (chemin, autre nom, ou
  `lilypond` pour `abc2ly`, `musicxml2ly`, `midi2ly`) reste un programme
  externe. `converter=scoretk` désigne la bibliothèque, même si un `scoretk`
  est dans le `PATH`.
- La bibliothèque fait ce que fait « `scoretk` SOURCE `--from` F `--to ly -o`
  SORTIE », seul appel de conversion du paquet : mêmes sorties, messages et
  codes ; tout autre appel est refusé en le citant. Elle sait aussi graver
  (`scoretk.graver`). Une entrée à l'imbrication démesurée arrête le processus
  (débordement de pile, comme dans le programme).
- Quand `lilypond` est introuvable dans le `PATH`, la gravure est faite par
  scoretk : un avertissement unique le dit (`scriptorium.com : LilyPond
  introuvable, les partitions sont gravées par scoretk VERSION`), puis chaque
  partition est gravée en SVG vectoriels (textes en contours) convertis en PDF
  par le lecteur SVG de SILE. Un programme `lilypond` présent n'est pas
  concerné. Les PDF produits par scoretk ne sont jamais mis en cache (`PREFIXE.files`
  n'est pas écrit) ; les PDF de LilyPond déjà en cache restent réutilisés.
- Le repli lit la taille de portée `#(set-global-staff-size N)` ; scoretk lit
  lui-même `line-width`, `indent`, `ragged-right` et `ragged-last` dans
  `\paper` et `\layout`. En `fullpage`, il suit aussi `paper-width`,
  `paper-height`, les marges (`*-margin`) et `#(set-paper-size …)`, avec un PDF
  par page. Les systèmes sont justifiés comme ceux de LilyPond ; `ragged-right`
  laisse tous les systèmes à leur largeur naturelle, et un système unique la
  garde par défaut. Le cadre de titre, aux tailles de LilyPond, est un SVG de
  la largeur de la ligne (titre centré, compositeur au bord droit) dont la
  hauteur est serrée sur l'encre. Ce que scoretk ne suit pas quand le paquet le demande
  est signalé sur stderr (`system-count`, `noclef`, `notimesig`,
  `nostaffsymbol`, `notiming`, `fixbrackets`, polices de texte `pass-fonts` et
  familles `rmfamily`/`sffamily`/`ttfamily`, numéros de page), ainsi que les
  éléments lus mais non gravés.
- Partition refusée par scoretk : la commande échoue, avec le message de
  scoretk suivi de « installer LilyPond pour la graver » ; le paquet s'arrête,
  ou avertit et omet la partition avec `showfailed=true`. Aucun PDF tronqué
  n'est laissé.
- Programme externe absent (`lilypond` mis à part, ou convertisseur) alors
  qu'il faudrait le lancer : arrêt, message qui le nomme, code 1, pas de PDF
  tronqué. `lilypond --version` absent échoue silencieusement. Des partitions
  déjà dans `tmp-ly/` ne demandent rien (sauf avec `pass-fonts`). Code LilyPond
  fautif : arrêt du paquet, sauf `showfailed=true`, qui avertit et omet la
  partition.
- LilyPond prend ses polices de texte dans la configuration fontconfig de
  l'hôte, à laquelle la cale ajoute `fonts/` (ou `--fonts`) du document. Sans
  police nommée, le texte des partitions **dépend donc de l'hôte** ; une police
  nommée doit être dans `fonts/`, et une police de même famille installée sur
  l'hôte peut lui être préférée. Le repli scoretk, lui, dessine les textes avec
  sa police embarquée.
- `grave` est fait pour les documents basés sur un modèle de document externe
  désigné par un chemin : sans ce paquet, il n'y a pas de `livre.aux` et il
  finit par « pas de point fixe » (code 1). Utiliser `sile`.

## Contenu

- Natif (`cosmo/`) : `lpeg`, `lfs`, `lua-utf8`, `lxp`, `zlib`,
  `justenoughharfbuzz`, `justenoughlibtexpdf`, `fontmetrics`, `svg`, `scoretk`
  (`scoretk.convertir(octets, de, vers [, nom])`, bibliothèque Rust de
  `cosmo/scoretk/`).
- Lua (dérivation `contenu`, ajoutée au zip à dates fixes) : SILE 0.15.13 et sa
  fermeture Lua, sile-gabc et gabc-engine, sile-lilypond, l'application
  Scriptorium (namespace Lua `lua/scriptorium`), les licences
  (`/zip/LICENCES`) ; les polices des documents dans `/zip/sile/polices/`
  (Linux Libertine O et EB Garamond) ; aucune donnée.
- `lua/` : ce qui remplace le binaire Rust et les modules absents
  (`justenoughicu`, `justenoughfontconfig`, `rusile`, `bit`, cales Lua 5.4).

Git est embarqué dans `/zip/git` (`git`, `git-remote-http` et
`share/ca-bundle.crt`, sans `git-remote-https`) pour le module
`scriptorium.depot_git` : au premier usage, ses programmes sont copiés
dans le dossier des outils (`git-2.98.0/`, avec `git-home/`),
`git-remote-https` y venant d'une copie de `git-remote-http`. C'est un
programme séparé sous GPL version 2, lancé comme sous-processus et non
lié à Scriptorium ; ses licences et `SOURCES.txt` (version et adresses
des sources de git, curl, mbedtls et zlib) sont dans
`/zip/LICENCES/git/`. Tests : `tests/git.sh` sur la dérivation portable
et `tests/depot-git.sh`, qui essaie le git embarqué quand `DOSSIER_GIT`
est omis (vérification `depot-git` du flake).

Les révisions de sile-gabc, sile-lilypond et scoretk sont fixées dans
`flake.nix` ; pour en essayer d'autres : `--override-input <entrée> …`. Une
gravure se sert toujours de la version embarquée, même si le dossier du document
en contient une autre : après chaque correctif de sile-gabc, mettre à jour sa
`rev` dans `flake.nix`, puis `nix flake lock`. Le
modèle de document n'est plus une entrée du flake : il est désigné à l'exécution
par `--modele` ou `scriptorium.json`.

## Construire

```sh
nix build --cores 2 -j1      # produit result/bin/scriptorium.com
```

Toutes les sources viennent de `flake.lock` ou d'un téléchargement à somme
fixe. La première construction compile redbean (dérivation `arbre`) ; ensuite,
modifier `cosmo/` ou `scripts/bibliotheques.sh` ne la recompile pas.
Architecture : construction sur x86_64-linux, exécutable universel x86_64
et aarch64 réuni par apelink.

## Tester

```sh
moonc -o /tmp/natif.lua tests/natif.moon
nix develop --command result/bin/scriptorium.com -i /tmp/natif.lua
```

Le test charge les dix modules, convertit avec scoretk, mesure « Glória » avec une police OpenType CFF
(Libertinus Serif) et une TrueType (DejaVu Serif), puis écrit
`build/natif.pdf`. Hors de `nix develop` :
`moonc -o /tmp/natif.lua tests/natif.moon && scriptorium.com -i /tmp/natif.lua police.otf police.ttf [sortie.pdf]`.

Les documents minuscules de `tests/document` (une passe complète) et
`tests/grave` (boucle, contrôles, erreurs, `--async`) :

```sh
nix build .#checks.x86_64-linux.document .#checks.x86_64-linux.grave --cores 2 -j1
```

L'écriture d'un document depuis les fixtures neutres du modèle
(`tests/fixtures/modele`), les erreurs de manifeste et de données, la priorité
de `--donnees`, puis une passe SILE et la boucle `grave` sur le résultat :

```sh
nix build .#checks.x86_64-linux.document-ecrire --cores 2 -j1
```

Le module scoretk contre le programme des mêmes sources (construit pour les
seules vérifications), sur le corpus de scoretk, et sile-lilypond :

```sh
nix build .#checks.x86_64-linux.scoretk .#checks.x86_64-linux.lilypond --cores 2 -j1
```

La même chose, pour le test natif, dans le bac à sable de Nix, avec contrôle du PDF :

```sh
nix build .#checks.x86_64-linux.natif --cores 2 -j1
```

Le test de fumée minimal `tests/web-fumee.sh` utilise les fixtures neutres et
reste manuel : il dépend de `git` et `curl` hors du bac à sable Nix.

```sh
bash tests/web-fumee.sh result/bin/scriptorium.com
```

Le test de l'interface web (`tests/web.sh`) : pages du guide d'aide, liens et
images, refus, gravures, exemples de source du guide (`aide/exemples.lua`)
gravés sans avertissement. Il prend un modèle de document complet (son paquet
SILE, son générateur et ses données) ; les fixtures neutres de
`tests/fixtures` ne suffisent pas (un seul jour d'ordo, aucune pièce, pas les
polices du modèle), il n'est donc pas une vérification du flake :

```sh
bash tests/web.sh result/bin/scriptorium.com CHEMIN_DU_MODELE \
  LIBERTINE EB_GARAMOND
```

Le test des gravures simultanées (`tests/parallele.sh`), avec le même jeu
d'arguments que `tests/web.sh` : fragments et maître d'un même document en
parallèle, trois documents, refus à la quatrième gravure, arrêt ciblé,
`/quitter` et `--gravures=N` :

```sh
bash tests/parallele.sh result/bin/scriptorium.com CHEMIN_DU_MODELE \
  LIBERTINE EB_GARAMOND
```

## Itérer

```sh
nix develop --command scripts/construire.sh   # produit build/scriptorium.com
```

Le script compile dans `externe/cosmopolitan` (ignoré par git, copié de l'arbre
compilé par Nix s'il manque). `JOBS` règle le nombre de compilations (2 par
défaut).

## Différences avec le SILE de nixpkgs

Sur le document de référence (Avent 1, 9 pages, profil lutrin) : mêmes
positions (`pages.tsv`, `tournes.tsv`, `pieces-pages.tsv`, `livre.aux`,
`retournements.tsv`), mêmes images à 100 ppp, même texte extrait.

- Comparé à un SILE sous LuaJIT sur l'Avent (37 pages) : seules différences,
  trois lignes de `livre.aux` où `references[…].page` est un nombre et non une
  chaîne (`page = 30` / `page = "30"`), car le modèle de document externe
  l'écrit par `%q` sans `tostring` (`sorties.lua:75`).
- Le `Producer` du PDF porte « (Lua 5.4) » suivi du nom du modèle de document
  externe entre crochets.
- Les noms du cache `tmp-gabc` diffèrent (les SVG sont identiques) : Lua 5.4
  écrit un flottant entier `1.0` et LuaJIT `1`, dans la clé de cache
  (`packages/gabc/gabc_util.lua:86`). Les deux ne partagent donc pas leur cache.
- zlib : celui de l'arbre cosmopolitan ; la taille du PDF diffère de quelques
  dizaines d'octets (elle varie aussi d'une passe à l'autre).
- freetype n'est pas compilé : aucun des modules fournis ne l'appelle.

## Licence

scoretk est sous GPL-3.0-only : l'exécutable distribué, qui le contient, est
donc sous **GPL v3**. Les licences de tout ce qui est embarqué sont dans
`/zip/LICENCES` (`scoretk/`, `crates/` pour Rust et ses bibliothèques).

## Synchronisation code ↔ aperçu

Le module `lua/scriptorium/sync.lua`, chargé quand `SCRIPTORIUM_SYNC=1` est posé
(gravures lancées par le serveur web), étiquette les nœuds reçus par le
compositeur (`pushHorizontal` / `pushVertical`) avec la source courante (fichier
relatif au document, ligne lue dans la pile de traces et, à défaut, dans l'AST).
Au dessin d'une boîte verticale (`vbox:outputYourself`) il note la page
physique, la position en points (origine en haut), la largeur, la hauteur et la
source du premier nœud étiqueté. Aucune insertion dans le flux, écriture
atomique dans `<sortie>.pdf.sync.json` à la fin de SILE ; une erreur est
ignorée (la gravure continue sans repères).

Le serveur copie ces repères avec l'aperçu (`dernier.pdf.sync.json`) et les sert
par `GET /sync?nom=…&partie=…` (tableau JSON vide sans repères), avec les mêmes
contrôles de chemin que `/pdf`. Le paramètre `apercu=maitre` (avec `partie`)
fait servir les repères et le PDF du document entier tout en éditant une partie.
Côté navigateur, `web/src/sync.js` choisit le repère (point du PDF ou ligne du
même fichier, premier repère de la ligne) ; le double-clic dans l'aperçu et
Ctrl+clic (ou « ↔ PDF ») dans l'éditeur utilisent cette correspondance. Les PDF
gravés avant cette fonction n'ont pas de repères.


## Windows et macOS

Scriptorium fonctionne aussi sous Windows (exécutable APE cosmopolitan) et sous
macOS, sans changement de comportement sous Linux.

Faits relevés sur de vraies machines Windows :
`GetHostOs()` rend `"WINDOWS"` ; `fork`, `fork` imbriqué, `setsid`, `execve`,
`pipe`, `poll`, `mapshared`, verrous `fcntl` entre processus, `symlink` (compte
privilégié) et `rename` sur un fichier existant fermé fonctionnent ; `/bin/sh`
n'existe pas (`unix.access` rend nil) mais `os.execute` et `io.popen` simples
fonctionnent ; `unix.stat "D:/a"` et `"D:\\a"` fonctionnent, `unix.realpath "D:/a"`
échoue (« Not supported »), `realpath "D:\\a"` rend un chemin faux
(`<cwd>/D:\a`), `realpath "/D/a"` fonctionne ; `SCRIPTORIUM_EXE`, `getcwd` et
les variables d'environnement PATH/TEMP/HOME sont déjà sous la forme `/D/…` ;
quand le parent est déjà mort (double fork, notre cas), l'ancien processus
reste vivant après `execve` jusqu'à la fin du nouveau, avec tous ses
descripteurs ouverts (dont les verrous `fcntl` et les tubes) ; `unix.rename` vers un
fichier ouvert par un autre (ou par soi) échoue (« Permission denied ») ; un
compte ordinaire peut ne pas avoir le droit de créer un lien symbolique.

Conséquences dans le code : les chemins reçus de l'utilisateur sont normalisés
vers la forme `/D/…` par `lua/scriptorium/systeme.moon` (`chemin`, `convertir`) ;
les renommages passent par `systeme.renommer` (réessais courts sous Windows) ;
les liens symboliques passent par `systeme.relier` (copie de repli sous
Windows) ; sous Windows, le processus de gravure reprend les verrous avant de
signaler « pret ». Deux pièges propres à la gravure en arrière-plan sous
Windows : `unix.setsid()` ne pose qu'un drapeau « sans console » dans le
processus courant, que `fork` garde mais `execve` remet à zéro dans le nouveau
programme, si bien que chaque programme de la chaîne appelle
`systeme.garder_detache()` au démarrage (seulement si `SCRIPTORIUM_DETACHE`
est non vide) ; et `unix.execve` peut rendre EACCES (win32 5) juste après la
mort du père dans le double fork, d'où `systeme.execve` qui réessaie toutes
les 20 ms pendant 3 s. Sous Windows, il n'y a pas de groupe de processus :
`kill(-pid, s)` n'atteint que `pid` ; pendant un arrêt, le superviseur renvoie
donc `SIGTERM` à `-fils` environ une fois par seconde et garde `SIGKILL` après
10 s comme dernier recours. Un fils peut aussi avaler `SIGTERM` entre `fork`
et `execve` (gestionnaires hérités) : `processus.intercepter` mémorise le
premier signal et, 3 s après, transmet `SIGKILL` au lieu de `SIGTERM` pour que
le chef tue lui-même les enfants dont il connaît le pid. Sous macOS, éviter
`timeout`, `cp --no-preserve` et `realpath` dans les scripts.

Le `fork` de cosmopolitan sous Windows copie la mémoire pendant que les
autres fils tournent ; un fil qui créait alors un « waiter » nsync laissait
au fils une liste pointant vers de la mémoire tenue pour libre, d'où des
gravures tuées par un signal. La révision épinglée du fork bloque cette
création pendant la copie (`third_party/nsync/common.c`,
`libc/proc/fork-nt.c`). Mesure sur six machines Windows de la CI : 45 échecs
sur 5 011 gravures avant, 1 sur 10 745 après. L'échec restant (signal 11,
sans message) n'est pas expliqué ; relancer la gravure suffit.

Second défaut du même `fork` : si Windows refuse au fils le fichier partagé de
ses signaux, `sigpending` restait nul et le fils mourait d'un SIGSEGV. La
révision épinglée se rabat alors sur `__fake_process_signals`, comme
`winmain.greg.c` (`libc/proc/fork-nt.c`) ; les signaux envoyés par un autre
processus n'atteignent plus ce fils. Mesure avec un refus provoqué une fois sur
cinquante : 61 gravures en échec sur 1 696 avant, aucune sur 6 229 après. Aucun
refus naturel n'a été observé : ce n'est donc pas l'explication de l'échec
restant.

Troisième défaut du même `fork` : les projections privées de fichier
(redbean projette ainsi son propre exécutable) ont un handle de section
non héritable, que le fils fermait pourtant par son numéro. Il pouvait
ainsi fermer un objet à lui portant le même numéro, parfois celui d'une
bibliothèque du système : `WSAStartup` échouait alors (10107) ou
plantait. La révision épinglée ne ferme plus rien (`libc/proc/fork-nt.c`).
Mesure sur six machines Windows de la CI, 900 s chacune : avec la
fermeture, 483 objets fermés à tort et 128 échecs de `WSAStartup` pour
8 799 gravures, dont une en échec ; sans elle, aucun des trois pour
7 458 gravures. L'échec de gravure est trop rare pour que cette mesure
prouve à elle seule qu'il a disparu.

## Releases

La construction continue et les releases sont pilotées par les workflows
`.github/workflows/construire.yml`, `verifications.yml` et `rolling.yml`.

- `construire.yml` (réutilisable) construit `scriptorium.com`, assimile les
  variantes dédiées par plateforme avec `scripts/assimiler.sh`, puis lance
  `tests/web-fumee.sh` sur six machines (universel puis dédié). Sous macOS
  Apple Silicon, l'essai du dédié efface les chargeurs `.ape-*` et place un
  faux `cc` en tête du `PATH`, pour prouver que Xcode n'est pas nécessaire.
- `macos-arm` produit `scriptorium-macos-arm64.tar.gz` : le binaire
  universel, le chargeur `ape` compilé depuis `ape-m1.c` de cosmocc, et un
  script `scriptorium` qui installe ce chargeur dans
  `${TMPDIR:-${HOME:-.}}/.ape-<version>` (version lue dans l'en-tête du
  `.com`) avant de l'exécuter.
- `rolling.yml` publie les variantes, `SHA256SUMS`, et
  `git-sources.tar.gz` (sources de git 2.98.0, correctifs et `scripts/git.sh`)
  sur la release `rolling` (master) ou versionnée (étiquettes `v*`).

`scripts/assimiler.sh <scriptorium.com> <dossier>` exige `ASSIMILATE` et
produit les cinq variantes assimilées/copiées, en contrôlant les nombres
magiques et la lisibilité de `/zip`.
