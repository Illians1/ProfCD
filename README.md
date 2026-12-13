# ProfessionCD

Addon pour World of Warcraft: Forever (interface 16001). Il suit les recharges de Transmutation : Arcanite et d'Étoffe lunaire sur tous les personnages du compte. Quand une recharge se termine, un message s'affiche dans le chat, une bannière apparaît en haut de l'écran et un son est joué. La liste des temps restants s'ouvre depuis le menu des addons de la minimap, depuis le bouton placé autour de la minimap ou avec `/pcd`.

## Installation

1. Copier le dossier `ProfessionCD` dans `World of Warcraft\_forever_\Interface\AddOns`.
2. Lancer le jeu et vérifier, dans la liste des addons de l'écran de sélection des personnages, que ProfessionCD est activé et n'est pas marqué « périmé ».
3. Sur chaque alchimiste et chaque couturier, ouvrir une fois la fenêtre d'Alchimie ou de Couture. L'addon enregistre alors la recette et sa recharge.

Ensuite, une transmutation d'Arcanite ou une Étoffe lunaire est enregistrée au lancement, même fenêtre de métier fermée.

## Commandes

| Commande | Effet |
|---|---|
| `/pcd` | Ouvre ou ferme la fenêtre |
| `/pcd help` | Liste des commandes |
| `/pcd test` | Bannière et son d'exemple |
| `/pcd debug` | Valeurs brutes des recharges du personnage connecté (métiers, `C_Spell`, fenêtre de métier, valeurs stockées) |
| `/pcd debug simuler <secondes>` | Fausse échéance sur le personnage connecté, pour tester les alertes |
| `/pcd son on` / `off` | Active ou coupe le son |
| `/pcd banniere on` / `off` | Active ou coupe la bannière |
| `/pcd chat on` / `off` | Active ou coupe les messages de chat |
| `/pcd minimap on` / `off` | Affiche ou cache le bouton de minimap |
| `/pcd oublier <Nom>` | Supprime un personnage de la liste |
| `/pcd reset` | Efface toutes les données, après confirmation |

`/pcd oublier` accepte le nom complet (« Lyans Minimage ») ou le prénom seul, si un seul personnage le porte. Un clic droit sur une ligne de la fenêtre fait la même chose, après confirmation.

Les messages de l'addon ne s'affichent que dans votre fenêtre de chat. L'addon n'envoie jamais rien dans un canal.

## Fenêtre

Un bloc par recette, avec un personnage par ligne : ceux dont la recette est prête d'abord, puis les autres par échéance. Un personnage marqué « À synchroniser » connaît la recette, mais l'addon n'a pas encore lu sa recharge. Il suffit de se connecter avec lui et d'ouvrir sa fenêtre de métier.

La fenêtre se déplace à la souris et se ferme avec Échap. Le bouton de minimap se déplace en le faisant glisser le long du bord. Les deux positions sont gardées d'une session à l'autre.

## Limites connues

- Une autre transmutation (une essence, par exemple) partage peut-être la recharge de l'Arcanite. Ce n'est pas encore vérifié. Après chaque sort lancé, l'addon relit la recharge deux secondes plus tard.
- En combat, la bannière et le son attendent la fin du combat. Le message de chat s'affiche tout de suite.

## Tests

Les tests tournent hors du jeu, avec LuaJIT (compatible Lua 5.1). Depuis le dossier de l'addon :

```
luajit tests/run.lua
luajit tests/syntax.lua
```

`tests/run.lua` doit afficher `0 échec`. `tests/syntax.lua` vérifie que chaque fichier du TOC compile, commence par `local ADDON_NAME, ns = ...`, n'a pas de BOM et n'utilise ni `goto`, ni `require`, ni `import`. Il doit afficher `OK`.
