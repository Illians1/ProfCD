-- Tests de Notify.lua : calculs purs (prêts, minuteurs, résumé, alertes).

local F = dofile("tests/fixtures.lua")

local function validUtf8(s)
	local i, n = 1, #s
	while i <= n do
		local c = s:byte(i)
		local len = (c < 0x80 and 1) or (c >= 0xF0 and 4) or (c >= 0xE0 and 3) or (c >= 0xC0 and 2) or nil
		if not len then return false end
		for j = i + 1, i + len - 1 do
			local d = s:byte(j)
			if not d or d < 0x80 or d > 0xBF then return false end
		end
		i = i + len
	end
	return true
end

local function names(items)
	local out = {}
	for i, it in ipairs(items) do out[i] = it.name end
	return table.concat(out, ",")
end

local function hasLine(lines, needle)
	for _, l in ipairs(lines) do
		if l:find(needle, 1, true) then return true end
	end
	return false
end

return function(T)
	local now = 1765480000

	T.test("CollectReady, CollectDue, CountReady", function()
		local ns = T.load()
		local N, db = ns.Notify, F.notifyBase(now)
		local ready = N.CollectReady(db, now)
		T.eq(#ready, 2); T.eq(names(ready), "Jaina,Thrall")
		T.eq(ready[1].key, "Jaina-Ysondre"); T.eq(ready[1].recipeID, 17187)
		local due = N.CollectDue(db, now)
		T.eq(#due, 1); T.eq(due[1].name, "Jaina")
		T.eq(N.CountReady(db, now), 2)
	end)

	T.test("ComputeTimers : échéances futures seulement", function()
		local ns = T.load()
		local timers = ns.Notify.ComputeTimers(F.notifyBase(now), now)
		T.eq(#timers, 1)
		T.eq(timers[1].key, "Malfurion-Ysondre"); T.eq(timers[1].recipeID, 18560); T.eq(timers[1].delay, 18721)
	end)

	T.test("FindNext", function()
		local ns = T.load()
		local N = ns.Notify
		local nx = N.FindNext(F.notifyBase(now), now)
		T.eq(nx.name, "Malfurion"); T.eq(nx.key, "Malfurion-Ysondre"); T.eq(nx.recipeID, 18560); T.eq(nx.remaining, 18720)
		T.eq(N.FindNext({ chars = {} }, now), nil)
		-- égalité : Arcanite avant Étoffe lunaire
		local db = { chars = {
			a = { name = "Zed", recipes = { [18560] = { readyAt = now + 60 } } },
			b = { name = "Ana", recipes = { [17187] = { readyAt = now + 60 } } },
		} }
		T.eq(N.FindNext(db, now).recipeID, 17187)
	end)

	T.test("BuildLoginSummary : prêts, rappel À synchroniser, bannière", function()
		local ns = T.load()
		local db = F.notifyBase(now)
		local s = ns.Notify.BuildLoginSummary(db, now)
		T.eq(s.chat[1], "Arcanite prête : Jaina, Thrall")
		T.ok(hasLine(s.chat, "À synchroniser : Uther (Arcanite)"), "ligne À synchroniser")
		T.eq(#s.chat, 2)
		T.eq(s.banner:sub(1, #"2 recharges prêtes · Arcanite : Jaina, Thrall"), "2 recharges prêtes · Arcanite : Jaina, Thrall")
		T.eq(#s.announced, 2); T.eq(names(s.announced), "Jaina,Thrall")
		-- la base n'est pas modifiée
		T.eq(db.chars["Jaina-Ysondre"].recipes[17187].notified, false)
		T.eq(db.chars["Thrall-Ysondre"].recipes[17187].notified, true)
	end)

	T.test("BuildLoginSummary : aucun prêt, prochaine échéance", function()
		local ns = T.load()
		local db = F.notifyBase(now)
		db.chars["Thrall-Ysondre"].recipes[17187].readyAt = now + 90000
		db.chars["Jaina-Ysondre"].recipes[17187].readyAt = now + 90000
		local s = ns.Notify.BuildLoginSummary(db, now)
		T.eq(s.chat[1], "Aucune recharge prête. Prochaine : Étoffe lunaire (Malfurion) dans 5 h 12 min.")
		T.eq(s.banner, nil); T.eq(#s.announced, 0)
	end)

	T.test("BuildLoginSummary : base vide", function()
		local ns = T.load()
		local db = ns.Core.InitDB(nil)
		local s = ns.Notify.BuildLoginSummary(db, now)
		T.eq(s.chat[1], ns.L.SUMMARY_NO_DATA); T.eq(#s.chat, 1)
		T.eq(s.banner, nil); T.eq(#s.announced, 0)
	end)

	T.test("BuildLoginSummary : un seul prêt, bannière en une phrase", function()
		local ns = T.load()
		local db = { chars = { m = { name = "Malfurion", recipes = { [18560] = { readyAt = now } } } } }
		local s = ns.Notify.BuildLoginSummary(db, now)
		T.eq(s.chat[1], "Étoffe lunaire prête : Malfurion")
		T.eq(s.banner, "Étoffe lunaire prête sur Malfurion.")
	end)

	T.test("BuildAlert : un item", function()
		local ns = T.load()
		local chat, banner = ns.Notify.BuildAlert({ { name = "Thrall", recipeID = 17187 } })
		T.eq(#chat, 1); T.eq(chat[1], "Arcanite prête sur Thrall."); T.eq(banner, "Arcanite prête sur Thrall.")
	end)

	T.test("BuildAlert : plusieurs items, groupés par recette dans l'ordre", function()
		local ns = T.load()
		local chat, banner = ns.Notify.BuildAlert({
			{ name = "Thrall", recipeID = 17187 }, { name = "Malfurion", recipeID = 18560 }, { name = "Jaina", recipeID = 17187 },
		})
		T.eq(#chat, 3); T.eq(chat[2], "Étoffe lunaire prête sur Malfurion.")
		T.eq(banner, "3 recharges prêtes · Arcanite : Thrall, Jaina · Étoffe lunaire : Malfurion")
	end)

	T.test("BuildAlert : vide", function()
		local ns = T.load()
		local chat, banner = ns.Notify.BuildAlert({})
		T.eq(#chat, 0); T.eq(banner, nil)
	end)

	T.test("BuildAlert : bannière tronquée sans couper un caractère (vigilance 2)", function()
		local ns = T.load()
		local items = {}
		for i = 1, 12 do items[i] = { name = "Jaïna" .. i, recipeID = 17187 } end
		local _, banner = ns.Notify.BuildAlert(items)
		T.ok(#banner <= ns.Data.BANNER_MAX_BYTES, "longueur " .. #banner)
		T.eq(banner:sub(-3), "…"); T.ok(validUtf8(banner), "UTF-8 valide")
	end)

	T.test("Tri : Arcanite avant Étoffe lunaire, entrées mal formées ignorées", function()
		local ns = T.load()
		local db = { chars = {
			a = { name = "Ana", recipes = { [18560] = { readyAt = now } } },
			z = { name = "Zed", recipes = { [17187] = { readyAt = now } } },
			bad = 3,
			norec = { name = "Bob" },
			k = { recipes = { [17187] = { readyAt = now } } }, -- sans nom : la clé sert de nom
		} }
		local ready = ns.Notify.CollectReady(db, now)
		T.eq(names(ready), "Zed,k,Ana")
	end)
end
