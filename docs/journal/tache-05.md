# Journal : tâche 5 (Scanner, branchement sur les évènements)

Date : 13/12/2026. Référence : `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md`, tâche 5.

## Objectif

Brancher les fonctions pures de la tâche 4 sur les évènements du jeu, pour le personnage connecté : métiers présents (§8.0), fenêtre de métier (A), API des sorts (B) et lancement détecté (C).

## Avant de commencer

- Point d'arrêt en jeu fait (constats du 13/12/2026 dans le plan) : R1 et R7 résolus, `ApplySpell` corrigé, clé de personnage = GUID.
- État de départ : `luajit tests/run.lua` → `42 tests, 0 échec` ; `luajit tests/syntax.lua` → `OK`.

## Déroulé

### Étape 1 : tests écrits avant le code

`tests/test_scanner_events.lua` contient 20 tests, ajoutés à la liste `FILES` de `tests/run.lua`. Chacun recharge l'addon depuis le TOC, puis simule `ADDON_LOADED` et `PLAYER_LOGIN`.

| Test | Ce qui est vérifié |
|---|---|
| Plan 1 | fenêtre liée, de guilde ou de PNJ : rien n'est lu |
| Plan 2 | 5 `TRADE_SKILL_LIST_UPDATE` en rafale : `GetRecipeInfo` appelée une fois, `readyAt` posé, `source = "recipe"`, l'autre métier non lu |
| Plan 3 | lancement de l'Arcanite : `readyAt = now + 169200`, `source = "cast"` ; `C_Spell` pas lu avant 2 s, lu après |
| Plan 4 | en combat : `pendingSpell`, aucun appel à `C_Spell` ; `PLAYER_REGEN_ENABLED` : lecture faite, `pendingSpell = false` |
| Plan 5 | `spellID` secret : ni erreur ni entrée |
| Fenêtre de Couture | l'entrée Arcanite n'est pas touchée (`learned == false` et `nil` constatés en jeu hors du métier ouvert) |
| Fenêtre fermée | `professionID` 0 : rien n'est lu, malgré les données gardées par le jeu |
| Erreur | `GetRecipeCooldown` en erreur : entrée intacte |
| Connexion | rien avant 3 s ; ensuite métiers, `known`, puis lecture de `C_Spell` |
| Vigilance 1 | `GetProfessions()` vide : aucune entrée supprimée |
| Métier perdu | entrée supprimée |
| Rafale `SPELL_UPDATE_COOLDOWN` | une seule lecture |
| Secret | `ShouldSpellCooldownBeSecret` : différée ; `ADDON_RESTRICTION_STATE_CHANGED` ne relit que si une lecture attend |
| `startTime` secret hors combat | différée, entrée intacte |
| Entrées absentes | `C_Spell` n'est lu que pour les entrées existantes |
| R2 | autre sort lancé : pas d'entrée, `C_Spell` relu après 2 s |
| Fenêtre d'Alchimie ouverte | après un lancement, la source A est relue 2 s plus tard, pas tout de suite |
| Fenêtre fermée | après un lancement, la source A n'est pas relancée |
| `DataChanged` | appelé seulement quand la base change |
| Sans personnage | scans et évènements avant `ADDON_LOADED` ou `PLAYER_LOGIN` : aucune erreur |

### Étape 2 : premier lancement (échec attendu)

```
> luajit tests/run.lua
ÉCHEC  tests/test_scanner_events.lua > B : différée en combat, reprise à PLAYER_REGEN_ENABLED
       tests/test_scanner_events.lua:75: attempt to call field 'ScanSpells' (a nil value)
… (16 échecs, tous dans test_scanner_events.lua)
62 tests, 16 échecs
code : 1
```

Les 4 tests qui passent déjà vérifient une absence d'effet (fenêtre liée, `spellID` secret, fenêtre fermée, vigilance 1).

### Étape 3 : code

Partie « runtime » ajoutée à la fin de `Scanner.lua`. Une correction du test « Plan 2 » : il comparait `readyAt` à l'heure de fin du test (1,5 s après le début) au lieu de l'heure de lecture. Il vérifie maintenant que `readyAt` est compris entre le début et la fin, plus 7200.

### Étape 4 : lancement

```
> luajit tests/run.lua
62 tests, 0 échec
code : 0
> luajit tests/syntax.lua
OK
code : 0
```

`Scanner.lua` commence par `6c 6f 63` : pas de BOM. Le test des globaux de `test_core.lua` reste vert : aucun nouveau global.

### Étape 5 : commit

Message du commit : `feat: lecture des recharges en jeu (sources A, B, C)`.

## `Scanner.lua`, partie runtime, en bref

- **`ScanProfessions`** construit l'ensemble des skillLine (7ᵉ retour de `GetProfessionInfo`) et passe `C_SpellBook.IsSpellKnown` à `SyncProfessions`.
- **`ScanTradeSkill` (A)** sort si la fenêtre est liée, de guilde ou de PNJ, ou si `professionID` vaut 0 ou manque. Il ne lit que les recettes dont le skillLine est le métier ouvert.
- **`ScanSpells` (B)** s'arrête en combat, si `ShouldSpellCooldownBeSecret` est vrai ou si `ApplySpell` renvoie `"deferred"`, et pose alors `pendingSpell = true`.
- **`OnCast` (C)** appelle `ApplyCast`, puis `DataChanged`.
- Toute API est testée avant l'appel et lue sous `pcall`.

## Décisions d'implémentation (non fixées par le plan)

1. **Relecture après un lancement : clé d'anti-rebond `"cast"`,** distincte de `"spell"`. Un `SPELL_UPDATE_COOLDOWN` juste après le lancement ne peut donc pas avancer la relecture prévue 2 s plus tard (F9). Plusieurs lancements rapprochés donnent une seule relecture.
2. **Source A après un lancement : 2 s de délai** (`Debounce("trade", castDelay, …)`), et seulement si la fenêtre ouverte est celle d'un métier suivi. Une lecture immédiate risquerait une valeur pas encore à jour, et A peut déclarer une recette prête. La relecture a lieu après tout lancement lisible, pas seulement celui de la recette suivie : une autre transmutation, fenêtre d'Alchimie ouverte, relit donc l'Arcanite (R2).
3. **`PLAYER_ENTERING_WORLD` : anti-rebond** (`"enter"`, 3 s) plutôt qu'un simple `C_Timer.After`. Des changements de zone rapprochés donnent une seule lecture.
4. **`ScanSpells` : `pendingSpell` remis à `false`** seulement à la fin d'une passe complète. Une mise à jour faite avant l'arrêt appelle quand même `DataChanged`.
5. **`InCombatLockdown()` secret** (cas improbable) : traité comme « en combat ».
6. **`GetProfessions`** : tous les retours sont parcourus (`select("#", …)`), même s'il y a un `nil` entre deux indices. `table.maxn` n'est pas utilisé, faute de certitude qu'il existe dans le Lua de WoW.

## Points ouverts, à vérifier en jeu

- **Lecture de A juste après un lancement.** Un `TRADE_SKILL_LIST_UPDATE` reçu moins de 2 s après le lancement remet l'anti-rebond `"trade"` à 0,5 s. Si `GetRecipeCooldown` n'est pas encore à jour à ce moment, la recette serait déclarée prête un court instant, puis corrigée à la lecture suivante. Vérifier avec `/pcd debug` juste après une transmutation, fenêtre ouverte.
- **Recette suggérée :** ouvrir la fenêtre d'Alchimie, puis `/pcd debug` → `source = recipe`. Fermer, `/reload`, attendre 3 s, `/pcd debug` → entrée gardée. Ouvrir la Couture → l'entrée Arcanite ne bouge pas.
- **R2** reste ouvert (pas d'autre transmutation testée).
