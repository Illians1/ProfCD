# ProfessionCD : plan de développement

> **Pour les agents :** sous-skill requis : superpowers:subagent-driven-development (recommandé) ou superpowers:executing-plans, tâche par tâche. Les étapes utilisent des cases à cocher (`- [ ]`).

## Contexte

`SPEC.md` (racine de l'addon) décrit un addon WoW: Forever (interface 16001) qui suit les recharges de Transmutation : Arcanite (17187) et d'Étoffe lunaire (18560) sur tous les personnages du compte, prévient par chat, bannière et son, et liste les temps restants depuis le menu des addons de la minimap ou depuis un bouton placé autour de la minimap. Le dossier de travail ne contient que la spec. Ce plan découpe la livraison du §15 de la spec en tâches courtes. Chaque tâche a ses tests hors jeu (LuaJIT) et se termine par un commit. Un point d'arrêt en jeu (`/pcd debug`) est prévu après la tâche 3 pour lever les incertitudes R1, R2 et R7 avant d'écrire le Scanner.

**Décisions prises avec l'utilisateur (11/12/2026) :**
- Le dossier est `ProfessionCD`, le TOC s'appelle donc `ProfessionCD.toc`. Tout le reste suit la spec : titre « ProfessionCD », `/pcd`, `ProfessionCDDB`, fonctions `ProfessionCD_OnCompartment*`.
- `git init` au début, un commit par tâche.
- Ajout d'un bouton de minimap fait maison, en plus de l'entrée du menu des addons (SPEC.md §10.4, mise à jour le même jour).

**Objectif :** livrer l'addon décrit par SPEC.md, chargeable sans erreur sur Forever 1.60.1, avec des tests automatisés au vert.

**Architecture :** un espace de noms `ns` partagé par 11 fichiers Lua chargés dans l'ordre du TOC. Les fonctions pures (format, tri, fusion des sources, résumé, planification) reçoivent `db`, `now` et les données en paramètres, et sont testées hors jeu. Les fonctions « runtime » lisent l'API WoW et appellent ces fonctions pures. Les modules communiquent via `ns.Core` (évènements, `OnChange`).

**Stack technique :** Lua 5.1 de WoW, aucune bibliothèque. Tests : LuaJIT (`C:\Users\aouid\AppData\Local\Programs\LuaJIT\bin\luajit.exe`, compatible 5.1, déjà dans le PATH), petit harnais maison dans `tests/` (pas de busted, pas de luac sur la machine).

**Spec :** `SPEC.md` à la racine. L'exécutant lit la spec ET ce plan.

## Contraintes globales

- `## Interface: 16001`. Fichier TOC : `ProfessionCD.toc`. Ordre de chargement : `Locale.lua, Data.lua, Util.lua, Core.lua, Scanner.lua, Notify.lua, Banner.lua, MainFrame.lua, Compartment.lua, MinimapButton.lua, Slash.lua`. Chaque tâche ajoute ses fichiers au TOC à leur place dans cet ordre.
- Chaque fichier Lua commence par `local ADDON_NAME, ns = ...`. Ne jamais coder le nom de l'addon en dur (`ADDON_NAME` vaut `"ProfessionCD"`).
- Lua 5.1 strict : pas de `goto`, pas de `require` ni d'`import`, pas de XML, pas de bibliothèque externe.
- Globaux autorisés : `ProfessionCDDB`, `ProfessionCD_OnCompartmentClick`, `ProfessionCD_OnCompartmentEnter`, `ProfessionCD_OnCompartmentLeave`. Plus deux exceptions inévitables : `SLASH_PROFESSIONCD1` (exigé par le système de commandes) et le nom de frame `ProfessionCDFrame` (exigé par `UISpecialFrames`, §10.2). Ajouter des clés dans `SlashCmdList`, `StaticPopupDialogs` et `UISpecialFrames` est permis. Un test vérifie cette liste.
- Temps stockés : `GetServerTime()` uniquement. `GetTime()` sert seulement à convertir les valeurs de `C_Spell`.
- Toute valeur potentiellement secrète passe par `ns.Util.IsSecret(v)` avant comparaison ou calcul.
- Vérifier l'existence d'une API avant de l'appeler. `GetRecipeCooldown` toujours sous `pcall`.
- Pas d'`OnUpdate` permanent (seule exception : pendant le glisser du bouton de minimap, retiré au relâchement). Anti-rebond via `C_Timer.After`. Aucune action protégée. Jamais de `SendChatMessage`.
- Tous les textes visibles sont dans `Locale.lua` (table `ns.L`), en français. Fichiers en UTF-8 sans BOM.
- Le chemin du dossier contient des espaces et des parenthèses. Lancer toutes les commandes depuis la racine de l'addon (le dossier de travail), avec des chemins relatifs.
- Tests : `luajit tests/run.lua` (doit afficher `0 échec`, code de sortie 0) et `luajit tests/syntax.lua`.
- Messages de commit : se terminent par `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Si une sortie de `/pcd debug` contredit une hypothèse de la spec : s'arrêter et demander à l'utilisateur.
- Ne pas lire ni reprendre le code des addons voisins (`..\CraftTracker` est « All Rights Reserved »).

## Points de vigilance (non couverts par la spec, testés dans la tâche indiquée)

1. **`GetProfessions()` vide au chargement** (données pas encore prêtes) : ne supprimer aucune entrée, sinon un alchimiste perd ses données. Testé tâche 4.
2. **Noms accentués dans la bannière tronquée** (« Jaïna ») : couper sur une frontière de caractère UTF-8, jamais au milieu d'un octet multiple. Testé tâche 1.
3. **Doublon à la connexion** : une recette prête doit apparaître dans le résumé, puis ne déclencher aucune alerte « en session » (ni minuteur ni ticker). Testé tâche 7.
4. **`/pcd oublier thrall`** (minuscule) doit trouver `Thrall-Royaume`, et `/pcd oublier lyans` doit trouver « Lyans Minimage » (clé GUID, prénom non ambigu). Testé tâches 2 et 8.
5. **SavedVariables partielles** (clé de réglage manquante, `chars` corrompu) : compléter avec les valeurs par défaut sans écraser les réglages existants. Testé tâche 2.

---

## Carte des fichiers

| Fichier | Rôle | Tâche |
|---|---|---|
| `.gitignore`, `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md` | dépôt, copie de ce plan | 1 |
| `tests/mocks.lua`, `tests/run.lua`, `tests/syntax.lua` | simulacres WoW, harnais, contrôle syntaxique | 1, 2 |
| `Locale.lua`, `Data.lua`, `Util.lua` | textes, constantes, fonctions pures | 1 |
| `ProfessionCD.toc`, `Core.lua` | base, migration, évènements | 2 |
| `Slash.lua` | `/pcd` | 3, 7, 8, 9 |
| `Scanner.lua` | sources A, B, C | 4, 5 |
| `Notify.lua`, `Banner.lua` | résumé, minuteurs, alertes | 6, 7 |
| `MainFrame.lua`, `Compartment.lua` | fenêtre, menu des addons | 8 |
| `MinimapButton.lua` | bouton autour de la minimap | 9 |
| `README.md` | installation, commandes | 10 |

---

### Tâche 1 : dépôt, harnais de tests, Locale, Data, Util

**Fichiers :**
- Créer : `.gitignore`, `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md` (copie de ce plan), `tests/mocks.lua`, `tests/run.lua`, `tests/test_util.lua`, `Locale.lua`, `Data.lua`, `Util.lua`

**Interfaces produites :**
- `tests/mocks.lua` renvoie `M` : `M.reset()` (installe tous les globaux simulés), `M.now` (temps serveur, départ `1765480000`), `M.game` (GetTime, départ `1000`), `M.advance(sec)` (avance les deux horloges et exécute les `C_Timer` échus, dans l'ordre), `M.SECRET` (valeur sentinelle : `issecretvalue(M.SECRET) == true` ; toute arithmétique dessus lève une erreur, ce qui fait échouer un code qui oublie le test), `M.combat` (pilote `InCombatLockdown` et `UnitAffectingCombat`), `M.chat` (lignes reçues par `print` et `DEFAULT_CHAT_FRAME:AddMessage`), `M.sounds` (appels `PlaySound`), `M.spellCD[id]`, `M.recipeInfo[id]`, `M.recipeCD[id]` (nombre, `nil` ou `"error"` pour lever une erreur), `M.professionID`, `M.linked`, `M.guild`, `M.npc`, `M.professions` (liste `{name, skillLine, rank}`), `M.known[id]`, `M.popups` (appels `StaticPopup_Show`), `M.tooltip` (lignes de `GameTooltip`), `M.globalsWritten` (globaux créés pendant `T.load`). Joueur simulé : `UnitName → "Thrall"`, `GetNormalizedRealmName → "Ysondre"`, `UnitClass → "Chaman", "SHAMAN"`. `CreateFrame` renvoie une frame factice : méthodes inconnues sans effet, `SetText`/`GetText`, `Show`/`Hide`/`IsShown` et `RegisterEvent`/`RegisterUnitEvent` fonctionnels, `SetScript` stocké dans `frame.scripts`. `C_Timer.After`, `NewTimer` (avec `:Cancel()`) et `NewTicker` passent par la file de `M.advance`.
- `tests/run.lua` : liste explicite des fichiers `tests/test_*.lua`. Chaque fichier renvoie `function(T)`. `T.test(nom, fn)`, `T.eq(a, b, msg)`, `T.ok(v, msg)`, `T.load(files)` (appelle `M.reset()`, crée `ns = {}`, exécute chaque fichier avec `loadfile(f)("ProfessionCD", ns)`, renvoie `ns, M`). Si `files` vaut `nil`, il lit la liste dans `ProfessionCD.toc`. Pendant `T.load`, un `__newindex` sur `_G` remplit `M.globalsWritten`. Affiche `N tests, K échec(s)` et termine par `os.exit(K == 0 and 0 or 1)`.
- `ns.L` : clés et textes exacts de la spec. `PREFIX="[ProfessionCD]"`, `TITLE="ProfessionCD"`, `ARCANITE="Arcanite"`, `MOONCLOTH="Étoffe lunaire"`, `READY="Prêt"`, `SYNC="À synchroniser"`, `SYNC_TIP="Connecte ce personnage et ouvre sa fenêtre de métier."`, `YOU="(toi)"`, `NO_CHAR="Aucun personnage"`, `LESS_MIN="< 1 min"`, `FMT_MIN="%d min"`, `FMT_HM="%d h %02d min"`, `FMT_DH="%d j %d h"`, `SUMMARY_READY="%s prête : %s"`, `SUMMARY_NEXT="Aucune recharge prête. Prochaine : %s (%s) dans %s."`, `SUMMARY_NO_DATA="Ouvre la fenêtre d'Alchimie ou de Couture de tes personnages pour les enregistrer."`, `SUMMARY_SYNC="À synchroniser : %s"`, `ALERT_ONE="%s prête sur %s."`, `BANNER_MULTI="%d recharges prêtes"`, `TT_READY="Prêtes : %d"`, `TT_NEXT="Prochaine : %s (%s) dans %s"`, `TT_CLICK="Clic : afficher la liste"`, `FORGET_MENU="Oublier ce personnage"`, `FORGET_CONFIRM="Oublier %s ?"`, `RESET_CONFIRM="Effacer toutes les données de ProfessionCD ?"`, plus `HELP_*` (une ligne par commande du §11) et les libellés de `/pcd debug`, rédigés par l'exécutant en français.
- `ns.Data` : `SCHEMA = 1` ; `ORDER = {17187, 18560}` ; `RECIPES[17187] = {id=17187, skillLine=171, duration=169200, label=L.ARCANITE}`, `RECIPES[18560] = {id=18560, skillLine=197, duration=342000, label=L.MOONCLOTH}` ; `DEFAULT_SETTINGS` (le bloc `settings` du §7 tel quel) ; `TIMING = {tradeDebounce=0.5, spellDebounce=1, castDelay=2, loginSpell=3, loginSummary=8, safetyTick=30, soundMinGap=10, minSpellDuration=60, bannerFadeIn=0.3, bannerFadeOut=1, jitter=2}` ; `BANNER_MAX_BYTES = 110`.
- `ns.Util` : `FormatRemaining(seconds) -> string` ; `CharKey(name, realm) -> "Nom-Royaume"` ; `Status(entry, now) -> "sync"|"ready"|"wait", remaining` ; `SortRows(rows, now)` (trie en place des `{name, readyAt}`) ; `Truncate(text, maxBytes) -> string` (sûr en UTF-8, ajoute `…` s'il coupe) ; `JoinNames(list) -> "A, B"` ; `IsSecret(v) -> bool` (`issecretvalue` absent = `false`) ; `ColorName(name, classFile)` (via `RAID_CLASS_COLORS` s'il existe) ; `Print(msg)` (préfixe `L.PREFIX` en couleur, `DEFAULT_CHAT_FRAME:AddMessage`).

- [x] **Étape 1 : préparer le dépôt.** `git init`. `.gitignore` avec `*.bak` et `.vscode/`. Copier ce plan dans `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md`.
- [x] **Étape 2 : écrire `tests/mocks.lua` et `tests/run.lua`** selon les interfaces ci-dessus.
- [x] **Étape 3 : écrire les tests qui échouent** (`tests/test_util.lua`, chargé avec `T.load({"Locale.lua","Data.lua","Util.lua"})`) :

```lua
local F = ns.Util.FormatRemaining
T.eq(F(0), "Prêt"); T.eq(F(-5), "Prêt"); T.eq(F(30), "< 1 min"); T.eq(F(60), "1 min")
T.eq(F(61), "2 min"); T.eq(F(3599), "1 h 00 min"); T.eq(F(3600), "1 h 00 min")
T.eq(F(18720), "5 h 12 min"); T.eq(F(86399), "1 j 0 h"); T.eq(F(86400), "1 j 0 h")
T.eq(F(342000), "3 j 23 h")
-- Status
T.eq(ns.Util.Status({}, 100), "sync"); T.eq(ns.Util.Status({readyAt=100}, 100), "ready")
local s, r = ns.Util.Status({readyAt=160}, 100); T.eq(s, "wait"); T.eq(r, 60)
-- SortRows : prêts d'abord, puis échéance croissante, « À synchroniser » en dernier, puis nom
local rows = {{name="Zed",readyAt=500},{name="Bob"},{name="Ana",readyAt=50},{name="Cid",readyAt=80},{name="Abe",readyAt=500}}
ns.Util.SortRows(rows, 100)  -- ordre attendu : Ana, Cid, Abe, Zed, Bob
-- Truncate (point de vigilance 2)
local t = ns.Util.Truncate("Arcanite : Jaïna, Thrall", 13)  -- couperait au milieu de « ï »
T.ok(#t <= 13 + 3 and t:sub(-3) == "…" and not t:find("[\195][^\128-\191]"))
T.eq(ns.Util.Truncate("court", 110), "court")
T.eq(ns.Util.CharKey("Thrall", "Ysondre"), "Thrall-Ysondre")
```

- [x] **Étape 4 : lancer** `luajit tests/run.lua`. Attendu : échecs (modules absents).
- [x] **Étape 5 : écrire `Locale.lua`, `Data.lua`, `Util.lua`.** `FormatRemaining` : `s <= 0` → Prêt ; `s < 60` → `< 1 min` ; sinon `m = ceil(s/60)`, puis `< 60` → `%d min`, `< 1440` → `%d h %02d min`, sinon `%d j %d h`.
- [x] **Étape 6 : relancer.** Attendu : `0 échec`.
- [x] **Étape 7 : commit** `feat: harnais de tests, textes, constantes et utilitaires`.

---

### Tâche 2 : TOC, Core (base, migration, évènements)

**Fichiers :** créer `ProfessionCD.toc` (bloc du §6.2, liste limitée à `Locale.lua, Data.lua, Util.lua, Core.lua` pour l'instant), `Core.lua`, `tests/syntax.lua`, `tests/test_core.lua`.

**Interfaces :**
- Consomme : `ns.Data.SCHEMA`, `ns.Data.DEFAULT_SETTINGS`, `ns.Data.RECIPES`, `ns.Util.CharKey`.
- Produit :
  - `ns.Core.InitDB(saved) -> db` (pure). Si `saved` n'est pas une table, ou si `schema` n'est pas un nombre ou dépasse `SCHEMA` : base neuve. Sinon : complète `settings` clé par clé (y compris `window`) sans écraser l'existant, retire les `chars` qui ne sont pas des tables et les recettes inconnues ou mal formées, puis fixe `schema = SCHEMA`.
  - `ns.Core.EnsureChar(db, key, info, now) -> char` (`info = {name, realm, class}`, met à jour `lastSeen`, crée `recipes = {}` si besoin).
  - `ns.Core.ForgetChar(db, query) -> removedKey|nil` (pure) : clé exacte, ou nom comparé avec `string.lower` des deux côtés.
  - `ns.Core.On(event, fn)`, `ns.Core.OnUnit(event, unit, fn)` (via `RegisterUnitEvent`), `ns.Core.Fire(event, ...)` (le gestionnaire `OnEvent`, appelable depuis les tests).
  - `ns.Core.Debounce(key, delay, fn)` : un seul appel `fn` après le dernier déclenchement.
  - `ns.Core.OnChange(fn)` et `ns.Core.DataChanged()` : appelle les écouteurs enregistrés (Notify et MainFrame plus tard).
  - État partagé : `ns.db` (posé sur `ADDON_LOADED` de `ADDON_NAME`, avec `ProfessionCDDB = ns.db`) ; `ns.charKey` et `EnsureChar` sur `PLAYER_LOGIN`.
- `tests/syntax.lua` : lit `ProfessionCD.toc`, vérifie `## Interface: 16001`, puis pour chaque fichier listé : `loadfile` sans erreur, première ligne `local ADDON_NAME, ns = ...`, absence de `goto`, `require` et `import(`, et absence de BOM UTF-8. Code de sortie 1 en cas d'échec.

- [x] **Étape 1 : écrire les tests qui échouent** (`tests/test_core.lua`) :

```lua
local db = ns.Core.InitDB(nil); T.eq(db.schema, 1); T.eq(db.settings.soundKitID, 12889); T.eq(type(db.chars), "table")
T.eq(ns.Core.InitDB("x").schema, 1); T.eq(ns.Core.InitDB({schema=99, chars={a={}}}).chars.a, nil)
-- point de vigilance 5
local p = ns.Core.InitDB({schema=1, settings={sound=false}, chars={bad=3, ["A-R"]={name="A", recipes={[17187]={readyAt=5}, [999]={}}}}})
T.eq(p.settings.sound, false); T.eq(p.settings.bannerSeconds, 6); T.eq(p.settings.window.point, "CENTER")
T.eq(p.settings.minimap.angle, 225); T.eq(p.settings.minimap.hide, false)
T.eq(p.chars.bad, nil); T.ok(p.chars["A-R"].recipes[17187]); T.eq(p.chars["A-R"].recipes[999], nil)
-- évènements
ns.Core.Fire("ADDON_LOADED", "ProfessionCD"); T.eq(ProfessionCDDB, ns.db)
ns.Core.Fire("PLAYER_LOGIN"); T.eq(ns.charKey, "Thrall-Ysondre"); T.eq(ns.db.chars["Thrall-Ysondre"].class, "SHAMAN")
-- anti-rebond
local n = 0; for i = 1, 5 do ns.Core.Debounce("k", 0.5, function() n = n + 1 end); M.advance(0.1) end
M.advance(1); T.eq(n, 1)
-- globaux (après T.load() du TOC complet) : M.globalsWritten ⊆ liste autorisée (Contraintes globales)
```

- [x] **Étape 2 : lancer** `luajit tests/run.lua`. Attendu : échecs sur `test_core`.
- [x] **Étape 3 : écrire `Core.lua`, `ProfessionCD.toc`, `tests/syntax.lua`.** Le TOC est en UTF-8 sans BOM, avec `## IconTexture: Interface\Icons\Trade_Alchemy`.
- [x] **Étape 4 : lancer** `luajit tests/run.lua` puis `luajit tests/syntax.lua`. Attendu : `0 échec` et `OK`.
- [x] **Étape 5 : commit** `feat: TOC, base de données et gestion des évènements`.

---

### Tâche 3 : `/pcd help` et `/pcd debug`, puis point d'arrêt en jeu

**Fichiers :** créer `Slash.lua` (ajouté en fin de TOC), `tests/test_slash.lua`.

**Interfaces :**
- Consomme : `ns.Core`, `ns.Util.Print`, `ns.Util.IsSecret`, `ns.Data`.
- Produit : `ns.Slash.Parse(msg) -> cmd, rest` (pure, minuscules, espaces retirés) ; `ns.Slash.handlers[cmd] = fn(rest)` (table que les tâches 7 et 8 complètent) ; `SLASH_PROFESSIONCD1 = "/pcd"`. Commande inconnue → aide. `/pcd` seul → `handlers[""]`, qui affiche l'aide jusqu'à la tâche 8.
- `/pcd debug` affiche, pour le personnage connecté, toutes les valeurs brutes, chacune protégée (`pcall`, test d'existence) :
  - les métiers : `GetProfessions()` puis, pour chacun, nom, skillLine et rang ;
  - `C_TradeSkillUI.GetBaseProfessionInfo()` (`professionID`, `professionName`) et `IsTradeSkillLinked/Guild`, `IsNPCCrafting` ;
  - pour chaque recette : `C_SpellBook.IsSpellKnown`, `C_Secrets.ShouldSpellCooldownBeSecret`, chaque champ de `C_Spell.GetSpellCooldown` avec son `issecretvalue` (une valeur secrète s'affiche `<secret>`, jamais convertie), `GetRecipeCooldown` (les 4 retours ou le message d'erreur, mention « fiable seulement fenêtre ouverte »), `GetRecipeInfo(id).learned`, et les valeurs stockées `readyAt`, `source`, `updatedAt`.

- [x] **Étape 1 : écrire les tests qui échouent :** `Parse("  DEBUG  simuler 30")` → `"debug", "simuler 30"` ; `Parse("")` → `""` ; `handlers.debug("")` avec `M.spellCD[17187] = {startTime=M.SECRET, duration=M.SECRET, isEnabled=true, isActive=true}` ne lève pas d'erreur et `M.chat` contient `<secret>` ; `M.recipeCD[17187] = "error"` ne lève pas d'erreur.
- [x] **Étape 2 : lancer les tests.** Attendu : échecs.
- [x] **Étape 3 : écrire `Slash.lua`, l'ajouter au TOC.**
- [x] **Étape 4 : lancer** `luajit tests/run.lua` et `luajit tests/syntax.lua`. Attendu : verts.
- [x] **Étape 5 : commit** `feat: commandes /pcd aide et /pcd debug`.
- [x] **Étape 6 : POINT D'ARRÊT.** Demander à l'utilisateur, en jeu : vérifier que l'addon n'est pas « périmé », puis lancer `/pcd debug` sur l'alchimiste fenêtre fermée, puis fenêtre d'Alchimie ouverte, idem sur le couturier (et après une autre transmutation si possible, pour R2). Il colle les sorties. Ensuite :
  - skillLine ≠ 171 ou 197 → corriger `ns.Data.RECIPES` ;
  - `GetRecipeCooldown` absente ou erreur fenêtre ouverte → **s'arrêter et demander** ;
  - `C_Spell.GetSpellCooldown` actif fenêtre fermée → R1 résolu, les règles du §8.2 restent inchangées ;
  - icône du menu des addons absente → passer à `## IconAtlas` (R6) ;
  - consigner les constats dans `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md` (section « Constats en jeu »), puis commit.
  - **Reporté par l'utilisateur le 13/12/2026** : la tâche 4 (fonctions pures) a été faite sans attendre, puis le point d'arrêt a été fait le même jour.

#### Constats en jeu (13/12/2026)

Personnage : Lyans Minimage, Alchimie 300 et Couture 300, client en anglais. `/pcd debug` lancé fenêtre fermée, fenêtre d'Alchimie ouverte, puis fenêtre de Couture ouverte.

- **R7 confirmé :** skillLine 171 (Alchemy) et 197 (Tailoring). `Data.RECIPES` ne change pas.
- **R1 résolu :** `C_Spell.GetSpellCooldown` renvoie la recharge des deux recettes même fenêtre fermée, sans valeur secrète. Champs : `activeCategory` (310 pour l'Arcanite), `duration`, `isActive`, `isEnabled`, `isOnGCD`, `modRate`, `startTime`, `timeUntilEndOfStartRecovery`.
- **Contradiction avec le §7 : `startTime` retourné.** `startTime = 4138258.796` alors que `GetTime() = 8199.379`. `startTime − 4294967.296 + duration − GetTime()` donne exactement `timeUntilEndOfStartRecovery` (Arcanite 4292.121 ; Étoffe lunaire 114665.462) et la même valeur que `GetRecipeCooldown` fenêtre ouverte. L'utilisateur a choisi le correctif : `timeUntilEndOfStartRecovery` d'abord, sinon la correction du retour à zéro (`Data.GETTIME_WRAP`). Spec mise à jour.
- **Source A :** fenêtre ouverte, les 4 retours de `GetRecipeCooldown` sont valides (`4244.86, false, 0, 0`). Fenêtre fermée, ou ouverte sur l'autre métier : `nil` et `GetRecipeInfo().learned == false`. Le filtre `professionID == skillLine` de la tâche 5 est indispensable. Fenêtre fermée, `GetBaseProfessionInfo().professionID` vaut 0.
- **Données gardées après fermeture :** une fois la fenêtre de Couture fermée (`professionID 0`), `GetRecipeCooldown(18560)` renvoie encore une valeur juste (113086.47) et `learned == true`. Le jeu garde les données du dernier métier ouvert. La source A doit donc se fier à `professionID`, jamais à la seule présence de ces valeurs.
- **Correctifs vérifiés en jeu :** `/pcd debug` affiche « Lyans Minimage (clé Player-6941-0079497D) ». La formule corrigée redonne exactement `timeUntilEndOfStartRecovery` (2713.123 et 113086.464).
- **`C_SpellBook.IsSpellKnown`** vaut `true` pour les deux recettes. `C_Secrets.ShouldSpellCooldownBeSecret` vaut `false`.
- **Contradiction avec le §7 : pas de royaume.** `GetRealmName()` et `GetNormalizedRealmName()` renvoient `""`. Les noms sont « Prénom Nom » : `UnitName` donne `Lyans`, `GetUnitName("player", true)` donne `Lyans Minimage`, `UnitGUID` donne `Player-6941-0079497D`. Décision de l'utilisateur : clé = GUID, `name` = nom complet, `/pcd oublier` accepte aussi le prénom s'il n'est pas ambigu. Spec mise à jour.
- **R6 :** l'icône s'affiche dans le menu des addons.
- **R2 :** toujours ouvert, pas d'autre transmutation testée. La parade reste en place.
- **Libellés :** l'utilisateur veut le nom du jeu (`C_Spell.GetSpellName`) comme titre des blocs de la fenêtre (§10.2, inchangé). Le chat et la bannière gardent les libellés courts de `Locale.lua`.

---

### Tâche 4 : Scanner, fusion des sources (fonctions pures)

**Fichiers :** créer `Scanner.lua` (après `Core.lua` dans le TOC), `tests/test_scanner_merge.lua`.

**Interfaces produites (toutes pures, `char` = `db.chars[key]`) :**
- `ns.Scanner.SyncProfessions(char, skillSet, isKnown) -> changed`. `skillSet = {[171]=true}`. **Ensemble vide : aucune modification** (point de vigilance 1). Métier présent sans entrée → `{}` ; métier absent → entrée supprimée ; `isKnown(id) == true` → `known = true`.
- `ns.Scanner.ApplyRecipe(char, id, info, ok, cd, now) -> changed` (source A). `ok == false` (erreur du `pcall`) → rien. `info == nil` → rien. `info.learned == false` → entrée supprimée. Sinon `known = true` ; `cd` nombre > 0 → `readyAt = now + floor(cd)` ; `cd` nil ou 0 → prête : `readyAt = now`, sauf si l'entrée est déjà prête (`readyAt <= now`), auquel cas `readyAt` est conservé. `source = "recipe"`, `updatedAt = now`.
- `ns.Scanner.ApplySpell(entry, info, now, gameNow) -> "updated"|"unchanged"|"deferred"` (source B). `info == nil` → `"unchanged"`. `startTime`, `duration` ou `isActive` secret → `"deferred"`, entrée intacte. Si `isActive` et `duration > 60` : `r = now + floor(startTime + duration - gameNow + 0.5)`. On accepte `r` seulement si `r > now` et (`entry.readyAt == nil` ou `entry.source == "cast"` ou `r > entry.readyAt + TIMING.jitter`). Dans ce cas : `known = true`, `source = "spell"`, `updatedAt = now`. Sinon `"unchanged"`.
- `ns.Scanner.ApplyCast(char, id, now)` (source C) : crée l'entrée si besoin, `known = true`, `readyAt = now + RECIPES[id].duration`, `source = "cast"`, `notified = false`.
- Règle commune, dans un utilitaire local `setReadyAt(entry, r, now)` : si `r > now` et que `|r - ancien readyAt| > TIMING.jitter` (ou ancien nil) → `notified = false`.

- [x] **Étape 1 : écrire les tests qui échouent :**

```lua
local S, now = ns.Scanner, 1000000
-- SyncProfessions
local c = {recipes={[18560]={readyAt=5}}}
T.eq(S.SyncProfessions(c, {}, function() end), false); T.ok(c.recipes[18560])           -- vigilance 1
S.SyncProfessions(c, {[171]=true}, function(id) return id == 17187 end)
T.ok(c.recipes[17187].known); T.eq(c.recipes[17187].readyAt, nil); T.eq(c.recipes[18560], nil)
-- A
c = {recipes={}}; S.ApplyRecipe(c, 17187, {learned=true}, true, 3600, now); T.eq(c.recipes[17187].readyAt, now+3600)
S.ApplyRecipe(c, 17187, {learned=true}, true, nil, now); T.eq(c.recipes[17187].readyAt, now)  -- A peut déclarer prête
T.eq(S.ApplyRecipe(c, 17187, {learned=true}, false, nil, now+5), false)                      -- erreur pcall
S.ApplyRecipe(c, 17187, {learned=false}, true, nil, now); T.eq(c.recipes[17187], nil)
-- B
local e = {readyAt=now+100, source="recipe", notified=true}
T.eq(S.ApplySpell(e, {isActive=false, startTime=0, duration=0}, now, 50), "unchanged"); T.eq(e.readyAt, now+100) -- R1
T.eq(S.ApplySpell(e, {isActive=true, startTime=40, duration=30}, now, 50), "unchanged")      -- durée ≤ 60
T.eq(S.ApplySpell(e, {isActive=true, startTime=M.SECRET, duration=M.SECRET}, now, 50), "deferred"); T.eq(e.readyAt, now+100)
T.eq(S.ApplySpell(e, {isActive=true, startTime=0, duration=1000}, now, 50), "updated"); T.eq(e.readyAt, now+950)
T.eq(S.ApplySpell(e, {isActive=true, startTime=0, duration=101}, now, 50), "unchanged")      -- B ne raccourcit pas
e = {readyAt=now+169200, source="cast"}; S.ApplySpell(e, {isActive=true, startTime=50, duration=169198}, now, 50)
T.eq(e.readyAt, now+169198); T.eq(e.source, "spell")                                         -- B remplace l'estimation C
-- C
c = {recipes={}}; S.ApplyCast(c, 18560, now); T.eq(c.recipes[18560].readyAt, now+342000); T.eq(c.recipes[18560].notified, false)
```

- [x] **Étape 2 : lancer.** Attendu : échecs.
- [x] **Étape 3 : implémenter les fonctions pures dans `Scanner.lua`.**
- [x] **Étape 4 : lancer** `luajit tests/run.lua`. Attendu : vert.
- [x] **Étape 5 : commit** `feat: fusion des sources de recharge`.

---

### Tâche 5 : Scanner, branchement sur les évènements

**Fichiers :** modifier `Scanner.lua` ; créer `tests/test_scanner_events.lua`.

**Interfaces :**
- Consomme : `ns.Core.On/OnUnit/Debounce/DataChanged`, `ns.db`, `ns.charKey`, fonctions de la tâche 4.
- Produit : `ns.Scanner.ScanProfessions()`, `ns.Scanner.ScanTradeSkill()` (A), `ns.Scanner.ScanSpells()` (B), `ns.Scanner.OnCast(spellID)` (C), `ns.Scanner.pendingSpell` (bool). Chacune appelle `ns.Core.DataChanged()` si quelque chose a changé.
- Branchements :
  - `PLAYER_ENTERING_WORLD` → après `TIMING.loginSpell` : `ScanProfessions` puis `ScanSpells` ;
  - `TRADE_SKILL_SHOW/LIST_UPDATE/DATA_SOURCE_CHANGED` → `Debounce("trade", 0.5, ScanTradeSkill)`. `ScanTradeSkill` ignore une fenêtre liée, de guilde ou de PNJ, et ne traite que les recettes dont `skillLine == GetBaseProfessionInfo().professionID`. Constaté en jeu : hors de ce métier, `GetRecipeCooldown` renvoie `nil` et `learned == false`, ce qui déclarerait la recette prête ou supprimerait son entrée ;
  - `SPELL_UPDATE_COOLDOWN` → `Debounce("spell", 1, ScanSpells)` ;
  - `OnUnit("UNIT_SPELLCAST_SUCCEEDED", "player")` → si `spellID` n'est pas secret : 17187/18560 → `OnCast` ; dans tous les cas, `ScanSpells` 2 s plus tard (R2), plus `ScanTradeSkill` si la fenêtre du métier correspondant est ouverte ;
  - `PLAYER_REGEN_ENABLED` et `ADDON_RESTRICTION_STATE_CHANGED` → si `pendingSpell`, `ScanSpells` (qui revérifie lui-même le secret).
- `ScanSpells` : si `InCombatLockdown()` ou `C_Secrets.ShouldSpellCooldownBeSecret(id)` vrai (et non secret), ou si `ApplySpell` renvoie `"deferred"` → `pendingSpell = true` et on s'arrête ; sinon `pendingSpell = false`.

- [x] **Étape 1 : écrire les tests qui échouent** (`T.load()` sur le TOC, puis `Fire("ADDON_LOADED","ProfessionCD")` et `Fire("PLAYER_LOGIN")`) :
  1. `M.linked = true`, `Fire("TRADE_SKILL_SHOW")`, `M.advance(1)` → aucune entrée créée.
  2. `M.professionID = 171`, `M.recipeInfo[17187] = {learned=true}`, `M.recipeCD[17187] = 7200`, 5 `TRADE_SKILL_LIST_UPDATE` espacés de 0,1 s, puis `M.advance(1)` → `readyAt == M.now + 7200` (à ±1 s près), et `GetRecipeInfo` appelée une seule fois (compteur dans le mock).
  3. `Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 17187)` → `readyAt == M.now + 169200`, `source == "cast"` ; `M.advance(2.1)` → `ScanSpells` a lu `M.spellCD[17187]`.
  4. `M.combat = true`, `ScanSpells()` → `pendingSpell == true`, base inchangée ; `M.combat = false`, `M.spellCD` actif, `Fire("PLAYER_REGEN_ENABLED")` → base mise à jour, `pendingSpell == false`.
  5. `spellID = M.SECRET` dans `UNIT_SPELLCAST_SUCCEEDED` → aucune erreur, aucun `OnCast`.
- [x] **Étape 2 : lancer.** Attendu : échecs.
- [x] **Étape 3 : implémenter le branchement.**
- [x] **Étape 4 : lancer** `luajit tests/run.lua` et `luajit tests/syntax.lua`. Attendu : verts.
- [x] **Étape 5 : commit** `feat: lecture des recharges en jeu (sources A, B, C)`.

---

### Tâche 6 : Notify, calculs purs

**Fichiers :** créer `Notify.lua` (après `Scanner.lua`), `tests/test_notify_logic.lua`.

**Interfaces produites (pures, un « item » = `{key, name, recipeID}`, listes triées par `Data.ORDER` puis par nom) :**
- `ns.Notify.CollectReady(db, now) -> items` : toutes les recettes prêtes.
- `ns.Notify.CollectDue(db, now) -> items` : prêtes et `notified ~= true`.
- `ns.Notify.ComputeTimers(db, now) -> {{key, recipeID, delay}}` : `delay = readyAt - now + 1` pour les seules échéances futures.
- `ns.Notify.FindNext(db, now) -> {key, name, recipeID, remaining}|nil`.
- `ns.Notify.CountReady(db, now) -> n`.
- `ns.Notify.BuildAlert(items) -> chatLines, bannerText` : chat = une ligne `ALERT_ONE` par item. Bannière : 1 item → la même phrase ; plusieurs → `BANNER_MULTI` + ` · Arcanite : A, B · Étoffe lunaire : C`, passée dans `Util.Truncate(…, Data.BANNER_MAX_BYTES)`.
- `ns.Notify.BuildLoginSummary(db, now) -> {chat = {...}, banner = string|nil, announced = items}`. Une ligne `SUMMARY_READY` par recette ayant des prêts ; sinon `SUMMARY_NEXT` si `FindNext` trouve une échéance ; `SUMMARY_NO_DATA` si aucune entrée de recette dans toute la base ; une ligne `SUMMARY_SYNC` pour les personnages sans `readyAt` (format `Nom (Arcanite)`). `banner` vaut `nil` si rien n'est prêt.

- [x] **Étape 1 : écrire les tests qui échouent.** Base fixe : Thrall (Arcanite prête, `notified=true`), Jaina (Arcanite prête, `notified=false`), Malfurion (Étoffe lunaire, `readyAt = now + 18720`), Uther (Arcanite, sans `readyAt`). Assertions :
  - `#CollectReady == 2`, `#CollectDue == 1` (Jaina) ;
  - `ComputeTimers` ne contient que Malfurion, avec `delay == 18721` ;
  - `FindNext.name == "Malfurion"` ;
  - `summary.chat[1] == "Arcanite prête : Jaina, Thrall"`, et une ligne contient `"À synchroniser : Uther (Arcanite)"` ;
  - `summary.banner` commence par `"2 recharges prêtes · Arcanite : Jaina, Thrall"` ;
  - sans aucun prêt : `"Aucune recharge prête. Prochaine : Étoffe lunaire (Malfurion) dans 5 h 12 min."` ;
  - base vide : `SUMMARY_NO_DATA`, `banner == nil` ;
  - `BuildAlert({{name="Thrall", recipeID=17187}})` → `"Arcanite prête sur Thrall."`.
- [x] **Étape 2 : lancer.** Attendu : échecs.
- [x] **Étape 3 : implémenter.**
- [x] **Étape 4 : lancer.** Attendu : vert.
- [x] **Étape 5 : commit** `feat: calcul du résumé et des alertes`.

---

### Tâche 7 : alertes en jeu, bannière, son, commandes associées

**Fichiers :** modifier `Notify.lua`, `Slash.lua` ; créer `Banner.lua` (après `Notify.lua`) ; créer `tests/test_notify_runtime.lua`.

**Interfaces :**
- Consomme : la tâche 6, `ns.Core.On/OnChange`, `ns.db.settings`.
- Produit :
  - `ns.Banner.Show(text, icon)`, `ns.Banner.Hide()`. Frame unique, créée à la première utilisation, conforme au §9.3 : `UIParent`, strate `HIGH`, `TOP` décalé de -140, largeur max 420, fond `SetColorTexture(0,0,0,0.6)`, icône 24 px, `GameFontNormal`, animation Alpha 0,3 s / `bannerSeconds` / 1 s. Un nouvel appel remplace le texte et relance le chrono. Clic gauche → `ns.MainFrame.Show()` (si présent) + `Hide` ; clic droit → `Hide`.
  - `ns.Notify.Start()` (pose `started = true`, appelle `Reschedule`, lance le ticker de 30 s), `ns.Notify.Reschedule()` (ne fait rien tant que `started` est faux ; annule puis recrée les `C_Timer.NewTimer`), `ns.Notify.CheckDue()`, `ns.Notify.Alert(items)`, `ns.Notify.RunLoginSummary()`, `ns.Notify.Test()`.
  - `PLAYER_ENTERING_WORLD(isInitialLogin)` : si connexion initiale → après 8 s, `RunLoginSummary()` puis `Start()` ; sinon → `Start()` immédiat. `Core.OnChange(Reschedule)`.
  - `Alert` regroupe dans une file vidée par `C_Timer.After(1, flush)`. `flush` : `notified = true` ; lignes de chat si `settings.chat` ; si `InCombatLockdown()` ou `UnitAffectingCombat("player")` → file de combat, sinon bannière (si `settings.banner`) + son. `PLAYER_REGEN_ENABLED` vide la file de combat en **une** bannière et **un** son.
  - Son : `PlaySound(settings.soundKitID, "Master")` si `settings.sound` et au moins 10 s (`GetTime`) depuis le dernier.
  - `RunLoginSummary` : affiche `chat` (si `settings.chat`), bannière et son si `banner`, puis `notified = true` sur `announced`.
  - Slash : `test` (bannière d'exemple et son, même si les réglages les coupent) ; `debug simuler <s>` (première recette présente du personnage, sinon Arcanite : `readyAt = now + s`, `source = "cast"`, `notified = false`, puis `DataChanged`) ; `son|banniere|chat on|off` (confirmation dans le chat).

- [x] **Étape 1 : écrire les tests qui échouent.** Préambule commun : `T.load()`, puis `Fire("ADDON_LOADED","ProfessionCD")`, `Fire("PLAYER_LOGIN")` et `Fire("PLAYER_ENTERING_WORLD", false, true)` pour démarrer Notify (sauf les tests 5 et 6).
  1. Hors combat, `/pcd debug simuler 30`, `M.advance(32)` → une ligne contenant `"prête sur Thrall."`, `#M.sounds == 1`, bannière visible, `notified == true` ; `M.advance(120)` → rien de plus.
  2. `M.combat = true`, deux recettes simulées à 5 s → après échéance, 2 lignes de chat, `#M.sounds == 0`, bannière cachée ; `M.combat = false`, `Fire("PLAYER_REGEN_ENABLED")` → `#M.sounds == 1`, bannière contenant `"2 recharges prêtes"`.
  3. Deux échéances dans la même seconde → une seule bannière, un seul son.
  4. Deux alertes à 5 s d'intervalle → 1 son ; à 11 s → 2 sons.
  5. Point de vigilance 3 : recette prête `notified=false` en base, `Fire("PLAYER_ENTERING_WORLD", true, false)`, `M.advance(40)` → la recette apparaît une seule fois dans `M.chat` (résumé), aucune ligne `"prête sur"`.
  6. `Fire("PLAYER_ENTERING_WORLD", false, true)` (rechargement) → aucune ligne de résumé.
  7. `/pcd son off`, puis alerte → `#M.sounds == 0`. `/pcd test` → bannière visible et 1 son.
  8. `Banner.Show("a")` puis `Banner.Show("b")` → une seule frame créée, texte `"b"`.
- [x] **Étape 2 : lancer.** Attendu : échecs.
- [x] **Étape 3 : implémenter `Banner.lua`, la partie runtime de `Notify.lua` et les commandes.** Ajouter `Notify.lua` et `Banner.lua` au TOC.
- [x] **Étape 4 : lancer** `luajit tests/run.lua` et `luajit tests/syntax.lua`. Attendu : verts.
- [x] **Étape 5 : commit** `feat: alertes chat, bannière et son`.

---

### Tâche 8 : fenêtre de liste, menu des addons, commandes restantes

**Fichiers :** créer `MainFrame.lua` et `Compartment.lua` (ordre du TOC) ; modifier `Slash.lua` ; créer `tests/test_ui.lua`.

**Interfaces :**
- Consomme : `ns.Util.Status/SortRows/FormatRemaining/ColorName`, `ns.Notify.CountReady/FindNext`, `ns.Core.ForgetChar/OnChange/DataChanged`.
- Produit :
  - `ns.MainFrame.BuildRows(db, recipeID, now, currentKey) -> rows` (pure) : `{key, name, class, readyAt, status, remaining, isMe}`, triées par `Util.SortRows`, seulement les personnages qui ont l'entrée.
  - `ns.MainFrame.Show()`, `Hide()`, `Toggle()`, `Refresh()`. La frame s'appelle `ProfessionCDFrame` et est ajoutée à `UISpecialFrames`. Largeur 360, hauteur calculée, déplaçable, position enregistrée dans `settings.window` au relâchement, bouton de fermeture `UIPanelCloseButton`. Deux blocs avec icône (`C_Spell.GetSpellTexture`) et titre (`C_Spell.GetSpellName`, sinon `label`). Lignes : nom en couleur de classe + ` (toi)` ; à droite `Prêt` en vert, le temps restant, ou `À synchroniser` en gris avec l'infobulle `SYNC_TIP`. Bloc vide : `NO_CHAR`. Ticker d'1 s créé dans `OnShow`, annulé dans `OnHide`. `Core.OnChange(Refresh si visible)`.
  - Clic droit sur une ligne → `StaticPopup_Show("PROFESSIONCD_FORGET", name)`. Sur confirmation : `ForgetChar`, puis `DataChanged`. Le texte de la confirmation est `FORGET_CONFIRM` ; `FORGET_MENU` sert d'infobulle de la ligne.
  - `ns.Compartment.FillTooltip(tooltip)` : ajoute titre, `TT_READY`, `TT_NEXT` si `FindNext`, `TT_CLICK` (réutilisé par la tâche 9).
  - Les trois globaux `ProfessionCD_OnCompartmentClick/Enter/Leave`, conformes au §10.1 (`GameTooltip:SetOwner(button, "ANCHOR_LEFT")`, puis `FillTooltip(GameTooltip)` et `Show`).
  - Slash : `""` → `MainFrame.Toggle()` ; `oublier <Nom>` → `ForgetChar` (message de succès avec `char.name`, jamais la clé qui est un GUID, ou message d'introuvable) ; `reset` → `StaticPopup_Show("PROFESSIONCD_RESET")`, qui remplace `ns.db.chars` par `{}` puis appelle `EnsureChar` et `DataChanged`.

- [x] **Étape 1 : écrire les tests qui échouent :**
  1. `BuildRows` sur la base de la tâche 6 avec `currentKey = "Jaina-Ysondre"` → ordre `Jaina, Thrall, Uther` pour l'Arcanite, `rows[1].isMe == true`, `rows[3].status == "sync"`.
  2. Point de vigilance 4 : `ForgetChar(db, "thrall")` → `"Thrall-Ysondre"` ; `ForgetChar(db, "Inconnu")` → `nil`.
  3. `ProfessionCD_OnCompartmentEnter("ProfessionCD", btn)` → `M.tooltip` contient `"Prêtes : 2"` et `"Clic : afficher la liste"` ; `OnCompartmentClick` deux fois → visible puis caché.
  4. `UISpecialFrames` contient `"ProfessionCDFrame"` après le premier `Show`.
  5. `/pcd reset` → `M.popups[1] == "PROFESSIONCD_RESET"`, et la base est intacte tant que la confirmation n'est pas appelée.
  6. Globaux : `T.load()` du TOC complet → `M.globalsWritten` ⊆ liste autorisée (test de la tâche 2, maintenant complet).
- [x] **Étape 2 : lancer.** Attendu : échecs.
- [x] **Étape 3 : implémenter.** Ajouter les fichiers au TOC.
- [x] **Étape 4 : lancer** `luajit tests/run.lua` et `luajit tests/syntax.lua`. Attendu : verts.
- [x] **Étape 5 : commit** `feat: fenêtre de liste et entrée du menu des addons`.

---

### Tâche 9 : bouton de minimap

**Fichiers :** créer `MinimapButton.lua` (entre `Compartment.lua` et `Slash.lua` dans le TOC), `tests/test_minimap.lua` ; modifier `Locale.lua`, `Slash.lua`, `tests/mocks.lua`.

**Interfaces :**
- Consomme : `ns.Compartment.FillTooltip`, `ns.MainFrame.Toggle`, `ns.db.settings.minimap` (`{hide, angle}`, défauts posés par `InitDB` via `DEFAULT_SETTINGS`).
- Produit :
  - `ns.MinimapButton.PositionFromAngle(angleDeg, radius) -> x, y` (pure) : `x = cos(rad) * radius`, `y = sin(rad) * radius`.
  - `ns.MinimapButton.AngleFromCursor(cx, cy, mx, my) -> angleDeg` (pure) : `math.deg(math.atan2(cy - my, cx - mx))` ramené dans `[0, 360)`.
  - `ns.MinimapButton.Create()` (sur `PLAYER_LOGIN`, après `ns.db`), `UpdatePosition()`, `SetShown(bool)`. Bouton conforme au §10.4 : sans nom global, `RegisterForClicks("AnyUp")`, `RegisterForDrag("LeftButton")`. `OnDragStart` pose un `OnUpdate` qui lit `GetCursorPosition()` (divisé par `UIParent:GetEffectiveScale()`) et `Minimap:GetCenter()`, puis met à jour l'angle et la position. `OnDragStop` retire l'`OnUpdate` et enregistre `settings.minimap.angle`. `OnEnter` : `GameTooltip:SetOwner(self, "ANCHOR_LEFT")`, `Compartment.FillTooltip`, puis `L.TT_DRAG`. `OnLeave` cache l'infobulle.
  - `L.TT_DRAG = "Glisser : déplacer le bouton"`, `L.MINIMAP_ON` et `L.MINIMAP_OFF` (confirmations), `HELP_MINIMAP`.
  - Slash : `minimap on|off` → `settings.minimap.hide`, puis `SetShown`.
  - Mocks : `Minimap` (frame factice, `GetWidth() → 140`, `GetCenter() → 500, 500`), `GetCursorPosition()` piloté par `M.cursor = {x, y}`, `UIParent:GetEffectiveScale() → 1`.

- [x] **Étape 1 : écrire les tests qui échouent :**

```lua
local B = ns.MinimapButton
local x, y = B.PositionFromAngle(0, 80);  T.ok(math.abs(x - 80) < 1e-6 and math.abs(y) < 1e-6)
x, y = B.PositionFromAngle(90, 80);       T.ok(math.abs(x) < 1e-6 and math.abs(y - 80) < 1e-6)
T.eq(B.AngleFromCursor(500, 600, 500, 500), 90); T.eq(B.AngleFromCursor(400, 500, 500, 500), 180)
T.eq(B.AngleFromCursor(500, 400, 500, 500), 270)                     -- jamais négatif
-- après T.load(), ADDON_LOADED, PLAYER_LOGIN :
-- glisser : M.cursor = {x=600, y=500}, appeler scripts.OnDragStart, puis l'OnUpdate posé, puis OnDragStop
--   → settings.minimap.angle == 0, et le bouton n'a plus d'OnUpdate
-- clic : scripts.OnClick(btn, "LeftButton") → fenêtre visible ; une seconde fois → cachée
-- /pcd minimap off → settings.minimap.hide == true, bouton caché ; on → visible
-- survol : M.tooltip contient "Glisser : déplacer le bouton"
-- globaux : M.globalsWritten ⊆ liste autorisée (aucun nouveau global)
```

- [x] **Étape 2 : lancer.** Attendu : échecs.
- [x] **Étape 3 : implémenter `MinimapButton.lua`, les textes, la commande et les mocks.** Ajouter le fichier au TOC.
- [x] **Étape 4 : lancer** `luajit tests/run.lua` et `luajit tests/syntax.lua`. Attendu : verts.
- [x] **Étape 5 : commit** `feat: bouton de minimap`.

---

### Tâche 10 : finition et remise

**Fichiers :** créer `README.md` ; relire tous les fichiers.

- [x] **Étape 1 : écrire `README.md`** en français : installation (copier le dossier `ProfessionCD` dans `World of Warcraft\_forever_\Interface\AddOns`), le tableau des commandes du §11, le lancement des tests (`luajit tests/run.lua`, `luajit tests/syntax.lua`).
- [x] **Étape 2 : relire contre la spec.** Relire contre les §13 (règles de code) et §14.3 (critères d'acceptation), et passer `grep` sur `SendChatMessage`, `OnUpdate`, `goto`, `require`, `GetTime()` (usages limités à `C_Spell` et au son) et sur tout texte français écrit en dehors de `Locale.lua`.
- [x] **Étape 3 : lancer** `luajit tests/run.lua` et `luajit tests/syntax.lua`. Attendu : `0 échec` et `OK`. Coller la sortie dans le compte rendu.
- [x] **Étape 4 : commit** `docs: README et finition`.
- [ ] **Étape 5 : remise à l'utilisateur.** Lui demander de dérouler la recette en jeu du §14.2 (étapes 1 à 10) et de rapporter toute erreur Lua (`/console scriptErrors 1`). Signaler en particulier les textures du bouton de minimap à vérifier (icône, bordure, surbrillance).

---

## Vérification de bout en bout

1. `luajit tests/run.lua` → `0 échec`. `luajit tests/syntax.lua` → `OK`.
2. En jeu : point d'arrêt de la tâche 3 (`/pcd debug`), puis recette complète du §14.2 après la tâche 10 : chargement sans « périmé », transmutation avec une échéance d'environ 47 h, `/reload` sans résumé, connexion d'un autre personnage avec résumé, `/pcd debug simuler 30` hors et en combat, survol et clic dans le menu des addons, Échap, bouton de minimap (clic, glisser, position conservée après `/reload`, `/pcd minimap off`/`on`).
3. Cocher les critères d'acceptation du §14.3.
