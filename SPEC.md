# Spec : addon « ProfessionCD » pour World of Warcraft: Forever

> Document destiné à Claude Code. Rédigé le 11/12/2026.
> Langue de l'addon : français uniquement. Langue du code et des commentaires : libre, commentaires en français de préférence.

## 0. Résumé

Addon léger, sans dépendance externe, qui suit les recharges de **Transmutation : Arcanite** et d'**Étoffe lunaire** pour tous les personnages d'un même compte WoW. Il prévient, dans le chat, par une bannière discrète et par un son, à la connexion et en cours de session, dès qu'une recharge est prête. Un clic sur son entrée dans le menu des addons de la minimap, ou sur son bouton placé autour de la minimap, affiche la liste des temps restants par personnage.

Nom de travail (modifiable) : dossier `ProfessionCD`, titre « ProfessionCD », commande `/pcd`, variable sauvegardée `ProfessionCDDB`.

---

## 1. Contexte cible

- Jeu : **World of Warcraft: Forever** (nom de code « Camelot »), jeu officiel Blizzard sorti le 4 novembre 2026.
- Client : **1.60.1**, numéro d'interface **16001**.
- Forever partage l'architecture d'interface de Retail (API de la 12.1.5) **et les restrictions d'addons de Midnight** (« secret values »).
- Conséquence directe : les API Classic Era (`GetTradeSkillCooldown`, `GetNumTradeSkills`, `GetSpellCooldown` global) **n'existent pas** dans Forever. Utiliser `C_TradeSkillUI`, `C_Spell`, `C_SpellBook`.
- Des addons comparables existent (Craft Tracker, CraftClock, Mastercraft). Ne pas reprendre leur code (Craft Tracker est publié en « All Rights Reserved »).

## 2. Périmètre

### 2.1 Recettes suivies

| Recette | ID sort / recette | Métier (skillLine) | Recharge Forever |
|---|---|---|---|
| Transmutation : Arcanite | 17187 | Alchimie (171) | 47 h = 169 200 s |
| Étoffe lunaire | 18560 | Couture (197) | 95 h = 342 000 s |

Les durées nominales servent **uniquement** d'estimation provisoire juste après un lancement (source C, §8). La valeur de référence est toujours celle lue dans le jeu.

### 2.2 Hors périmètre (v1)

- Autres recharges (Légionite, Salière, transmutations d'essences, Fer en or, etc.).
- Plusieurs comptes WoW (WoW1, WoW2) : les SavedVariables ne sont pas partagées entre eux.
- Plusieurs royaumes : non requis. La clé de stockage contient quand même le royaume.
- LibDBIcon, LibDataBroker, Ace3 (le bouton de minimap est fait maison, §10.4).
- Toute langue autre que le français.
- Partage en guilde, messages d'addon.

## 3. Décisions validées avec l'utilisateur

| Sujet | Décision |
|---|---|
| Approche | Addon maison |
| Moments d'alerte | À la connexion, et en cours de session dès qu'une recharge se termine (y compris celle d'un autre personnage) |
| Canaux | Chat + bannière à l'écran + son |
| Style de l'alerte écran | Bannière discrète en haut de l'écran, qui s'efface seule |
| En combat | Message de chat immédiat ; bannière et son attendent la fin du combat |
| Recettes | Arcanite et Étoffe lunaire uniquement |
| Point d'entrée | Entrée dans le menu des addons de Blizzard (compartiment de la minimap) **et** bouton déplaçable autour de la minimap, masquable par commande (ajout du 11/12/2026) |
| Infos par personnage dans la fenêtre | Temps restant (ou « Prêt ») |
| Comptes et royaumes | Un seul compte WoW, un seul royaume |
| Langue | Français uniquement |

## 4. Faits techniques vérifiés

Sauf mention contraire, vérifiés le 11/12/2026 dans le code de l'interface Blizzard, branche `forever` du miroir `Gethe/wow-ui-source` (commit `733304d`, build 1.60.1 (71346) du 09/12/2026). Claude Code peut refaire ces vérifications en clonant cette branche.

| # | Fait | Où |
|---|---|---|
| F1 | `## Interface: 16001` | Warcraft Wiki, « Patch 1.60.1/API changes » |
| F2 | Suffixe de TOC `_Forever` accepté (alias de `_Camelot`) | Warcraft Wiki, notes de la bêta 4 |
| F3 | `local cooldown, isDayCooldown, charges, maxCharges = C_TradeSkillUI.GetRecipeCooldown(recipeID)`. `cooldown` = secondes restantes, `nil` s'il n'y a pas de recharge. **Fonction absente de la doc générée** (non documentée) mais utilisée par l'UI Blizzard | `Blizzard_ProfessionsTemplates/Blizzard_Professions.lua` (fonction `Professions.IsRecipeOnCooldown`) et `Blizzard_ProfessionsRecipeSchematicForm.lua` l. 568 |
| F4 | `C_TradeSkillUI.GetRecipeInfo(recipeID)` renvoie une table avec notamment `recipeID`, `name`, `learned`, `disabled`, `icon` | `TradeSkillUITypesDocumentation.lua` |
| F5 | `C_TradeSkillUI.GetBaseProfessionInfo()` renvoie `ProfessionInfo` avec `professionID`, `professionName`, `skillLevel`, `maxSkillLevel` | `TradeSkillUITypesDocumentation.lua` |
| F6 | `C_TradeSkillUI.IsTradeSkillLinked()`, `IsTradeSkillGuild()`, `IsNPCCrafting()` existent (fenêtre d'un autre joueur, de guilde, ou de PNJ) | Usages dans `Blizzard_ProfessionsFrame.lua` et `Blizzard_ProfessionsCrafting.lua` |
| F7 | Évènements : `TRADE_SKILL_SHOW`, `TRADE_SKILL_LIST_UPDATE`, `TRADE_SKILL_DATA_SOURCE_CHANGED`, `TRADE_SKILL_CLOSE` | `TradeSkillUIDocumentation.lua` |
| F8 | `C_Spell.GetSpellCooldown(spellID)` renvoie `SpellCooldownInfo` (`startTime`, `duration`, `isEnabled`, `isActive`, `modRate`…), base de temps `GetTime()`, mais `startTime` peut dépasser `GetTime()` de 2³²/1000 s (retour à zéro, constaté en jeu le 13/12/2026) ; sur Forever, le champ `timeUntilEndOfStartRecovery` donne directement le temps restant. Marquée `SecretWhenCooldownsRestricted` : valeurs secrètes pendant un combat, une rencontre, un mode défi ou un match JcJ. `isEnabled` et `isActive` ne sont jamais secrets | `SpellDocumentation.lua`, `SecretPredicatesDocumentation.lua`, Warcraft Wiki |
| F9 | Les valeurs de `C_Spell.GetSpellCooldown` ne sont **pas encore à jour** quand `UNIT_SPELLCAST_SUCCEEDED` se déclenche | Warcraft Wiki, page `C_Spell.GetSpellCooldown` |
| F10 | `UNIT_SPELLCAST_SUCCEEDED` (unitTarget, castGUID, spellID), marqué `SecretWhenUnitSpellCastRestricted`. `SPELL_UPDATE_COOLDOWN` (spellID?, baseSpellID?, category?…) | `UnitDocumentation.lua`, `SpellBookDocumentation.lua` |
| F11 | `issecretvalue`, `canaccessvalue`, `C_Secrets.ShouldSpellCooldownBeSecret(spellID)`, évènement `ADDON_RESTRICTION_STATE_CHANGED`, `InCombatLockdown()` existent | Module API « forever » du Warcraft Wiki, `SecretPredicateAPIDocumentation.lua`, `RestrictedActionsDocumentation.lua` |
| F12 | Compartiment d'addons présent dans Forever (`Blizzard_Minimap/Camelot/AddonCompartment.lua` étend le mixin Retail). Directives TOC : `AddonCompartmentFunc`, `AddonCompartmentFuncOnEnter`, `AddonCompartmentFuncOnLeave`, `IconTexture` ou `IconAtlas`. Appels : `Func(addonName, buttonName)`, `OnEnter(addonName, button)`, `OnLeave(addonName, button)` | `Blizzard_Minimap.toc`, `Mainline/AddonCompartment.lua` (fonction `RegisterAddons`) |
| F13 | `GetProfessions()` renvoie prim1, prim2, puis les secondaires. `GetProfessionInfo(index)` renvoie name, texture, rank, maxRank, numSpells, spellOffset, **skillLine**, … | `Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua`, `Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua` |
| F14 | Existent : `C_SpellBook.IsSpellKnown(spellID)`, `C_Spell.GetSpellName`, `C_Spell.GetSpellTexture`, `GetServerTime()`, `GetNormalizedRealmName()`, `UnitName`, `UnitGUID`, `PlaySound`, `C_Timer.After`, `C_Timer.NewTicker` | Doc générée Forever + module API « forever » du Warcraft Wiki |
| F15 | `SOUNDKIT.ALARM_CLOCK_WARNING_3 = 12889` et `SOUNDKIT.RAID_WARNING = 8959`, fichier chargé dans Forever | `Blizzard_SharedXML/Mainline/SoundKitConstants.lua` |
| F16 | `require` a été renommé `import` dans le Lua de Forever. Ne pas l'utiliser | Warcraft Wiki, notes de la bêta 4 |
| F17 | Durées Forever : Arcanite 47 h, Étoffe lunaire 95 h (1 h de moins que Classic) | timesaver.gg (données Wowhead Forever), kami-labs.fr (données client lues par Warcraft Maps), destructoid |
| F18 | ID 17187 (Arcanite) et 18560 (Étoffe lunaire) | timesaver.gg, citant Wowhead Forever |

## 5. Points non confirmés : parades obligatoires

| # | Incertitude | Parade imposée |
|---|---|---|
| R1 | `C_Spell.GetSpellCooldown(17187 / 18560)` renvoie-t-il la recharge de la recette quand la fenêtre de métier est fermée ? Inconnu | Source secondaire seulement (§8). Elle ne peut **jamais** déclarer une recette prête. **Résolu le 13/12/2026** : la recharge est renvoyée même fenêtre fermée |
| R2 | Recharge partagée entre l'Arcanite et les autres transmutations : sources contradictoires (une catégorie commune de 12 transmutations selon les données client relayées par kami-labs.fr ; « chaque transmutation a sa propre recharge » selon l'addon ProfessionCD ; non confirmé selon timesaver.gg) | Ne rien supposer. Toujours afficher la recharge **effective** de l'Arcanite lue via l'API. Relire après tout `SPELL_UPDATE_COOLDOWN`, tout lancement réussi du joueur et toute ouverture de la fenêtre d'Alchimie |
| R3 | La recharge continue-t-elle hors connexion ? Comportement standard de WoW, mais non testé sur Forever (kami-labs.fr) | Stocker une échéance absolue en temps serveur, et resynchroniser à chaque connexion ou ouverture de métier du personnage |
| R4 | `GetRecipeCooldown` est non documentée, donc susceptible de changer | Appel protégé par `pcall` + contrôle de type des retours |
| R5 | Valeurs secrètes en combat ou en instance | Tester `issecretvalue` avant toute comparaison ou opération. Si secret ou restriction active : différer à `PLAYER_REGEN_ENABLED` ou au passage de `ADDON_RESTRICTION_STATE_CHANGED` à l'état inactif |
| R6 | Icône `Interface\Icons\Trade_Alchemy` supposée présente | **Résolu le 13/12/2026** : l'icône s'affiche dans le menu des addons |
| R7 | skillLine 171 (Alchimie) et 197 (Couture) : valeurs historiques | **Résolu le 13/12/2026** : 171 et 197 confirmés |
| R8 | `isDayCooldown` vrai = la recharge se termine à la réinitialisation quotidienne | `cooldown` reste un nombre de secondes : même traitement |

## 6. Architecture

### 6.1 Fichiers

```
ProfessionCD/
├── ProfessionCD.toc
├── Locale.lua        -- tous les textes FR (table L)
├── Data.lua          -- recettes suivies, constantes
├── Util.lua          -- format du temps, couleurs de classe, clé perso
├── Core.lua          -- initialisation, SavedVariables, migration, évènements
├── Scanner.lua       -- lecture des recharges (sources A, B, C)
├── Notify.lua        -- résumé de connexion, minuteurs, chat, son
├── Banner.lua        -- bannière discrète
├── MainFrame.lua     -- fenêtre de liste
├── Compartment.lua   -- fonctions globales du menu des addons + infobulle
├── MinimapButton.lua -- bouton autour de la minimap
└── Slash.lua         -- /pcd
tests/                -- hors addon (non listé dans le TOC), tests Lua 5.1 des fonctions pures
README.md             -- installation et commandes
```

Pas de XML : toutes les frames sont créées en Lua avec `CreateFrame`. Pas de template de fond externe : fond via une texture `SetColorTexture`.

### 6.2 TOC

```
## Interface: 16001
## Title: ProfessionCD
## Notes: Recharges Arcanite et Étoffe lunaire de tous vos personnages.
## Author: (à compléter)
## Version: 1.0.0
## SavedVariables: ProfessionCDDB
## IconTexture: Interface\Icons\Trade_Alchemy
## AddonCompartmentFunc: ProfessionCD_OnCompartmentClick
## AddonCompartmentFuncOnEnter: ProfessionCD_OnCompartmentEnter
## AddonCompartmentFuncOnLeave: ProfessionCD_OnCompartmentLeave

Locale.lua
Data.lua
Util.lua
Core.lua
Scanner.lua
Notify.lua
Banner.lua
MainFrame.lua
Compartment.lua
MinimapButton.lua
Slash.lua
```

### 6.3 Flux

1. Évènement du jeu → `Scanner` met à jour la base → appelle le rappel interne `ns:OnDataChanged()`.
2. `OnDataChanged` → `Notify` reprogramme les minuteurs ; `MainFrame` se rafraîchit si elle est visible.
3. Minuteur échu → `Notify` → chat + `Banner` + son.

## 7. Modèle de données

`SavedVariables` (partagées entre tous les personnages du compte) :

```lua
ProfessionCDDB = {
  schema = 1,
  settings = {
    chat = true,
    banner = true,
    sound = true,
    soundKitID = 12889,        -- SOUNDKIT.ALARM_CLOCK_WARNING_3
    bannerSeconds = 6,
    window = { point = "CENTER", x = 0, y = 0 },
    minimap = { hide = false, angle = 225 },  -- angle en degrés (0 = droite, 90 = haut)
  },
  chars = {
    ["Player-6941-0079497D"] = {   -- UnitGUID("player")
      name = "Prénom Nom",     -- GetUnitName("player", true), sinon UnitName
      realm = nil,             -- royaume s'il existe (vide sur Forever)
      class = "MAGE",          -- classFile, pour la couleur
      lastSeen = 1765480000,   -- GetServerTime()
      recipes = {
        [17187] = {
          known = true,        -- true | nil (métier présent, recette non confirmée)
          readyAt = 1765650000,-- temps serveur de fin de recharge ; nil = jamais lu
          source = "recipe",   -- "recipe" (A) | "spell" (B) | "cast" (C)
          updatedAt = 1765480000,
          notified = false,    -- alerte « prête » déjà émise pour ce readyAt
        },
      },
    },
  },
}
```

Règles :

- Clé personnage : `UnitGUID("player")`. Forever n'a pas de royaume (`GetRealmName()` et `GetNormalizedRealmName()` renvoient `""`) et deux personnages peuvent avoir le même prénom. Secours si le GUID manque : `Nom-Royaume`, ou le nom seul si le royaume est vide.
- Entrée de recette absente = le personnage n'a pas le métier ou ne connaît pas la recette → non affiché.
- `readyAt` est toujours en temps serveur (`GetServerTime()`).
  - Depuis `GetRecipeCooldown` : `readyAt = GetServerTime() + cooldown`.
  - Depuis `C_Spell` : `readyAt = GetServerTime() + restant`, avec `restant = info.timeUntilEndOfStartRecovery` s'il existe ; sinon `info.startTime + info.duration - GetTime()`, après avoir retiré 4294967.296 à `startTime` s'il dépasse `GetTime()` de plus de `duration`.
- État affiché :
  - `readyAt == nil` → « À synchroniser » ;
  - `readyAt <= GetServerTime()` → « Prêt » ;
  - sinon → temps restant.
- Dès que `readyAt` passe dans le futur (nouvelle recharge) : `notified = false`.
- Migration : si `schema` est absent ou plus ancien, migrer ou réinitialiser proprement sans erreur Lua.

## 8. Lecture des recharges

Seul le personnage connecté est lu. Les autres personnages viennent de la base.

### 8.0 Métiers présents (à chaque connexion)

`GetProfessions()` + `GetProfessionInfo()` → ensemble des skillLine du personnage.

- Métier présent et aucune entrée pour la recette → créer l'entrée avec `known = nil`, `readyAt = nil`.
- Métier absent → supprimer l'entrée de la recette.
- Si `C_SpellBook.IsSpellKnown(id)` renvoie `true` → `known = true`. Un `false` ne change rien (fiabilité inconnue pour les recettes).

### 8.1 Source A : fenêtre de métier (référence)

- Déclencheurs : `TRADE_SKILL_SHOW`, `TRADE_SKILL_LIST_UPDATE`, `TRADE_SKILL_DATA_SOURCE_CHANGED`, avec anti-rebond de 0,5 s.
- Ignorer si `IsTradeSkillLinked()`, `IsTradeSkillGuild()` ou `IsNPCCrafting()` renvoie vrai.
- Ne traiter que les recettes du métier ouvert : `C_TradeSkillUI.GetBaseProfessionInfo().professionID` doit valoir le skillLine de la recette.
- Pour chaque recette concernée :
  1. `info = C_TradeSkillUI.GetRecipeInfo(id)`. Si `nil` → ne rien changer.
  2. Si `info.learned == false` → supprimer l'entrée.
  3. Sinon `known = true`, `cd = GetRecipeCooldown(id)` (avec `pcall`).
  4. `cd` nombre > 0 → `readyAt = now + cd`. `cd` nil ou 0 → `readyAt = now` (prête).
  5. `source = "recipe"`, `updatedAt = now`.
- La source A est la **seule** autorisée à déclarer une recette prête ou à raccourcir une échéance.

### 8.2 Source B : API des sorts (secondaire)

- Déclencheurs : `PLAYER_ENTERING_WORLD` + 3 s ; `SPELL_UPDATE_COOLDOWN` (anti-rebond 1 s) ; 2 s après un `UNIT_SPELLCAST_SUCCEEDED` du joueur (F9) ; `PLAYER_REGEN_ENABLED` si une lecture a été différée.
- Pour chaque recette dont l'entrée existe :
  1. Si `C_Secrets.ShouldSpellCooldownBeSecret(id)` est vrai ou si une restriction est active → différer.
  2. `info = C_Spell.GetSpellCooldown(id)`. Si `nil`, ou si `startTime` / `duration` est secret → ne rien changer.
  3. Si `info.isActive` et `info.duration > 60` → `readyAt = now + restant` (formule du §7), `known = true`, `source = "spell"`.
  4. Sinon → **ne rien changer** (R1 : une absence de recharge ici ne prouve rien).

### 8.3 Source C : détection du lancement

- `UNIT_SPELLCAST_SUCCEEDED` avec `unitTarget == "player"` et `spellID` non secret, égal à 17187 ou 18560.
- Effet immédiat : `known = true`, `readyAt = now + durée nominale` (§2.1), `source = "cast"`, `notified = false`.
- Puis relancer la source B après 2 s, et la source A si la fenêtre du métier est ouverte.
- Pour R2 : tout autre `UNIT_SPELLCAST_SUCCEEDED` du joueur hors restriction relance aussi la source B après 2 s.

## 9. Notifications

### 9.1 Résumé de connexion

- Quand : `PLAYER_ENTERING_WORLD` avec `isInitialLogin == true`, 8 s après (chat prêt) et après la première lecture de la source B. Pas de résumé sur un simple `/reload`.
- Chat, une ligne par recette présente dans la base : ses personnages prêts, sinon sa prochaine échéance (décision de l'utilisateur du 13/12/2026 : les deux recharges sont toujours visibles). Une recette qu'aucun personnage ne possède n'a pas de ligne ; une recette dont tous les personnages sont « À synchroniser » n'a que la ligne de rappel.

  ```
  [ProfessionCD] Arcanite prête : Jaina, Thrall
  [ProfessionCD] Étoffe lunaire : Malfurion dans 5 h 12 min
  ```

- Aucune donnée : `Ouvre la fenêtre d'Alchimie ou de Couture de tes personnages pour les enregistrer.`
- Personnages « À synchroniser » : une ligne de rappel dans le chat, sans bannière.
- Bannière et son : seulement si au moins une recette est prête. Exemple : `3 recharges prêtes · Arcanite : Thrall, Jaina · Étoffe lunaire : Malfurion` (tronquer proprement si trop long).
- Les recettes annoncées passent à `notified = true`.

### 9.2 En cours de session

- Pour chaque couple (personnage, recette) avec `readyAt > now` : `C_Timer.NewTimer(readyAt - now + 1, …)`.
- À chaque `OnDataChanged`, annuler et reprogrammer tous les minuteurs.
- Filet de sécurité : un ticker de 30 s vérifie `readyAt <= now and not notified`.
- À l'échéance : chat `[ProfessionCD] Arcanite prête sur Thrall.` + bannière + son, puis `notified = true`.
- Combat : si `InCombatLockdown()` ou `UnitAffectingCombat("player")`, le message de chat part tout de suite ; bannière et son sont différés à `PLAYER_REGEN_ENABLED`, regroupés en une seule alerte (validé par l'utilisateur, §3).
- Anti-spam : regrouper les alertes de la même seconde ; son au plus une fois toutes les 10 s.

### 9.3 Bannière discrète

- Parent `UIParent`, strate `HIGH`, ancrée en haut au centre, décalage vertical de -140 px (sous le texte de zone).
- Largeur maximale 420 px, une ou deux lignes.
- Fond noir à 60 % d'opacité, fin liseré doré facultatif.
- Icône de la recette à gauche (`C_Spell.GetSpellTexture(id)`, 24 px), texte `GameFontNormal`.
- Animation (`AnimationGroup` de type Alpha) : apparition 0,3 s, affichage `bannerSeconds` (6 s), disparition 1 s.
- Clic gauche : ouvre la fenêtre et ferme la bannière. Clic droit : ferme la bannière.
- Nouvelle alerte pendant l'affichage : remplacer le texte et relancer le chrono, sans empilement.

### 9.4 Son

- `PlaySound(settings.soundKitID, "Master")`. Canal `Master` pour être entendu même si les effets sonores sont coupés.
- Désactivable par commande.

## 10. Menu des addons et fenêtre de liste

### 10.1 Entrée du menu des addons

- `ProfessionCD_OnCompartmentClick(addonName, buttonName)` : ouvre ou ferme la fenêtre (clic gauche comme droit).
- `ProfessionCD_OnCompartmentEnter(addonName, button)` : infobulle `GameTooltip` ancrée sur `button` :
  - titre `ProfessionCD` ;
  - une ligne double par recette présente dans la base (même règle que le résumé de connexion, §9.1) : libellé à gauche ; à droite `Prêt (Jaina, Thrall)` en vert, sinon `3 h 05 min (Malfurion)` pour la prochaine échéance, sinon `À synchroniser (Uther)` en gris ;
  - `Clic : afficher la liste`.
- `ProfessionCD_OnCompartmentLeave` : `GameTooltip:Hide()`.

### 10.2 Fenêtre

- Environ 360 px de large, hauteur selon le contenu.
- Déplaçable, position sauvegardée. Se ferme avec Échap (ajout à `UISpecialFrames`) et avec un bouton de fermeture.
- Titre : `ProfessionCD`.
- Deux blocs : `Transmutation : Arcanite` et `Étoffe lunaire`, chacun avec son icône.
- Une ligne par personnage :
  - à gauche, le nom en couleur de classe, suivi de `(toi)` pour le personnage connecté ;
  - à droite, le temps restant : `Prêt` en vert, sinon le format du §10.3, ou `À synchroniser` en gris avec l'infobulle `Connecte ce personnage et ouvre sa fenêtre de métier.`
- Tri : prêts d'abord, puis échéance croissante, puis nom.
- Bloc vide : `Aucun personnage`.
- Rafraîchissement : ticker d'1 s **uniquement** quand la fenêtre est visible.
- Clic droit sur une ligne : `Oublier ce personnage`, avec confirmation (`StaticPopup`).

### 10.3 Format du temps restant (fonction pure `Util.FormatRemaining(seconds)`)

Calcul : `m = ceil(seconds / 60)` minutes, puis jours, heures et minutes.

| Reste | Affichage |
|---|---|
| ≤ 0 | `Prêt` |
| < 1 min | `< 1 min` |
| < 1 h | `12 min` |
| < 1 j | `4 h 05 min` |
| ≥ 1 j | `1 j 4 h` (minutes omises) |

### 10.4 Bouton de minimap

- Fait maison, sans bibliothèque. `CreateFrame("Button", nil, Minimap)`, sans nom global, 31 × 31 px, strate `MEDIUM`, niveau au-dessus de la minimap.
- Apparence classique : icône `Interface\Icons\Trade_Alchemy` (même icône que le TOC, R6) de 20 px, bordure `Interface\Minimap\MiniMap-TrackingBorder`, surbrillance `Interface\Minimap\UI-Minimap-ZoomButton-Highlight`. Textures à vérifier en jeu.
- Position sur le bord de la minimap, définie par `settings.minimap.angle` : `x = cos(angle) * r`, `y = sin(angle) * r`, avec `r = Minimap:GetWidth() / 2 + 10`. Calcul dans des fonctions pures.
- Clic gauche ou droit : ouvre ou ferme la fenêtre (comme le menu des addons).
- Glisser (bouton gauche) : le bouton suit le curseur le long du bord. Un `OnUpdate` est posé au début du glisser et retiré à la fin (seule exception à la règle « pas d'`OnUpdate` permanent »). L'angle est enregistré au relâchement.
- Survol : même infobulle que l'entrée du menu des addons (§10.1), plus une ligne `Glisser : déplacer le bouton`.
- `settings.minimap.hide = true` : bouton caché.

## 11. Commandes

| Commande | Effet |
|---|---|
| `/pcd` | Ouvre ou ferme la fenêtre |
| `/pcd help` | Liste des commandes |
| `/pcd test` | Bannière et son d'exemple |
| `/pcd debug` | Pour le personnage connecté : métiers (nom, skillLine, rang) ; pour chaque recette : `C_SpellBook.IsSpellKnown`, `C_Spell.GetSpellCooldown` (champs + `issecretvalue` de chacun), `C_Secrets.ShouldSpellCooldownBeSecret`, `GetRecipeCooldown` si la fenêtre est ouverte, valeurs stockées (`readyAt`, `source`, `updatedAt`). Sert à trancher R1, R2 et R7 |
| `/pcd debug simuler <secondes>` | Fixe une fausse échéance sur le personnage connecté pour tester les alertes de session |
| `/pcd son on` / `off` | Active ou coupe le son |
| `/pcd banniere on` / `off` | Active ou coupe la bannière |
| `/pcd chat on` / `off` | Active ou coupe les messages de chat |
| `/pcd minimap on` / `off` | Affiche ou cache le bouton de minimap |
| `/pcd oublier <Nom>` | Supprime un personnage |
| `/pcd reset` | Efface toutes les données, après confirmation |

Tous les messages de l'addon commencent par `[ProfessionCD]` (en couleur) et s'affichent localement (`print` ou `DEFAULT_CHAT_FRAME:AddMessage`). Jamais de `SendChatMessage`.

## 12. Textes

Tous les textes visibles sont dans `Locale.lua` (table `L`), en français. Libellés courts fixes pour les recettes : `Arcanite` et `Étoffe lunaire`. Le nom complet du jeu (`C_Spell.GetSpellName`) sert dans les infobulles et les titres de blocs.

## 13. Règles de code

- Lua 5.1 de WoW. Chaque fichier commence par `local ADDON_NAME, ns = ...`.
- Seuls globaux autorisés : `ProfessionCDDB` et les trois fonctions `ProfessionCD_OnCompartment*`.
- Aucune bibliothèque externe, aucun `import` / `require`.
- Tester l'existence d'une API avant de l'appeler (`if C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown then`). `pcall` autour de `GetRecipeCooldown`.
- Jamais de comparaison ni d'opération sur une valeur potentiellement secrète sans test `issecretvalue` préalable.
- Temps stockés : `GetServerTime()` uniquement. `GetTime()` sert seulement à convertir les valeurs de `C_Spell`.
- Anti-rebond via `C_Timer.After` pour les évènements fréquents. Pas d'`OnUpdate` permanent.
- Aucune action protégée.
- Séparer les fonctions pures (format du temps, tri, fusion des sources, calcul du résumé, planification) des appels à l'API WoW, pour pouvoir les tester hors jeu.

## 14. Tests

### 14.1 Automatisés (hors jeu)

Lua 5.1 (ou `busted` s'il est disponible), dans `tests/`, avec des simulacres de `GetServerTime`, `GetTime`, `C_Spell`, `C_TradeSkillUI`, `issecretvalue` :

- `FormatRemaining` : 0, 30, 60, 3 599, 3 600, 86 399, 86 400, 342 000 s.
- Fusion des sources : B ne déclare jamais une recette prête ; A le peut ; C donne `now + durée nominale`.
- Conversion `C_Spell` → `readyAt`.
- Valeur secrète → lecture différée, base inchangée.
- Résumé de connexion : prêts, prochaine échéance, aucune donnée.
- Planification : minuteurs pour les seules échéances futures ; `notified` empêche les doublons.
- Tri de la fenêtre.
- `luac -p` sur tous les fichiers de l'addon.

### 14.2 Recette en jeu (faite par l'utilisateur)

1. Copier le dossier dans `Interface\AddOns` de l'installation Forever, vérifier que l'addon n'est pas « périmé » dans la liste.
2. Sur l'alchimiste : `/pcd debug` fenêtre fermée, puis fenêtre d'Alchimie ouverte. Noter les sorties (R1, R7).
3. Transmuter une Arcanite : vérifier l'échéance (≈ 47 h) dans la fenêtre.
4. Si possible, faire une autre transmutation (essence) et relancer `/pcd debug` (R2).
5. `/reload` : les données persistent, pas de résumé de connexion.
6. Se connecter sur un autre personnage : résumé correct, l'alchimiste apparaît avec son temps restant.
7. `/pcd debug simuler 30` : 30 s plus tard, chat + bannière + son.
8. Même test en combat : chat immédiat, bannière et son à la sortie du combat.
9. Menu des addons : infobulle au survol, clic → fenêtre ; Échap ferme la fenêtre.
10. Bouton de minimap : visible, infobulle, clic → fenêtre ; le glisser autour de la minimap, `/reload` → même position ; `/pcd minimap off` le cache, `on` le réaffiche.

### 14.3 Critères d'acceptation

- [ ] L'addon se charge sans erreur Lua sur Forever 1.60.1 (interface 16001).
- [ ] Ouvrir le métier une fois suffit à enregistrer la recette et sa recharge.
- [ ] Un lancement d'Arcanite ou d'Étoffe lunaire est enregistré sans ouvrir la fenêtre de métier.
- [ ] À la connexion : résumé dans le chat ; bannière + son seulement s'il y a au moins une recette prête.
- [ ] En session : une alerte, une seule, par recette qui devient prête, y compris pour un autre personnage.
- [ ] Aucune erreur ni alerte erronée en combat ou en instance.
- [ ] La fenêtre s'ouvre depuis le menu des addons et depuis le bouton de minimap, dont la position est conservée.
- [ ] La fenêtre liste chaque personnage concerné avec son temps restant, triée, et se met à jour en direct.
- [ ] Les données survivent à `/reload`, à la déconnexion et au changement de personnage.
- [ ] Tous les textes sont en français.
- [ ] Les tests automatisés passent.

## 15. Plan de livraison

1. **Squelette** : TOC, `Locale`, `Data`, `Util`, `Core` (base + migration), `Slash` avec `/pcd help` et `/pcd debug`. L'utilisateur lance `/pcd debug` en jeu et renvoie la sortie.
2. **Lecture** : `Scanner` (sources A, B, C) + persistance.
3. **Alertes** : `Notify`, `Banner`, son, `/pcd test`, `/pcd debug simuler`.
4. **Interface** : `MainFrame` + `Compartment` + `MinimapButton`.
5. **Finition** : tests, relecture, `README.md` (installation, commandes).

Si une sortie de `/pcd debug` contredit une hypothèse de cette spec, s'arrêter et demander avant de continuer.

## 16. Sources

- [Warcraft Wiki : World of Warcraft: Forever](https://warcraft.wiki.gg/wiki/WoW_Forever)
- [Warcraft Wiki : Patch 1.60.1/API changes](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes) (TOC 16001)
- [Warcraft Wiki : Patch 1.60.1/API changes/notes](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes/notes) (secrets, suffixe `_Forever`, `import`)
- [Warcraft Wiki : liste des fonctions de l'API Forever](https://warcraft.wiki.gg/wiki/Module:Wowapi/data/patch/forever/function)
- [Warcraft Wiki : C_Spell.GetSpellCooldown](https://warcraft.wiki.gg/wiki/API_C_Spell.GetSpellCooldown)
- [Gethe/wow-ui-source, branche `forever`](https://github.com/Gethe/wow-ui-source/tree/forever) (code de l'interface Blizzard, build 1.60.1 (71346))
- [Icy Veins : les addons dans WoW Forever](https://www.icy-veins.com/wow-forever/news/addons-in-wow-forever-blizzard-devs-just-addressed-the-big-question/)
- [timesaver.gg : recharges de métiers dans WoW Forever](https://timesaver.gg/blog/wow-forever-profession-cooldowns-gold)
- [kami-labs.fr : transmutations et recharges dans WoW Forever](https://kami-labs.fr/en/wow-forever/transmutation-wow-forever-recharges-de-metiers/)
- [Destructoid : puits de lune et Étoffe lunaire dans WoW Forever](https://www.destructoid.com/every-moonwell-in-wow-forever-where-to-make-mooncloth-for-alliance-and-horde/)
- [CurseForge : Craft Tracker](https://www.curseforge.com/wow/addons/crafttracker) (addon comparable, pour référence fonctionnelle seulement)
