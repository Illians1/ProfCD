# Journal : tâche 2 (TOC, Core : base, migration, évènements)

Date : 12/12/2026. Référence : `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md`, tâche 2.

## Objectif

Poser le socle de l'addon : le fichier `ProfCD.toc`, `Core.lua` (SavedVariables, migration, bus d'évènements, anti-rebond, notification des changements de données) et le contrôle syntaxique `tests/syntax.lua`. Même ordre TDD qu'à la tâche 1.

## Déroulé

### Étape 1 : tests écrits avant le code

`tests/test_core.lua` contient 13 tests, ajoutés à la liste `FILES` de `tests/run.lua`. Chacun recharge l'addon depuis le TOC avec `T.load()`.

| Test | Ce qui est vérifié |
|---|---|
| InitDB : base neuve | `nil`, `"x"`, schéma 99, schéma absent → base neuve ; défauts copiés en profondeur (modifier une base ne touche ni l'autre base ni `Data.DEFAULT_SETTINGS`) |
| InitDB : SavedVariables partielles | les assertions du plan (point de vigilance 5), plus : `window` partiel complété, type incohérent remplacé, `recipes` absent créé, recette non table retirée, `readyAt` non numérique effacé, `settings`/`chars` non tables |
| ADDON_LOADED (2 tests) | un autre addon ne touche à rien ; SavedVariables existantes conservées et complétées ; sans SavedVariables, base neuve ; `CooldownsMetiersDB == ns.db` |
| PLAYER_LOGIN | `ns.charKey == "Thrall-Ysondre"`, nom, royaume, classe, `lastSeen`, `recipes` ; une seconde connexion met `lastSeen` à jour sans perdre les recettes |
| EnsureChar | création, mise à jour, classe conservée si absente de `info` |
| ForgetChar | clé exacte, nom en minuscules, majuscules, espaces autour, clé en minuscules, « élodie » → `Élodie-Ysondre`, inconnu, chaîne vide, `nil`, nom ambigu |
| On et Fire (2 tests) | ordre d'appel et arguments ; un évènement émis par le jeu (`M.fire`) arrive bien |
| OnUnit | enregistrement par `RegisterUnitEvent(…, "player")`, filtre sur l'unité |
| Debounce | le bloc du plan, plus « jamais appelé avant le délai » et deux clés indépendantes |
| OnChange et DataChanged | deux écouteurs appelés une fois chacun |
| Globaux | `M.globalsWritten` après chargement, puis toute nouvelle clé de `_G` après `ADDON_LOADED` et `PLAYER_LOGIN`, doivent appartenir à la liste autorisée |

### Étape 2 : premiers lancements (échec attendu)

Sans TOC :

```
> luajit tests/run.lua
ÉCHEC  tests/test_core.lua > InitDB : base neuve
       tests/run.lua:60: ProfCD.toc introuvable
… (même message pour les 13 tests)
23 tests, 13 échecs
code de sortie : 1
```

Avec le TOC mais sans `Core.lua` :

```
ÉCHEC  tests/test_core.lua > Globaux : seulement ceux de la liste autorisée
       chargement de Core.lua : cannot open Core.lua: No such file or directory
23 tests, 13 échecs
code de sortie : 1
```

### Étape 3 : code

`Core.lua`, `ProfCD.toc` et `tests/syntax.lua` ont été écrits (détails plus bas).

### Étape 4 : lancement

```
> luajit tests/run.lua
23 tests, 0 échec
code : 0
> luajit tests/syntax.lua
OK
code : 0
```

Contrôles supplémentaires (fautes introduites dans `Core.lua`, puis fichier restauré et comparé octet par octet à sa copie avec `cmp`) :

- **`goto` et `require` dans le code** → `syntax.lua` signale les deux, code 1. Les mêmes mots placés seulement dans des commentaires (`--` et `--[[ ]]`) ne sont pas signalés.
- **BOM et mauvaise première ligne** → les deux sont signalés, code 1.
- **Global oublié dans le gestionnaire `PLAYER_LOGIN`** (`fuite = 1`) → `global non autorisé après les évènements : fuite`.
- **Global oublié au chargement** (`autreFuite = 1`) → `global non autorisé au chargement : autreFuite`.
- **BOM.** `Core.lua` commence par `6c 6f 63` et `ProfCD.toc` par `23 23 20` : pas de BOM.

### Étape 5 : commit

Message du commit : `feat: TOC, base de données et gestion des évènements`.

## Fichiers produits

| Fichier | Contenu |
|---|---|
| `ProfCD.toc` | bloc du §6.2 de la spec, liste limitée à `Locale.lua`, `Data.lua`, `Util.lua`, `Core.lua` |
| `Core.lua` | `ns.Core` : `InitDB`, `EnsureChar`, `ForgetChar`, `On`, `OnUnit`, `Fire`, `Debounce`, `OnChange`, `DataChanged` ; gestionnaires `ADDON_LOADED` et `PLAYER_LOGIN` |
| `tests/syntax.lua` | contrôle du TOC et des fichiers listés |
| `tests/test_core.lua` | 13 tests |
| `tests/run.lua` | ajout de `tests/test_core.lua` à `FILES` |
| `docs/journal/tache-02.md` | ce journal |

### `Core.lua` en bref

- **`InitDB(saved)`** renvoie une base neuve si `saved` n'est pas une table, si `schema` n'est pas un nombre (donc aussi s'il est absent) ou s'il dépasse `Data.SCHEMA`. Sinon, la fonction complète `settings` clé par clé, récursivement, retire les personnages mal formés et les recettes inconnues ou non tables, efface un `readyAt` non numérique, puis fixe `schema`. Elle renvoie la table reçue, modifiée sur place.
- **Évènements.** Une frame sans nom. `On` enregistre l'évènement sans filtre. `OnUnit` utilise `RegisterUnitEvent` avec toutes les unités demandées pour cet évènement (ou `RegisterEvent` si la fonction manque, ou si l'évènement est aussi écouté par `On`), et `Fire` refiltre l'unité en Lua. Les gestionnaires sont appelés dans l'ordre d'inscription.
- **Ordre d'initialisation.** Les gestionnaires `ADDON_LOADED` et `PLAYER_LOGIN` de Core sont inscrits au chargement de `Core.lua`, donc avant ceux des modules suivants : `ns.db` et `ns.charKey` sont prêts quand Scanner ou MinimapButton reçoivent `PLAYER_LOGIN`. Si `ns.db` manque encore à `PLAYER_LOGIN`, Core l'initialise.
- **`Debounce`** : un compteur de génération par clé et `C_Timer.After` ; seul le dernier appel exécute `fn`.

### `tests/syntax.lua` en bref

Il lit le TOC en binaire, vérifie l'absence de BOM et la ligne `## Interface: 16001` (en tolérant les fins de ligne CRLF), puis, pour chaque fichier listé : présence, absence de BOM, `loadfile`, première ligne exacte, et absence de `goto`, `require` et `import(` hors commentaires (recherche sur mots entiers).

## Décisions d'implémentation (non fixées par le plan)

1. **Type incohérent dans `settings` : la valeur par défaut le remplace.** Le plan demande de compléter « sans écraser l'existant ». Une valeur du bon type est toujours conservée, mais `bannerSeconds = "x"` ferait planter un calcul plus tard, donc elle est remplacée.
2. **`readyAt` non numérique est effacé** (la recette repasse en « À synchroniser ») au lieu de supprimer toute l'entrée.
3. **`ForgetChar` refuse un nom ambigu.** Si plusieurs personnages portent le même nom (royaumes différents), rien n'est supprimé et la fonction renvoie `nil` : il faut alors donner la clé complète. La comparaison sans casse porte d'abord sur la clé, puis sur le nom.
4. **Minuscules accentuées.** `string.lower` ne connaît pas les majuscules accentuées en UTF-8. Un petit convertisseur local traite la plage `À`..`Þ` (sauf `×`), pour que `/cdm oublier élodie` trouve `Élodie`.
5. **`## Author: (à compléter)`** comme dans la spec.

## Points à reprendre dans les tâches suivantes

- **Tâche 3.** Ajouter `Slash.lua` en fin de TOC et `tests/test_slash.lua` à `FILES`. `syntax.lua` contrôlera le nouveau fichier sans modification.
- **Point d'arrêt de la tâche 3.** Le TOC déclare déjà les trois fonctions du menu des addons, qui n'existeront qu'à la tâche 8. L'entrée et son icône doivent apparaître dans le menu (R6), mais un clic dessus avant la tâche 8 peut provoquer une erreur Lua.
- **Tâche 8.** Le test des globaux de `test_core.lua` couvre déjà le chargement et les évènements de Core. La tâche 8 ajoutera le cas « TOC complet ».
