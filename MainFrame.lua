local ADDON_NAME, ns = ...

-- Fenêtre de liste (§10.2) : un bloc par recette, une ligne par personnage
-- avec son temps restant. Créée à la première ouverture.
local L, Data, Util, Core = ns.L, ns.Data, ns.Util, ns.Core
local MainFrame = {}
ns.MainFrame = MainFrame

local format = string.format

-- Nom global exigé par UISpecialFrames (fermeture avec Échap).
local FRAME_NAME = ADDON_NAME .. "Frame"

local WIDTH = 360
local PAD = 12
local TITLE_HEIGHT = 34   -- titre de la fenêtre
local HEADER_HEIGHT = 24  -- icône et titre d'un bloc
local ROW_HEIGHT = 16
local ROW_INDENT = 8
local BLOCK_GAP = 10
local ICON_SIZE = 18

local COLOR_READY = { 0.25, 1, 0.25 }
local COLOR_WAIT = { 1, 1, 1 }
local COLOR_SYNC = { 0.6, 0.6, 0.6 }

local frame, ticker
local blocks = {}
MainFrame.blocks = blocks

---------------------------------------------------------------------------
-- Lignes d'un bloc (fonction pure)
---------------------------------------------------------------------------

-- Personnages qui ont une entrée pour recipeID :
-- { key, name, class, readyAt, status, remaining, isMe }, triés par Util.SortRows.
function MainFrame.BuildRows(db, recipeID, now, currentKey)
	local rows = {}
	local chars = type(db) == "table" and db.chars
	if type(chars) ~= "table" then return rows end
	for key, char in pairs(chars) do
		local recipes = type(char) == "table" and char.recipes
		local entry = type(recipes) == "table" and recipes[recipeID]
		if type(entry) == "table" then
			local name = char.name
			if type(name) ~= "string" or name == "" then name = tostring(key) end
			local status, remaining = Util.Status(entry, now)
			rows[#rows + 1] = {
				key = key, name = name, class = char.class, readyAt = entry.readyAt,
				status = status, remaining = remaining, isMe = (key == currentKey),
			}
		end
	end
	return Util.SortRows(rows, now)
end

---------------------------------------------------------------------------
-- Données du jeu (protégées)
---------------------------------------------------------------------------

-- C_Spell[fnName](id), ou nil si l'API manque, échoue ou renvoie un secret.
local function spellValue(fnName, id)
	local S = C_Spell
	local fn = type(S) == "table" and S[fnName]
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, id)
	if not ok or v == nil or Util.IsSecret(v) then return nil end
	return v
end

local function blockTitle(id)
	local name = spellValue("GetSpellName", id)
	if type(name) == "string" and name ~= "" then return name end
	local recipe = Data.RECIPES[id]
	return recipe and recipe.label or tostring(id)
end

---------------------------------------------------------------------------
-- Position
---------------------------------------------------------------------------

local function windowSettings()
	local settings = ns.db and ns.db.settings
	local w = type(settings) == "table" and settings.window
	if type(w) == "table" then return w end
	return nil
end

local function applyPosition()
	local w = windowSettings() or Data.DEFAULT_SETTINGS.window
	local point = type(w.point) == "string" and w.point or "CENTER"
	local x = type(w.x) == "number" and w.x or 0
	local y = type(w.y) == "number" and w.y or 0
	frame:ClearAllPoints()
	frame:SetPoint(point, UIParent, point, x, y)
end

local function round(v)
	return math.floor(v + 0.5)
end

local function startMoving()
	frame:StartMoving()
end

-- Au relâchement : décalage du centre par rapport au centre de l'écran, quelle
-- que soit l'ancre choisie par le jeu pendant le déplacement.
local function stopMoving()
	frame:StopMovingOrSizing()
	local cx, cy = frame:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if type(cx) ~= "number" or type(cy) ~= "number" or type(ux) ~= "number" or type(uy) ~= "number" then return end
	local x, y = round(cx - ux), round(cy - uy)
	local w = windowSettings()
	if w then w.point, w.x, w.y = "CENTER", x, y end
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

local function rowOnEnter(row)
	local d = row.data
	if not d or not GameTooltip then return end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetText(Util.ColorName(d.name, d.class))
	if d.status == "sync" then GameTooltip:AddLine(L.SYNC_TIP, 1, 1, 1, true) end
	GameTooltip:AddLine(format(L.TT_RIGHT_CLICK, L.FORGET_MENU), COLOR_SYNC[1], COLOR_SYNC[2], COLOR_SYNC[3])
	GameTooltip:Show()
end

local function rowOnLeave()
	if GameTooltip then GameTooltip:Hide() end
end

local function rowOnClick(row, button)
	local d = row.data
	if button ~= "RightButton" or not d then return end
	StaticPopup_Show("PROFESSIONCD_FORGET", d.name, nil, d.key)
end

local function createRow(block, i)
	local row = CreateFrame("Button", nil, frame)
	row:SetHeight(ROW_HEIGHT)
	row:RegisterForClicks("RightButtonUp")
	-- glisser depuis une ligne déplace aussi la fenêtre
	row:RegisterForDrag("LeftButton")
	row:SetScript("OnDragStart", startMoving)
	row:SetScript("OnDragStop", stopMoving)
	row:SetScript("OnEnter", rowOnEnter)
	row:SetScript("OnLeave", rowOnLeave)
	row:SetScript("OnClick", rowOnClick)

	local hl = row:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints(row)
	hl:SetColorTexture(1, 1, 1, 0.08)

	row.timeText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.timeText:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	row.timeText:SetJustifyH("RIGHT")

	row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.nameText:SetPoint("LEFT", row, "LEFT", 0, 0)
	row.nameText:SetPoint("RIGHT", row.timeText, "LEFT", -8, 0)
	row.nameText:SetJustifyH("LEFT")
	row.nameText:SetWordWrap(false)

	block.rows[i] = row
	return row
end

local function createBlock(id)
	local b = { recipeID = id, rows = {} }
	b.icon = frame:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(ICON_SIZE, ICON_SIZE)
	b.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.title:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
	b.title:SetJustifyH("LEFT")
	b.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	b.empty:SetJustifyH("LEFT")
	b.empty:SetText(L.NO_CHAR)
	return b
end

local function onShow()
	MainFrame.Refresh()
	if not ticker then ticker = C_Timer.NewTicker(1, MainFrame.Refresh) end
end

local function onHide()
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
end

local function create()
	frame = CreateFrame("Frame", FRAME_NAME, UIParent)
	frame:Hide()
	frame:SetSize(WIDTH, TITLE_HEIGHT + PAD)
	frame:SetFrameStrata("MEDIUM")
	frame:SetToplevel(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:SetClampedToScreen(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", startMoving)
	frame:SetScript("OnDragStop", stopMoving)

	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(frame)
	bg:SetColorTexture(0, 0, 0, 0.8)

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOP", frame, "TOP", 0, -10)
	title:SetText(L.TITLE)

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	close:SetScript("OnClick", function() MainFrame.Hide() end)

	for i, id in ipairs(Data.ORDER) do blocks[i] = createBlock(id) end

	frame:SetScript("OnShow", onShow)
	frame:SetScript("OnHide", onHide)

	local special = UISpecialFrames
	if type(special) == "table" then
		local present = false
		for _, n in ipairs(special) do
			if n == FRAME_NAME then present = true end
		end
		if not present then special[#special + 1] = FRAME_NAME end
	end

	applyPosition()
	MainFrame.frame = frame
end

---------------------------------------------------------------------------
-- Affichage
---------------------------------------------------------------------------

local function fillRow(row, d)
	row.data = d
	local name = Util.ColorName(d.name, d.class)
	if d.isMe then name = name .. " " .. L.YOU end
	row.nameText:SetText(name)
	local text, color
	if d.status == "ready" then
		text, color = L.READY, COLOR_READY
	elseif d.status == "sync" then
		text, color = L.SYNC, COLOR_SYNC
	else
		text, color = Util.FormatRemaining(d.remaining), COLOR_WAIT
	end
	row.timeText:SetText(text)
	row.timeText:SetTextColor(color[1], color[2], color[3])
end

-- Place un élément d'une ligne à la hauteur y (négative, depuis le haut).
local function placeLine(region, y)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + ROW_INDENT, y)
	region:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, y)
end

function MainFrame.Refresh()
	if not frame then return end
	local now = GetServerTime()
	local y = -TITLE_HEIGHT
	for _, b in ipairs(blocks) do
		b.icon:SetTexture(spellValue("GetSpellTexture", b.recipeID) or Data.ICON)
		b.icon:ClearAllPoints()
		b.icon:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, y - (HEADER_HEIGHT - ICON_SIZE) / 2)
		b.title:SetText(blockTitle(b.recipeID))
		y = y - HEADER_HEIGHT

		local rows = MainFrame.BuildRows(ns.db, b.recipeID, now, ns.charKey)
		for i, d in ipairs(rows) do
			local row = b.rows[i] or createRow(b, i)
			fillRow(row, d)
			placeLine(row, y)
			row:Show()
			y = y - ROW_HEIGHT
		end
		for i = #rows + 1, #b.rows do
			b.rows[i].data = nil
			b.rows[i]:Hide()
		end
		if #rows == 0 then
			placeLine(b.empty, y)
			b.empty:Show()
			y = y - ROW_HEIGHT
		else
			b.empty:Hide()
		end
		y = y - BLOCK_GAP
	end
	frame:SetHeight(-y - BLOCK_GAP + PAD)
end

function MainFrame.Show()
	if not frame then create() end
	frame:Show()
end

function MainFrame.Hide()
	if frame then frame:Hide() end
end

function MainFrame.Toggle()
	if frame and frame:IsShown() then
		MainFrame.Hide()
	else
		MainFrame.Show()
	end
end

Core.OnChange(function()
	if frame and frame:IsShown() then MainFrame.Refresh() end
end)

-- Clic droit sur une ligne : confirmation, puis oubli (data = clé du personnage).
StaticPopupDialogs.PROFESSIONCD_FORGET = {
	text = L.FORGET_CONFIRM,
	button1 = YES,
	button2 = NO,
	OnAccept = function(_, key) Core.Forget(key) end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}
