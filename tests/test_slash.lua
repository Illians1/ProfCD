-- Tests de Slash.lua : analyse des commandes, /pcd help, /pcd debug.
-- Chaque test recharge l'addon depuis ProfessionCD.toc (T.load() sans argument).

-- true si une ligne du chat contient `needle` (recherche littérale).
local function chatHas(M, needle)
	for _, line in ipairs(M.chat) do
		if line:find(needle, 1, true) then return true end
	end
	return false
end

local function chatText(M)
	return table.concat(M.chat, "\n")
end

-- Ouvre une session : base chargée et personnage connecté.
local function login(T)
	local ns, M = T.load()
	ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
	ns.Core.Fire("PLAYER_LOGIN")
	M.chat = {}
	return ns, M
end

return function(T)
	T.test("Parse : commande en minuscules, espaces retirés", function()
		local ns = T.load()
		local P = ns.Slash.Parse
		local cmd, rest = P("  DEBUG  simuler 30")
		T.eq(cmd, "debug"); T.eq(rest, "simuler 30")
		cmd, rest = P("")
		T.eq(cmd, ""); T.eq(rest, "")
		cmd, rest = P(nil)
		T.eq(cmd, ""); T.eq(rest, "")
		cmd, rest = P("   ")
		T.eq(cmd, ""); T.eq(rest, "")
		cmd, rest = P("help")
		T.eq(cmd, "help"); T.eq(rest, "")
		-- le reste garde sa casse (noms de personnages)
		cmd, rest = P("Oublier  Thrall-Ysondre ")
		T.eq(cmd, "oublier"); T.eq(rest, "Thrall-Ysondre")
	end)

	T.test("Enregistrement de /pcd", function()
		local ns = T.load()
		T.eq(SLASH_PROFESSIONCD1, "/pcd")
		T.eq(type(SlashCmdList.PROFESSIONCD), "function")
		T.eq(type(ns.Slash.handlers), "table")
		T.eq(ns.Slash.handlers.help, ns.Slash.ShowHelp)
		T.eq(ns.Slash.handlers.aide, nil)
	end)

	T.test("/pcd help liste toutes les commandes", function()
		local ns, M = T.load()
		local L = ns.L
		SlashCmdList.PROFESSIONCD("help")
		T.ok(chatHas(M, L.HELP_HEADER), "en-tête absent")
		for _, k in ipairs({ "HELP_TOGGLE", "HELP_HELP", "HELP_TEST", "HELP_DEBUG", "HELP_SIMULATE",
			"HELP_SOUND", "HELP_BANNER", "HELP_CHAT", "HELP_MINIMAP", "HELP_FORGET", "HELP_RESET" }) do
			T.ok(type(L[k]) == "string" and chatHas(M, L[k]), "ligne d'aide absente : " .. k)
		end
		-- chaque ligne porte le préfixe
		for _, line in ipairs(M.chat) do
			T.ok(line:find(L.PREFIX, 1, true), "préfixe absent : " .. line)
		end
	end)

	T.test("Commande inconnue : aide ; /pcd seul : pas d'aide (fenêtre)", function()
		local ns, M = T.load()
		SlashCmdList.PROFESSIONCD("nimportequoi")
		T.ok(chatHas(M, ns.L.HELP_HEADER), "aide absente (commande inconnue)")
		M.chat = {}
		SlashCmdList.PROFESSIONCD("")
		T.ok(not chatHas(M, ns.L.HELP_HEADER), "/pcd seul doit ouvrir la fenêtre, pas l'aide")
		T.eq(type(ns.Slash.handlers[""]), "function")
		M.chat = {}
		SlashCmdList.PROFESSIONCD("  HELP ")
		T.ok(chatHas(M, ns.L.HELP_HEADER), "aide absente (majuscules)")
	end)

	T.test("/pcd debug : valeur secrète affichée <secret>", function()
		local ns, M = login(T)
		M.spellCD[17187] = { startTime = M.SECRET, duration = M.SECRET, isEnabled = true, isActive = true }
		ns.Slash.handlers.debug("")
		T.ok(chatHas(M, "<secret>"), "pas de <secret> dans :\n" .. chatText(M))
		T.ok(chatHas(M, "startTime = <secret> (issecretvalue : true)"), "champ startTime mal affiché")
		T.ok(chatHas(M, "isActive = true (issecretvalue : false)"), "champ isActive mal affiché")
	end)

	T.test("/pcd debug : GetRecipeCooldown en erreur", function()
		local ns, M = login(T)
		M.recipeCD[17187] = "error"
		ns.Slash.handlers.debug("")
		T.ok(chatHas(M, "erreur simulée"), "message d'erreur absent")
		-- la seconde recette est quand même affichée
		T.ok(chatHas(M, "(18560)"), "Étoffe lunaire absente")
	end)

	T.test("/pcd debug : valeurs brutes", function()
		local ns, M = login(T)
		M.professions = {
			{ name = "Alchimie", rank = 300, skillLine = 171 },
			{ name = "Couture", rank = 275, skillLine = 197 },
		}
		M.professionID, M.professionName = 171, "Alchimie"
		M.known[17187] = true
		M.recipeCD[17187] = 3600
		M.recipeInfo[17187] = { learned = true }
		M.spellCD[18560] = { startTime = 990, duration = 342000, isEnabled = true, isActive = true, modRate = 1 }
		ns.db.chars[ns.charKey].recipes[17187] = { readyAt = 1765483600, source = "recipe", updatedAt = 1765480000 }
		ns.Slash.handlers.debug("")
		T.ok(chatHas(M, "Débogage : Thrall (clé Player-1-00000001)"), "en-tête sans personnage ni clé")
		T.ok(chatHas(M, "Alchimie : skillLine 171, rang 300"), "Alchimie absente")
		T.ok(chatHas(M, "Couture : skillLine 197, rang 275"), "Couture absente")
		T.ok(chatHas(M, "professionID 171, professionName Alchimie"), "GetBaseProfessionInfo absent")
		T.ok(chatHas(M, "IsTradeSkillLinked false, IsTradeSkillGuild false, IsNPCCrafting false"), "drapeaux absents")
		T.ok(chatHas(M, "IsSpellKnown : true"), "IsSpellKnown absent")
		T.ok(chatHas(M, "ShouldSpellCooldownBeSecret : false"), "ShouldSpellCooldownBeSecret absent")
		T.ok(chatHas(M, "3600, false, 0, 0"), "retours de GetRecipeCooldown absents")
		T.ok(chatHas(M, "learned : true"), "GetRecipeInfo absent")
		T.ok(chatHas(M, "readyAt 1765483600, source recipe, updatedAt 1765480000"), "valeurs stockées absentes")
		T.ok(chatHas(M, "duration = 342000 (issecretvalue : false)"), "champ duration absent")
		T.ok(chatHas(M, "modRate = 1 (issecretvalue : false)"), "champ modRate absent")
		T.ok(chatHas(M, ns.L.DEBUG_NO_ENTRY), "Étoffe lunaire : « aucune entrée » attendu")
		T.ok(chatHas(M, "GetServerTime 1765480000, GetTime 1000"), "horloges absentes")
	end)

	T.test("/pcd debug : APIs absentes, sans base, sans métier", function()
		local ns, M = T.load()
		C_TradeSkillUI = nil
		C_Secrets = nil
		C_SpellBook = nil
		GetProfessions = nil
		ns.Slash.handlers.debug("")
		T.ok(chatHas(M, "API absente : GetProfessions"), "GetProfessions absente non signalée")
		T.ok(chatHas(M, "API absente : C_TradeSkillUI.GetRecipeCooldown"), "GetRecipeCooldown absente non signalée")
		T.ok(chatHas(M, "API absente : C_SpellBook.IsSpellKnown"), "IsSpellKnown absente non signalée")
		T.ok(chatHas(M, ns.L.DEBUG_NO_ENTRY), "aucune entrée attendue sans base")
		-- GetProfessions présente mais sans métier
		local ns2, M2 = login(T)
		ns2.Slash.handlers.debug("")
		T.ok(chatHas(M2, ns2.L.DEBUG_NO_PROFESSION), "« aucun métier » attendu")
	end)

	T.test("/pcd debug : cooldown absent ou API qui lève une erreur", function()
		local ns, M = login(T)
		C_Spell.GetSpellCooldown = function() error("boum") end
		C_SpellBook.IsSpellKnown = function() return M.SECRET end
		ns.Slash.handlers.debug("")
		T.ok(chatHas(M, "C_Spell.GetSpellCooldown : erreur"), "erreur de GetSpellCooldown non signalée")
		T.ok(chatHas(M, "IsSpellKnown : <secret>"), "retour secret de IsSpellKnown mal affiché")
		M.chat = {}
		C_Spell.GetSpellCooldown = function() return nil end
		ns.Slash.handlers.debug("")
		T.ok(chatHas(M, "C_Spell.GetSpellCooldown : nil"), "retour nil mal affiché")
	end)
end
