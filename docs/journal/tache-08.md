# Journal : tâche 8 (fenêtre de liste, menu des addons, commandes restantes)

Date : 13/12/2026. Référence : `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md`, tâche 8.

## Objectif

Ajouter la fenêtre qui liste les temps restants par personnage (§10.2), l'entrée du menu des addons (§10.1 : les trois fonctions déclarées dans le TOC) et les commandes `/pcd` (ouvre ou ferme la fenêtre), `/pcd oublier <Nom>` et `/pcd reset` (§11).

## Avant de commencer

État de départ : `luajit tests/run.lua` → `87 tests, 0 échec` ; `luajit tests/syntax.lua` → `OK`.

## Déroulé

### Étape 1 : tests écrits avant le code

`tests/test_ui.lua` contient 18 tests, ajoutés à `FILES` dans `tests/run.lua`. La plupart chargent l'addon, simulent `ADDON_LOADED` et `PLAYER_LOGIN`, puis ajoutent la base de la tâche 6 (`tests/fixtures.lua`).

| Test | Ce qui est vérifié |
|---|---|
| Plan 1 | `BuildRows` : Arcanite → Jaina, Thrall, Uther ; `isMe` ; `status == "sync"` ; Étoffe lunaire → Malfurion, 18 720 s ; nom absent → clé |
| Plan 2 (vigilance 4) | `ForgetChar(db, "thrall")` → `Thrall-Ysondre` ; `Inconnu` → `nil` ; l'entrée supprimée est aussi renvoyée |
| Plan 3 | survol du menu des addons : `ProfessionCD`, `Prêtes : 2`, `Prochaine : Étoffe lunaire (Malfurion) dans 5 h 12 min`, `Clic : afficher la liste` ; sortie : infobulle cachée ; deux clics : fenêtre visible puis cachée |
| 3b | infobulle sans base : `Prêtes : 0`, pas de « Prochaine » |
| Plan 4 | `UISpecialFrames` contient `ProfessionCDFrame`, une seule fois après plusieurs ouvertures |
| Plan 5 | `/pcd reset` : popup `PROFESSIONCD_RESET`, base intacte ; après confirmation : seul le personnage connecté reste, ses métiers sont relus, `DataChanged`, message |
| Plan 6 | globaux : seulement la liste autorisée, au chargement puis après ouverture de la fenêtre et `/pcd reset` |
| Contenu | titres « Transmutation : Arcanite » et « Étoffe lunaire » (nom du jeu), icône, couleur de classe, `(toi)`, `Prêt`, `À synchroniser`, `5 h 12 min`, largeur 360 |
| Bloc vide | `Aucun personnage` ; la hauteur diminue avec les lignes |
| Ticker | un minuteur à l'ouverture, aucun après fermeture ; 60 s plus tard : `5 h 11 min` |
| `DataChanged` | rafraîchit la fenêtre visible, pas la fenêtre cachée ; l'ouverture rafraîchit |
| Infobulle de ligne | nom, `SYNC_TIP` pour une ligne à synchroniser, aide au clic droit |
| Clic droit | popup `PROFESSIONCD_FORGET` (nom affiché, clé en `data`) ; clic gauche sans effet ; après confirmation, la ligne disparaît |
| Oubli du connecté | son entrée est recréée (vide) |
| Position | `OnDragStop` enregistre `{CENTER, 172, -99}` ; au rechargement, `SetPoint` reprend les réglages |
| Sans `GetSpellName` | titre `Arcanite`, icône de secours si `GetSpellTexture` lève une erreur |
| `/pcd` | ouvre puis ferme |
| `/pcd oublier` | `thrall` ; `lyans` affiche « Lyans Minimage », jamais le GUID ; inconnu et ambigu : message d'introuvable ; sans argument : aide |

`tests/test_slash.lua` : le test « /pcd seul : aide » vérifie maintenant que `/pcd` seul n'affiche plus l'aide (il ouvre la fenêtre).

### Étape 2 : premier lancement (échec attendu)

```
> luajit tests/run.lua
ÉCHEC  tests/test_slash.lua > Commande inconnue : aide ; /pcd seul : pas d'aide (fenêtre)
       tests/test_slash.lua:74: /pcd seul doit ouvrir la fenêtre, pas l'aide
ÉCHEC  tests/test_ui.lua > 1. BuildRows : tri, isMe, à synchroniser
       tests/test_ui.lua:73: attempt to index field 'MainFrame' (a nil value)
ÉCHEC  tests/test_ui.lua > 2. ForgetChar (vigilance 4)
       tests/test_ui.lua:93: attempt to index local 'char' (a nil value)
ÉCHEC  tests/test_ui.lua > 3. Menu des addons : infobulle et clic
       tests/test_ui.lua:99: attempt to call global 'ProfessionCD_OnCompartmentEnter' (a nil value)
… (19 échecs : 1 dans test_slash.lua, 18 dans test_ui.lua)
105 tests, 19 échecs
code : 1
```

### Étape 3 : code

- `MainFrame.lua` (nouveau, dans le TOC après `Banner.lua`) : `BuildRows` (pure), frame `ProfessionCDFrame` créée à la première ouverture, deux blocs, lignes réutilisées, ticker d'1 s, popup `PROFESSIONCD_FORGET`.
- `Compartment.lua` (nouveau, après `MainFrame.lua`) : `FillTooltip` et les trois fonctions `ProfessionCD_OnCompartment*`.
- `Core.lua` : le corps de `PLAYER_LOGIN` devient `Core.EnsureCurrentChar()` ; `ForgetChar` renvoie aussi l'entrée supprimée ; nouveau `Core.Forget(query)` (oubli dans `ns.db`, recréation du personnage connecté, `DataChanged`), partagé par la commande et le popup.
- `Slash.lua` : `/pcd` → `MainFrame.Toggle()`, `oublier`, `reset`, popup `PROFESSIONCD_RESET`.
- `Locale.lua` : `TT_RIGHT_CLICK`, `FORGET_DONE`, `FORGET_NOT_FOUND`, `RESET_DONE`.
- `Util.lua` : correction de `SortRows`, voir plus bas.

Une correction après le premier lancement du code : `Util.SortRows` (tâche 1) triait aussi les lignes prêtes par échéance passée, donc Thrall (prête depuis 100 s) passait avant Jaina (50 s). Le test du plan attend Jaina, Thrall. Les lignes prêtes affichent toutes « Prêt », donc seul l'ordre alphabétique est lisible : l'échéance ne départage plus que les lignes en attente. Une assertion a été ajoutée dans `tests/test_util.lua`. Le test de la tâche 1 reste valable.

### Étape 4 : lancement

```
> luajit tests/run.lua
105 tests, 0 échec
code : 0
> luajit tests/syntax.lua
OK
code : 0
```

Aucun BOM (les fichiers Lua nouveaux et modifiés commencent par `6c 6f 63`). Aucun `OnUpdate` ni `SendChatMessage`. Les chaînes de `MainFrame.lua` et `Compartment.lua` sont toutes des identifiants de l'API (ancres, couches, polices, scripts) : les textes visibles sont dans `Locale.lua`.

### Étape 5 : commit

Message du commit : `feat: fenêtre de liste et entrée du menu des addons`.

## Décisions d'implémentation (non fixées par le plan)

1. **Position enregistrée en `CENTER`.** Au relâchement, le centre de la fenêtre moins le centre de l'écran est enregistré dans `settings.window`, avec `point = "CENTER"`. Le jeu peut choisir une autre ancre pendant le déplacement : ce calcul ne dépend pas de ce choix. Une position plus ancienne avec une autre ancre reste lue telle quelle.
2. **Oublier le personnage connecté** (clic droit ou commande) recrée aussitôt son entrée, vide. Sans elle, le Scanner n'enregistrerait plus rien avant la prochaine connexion.
3. **`/pcd reset`** relit aussi les métiers du personnage connecté (`Scanner.ScanProfessions`) : ses recettes réapparaissent tout de suite, « À synchroniser » jusqu'à la prochaine lecture.
4. **Glisser depuis une ligne** déplace aussi la fenêtre (les lignes captent la souris pour le clic droit et l'infobulle).
5. **Nom ambigu** (`/pcd oublier jaina` avec deux Jaina) : rien n'est supprimé, le message invite à donner le nom complet.
6. **Infobulle du menu des addons** : la prochaine échéance utilise le libellé court (`Étoffe lunaire`), comme l'exemple du §10.1. Le nom du jeu sert aux titres des blocs de la fenêtre.
7. **Fermeture** : bouton `UIPanelCloseButton` dont le clic appelle `MainFrame.Hide()`, et Échap via `UISpecialFrames`.

## Vérification en jeu (13/12/2026)

L'utilisateur a essayé la fenêtre, le menu des addons et les commandes en jeu : concluant. Les points de la liste suivante sont donc vérifiés.

## Points à vérifier en jeu (vérifiés le 13/12/2026)

- **Menu des addons** : survol (infobulle à gauche du bouton), clic gauche et clic droit ouvrent ou ferment la fenêtre.
- **Fenêtre** : `/pcd`, Échap, bouton de fermeture ; lisibilité (fond à 80 %, couleurs de classe, `Prêt` en vert, `À synchroniser` en gris) ; le temps restant défile à l'œil (ticker d'1 s).
- **Déplacement** : glisser la fenêtre (par le titre ou une ligne), `/reload`, rouvrir : même position.
- **Clic droit sur une ligne** : popup « Oublier Nom ? », Oui → ligne retirée ; Non → rien.
- **`/pcd reset`** : popup, Oui → seul le personnage connecté reste.
- **Bannière** : le clic gauche ouvre maintenant la fenêtre.
- Textures et polices : `UIPanelCloseButton`, `GameFontNormalLarge`, `GameFontDisable` sont supposées présentes dans Forever (interface Retail).
