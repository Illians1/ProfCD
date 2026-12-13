-- Tests de MinimapButton.lua et de /pcd minimap on|off.

local F = dofile("tests/fixtures.lua")

-- Globaux que l'addon a le droit de créer (Contraintes globales du plan).
local ALLOWED = {
	ProfessionCDDB = true,
	ProfessionCD_OnCompartmentClick = true,
	ProfessionCD_OnCompartmentEnter = true,
	ProfessionCD_OnCompartmentLeave = true,
	SLASH_PROFESSIONCD1 = true,
	ProfessionCDFrame = true,
}

local function has(list, needle)
	for _, line in ipairs(list) do
		if type(line) == "string" and line:find(needle, 1, true) then return true end
	end
	return false
end

local function near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-6 end

-- Charge l'addon et ouvre une session. `before(M)` agit avant ADDON_LOADED.
local function setup(T, before)
	local ns, M = T.load()
	if before then before(M) end
	ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
	ns.Core.Fire("PLAYER_LOGIN")
	M.chat = {}
	return ns, M
end

local function slash(msg) SlashCmdList.PROFESSIONCD(msg) end

return function(T)
	T.test("Fonctions pures : position et angle", function()
		local ns = T.load()
		local B = ns.MinimapButton
		local x, y = B.PositionFromAngle(0, 80)
		T.ok(near(x, 80) and near(y, 0), "angle 0")
		x, y = B.PositionFromAngle(90, 80)
		T.ok(near(x, 0) and near(y, 80), "angle 90")
		T.eq(B.AngleFromCursor(600, 500, 500, 500), 0)
		T.eq(B.AngleFromCursor(500, 600, 500, 500), 90)
		T.eq(B.AngleFromCursor(400, 500, 500, 500), 180)
		T.eq(B.AngleFromCursor(500, 400, 500, 500), 270) -- jamais négatif
	end)

	T.test("Création à la connexion : bouton sans nom, posé à 225°", function()
		local ns = setup(T)
		local btn = ns.MinimapButton.button
		T.ok(btn, "bouton absent")
		T.eq(btn:GetName(), nil)
		T.eq(btn:GetParent(), Minimap)
		T.ok(btn:IsShown(), "bouton caché")
		T.eq(btn:GetNumPoints(), 1)
		local p = { btn:GetPoint(1) }
		T.eq(p[1], "CENTER"); T.eq(p[2], Minimap); T.eq(p[3], "CENTER")
		local r = 140 / 2 + 10
		T.ok(near(p[4], math.cos(math.rad(225)) * r), "x"); T.ok(near(p[5], math.sin(math.rad(225)) * r), "y")
	end)

	T.test("Glisser : OnUpdate le temps du glisser, angle enregistré au relâchement", function()
		local ns, M = setup(T)
		local btn = ns.MinimapButton.button
		T.eq(btn.scripts.OnUpdate, nil)
		M.cursor = { x = 600, y = 500 }
		btn.scripts.OnDragStart(btn)
		local onUpdate = btn.scripts.OnUpdate
		T.eq(type(onUpdate), "function", "OnUpdate absent pendant le glisser")
		onUpdate(btn, 0.016)
		T.eq(ns.db.settings.minimap.angle, 225, "angle enregistré avant le relâchement")
		local p = { btn:GetPoint(1) }
		T.ok(near(p[4], 80) and near(p[5], 0), "le bouton suit le curseur")
		M.cursor = { x = 500, y = 600 }
		onUpdate(btn, 0.016)
		btn.scripts.OnDragStop(btn)
		T.eq(btn.scripts.OnUpdate, nil, "OnUpdate encore posé")
		T.eq(ns.db.settings.minimap.angle, 90)
		p = { btn:GetPoint(1) }
		T.ok(near(p[4], 0) and near(p[5], 80), "position finale")
		T.eq(btn:GetNumPoints(), 1)
	end)

	T.test("Glisser : position du curseur relue au relâchement", function()
		local ns, M = setup(T)
		local btn = ns.MinimapButton.button
		btn.scripts.OnDragStart(btn)
		M.cursor = { x = 600, y = 500 }
		btn.scripts.OnDragStop(btn)
		T.eq(ns.db.settings.minimap.angle, 0)
	end)

	T.test("Clic gauche ou droit : ouvre puis ferme la fenêtre", function()
		local ns = setup(T)
		local btn = ns.MinimapButton.button
		btn.scripts.OnClick(btn, "LeftButton")
		T.ok(ns.MainFrame.frame and ns.MainFrame.frame:IsShown(), "fenêtre cachée")
		btn.scripts.OnClick(btn, "RightButton")
		T.ok(not ns.MainFrame.frame:IsShown(), "fenêtre encore visible")
	end)

	T.test("/pcd minimap off|on", function()
		local ns, M = setup(T)
		local btn = ns.MinimapButton.button
		slash("minimap off")
		T.eq(ns.db.settings.minimap.hide, true); T.ok(not btn:IsShown(), "bouton visible")
		T.ok(has(M.chat, ns.L.MINIMAP_OFF), "confirmation off")
		slash("minimap ON")
		T.eq(ns.db.settings.minimap.hide, false); T.ok(btn:IsShown(), "bouton caché")
		T.ok(has(M.chat, ns.L.MINIMAP_ON), "confirmation on")
		M.chat = {}
		slash("minimap truc")
		T.ok(has(M.chat, ns.L.HELP_MINIMAP), "aide attendue")
		T.eq(ns.db.settings.minimap.hide, false)
	end)

	T.test("Réglage hide = true : bouton caché dès la connexion, angle repris", function()
		local ns = setup(T, function()
			ProfessionCDDB = { schema = 1, settings = { minimap = { hide = true, angle = 90 } } }
		end)
		local btn = ns.MinimapButton.button
		T.ok(not (btn and btn:IsShown()), "bouton visible")
		slash("minimap on")
		btn = ns.MinimapButton.button
		T.ok(btn and btn:IsShown(), "bouton caché après on")
		local p = { btn:GetPoint(1) }
		T.ok(near(p[4], 0) and near(p[5], 80), "angle enregistré non repris")
	end)

	T.test("Survol : infobulle du menu des addons plus l'aide au glisser", function()
		local ns, M = setup(T)
		for k, c in pairs(F.notifyBase(GetServerTime()).chars) do ns.db.chars[k] = c end
		local btn = ns.MinimapButton.button
		btn.scripts.OnEnter(btn)
		T.ok(has(M.tooltip, "ProfessionCD"), "titre absent")
		T.ok(has(M.tooltip, "Prêt (Jaina, Thrall)"), "ligne de l'Arcanite absente")
		T.ok(has(M.tooltip, "Clic : afficher la liste"), "aide au clic absente")
		T.ok(has(M.tooltip, "Glisser : déplacer le bouton"), "aide au glisser absente")
		T.ok(GameTooltip:IsShown(), "infobulle cachée")
		btn.scripts.OnLeave(btn)
		T.ok(not GameTooltip:IsShown(), "infobulle encore visible")
	end)

	T.test("Sans minimap : aucune erreur", function()
		local ns = setup(T, function() Minimap = nil end)
		T.eq(ns.MinimapButton.button, nil)
		slash("minimap off")
		slash("minimap on")
		T.eq(ns.db.settings.minimap.hide, false)
	end)

	T.test("Globaux : aucun nouveau", function()
		local ns, M = T.load()
		for k in pairs(M.globalsWritten) do
			T.ok(ALLOWED[k], "global non autorisé au chargement : " .. tostring(k))
		end
		local before = {}
		for k in pairs(_G) do before[k] = true end
		ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
		ns.Core.Fire("PLAYER_LOGIN")
		local btn = ns.MinimapButton.button
		btn.scripts.OnDragStart(btn)
		btn.scripts.OnUpdate(btn, 0.016)
		btn.scripts.OnDragStop(btn)
		btn.scripts.OnEnter(btn)
		btn.scripts.OnClick(btn, "LeftButton")
		slash("minimap off")
		for k in pairs(_G) do
			if not before[k] then T.ok(ALLOWED[k], "global non autorisé : " .. tostring(k)) end
		end
	end)
end
