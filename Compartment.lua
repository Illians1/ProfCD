local ADDON_NAME, ns = ...

-- Entrée du menu des addons de la minimap (§10.1). L'infobulle sert aussi au
-- bouton de minimap (tâche 9).
local L, Data, Util = ns.L, ns.Data, ns.Util
local Compartment = {}
ns.Compartment = Compartment

local format = string.format

-- Titre, nombre de recettes prêtes, prochaine échéance, aide au clic.
function Compartment.FillTooltip(tip)
	local db = ns.db
	local now = GetServerTime()
	local hasDB = type(db) == "table"
	tip:SetText(L.TITLE)
	tip:AddLine(format(L.TT_READY, hasDB and ns.Notify.CountReady(db, now) or 0), 1, 1, 1)
	local nx = hasDB and ns.Notify.FindNext(db, now)
	if nx then
		local recipe = Data.RECIPES[nx.recipeID]
		local label = recipe and recipe.label or tostring(nx.recipeID)
		tip:AddLine(format(L.TT_NEXT, label, nx.name, Util.FormatRemaining(nx.remaining)), 1, 1, 1)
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
