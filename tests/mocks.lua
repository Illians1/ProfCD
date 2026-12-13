-- Simulacres de l'API WoW pour les tests hors jeu (LuaJIT / Lua 5.1).
-- Usage : local M = dofile("tests/mocks.lua") ; M.reset() installe les globaux simulés.

local M = {}

local snapshot          -- clés de _G présentes avant le premier reset
local queue, seq        -- file des minuteurs C_Timer

local function noop() end

---------------------------------------------------------------------------
-- Valeur secrète : toute opération dessus lève une erreur, pour qu'un code
-- qui oublie issecretvalue() fasse échouer le test.
---------------------------------------------------------------------------
local function secretError()
	error("opération sur une valeur secrète", 2)
end

M.SECRET = setmetatable({}, {
	__add = secretError, __sub = secretError, __mul = secretError, __div = secretError,
	__mod = secretError, __pow = secretError, __unm = secretError, __concat = secretError,
	__lt = secretError, __le = secretError, __len = secretError, __call = secretError,
	__tostring = secretError,
})

---------------------------------------------------------------------------
-- Minuteurs
---------------------------------------------------------------------------
local TimerMethods = {}
function TimerMethods:Cancel() self.cancelled = true end
function TimerMethods:IsCancelled() return self.cancelled == true end
local TimerMT = { __index = TimerMethods }

local function schedule(delay, fn, handle)
	seq = seq + 1
	handle.due = M.game + (delay or 0)
	handle.seq = seq
	handle.fn = fn
	queue[#queue + 1] = handle
	return handle
end

-- Avance les deux horloges de `sec` secondes et exécute, dans l'ordre, les
-- minuteurs échus (y compris ceux créés pendant l'avance).
function M.advance(sec)
	local target = M.game + sec
	while true do
		local best, bestIndex
		for i, t in ipairs(queue) do
			if not t.cancelled and t.due <= target + 1e-9
				and (not best or t.due < best.due or (t.due == best.due and t.seq < best.seq)) then
				best, bestIndex = t, i
			end
		end
		if not best then break end
		table.remove(queue, bestIndex)
		local d = best.due - M.game
		if d > 0 then
			M.game = M.game + d
			M.now = M.now + d
		end
		if best.interval then
			best.count = best.count + 1
			if not best.iterations or best.count < best.iterations then
				schedule(best.interval, best.fn, best)
			end
		end
		if best.passHandle then best.fn(best) else best.fn() end
	end
	local d = target - M.game
	M.game = target
	M.now = M.now + d
	-- purge des minuteurs annulés
	for i = #queue, 1, -1 do
		if queue[i].cancelled then table.remove(queue, i) end
	end
end

-- Nombre de minuteurs en attente (non annulés).
function M.pendingTimers()
	local n = 0
	for _, t in ipairs(queue) do
		if not t.cancelled then n = n + 1 end
	end
	return n
end

---------------------------------------------------------------------------
-- Frames factices
---------------------------------------------------------------------------
local newFrame

local FrameMethods = {}

function FrameMethods:Show()
	if not self.shown then
		self.shown = true
		if self.scripts.OnShow then self.scripts.OnShow(self) end
	end
end
function FrameMethods:Hide()
	if self.shown then
		self.shown = false
		if self.scripts.OnHide then self.scripts.OnHide(self) end
	end
end
function FrameMethods:SetShown(v) if v then self:Show() else self:Hide() end end
function FrameMethods:IsShown() return self.shown end
function FrameMethods:IsVisible() return self.shown end
function FrameMethods:SetText(t) self.text = t end
function FrameMethods:GetText() return self.text end
function FrameMethods:SetFormattedText(fmt, ...) self.text = string.format(fmt, ...) end
function FrameMethods:GetStringWidth() return #(self.text or "") * 6 end
function FrameMethods:SetScript(name, fn) self.scripts[name] = fn end
function FrameMethods:GetScript(name) return self.scripts[name] end
function FrameMethods:HookScript(name, fn)
	local old = self.scripts[name]
	self.scripts[name] = function(...)
		if old then old(...) end
		return fn(...)
	end
end
function FrameMethods:RegisterEvent(ev) self.events[ev] = true end
function FrameMethods:RegisterUnitEvent(ev, ...) self.events[ev] = { ... } end
function FrameMethods:UnregisterEvent(ev) self.events[ev] = nil end
function FrameMethods:UnregisterAllEvents() self.events = {} end
function FrameMethods:IsEventRegistered(ev) return self.events[ev] ~= nil end
function FrameMethods:GetName() return self.name end
function FrameMethods:GetParent() return self.parent end
function FrameMethods:GetObjectType() return self.objectType end
function FrameMethods:SetSize(w, h) self.width, self.height = w, h end
function FrameMethods:SetWidth(w) self.width = w end
function FrameMethods:SetHeight(h) self.height = h end
function FrameMethods:GetWidth() return self.width or 0 end
function FrameMethods:GetHeight() return self.height or 0 end
function FrameMethods:GetSize() return self.width or 0, self.height or 0 end
function FrameMethods:SetPoint(...) self.points[#self.points + 1] = { ... } end
function FrameMethods:ClearAllPoints() self.points = {} end
function FrameMethods:GetPoint(i)
	local p = self.points[i or 1]
	if p then return unpack(p) end
end
function FrameMethods:GetNumPoints() return #self.points end
function FrameMethods:GetCenter() return self.centerX or 0, self.centerY or 0 end
function FrameMethods:GetEffectiveScale() return 1 end
function FrameMethods:GetScale() return 1 end
function FrameMethods:SetAlpha(a) self.alpha = a end
function FrameMethods:GetAlpha() return self.alpha or 1 end
function FrameMethods:SetTexture(t) self.texture = t end
function FrameMethods:GetTexture() return self.texture end
function FrameMethods:SetFrameStrata(s) self.strata = s end
function FrameMethods:GetFrameStrata() return self.strata or "MEDIUM" end
function FrameMethods:SetFrameLevel(l) self.level = l end
function FrameMethods:GetFrameLevel() return self.level or 1 end
function FrameMethods:CreateTexture(name) return newFrame("Texture", name, self) end
function FrameMethods:CreateFontString(name) return newFrame("FontString", name, self) end
function FrameMethods:CreateAnimationGroup(name) return newFrame("AnimationGroup", name, self) end
function FrameMethods:CreateAnimation(kind, name) return newFrame(kind or "Animation", name, self) end
function FrameMethods:IsPlaying() return self.playing == true end
function FrameMethods:Play() self.playing = true end
function FrameMethods:Stop() self.playing = false end

-- Méthodes inconnues : sans effet. Seules les clés qui commencent par une
-- majuscule (convention des méthodes WoW) renvoient une fonction vide ; les
-- champs en minuscules posés par l'addon restent nil tant qu'ils n'existent pas.
local FrameMT = {
	__index = function(_, k)
		local m = FrameMethods[k]
		if m then return m end
		if type(k) == "string" and k:match("^%u") then return noop end
		return nil
	end,
}

newFrame = function(objectType, name, parent)
	local f = setmetatable({
		objectType = objectType,
		name = name,
		parent = parent,
		shown = true,
		scripts = {},
		events = {},
		points = {},
	}, FrameMT)
	M.frames[#M.frames + 1] = f
	return f
end

-- Déclenche un évènement sur toutes les frames qui l'ont enregistré.
function M.fire(event, ...)
	for _, f in ipairs(M.frames) do
		if f.events[event] and f.scripts.OnEvent then
			f.scripts.OnEvent(f, event, ...)
		end
	end
end

---------------------------------------------------------------------------
-- Installation des globaux simulés
---------------------------------------------------------------------------
local SPELL_NAMES = {
	[17187] = "Transmutation : Arcanite",
	[18560] = "Étoffe lunaire",
}

local function count(name)
	M.calls[name] = (M.calls[name] or 0) + 1
end

local function addLine(t)
	M.tooltip[#M.tooltip + 1] = t
end

function M.reset()
	if not snapshot then
		snapshot = {}
		for k in pairs(_G) do snapshot[k] = true end
	end
	-- retire tout global créé depuis l'instantané (tests précédents compris)
	for k in pairs(_G) do
		if not snapshot[k] then _G[k] = nil end
	end

	-- état piloté par les tests
	M.now = 1765480000          -- temps serveur
	M.game = 1000               -- GetTime()
	M.combat = false
	M.chat = {}
	M.sounds = {}
	M.spellCD = {}
	M.recipeInfo = {}
	M.recipeCD = {}
	M.professionID = nil
	M.professionName = nil
	M.linked = false
	M.guild = false
	M.npc = false
	M.professions = {}
	M.known = {}
	M.secretSpell = {}
	M.popups = {}
	M.popupArgs = {}
	M.tooltip = {}
	M.globalsWritten = {}
	M.calls = {}
	M.frames = {}
	M.player = { name = "Thrall", realm = "Ysondre", className = "Chaman", classFile = "SHAMAN", guid = "Player-1-00000001" }
	queue, seq = {}, 0

	-- temps
	_G.GetServerTime = function() return math.floor(M.now) end
	_G.GetTime = function() return M.game end

	_G.C_Timer = {
		After = function(delay, fn)
			schedule(delay, fn, setmetatable({}, TimerMT))
		end,
		NewTimer = function(delay, fn)
			local h = setmetatable({ passHandle = true }, TimerMT)
			return schedule(delay, fn, h)
		end,
		NewTicker = function(interval, fn, iterations)
			local h = setmetatable({ passHandle = true, interval = interval, iterations = iterations, count = 0 }, TimerMT)
			return schedule(interval, fn, h)
		end,
	}

	-- secrets et combat
	_G.issecretvalue = function(v) return rawequal(v, M.SECRET) end
	_G.canaccessvalue = function(v) return not rawequal(v, M.SECRET) end
	_G.InCombatLockdown = function() return M.combat == true end
	_G.UnitAffectingCombat = function(unit) return unit == "player" and M.combat == true end
	_G.C_Secrets = {
		ShouldSpellCooldownBeSecret = function(id)
			count("ShouldSpellCooldownBeSecret")
			return M.secretSpell[id] == true
		end,
	}

	-- sorts
	_G.C_Spell = {
		GetSpellCooldown = function(id)
			count("GetSpellCooldown")
			return M.spellCD[id]
		end,
		GetSpellName = function(id) return SPELL_NAMES[id] end,
		GetSpellTexture = function(id) return SPELL_NAMES[id] and (100000 + id) or nil end,
	}
	_G.C_SpellBook = {
		IsSpellKnown = function(id)
			count("IsSpellKnown")
			return M.known[id] == true
		end,
	}

	-- métiers
	_G.C_TradeSkillUI = {
		GetRecipeInfo = function(id)
			count("GetRecipeInfo")
			return M.recipeInfo[id]
		end,
		GetRecipeCooldown = function(id)
			count("GetRecipeCooldown")
			local v = M.recipeCD[id]
			if v == "error" then error("GetRecipeCooldown : erreur simulée") end
			return v, false, 0, 0
		end,
		GetBaseProfessionInfo = function()
			count("GetBaseProfessionInfo")
			return { professionID = M.professionID, professionName = M.professionName, skillLevel = 300, maxSkillLevel = 300 }
		end,
		IsTradeSkillLinked = function() return M.linked == true end,
		IsTradeSkillGuild = function() return M.guild == true end,
		IsNPCCrafting = function() return M.npc == true end,
	}
	_G.GetProfessions = function()
		count("GetProfessions")
		local idx = {}
		for i = 1, math.min(#M.professions, 5) do idx[i] = i end
		return idx[1], idx[2], idx[3], idx[4], idx[5]
	end
	_G.GetProfessionInfo = function(i)
		local p = M.professions[i]
		if not p then return nil end
		return p.name, "icon", p.rank, 300, 0, 0, p.skillLine
	end

	-- joueur
	_G.UnitName = function(unit)
		if unit == "player" then return M.player.name end
	end
	_G.UnitClass = function(unit)
		if unit == "player" then return M.player.className, M.player.classFile, 7 end
	end
	_G.UnitGUID = function(unit)
		if unit == "player" then return M.player.guid end
	end
	_G.GetUnitName = function(unit, showServer)
		if unit == "player" then return M.player.fullName or M.player.name end
	end
	_G.GetNormalizedRealmName = function() return M.player.realm end
	_G.GetRealmName = function() return M.player.realm end
	_G.GetLocale = function() return "frFR" end

	-- sortie
	_G.print = function(...)
		local parts = {}
		for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
		M.chat[#M.chat + 1] = table.concat(parts, " ")
	end
	_G.DEFAULT_CHAT_FRAME = {
		AddMessage = function(_, msg) M.chat[#M.chat + 1] = msg end,
	}
	_G.PlaySound = function(id, channel)
		M.sounds[#M.sounds + 1] = { id = id, channel = channel }
		return true, #M.sounds
	end
	_G.SOUNDKIT = { ALARM_CLOCK_WARNING_3 = 12889, RAID_WARNING = 8959 }

	-- interface
	_G.CreateFrame = function(objectType, name, parent)
		local f = newFrame(objectType, name, parent)
		if name then _G[name] = f end
		return f
	end
	_G.UIParent = newFrame("Frame", nil, nil)
	-- minimap : 140 px de large, centre en (500, 500) ; curseur piloté par M.cursor
	local minimap = newFrame("Frame", "Minimap", nil)
	minimap.width, minimap.height = 140, 140
	minimap.centerX, minimap.centerY = 500, 500
	_G.Minimap = minimap
	M.cursor = { x = 0, y = 0 }
	_G.GetCursorPosition = function() return M.cursor.x, M.cursor.y end
	_G.UISpecialFrames = {}
	_G.SlashCmdList = {}
	_G.StaticPopupDialogs = {}
	_G.StaticPopup_Show = function(which, a1, a2, data)
		M.popups[#M.popups + 1] = which
		M.popupArgs[#M.popupArgs + 1] = { a1 = a1, a2 = a2, data = data }
		return newFrame("Frame", nil, nil)
	end
	_G.YES, _G.NO, _G.ACCEPT, _G.CANCEL, _G.OKAY = "Oui", "Non", "Accepter", "Annuler", "OK"

	local tip = newFrame("GameTooltip", "GameTooltip", nil)
	tip.shown = false
	tip.SetOwner = function() M.tooltip = {} end
	tip.ClearLines = function() M.tooltip = {} end
	tip.SetText = function(_, t) addLine(t) end
	tip.AddLine = function(_, t) addLine(t) end
	tip.AddDoubleLine = function(_, l, r)
		addLine(l)
		if r then addLine(r) end
	end
	_G.GameTooltip = tip

	_G.RAID_CLASS_COLORS = {
		SHAMAN = { r = 0, g = 0.44, b = 0.87, colorStr = "ff0070dd" },
		MAGE = { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb" },
		WARRIOR = { r = 0.78, g = 0.61, b = 0.43, colorStr = "ffc69b6d" },
		PRIEST = { r = 1, g = 1, b = 1, colorStr = "ffffffff" },
	}

	-- utilitaires globaux de WoW
	_G.wipe = function(t)
		for k in pairs(t) do t[k] = nil end
		return t
	end
	_G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	_G.tinsert = table.insert
	_G.tremove = table.remove

	return M
end

return M
