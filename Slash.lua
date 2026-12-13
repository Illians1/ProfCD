local ADDON_NAME, ns = ...

-- Commande /pcd : analyse, aide et débogage. Les tâches suivantes ajoutent
-- leurs sous-commandes dans Slash.handlers.
local L, Data, Util = ns.L, ns.Data, ns.Util
local Slash = {}
ns.Slash = Slash

local format, concat = string.format, table.concat
local handlers = {}
Slash.handlers = handlers

-- "  DEBUG  simuler 30" -> "debug", "simuler 30". La commande passe en
-- minuscules ; le reste garde sa casse (noms de personnages).
function Slash.Parse(msg)
	msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local cmd, rest = msg:match("^(%S+)%s*(.*)$")
	if not cmd then return "", "" end
	return cmd:lower(), rest
end

---------------------------------------------------------------------------
-- Aide
---------------------------------------------------------------------------

local HELP_LINES = {
	"HELP_TOGGLE", "HELP_HELP", "HELP_TEST", "HELP_DEBUG", "HELP_SIMULATE",
	"HELP_SOUND", "HELP_BANNER", "HELP_CHAT", "HELP_MINIMAP", "HELP_FORGET", "HELP_RESET",
}

function Slash.ShowHelp()
	Util.Print(L.HELP_HEADER)
	for i = 1, #HELP_LINES do Util.Print(L[HELP_LINES[i]]) end
end

---------------------------------------------------------------------------
-- Débogage : valeurs brutes, chaque appel protégé
---------------------------------------------------------------------------

-- Texte d'une valeur ; une valeur secrète n'est jamais convertie.
local function show(v)
	if Util.IsSecret(v) then return L.DEBUG_SECRET end
	return tostring(v)
end

local function pack(...)
	return { n = select("#", ...), ... }
end

-- Appelle fn sous pcall. Renvoie ok, résultats (table packée) ou texte d'échec
-- (API absente ou message d'erreur).
local function call(path, fn, ...)
	if type(fn) ~= "function" then return false, format(L.DEBUG_MISSING_API, path) end
	local r = pack(pcall(fn, ...))
	if not r[1] then return false, format(L.DEBUG_ERROR, show(r[2])) end
	return true, { n = r.n - 1, unpack(r, 2, r.n) }
end

-- Tous les retours d'un appel, séparés par des virgules, ou le texte d'échec.
local function callText(path, fn, ...)
	local ok, r = call(path, fn, ...)
	if not ok then return r end
	if r.n == 0 then return "nil" end
	local parts = {}
	for i = 1, r.n do parts[i] = show(r[i]) end
	return concat(parts, ", ")
end

local function field(t, k)
	if type(t) ~= "table" or Util.IsSecret(t) then return nil end
	return t[k]
end

local function debugProfessions()
	Util.Print(L.DEBUG_PROFESSIONS)
	local ok, r = call("GetProfessions", GetProfessions)
	if not ok then Util.Print("  " .. r); return end
	local any = false
	for i = 1, r.n do
		local index = r[i]
		if index ~= nil then
			any = true
			local iok, info = call("GetProfessionInfo", GetProfessionInfo, index)
			if iok then
				-- name, icon, skillLevel, maxSkillLevel, numAbilities, spelloffset, skillLine
				Util.Print(format(L.DEBUG_PROFESSION_LINE, show(info[1]), show(info[7]), show(info[3])))
			else
				Util.Print("  " .. info)
			end
		end
	end
	if not any then Util.Print(L.DEBUG_NO_PROFESSION) end
end

local function debugTradeSkill()
	local TS = C_TradeSkillUI
	local ok, r = call("C_TradeSkillUI.GetBaseProfessionInfo", TS and TS.GetBaseProfessionInfo)
	if ok then
		local info = r[1]
		Util.Print(format(L.DEBUG_BASE_PROFESSION, show(field(info, "professionID")), show(field(info, "professionName"))))
	else
		Util.Print(r)
	end
	Util.Print(format(L.DEBUG_FLAGS,
		callText("C_TradeSkillUI.IsTradeSkillLinked", TS and TS.IsTradeSkillLinked),
		callText("C_TradeSkillUI.IsTradeSkillGuild", TS and TS.IsTradeSkillGuild),
		callText("C_TradeSkillUI.IsNPCCrafting", TS and TS.IsNPCCrafting)))
end

local function debugSpellCooldown(id)
	local ok, r = call("C_Spell.GetSpellCooldown", C_Spell and C_Spell.GetSpellCooldown, id)
	if not ok then Util.Print(format(L.DEBUG_SPELL_CD, r)); return end
	local info = r[1]
	if type(info) ~= "table" or Util.IsSecret(info) then
		Util.Print(format(L.DEBUG_SPELL_CD, show(info)))
		return
	end
	Util.Print(format(L.DEBUG_SPELL_CD, L.DEBUG_FIELDS))
	local keys = {}
	for k in pairs(info) do keys[#keys + 1] = tostring(k) end
	table.sort(keys)
	for _, k in ipairs(keys) do
		local v = info[k]
		Util.Print(format(L.DEBUG_SPELL_FIELD, k, show(v), tostring(Util.IsSecret(v))))
	end
end

local function debugRecipe(id, entry)
	local recipe = Data.RECIPES[id]
	Util.Print(format(L.DEBUG_RECIPE, recipe.label, id))
	Util.Print(format(L.DEBUG_KNOWN, callText("C_SpellBook.IsSpellKnown", C_SpellBook and C_SpellBook.IsSpellKnown, id)))
	Util.Print(format(L.DEBUG_SHOULD_SECRET,
		callText("C_Secrets.ShouldSpellCooldownBeSecret", C_Secrets and C_Secrets.ShouldSpellCooldownBeSecret, id)))
	debugSpellCooldown(id)
	local TS = C_TradeSkillUI
	Util.Print(format(L.DEBUG_RECIPE_CD, callText("C_TradeSkillUI.GetRecipeCooldown", TS and TS.GetRecipeCooldown, id)))
	local ok, r = call("C_TradeSkillUI.GetRecipeInfo", TS and TS.GetRecipeInfo, id)
	Util.Print(format(L.DEBUG_RECIPE_INFO, ok and show(field(r[1], "learned")) or r))
	if type(entry) == "table" then
		Util.Print(format(L.DEBUG_STORED, show(entry.readyAt), show(entry.source), show(entry.updatedAt)))
	else
		Util.Print(L.DEBUG_NO_ENTRY)
	end
end

function Slash.Debug()
	local key = ns.charKey
	if not key then
		key = Util.PlayerKey(UnitGUID and UnitGUID("player"), UnitName and UnitName("player"),
			GetNormalizedRealmName and GetNormalizedRealmName())
	end
	Util.Print(format(L.DEBUG_HEADER, show(Util.PlayerName()), show(key)))
	Util.Print(format(L.DEBUG_TIME, callText("GetServerTime", GetServerTime), callText("GetTime", GetTime)))
	debugProfessions()
	debugTradeSkill()
	local db = ns.db
	local char = db and type(db.chars) == "table" and ns.charKey and db.chars[ns.charKey]
	local recipes = type(char) == "table" and type(char.recipes) == "table" and char.recipes or {}
	for _, id in ipairs(Data.ORDER) do
		debugRecipe(id, recipes[id])
	end
end

---------------------------------------------------------------------------
-- Alertes : simulation, test, réglages
---------------------------------------------------------------------------

local MAX_SIMULATE = 7 * 86400

-- Fausse échéance dans `seconds` s sur le personnage connecté : sa première
-- recette suivie, sinon l'Arcanite.
function Slash.Simulate(seconds)
	local db, key = ns.db, ns.charKey
	local char = type(db) == "table" and type(db.chars) == "table" and key ~= nil and db.chars[key]
	if type(char) ~= "table" then
		Util.Print(L.SIMULATE_NO_CHAR)
		return
	end
	if type(char.recipes) ~= "table" then char.recipes = {} end
	local id
	for _, rid in ipairs(Data.ORDER) do
		if type(char.recipes[rid]) == "table" then
			id = rid
			break
		end
	end
	id = id or Data.ORDER[1]
	local entry = char.recipes[id]
	if type(entry) ~= "table" then
		entry = {}
		char.recipes[id] = entry
	end
	local now = GetServerTime()
	seconds = math.floor(seconds)
	entry.readyAt = now + seconds
	entry.source = "cast"
	entry.notified = false
	entry.updatedAt = now
	Util.Print(format(L.SIMULATE_DONE, Data.RECIPES[id].label, tostring(char.name or key), seconds))
	ns.Core.DataChanged()
end

---------------------------------------------------------------------------
-- Données : oublier un personnage, tout effacer
---------------------------------------------------------------------------

-- /pcd oublier <Nom> : clé, nom complet ou prénom non ambigu.
function Slash.Forget(rest)
	local query = tostring(rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if query == "" then
		Util.Print(L.HELP_FORGET)
		return
	end
	local key, char = ns.Core.Forget(query)
	if not key then
		Util.Print(format(L.FORGET_NOT_FOUND, query))
		return
	end
	-- jamais la clé, qui est un GUID
	local name = type(char) == "table" and char.name
	if type(name) ~= "string" or name == "" then name = query end
	Util.Print(format(L.FORGET_DONE, name))
end

-- Après confirmation de /pcd reset : base vide, puis le personnage connecté
-- et ses métiers sont enregistrés de nouveau.
function Slash.Reset()
	local db = ns.db
	if type(db) ~= "table" then return end
	db.chars = {}
	ns.Core.EnsureCurrentChar()
	if ns.Scanner and ns.Scanner.ScanProfessions then ns.Scanner.ScanProfessions() end
	ns.Core.DataChanged()
	Util.Print(L.RESET_DONE)
end

StaticPopupDialogs.PROFESSIONCD_RESET = {
	text = L.RESET_CONFIRM,
	button1 = YES,
	button2 = NO,
	OnAccept = function() Slash.Reset() end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

-- Sous-commande on|off d'un réglage booléen. Autre argument : ligne d'aide.
local function toggle(settingKey, onKey, offKey, helpKey)
	return function(rest)
		local v = tostring(rest or ""):lower()
		local settings = ns.db and ns.db.settings
		if (v ~= "on" and v ~= "off") or type(settings) ~= "table" then
			Util.Print(L[helpKey])
			return
		end
		settings[settingKey] = (v == "on")
		Util.Print(v == "on" and L[onKey] or L[offKey])
	end
end

-- /pcd minimap on|off : réglage imbriqué (settings.minimap.hide), de sens
-- inverse, appliqué aussitôt au bouton.
function Slash.Minimap(rest)
	local v = tostring(rest or ""):lower()
	local settings = ns.db and ns.db.settings
	local m = type(settings) == "table" and settings.minimap
	if (v ~= "on" and v ~= "off") or type(m) ~= "table" then
		Util.Print(L.HELP_MINIMAP)
		return
	end
	m.hide = (v == "off")
	if ns.MinimapButton then ns.MinimapButton.SetShown(v == "on") end
	Util.Print(v == "on" and L.MINIMAP_ON or L.MINIMAP_OFF)
end

---------------------------------------------------------------------------
-- Sous-commandes et enregistrement
---------------------------------------------------------------------------

handlers[""] = function()
	if ns.MainFrame then ns.MainFrame.Toggle() end
end
handlers.help = Slash.ShowHelp
handlers.debug = function(rest)
	if rest == "" then return Slash.Debug() end
	local sub, arg = Slash.Parse(rest)
	if sub == "simuler" then
		local n = tonumber(arg)
		if not n or n ~= n or n < 0 or n > MAX_SIMULATE then
			Util.Print(L.HELP_SIMULATE)
			return
		end
		return Slash.Simulate(n)
	end
	Slash.ShowHelp()
end
handlers.test = function()
	if ns.Notify and ns.Notify.Test then ns.Notify.Test() end
end
handlers.son = toggle("sound", "SOUND_ON", "SOUND_OFF", "HELP_SOUND")
handlers.banniere = toggle("banner", "BANNER_ON", "BANNER_OFF", "HELP_BANNER")
handlers["bannière"] = handlers.banniere
handlers.chat = toggle("chat", "CHAT_ON", "CHAT_OFF", "HELP_CHAT")
handlers.minimap = Slash.Minimap
handlers.oublier = Slash.Forget
handlers.reset = function() StaticPopup_Show("PROFESSIONCD_RESET") end

SLASH_PROFESSIONCD1 = "/pcd"
SlashCmdList.PROFESSIONCD = function(msg)
	local cmd, rest = Slash.Parse(msg)
	local fn = handlers[cmd] or Slash.ShowHelp
	fn(rest)
end
