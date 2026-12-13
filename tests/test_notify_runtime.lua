-- Tests de Notify.lua (partie runtime), Banner.lua et des commandes associées :
-- résumé de connexion, alertes de session, combat, son, /pcd test, simuler, on/off.

-- Nombre de lignes du chat qui contiennent `needle` (recherche littérale).
local function chatCount(M, needle)
	local n = 0
	for _, line in ipairs(M.chat) do
		if line:find(needle, 1, true) then n = n + 1 end
	end
	return n
end

-- Charge l'addon et ouvre une session. Sauf `noEnter`, simule un /reload
-- (PLAYER_ENTERING_WORLD non initial) pour démarrer Notify tout de suite.
local function start(T, noEnter)
	local ns, M = T.load()
	ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
	ns.Core.Fire("PLAYER_LOGIN")
	if not noEnter then ns.Core.Fire("PLAYER_ENTERING_WORLD", false, true) end
	M.chat = {}
	return ns, M, ns.db.chars[ns.charKey]
end

local function bannerShown(ns)
	return ns.Banner.frame ~= nil and ns.Banner.IsShown() == true
end

-- Compte les appels à ns.Banner.Show.
local function countBanner(ns)
	local c = { n = 0 }
	local orig = ns.Banner.Show
	ns.Banner.Show = function(...)
		c.n = c.n + 1
		return orig(...)
	end
	return c
end

local function slash(msg) SlashCmdList.PROFESSIONCD(msg) end

return function(T)
	---------------------------------------------------------------------------
	-- Les 8 tests du plan
	---------------------------------------------------------------------------

	T.test("1. Hors combat : simuler 30, alerte unique (chat, son, bannière)", function()
		local ns, M, char = start(T)
		slash("debug simuler 30")
		local e = char.recipes[17187]
		T.ok(e, "entrée Arcanite créée")
		T.eq(e.readyAt, GetServerTime() + 30); T.eq(e.source, "cast"); T.eq(e.notified, false)
		T.eq(chatCount(M, "prête sur"), 0, "la confirmation ne doit pas ressembler à une alerte")
		M.advance(32)
		T.eq(chatCount(M, "prête sur Thrall."), 1)
		T.eq(#M.sounds, 1); T.eq(M.sounds[1].id, 12889); T.eq(M.sounds[1].channel, "Master")
		T.ok(bannerShown(ns), "bannière attendue")
		T.eq(ns.Banner.GetText(), "Arcanite prête sur Thrall.")
		T.eq(e.notified, true)
		local lines = #M.chat
		M.advance(120)
		T.eq(#M.chat, lines, "aucune ligne en plus"); T.eq(#M.sounds, 1)
	end)

	T.test("2. Combat : chat tout de suite, bannière et son à PLAYER_REGEN_ENABLED", function()
		local ns, M, char = start(T)
		M.combat = true
		local now = GetServerTime()
		char.recipes[17187] = { known = true, readyAt = now + 5, source = "cast", notified = false }
		char.recipes[18560] = { known = true, readyAt = now + 5, source = "cast", notified = false }
		ns.Core.DataChanged()
		M.advance(7)
		T.eq(chatCount(M, "prête sur"), 2)
		T.eq(#M.sounds, 0)
		T.ok(not bannerShown(ns), "bannière cachée en combat")
		T.eq(char.recipes[17187].notified, true); T.eq(char.recipes[18560].notified, true)
		M.combat = false
		ns.Core.Fire("PLAYER_REGEN_ENABLED")
		T.eq(#M.sounds, 1)
		T.ok(bannerShown(ns), "bannière après le combat")
		T.ok(ns.Banner.GetText():find("2 recharges prêtes", 1, true), "texte : " .. tostring(ns.Banner.GetText()))
		-- file vidée : un second PLAYER_REGEN_ENABLED ne rejoue rien
		M.advance(20)
		ns.Core.Fire("PLAYER_REGEN_ENABLED")
		T.eq(#M.sounds, 1)
	end)

	T.test("3. Deux échéances dans la même seconde : une bannière, un son", function()
		local ns, M, char = start(T)
		local now = GetServerTime()
		char.recipes[17187] = { known = true, readyAt = now + 5, notified = false }
		ns.db.chars["Player-1-00000002"] = { name = "Jaina", class = "MAGE",
			recipes = { [17187] = { known = true, readyAt = now + 5, notified = false } } }
		ns.Core.DataChanged()
		local c = countBanner(ns)
		M.advance(8)
		T.eq(c.n, 1); T.eq(#M.sounds, 1)
		T.eq(chatCount(M, "prête sur"), 2)
		T.eq(ns.Banner.GetText(), "2 recharges prêtes · Arcanite : Jaina, Thrall")
	end)

	T.test("4. Son au plus une fois toutes les 10 s", function()
		local ns, M, char = start(T)
		local now = GetServerTime()
		char.recipes[17187] = { known = true, readyAt = now + 5, notified = false }
		char.recipes[18560] = { known = true, readyAt = now + 10, notified = false }
		ns.Core.DataChanged()
		M.advance(20)
		T.eq(chatCount(M, "prête sur"), 2)
		T.eq(#M.sounds, 1, "deux alertes à 5 s d'intervalle")

		ns, M, char = start(T)
		now = GetServerTime()
		char.recipes[17187] = { known = true, readyAt = now + 5, notified = false }
		char.recipes[18560] = { known = true, readyAt = now + 16, notified = false }
		ns.Core.DataChanged()
		M.advance(25)
		T.eq(chatCount(M, "prête sur"), 2)
		T.eq(#M.sounds, 2, "deux alertes à 11 s d'intervalle")
	end)

	T.test("5. Connexion : recette prête dans le résumé, sans alerte en double (vigilance 3)", function()
		local ns, M, char = start(T, true)
		char.recipes[17187] = { known = true, readyAt = GetServerTime() - 10, source = "recipe", notified = false }
		ns.Core.Fire("PLAYER_ENTERING_WORLD", true, false)
		M.advance(7.9)
		T.eq(chatCount(M, "Thrall"), 0, "résumé trop tôt")
		M.advance(40)
		T.eq(chatCount(M, "Thrall"), 1)
		T.eq(chatCount(M, "Arcanite prête : Thrall"), 1)
		T.eq(chatCount(M, "prête sur"), 0)
		T.eq(char.recipes[17187].notified, true)
		T.eq(#M.sounds, 1, "son du résumé")
		T.ok(bannerShown(ns), "bannière du résumé")
	end)

	T.test("6. /reload : aucun résumé", function()
		local ns, M, char = start(T, true)
		ns.Core.Fire("PLAYER_ENTERING_WORLD", false, true)
		M.advance(40)
		T.eq(chatCount(M, ns.L.SUMMARY_NO_DATA), 0)
		-- recette prête et déjà annoncée : toujours rien
		char.recipes[17187] = { known = true, readyAt = GetServerTime() - 10, notified = true }
		ns.Core.Fire("PLAYER_ENTERING_WORLD", false, true)
		M.advance(40)
		T.eq(chatCount(M, "prête"), 0)
		T.eq(#M.sounds, 0)
	end)

	T.test("7. /pcd son off, puis /pcd test passe outre les réglages", function()
		local ns, M, char = start(T)
		local L = ns.L
		slash("son off")
		T.eq(ns.db.settings.sound, false); T.eq(chatCount(M, L.SOUND_OFF), 1)
		slash("debug simuler 5")
		M.advance(7)
		T.eq(chatCount(M, "prête sur"), 1); T.eq(#M.sounds, 0)
		ns.Banner.Hide()
		slash("banniere off")
		slash("test")
		T.ok(bannerShown(ns), "bannière de test attendue")
		T.eq(#M.sounds, 1)
		slash("son on")
		T.eq(ns.db.settings.sound, true); T.eq(chatCount(M, L.SOUND_ON), 1)
		-- argument invalide : ligne d'aide, réglage inchangé
		slash("son peut-etre")
		T.eq(chatCount(M, L.HELP_SOUND), 1); T.eq(ns.db.settings.sound, true)
		slash("SON OFF")
		T.eq(ns.db.settings.sound, false)
	end)

	T.test("7b. /pcd chat off et /pcd banniere off", function()
		local ns, M, char = start(T)
		local L = ns.L
		slash("chat off")
		T.eq(ns.db.settings.chat, false); T.eq(chatCount(M, L.CHAT_OFF), 1)
		slash("debug simuler 5")
		M.advance(7)
		T.eq(chatCount(M, "prête sur"), 0); T.eq(#M.sounds, 1)
		T.ok(bannerShown(ns))
		T.eq(char.recipes[17187].notified, true)
		slash("chat on")
		T.eq(chatCount(M, L.CHAT_ON), 1)

		ns, M, char = start(T)
		slash("banniere off")
		T.eq(ns.db.settings.banner, false); T.eq(chatCount(M, L.BANNER_OFF), 1)
		slash("debug simuler 5")
		M.advance(7)
		T.eq(chatCount(M, "prête sur"), 1); T.eq(#M.sounds, 1)
		T.ok(not bannerShown(ns), "bannière coupée")
		slash("bannière on")
		T.eq(ns.db.settings.banner, true); T.eq(chatCount(M, L.BANNER_ON), 1)
		slash("chat")
		T.eq(chatCount(M, L.HELP_CHAT), 1)
	end)

	T.test("8. Bannière : une seule frame, texte remplacé, clics", function()
		local ns, M = start(T)
		local B = ns.Banner
		T.eq(B.frame, nil, "frame créée avant la première utilisation")
		B.Show("a")
		local f = B.frame
		T.ok(f, "frame attendue"); T.eq(B.GetText(), "a"); T.ok(B.IsShown())
		B.Show("b")
		T.ok(B.frame == f, "nouvelle frame créée"); T.eq(B.GetText(), "b")
		local n = 0
		for _, fr in ipairs(M.frames) do
			if fr.parent == UIParent then n = n + 1 end
		end
		T.eq(n, 1, "frames enfants de UIParent")
		T.eq(f:GetName(), nil, "la bannière ne doit pas avoir de nom global")
		T.eq(f:GetFrameStrata(), "HIGH")
		T.ok(f:GetWidth() <= 420, "largeur " .. f:GetWidth())
		f.scripts.OnClick(f, "RightButton")
		T.ok(not B.IsShown(), "clic droit : bannière fermée")
		-- clic gauche : ouvre la fenêtre si elle existe, puis ferme
		local opened = false
		ns.MainFrame = { Show = function() opened = true end }
		B.Show("c")
		f.scripts.OnClick(f, "LeftButton")
		T.ok(opened, "fenêtre non ouverte"); T.ok(not B.IsShown())
		-- fin de l'animation : bannière cachée
		B.Show("d")
		local ag = B.anim
		T.ok(ag and ag:IsPlaying(), "animation non lancée")
		ag.scripts.OnFinished(ag)
		T.ok(not B.IsShown(), "bannière visible après l'animation")
		-- texte long : largeur bornée
		B.Show(string.rep("x", 110))
		T.ok(f:GetWidth() <= 420, "largeur " .. f:GetWidth())
	end)

	---------------------------------------------------------------------------
	-- Cas limites
	---------------------------------------------------------------------------

	T.test("simuler : argument invalide, sans personnage, recette déjà présente", function()
		local ns, M, char = start(T)
		slash("debug simuler")
		T.eq(chatCount(M, ns.L.HELP_SIMULATE), 1)
		slash("debug simuler abc")
		T.eq(chatCount(M, ns.L.HELP_SIMULATE), 2)
		slash("debug simuler -5")
		T.eq(chatCount(M, ns.L.HELP_SIMULATE), 3)
		slash("debug autre")
		T.ok(chatCount(M, ns.L.HELP_HEADER) >= 1, "aide attendue")
		T.eq(next(char.recipes), nil)
		-- recette présente : c'est elle qui est simulée
		char.recipes[18560] = { known = true }
		slash("debug Simuler 60")
		T.eq(char.recipes[17187], nil)
		T.eq(char.recipes[18560].readyAt, GetServerTime() + 60)
		-- sans personnage connecté
		local ns2, M2 = T.load()
		M2.chat = {}
		SlashCmdList.PROFESSIONCD("debug simuler 30")
		T.eq(chatCount(M2, ns2.L.SIMULATE_NO_CHAR), 1)
	end)

	T.test("Start deux fois : un seul ticker, minuteurs reprogrammés", function()
		local ns, M, char = start(T)
		M.advance(4) -- lecture différée du Scanner terminée
		local base = M.pendingTimers()
		T.eq(base, 1, "ticker seul attendu")
		ns.Notify.Start()
		ns.Core.Fire("PLAYER_ENTERING_WORLD", false, false)
		M.advance(4)
		T.eq(M.pendingTimers(), base, "minuteurs en trop")
		char.recipes[17187] = { known = true, readyAt = GetServerTime() + 100, notified = false }
		ns.Core.DataChanged(); ns.Core.DataChanged()
		T.eq(M.pendingTimers(), base + 1)
	end)

	T.test("Avant Start : aucune alerte ni minuteur", function()
		local ns, M, char = start(T, true)
		char.recipes[17187] = { known = true, readyAt = GetServerTime() + 5, notified = false }
		ns.Core.DataChanged()
		M.advance(60)
		T.eq(chatCount(M, "prête sur"), 0)
		T.eq(M.pendingTimers(), 0)
	end)

	T.test("Recette oubliée avant la fin de la file : pas d'alerte", function()
		local ns, M, char = start(T)
		char.recipes[17187] = { known = true, readyAt = GetServerTime() + 5, notified = false }
		ns.Core.DataChanged()
		M.advance(6.5) -- minuteur échu, file pas encore vidée
		char.recipes[17187] = nil
		M.advance(5)
		T.eq(chatCount(M, "prête sur"), 0); T.eq(#M.sounds, 0)
	end)
end
