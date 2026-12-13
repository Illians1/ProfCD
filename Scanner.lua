local ADDON_NAME, ns = ...

-- Lecture des recharges : fusion des trois sources (SPEC §8).
--   A : fenêtre de métier (GetRecipeCooldown), la référence ;
--   B : API des sorts (C_Spell.GetSpellCooldown), secondaire ;
--   C : lancement détecté, estimation par la durée nominale.
-- La première partie contient les fonctions pures de fusion : elles reçoivent
-- l'heure (now, temps serveur ; gameNow, GetTime) et les valeurs lues. La
-- seconde lit l'API du jeu pour le personnage connecté et se branche sur les
-- évènements.
local Data, Util = ns.Data, ns.Util
local Scanner = {}
ns.Scanner = Scanner

local floor, abs = math.floor, math.abs
local IsSecret = Util.IsSecret

-- Écrit readyAt. Une nouvelle échéance future (au-delà de la gigue) remet
-- notified à false. Renvoie true si readyAt a changé.
local function setReadyAt(entry, r, now)
	local old = entry.readyAt
	if r > now and (old == nil or abs(r - old) > Data.TIMING.jitter) then
		entry.notified = false
	end
	entry.readyAt = r
	return r ~= old
end

-- Entrée de la recette, créée si besoin (avec char.recipes).
local function ensureEntry(char, id)
	local recipes = char.recipes
	if type(recipes) ~= "table" then
		recipes = {}
		char.recipes = recipes
	end
	local entry = recipes[id]
	if type(entry) ~= "table" then
		entry = {}
		recipes[id] = entry
	end
	return entry
end

-- §8.0. skillSet = { [skillLine] = true } des métiers du personnage.
-- isKnown(id) : C_SpellBook.IsSpellKnown ; seul un true exact compte.
function Scanner.SyncProfessions(char, skillSet, isKnown)
	-- Ensemble vide : données pas encore prêtes, on ne supprime rien
	-- (point de vigilance 1).
	if type(skillSet) ~= "table" or next(skillSet) == nil then return false end
	local changed = false
	for _, id in ipairs(Data.ORDER) do
		local recipe = Data.RECIPES[id]
		if skillSet[recipe.skillLine] then
			if type(char.recipes) ~= "table" or type(char.recipes[id]) ~= "table" then
				ensureEntry(char, id)
				changed = true
			end
			local known = type(isKnown) == "function" and isKnown(id)
			if not IsSecret(known) and known == true and char.recipes[id].known ~= true then
				char.recipes[id].known = true
				changed = true
			end
		elseif type(char.recipes) == "table" and char.recipes[id] ~= nil then
			char.recipes[id] = nil
			changed = true
		end
	end
	return changed
end

-- §8.1, source A. ok, cd : résultat du pcall de GetRecipeCooldown.
-- Seule source autorisée à déclarer une recette prête ou à raccourcir une échéance.
function Scanner.ApplyRecipe(char, id, info, ok, cd, now)
	if ok == false then return false end
	if type(info) ~= "table" or IsSecret(info) then return false end
	local learned = info.learned
	if IsSecret(learned) then return false end
	if learned == false then
		if type(char.recipes) == "table" and char.recipes[id] ~= nil then
			char.recipes[id] = nil
			return true
		end
		return false
	end
	-- R4 : retour non documenté, type contrôlé.
	if IsSecret(cd) or (cd ~= nil and type(cd) ~= "number") then return false end

	local entry = ensureEntry(char, id)
	local changed = false
	if entry.known ~= true then
		entry.known = true
		changed = true
	end
	if cd ~= nil and cd > 0 then
		if setReadyAt(entry, now + floor(cd), now) then changed = true end
	elseif not (type(entry.readyAt) == "number" and entry.readyAt <= now) then
		-- Prête. Une entrée déjà prête garde son readyAt (et son notified).
		if setReadyAt(entry, now, now) then changed = true end
	end
	if entry.source ~= "recipe" then
		entry.source = "recipe"
		changed = true
	end
	entry.updatedAt = now
	return changed
end

-- §8.2, source B. Renvoie "updated", "unchanged" ou "deferred" (valeur secrète).
-- Ne déclare jamais une recette prête et ne raccourcit pas une échéance, sauf
-- l'estimation de la source C (R1).
function Scanner.ApplySpell(entry, info, now, gameNow)
	if info == nil then return "unchanged" end
	if IsSecret(info) then return "deferred" end
	if type(info) ~= "table" then return "unchanged" end
	local startTime, duration, isActive = info.startTime, info.duration, info.isActive
	local remaining = info.timeUntilEndOfStartRecovery
	if IsSecret(startTime) or IsSecret(duration) or IsSecret(isActive) or IsSecret(remaining) then
		return "deferred"
	end
	if isActive ~= true or type(duration) ~= "number" or duration <= Data.TIMING.minSpellDuration then
		return "unchanged"
	end
	-- Temps restant : le champ du jeu s'il existe, sinon startTime corrigé
	-- (il peut dépasser GetTime(), voir Data.GETTIME_WRAP).
	local left
	if type(remaining) == "number" then
		left = remaining
	elseif type(startTime) == "number" then
		-- Un début plus éloigné dans le futur qu'une recharge entière est
		-- impossible : c'est le retour à zéro.
		local s = startTime
		if s - gameNow > duration then s = s - Data.GETTIME_WRAP end
		left = s + duration - gameNow
	else
		return "unchanged"
	end
	local r = now + floor(left + 0.5)
	if r <= now then return "unchanged" end
	local old = entry.readyAt
	if not (type(old) ~= "number" or entry.source == "cast" or r > old + Data.TIMING.jitter) then
		return "unchanged"
	end
	setReadyAt(entry, r, now)
	entry.known = true
	entry.source = "spell"
	entry.updatedAt = now
	return "updated"
end

-- §8.3, source C : lancement réussi, échéance estimée par la durée nominale.
function Scanner.ApplyCast(char, id, now)
	local recipe = Data.RECIPES[id]
	if not recipe then return false end
	local entry = ensureEntry(char, id)
	entry.known = true
	entry.readyAt = now + recipe.duration
	entry.source = "cast"
	entry.updatedAt = now
	entry.notified = false
	return true
end

---------------------------------------------------------------------------
-- Lecture en jeu (personnage connecté) et branchement sur les évènements
---------------------------------------------------------------------------

local Core = ns.Core
local TIMING = Data.TIMING

-- Lecture de C_Spell différée (combat, valeur secrète) : à refaire dès que possible.
Scanner.pendingSpell = false

-- Entrée du personnage connecté dans la base, ou nil.
local function currentChar()
	local db, key = ns.db, ns.charKey
	if type(db) ~= "table" or type(db.chars) ~= "table" or key == nil then return nil end
	local char = db.chars[key]
	if type(char) ~= "table" then return nil end
	return char
end

-- pcall si fn existe. Renvoie ok, retours.
local function safe(fn, ...)
	if type(fn) ~= "function" then return false end
	return pcall(fn, ...)
end

-- true seulement pour un true exact et non secret.
local function isTrue(v)
	return not IsSecret(v) and v == true
end

-- Valeur lue sous pcall ; nil si l'API manque ou lève une erreur.
local function read(fn, ...)
	local ok, v = safe(fn, ...)
	if ok then return v end
	return nil
end

-- Métier de la fenêtre ouverte, ou nil (fenêtre fermée : 0, constaté en jeu).
local function openProfessionID()
	local TS = C_TradeSkillUI
	local info = read(TS and TS.GetBaseProfessionInfo)
	if type(info) ~= "table" or IsSecret(info) then return nil end
	local id = info.professionID
	if IsSecret(id) or type(id) ~= "number" or id == 0 then return nil end
	return id
end

-- true si la fenêtre ouverte est celle d'un métier suivi.
local function trackedProfessionOpen()
	local id = openProfessionID()
	if not id then return false end
	for _, recipe in pairs(Data.RECIPES) do
		if recipe.skillLine == id then return true end
	end
	return false
end

-- §8.0 : métiers présents.
function Scanner.ScanProfessions()
	local char = currentChar()
	if not char then return end
	local skillSet = {}
	local function pack(...) return { n = select("#", ...), ... } end
	local r = pack(safe(GetProfessions))
	if r[1] then
		-- GetProfessions peut renvoyer des nil entre deux indices : on parcourt tout.
		for i = 2, r.n do
			local index = r[i]
			if index ~= nil and not IsSecret(index) then
				local p = { safe(GetProfessionInfo, index) }
				local skillLine = p[1] and p[8] -- 7e retour de GetProfessionInfo
				if not IsSecret(skillLine) and type(skillLine) == "number" then
					skillSet[skillLine] = true
				end
			end
		end
	end
	local book = C_SpellBook
	local function isKnown(id)
		return read(book and book.IsSpellKnown, id)
	end
	if Scanner.SyncProfessions(char, skillSet, isKnown) then Core.DataChanged() end
end

-- §8.1, source A : fenêtre de métier du joueur.
function Scanner.ScanTradeSkill()
	local char = currentChar()
	local TS = C_TradeSkillUI
	if not char or type(TS) ~= "table" then return end
	if isTrue(read(TS.IsTradeSkillLinked)) or isTrue(read(TS.IsTradeSkillGuild))
		or isTrue(read(TS.IsNPCCrafting)) then
		return
	end
	local professionID = openProfessionID()
	if not professionID then return end
	local now = GetServerTime()
	local changed = false
	for _, id in ipairs(Data.ORDER) do
		-- Hors du métier ouvert, GetRecipeCooldown renvoie nil et learned vaut
		-- false (constaté en jeu) : la recette serait déclarée prête ou supprimée.
		if Data.RECIPES[id].skillLine == professionID then
			local info = read(TS.GetRecipeInfo, id)
			local ok, cd = safe(TS.GetRecipeCooldown, id)
			if Scanner.ApplyRecipe(char, id, info, ok, cd, now) then changed = true end
		end
	end
	if changed then Core.DataChanged() end
end

-- §8.2, source B : API des sorts. Différée en combat ou si la recharge est secrète.
function Scanner.ScanSpells()
	local char = currentChar()
	if not char or type(char.recipes) ~= "table" then return end
	local combat = read(InCombatLockdown)
	if isTrue(combat) or IsSecret(combat) then
		Scanner.pendingSpell = true
		return
	end
	local secrets, spell = C_Secrets, C_Spell
	local now, gameNow = GetServerTime(), GetTime()
	local updated, deferred = false, false
	for _, id in ipairs(Data.ORDER) do
		local entry = char.recipes[id]
		if type(entry) == "table" then
			if isTrue(read(secrets and secrets.ShouldSpellCooldownBeSecret, id)) then
				deferred = true
				break
			end
			local info = read(spell and spell.GetSpellCooldown, id)
			local result = Scanner.ApplySpell(entry, info, now, gameNow)
			if result == "deferred" then
				deferred = true
				break
			elseif result == "updated" then
				updated = true
			end
		end
	end
	Scanner.pendingSpell = deferred
	if updated then Core.DataChanged() end
end

-- §8.3, source C : lancement réussi d'une recette suivie.
function Scanner.OnCast(spellID)
	local char = currentChar()
	if not char then return end
	if Scanner.ApplyCast(char, spellID, GetServerTime()) then Core.DataChanged() end
end

Core.On("PLAYER_ENTERING_WORLD", function()
	Core.Debounce("enter", TIMING.loginSpell, function()
		Scanner.ScanProfessions()
		Scanner.ScanSpells()
	end)
end)

local function onTradeSkill()
	Core.Debounce("trade", TIMING.tradeDebounce, Scanner.ScanTradeSkill)
end
Core.On("TRADE_SKILL_SHOW", onTradeSkill)
Core.On("TRADE_SKILL_LIST_UPDATE", onTradeSkill)
Core.On("TRADE_SKILL_DATA_SOURCE_CHANGED", onTradeSkill)

Core.On("SPELL_UPDATE_COOLDOWN", function()
	Core.Debounce("spell", TIMING.spellDebounce, Scanner.ScanSpells)
end)

Core.OnUnit("UNIT_SPELLCAST_SUCCEEDED", "player", function(unit, castGUID, spellID)
	local readable = not IsSecret(spellID)
	if readable and Data.RECIPES[spellID] then Scanner.OnCast(spellID) end
	-- F9 : C_Spell n'est pas encore à jour ; R2 : tout lancement peut changer
	-- la recharge de l'Arcanite. Clé à part : SPELL_UPDATE_COOLDOWN ne peut pas
	-- avancer cette relecture.
	Core.Debounce("cast", TIMING.castDelay, Scanner.ScanSpells)
	-- Même délai pour la fenêtre de métier : une lecture immédiate risquerait
	-- une valeur pas encore à jour, et A peut déclarer une recette prête.
	if readable and trackedProfessionOpen() then
		Core.Debounce("trade", TIMING.castDelay, Scanner.ScanTradeSkill)
	end
end)

local function retryPending()
	if Scanner.pendingSpell then Scanner.ScanSpells() end
end
Core.On("PLAYER_REGEN_ENABLED", retryPending)
Core.On("ADDON_RESTRICTION_STATE_CHANGED", retryPending)
