local ADDON_NAME, ns = ...

-- Base de données (SavedVariables, migration), évènements, anti-rebond et
-- notification interne des changements de données.
local Data, Util = ns.Data, ns.Util
local Core = {}
ns.Core = Core

---------------------------------------------------------------------------
-- Base de données (fonctions pures)
---------------------------------------------------------------------------

local function deepCopy(v)
	if type(v) ~= "table" then return v end
	local t = {}
	for k, x in pairs(v) do t[k] = deepCopy(x) end
	return t
end

-- Complète dst avec les défauts, clé par clé, sans écraser les valeurs
-- existantes. Une valeur dont le type diffère de celui du défaut est remplacée.
local function copyDefaults(dst, defaults)
	for k, def in pairs(defaults) do
		local cur = dst[k]
		if type(cur) ~= type(def) then
			dst[k] = deepCopy(def)
		elseif type(def) == "table" then
			copyDefaults(cur, def)
		end
	end
end

local function newDB()
	return { schema = Data.SCHEMA, settings = deepCopy(Data.DEFAULT_SETTINGS), chars = {} }
end

-- Nettoie les personnages : retire les entrées mal formées et les recettes inconnues.
local function cleanChars(chars)
	for key, char in pairs(chars) do
		if type(key) ~= "string" or type(char) ~= "table" then
			chars[key] = nil
		else
			if type(char.recipes) ~= "table" then char.recipes = {} end
			for id, entry in pairs(char.recipes) do
				if not Data.RECIPES[id] or type(entry) ~= "table" then
					char.recipes[id] = nil
				elseif entry.readyAt ~= nil and type(entry.readyAt) ~= "number" then
					entry.readyAt = nil
				end
			end
		end
	end
end

-- Renvoie une base valide à partir des SavedVariables (éventuellement absentes,
-- partielles ou d'un schéma inconnu).
function Core.InitDB(saved)
	if type(saved) ~= "table" or type(saved.schema) ~= "number" or saved.schema > Data.SCHEMA then
		return newDB()
	end
	if type(saved.settings) ~= "table" then saved.settings = {} end
	copyDefaults(saved.settings, Data.DEFAULT_SETTINGS)
	if type(saved.chars) ~= "table" then saved.chars = {} end
	cleanChars(saved.chars)
	saved.schema = Data.SCHEMA
	return saved
end

-- Crée ou met à jour le personnage `key`. info = { name, realm, class }.
function Core.EnsureChar(db, key, info, now)
	local char = db.chars[key]
	if type(char) ~= "table" then
		char = {}
		db.chars[key] = char
	end
	char.name = info.name or char.name
	char.realm = info.realm or char.realm
	char.class = info.class or char.class
	char.lastSeen = now
	if type(char.recipes) ~= "table" then char.recipes = {} end
	return char
end

-- Minuscules, y compris les majuscules accentuées UTF-8 (À..Þ, sauf ×).
local function lower(s)
	s = string.lower(s)
	return (s:gsub("\195([\128-\158])", function(c)
		local b = c:byte()
		if b == 0x97 then return nil end
		return "\195" .. string.char(b + 32)
	end))
end

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Supprime un personnage désigné par sa clé exacte, ou, sans tenir compte de
-- la casse, par sa clé, son nom complet ou son prénom (premier mot du nom).
-- Renvoie la clé et l'entrée supprimées, ou nil si aucun personnage (ou plus
-- d'un) ne correspond.
function Core.ForgetChar(db, query)
	if type(query) ~= "string" then return nil end
	query = trim(query)
	if query == "" then return nil end
	local exact = db.chars[query]
	if exact then
		db.chars[query] = nil
		return query, exact
	end
	local q = lower(query)
	local found, matches
	for key, char in pairs(db.chars) do
		if lower(key) == q then
			found, matches = key, 1
			break
		end
	end
	if not found then
		matches = 0
		for key, char in pairs(db.chars) do
			if type(char.name) == "string" and lower(char.name) == q then
				found, matches = key, matches + 1
			end
		end
	end
	if not found then
		-- Prénom seul (Forever : « Prénom Nom »)
		matches = 0
		for key, char in pairs(db.chars) do
			local first = type(char.name) == "string" and char.name:match("^(%S+)")
			if first and lower(first) == q then
				found, matches = key, matches + 1
			end
		end
	end
	if matches ~= 1 then return nil end
	local removed = db.chars[found]
	db.chars[found] = nil
	return found, removed
end

---------------------------------------------------------------------------
-- Évènements
---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
local handlers = {}      -- event -> { fn, ... }
local unitHandlers = {}  -- event -> { units = { unit, ... }, [unit] = { fn, ... } }

-- Appelle les gestionnaires de `event`, dans l'ordre d'inscription.
function Core.Fire(event, ...)
	local list = handlers[event]
	if list then
		for i = 1, #list do list[i](...) end
	end
	local byUnit = unitHandlers[event]
	if byUnit then
		local unit = ...
		local ulist = unit ~= nil and byUnit[unit]
		if ulist then
			for i = 1, #ulist do ulist[i](...) end
		end
	end
end

frame:SetScript("OnEvent", function(_, event, ...) Core.Fire(event, ...) end)

function Core.On(event, fn)
	local list = handlers[event]
	if not list then
		list = {}
		handlers[event] = list
		-- sans filtre, même si OnUnit avait restreint l'évènement à certaines unités
		frame:RegisterEvent(event)
	end
	list[#list + 1] = fn
end

-- Écoute `event` pour une seule unité (filtrée par le jeu et par Fire).
function Core.OnUnit(event, unit, fn)
	local byUnit = unitHandlers[event]
	if not byUnit then
		byUnit = { units = {} }
		unitHandlers[event] = byUnit
	end
	if not byUnit[unit] then
		byUnit[unit] = {}
		byUnit.units[#byUnit.units + 1] = unit
	end
	local list = byUnit[unit]
	list[#list + 1] = fn
	-- RegisterUnitEvent filtre côté jeu ; si l'évènement est aussi écouté sans
	-- unité (Core.On), il faut tout recevoir.
	if frame.RegisterUnitEvent and not handlers[event] then
		frame:RegisterUnitEvent(event, unpack(byUnit.units))
	else
		frame:RegisterEvent(event)
	end
end

---------------------------------------------------------------------------
-- Anti-rebond et notification des changements
---------------------------------------------------------------------------

local generations = {}

-- Appelle fn une seule fois, `delay` secondes après le dernier appel pour `key`.
function Core.Debounce(key, delay, fn)
	local gen = (generations[key] or 0) + 1
	generations[key] = gen
	C_Timer.After(delay, function()
		if generations[key] == gen then fn() end
	end)
end

local changeListeners = {}

function Core.OnChange(fn)
	changeListeners[#changeListeners + 1] = fn
end

function Core.DataChanged()
	for i = 1, #changeListeners do changeListeners[i]() end
end

-- Oublie un personnage de ns.db (voir ForgetChar). S'il s'agit du personnage
-- connecté, son entrée est recréée (vide) pour que le Scanner continue de
-- l'enregistrer. Renvoie la clé et l'entrée supprimées, ou nil.
function Core.Forget(query)
	local db = ns.db
	if type(db) ~= "table" or type(db.chars) ~= "table" then return nil end
	local key, char = Core.ForgetChar(db, query)
	if not key then return nil end
	if key == ns.charKey then Core.EnsureCurrentChar() end
	Core.DataChanged()
	return key, char
end

---------------------------------------------------------------------------
-- Initialisation (inscrite en premier : passe avant les autres modules)
---------------------------------------------------------------------------

Core.On("ADDON_LOADED", function(name)
	if name ~= ADDON_NAME then return end
	ns.db = Core.InitDB(ProfessionCDDB)
	ProfessionCDDB = ns.db
end)

-- Enregistre (ou recrée) le personnage connecté dans la base et pose ns.charKey.
-- Sert à la connexion, puis après /pcd reset ou l'oubli du personnage connecté.
function Core.EnsureCurrentChar()
	local db = ns.db
	if type(db) ~= "table" or type(db.chars) ~= "table" then return nil end
	local name = UnitName and UnitName("player")
	local realm = GetNormalizedRealmName and GetNormalizedRealmName()
	local guid = UnitGUID and UnitGUID("player")
	local key = Util.PlayerKey(guid, name, realm)
	if not key then return end
	if Util.IsSecret(realm) or realm == "" then realm = nil end
	local classFile
	if UnitClass then
		local _
		_, classFile = UnitClass("player")
	end
	ns.charKey = key
	return Core.EnsureChar(db, key, { name = Util.PlayerName() or name, realm = realm, class = classFile }, GetServerTime())
end

Core.On("PLAYER_LOGIN", function()
	if not ns.db then
		ns.db = Core.InitDB(ProfessionCDDB)
		ProfessionCDDB = ns.db
	end
	Core.EnsureCurrentChar()
end)
