-- Contrôle syntaxique des fichiers de l'addon. À lancer depuis la racine :
--   luajit tests/syntax.lua
-- Vérifie le TOC puis, pour chaque fichier listé : présence, absence de BOM,
-- compilation, première ligne imposée, absence de goto / require / import(.
-- LuaJIT accepte goto (extension 5.2) : d'où le contrôle textuel.
-- Affiche « OK » (code 0) ou la liste des échecs (code 1).

local TOC = "ProfessionCD.toc"
local FIRST_LINE = "local ADDON_NAME, ns = ..."
local BOM = "\239\187\191"

local failures = {}
local function fail(fmt, ...)
	failures[#failures + 1] = string.format(fmt, ...)
end

local function readAll(path)
	local fh = io.open(path, "rb")
	if not fh then return nil end
	local s = fh:read("*a")
	fh:close()
	return s
end

-- Retire les commentaires (bloc puis ligne) avant la recherche des mots interdits.
local function stripComments(src)
	src = src:gsub("%-%-%[(=*)%[.-%]%1%]", "")
	src = src:gsub("%-%-[^\n]*", "")
	return src
end

local FORBIDDEN = {
	{ pattern = "%f[%w_]goto%f[^%w_]", label = "goto" },
	{ pattern = "%f[%w_]require%f[^%w_]", label = "require" },
	{ pattern = "%f[%w_]import%s*%(", label = "import(" },
}

local toc = readAll(TOC)
if not toc then
	fail("%s introuvable", TOC)
else
	if toc:sub(1, 3) == BOM then fail("%s : BOM UTF-8 présent", TOC) end
	local files, hasInterface = {}, false
	for line in (toc .. "\n"):gmatch("([^\n]*)\n") do
		line = line:gsub("\r$", "")
		if line == "## Interface: 16001" then hasInterface = true end
		local trimmed = line:gsub("^%s+", ""):gsub("%s+$", "")
		if trimmed ~= "" and not trimmed:match("^#") then files[#files + 1] = trimmed end
	end
	if not hasInterface then fail("%s : ligne « ## Interface: 16001 » absente", TOC) end
	if #files == 0 then fail("%s : aucun fichier listé", TOC) end

	for _, f in ipairs(files) do
		local src = readAll(f)
		if not src then
			fail("%s : fichier introuvable", f)
		else
			if src:sub(1, 3) == BOM then fail("%s : BOM UTF-8 présent", f) end
			local chunk, err = loadfile(f)
			if not chunk then fail("%s : %s", f, tostring(err)) end
			local first = (src:match("^([^\n]*)") or ""):gsub("\r$", "")
			if first ~= FIRST_LINE then fail("%s : première ligne attendue « %s », obtenue « %s »", f, FIRST_LINE, first) end
			local code = stripComments(src)
			for _, rule in ipairs(FORBIDDEN) do
				if code:find(rule.pattern) then fail("%s : « %s » interdit", f, rule.label) end
			end
		end
	end
end

if #failures == 0 then
	print("OK")
	os.exit(0)
end
for _, msg in ipairs(failures) do print("ÉCHEC  " .. msg) end
print(string.format("%d échec%s", #failures, #failures > 1 and "s" or ""))
os.exit(1)
