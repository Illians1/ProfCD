local ADDON_NAME, ns = ...

-- Notifications : calculs purs (§9.1 et §9.2). Ces fonctions reçoivent db et now,
-- ne modifient jamais la base, et renvoient des « items » { key, name, recipeID }
-- triés par Data.ORDER puis par nom.
local L, Data, Util = ns.L, ns.Data, ns.Util
local Notify = {}
ns.Notify = Notify

local format = string.format

local RANK = {}
for i, id in ipairs(Data.ORDER) do RANK[id] = i end

-- Appelle fn(key, char, recipeID, entry) pour chaque entrée de recette suivie.
local function eachEntry(db, fn)
	local chars = type(db) == "table" and db.chars
	if type(chars) ~= "table" then return end
	for key, char in pairs(chars) do
		if type(char) == "table" and type(char.recipes) == "table" then
			for _, id in ipairs(Data.ORDER) do
				local entry = char.recipes[id]
				if type(entry) == "table" then fn(key, char, id, entry) end
			end
		end
	end
end

local function displayName(key, char)
	local name = char.name
	if type(name) == "string" and name ~= "" then return name end
	return tostring(key)
end

local function itemLess(a, b)
	local ra, rb = RANK[a.recipeID] or 0, RANK[b.recipeID] or 0
	if ra ~= rb then return ra < rb end
	if a.name ~= b.name then return a.name < b.name end
	return tostring(a.key) < tostring(b.key)
end

local function label(recipeID)
	local r = Data.RECIPES[recipeID]
	return r and r.label or tostring(recipeID)
end

local function collect(db, now, onlyDue)
	local items = {}
	eachEntry(db, function(key, char, id, entry)
		if Util.Status(entry, now) == "ready" and not (onlyDue and entry.notified == true) then
			items[#items + 1] = { key = key, name = displayName(key, char), recipeID = id }
		end
	end)
	table.sort(items, itemLess)
	return items
end

-- Toutes les recettes prêtes.
function Notify.CollectReady(db, now)
	return collect(db, now, false)
end

-- Recettes prêtes pas encore annoncées.
function Notify.CollectDue(db, now)
	return collect(db, now, true)
end

-- Un minuteur par échéance future : { key, recipeID, delay }.
function Notify.ComputeTimers(db, now)
	local timers = {}
	eachEntry(db, function(key, char, id, entry)
		local readyAt = entry.readyAt
		if type(readyAt) == "number" and readyAt > now then
			timers[#timers + 1] = { key = key, recipeID = id, delay = readyAt - now + 1 }
		end
	end)
	return timers
end

local function namesOf(items)
	table.sort(items, itemLess)
	local out = {}
	for i, it in ipairs(items) do out[i] = it.name end
	return out
end

-- État de chaque recette présente dans la base, dans l'ordre de Data.ORDER :
-- { recipeID, ready = { noms }, next = { key, name, remaining } | nil, sync = { noms } }.
-- next est l'échéance future la plus proche (à égalité, le nom).
function Notify.RecipeStatus(db, now)
	local byID = {}
	eachEntry(db, function(key, char, id, entry)
		if entry.readyAt ~= nil and type(entry.readyAt) ~= "number" then return end
		local s = byID[id]
		if not s then
			s = { ready = {}, sync = {} }
			byID[id] = s
		end
		local item = { key = key, name = displayName(key, char), recipeID = id }
		local status, remaining = Util.Status(entry, now)
		if status == "ready" then
			s.ready[#s.ready + 1] = item
		elseif status == "sync" then
			s.sync[#s.sync + 1] = item
		else
			item.remaining = remaining
			local best = s.next
			if not best or remaining < best.remaining
				or (remaining == best.remaining and itemLess(item, best)) then
				s.next = item
			end
		end
	end)
	local list = {}
	for _, id in ipairs(Data.ORDER) do
		local s = byID[id]
		if s then
			list[#list + 1] = { recipeID = id, ready = namesOf(s.ready), next = s.next, sync = namesOf(s.sync) }
		end
	end
	return list
end

-- Noms groupés par recette, dans l'ordre de Data.ORDER, en gardant l'ordre des items.
local function groupByRecipe(items)
	local byID = {}
	for _, it in ipairs(items) do
		local list = byID[it.recipeID]
		if not list then list = {}; byID[it.recipeID] = list end
		list[#list + 1] = it.name
	end
	local groups = {}
	for _, id in ipairs(Data.ORDER) do
		if byID[id] then groups[#groups + 1] = { recipeID = id, names = byID[id] } end
	end
	return groups
end

-- Lignes de chat (une par item) et texte de la bannière (nil si aucun item).
function Notify.BuildAlert(items)
	local chat = {}
	for i, it in ipairs(items) do
		chat[i] = format(L.ALERT_ONE, label(it.recipeID), it.name)
	end
	if #items == 0 then return chat, nil end
	if #items == 1 then return chat, chat[1] end
	local parts = { format(L.BANNER_MULTI, #items) }
	for _, g in ipairs(groupByRecipe(items)) do
		parts[#parts + 1] = format(L.BANNER_GROUP, label(g.recipeID), Util.JoinNames(g.names))
	end
	return chat, Util.Truncate(table.concat(parts, L.BANNER_SEP), Data.BANNER_MAX_BYTES)
end

-- Résumé de connexion : { chat = { lignes sans préfixe }, banner = texte|nil, announced = items }.
function Notify.BuildLoginSummary(db, now)
	local chat = {}
	local ready = Notify.CollectReady(db, now)

	local any = false
	local sync = {}
	eachEntry(db, function(key, char, id, entry)
		any = true
		if entry.readyAt == nil then
			sync[#sync + 1] = { key = key, name = displayName(key, char), recipeID = id }
		end
	end)

	if not any then
		chat[1] = L.SUMMARY_NO_DATA
		return { chat = chat, banner = nil, announced = ready }
	end

	-- Une ligne par recette : ses personnages prêts, sinon sa prochaine échéance.
	-- Une recette dont tous les personnages sont à synchroniser n'a que la ligne de rappel.
	for _, s in ipairs(Notify.RecipeStatus(db, now)) do
		if #s.ready > 0 then
			chat[#chat + 1] = format(L.SUMMARY_READY, label(s.recipeID), Util.JoinNames(s.ready))
		elseif s.next then
			chat[#chat + 1] = format(L.SUMMARY_WAIT, label(s.recipeID), s.next.name,
				Util.FormatRemaining(s.next.remaining))
		end
	end

	if #sync > 0 then
		table.sort(sync, itemLess)
		local list = {}
		for i, it in ipairs(sync) do list[i] = format(L.SYNC_ITEM, it.name, label(it.recipeID)) end
		chat[#chat + 1] = format(L.SUMMARY_SYNC, Util.JoinNames(list))
	end

	local banner
	if #ready > 0 then
		local _, b = Notify.BuildAlert(ready)
		banner = b
	end
	return { chat = chat, banner = banner, announced = ready }
end

---------------------------------------------------------------------------
-- En jeu : résumé de connexion, minuteurs, file d'alertes, bannière et son
---------------------------------------------------------------------------

local Core = ns.Core
local TIMING = Data.TIMING
local IsSecret = Util.IsSecret

local started = false     -- résumé passé (ou /reload) : alertes de session actives
local timers = {}         -- minuteurs des échéances futures
local ticker              -- filet de sécurité (TIMING.safetyTick)
local pending = {}        -- "clé\0recette" -> item, vidée par flush
local flushScheduled = false
local combatQueue = {}    -- items dont la bannière et le son attendent la fin du combat
local lastSound           -- GetTime() du dernier son

local function settings()
	local db = ns.db
	if type(db) == "table" and type(db.settings) == "table" then return db.settings end
	return Data.DEFAULT_SETTINGS
end

local function itemID(it)
	return tostring(it.key) .. "\0" .. tostring(it.recipeID)
end

-- Entrée de la base désignée par un item, ou nil.
local function entryOf(it)
	local db = ns.db
	local chars = type(db) == "table" and db.chars
	local char = type(chars) == "table" and chars[it.key]
	local recipes = type(char) == "table" and char.recipes
	local entry = type(recipes) == "table" and recipes[it.recipeID]
	if type(entry) == "table" then return entry end
	return nil
end

-- Appel protégé d'un indicateur du jeu. Une valeur secrète compte comme vraie
-- (même règle que le Scanner pour le combat).
local function flagged(fn, ...)
	if type(fn) ~= "function" then return false end
	local ok, v = pcall(fn, ...)
	if not ok then return false end
	if IsSecret(v) then return true end
	return v == true or v == 1
end

local function inCombat()
	return flagged(InCombatLockdown) or flagged(UnitAffectingCombat, "player")
end

local function recipeIcon(id)
	local S = C_Spell
	if type(S) == "table" and type(S.GetSpellTexture) == "function" then
		local ok, tex = pcall(S.GetSpellTexture, id)
		if ok and tex ~= nil and not IsSecret(tex) then return tex end
	end
	return nil
end

-- Son sur le canal Master. Sans `force` : réglage `sound` et écart minimal
-- de TIMING.soundMinGap depuis le dernier son.
local function playSound(force)
	local s = settings()
	if not force and not s.sound then return end
	local now = GetTime and GetTime()
	if type(now) ~= "number" then now = nil end
	if not force and lastSound and now and now - lastSound < TIMING.soundMinGap then return end
	local kit = s.soundKitID
	if type(kit) ~= "number" then kit = Data.DEFAULT_SETTINGS.soundKitID end
	if type(PlaySound) == "function" then pcall(PlaySound, kit, "Master") end
	lastSound = now
end

local function printLines(lines)
	if not settings().chat then return end
	for _, line in ipairs(lines) do Util.Print(line) end
end

-- Bannière (si activée) et son pour ces items, sans test de combat.
local function showAlert(items)
	if #items == 0 then return end
	if settings().banner and ns.Banner then
		local _, text = Notify.BuildAlert(items)
		ns.Banner.Show(text, recipeIcon(items[1].recipeID))
	end
	playSound(false)
end

-- Bannière et son tout de suite, ou à PLAYER_REGEN_ENABLED en combat.
local function deliver(items)
	if #items == 0 then return end
	if inCombat() then
		for _, it in ipairs(items) do combatQueue[#combatQueue + 1] = it end
		return
	end
	showAlert(items)
end

local function flush()
	flushScheduled = false
	local items = {}
	for _, it in pairs(pending) do items[#items + 1] = it end
	pending = {}
	table.sort(items, itemLess)
	local now = GetServerTime()
	local kept = {}
	for _, it in ipairs(items) do
		-- l'entrée a pu être oubliée ou reprogrammée pendant l'attente
		local entry = entryOf(it)
		if entry and entry.notified ~= true and Util.Status(entry, now) == "ready" then
			entry.notified = true
			kept[#kept + 1] = it
		end
	end
	if #kept == 0 then return end
	printLines((Notify.BuildAlert(kept)))
	deliver(kept)
end

-- Ajoute des items à la file ; les alertes de la même seconde sont regroupées.
function Notify.Alert(items)
	if type(items) ~= "table" then return end
	for _, it in ipairs(items) do
		local id = itemID(it)
		if not pending[id] then pending[id] = it end
	end
	if not flushScheduled and next(pending) ~= nil then
		flushScheduled = true
		C_Timer.After(1, flush)
	end
end

-- Recettes prêtes pas encore annoncées. Les minuteurs passent un argument : ignoré.
function Notify.CheckDue()
	local db = ns.db
	if type(db) ~= "table" then return end
	local items = Notify.CollectDue(db, GetServerTime())
	if #items > 0 then Notify.Alert(items) end
end

local function onTimer() Notify.CheckDue() end

-- Annule et recrée un minuteur par échéance future (§9.2).
function Notify.Reschedule()
	if not started then return end
	for i = #timers, 1, -1 do
		timers[i]:Cancel()
		timers[i] = nil
	end
	local db = ns.db
	if type(db) ~= "table" then return end
	for _, t in ipairs(Notify.ComputeTimers(db, GetServerTime())) do
		timers[#timers + 1] = C_Timer.NewTimer(t.delay, onTimer)
	end
end

function Notify.Start()
	started = true
	Notify.Reschedule()
	if not ticker then ticker = C_Timer.NewTicker(TIMING.safetyTick, onTimer) end
end

-- Résumé de connexion (§9.1) ; les recettes annoncées passent à notified = true.
function Notify.RunLoginSummary()
	local db = ns.db
	if type(db) ~= "table" then return end
	local summary = Notify.BuildLoginSummary(db, GetServerTime())
	printLines(summary.chat)
	for _, it in ipairs(summary.announced) do
		local entry = entryOf(it)
		if entry then entry.notified = true end
	end
	if summary.banner then deliver(summary.announced) end
end

-- /pcd test : bannière et son d'exemple, même si les réglages les coupent.
function Notify.Test()
	local name = Util.PlayerName()
	if IsSecret(name) or type(name) ~= "string" or name == "" then name = L.TITLE end
	if ns.Banner then ns.Banner.Show(format(L.TEST_BANNER, name), recipeIcon(Data.ORDER[1])) end
	playSound(true)
end

Core.OnChange(Notify.Reschedule)

Core.On("PLAYER_ENTERING_WORLD", function(isInitialLogin)
	if not IsSecret(isInitialLogin) and isInitialLogin == true then
		-- après la première lecture de C_Spell (TIMING.loginSpell) et quand le chat est prêt
		C_Timer.After(TIMING.loginSummary, function()
			Notify.RunLoginSummary()
			Notify.Start()
		end)
	else
		Notify.Start()
	end
end)

-- Fin du combat : une seule bannière et un seul son pour toute la file.
Core.On("PLAYER_REGEN_ENABLED", function()
	if #combatQueue == 0 then return end
	local seen, items = {}, {}
	for _, it in ipairs(combatQueue) do
		local id = itemID(it)
		if not seen[id] then
			seen[id] = true
			items[#items + 1] = it
		end
	end
	combatQueue = {}
	table.sort(items, itemLess)
	showAlert(items)
end)
