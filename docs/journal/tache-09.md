# Journal : tâche 9 (bouton de minimap)

Date : 13/12/2026. Référence : `docs/superpowers/plans/2026-12-11-cooldowns-metiers.md`, tâche 9.

## Objectif

Ajouter le bouton fait maison placé autour de la minimap (§10.4) : clic pour ouvrir ou fermer la fenêtre, glisser le long du bord, infobulle du menu des addons plus `Glisser : déplacer le bouton`. Ajouter aussi la commande `/pcd minimap on|off` (§11).

## Avant de commencer

État de départ : `luajit tests/run.lua` → `105 tests, 0 échec` ; `luajit tests/syntax.lua` → `OK`.

## Déroulé

### Étape 1 : tests écrits avant le code

- `tests/mocks.lua` : `Minimap` (frame factice de 140 px, centre en 500, 500), `GetCursorPosition()` piloté par `M.cursor`. `UIParent:GetEffectiveScale()` renvoyait déjà 1.
- `tests/test_minimap.lua` (10 tests, ajouté à `FILES` dans `tests/run.lua`) :

| Test | Ce qui est vérifié |
|---|---|
| Fonctions pures | `PositionFromAngle` à 0° et 90° ; `AngleFromCursor` → 0, 90, 180, 270 (jamais négatif) |
| Création | à la connexion : bouton sans nom, enfant de `Minimap`, visible, `CENTER` à cos/sin(225°) × 80 |
| Glisser | `OnUpdate` posé seulement pendant le glisser ; le bouton suit le curseur ; angle enregistré seulement au relâchement (90) ; `OnUpdate` retiré |
| Relâchement | la position du curseur est relue au relâchement (angle 0 sans `OnUpdate` intermédiaire) |
| Clic | gauche → fenêtre visible ; droit → cachée |
| `/pcd minimap` | `off` : `hide == true`, bouton caché, confirmation ; `ON` : visible ; argument inconnu : aide |
| `hide = true` en base | bouton caché dès la connexion ; `on` l'affiche à l'angle enregistré (90°) |
| Survol | `ProfessionCD`, `Prêtes : 2`, `Clic : afficher la liste`, `Glisser : déplacer le bouton` ; sortie : infobulle cachée |
| Sans minimap | aucune erreur, `/pcd minimap off/on` compris |
| Globaux | aucun nouveau global, au chargement puis après connexion, glisser, survol, clic et commande |

- `tests/test_slash.lua` : `HELP_MINIMAP` ajouté aux lignes d'aide attendues.

### Étape 2 : premier lancement (échec attendu)

```
> luajit tests/run.lua
ÉCHEC  tests/test_slash.lua > /pcd help liste toutes les commandes
       tests/test_slash.lua:60: ligne d'aide absente : HELP_MINIMAP
ÉCHEC  tests/test_minimap.lua > Fonctions pures : position et angle
       tests/test_minimap.lua:40: attempt to index local 'B' (a nil value)
ÉCHEC  tests/test_minimap.lua > Création à la connexion : bouton sans nom, posé à 225°
       tests/test_minimap.lua:52: attempt to index field 'MinimapButton' (a nil value)
… (11 échecs : 1 dans test_slash.lua, 10 dans test_minimap.lua)
115 tests, 11 échecs
code : 1
```

### Étape 3 : code

- `MinimapButton.lua` (nouveau, dans le TOC entre `Compartment.lua` et `Slash.lua`) : `PositionFromAngle` et `AngleFromCursor` (pures), `Create`, `UpdatePosition`, `SetShown`. Création sur `PLAYER_LOGIN`, après le gestionnaire de `Core` qui pose `ns.db`.
- `Locale.lua` : `TT_DRAG`, `MINIMAP_ON`, `MINIMAP_OFF`, `HELP_MINIMAP`.
- `Slash.lua` : `Slash.Minimap` (`/pcd minimap on|off`), `HELP_MINIMAP` dans l'aide, après `HELP_CHAT` (ordre du §11).

### Étape 4 : lancement

```
> luajit tests/run.lua
115 tests, 0 échec
code : 0
> luajit tests/syntax.lua
OK
code : 0
```

Aucun BOM (les fichiers Lua nouveaux et modifiés commencent par `6c 6f 63`). `OnUpdate` n'apparaît que dans `MinimapButton.lua` (pose au début du glisser, retrait au relâchement). Aucun `SendChatMessage`.

### Étape 5 : commit

Message du commit : `feat: bouton de minimap`.

## Décisions d'implémentation (non fixées par le plan)

1. **Angle enregistré tel quel** (non arrondi), en degrés, dans `settings.minimap.angle`. Pendant le glisser, l'angle courant reste dans une variable locale. Les réglages ne changent qu'au relâchement.
2. **Relâchement** : la position du curseur est relue une dernière fois, puis l'`OnUpdate` est retiré.
3. **Bouton caché par le réglage** : il est créé quand même à la connexion, puis caché. `/pcd minimap on` l'affiche sans recréation.
4. **Infobulle** : aucune pendant un glisser, qui la cache dès qu'il commence.
5. **Disposition** : icône de 20 px en `TOPLEFT` (6, -5), rognée (`SetTexCoord` 0,05–0,95) ; bordure 53 × 53 en `OVERLAY` ancrée `TOPLEFT` ; surbrillance en mode `ADD`. Niveau de la minimap + 8.
6. **Sans `Minimap`** (frame absente) : pas de bouton, aucune erreur. La commande met quand même le réglage à jour.

## Vérification en jeu (13/12/2026)

L'utilisateur a essayé le bouton en jeu : tout est bon. Les points de la liste suivante sont donc vérifiés, textures comprises.

## Points à vérifier en jeu (vérifiés le 13/12/2026)

- Bouton visible sur le bord de la minimap (en bas à gauche par défaut, 225°).
- Textures : icône d'Alchimie, bordure ronde, surbrillance au survol (§10.4 : « à vérifier en jeu »). Alignement de l'icône dans la bordure.
- Infobulle à gauche du bouton, avec `Glisser : déplacer le bouton`.
- Clic gauche et clic droit : ouvre ou ferme la fenêtre.
- Glisser : le bouton suit le curseur le long du bord ; `/reload` → même position.
- `/pcd minimap off` le cache, `/pcd minimap on` le réaffiche ; état conservé après `/reload`.
