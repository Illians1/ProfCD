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
	"HELP_SOUND", "HELP_BANNER", "HELP_CHAT", "HELP_FORGET", "HELP_RESET",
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
-- Sous-commandes et enregistrement
---------------------------------------------------------------------------

handlers[""] = Slash.ShowHelp      -- remplacé par l'ouverture de la fenêtre (tâche 8)
handlers.help = Slash.ShowHelp
handlers.debug = function(rest)
	if rest ~= "" then return Slash.ShowHelp() end -- « simuler » arrive à la tâche 7
	Slash.Debug()
end

SLASH_PROFESSIONCD1 = "/pcd"
SlashCmdList.PROFESSIONCD = function(msg)
	local cmd, rest = Slash.Parse(msg)
	local fn = handlers[cmd] or Slash.ShowHelp
	fn(rest)
end
