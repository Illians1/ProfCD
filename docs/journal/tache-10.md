# Journal : tâche 10 (finition et remise)

Date : 13/12/2026. Référence : `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md`, tâche 10.

## Objectif

Écrire `README.md`, relire le code contre les §13 et §14.3 de `SPEC.md`, relancer les tests, puis remettre l'addon à l'utilisateur pour la recette en jeu du §14.2.

## Avant de commencer

État de départ : `luajit tests/run.lua` → `115 tests, 0 échec` ; `luajit tests/syntax.lua` → `OK` ; arbre git propre.

## Déroulé

### Étape 1 : `README.md`

Présentation, installation, premier usage (ouvrir une fois la fenêtre de métier), tableau des commandes du §11, fonctionnement de la fenêtre, limites connues (R2, combat), lancement des tests. `/pcd oublier` y est décrit avec le comportement retenu à la tâche 3 : nom complet, ou prénom s'il n'est pas ambigu.

### Étape 2 : relecture contre la spec

**Recherches de l'étape 2 du plan :**

| Recherche | Résultat |
|---|---|
| `SendChatMessage` | absent |
| `OnUpdate` | `MinimapButton.lua` seulement : posé au début du glisser, retiré au relâchement (exception du §10.4) |
| `goto`, `require`, `import(` | absents (aussi contrôlés par `tests/syntax.lua`) |
| `GetTime()` | `Scanner.lua` (conversion de `C_Spell`) et `Notify.lua` (écart de 10 s entre deux sons). Aucun temps stocké ne vient de `GetTime()` |
| Texte français hors `Locale.lua` | seulement l'alias de commande `handlers["bannière"]` (`Slash.lua`), une clé de commande et non un texte affiché. Le reste se trouve dans des commentaires |

**Règles du §13 :**

- Les 11 fichiers commencent par `local ADDON_NAME, ns = ...` (contrôlé par `tests/syntax.lua`).
- Globaux : liste autorisée seulement (tests « Globaux » de `test_core`, `test_ui` et `test_minimap`).
- `GetRecipeCooldown` est toujours appelée sous `pcall` (`Scanner.lua`, `Slash.lua`). Les API à espace de noms (`C_TradeSkillUI`, `C_Spell`, `C_SpellBook`, `C_Secrets`) sont testées avant chaque appel.
- Valeurs potentiellement secrètes : `IsSecret` passe avant chaque comparaison dans `Scanner.lua` (`info`, `learned`, `cd`, `startTime`, `duration`, `isActive`, `timeUntilEndOfStartRecovery`, `professionID`, `spellID`, `InCombatLockdown`).
- Aucune action protégée.
- Écart accepté, sans correction : `GetServerTime` et `StaticPopup_Show` sont appelées sans test d'existence. Ce sont des fonctions de base du client, présentes dans toutes les versions, et l'exemple du §13 vise les API à espace de noms. Les tester ajouterait du code sans cas réel à couvrir.

**Critères d'acceptation du §14.3 :**

| Critère | Couvert par |
|---|---|
| Chargement sans erreur Lua (16001) | `tests/syntax.lua` ; en jeu aux tâches 3, 7, 8 et 9 |
| Ouvrir le métier une fois suffit | `test_scanner_events` « A : anti-rebond, une seule lecture, readyAt posé » ; constats de la tâche 3 |
| Lancement enregistré sans ouvrir la fenêtre | `test_scanner_events` « C : lancement de l'Arcanite… » ; en jeu : étape 3 du §14.2, à faire |
| Résumé à la connexion, bannière et son seulement si une recette est prête | `test_notify_logic` « BuildLoginSummary : … » ; `test_notify_runtime` 5 et 6 ; en jeu à la tâche 7 |
| Une seule alerte par recette, y compris pour un autre personnage | `test_notify_runtime` 1 à 4 ; en jeu à la tâche 7. Autre personnage : étape 6 du §14.2, à faire |
| Pas d'erreur ni d'alerte erronée en combat ou en instance | `test_notify_runtime` 2 ; `test_scanner_events` « B : différée en combat… » et « recharge secrète… » ; en jeu à la tâche 7 (combat). Instance : non testée en jeu |
| Fenêtre depuis le menu des addons et le bouton de minimap, position conservée | `test_ui` 3 ; `test_minimap` ; en jeu aux tâches 8 et 9 |
| Liste triée, mise à jour en direct | `test_ui` 1, « ticker d'1 s », « DataChanged rafraîchit » ; en jeu à la tâche 8 |
| Données conservées après `/reload`, déconnexion, changement de personnage | `test_core` « ADDON_LOADED : charge ProfessionCDDB » ; en jeu : `/reload` aux tâches 7 à 9. Changement de personnage : étape 6 du §14.2, à faire |
| Textes en français | `test_util` « Locale : textes exacts » ; recherche ci-dessus |
| Tests automatisés au vert | étape 3 |

Aucune correction de code n'a été nécessaire.

### Étape 3 : tests

```
> luajit tests/run.lua
115 tests, 0 échec
code : 0
> luajit tests/syntax.lua
OK
code : 0
```

### Étape 4 : commit

Message du commit : `docs: README et finition`.

## Points à vérifier en jeu (recette du §14.2)

Déjà vérifiées : étapes 1 et 2 (tâche 3), 7 et 8 (tâche 7), 9 (tâche 8), 10 (tâche 9), 5 (`/reload` sans résumé, tâche 7).

Restent à faire :

- **Étape 3** : transmuter une Arcanite, fenêtre fermée ; la fenêtre de l'addon doit afficher environ 47 h.
- **Étape 4** : une autre transmutation (essence), puis `/pcd debug` (R2).
- **Étape 6** : se connecter sur un autre personnage : résumé correct, l'alchimiste apparaît avec son temps restant.
- **Instance** : entrer dans une instance avec une recette proche de l'échéance (`/pcd debug simuler 60`) et vérifier l'absence d'erreur.

Activer `/console scriptErrors 1` pendant ces essais.
