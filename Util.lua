local ADDON_NAME, ns = ...

-- Fonctions pures et petits utilitaires partagés.
local L = ns.L
local Util = {}
ns.Util = Util

local floor, ceil, format = math.floor, math.ceil, string.format

local ELLIPSIS = "…" -- 3 octets en UTF-8
local PREFIX_COLOR = "|cff33ff99"

-- Temps restant lisible (§10.3).
function Util.FormatRemaining(seconds)
	local s = tonumber(seconds) or 0
	if s <= 0 then return L.READY end
	if s < 60 then return L.LESS_MIN end
	local m = ceil(s / 60)
	if m < 60 then return format(L.FMT_MIN, m) end
	if m < 1440 then return format(L.FMT_HM, floor(m / 60), m % 60) end
	return format(L.FMT_DH, floor(m / 1440), floor((m % 1440) / 60))
end

-- Clé de stockage d'un personnage : « Nom-Royaume ».
function Util.CharKey(name, realm)
	return tostring(name) .. "-" .. tostring(realm or "")
end

local function nonEmptyString(v)
	return not Util.IsSecret(v) and type(v) == "string" and v ~= ""
end

-- Clé du personnage connecté : son GUID (Forever n'a pas de royaume et deux
-- personnages peuvent porter le même prénom), sinon « Nom-Royaume », sinon le nom.
function Util.PlayerKey(guid, name, realm)
	if nonEmptyString(guid) then return guid end
	if not nonEmptyString(name) then return nil end
	if nonEmptyString(realm) then return Util.CharKey(name, realm) end
	return name
end

-- Nom affiché du personnage connecté. Sur Forever, GetUnitName(…, true)
-- renvoie « Prénom Nom » ; UnitName ne renvoie que le prénom.
function Util.PlayerName()
	local full = GetUnitName and GetUnitName("player", true)
	if nonEmptyString(full) then return full end
	return UnitName and UnitName("player")
end

-- État d'une entrée de recette : "sync" (jamais lue), "ready", ou "wait" + secondes restantes.
function Util.Status(entry, now)
	local readyAt = entry and entry.readyAt
	if readyAt == nil then return "sync" end
	if readyAt <= now then return "ready", 0 end
	return "wait", readyAt - now
end

local RANK = { ready = 1, wait = 2, sync = 3 }

-- Trie en place des lignes { name, readyAt } : prêtes (par nom, puisqu'elles
-- affichent toutes « Prêt »), puis échéance croissante, « À synchroniser » en
-- dernier, puis nom.
function Util.SortRows(rows, now)
	table.sort(rows, function(a, b)
		local ra, rb = RANK[Util.Status(a, now)], RANK[Util.Status(b, now)]
		if ra ~= rb then return ra < rb end
		if ra == RANK.wait and a.readyAt ~= b.readyAt then return a.readyAt < b.readyAt end
		return (a.name or "") < (b.name or "")
	end)
	return rows
end

-- Tronque à maxBytes octets au plus (points de suspension compris), sans jamais
-- couper un caractère UTF-8 multi-octets.
function Util.Truncate(text, maxBytes)
	text = text or ""
	if #text <= maxBytes then return text end
	local cut = maxBytes - #ELLIPSIS
	if cut < 0 then cut = 0 end
	-- recule tant que l'octet qui suit la coupe est un octet de continuation (10xxxxxx)
	while cut > 0 do
		local nextByte = text:byte(cut + 1)
		if nextByte and nextByte >= 0x80 and nextByte <= 0xBF then
			cut = cut - 1
		else
			break
		end
	end
	local head = text:sub(1, cut):gsub("[%s,]+$", "")
	return head .. ELLIPSIS
end

-- { "A", "B" } -> "A, B"
function Util.JoinNames(list)
	return table.concat(list, ", ")
end

-- true si v est une valeur secrète (restrictions d'addons). Sans issecretvalue : false.
function Util.IsSecret(v)
	local f = issecretvalue
	if f then return f(v) == true end
	return false
end

-- Nom en couleur de classe, ou tel quel si la couleur est inconnue.
function Util.ColorName(name, classFile)
	local colors = RAID_CLASS_COLORS
	local c = classFile and colors and colors[classFile]
	if not c then return name end
	local hex = c.colorStr
	if not hex and c.r then
		hex = format("ff%02x%02x%02x", floor(c.r * 255 + 0.5), floor(c.g * 255 + 0.5), floor(c.b * 255 + 0.5))
	end
	if not hex then return name end
	return "|c" .. hex .. name .. "|r"
end

-- Message local dans le chat, préfixé par [ProfessionCD] en couleur.
function Util.Print(msg)
	local line = PREFIX_COLOR .. L.PREFIX .. "|r " .. tostring(msg)
	local chat = DEFAULT_CHAT_FRAME
	if chat and chat.AddMessage then
		chat:AddMessage(line)
	else
		print(line)
	end
end
