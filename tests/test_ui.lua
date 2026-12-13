-- Tests de MainFrame.lua, Compartment.lua et des commandes /pcd, oublier, reset.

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

local function count(list, value)
	local n = 0
	for _, v in ipairs(list) do
		if v == value then n = n + 1 end
	end
	return n
end

-- Charge l'addon, ouvre une session et ajoute la base de la tâche 6.
-- `before(M)` peut modifier le joueur simulé avant PLAYER_LOGIN.
local function setup(T, before)
	local ns, M = T.load()
	if before then before(M) end
	ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
	ns.Core.Fire("PLAYER_LOGIN")
	for k, c in pairs(F.notifyBase(GetServerTime()).chars) do ns.db.chars[k] = c end
	M.chat = {}
	return ns, M
end

local function slash(msg) SlashCmdList.PROFESSIONCD(msg) end

local function shownRows(block)
	local list = {}
	for _, row in ipairs(block.rows) do
		if row:IsShown() then list[#list + 1] = row end
	end
	return list
end

-- Ligne du bloc dont le nom affiché contient `name`.
local function findRow(block, name)
	for _, row in ipairs(shownRows(block)) do
		if row.nameText:GetText():find(name, 1, true) then return row end
	end
end

local function lyans(M)
	M.player.name, M.player.fullName = "Lyans", "Lyans Minimage"
	M.player.realm, M.player.guid = "", "Player-6941-0079497D"
end

return function(T)
	---------------------------------------------------------------------------
	-- Les 6 tests du plan
	---------------------------------------------------------------------------

	T.test("1. BuildRows : tri, isMe, à synchroniser", function()
		local ns = T.load()
		local now = 1000000
		local db = F.notifyBase(now)
		local rows = ns.MainFrame.BuildRows(db, 17187, now, "Jaina-Ysondre")
		T.eq(#rows, 3)
		T.eq(rows[1].name, "Jaina"); T.eq(rows[2].name, "Thrall"); T.eq(rows[3].name, "Uther")
		T.eq(rows[1].isMe, true); T.eq(rows[2].isMe, false)
		T.eq(rows[1].status, "ready"); T.eq(rows[3].status, "sync")
		T.eq(rows[1].key, "Jaina-Ysondre"); T.eq(rows[1].class, "MAGE")
		local moon = ns.MainFrame.BuildRows(db, 18560, now, "Jaina-Ysondre")
		T.eq(#moon, 1); T.eq(moon[1].name, "Malfurion"); T.eq(moon[1].status, "wait"); T.eq(moon[1].remaining, 18720)
		T.eq(#ns.MainFrame.BuildRows({ chars = {} }, 17187, now, nil), 0)
		-- sans nom : la clé sert de nom
		local anon = ns.MainFrame.BuildRows({ chars = { K = { recipes = { [17187] = {} } } } }, 17187, now, nil)
		T.eq(anon[1].name, "K")
	end)

	T.test("2. ForgetChar (vigilance 4)", function()
		local ns = T.load()
		local db = F.notifyBase(1000000)
		T.eq(ns.Core.ForgetChar(db, "thrall"), "Thrall-Ysondre"); T.eq(db.chars["Thrall-Ysondre"], nil)
		T.eq(ns.Core.ForgetChar(db, "Inconnu"), nil)
		local key, char = ns.Core.ForgetChar(db, "jaina")
		T.eq(key, "Jaina-Ysondre"); T.eq(char.name, "Jaina")
	end)

	T.test("3. Menu des addons : infobulle et clic", function()
		local ns, M = setup(T)
		local btn = CreateFrame("Button")
		ProfessionCD_OnCompartmentEnter("ProfessionCD", btn)
		T.ok(has(M.tooltip, "ProfessionCD"), "titre absent")
		T.ok(has(M.tooltip, "Arcanite"), "ligne Arcanite absente")
		T.ok(has(M.tooltip, "Prêt (Jaina, Thrall)"), "prêts de l'Arcanite absents")
		T.ok(has(M.tooltip, "Étoffe lunaire"), "ligne Étoffe lunaire absente")
		T.ok(has(M.tooltip, "5 h 12 min (Malfurion)"), "échéance de l'Étoffe lunaire absente")
		T.ok(not has(M.tooltip, "Prêtes"), "ancien total encore affiché")
		T.ok(has(M.tooltip, "Clic : afficher la liste"), "aide au clic absente")
		T.ok(GameTooltip:IsShown(), "infobulle cachée")
		ProfessionCD_OnCompartmentLeave("ProfessionCD", btn)
		T.ok(not GameTooltip:IsShown(), "infobulle encore visible")
		ProfessionCD_OnCompartmentClick("ProfessionCD", "LeftButton")
		T.ok(ns.MainFrame.frame:IsShown(), "fenêtre cachée après un clic")
		ProfessionCD_OnCompartmentClick("ProfessionCD", "RightButton")
		T.ok(not ns.MainFrame.frame:IsShown(), "fenêtre visible après deux clics")
	end)

	T.test("3b. Infobulle sans base ni échéance", function()
		local ns, M = T.load()
		ns.Compartment.FillTooltip(GameTooltip)
		T.eq(#M.tooltip, 2); T.ok(has(M.tooltip, "ProfessionCD")); T.ok(has(M.tooltip, "Clic : afficher la liste"))
	end)

	T.test("3c. Infobulle : recette seulement à synchroniser, recette absente", function()
		local ns, M = setup(T)
		ns.db.chars = { u = { name = "Uther", recipes = { [17187] = { known = true } } } }
		ns.Compartment.FillTooltip(GameTooltip)
		T.ok(has(M.tooltip, "Arcanite"), "ligne Arcanite absente")
		T.ok(has(M.tooltip, "À synchroniser (Uther)"), "à synchroniser absent")
		T.ok(not has(M.tooltip, "Étoffe lunaire"), "recette absente affichée")
	end)

	T.test("4. Échap : UISpecialFrames contient la fenêtre, une seule fois", function()
		local ns = setup(T)
		T.eq(count(UISpecialFrames, "ProfessionCDFrame"), 0)
		ns.MainFrame.Show()
		T.eq(count(UISpecialFrames, "ProfessionCDFrame"), 1)
		ns.MainFrame.Hide(); ns.MainFrame.Show(); ns.MainFrame.Toggle(); ns.MainFrame.Toggle()
		T.eq(count(UISpecialFrames, "ProfessionCDFrame"), 1)
		T.eq(ProfessionCDFrame, ns.MainFrame.frame)
	end)

	T.test("5. /pcd reset : confirmation, puis seul le personnage connecté reste", function()
		local ns, M = setup(T)
		M.professions = { { name = "Alchimie", skillLine = 171, rank = 300 } }
		local changes = 0
		ns.Core.OnChange(function() changes = changes + 1 end)
		slash("reset")
		T.eq(M.popups[1], "PROFESSIONCD_RESET")
		T.ok(ns.db.chars["Jaina-Ysondre"] and ns.db.chars["Thrall-Ysondre"], "base modifiée avant confirmation")
		T.eq(changes, 0)
		local dialog = StaticPopupDialogs.PROFESSIONCD_RESET
		T.ok(dialog and dialog.text == ns.L.RESET_CONFIRM, "dialogue de confirmation")
		dialog.OnAccept()
		local keys = {}
		for k in pairs(ns.db.chars) do keys[#keys + 1] = k end
		T.eq(#keys, 1); T.eq(keys[1], ns.charKey)
		T.eq(ns.db.chars[ns.charKey].name, "Thrall")
		T.ok(ns.db.chars[ns.charKey].recipes[17187], "métiers relus aussitôt")
		T.ok(changes >= 1, "DataChanged attendu")
		T.ok(has(M.chat, ns.L.RESET_DONE), "confirmation dans le chat")
	end)

	T.test("6. Globaux : seulement ceux de la liste autorisée", function()
		local ns, M = T.load()
		for k in pairs(M.globalsWritten) do
			T.ok(ALLOWED[k], "global non autorisé au chargement : " .. tostring(k))
		end
		for _, k in ipairs({ "ProfessionCD_OnCompartmentClick", "ProfessionCD_OnCompartmentEnter", "ProfessionCD_OnCompartmentLeave" }) do
			T.eq(type(_G[k]), "function", k)
		end
		local before = {}
		for k in pairs(_G) do before[k] = true end
		ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
		ns.Core.Fire("PLAYER_LOGIN")
		ns.MainFrame.Show()
		slash("reset")
		for k in pairs(_G) do
			if not before[k] then T.ok(ALLOWED[k], "global non autorisé après Show : " .. tostring(k)) end
		end
	end)

	---------------------------------------------------------------------------
	-- Fenêtre
	---------------------------------------------------------------------------

	T.test("Fenêtre : blocs, lignes, couleurs de texte", function()
		local ns = setup(T)
		ns.charKey = "Jaina-Ysondre"
		ns.MainFrame.Show()
		local arc, moon = ns.MainFrame.blocks[1], ns.MainFrame.blocks[2]
		T.eq(arc.title:GetText(), "Transmutation : Arcanite"); T.eq(moon.title:GetText(), "Étoffe lunaire")
		T.eq(arc.icon:GetTexture(), 100000 + 17187)
		local rows = shownRows(arc)
		T.eq(#rows, 3)
		T.ok(rows[1].nameText:GetText():find("Jaina", 1, true)); T.ok(rows[1].nameText:GetText():find("(toi)", 1, true))
		T.ok(rows[1].nameText:GetText():find("ff3fc7eb", 1, true), "couleur de classe")
		T.eq(rows[1].timeText:GetText(), "Prêt")
		T.ok(not rows[2].nameText:GetText():find("(toi)", 1, true))
		T.eq(rows[3].timeText:GetText(), "À synchroniser")
		T.ok(not arc.empty:IsShown(), "« Aucun personnage » affiché à tort")
		local m = shownRows(moon)
		T.eq(#m, 1); T.eq(m[1].timeText:GetText(), "5 h 12 min")
		T.ok(ns.MainFrame.frame:GetHeight() > 0); T.eq(ns.MainFrame.frame:GetWidth(), 360)
	end)

	T.test("Fenêtre : bloc vide et hauteur selon le contenu", function()
		local ns = setup(T)
		ns.MainFrame.Show()
		local full = ns.MainFrame.frame:GetHeight()
		ns.db.chars["Malfurion-Ysondre"] = nil
		ns.Core.DataChanged()
		local moon = ns.MainFrame.blocks[2]
		T.eq(#shownRows(moon), 0)
		T.ok(moon.empty:IsShown()); T.eq(moon.empty:GetText(), "Aucun personnage")
		ns.db.chars["Uther-Ysondre"] = nil
		ns.Core.DataChanged()
		T.ok(ns.MainFrame.frame:GetHeight() < full, "hauteur inchangée")
	end)

	T.test("Fenêtre : ticker d'1 s seulement quand elle est visible", function()
		local ns, M = setup(T)
		T.eq(M.pendingTimers(), 0)
		ns.MainFrame.Show()
		T.eq(M.pendingTimers(), 1)
		M.advance(60)
		T.eq(shownRows(ns.MainFrame.blocks[2])[1].timeText:GetText(), "5 h 11 min")
		ns.MainFrame.Hide()
		T.eq(M.pendingTimers(), 0)
		ns.MainFrame.Show()
		T.eq(M.pendingTimers(), 1, "un seul ticker")
	end)

	T.test("Fenêtre : DataChanged rafraîchit si visible", function()
		local ns = setup(T)
		ns.Core.DataChanged() -- fenêtre jamais créée : aucune erreur
		ns.MainFrame.Show()
		ns.db.chars["Uther-Ysondre"].recipes[17187].readyAt = GetServerTime() + 120
		ns.Core.DataChanged()
		T.eq(findRow(ns.MainFrame.blocks[1], "Uther").timeText:GetText(), "2 min")
		ns.MainFrame.Hide()
		ns.db.chars["Uther-Ysondre"] = nil
		ns.Core.DataChanged()
		T.ok(findRow(ns.MainFrame.blocks[1], "Uther"), "rafraîchie alors qu'elle est cachée")
		ns.MainFrame.Show()
		T.ok(not findRow(ns.MainFrame.blocks[1], "Uther"), "pas de rafraîchissement à l'ouverture")
	end)

	T.test("Fenêtre : infobulle d'une ligne", function()
		local ns, M = setup(T)
		ns.MainFrame.Show()
		local uther = findRow(ns.MainFrame.blocks[1], "Uther")
		uther.scripts.OnEnter(uther)
		T.ok(has(M.tooltip, "Uther")); T.ok(has(M.tooltip, ns.L.SYNC_TIP)); T.ok(has(M.tooltip, ns.L.FORGET_MENU))
		uther.scripts.OnLeave(uther)
		T.ok(not GameTooltip:IsShown())
		local jaina = findRow(ns.MainFrame.blocks[1], "Jaina")
		jaina.scripts.OnEnter(jaina)
		T.ok(not has(M.tooltip, ns.L.SYNC_TIP)); T.ok(has(M.tooltip, ns.L.FORGET_MENU))
	end)

	T.test("Fenêtre : clic droit, oublier après confirmation", function()
		local ns, M = setup(T)
		ns.MainFrame.Show()
		local jaina = findRow(ns.MainFrame.blocks[1], "Jaina")
		jaina.scripts.OnClick(jaina, "LeftButton")
		T.eq(#M.popups, 0, "clic gauche sans effet")
		jaina.scripts.OnClick(jaina, "RightButton")
		T.eq(M.popups[1], "PROFESSIONCD_FORGET")
		T.eq(M.popupArgs[1].a1, "Jaina"); T.eq(M.popupArgs[1].data, "Jaina-Ysondre")
		T.ok(ns.db.chars["Jaina-Ysondre"], "supprimé avant confirmation")
		local dialog = StaticPopupDialogs.PROFESSIONCD_FORGET
		T.eq(dialog.text, ns.L.FORGET_CONFIRM)
		dialog.OnAccept(nil, M.popupArgs[1].data)
		T.eq(ns.db.chars["Jaina-Ysondre"], nil)
		T.ok(not findRow(ns.MainFrame.blocks[1], "Jaina"), "ligne encore affichée")
	end)

	T.test("Fenêtre : oublier le personnage connecté garde son entrée", function()
		local ns = setup(T)
		local key = ns.charKey
		StaticPopupDialogs.PROFESSIONCD_FORGET.OnAccept(nil, key)
		T.ok(type(ns.db.chars[key]) == "table", "entrée du personnage connecté recréée")
		T.eq(type(ns.db.chars[key].recipes), "table")
	end)

	T.test("Fenêtre : position enregistrée au relâchement, restaurée au chargement", function()
		local ns = setup(T)
		ns.MainFrame.Show()
		local f = ns.MainFrame.frame
		T.eq(f.scripts.OnDragStart ~= nil, true)
		f.centerX, f.centerY = 812.4, 300.6
		UIParent.centerX, UIParent.centerY = 640, 400
		f.scripts.OnDragStart(f)
		f.scripts.OnDragStop(f)
		local w = ns.db.settings.window
		T.eq(w.point, "CENTER"); T.eq(w.x, 172); T.eq(w.y, -99)
		local p = { f:GetPoint(1) }
		T.eq(p[1], "CENTER"); T.eq(p[3], "CENTER"); T.eq(p[4], 172); T.eq(p[5], -99)

		-- rechargement : position lue dans les réglages
		local ns2, M2 = T.load()
		ProfessionCDDB = { schema = 1, settings = { window = { point = "TOPLEFT", x = 10, y = -20 } } }
		ns2.Core.Fire("ADDON_LOADED", "ProfessionCD")
		ns2.Core.Fire("PLAYER_LOGIN")
		ns2.MainFrame.Show()
		local q = { ns2.MainFrame.frame:GetPoint(1) }
		T.eq(q[1], "TOPLEFT"); T.eq(q[2], UIParent); T.eq(q[3], "TOPLEFT"); T.eq(q[4], 10); T.eq(q[5], -20)
	end)

	T.test("Fenêtre : nom du jeu absent, libellé court", function()
		local ns = setup(T)
		C_Spell.GetSpellName = nil
		C_Spell.GetSpellTexture = function() error("boom") end
		ns.MainFrame.Show()
		T.eq(ns.MainFrame.blocks[1].title:GetText(), "Arcanite")
		T.eq(ns.MainFrame.blocks[1].icon:GetTexture(), ns.Data.ICON)
	end)

	---------------------------------------------------------------------------
	-- Commandes
	---------------------------------------------------------------------------

	T.test("/pcd : ouvre puis ferme la fenêtre", function()
		local ns = setup(T)
		slash("")
		T.ok(ns.MainFrame.frame and ns.MainFrame.frame:IsShown(), "fenêtre cachée")
		slash("  ")
		T.ok(not ns.MainFrame.frame:IsShown(), "fenêtre encore visible")
	end)

	T.test("/pcd oublier : nom, prénom, introuvable, ambigu, vide", function()
		local ns, M = setup(T, lyans)
		local changes = 0
		ns.Core.OnChange(function() changes = changes + 1 end)
		slash("oublier thrall")
		T.eq(ns.db.chars["Thrall-Ysondre"], nil)
		T.ok(has(M.chat, "Thrall"), "message de succès"); T.eq(changes, 1)

		M.chat = {}
		slash("oublier lyans")
		T.ok(has(M.chat, "Lyans Minimage"), "nom complet attendu")
		T.ok(not has(M.chat, "Player-6941"), "la clé GUID ne doit pas s'afficher")
		T.ok(type(ns.db.chars["Player-6941-0079497D"]) == "table", "entrée du personnage connecté recréée")

		M.chat = {}
		slash("oublier Inconnu")
		T.ok(has(M.chat, "Inconnu"), "message d'introuvable")
		T.eq(changes, 2)

		ns.db.chars["Jaina-Hyjal"] = { name = "Jaina", recipes = {} }
		M.chat = {}
		slash("oublier jaina")
		T.ok(ns.db.chars["Jaina-Ysondre"] and ns.db.chars["Jaina-Hyjal"], "nom ambigu : rien supprimé")
		T.ok(has(M.chat, "jaina"), "message d'introuvable")

		M.chat = {}
		slash("oublier")
		T.ok(has(M.chat, ns.L.HELP_FORGET), "aide attendue")
	end)
end
