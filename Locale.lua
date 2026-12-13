local ADDON_NAME, ns = ...

-- Tous les textes visibles de l'addon (français uniquement).
local L = {}
ns.L = L

-- Général
L.PREFIX = "[ProfessionCD]"
L.TITLE = "ProfessionCD"
L.ARCANITE = "Arcanite"
L.MOONCLOTH = "Étoffe lunaire"

-- États et temps restant
L.READY = "Prêt"
L.SYNC = "À synchroniser"
L.SYNC_TIP = "Connecte ce personnage et ouvre sa fenêtre de métier."
L.YOU = "(toi)"
L.NO_CHAR = "Aucun personnage"
L.LESS_MIN = "< 1 min"
L.FMT_MIN = "%d min"
L.FMT_HM = "%d h %02d min"
L.FMT_DH = "%d j %d h"

-- Résumé de connexion
L.SUMMARY_READY = "%s prête : %s"
L.SUMMARY_WAIT = "%s : %s dans %s" -- recette : personnage dans temps restant
L.SUMMARY_NO_DATA = "Ouvre la fenêtre d'Alchimie ou de Couture de tes personnages pour les enregistrer."
L.SUMMARY_SYNC = "À synchroniser : %s"
L.SYNC_ITEM = "%s (%s)" -- personnage (recette)

-- Alertes
L.ALERT_ONE = "%s prête sur %s."
L.BANNER_MULTI = "%d recharges prêtes"
L.BANNER_SEP = " · "
L.BANNER_GROUP = "%s : %s" -- recette : noms

L.TEST_BANNER = "Exemple : Arcanite prête sur %s."

-- Réglages (/pcd son|banniere|chat on|off)
L.SOUND_ON = "Son activé."
L.SOUND_OFF = "Son coupé."
L.BANNER_ON = "Bannière activée."
L.BANNER_OFF = "Bannière coupée."
L.CHAT_ON = "Messages de chat activés."
L.CHAT_OFF = "Messages de chat coupés (le résumé de connexion et les alertes ne s'affichent plus dans le chat)."

-- /pcd debug simuler
L.SIMULATE_DONE = "Échéance simulée : %s pour %s dans %d s."
L.SIMULATE_NO_CHAR = "Personnage pas encore chargé, réessaie dans quelques secondes."

-- Infobulle du menu des addons
L.TT_RECIPE_VALUE = "%s (%s)" -- état ou temps restant (personnages)
L.TT_CLICK = "Clic : afficher la liste"

-- Bouton de minimap (/pcd minimap on|off)
L.TT_DRAG = "Glisser : déplacer le bouton"
L.MINIMAP_ON = "Bouton de minimap affiché."
L.MINIMAP_OFF = "Bouton de minimap caché."

-- Fenêtre et confirmations
L.FORGET_MENU = "Oublier ce personnage"
L.FORGET_CONFIRM = "Oublier %s ?"
L.RESET_CONFIRM = "Effacer toutes les données de ProfessionCD ?"
L.TT_RIGHT_CLICK = "Clic droit : %s"
L.FORGET_DONE = "Personnage oublié : %s."
L.FORGET_NOT_FOUND = "Aucun personnage trouvé pour « %s » (ou plusieurs portent ce prénom : donne le nom complet)."
L.RESET_DONE = "Toutes les données ont été effacées."

-- Aide (/pcd help), une ligne par commande
L.HELP_HEADER = "Commandes :"
L.HELP_TOGGLE = "/pcd : ouvre ou ferme la fenêtre"
L.HELP_HELP = "/pcd help : liste des commandes"
L.HELP_TEST = "/pcd test : bannière et son d'exemple"
L.HELP_DEBUG = "/pcd debug : valeurs brutes des recharges du personnage connecté"
L.HELP_SIMULATE = "/pcd debug simuler <secondes> : fausse échéance pour tester les alertes"
L.HELP_SOUND = "/pcd son on|off : active ou coupe le son"
L.HELP_BANNER = "/pcd banniere on|off : active ou coupe la bannière"
L.HELP_CHAT = "/pcd chat on|off : active ou coupe les messages de chat"
L.HELP_MINIMAP = "/pcd minimap on|off : affiche ou cache le bouton de minimap"
L.HELP_FORGET = "/pcd oublier <Nom> : supprime un personnage"
L.HELP_RESET = "/pcd reset : efface toutes les données, après confirmation"

-- /pcd debug
L.DEBUG_HEADER = "Débogage : %s (clé %s)"
L.DEBUG_TIME = "Horloges : GetServerTime %s, GetTime %s"
L.DEBUG_PROFESSIONS = "Métiers (GetProfessions) :"
L.DEBUG_PROFESSION_LINE = "  %s : skillLine %s, rang %s"
L.DEBUG_NO_PROFESSION = "  aucun métier renvoyé"
L.DEBUG_BASE_PROFESSION = "Fenêtre de métier (GetBaseProfessionInfo) : professionID %s, professionName %s"
L.DEBUG_FLAGS = "  IsTradeSkillLinked %s, IsTradeSkillGuild %s, IsNPCCrafting %s"
L.DEBUG_RECIPE = "Recette %s (%d) :"
L.DEBUG_KNOWN = "  C_SpellBook.IsSpellKnown : %s"
L.DEBUG_SHOULD_SECRET = "  C_Secrets.ShouldSpellCooldownBeSecret : %s"
L.DEBUG_SPELL_CD = "  C_Spell.GetSpellCooldown : %s"
L.DEBUG_FIELDS = "champs ci-dessous"
L.DEBUG_SPELL_FIELD = "    %s = %s (issecretvalue : %s)"
L.DEBUG_RECIPE_CD = "  GetRecipeCooldown (fiable seulement fenêtre ouverte) : %s"
L.DEBUG_RECIPE_INFO = "  GetRecipeInfo(id).learned : %s"
L.DEBUG_STORED = "  Stocké : readyAt %s, source %s, updatedAt %s"
L.DEBUG_NO_ENTRY = "  Stocké : aucune entrée"
L.DEBUG_MISSING_API = "API absente : %s"
L.DEBUG_ERROR = "erreur : %s"
L.DEBUG_SECRET = "<secret>"
