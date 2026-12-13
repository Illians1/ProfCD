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

-- Prochaine échéance : { key, name, recipeID, remaining } ou nil.
function Notify.FindNext(db, now)
	local best
	eachEntry(db, function(key, char, id, entry)
		local readyAt = entry.readyAt
		if type(readyAt) == "number" and readyAt > now then
			local cand = { key = key, name = displayName(key, char), recipeID = id, remaining = readyAt - now }
			if not best or cand.remaining < best.remaining
				or (cand.remaining == best.remaining and itemLess(cand, best)) then
				best = cand
			end
		end
	end)
	return best
end

function Notify.CountReady(db, now)
	return #Notify.CollectReady(db, now)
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

	if #ready > 0 then
		for _, g in ipairs(groupByRecipe(ready)) do
			chat[#chat + 1] = format(L.SUMMARY_READY, label(g.recipeID), Util.JoinNames(g.names))
		end
	else
		local nx = Notify.FindNext(db, now)
		if nx then
			chat[#chat + 1] = format(L.SUMMARY_NEXT, label(nx.recipeID), nx.name, Util.FormatRemaining(nx.remaining))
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
