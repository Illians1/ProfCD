-- Tests de Core.lua : base de données, migration, évènements, anti-rebond.
-- Chaque test recharge l'addon depuis ProfessionCD.toc (T.load() sans argument).

-- Globaux que l'addon a le droit de créer (Contraintes globales du plan).
local ALLOWED = {
	ProfessionCDDB = true,
	ProfessionCD_OnCompartmentClick = true,
	ProfessionCD_OnCompartmentEnter = true,
	ProfessionCD_OnCompartmentLeave = true,
	SLASH_PROFESSIONCD1 = true,
	ProfessionCDFrame = true,
}

local function count(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n
end

return function(T)
	T.test("InitDB : base neuve", function()
		local ns = T.load()
		local C = ns.Core
		local db = C.InitDB(nil)
		T.eq(db.schema, 1); T.eq(db.settings.soundKitID, 12889); T.eq(type(db.chars), "table")
		T.eq(count(db.chars), 0)
		T.eq(C.InitDB("x").schema, 1)
		T.eq(C.InitDB({ schema = 99, chars = { a = {} } }).chars.a, nil)
		-- schéma absent : base neuve, même si des réglages traînent
		local noSchema = C.InitDB({ settings = { sound = false }, chars = { ["A-R"] = { recipes = {} } } })
		T.eq(noSchema.schema, 1); T.eq(noSchema.settings.sound, true); T.eq(noSchema.chars["A-R"], nil)
		-- copie profonde des défauts : deux bases ne partagent rien
		local a, b = C.InitDB(nil), C.InitDB(nil)
		T.ok(a.settings ~= b.settings and a.settings.window ~= b.settings.window, "réglages partagés")
		T.ok(a.settings ~= ns.Data.DEFAULT_SETTINGS, "défauts réutilisés tels quels")
		a.settings.minimap.angle = 10
		T.eq(ns.Data.DEFAULT_SETTINGS.minimap.angle, 225)
	end)

	T.test("InitDB : SavedVariables partielles (vigilance 5)", function()
		local ns = T.load()
		local C = ns.Core
		local p = C.InitDB({ schema = 1, settings = { sound = false }, chars = { bad = 3, ["A-R"] = { name = "A", recipes = { [17187] = { readyAt = 5 }, [999] = {} } } } })
		T.eq(p.settings.sound, false); T.eq(p.settings.bannerSeconds, 6); T.eq(p.settings.window.point, "CENTER")
		T.eq(p.settings.minimap.angle, 225); T.eq(p.settings.minimap.hide, false)
		T.eq(p.chars.bad, nil); T.ok(p.chars["A-R"].recipes[17187]); T.eq(p.chars["A-R"].recipes[999], nil)
		T.eq(p.chars["A-R"].recipes[17187].readyAt, 5)

		local q = C.InitDB({ schema = 1, settings = { window = { x = 12 }, bannerSeconds = "x" },
			chars = { ["B-R"] = { name = "B" }, ["C-R"] = { name = "C", recipes = { [17187] = 5, [18560] = { readyAt = "demain" } } } } })
		T.eq(q.settings.window.x, 12); T.eq(q.settings.window.point, "CENTER"); T.eq(q.settings.window.y, 0)
		T.eq(q.settings.bannerSeconds, 6, "type incohérent remplacé")
		T.eq(type(q.chars["B-R"].recipes), "table")
		T.eq(q.chars["C-R"].recipes[17187], nil)
		T.ok(q.chars["C-R"].recipes[18560], "entrée gardée"); T.eq(q.chars["C-R"].recipes[18560].readyAt, nil)

		T.eq(C.InitDB({ schema = 1, settings = "x" }).settings.chat, true)
		T.eq(count(C.InitDB({ schema = 1, chars = "x" }).chars), 0)
	end)

	T.test("ADDON_LOADED : charge ProfessionCDDB", function()
		local ns = T.load()
		ns.Core.Fire("ADDON_LOADED", "AutreAddon")
		T.eq(ns.db, nil)
		ProfessionCDDB = { schema = 1, settings = { chat = false } }
		ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
		T.eq(ProfessionCDDB, ns.db); T.eq(ns.db.settings.chat, false); T.eq(ns.db.settings.banner, true)
	end)

	T.test("ADDON_LOADED sans SavedVariables : base neuve", function()
		local ns = T.load()
		ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
		T.eq(ProfessionCDDB, ns.db); T.eq(ns.db.schema, 1)
	end)

	T.test("PLAYER_LOGIN : enregistre le personnage connecté", function()
		local ns, M = T.load()
		ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
		ns.Core.Fire("PLAYER_LOGIN")
		T.eq(ns.charKey, "Player-1-00000001")
		local c = ns.db.chars["Player-1-00000001"]
		T.eq(c.class, "SHAMAN"); T.eq(c.name, "Thrall"); T.eq(c.realm, "Ysondre")
		T.eq(c.lastSeen, GetServerTime()); T.eq(type(c.recipes), "table")
		c.recipes[17187] = { readyAt = 42 }
		M.advance(10)
		ns.Core.Fire("PLAYER_LOGIN")
		T.eq(c.lastSeen, GetServerTime()); T.eq(ns.db.chars["Player-1-00000001"].recipes[17187].readyAt, 42)
	end)

	T.test("PLAYER_LOGIN façon Forever : pas de royaume, nom complet, clé GUID", function()
		local ns, M = T.load()
		M.player.name, M.player.fullName = "Lyans", "Lyans Minimage"
		M.player.realm, M.player.guid = "", "Player-6941-0079497D"
		ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
		ns.Core.Fire("PLAYER_LOGIN")
		T.eq(ns.charKey, "Player-6941-0079497D")
		local c = ns.db.chars["Player-6941-0079497D"]
		T.ok(c, "personnage non enregistré")
		T.eq(c.name, "Lyans Minimage"); T.eq(c.realm, nil); T.eq(c.class, "SHAMAN")
	end)

	T.test("PLAYER_LOGIN sans GUID ni royaume : clé = nom", function()
		local ns, M = T.load()
		M.player.name, M.player.realm, M.player.guid = "Lyans", "", nil
		ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
		ns.Core.Fire("PLAYER_LOGIN")
		T.eq(ns.charKey, "Lyans"); T.ok(ns.db.chars.Lyans)
	end)

	T.test("EnsureChar", function()
		local ns = T.load()
		local db = ns.Core.InitDB(nil)
		local c = ns.Core.EnsureChar(db, "Jaina-Ysondre", { name = "Jaina", realm = "Ysondre", class = "MAGE" }, 100)
		T.eq(db.chars["Jaina-Ysondre"], c); T.eq(c.lastSeen, 100); T.eq(c.class, "MAGE")
		c.recipes[18560] = { readyAt = 7 }
		local c2 = ns.Core.EnsureChar(db, "Jaina-Ysondre", { name = "Jaina", realm = "Ysondre" }, 200)
		T.eq(c2, c); T.eq(c.lastSeen, 200); T.eq(c.class, "MAGE"); T.eq(c.recipes[18560].readyAt, 7)
	end)

	T.test("ForgetChar (vigilance 4)", function()
		local ns = T.load()
		local F = ns.Core.ForgetChar
		local function base()
			return { chars = {
				["Thrall-Ysondre"] = { name = "Thrall", recipes = {} },
				["Élodie-Ysondre"] = { name = "Élodie", recipes = {} },
				["Jaina-Ysondre"] = { name = "Jaina", recipes = {} },
				["Jaina-Hyjal"] = { name = "Jaina", recipes = {} },
			} }
		end
		local db = base()
		T.eq(F(db, "Thrall-Ysondre"), "Thrall-Ysondre"); T.eq(db.chars["Thrall-Ysondre"], nil)
		db = base(); T.eq(F(db, "thrall"), "Thrall-Ysondre"); T.eq(db.chars["Thrall-Ysondre"], nil)
		db = base(); T.eq(F(db, "  THRALL "), "Thrall-Ysondre")
		db = base(); T.eq(F(db, "thrall-ysondre"), "Thrall-Ysondre")
		db = base(); T.eq(F(db, "élodie"), "Élodie-Ysondre"); T.eq(db.chars["Élodie-Ysondre"], nil)
		db = base()
		T.eq(F(db, "Inconnu"), nil); T.eq(F(db, ""), nil); T.eq(F(db, nil), nil)
		T.eq(F(db, "jaina"), nil, "nom ambigu"); T.ok(db.chars["Jaina-Ysondre"] and db.chars["Jaina-Hyjal"])
		T.eq(F(db, "Jaina-Hyjal"), "Jaina-Hyjal"); T.ok(db.chars["Jaina-Ysondre"])
	end)

	T.test("ForgetChar : clé GUID, nom complet ou prénom (Forever)", function()
		local ns = T.load()
		local F = ns.Core.ForgetChar
		local function base()
			return { chars = {
				["Player-6941-0079497D"] = { name = "Lyans Minimage", recipes = {} },
				["Player-6941-00000002"] = { name = "Aube Claire", recipes = {} },
				["Player-6941-00000003"] = { name = "Aube Sombre", recipes = {} },
			} }
		end
		local db = base()
		T.eq(F(db, "lyans"), "Player-6941-0079497D"); T.eq(db.chars["Player-6941-0079497D"], nil)
		db = base(); T.eq(F(db, "LYANS MINIMAGE"), "Player-6941-0079497D")
		db = base(); T.eq(F(db, "Player-6941-0079497D"), "Player-6941-0079497D")
		db = base(); T.eq(F(db, "aube claire"), "Player-6941-00000002"); T.ok(db.chars["Player-6941-00000003"])
		db = base(); T.eq(F(db, "aube"), nil, "prénom ambigu")
		T.ok(db.chars["Player-6941-00000002"] and db.chars["Player-6941-00000003"])
		T.eq(F(db, "minimage"), nil, "le nom de famille seul ne suffit pas")
	end)

	T.test("On et Fire : écouteurs appelés dans l'ordre avec les arguments", function()
		local ns = T.load()
		local seen = {}
		ns.Core.On("TEST_EVENT", function(a, b) seen[#seen + 1] = "1:" .. a .. b end)
		ns.Core.On("TEST_EVENT", function(a, b) seen[#seen + 1] = "2:" .. a .. b end)
		ns.Core.Fire("TEST_EVENT", "x", "y")
		T.eq(#seen, 2); T.eq(seen[1], "1:xy"); T.eq(seen[2], "2:xy")
		ns.Core.Fire("AUTRE_EVENT", "z")
		T.eq(#seen, 2)
	end)

	T.test("On : évènement enregistré sur la frame, déclenché par le jeu", function()
		local ns, M = T.load()
		local got
		ns.Core.On("TEST_EVENT", function(a) got = a end)
		M.fire("TEST_EVENT", "jeu")
		T.eq(got, "jeu")
	end)

	T.test("OnUnit : filtre par unité, via RegisterUnitEvent", function()
		local ns, M = T.load()
		local calls = {}
		ns.Core.OnUnit("UNIT_SPELLCAST_SUCCEEDED", "player", function(unit, guid, id) calls[#calls + 1] = { unit, guid, id } end)
		local registered
		for _, f in ipairs(M.frames) do
			local ev = f.events.UNIT_SPELLCAST_SUCCEEDED
			if type(ev) == "table" then
				for _, u in ipairs(ev) do if u == "player" then registered = true end end
			end
		end
		T.ok(registered, "RegisterUnitEvent(\"UNIT_SPELLCAST_SUCCEEDED\", \"player\") attendu")
		ns.Core.Fire("UNIT_SPELLCAST_SUCCEEDED", "target", "g0", 1)
		T.eq(#calls, 0)
		ns.Core.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 17187)
		T.eq(#calls, 1); T.eq(calls[1][1], "player"); T.eq(calls[1][2], "guid"); T.eq(calls[1][3], 17187)
	end)

	T.test("Debounce : un seul appel après le dernier déclenchement", function()
		local ns, M = T.load()
		local n = 0
		for _ = 1, 5 do ns.Core.Debounce("k", 0.5, function() n = n + 1 end); M.advance(0.1) end
		T.eq(n, 0, "appelé avant le délai")
		M.advance(1); T.eq(n, 1)
		M.advance(5); T.eq(n, 1)
		-- clés indépendantes
		local a, b = 0, 0
		ns.Core.Debounce("a", 0.5, function() a = a + 1 end)
		ns.Core.Debounce("b", 0.5, function() b = b + 1 end)
		M.advance(0.6); T.eq(a, 1); T.eq(b, 1)
	end)

	T.test("OnChange et DataChanged", function()
		local ns = T.load()
		local a, b = 0, 0
		ns.Core.OnChange(function() a = a + 1 end)
		ns.Core.OnChange(function() b = b + 1 end)
		ns.Core.DataChanged()
		T.eq(a, 1); T.eq(b, 1)
	end)

	T.test("Globaux : seulement ceux de la liste autorisée", function()
		local ns, M = T.load()
		for k in pairs(M.globalsWritten) do
			T.ok(ALLOWED[k], "global non autorisé au chargement : " .. tostring(k))
		end
		local before = {}
		for k in pairs(_G) do before[k] = true end
		ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
		ns.Core.Fire("PLAYER_LOGIN")
		for k in pairs(_G) do
			if not before[k] then T.ok(ALLOWED[k], "global non autorisé après les évènements : " .. tostring(k)) end
		end
		T.ok(ProfessionCDDB ~= nil)
	end)
end
