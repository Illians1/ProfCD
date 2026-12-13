-- Tests de Locale.lua, Data.lua et Util.lua (fonctions pures).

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

return function(T)
	local ns, M = T.load({ "Locale.lua", "Data.lua", "Util.lua" })
	local U, L, D = ns.Util, ns.L, ns.Data

	T.test("FormatRemaining", function()
		local F = U.FormatRemaining
		T.eq(F(0), "Prêt"); T.eq(F(-5), "Prêt"); T.eq(F(30), "< 1 min"); T.eq(F(60), "1 min")
		T.eq(F(61), "2 min"); T.eq(F(3599), "1 h 00 min"); T.eq(F(3600), "1 h 00 min")
		T.eq(F(18720), "5 h 12 min"); T.eq(F(86399), "1 j 0 h"); T.eq(F(86400), "1 j 0 h")
		T.eq(F(342000), "3 j 23 h")
	end)

	T.test("Status", function()
		T.eq(U.Status({}, 100), "sync")
		T.eq(U.Status({ readyAt = 100 }, 100), "ready")
		local s, r = U.Status({ readyAt = 160 }, 100)
		T.eq(s, "wait"); T.eq(r, 60)
	end)

	T.test("SortRows : prêts, puis échéance, À synchroniser en dernier, puis nom", function()
		local rows = {
			{ name = "Zed", readyAt = 500 }, { name = "Bob" }, { name = "Ana", readyAt = 50 },
			{ name = "Cid", readyAt = 80 }, { name = "Abe", readyAt = 500 },
		}
		U.SortRows(rows, 100)
		local names = {}
		for i, r in ipairs(rows) do names[i] = r.name end
		T.eq(table.concat(names, ","), "Ana,Cid,Abe,Zed,Bob")
		-- prêtes : par nom, quelle que soit l'échéance passée
		rows = { { name = "Thrall", readyAt = 0 }, { name = "Jaina", readyAt = 50 } }
		U.SortRows(rows, 100)
		T.eq(rows[1].name, "Jaina")
	end)

	T.test("Truncate coupe sur une frontière UTF-8 (vigilance 2)", function()
		local t = U.Truncate("Arcanite : Jaïna, Thrall", 13) -- couperait au milieu de « ï »
		T.ok(#t <= 13 + 3, "longueur")
		T.eq(t:sub(-3), "…")
		T.ok(not t:find("[\195][^\128-\191]"), "octet UTF-8 coupé")
		T.eq(U.Truncate("court", 110), "court")
		-- toutes les longueurs : résultat valide et jamais plus long que la limite
		local s = "Arcanite : Jaïna, Thrall · Étoffe lunaire : Malfurion"
		for m = 4, #s do
			local r = U.Truncate(s, m)
			T.ok(validUtf8(r), "UTF-8 invalide pour " .. m)
			T.ok(#r <= m, "trop long pour " .. m)
		end
		T.eq(U.Truncate(s, #s), s)
	end)

	T.test("CharKey et JoinNames", function()
		T.eq(U.CharKey("Thrall", "Ysondre"), "Thrall-Ysondre")
		T.eq(U.JoinNames({ "Jaina", "Thrall" }), "Jaina, Thrall")
		T.eq(U.JoinNames({}), "")
	end)

	T.test("PlayerKey : GUID, puis Nom-Royaume, puis nom seul", function()
		T.eq(U.PlayerKey("Player-6941-0079497D", "Lyans", ""), "Player-6941-0079497D")
		T.eq(U.PlayerKey("", "Thrall", "Ysondre"), "Thrall-Ysondre")
		T.eq(U.PlayerKey(nil, "Thrall", "Ysondre"), "Thrall-Ysondre")
		T.eq(U.PlayerKey(nil, "Lyans", ""), "Lyans")
		T.eq(U.PlayerKey(nil, "Lyans", nil), "Lyans")
		T.eq(U.PlayerKey(M.SECRET, "Lyans", ""), "Lyans")
		T.eq(U.PlayerKey(nil, nil, ""), nil)
	end)

	T.test("IsSecret", function()
		T.eq(U.IsSecret(M.SECRET), true)
		T.eq(U.IsSecret(5), false)
		T.eq(U.IsSecret(nil), false)
		local saved = issecretvalue
		issecretvalue = nil
		local ok, res = pcall(U.IsSecret, 5)
		issecretvalue = saved
		T.ok(ok, "IsSecret sans issecretvalue lève une erreur")
		T.eq(res, false)
	end)

	T.test("ColorName", function()
		T.eq(U.ColorName("Thrall", "SHAMAN"), "|cff0070ddThrall|r")
		T.eq(U.ColorName("Inconnu", "INCONNU"), "Inconnu")
		T.eq(U.ColorName("Inconnu", nil), "Inconnu")
	end)

	T.test("Print préfixe en couleur, dans la fenêtre de chat", function()
		U.Print("bonjour")
		local line = M.chat[#M.chat]
		T.ok(line, "aucune ligne")
		T.ok(line:find("[ProfessionCD]", 1, true), "préfixe absent")
		T.ok(line:find("|c", 1, true) == 1, "préfixe non coloré")
		T.eq(line:sub(-7), "bonjour")
	end)

	T.test("Locale : textes exacts", function()
		T.eq(L.PREFIX, "[ProfessionCD]"); T.eq(L.TITLE, "ProfessionCD")
		T.eq(L.ARCANITE, "Arcanite"); T.eq(L.MOONCLOTH, "Étoffe lunaire")
		T.eq(L.SYNC, "À synchroniser"); T.eq(L.FMT_HM, "%d h %02d min")
		T.eq(L.SUMMARY_NEXT, "Aucune recharge prête. Prochaine : %s (%s) dans %s.")
		T.eq(L.ALERT_ONE, "%s prête sur %s."); T.eq(L.BANNER_MULTI, "%d recharges prêtes")
		T.eq(L.RESET_CONFIRM, "Effacer toutes les données de ProfessionCD ?")
		for _, k in ipairs({ "HELP_HELP", "HELP_TOGGLE", "HELP_TEST", "HELP_DEBUG", "HELP_SIMULATE",
			"HELP_SOUND", "HELP_BANNER", "HELP_CHAT", "HELP_FORGET", "HELP_RESET", "DEBUG_SECRET" }) do
			T.eq(type(L[k]), "string", k)
		end
	end)

	T.test("Data : recettes et constantes", function()
		T.eq(D.SCHEMA, 1)
		T.eq(table.concat(D.ORDER, ","), "17187,18560")
		T.eq(D.RECIPES[17187].skillLine, 171); T.eq(D.RECIPES[17187].duration, 169200)
		T.eq(D.RECIPES[17187].label, "Arcanite")
		T.eq(D.RECIPES[18560].skillLine, 197); T.eq(D.RECIPES[18560].duration, 342000)
		T.eq(D.RECIPES[18560].label, "Étoffe lunaire")
		local S = D.DEFAULT_SETTINGS
		T.eq(S.chat, true); T.eq(S.banner, true); T.eq(S.sound, true)
		T.eq(S.soundKitID, 12889); T.eq(S.bannerSeconds, 6)
		T.eq(S.window.point, "CENTER"); T.eq(S.window.x, 0); T.eq(S.window.y, 0)
		T.eq(S.minimap.hide, false); T.eq(S.minimap.angle, 225)
		T.eq(D.TIMING.jitter, 2); T.eq(D.TIMING.loginSummary, 8); T.eq(D.TIMING.safetyTick, 30)
		T.eq(D.BANNER_MAX_BYTES, 110)
	end)
end
