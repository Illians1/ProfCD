# Journal : tâche 4 (Scanner, fusion des sources)

Date : 13/12/2026. Référence : `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md`, tâche 4.

## Objectif

Écrire les fonctions pures de `Scanner.lua` qui fusionnent les trois sources de recharge du §8 de la spec : métiers présents (§8.0), fenêtre de métier (A), API des sorts (B) et lancement détecté (C). Le branchement sur les évènements arrive à la tâche 5.

## Avant de commencer : bilan de la tâche 3

- Étapes 1 à 5 faites et vérifiées : `luajit tests/run.lua` → `32 tests, 0 échec`, `luajit tests/syntax.lua` → `OK`.
- L'étape 6, le point d'arrêt en jeu (`/pcd debug`), n'a pas été faite. L'utilisateur a choisi de faire la tâche 4 tout de suite, puisqu'elle ne contient que des fonctions pures. Le point d'arrêt devient obligatoire avant la tâche 5, et le plan le signale sous l'étape 6 de la tâche 3.

## Déroulé

### Étape 1 : tests écrits avant le code

`tests/test_scanner_merge.lua` contient 5 tests, ajoutés à la liste `FILES` de `tests/run.lua`. Chacun recharge l'addon depuis le TOC avec `T.load()`.

| Test | Ce qui est vérifié |
|---|---|
| Bloc du plan | le bloc exact de l'étape 1 du plan (SyncProfessions, A, B, C) |
| SyncProfessions | valeur renvoyée ; `char.recipes` absent est créé ; un `false` n'efface pas `known = true` ; `isKnown` qui renvoie un secret ne provoque pas d'erreur ; métier perdu → entrée supprimée ; `isKnown` absent |
| ApplyRecipe | nouvelle recharge → `notified = false` ; entrée déjà prête et annoncée → `readyAt` et `notified` conservés (`cd` nil ou 0) ; `info` nil ou non table ; `cd` secret ou chaîne ; `info` ou `learned` secret ; `cd` fractionnaire arrondi vers le bas ; `learned` absent traité comme connu |
| ApplySpell | `info` nil → `"unchanged"` ; `info` ou `isActive` secret → `"deferred"` ; même échéance à la gigue près → `"unchanged"` ; au-delà → `"updated"` et `notified = false` ; entrée jamais lue ; B ne déclare jamais une recette prête, même après C ; `isActive` absent → rien ; arrondi au plus proche |
| ApplyCast | id inconnu → `false` sans rien créer ; entrée existante prête → `notified = false`, `source = "cast"` |

### Étape 2 : premier lancement (échec attendu)

```
> luajit tests/run.lua
ÉCHEC  tests/test_scanner_merge.lua > Bloc du plan : SyncProfessions, sources A, B et C
       tests/test_scanner_merge.lua:10: attempt to index local 'S' (a nil value)
… (5 échecs, tous dans test_scanner_merge.lua)
37 tests, 5 échecs
code : 1
```

### Étape 3 : code

`Scanner.lua` écrit et ajouté au TOC entre `Core.lua` et `Slash.lua`.

### Étape 4 : lancement

```
> luajit tests/run.lua
37 tests, 0 échec
code : 0
> luajit tests/syntax.lua
OK
code : 0
```

`Scanner.lua` commence par `6c 6f 63` : pas de BOM. Le test des globaux de `test_core.lua`, qui charge le TOC complet, reste vert : aucun nouveau global.

### Étape 5 : commit

Message du commit : `feat: fusion des sources de recharge`.

## `Scanner.lua` en bref

- **`setReadyAt(entry, r, now)`** (local) écrit `readyAt`. Il remet `notified` à `false` quand `r` est dans le futur et s'écarte de plus de `TIMING.jitter` de l'ancienne valeur.
- **`SyncProfessions`** ne touche à rien si l'ensemble des métiers est vide. Pour chaque recette de `Data.ORDER`, la fonction crée ou supprime l'entrée selon le skillLine, et pose `known = true` seulement si `isKnown(id)` renvoie exactement `true`.
- **`ApplyRecipe` (A)** est la seule source qui peut déclarer une recette prête ou raccourcir une échéance.
- **`ApplySpell` (B)** n'accepte qu'une échéance future, et seulement si elle allonge l'échéance stockée de plus que la gigue, ou si elle remplace une entrée jamais lue ou une estimation C.
- **`ApplyCast` (C)** pose l'échéance nominale et `notified = false`.

## Décisions d'implémentation (non fixées par le plan)

1. **A, recette déjà prête :** `ApplyRecipe` renvoie `false` si seul `updatedAt` a changé. La valeur renvoyée sert à appeler `DataChanged` (tâche 5), et `updatedAt` n'est pas affiché.
2. **A, contrôle de type (R4) :** un `cd` secret ou qui n'est ni un nombre ni `nil` est ignoré, comme une erreur du `pcall`. Un `info` ou un `learned` secret aussi.
3. **A, `learned` absent :** traité comme une recette connue. Seul `learned == false` supprime l'entrée, comme le dit le §8.1.
4. **B, `info` secret dans son ensemble :** `"deferred"`, comme un champ secret.
5. **C, `updatedAt` :** posé lui aussi, comme pour A et B.

## Points à reprendre dans les tâches suivantes

- **Fait le 13/12/2026 :** `isActive` existe bien. En revanche, le calcul par `startTime` était faux (retour à zéro sur 2³²/1000 s) : `ApplySpell` a été corrigé ensuite (voir les constats dans le plan). Note d'origine : **avant la tâche 5, point d'arrêt en jeu** (tâche 3, étape 6). Il faut vérifier en particulier que `C_Spell.GetSpellCooldown` renvoie bien un champ `isActive` sur Forever. Sans ce champ, `ApplySpell` renvoie toujours `"unchanged"` et la source B ne sert à rien. Il faudrait alors adapter la règle, par exemple avec `startTime > 0`.
- **Tâche 5.** `ScanSpells` passe `GetServerTime()` et `GetTime()` à `ApplySpell`, puis traite `"deferred"` en posant `pendingSpell = true`. `ScanProfessions` construit `skillSet` à partir de `GetProfessions()`/`GetProfessionInfo()` (7ᵉ retour) et passe `C_SpellBook.IsSpellKnown` (s'il existe) comme `isKnown`.
