-- Tests de Scanner.lua : fusion des sources de recharge (fonctions pures).
-- Chaque test recharge l'addon depuis ProfessionCD.toc (T.load() sans argument).

return function(T)
	T.test("Bloc du plan : SyncProfessions, sources A, B et C", function()
		local ns, M = T.load()
		local S, now = ns.Scanner, 1000000
		-- SyncProfessions
		local c = { recipes = { [18560] = { readyAt = 5 } } }
		T.eq(S.SyncProfessions(c, {}, function() end), false); T.ok(c.recipes[18560]) -- vigilance 1
		S.SyncProfessions(c, { [171] = true }, function(id) return id == 17187 end)
		T.ok(c.recipes[17187].known); T.eq(c.recipes[17187].readyAt, nil); T.eq(c.recipes[18560], nil)
		-- A
		c = { recipes = {} }; S.ApplyRecipe(c, 17187, { learned = true }, true, 3600, now); T.eq(c.recipes[17187].readyAt, now + 3600)
		S.ApplyRecipe(c, 17187, { learned = true }, true, nil, now); T.eq(c.recipes[17187].readyAt, now) -- A peut déclarer prête
		T.eq(S.ApplyRecipe(c, 17187, { learned = true }, false, nil, now + 5), false) -- erreur pcall
		S.ApplyRecipe(c, 17187, { learned = false }, true, nil, now); T.eq(c.recipes[17187], nil)
		-- B
		local e = { readyAt = now + 100, source = "recipe", notified = true }
		T.eq(S.ApplySpell(e, { isActive = false, startTime = 0, duration = 0 }, now, 50), "unchanged"); T.eq(e.readyAt, now + 100) -- R1
		T.eq(S.ApplySpell(e, { isActive = true, startTime = 40, duration = 30 }, now, 50), "unchanged") -- durée ≤ 60
		T.eq(S.ApplySpell(e, { isActive = true, startTime = M.SECRET, duration = M.SECRET }, now, 50), "deferred"); T.eq(e.readyAt, now + 100)
		T.eq(S.ApplySpell(e, { isActive = true, startTime = 0, duration = 1000 }, now, 50), "updated"); T.eq(e.readyAt, now + 950)
		T.eq(S.ApplySpell(e, { isActive = true, startTime = 0, duration = 101 }, now, 50), "unchanged") -- B ne raccourcit pas
		e = { readyAt = now + 169200, source = "cast" }; S.ApplySpell(e, { isActive = true, startTime = 50, duration = 169198 }, now, 50)
		T.eq(e.readyAt, now + 169198); T.eq(e.source, "spell") -- B remplace l'estimation C
		-- C
		c = { recipes = {} }; S.ApplyCast(c, 18560, now); T.eq(c.recipes[18560].readyAt, now + 342000); T.eq(c.recipes[18560].notified, false)
	end)

	T.test("SyncProfessions : valeur renvoyée, known conservé, secret, recipes absent", function()
		local ns, M = T.load()
		local S = ns.Scanner
		local never = function() return false end
		-- recipes absent : créé
		local c = {}
		T.eq(S.SyncProfessions(c, { [197] = true }, never), true)
		T.eq(type(c.recipes), "table"); T.eq(type(c.recipes[18560]), "table"); T.eq(c.recipes[18560].known, nil)
		T.eq(c.recipes[17187], nil)
		-- rien à changer : false
		T.eq(S.SyncProfessions(c, { [197] = true }, never), false)
		-- un false ne retire pas known = true
		c.recipes[18560].known = true
		T.eq(S.SyncProfessions(c, { [197] = true }, never), false); T.eq(c.recipes[18560].known, true)
		-- isKnown secret : aucune erreur, known inchangé
		local d = { recipes = {} }
		S.SyncProfessions(d, { [171] = true }, function() return M.SECRET end)
		T.ok(d.recipes[17187]); T.eq(d.recipes[17187].known, nil)
		-- passage à known = true : changement signalé
		T.eq(S.SyncProfessions(d, { [171] = true }, function() return true end), true); T.eq(d.recipes[17187].known, true)
		-- les deux métiers
		local e = { recipes = {} }
		S.SyncProfessions(e, { [171] = true, [197] = true }, never)
		T.ok(e.recipes[17187]); T.ok(e.recipes[18560])
		-- un métier perdu : entrée supprimée, changement signalé
		T.eq(S.SyncProfessions(e, { [197] = true }, never), true); T.eq(e.recipes[17187], nil); T.ok(e.recipes[18560])
		-- isKnown absent : aucune erreur
		S.SyncProfessions(e, { [171] = true }, nil); T.ok(e.recipes[17187])
	end)

	T.test("ApplyRecipe : notified, entrée déjà prête, retours invalides", function()
		local ns, M = T.load()
		local S, now = ns.Scanner, 1000000
		local learned = { learned = true }
		-- nouvelle recharge sur une entrée prête déjà annoncée : notified = false
		local c = { recipes = { [17187] = { readyAt = now - 10, notified = true, known = true, source = "recipe" } } }
		T.eq(S.ApplyRecipe(c, 17187, learned, true, 3600, now), true)
		local e = c.recipes[17187]
		T.eq(e.readyAt, now + 3600); T.eq(e.notified, false); T.eq(e.source, "recipe"); T.eq(e.updatedAt, now); T.eq(e.known, true)
		-- entrée déjà prête et déjà annoncée : readyAt et notified conservés (pas de seconde alerte)
		c = { recipes = { [17187] = { readyAt = now - 10, notified = true, known = true, source = "recipe" } } }
		T.eq(S.ApplyRecipe(c, 17187, learned, true, nil, now), false)
		T.eq(c.recipes[17187].readyAt, now - 10); T.eq(c.recipes[17187].notified, true); T.eq(c.recipes[17187].updatedAt, now)
		T.eq(S.ApplyRecipe(c, 17187, learned, true, 0, now), false); T.eq(c.recipes[17187].readyAt, now - 10)
		-- info nil ou non table : rien
		T.eq(S.ApplyRecipe(c, 17187, nil, true, 3600, now), false); T.eq(c.recipes[17187].readyAt, now - 10)
		T.eq(S.ApplyRecipe(c, 17187, "x", true, 3600, now), false)
		-- valeurs secrètes ou de mauvais type : rien
		T.eq(S.ApplyRecipe(c, 17187, learned, true, M.SECRET, now), false)
		T.eq(S.ApplyRecipe(c, 17187, learned, true, "3600", now), false)
		T.eq(S.ApplyRecipe(c, 17187, M.SECRET, true, 3600, now), false)
		T.eq(S.ApplyRecipe(c, 17187, { learned = M.SECRET }, true, 3600, now), false)
		T.eq(c.recipes[17187].readyAt, now - 10); T.eq(c.recipes[17187].notified, true)
		-- secondes fractionnaires : arrondi inférieur
		c = { recipes = {} }
		T.eq(S.ApplyRecipe(c, 17187, learned, true, 3600.7, now), true); T.eq(c.recipes[17187].readyAt, now + 3600)
		-- learned absent (nil) : traité comme connu
		c = {}
		S.ApplyRecipe(c, 18560, {}, true, 60, now); T.eq(c.recipes[18560].readyAt, now + 60); T.eq(c.recipes[18560].known, true)
		-- learned == false sur une entrée absente : rien à supprimer
		c = { recipes = {} }
		T.eq(S.ApplyRecipe(c, 17187, { learned = false }, true, nil, now), false)
	end)

	T.test("ApplySpell : info absente, isActive secret, gigue, échéance passée", function()
		local ns, M = T.load()
		local S, now = ns.Scanner, 1000000
		local e = { readyAt = now + 100, source = "recipe", notified = true }
		T.eq(S.ApplySpell(e, nil, now, 50), "unchanged")
		T.eq(S.ApplySpell(e, M.SECRET, now, 50), "deferred")
		T.eq(S.ApplySpell(e, { isActive = M.SECRET, startTime = 0, duration = 1000 }, now, 50), "deferred")
		T.eq(e.readyAt, now + 100); T.eq(e.source, "recipe")
		-- B lit une échéance plus lointaine : mise à jour
		e = { readyAt = now + 1000, source = "recipe", notified = false }
		-- même échéance à 2 s près : pas de mise à jour
		T.eq(S.ApplySpell(e, { isActive = true, startTime = 0, duration = 1052 }, now, 50), "unchanged")
		T.eq(e.readyAt, now + 1000); T.eq(e.source, "recipe")
		-- au-delà de la gigue : mise à jour, notified remis à false
		e.notified = true
		T.eq(S.ApplySpell(e, { isActive = true, startTime = 0, duration = 1060 }, now, 50), "updated")
		T.eq(e.readyAt, now + 1010); T.eq(e.notified, false); T.eq(e.known, true); T.eq(e.updatedAt, now)
		-- entrée jamais lue : B l'accepte
		e = {}
		T.eq(S.ApplySpell(e, { isActive = true, startTime = 0, duration = 3600 }, now, 0), "updated")
		T.eq(e.readyAt, now + 3600); T.eq(e.source, "spell")
		-- B ne déclare jamais une recette prête, même après une estimation C
		e = { readyAt = now + 500, source = "cast" }
		T.eq(S.ApplySpell(e, { isActive = true, startTime = 0, duration = 100 }, now, 200), "unchanged")
		T.eq(e.readyAt, now + 500); T.eq(e.source, "cast")
		-- isActive absent : rien (R1)
		T.eq(S.ApplySpell(e, { startTime = 0, duration = 100000 }, now, 50), "unchanged")
		-- arrondi au plus proche
		e = {}
		S.ApplySpell(e, { isActive = true, startTime = 10.2, duration = 3600.4 }, now, 10); T.eq(e.readyAt, now + 3601)
	end)

	T.test("ApplySpell : valeurs relevées en jeu (startTime retourné sur 2^32 ms)", function()
		local ns, M = T.load()
		local S, now = ns.Scanner, 1797159010
		-- Arcanite, fenêtre fermée : timeUntilEndOfStartRecovery = 4292.121
		local arc = { startTime = 4138258.796, duration = 169200, isActive = true, isEnabled = true,
			timeUntilEndOfStartRecovery = 4292.121 }
		local e = {}
		T.eq(S.ApplySpell(e, arc, now, 8199.379), "updated"); T.eq(e.readyAt, now + 4292)
		-- même cas sans le champ : correction du retour à zéro
		arc.timeUntilEndOfStartRecovery = nil
		e = {}
		T.eq(S.ApplySpell(e, arc, now, 8199.379), "updated"); T.eq(e.readyAt, now + 4292)
		-- Étoffe lunaire
		local moon = { startTime = 4075832.137, duration = 342000, isActive = true, timeUntilEndOfStartRecovery = 114665.462 }
		e = {}
		S.ApplySpell(e, moon, now, 8199.379); T.eq(e.readyAt, now + 114665)
		moon.timeUntilEndOfStartRecovery = nil
		e = {}
		S.ApplySpell(e, moon, now, 8199.379); T.eq(e.readyAt, now + 114665)
		-- le champ prime sur startTime
		e = {}
		S.ApplySpell(e, { startTime = 0, duration = 1000, isActive = true, timeUntilEndOfStartRecovery = 300 }, now, 50)
		T.eq(e.readyAt, now + 300)
		-- champ secret : lecture différée, entrée intacte
		e = { readyAt = now + 10 }
		T.eq(S.ApplySpell(e, { startTime = 0, duration = 1000, isActive = true, timeUntilEndOfStartRecovery = M.SECRET }, now, 50), "deferred")
		T.eq(e.readyAt, now + 10)
	end)

	T.test("ApplyCast : id inconnu, entrée existante", function()
		local ns = T.load()
		local S, now = ns.Scanner, 1000000
		local c = {}
		T.eq(S.ApplyCast(c, 12345, now), false); T.eq(c.recipes, nil)
		c = { recipes = { [17187] = { readyAt = now - 10, notified = true, source = "recipe" } } }
		T.eq(S.ApplyCast(c, 17187, now), true)
		local e = c.recipes[17187]
		T.eq(e.readyAt, now + 169200); T.eq(e.notified, false); T.eq(e.source, "cast"); T.eq(e.known, true); T.eq(e.updatedAt, now)
	end)
end
