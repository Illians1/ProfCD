-- Tests de Scanner.lua : branchement sur les évènements (sources A, B, C).
-- Chaque test recharge l'addon depuis ProfessionCD.toc, puis simule la connexion.

-- Charge l'addon, simule ADDON_LOADED et PLAYER_LOGIN. Renvoie ns, M, char.
local function login(T)
	local ns, M = T.load()
	ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
	ns.Core.Fire("PLAYER_LOGIN")
	return ns, M, ns.db.chars[ns.charKey]
end

local function calls(M, name)
	return M.calls[name] or 0
end

return function(T)
	---------------------------------------------------------------------------
	-- Les 5 tests du plan
	---------------------------------------------------------------------------

	T.test("A : fenêtre liée ignorée", function()
		local ns, M, char = login(T)
		M.linked = true
		M.professionID = 171
		M.recipeInfo[17187] = { learned = true }
		M.recipeCD[17187] = 7200
		ns.Core.Fire("TRADE_SKILL_SHOW")
		M.advance(1)
		T.eq(next(char.recipes), nil, "aucune entrée attendue")
		T.eq(calls(M, "GetRecipeInfo"), 0)
		-- idem fenêtre de guilde et de PNJ
		M.linked, M.guild = false, true
		ns.Core.Fire("TRADE_SKILL_SHOW"); M.advance(1)
		M.guild, M.npc = false, true
		ns.Core.Fire("TRADE_SKILL_SHOW"); M.advance(1)
		T.eq(next(char.recipes), nil)
		T.eq(calls(M, "GetRecipeInfo"), 0)
	end)

	T.test("A : anti-rebond, une seule lecture, readyAt posé", function()
		local ns, M, char = login(T)
		M.professionID = 171
		M.recipeInfo[17187] = { learned = true }
		M.recipeCD[17187] = 7200
		local t0 = GetServerTime()
		for _ = 1, 5 do
			ns.Core.Fire("TRADE_SKILL_LIST_UPDATE")
			M.advance(0.1)
		end
		M.advance(1)
		local e = char.recipes[17187]
		T.ok(e, "entrée Arcanite attendue")
		-- lu une fois, entre le début et la fin du test
		T.ok(e.readyAt >= t0 + 7200 and e.readyAt <= GetServerTime() + 7200, "readyAt ≈ now + 7200")
		T.eq(e.source, "recipe"); T.eq(e.known, true)
		T.eq(calls(M, "GetRecipeInfo"), 1)
		T.eq(char.recipes[18560], nil, "recette d'un autre métier non lue")
	end)

	T.test("C : lancement de l'Arcanite, puis relecture de C_Spell 2 s plus tard", function()
		local ns, M, char = login(T)
		ns.Core.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 17187)
		local e = char.recipes[17187]
		T.ok(e, "entrée créée")
		T.eq(e.readyAt, GetServerTime() + 169200); T.eq(e.source, "cast"); T.eq(e.notified, false)
		M.advance(1.9)
		T.eq(calls(M, "GetSpellCooldown"), 0, "C_Spell lu trop tôt (F9)")
		M.advance(0.2)
		T.ok(calls(M, "GetSpellCooldown") >= 1, "C_Spell non relu après 2 s")
	end)

	T.test("B : différée en combat, reprise à PLAYER_REGEN_ENABLED", function()
		local ns, M, char = login(T)
		char.recipes[17187] = {}
		M.combat = true
		M.spellCD[17187] = { isActive = true, startTime = 900, duration = 169200, timeUntilEndOfStartRecovery = 5000 }
		ns.Scanner.ScanSpells()
		T.eq(ns.Scanner.pendingSpell, true)
		T.eq(calls(M, "GetSpellCooldown"), 0)
		T.eq(char.recipes[17187].readyAt, nil)
		M.combat = false
		ns.Core.Fire("PLAYER_REGEN_ENABLED")
		local e = char.recipes[17187]
		T.eq(e.readyAt, GetServerTime() + 5000); T.eq(e.source, "spell")
		T.eq(ns.Scanner.pendingSpell, false)
	end)

	T.test("C : spellID secret, aucune erreur ni entrée", function()
		local ns, M, char = login(T)
		ns.Core.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", M.SECRET)
		T.eq(next(char.recipes), nil)
		M.advance(3)
		T.eq(next(char.recipes), nil)
	end)

	---------------------------------------------------------------------------
	-- Constats en jeu et règles de la spec
	---------------------------------------------------------------------------

	T.test("A : fenêtre de Couture ouverte, l'Arcanite n'est pas touchée", function()
		local ns, M, char = login(T)
		char.recipes[17187] = { readyAt = M.now + 4000, source = "spell", known = true }
		M.professionID = 197
		-- valeurs constatées en jeu pour une recette hors du métier ouvert
		M.recipeInfo[17187] = { learned = false }
		M.recipeCD[17187] = nil
		M.recipeInfo[18560] = { learned = true }
		M.recipeCD[18560] = 1000
		ns.Core.Fire("TRADE_SKILL_SHOW")
		M.advance(1)
		T.ok(char.recipes[17187], "entrée Arcanite supprimée à tort")
		T.eq(char.recipes[17187].source, "spell")
		T.ok(char.recipes[18560] and char.recipes[18560].source == "recipe", "Étoffe lunaire non lue")
		T.eq(calls(M, "GetRecipeInfo"), 1)
	end)

	T.test("A : fenêtre fermée (professionID 0), rien n'est lu", function()
		local ns, M, char = login(T)
		M.professionID = 0
		M.recipeInfo[18560] = { learned = true } -- données gardées après fermeture
		M.recipeCD[18560] = 1000
		ns.Core.Fire("TRADE_SKILL_LIST_UPDATE")
		M.advance(1)
		T.eq(next(char.recipes), nil)
		T.eq(calls(M, "GetRecipeInfo"), 0); T.eq(calls(M, "GetRecipeCooldown"), 0)
	end)

	T.test("A : GetRecipeCooldown en erreur, entrée intacte", function()
		local ns, M, char = login(T)
		char.recipes[17187] = { readyAt = M.now + 500, source = "cast" }
		M.professionID = 171
		M.recipeInfo[17187] = { learned = true }
		M.recipeCD[17187] = "error"
		ns.Core.Fire("TRADE_SKILL_SHOW")
		M.advance(1)
		T.eq(char.recipes[17187].source, "cast")
		T.eq(calls(M, "GetRecipeCooldown"), 1)
	end)

	T.test("PLAYER_ENTERING_WORLD : métiers puis C_Spell après 3 s", function()
		local ns, M, char = login(T)
		M.professions = { { name = "Alchimie", skillLine = 171, rank = 300 } }
		M.known[17187] = true
		M.spellCD[17187] = { isActive = true, startTime = 0, duration = 169200, timeUntilEndOfStartRecovery = 3600 }
		ns.Core.Fire("PLAYER_ENTERING_WORLD", true, false)
		M.advance(2.9)
		T.eq(next(char.recipes), nil, "lu avant 3 s")
		M.advance(0.2)
		local e = char.recipes[17187]
		T.ok(e, "entrée Arcanite attendue")
		T.eq(e.known, true)
		T.eq(e.source, "spell"); T.eq(e.readyAt, GetServerTime() + 3600)
		T.eq(char.recipes[18560], nil)
	end)

	T.test("PLAYER_ENTERING_WORLD : GetProfessions vide, rien n'est supprimé (vigilance 1)", function()
		local ns, M, char = login(T)
		char.recipes[18560] = { readyAt = 5 }
		M.professions = {}
		ns.Core.Fire("PLAYER_ENTERING_WORLD", true, false)
		M.advance(4)
		T.ok(char.recipes[18560], "entrée supprimée")
		T.eq(char.recipes[18560].readyAt, 5)
	end)

	T.test("PLAYER_ENTERING_WORLD : métier perdu, entrée supprimée", function()
		local ns, M, char = login(T)
		char.recipes[18560] = { readyAt = 5 }
		M.professions = { { name = "Alchimie", skillLine = 171, rank = 300 } }
		ns.Core.Fire("PLAYER_ENTERING_WORLD", false, true)
		M.advance(4)
		T.eq(char.recipes[18560], nil)
		T.ok(char.recipes[17187])
	end)

	T.test("B : SPELL_UPDATE_COOLDOWN en rafale, une seule lecture", function()
		local ns, M, char = login(T)
		char.recipes[17187] = {}
		for _ = 1, 5 do
			ns.Core.Fire("SPELL_UPDATE_COOLDOWN")
			M.advance(0.1)
		end
		T.eq(calls(M, "GetSpellCooldown"), 0)
		M.advance(1)
		T.eq(calls(M, "GetSpellCooldown"), 1)
	end)

	T.test("B : recharge secrète, reprise à ADDON_RESTRICTION_STATE_CHANGED", function()
		local ns, M, char = login(T)
		char.recipes[17187] = {}
		M.secretSpell[17187] = true
		M.spellCD[17187] = { isActive = true, startTime = 0, duration = 169200, timeUntilEndOfStartRecovery = 1000 }
		ns.Scanner.ScanSpells()
		T.eq(ns.Scanner.pendingSpell, true)
		T.eq(calls(M, "GetSpellCooldown"), 0)
		-- sans lecture en attente, l'évènement ne relit rien
		M.secretSpell[17187] = false
		ns.Scanner.pendingSpell = false
		ns.Core.Fire("ADDON_RESTRICTION_STATE_CHANGED")
		T.eq(calls(M, "GetSpellCooldown"), 0)
		ns.Scanner.pendingSpell = true
		ns.Core.Fire("ADDON_RESTRICTION_STATE_CHANGED")
		T.eq(char.recipes[17187].readyAt, GetServerTime() + 1000)
		T.eq(ns.Scanner.pendingSpell, false)
	end)

	T.test("B : startTime secret hors combat, lecture différée", function()
		local ns, M, char = login(T)
		char.recipes[17187] = { readyAt = M.now + 50, source = "recipe" }
		M.spellCD[17187] = { isActive = true, startTime = M.SECRET, duration = M.SECRET }
		ns.Scanner.ScanSpells()
		T.eq(ns.Scanner.pendingSpell, true)
		T.eq(char.recipes[17187].source, "recipe")
	end)

	T.test("B : seules les entrées existantes sont lues", function()
		local ns, M, char = login(T)
		M.spellCD[17187] = { isActive = true, startTime = 0, duration = 169200, timeUntilEndOfStartRecovery = 1000 }
		ns.Scanner.ScanSpells()
		T.eq(next(char.recipes), nil)
		T.eq(calls(M, "GetSpellCooldown"), 0)
		T.eq(ns.Scanner.pendingSpell, false)
	end)

	T.test("R2 : autre sort lancé, C_Spell relu 2 s plus tard", function()
		local ns, M, char = login(T)
		char.recipes[17187] = {}
		ns.Core.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 11479) -- autre transmutation
		T.eq(char.recipes[17187].source, nil, "OnCast appelé à tort")
		T.eq(char.recipes[18560], nil)
		M.advance(2.1)
		T.eq(calls(M, "GetSpellCooldown"), 1)
	end)

	T.test("C : fenêtre d'Alchimie ouverte, source A relue 2 s après le lancement", function()
		local ns, M, char = login(T)
		M.professionID = 171
		M.recipeInfo[17187] = { learned = true }
		M.recipeCD[17187] = 169199
		ns.Core.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 17187)
		T.eq(char.recipes[17187].source, "cast")
		T.eq(calls(M, "GetRecipeCooldown"), 0, "A lue trop tôt")
		M.advance(2.1)
		T.eq(calls(M, "GetRecipeCooldown"), 1)
		T.eq(char.recipes[17187].source, "recipe")
	end)

	T.test("C : fenêtre fermée, la source A n'est pas relancée", function()
		local ns, M, char = login(T)
		M.professionID = 0
		ns.Core.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 18560)
		M.advance(3)
		T.eq(calls(M, "GetRecipeCooldown"), 0)
		T.eq(char.recipes[18560].source, "cast")
	end)

	T.test("DataChanged : appelé seulement si la base change", function()
		local ns, M, char = login(T)
		local n = 0
		ns.Core.OnChange(function() n = n + 1 end)
		M.professionID = 171
		M.recipeInfo[17187] = { learned = true }
		M.recipeCD[17187] = nil -- prête
		ns.Core.Fire("TRADE_SKILL_SHOW"); M.advance(1)
		T.eq(n, 1)
		ns.Core.Fire("TRADE_SKILL_SHOW"); M.advance(1)
		T.eq(n, 1, "recette déjà prête : rien n'a changé")
		ns.Scanner.ScanSpells() -- C_Spell sans recharge : rien
		T.eq(n, 1)
		ns.Scanner.OnCast(17187)
		T.eq(n, 2)
		ns.Scanner.ScanProfessions() -- GetProfessions vide : rien
		T.eq(n, 2)
	end)

	T.test("Sans personnage enregistré : aucune erreur", function()
		local ns, M = T.load()
		local S = ns.Scanner
		-- avant ADDON_LOADED : pas de base
		S.ScanProfessions(); S.ScanTradeSkill(); S.ScanSpells(); S.OnCast(17187)
		ns.Core.Fire("ADDON_LOADED", "ProfessionCD")
		-- base chargée, PLAYER_LOGIN pas encore reçu
		M.professionID = 171
		M.recipeInfo[17187] = { learned = true }
		M.professions = { { name = "Alchimie", skillLine = 171, rank = 300 } }
		S.ScanProfessions(); S.ScanTradeSkill(); S.ScanSpells(); S.OnCast(17187)
		ns.Core.Fire("PLAYER_ENTERING_WORLD", true, false)
		ns.Core.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 17187)
		M.advance(5)
		T.eq(next(ns.db.chars), nil)
	end)
end
