-- Harnais de tests hors jeu. À lancer depuis la racine de l'addon :
--   luajit tests/run.lua
-- Affiche les échecs puis « N tests, K échec(s) ». Code de sortie 0 si tout passe.

local realPrint = print
local M = dofile("tests/mocks.lua")

-- Liste explicite des fichiers de tests (chacun renvoie function(T)).
local FILES = {
	"tests/test_util.lua",
	"tests/test_core.lua",
	"tests/test_slash.lua",
	"tests/test_scanner_merge.lua",
	"tests/test_scanner_events.lua",
	"tests/test_notify_logic.lua",
	"tests/test_notify_runtime.lua",
	"tests/test_ui.lua",
	"tests/test_minimap.lua",
}

local T = {}
local total, failed = 0, 0
local currentFile

local function show(v)
	if rawequal(v, M.SECRET) then return "<SECRET>" end
	if type(v) == "string" then return string.format("%q", v) end
	return tostring(v)
end

function T.eq(actual, expected, msg)
	if actual ~= expected then
		error(string.format("%sattendu %s, obtenu %s", msg and (msg .. " : ") or "", show(expected), show(actual)), 2)
	end
end

function T.ok(v, msg)
	if not v then error(msg or "condition fausse", 2) end
end

function T.test(name, fn)
	total = total + 1
	local ok, err = pcall(fn)
	if not ok then
		failed = failed + 1
		realPrint(string.format("ÉCHEC  %s > %s\n       %s", currentFile, name, tostring(err)))
	end
end

-- Fichiers listés dans ProfessionCD.toc, dans l'ordre.
function T.tocFiles()
	local fh = io.open("ProfessionCD.toc", "rb")
	if not fh then error("ProfessionCD.toc introuvable", 2) end
	local files = {}
	for line in fh:lines() do
		line = line:gsub("\r$", ""):gsub("^%s+", ""):gsub("%s+$", "")
		if line ~= "" and not line:match("^#") then files[#files + 1] = line end
	end
	fh:close()
	return files
end

-- Charge les fichiers de l'addon comme le jeu : chunk("ProfessionCD", ns).
-- Les globaux créés pendant le chargement sont notés dans M.globalsWritten.
function T.load(files)
	M.reset()
	files = files or T.tocFiles()
	local ns = {}
	local written = M.globalsWritten
	setmetatable(_G, {
		__newindex = function(t, k, v)
			written[k] = true
			rawset(t, k, v)
		end,
	})
	local ok, err = pcall(function()
		for _, f in ipairs(files) do
			local chunk, lerr = loadfile(f)
			if not chunk then error("chargement de " .. f .. " : " .. tostring(lerr), 0) end
			chunk("ProfessionCD", ns)
		end
	end)
	setmetatable(_G, nil)
	if not ok then error(err, 0) end
	return ns, M
end

T.M = M

for _, f in ipairs(FILES) do
	currentFile = f
	local chunk, err = loadfile(f)
	local ok, perr
	if chunk then
		ok, perr = pcall(function()
			local suite = chunk()
			suite(T)
		end)
	else
		ok, perr = false, err
	end
	if not ok then
		total = total + 1
		failed = failed + 1
		realPrint(string.format("ÉCHEC  %s (chargement)\n       %s", f, tostring(perr)))
	end
	setmetatable(_G, nil)
end

realPrint(string.format("%d tests, %d échec%s", total, failed, failed > 1 and "s" or ""))
os.exit(failed == 0 and 0 or 1)
