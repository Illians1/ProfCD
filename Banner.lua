local ADDON_NAME, ns = ...

-- Bannière discrète (§9.3) : une seule frame, créée à la première utilisation.
-- Un nouvel appel à Show remplace le texte et relance le chrono, sans empilement.
local Data = ns.Data
local Banner = {}
ns.Banner = Banner

local MAX_WIDTH = 420
local ICON_SIZE = 24
local PAD = 8
local OFFSET_Y = -140   -- sous le texte de zone
local LINE_HEIGHT = 14  -- secours si GetStringHeight ne renvoie rien
local MAX_TEXT = MAX_WIDTH - ICON_SIZE - 3 * PAD

local frame, icon, text, anim, fadeOut

local function bannerSeconds()
	local settings = ns.db and ns.db.settings
	local s = type(settings) == "table" and settings.bannerSeconds
	if type(s) ~= "number" or s < 0 then s = Data.DEFAULT_SETTINGS.bannerSeconds end
	return s
end

local function create()
	frame = CreateFrame("Button", nil, UIParent)
	frame:Hide()
	frame:SetFrameStrata("HIGH")
	frame:SetPoint("TOP", UIParent, "TOP", 0, OFFSET_Y)
	frame:EnableMouse(true)
	frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(frame)
	bg:SetColorTexture(0, 0, 0, 0.6)

	icon = frame:CreateTexture(nil, "ARTWORK")
	icon:SetSize(ICON_SIZE, ICON_SIZE)
	icon:SetPoint("LEFT", frame, "LEFT", PAD, 0)

	text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	text:SetPoint("LEFT", icon, "RIGHT", PAD, 0)
	text:SetJustifyH("LEFT")
	text:SetWordWrap(true)
	if text.SetMaxLines then text:SetMaxLines(2) end

	-- Apparition, affichage (délai de départ de la disparition), disparition.
	anim = frame:CreateAnimationGroup()
	local fadeIn = anim:CreateAnimation("Alpha")
	fadeIn:SetFromAlpha(0)
	fadeIn:SetToAlpha(1)
	fadeIn:SetDuration(Data.TIMING.bannerFadeIn)
	fadeIn:SetOrder(1)
	fadeOut = anim:CreateAnimation("Alpha")
	fadeOut:SetFromAlpha(1)
	fadeOut:SetToAlpha(0)
	fadeOut:SetDuration(Data.TIMING.bannerFadeOut)
	fadeOut:SetOrder(2)
	anim:SetScript("OnFinished", function() Banner.Hide() end)

	-- Clic gauche : ouvre la fenêtre (si elle existe) ; les deux clics ferment.
	frame:SetScript("OnClick", function(_, button)
		if button == "LeftButton" and ns.MainFrame and ns.MainFrame.Show then
			ns.MainFrame.Show()
		end
		Banner.Hide()
	end)

	Banner.frame, Banner.anim = frame, anim
end

function Banner.Show(msg, iconTexture)
	if not frame then create() end
	anim:Stop()
	text:SetWidth(MAX_TEXT)
	text:SetText(tostring(msg or ""))
	icon:SetTexture(iconTexture or Data.ICON)
	local w = text:GetStringWidth()
	if type(w) ~= "number" or w <= 0 or w > MAX_TEXT then w = MAX_TEXT end
	text:SetWidth(w)
	local h = text:GetStringHeight()
	if type(h) ~= "number" or h <= 0 then h = LINE_HEIGHT end
	frame:SetSize(w + ICON_SIZE + 3 * PAD, math.max(ICON_SIZE, h) + 2 * PAD)
	fadeOut:SetStartDelay(bannerSeconds())
	frame:SetAlpha(1)
	frame:Show()
	anim:Play()
end

function Banner.Hide()
	if not frame then return end
	anim:Stop()
	frame:Hide()
end

function Banner.IsShown()
	return frame ~= nil and frame:IsShown() and true or false
end

function Banner.GetText()
	return text and text:GetText()
end
