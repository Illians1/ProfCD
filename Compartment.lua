local ADDON_NAME, ns = ...

-- Entrée du menu des addons de la minimap (§10.1). L'infobulle sert aussi au
-- bouton de minimap (tâche 9).
local L, Data, Util = ns.L, ns.Data, ns.Util
local Compartment = {}
ns.Compartment = Compartment

local format = string.format

local COLOR_READY = { 0.25, 1, 0.25 }
local COLOR_WAIT = { 1, 1, 1 }
local COLOR_SYNC = { 0.6, 0.6, 0.6 }

-- Titre, une ligne par recette présente (prêts, sinon prochaine échéance,
-- sinon personnages à synchroniser), aide au clic.
function Compartment.FillTooltip(tip)
	local db = ns.db
	tip:SetText(L.TITLE)
	if type(db) == "table" then
		for _, s in ipairs(ns.Notify.RecipeStatus(db, GetServerTime())) do
			local recipe = Data.RECIPES[s.recipeID]
			local label = recipe and recipe.label or tostring(s.recipeID)
			local value, color
			if #s.ready > 0 then
				value, color = format(L.TT_RECIPE_VALUE, L.READY, Util.JoinNames(s.ready)), COLOR_READY
			elseif s.next then
				value = format(L.TT_RECIPE_VALUE, Util.FormatRemaining(s.next.remaining), s.next.name)
				color = COLOR_WAIT
			else
				value, color = format(L.TT_RECIPE_VALUE, L.SYNC, Util.JoinNames(s.sync)), COLOR_SYNC
			end
			tip:AddDoubleLine(label, value, 1, 0.82, 0, color[1], color[2], color[3])
		end
	end
	tip:AddLine(L.TT_CLICK, 0.6, 0.6, 0.6)
end

-- Fonctions déclarées dans le TOC (AddonCompartmentFunc*).
function ProfessionCD_OnCompartmentClick(addonName, buttonName)
	ns.MainFrame.Toggle()
end

function ProfessionCD_OnCompartmentEnter(addonName, button)
	if not GameTooltip then return end
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	Compartment.FillTooltip(GameTooltip)
	GameTooltip:Show()
end

function ProfessionCD_OnCompartmentLeave(addonName, button)
	if GameTooltip then GameTooltip:Hide() end
end
