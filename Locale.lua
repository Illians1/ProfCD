local ADDON_NAME, ns = ...

-- Tous les textes visibles de l'addon (français uniquement).
local L = {}
ns.L = L

-- Général
L.PREFIX = "[Cooldowns Métiers]"
L.TITLE = "Cooldowns Métiers"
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
L.SUMMARY_NEXT = "Aucune recharge prête. Prochaine : %s (%s) dans %s."
L.SUMMARY_NO_DATA = "Ouvre la fenêtre d'Alchimie ou de Couture de tes personnages pour les enregistrer."
L.SUMMARY_SYNC = "À synchroniser : %s"

-- Alertes
L.ALERT_ONE = "%s prête sur %s."
L.BANNER_MULTI = "%d recharges prêtes"

-- Infobulle du menu des addons
L.TT_READY = "Prêtes : %d"
L.TT_NEXT = "Prochaine : %s (%s) dans %s"
L.TT_CLICK = "Clic : afficher la liste"

-- Fenêtre et confirmations
L.FORGET_MENU = "Oublier ce personnage"
L.FORGET_CONFIRM = "Oublier %s ?"
L.RESET_CONFIRM = "Effacer toutes les données de Cooldowns Métiers ?"

-- Aide (/cdm aide), une ligne par commande
L.HELP_HEADER = "Commandes :"
L.HELP_TOGGLE = "/cdm : ouvre ou ferme la fenêtre"
L.HELP_HELP = "/cdm aide : liste des commandes"
L.HELP_TEST = "/cdm test : bannière et son d'exemple"
L.HELP_DEBUG = "/cdm debug : valeurs brutes des recharges du personnage connecté"
L.HELP_SIMULATE = "/cdm debug simuler <secondes> : fausse échéance pour tester les alertes"
L.HELP_SOUND = "/cdm son on|off : active ou coupe le son"
L.HELP_BANNER = "/cdm banniere on|off : active ou coupe la bannière"
L.HELP_CHAT = "/cdm chat on|off : active ou coupe les messages de chat"
L.HELP_FORGET = "/cdm oublier <Nom> : supprime un personnage"
L.HELP_RESET = "/cdm reset : efface toutes les données, après confirmation"

-- /cdm debug
L.DEBUG_HEADER = "Débogage : %s"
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
