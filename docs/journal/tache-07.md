# Journal : tâche 7 (alertes en jeu, bannière, son, commandes associées)

Date : 13/12/2026. Référence : `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md`, tâche 7.

## Objectif

Afficher en jeu ce que calcule la tâche 6 : résumé de connexion (§9.1), alertes de session avec minuteurs et ticker de 30 s (§9.2), bannière (§9.3) et son (§9.4). Ajouter les commandes `/pcd test`, `/pcd debug simuler <s>` et `/pcd son|banniere|chat on|off` (§11).

## Avant de commencer

État de départ : `luajit tests/run.lua` → `75 tests, 0 échec` ; `luajit tests/syntax.lua` → `OK`.

## Déroulé

### Étape 1 : tests écrits avant le code

`tests/test_notify_runtime.lua` contient 12 tests, ajoutés à `FILES` dans `tests/run.lua`. Chacun recharge l'addon depuis le TOC, simule `ADDON_LOADED` et `PLAYER_LOGIN`, puis, sauf pour les tests de connexion, un `/reload` (`PLAYER_ENTERING_WORLD(false, true)`) pour démarrer les alertes.

| Test | Ce qui est vérifié |
|---|---|
| Plan 1 | `/pcd debug simuler 30` hors combat : une ligne « prête sur Thrall. », un son (`12889`, `Master`), bannière visible, `notified = true`. Rien de plus dans les 120 s suivantes |
| Plan 2 | en combat : 2 lignes de chat tout de suite, ni son ni bannière ; `PLAYER_REGEN_ENABLED` : un son, une bannière « 2 recharges prêtes ». Un second `PLAYER_REGEN_ENABLED` ne rejoue rien |
| Plan 3 | deux échéances dans la même seconde : `Banner.Show` appelée une fois, un son, 2 lignes |
| Plan 4 | alertes à 5 s d'intervalle : 1 son ; à 11 s : 2 sons |
| Plan 5 (vigilance 3) | connexion avec une recette prête non annoncée : rien avant 8 s, puis une seule ligne de résumé, aucune alerte « prête sur » |
| Plan 6 | `/reload` : aucun résumé |
| Plan 7 | `/pcd son off` : alerte sans son ; `/pcd test` : bannière et son malgré `son off` et `banniere off` ; argument invalide : ligne d'aide ; `SON OFF` en majuscules accepté |
| 7b | `/pcd chat off` : ni résumé ni alerte dans le chat, mais son et bannière ; `/pcd banniere off` ; alias `bannière` |
| Plan 8 | une seule frame (sans nom global, strate `HIGH`, largeur ≤ 420), texte remplacé ; clic droit ferme ; clic gauche ouvre `MainFrame` et ferme ; fin de l'animation : bannière cachée |
| `simuler` | argument absent, non numérique ou négatif : aide ; recette déjà présente simulée en priorité ; sans personnage : message, aucune erreur |
| `Start` deux fois | un seul ticker ; minuteurs annulés puis recréés à chaque `DataChanged` |
| Avant `Start` | aucun minuteur ni alerte |
| Entrée oubliée | une entrée supprimée avant que la file soit vidée ne donne pas d'alerte |

### Étape 2 : premier lancement (échec attendu)

```
> luajit tests/run.lua
ÉCHEC  tests/test_notify_runtime.lua > 1. Hors combat : simuler 30, alerte unique (chat, son, bannière)
       tests/test_notify_runtime.lua:50: entrée Arcanite créée
ÉCHEC  tests/test_notify_runtime.lua > 3. Deux échéances dans la même seconde : une bannière, un son
       tests/test_notify_runtime.lua:31: attempt to index field 'Banner' (a nil value)
… (10 échecs, tous dans test_notify_runtime.lua)
87 tests, 10 échecs
code : 1
```

Les 2 tests qui passent déjà vérifient une absence d'effet (`/reload` sans résumé, rien avant `Start`).

### Étape 3 : code

- `Banner.lua` (nouveau, dans le TOC après `Notify.lua`).
- `Notify.lua` : partie runtime ajoutée à la fin. Les fonctions pures ne changent pas.
- `Slash.lua` : `Slash.Simulate`, handlers `test`, `debug simuler`, `son`, `banniere`, `bannière`, `chat`.
- `Locale.lua` : `TEST_BANNER`, `SOUND_ON/OFF`, `BANNER_ON/OFF`, `CHAT_ON/OFF`, `SIMULATE_DONE`, `SIMULATE_NO_CHAR`.
- `Data.lua` : `Data.ICON` (icône de secours de la bannière, servira au bouton de minimap).

Une correction : le simulacre ne renvoie rien pour `GetStringHeight`, et `tonumber()` sans argument lève une erreur. La bannière teste maintenant le type de `GetStringWidth()` et `GetStringHeight()` et prend une valeur de secours sinon, ce qui la protège aussi en jeu.

### Étape 4 : lancement

```
> luajit tests/run.lua
87 tests, 0 échec
code : 0
> luajit tests/syntax.lua
OK
code : 0
```

Aucun BOM (`Banner.lua`, `Notify.lua`, `Slash.lua`, `Locale.lua`, `Data.lua` commencent par `6c 6f 63`). Aucun `OnUpdate` ni `SendChatMessage`. Le test des globaux de `test_core.lua` reste vert : la bannière n'a pas de nom.

### Étape 5 : commit

Message du commit : `feat: alertes chat, bannière et son`.

## En bref

- **File d'alertes.** `Alert` range les items dans une table indexée par `clé\0recette` et programme un seul `C_Timer.After(1, flush)`. `flush` ne garde que les entrées encore prêtes et non annoncées, pose `notified = true`, écrit dans le chat, puis appelle `deliver`.
- **`deliver`** : en combat, les items vont dans la file de combat ; sinon bannière (si activée) puis son. `PLAYER_REGEN_ENABLED` vide cette file en une seule bannière et un seul son.
- **Minuteurs.** `Reschedule` ne fait rien avant `Start`. Ensuite, à chaque `DataChanged`, il annule et recrée un `NewTimer` par échéance future. Le ticker de 30 s est créé une seule fois.
- **Connexion initiale** : résumé 8 s après `PLAYER_ENTERING_WORLD`, puis `Start`. Sur un `/reload` ou un changement de zone : `Start` tout de suite.
- **Son** : `PlaySound(soundKitID, "Master")`, au plus une fois toutes les 10 s (`GetTime`).

## Décisions d'implémentation (non fixées par le plan)

1. **Le résumé de connexion suit la règle de combat du §9.2.** Si la connexion se fait en combat, sa bannière et son son attendent `PLAYER_REGEN_ENABLED`. Le chat part tout de suite.
2. **Doublons filtrés par clé.** Le minuteur d'une échéance et le ticker de 30 s peuvent échoir dans la même seconde : la même recette n'est annoncée qu'une fois.
3. **`/pcd test` passe outre les réglages et l'écart de 10 s** (action volontaire), mais compte comme dernier son.
4. **Nouvel appel à `Banner.Show` pendant l'affichage** : l'animation repart du début, donc avec un fondu d'apparition de 0,3 s. Rien ne s'empile.
5. **`/pcd debug simuler <s>`** accepte de 0 à 7 jours. La confirmation (`Échéance simulée : Arcanite pour Thrall dans 30 s.`) évite exprès les mots « prête sur ». Avec `0`, la recette est prête tout de suite et c'est le ticker (au plus 30 s) qui l'annonce.
6. **Une valeur secrète** renvoyée par `InCombatLockdown` ou `UnitAffectingCombat` compte comme « en combat », comme dans le Scanner.
7. **`/pcd chat off`** coupe aussi les lignes du résumé de connexion. Les confirmations de commandes restent affichées.

## Vérification en jeu (13/12/2026)

L'utilisateur a déroulé la recette ci-dessous : tout fonctionne correctement. Les points de la liste suivante sont donc vérifiés.

## Points à vérifier en jeu (vérifiés le 13/12/2026)

- **Bannière** : position sous le texte de zone, lisibilité, deux lignes au plus (`SetMaxLines`), largeur calculée depuis `GetStringWidth()` (vérifier qu'un texte long ne déborde pas du fond).
- **Animation** : apparition, 6 s d'affichage, disparition. `SetStartDelay` sur la disparition sert de temps d'affichage ; vérifier que la bannière reste bien opaque pendant ce délai.
- **Recette suggérée** : `/pcd debug simuler 30` hors combat ; même chose en combat contre un mannequin, puis sortir du combat ; `/pcd test` ; `/pcd son off` puis `simuler` ; clic gauche (ne fait que fermer tant que la fenêtre de la tâche 8 n'existe pas) et clic droit ; `/reload` sans résumé ; déconnexion puis connexion, résumé au bout d'environ 8 s.
