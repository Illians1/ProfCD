# Journal : tâche 1 (dépôt, harnais de tests, Locale, Data, Util)

Date : 11/12/2026. Référence : `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md`, tâche 1.

## Objectif

Poser la base du projet : un dépôt git, un harnais de tests hors jeu (simulacres de l'API WoW et lanceur), puis les trois premiers fichiers de l'addon. `Locale.lua` contient les textes, `Data.lua` les constantes et `Util.lua` les fonctions pures. Le travail suit l'ordre TDD : on écrit les tests, on constate leur échec, puis on écrit le code.

## Déroulé

### Étape 1 : dépôt

- `git init` à la racine de l'addon. Branche par défaut : `master`.
- `.gitignore` : `*.bak`, `.vscode/`.
- Le plan se trouvait déjà dans `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md`, il n'y avait rien à copier.

### Étape 2 : simulacres et lanceur

- `tests/mocks.lua` renvoie `M` (détails plus bas).
- `tests/run.lua` contient le harnais `T` et la liste explicite des fichiers de tests.

### Étape 3 : tests écrits avant le code

`tests/test_util.lua` contient 10 tests : `FormatRemaining`, `Status`, `SortRows`, `Truncate`, `CharKey`/`JoinNames`, `IsSecret`, `ColorName`, `Print`, les textes de `ns.L` et les constantes de `ns.Data`.

### Étape 4 : premier lancement (échec attendu)

```
> luajit tests/run.lua
ÉCHEC  tests/test_util.lua (chargement)
       chargement de Locale.lua : cannot open Locale.lua: No such file or directory
1 tests, 1 échec
code de sortie : 1
```

### Étape 5 : code

`Locale.lua`, `Data.lua` et `Util.lua` ont été écrits. Le détail se trouve dans la section « Fichiers produits ».

### Étape 6 : second lancement

```
> luajit tests/run.lua
10 tests, 0 échec
code de sortie : 0
```

Contrôles supplémentaires :

- **Contre-épreuve.** `FormatRemaining` a été faussée volontairement (elle renvoyait `"x"` au lieu de `< 1 min`). Le harnais a signalé l'échec avec le fichier, la ligne, la valeur attendue et la valeur obtenue, et a renvoyé le code 1. Le fichier a ensuite été restauré, et un `git diff --no-index` avec la copie d'origine confirme qu'il est identique.
  ```
  ÉCHEC  tests/test_util.lua > FormatRemaining
         tests/test_util.lua:24: attendu "< 1 min", obtenu "x"
  10 tests, 1 échec
  ```
- **Minuteurs simulés.** Trois minuteurs ont été programmés : `After(2)`, `NewTimer(1)` et `NewTicker(1.5, 2 fois)`, plus un `NewTimer(1.2)` annulé aussitôt. Après `M.advance(5)`, l'ordre obtenu est `B@1001 T@1001.5 A@1002 T@1003`, le minuteur annulé ne s'exécute pas, le temps serveur a avancé de 5 s et il ne reste aucun minuteur en attente.
- **Valeur secrète.** `M.SECRET + 1` et `M.SECRET < 1` lèvent une erreur, et `issecretvalue(M.SECRET)` vaut `true`.
- **Troncature** de « Arcanite : Jaïna, Thrall » : avec une limite de 13 octets, on obtient `Arcanite :…` ; avec 15 octets, `Arcanite : J…`.
- **BOM et première ligne.** Les trois fichiers de l'addon commencent par les octets `6c 6f 63`, donc sans BOM, et leur première ligne est `local ADDON_NAME, ns = ...`.

### Étape 7 : commit

Message du commit : `feat: harnais de tests, textes, constantes et utilitaires`.

## Fichiers produits

| Fichier | Contenu |
|---|---|
| `.gitignore` | `*.bak`, `.vscode/` |
| `tests/mocks.lua` | simulacres de l'API WoW (voir ci-dessous) |
| `tests/run.lua` | harnais `T` : `test`, `eq(obtenu, attendu, msg)`, `ok`, `load(files)`, `tocFiles()`, `T.M` |
| `tests/test_util.lua` | 10 tests |
| `Locale.lua` | `ns.L` : toutes les clés listées par le plan, `HELP_*` (une par commande du §11, sauf `minimap`), `DEBUG_*` |
| `Data.lua` | `ns.Data` : `SCHEMA`, `ORDER`, `RECIPES`, `DEFAULT_SETTINGS`, `TIMING`, `BANNER_MAX_BYTES` |
| `Util.lua` | `ns.Util` : `FormatRemaining`, `CharKey`, `Status`, `SortRows`, `Truncate`, `JoinNames`, `IsSecret`, `ColorName`, `Print` |
| `docs/journal/tache-01.md` | ce journal |

### `tests/mocks.lua` en bref

- `M.reset()` prend, au premier appel, un instantané des clés de `_G`. Ensuite, à chaque appel, il retire de `_G` tout global absent de cet instantané (par exemple `CooldownsMetiersDB` ou `SLASH_*` posés par un test précédent), puis remet l'état à zéro et réinstalle les simulacres.
- **Horloges.** `M.now` (temps serveur) démarre à `1765480000`, et `GetServerTime()` renvoie sa valeur arrondie à l'entier inférieur. `M.game` (valeur de `GetTime`) démarre à `1000`.
- **Minuteurs.** `C_Timer.After`, `NewTimer` et `NewTicker` passent tous par une file unique. `M.advance(sec)` exécute les minuteurs échus dans l'ordre et place les deux horloges sur l'échéance de chacun. `:Cancel()` et `:IsCancelled()` sont disponibles. Comme dans WoW, `NewTimer` et `NewTicker` passent le minuteur à leur fonction, alors que `After` ne lui passe rien.
- **API simulées.** `C_Spell`, `C_SpellBook`, `C_Secrets`, `C_TradeSkillUI` (`GetRecipeCooldown` lève une erreur si `M.recipeCD[id] == "error"`), `GetProfessions` et `GetProfessionInfo` (qui lisent `M.professions`), `issecretvalue`, `canaccessvalue`, `InCombatLockdown` et `UnitAffectingCombat` (pilotés par `M.combat`), ainsi que le joueur Thrall-Ysondre, Chaman (`SHAMAN`).
- **Sorties.** `print` et `DEFAULT_CHAT_FRAME:AddMessage` écrivent dans `M.chat`, `PlaySound` dans `M.sounds`, `StaticPopup_Show` dans `M.popups` (et ses arguments dans `M.popupArgs`), `GameTooltip` dans `M.tooltip`. `SetOwner` et `ClearLines` vident `M.tooltip`.
- **`CreateFrame`.** Il renvoie une frame factice et l'enregistre dans `M.frames` ; une frame nommée devient aussi un global. Les frames sont visibles à leur création, comme dans WoW. `Show` et `Hide` déclenchent `OnShow` et `OnHide`. Les scripts sont rangés dans `frame.scripts` et les évènements dans `frame.events`. `CreateTexture`, `CreateFontString`, `CreateAnimationGroup` et `CreateAnimation` renvoient eux aussi des objets factices.
- **Globaux divers.** `UIParent`, `UISpecialFrames`, `SlashCmdList`, `StaticPopupDialogs`, `RAID_CLASS_COLORS`, `SOUNDKIT`, `YES`/`NO`/…, `wipe`, `strtrim`, `tinsert`, `tremove`.

## Décisions d'implémentation (non fixées par le plan)

1. **`Truncate` ne dépasse jamais `maxBytes`, points de suspension compris.** Le plan tolérait `maxBytes + 3`, mais pour la bannière la limite stricte est plus sûre. La fonction recule sur les octets de continuation UTF-8 (`0x80` à `0xBF`) et retire les espaces et virgules en fin de texte. Un test vérifie, pour chaque limite de 4 octets jusqu'à la longueur du texte, que le résultat reste de l'UTF-8 valide et ne dépasse pas la limite.
2. **Méthodes inconnues des frames factices.** Seules les clés qui commencent par une majuscule, comme les méthodes WoW, renvoient une fonction vide. Un champ en minuscules que l'addon n'a pas encore posé (par exemple `self.ticker`) reste `nil`. Sans cette règle, `if self.ticker then self.ticker:Cancel() end` planterait en test.
3. **Ajouts aux simulacres par rapport au plan** : `M.secretSpell[id]` (pilote `C_Secrets.ShouldSpellCooldownBeSecret`), `M.calls[nomAPI]` (compteur d'appels, demandé par le test 2 de la tâche 5), `M.frames`, `M.fire(event, ...)`, `M.pendingTimers()`, `M.popupArgs`, ainsi que `M.player` pour changer de personnage simulé.
4. **`T.eq(obtenu, attendu)`.** C'est l'ordre des exemples du plan. Une valeur secrète s'affiche `<SECRET>` dans les messages d'échec, sans conversion.
5. **Erreur au chargement d'un fichier de test.** Si un fichier de test plante au chargement (par exemple quand `T.load` échoue), cela compte pour un échec sans interrompre le harnais. C'est ce qui donne `1 tests, 1 échec` à l'étape 4.
6. **`CharKey(name, realm)`.** Si le royaume vaut `nil`, la clé devient `"Nom-"` au lieu de provoquer une erreur. C'est à l'appelant (`Core`, tâche 2) de ne pas appeler la fonction avant que le royaume soit connu.
7. **`ColorName`.** La fonction utilise `colorStr` s'il existe, sinon elle calcule la couleur à partir de `r`, `g` et `b`. Le nom est renvoyé tel quel si la classe est inconnue.

## Points à reprendre dans les tâches suivantes

- **Tâche 2.** Ajouter `tests/test_core.lua` à la liste `FILES` de `tests/run.lua`. `T.load()` sans argument lira `ProfCD.toc`. Le contrôle des globaux autorisés pourra s'appuyer sur `M.globalsWritten`.
- **Tâche 3.** Les libellés `DEBUG_*` sont prêts. Il faudra en ajouter si `/cdm debug` affiche d'autres valeurs.
- **Tâche 7.** Les messages de confirmation de `son`, `banniere`, `chat` et `simuler` ne sont pas encore dans `Locale.lua`.
- **Tâche 9.** `HELP_MINIMAP` et les simulacres `Minimap` et `GetCursorPosition` restent à ajouter, comme prévu par le plan.
- **Fins de ligne.** Git signale « LF will be replaced by CRLF » : `core.autocrlf` est actif au niveau système, ce qui n'a pas d'incidence pour WoW. Si l'on veut garder des fins de ligne LF partout, il faudra ajouter un `.gitattributes` (non fait ici).
