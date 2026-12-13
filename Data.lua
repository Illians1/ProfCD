local ADDON_NAME, ns = ...

-- Recettes suivies et constantes de l'addon.
local L = ns.L
local Data = {}
ns.Data = Data

-- Version du schéma de ProfessionCDDB.
Data.SCHEMA = 1

-- Ordre d'affichage des recettes.
Data.ORDER = { 17187, 18560 }

-- duration : recharge nominale Forever en secondes (estimation après un lancement, source C).
Data.RECIPES = {
	[17187] = { id = 17187, skillLine = 171, duration = 169200, label = L.ARCANITE }, -- 47 h, Alchimie
	[18560] = { id = 18560, skillLine = 197, duration = 342000, label = L.MOONCLOTH }, -- 95 h, Couture
}

-- Réglages par défaut (bloc settings du §7 de la spec).
Data.DEFAULT_SETTINGS = {
	chat = true,
	banner = true,
	sound = true,
	soundKitID = 12889, -- SOUNDKIT.ALARM_CLOCK_WARNING_3
	bannerSeconds = 6,
	window = { point = "CENTER", x = 0, y = 0 },
	minimap = { hide = false, angle = 225 }, -- angle en degrés (0 = droite, 90 = haut)
}

-- Délais en secondes.
Data.TIMING = {
	tradeDebounce = 0.5,    -- anti-rebond des évènements TRADE_SKILL_*
	spellDebounce = 1,      -- anti-rebond de SPELL_UPDATE_COOLDOWN
	castDelay = 2,          -- relecture de C_Spell après un lancement (F9)
	loginSpell = 3,         -- première lecture de C_Spell après PLAYER_ENTERING_WORLD
	loginSummary = 8,       -- résumé de connexion
	safetyTick = 30,        -- filet de sécurité des alertes
	soundMinGap = 10,       -- écart minimal entre deux sons
	minSpellDuration = 60,  -- durée minimale d'une recharge lue via C_Spell (exclut le GCD)
	bannerFadeIn = 0.3,
	bannerFadeOut = 1,
	jitter = 2,             -- écart toléré entre deux lectures d'une même échéance
}

-- C_Spell.GetSpellCooldown : startTime est en millisecondes sur 32 bits côté
-- client. Pour une recharge lancée avant le démarrage de l'ordinateur, il
-- « tourne » et dépasse GetTime() : il faut alors retrancher 2^32 ms.
-- Constaté en jeu le 13/12/2026.
Data.GETTIME_WRAP = 4294967.296

-- Longueur maximale (en octets) du texte de la bannière.
Data.BANNER_MAX_BYTES = 110

-- Icône de l'addon (TOC, bannière par défaut, bouton de minimap).
Data.ICON = "Interface\\Icons\\Trade_Alchemy"
