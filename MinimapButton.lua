local ADDON_NAME, ns = ...

-- Bouton fait maison autour de la minimap (§10.4) : clic → fenêtre, glisser le
-- long du bord, même infobulle que le menu des addons.
local L, Data = ns.L, ns.Data
local MinimapButton = {}
ns.MinimapButton = MinimapButton

local SIZE = 31
local ICON_SIZE = 20
local BORDER_SIZE = 53
local EDGE_OFFSET = 10      -- distance du bouton au bord de la minimap
local DEFAULT_ANGLE = 225
local BORDER_TEXTURE = "Interface\\Minimap\\MiniMap-TrackingBorder"
local HIGHLIGHT_TEXTURE = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"

local button
local dragAngle  -- angle courant pendant un glisser, nil sinon

---------------------------------------------------------------------------
-- Calculs (fonctions pures)
---------------------------------------------------------------------------

-- Décalage depuis le centre de la minimap pour un angle en degrés
-- (0 = droite, 90 = haut).
function MinimapButton.PositionFromAngle(angleDeg, radius)
	local rad = math.rad(angleDeg)
	return math.cos(rad) * radius, math.sin(rad) * radius
end

-- Angle, dans [0, 360), du curseur (cx, cy) vu du centre (mx, my).
function MinimapButton.AngleFromCursor(cx, cy, mx, my)
	local deg = math.deg(math.atan2(cy - my, cx - mx))
	if deg < 0 then deg = deg + 360 end
	return deg
end

---------------------------------------------------------------------------
-- Réglages et position
---------------------------------------------------------------------------

local function minimapSettings()
	local settings = ns.db and ns.db.settings
	local m = type(settings) == "table" and settings.minimap
	if type(m) == "table" then return m end
	return nil
end

local function savedAngle()
	local m = minimapSettings()
	if m and type(m.angle) == "number" and m.angle == m.angle then return m.angle end
	return DEFAULT_ANGLE
end

local function place(angle)
	local radius = Minimap:GetWidth() / 2 + EDGE_OFFSET
	local x, y = MinimapButton.PositionFromAngle(angle, radius)
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function MinimapButton.UpdatePosition()
	if not button or not Minimap then return end
	place(dragAngle or savedAngle())
end

-- Angle du curseur par rapport au centre de la minimap, ou nil.
local function cursorAngle()
	if type(GetCursorPosition) ~= "function" then return nil end
	local cx, cy = GetCursorPosition()
	local mx, my = Minimap:GetCenter()
	if type(cx) ~= "number" or type(cy) ~= "number" or type(mx) ~= "number" or type(my) ~= "number" then
		return nil
	end
	local scale = UIParent and UIParent:GetEffectiveScale() or 1
	if type(scale) ~= "number" or scale <= 0 then scale = 1 end
	return MinimapButton.AngleFromCursor(cx / scale, cy / scale, mx, my)
end

---------------------------------------------------------------------------
-- Scripts
---------------------------------------------------------------------------

local function onUpdate(self)
	local angle = cursorAngle()
	if angle then
		dragAngle = angle
		place(angle)
	end
end

local function onDragStart(self)
	if GameTooltip then GameTooltip:Hide() end
	dragAngle = savedAngle()
	self:SetScript("OnUpdate", onUpdate)
end

local function onDragStop(self)
	self:SetScript("OnUpdate", nil)
	onUpdate(self)
	local m = minimapSettings()
	if m and dragAngle then m.angle = dragAngle end
	dragAngle = nil
	MinimapButton.UpdatePosition()
end

local function onClick()
	if ns.MainFrame then ns.MainFrame.Toggle() end
end

local function onEnter(self)
	if dragAngle or not GameTooltip then return end
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	ns.Compartment.FillTooltip(GameTooltip)
	GameTooltip:AddLine(L.TT_DRAG, 0.6, 0.6, 0.6)
	GameTooltip:Show()
end

local function onLeave()
	if GameTooltip then GameTooltip:Hide() end
end

---------------------------------------------------------------------------
-- Construction et affichage
---------------------------------------------------------------------------

-- Crée le bouton (une seule fois) et applique les réglages.
function MinimapButton.Create()
	if button then return button end
	if not Minimap or not minimapSettings() then return nil end

	button = CreateFrame("Button", nil, Minimap)
	button:SetSize(SIZE, SIZE)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
	button:RegisterForClicks("AnyUp")
	button:RegisterForDrag("LeftButton")

	local icon = button:CreateTexture(nil, "BACKGROUND")
	icon:SetSize(ICON_SIZE, ICON_SIZE)
	icon:SetPoint("TOPLEFT", button, "TOPLEFT", 6, -5)
	icon:SetTexture(Data.ICON)
	icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)

	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetSize(BORDER_SIZE, BORDER_SIZE)
	border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
	border:SetTexture(BORDER_TEXTURE)

	button:SetHighlightTexture(HIGHLIGHT_TEXTURE, "ADD")

	button:SetScript("OnClick", onClick)
	button:SetScript("OnDragStart", onDragStart)
	button:SetScript("OnDragStop", onDragStop)
	button:SetScript("OnEnter", onEnter)
	button:SetScript("OnLeave", onLeave)

	MinimapButton.button = button
	MinimapButton.UpdatePosition()
	button:SetShown(not minimapSettings().hide)
	return button
end

-- Affiche ou cache le bouton (le crée au besoin pour l'afficher).
function MinimapButton.SetShown(show)
	if show and not button then MinimapButton.Create() end
	if button then button:SetShown(show and true or false) end
end

-- Après Core, qui pose ns.db sur ADDON_LOADED ou PLAYER_LOGIN.
ns.Core.On("PLAYER_LOGIN", MinimapButton.Create)
