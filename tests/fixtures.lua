-- Données de test partagées entre plusieurs fichiers de tests.
--   local F = dofile("tests/fixtures.lua")

local F = {}

-- Base fixe de la tâche 6 (reprise par la tâche 8) :
-- Thrall (Arcanite prête, déjà annoncée), Jaina (Arcanite prête, pas annoncée),
-- Malfurion (Étoffe lunaire dans 5 h 12 min), Uther (Arcanite à synchroniser).
function F.notifyBase(now)
	return {
		schema = 1,
		chars = {
			["Thrall-Ysondre"] = {
				name = "Thrall", class = "SHAMAN", lastSeen = now,
				recipes = { [17187] = { known = true, readyAt = now - 100, source = "recipe", notified = true } },
			},
			["Jaina-Ysondre"] = {
				name = "Jaina", class = "MAGE", lastSeen = now,
				recipes = { [17187] = { known = true, readyAt = now - 50, source = "recipe", notified = false } },
			},
			["Malfurion-Ysondre"] = {
				name = "Malfurion", class = "DRUID", lastSeen = now,
				recipes = { [18560] = { known = true, readyAt = now + 18720, source = "spell", notified = false } },
			},
			["Uther-Ysondre"] = {
				name = "Uther", class = "PALADIN", lastSeen = now,
				recipes = { [17187] = { known = true } },
			},
		},
	}
end

return F
