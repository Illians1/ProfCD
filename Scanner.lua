local ADDON_NAME, ns = ...

-- Lecture des recharges : fusion des trois sources (SPEC §8).
--   A : fenêtre de métier (GetRecipeCooldown), la référence ;
--   B : API des sorts (C_Spell.GetSpellCooldown), secondaire ;
--   C : lancement détecté, estimation par la durée nominale.
-- Les fonctions de ce fichier sont pures : elles reçoivent l'heure (now, temps
-- serveur ; gameNow, GetTime) et les valeurs lues. Le branchement sur les
-- évènements arrive à la tâche 5.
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
