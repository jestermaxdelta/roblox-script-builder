--<<PURE
local SUFFIX = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }
-- text for an amount given as log10 (Ctx.lg); works for 1e417
function Logic.fmtLg(lg)
	if type(lg) ~= "number" or lg ~= lg then
		return "-"
	elseif lg == -math.huge then
		return "0"
	elseif lg == math.huge then
		return "inf"
	elseif lg < 3 then
		local v = 10 ^ lg
		return v < 10 and (string.gsub(string.format("%.2f", v), "%.?0+$", "")) or tostring(math.floor(v + 0.5))
	end
	local tier = math.floor(lg / 3 + 1e-9)
	if tier < #SUFFIX then
		return (string.gsub(string.format("%.2f%s", 10 ^ (lg - tier * 3), SUFFIX[tier + 1]), "%.?0+(%a)", "%1"))
	end
	local e = math.floor(lg + 1e-9)
	return string.format("%.2fe%d", 10 ^ (lg - e), e)
end
-- an amount written as text: "1.5e404", "12,345", "$1.5M" -> 1.5, 404. nil for what is no amount
local function parse(text): (number?, number)
	text = string.gsub(tostring(text), "[%s,%$%+]", "")
	local m, tail = string.match(text, "^(%-?[%d%.]+)(.*)$")
	local mant = tonumber(m)
	local e = tonumber(string.match(tail or "", "^[eE](%-?%d+)$"))
	if not mant or e then
		return mant, e or 0
	end
	for i, s in SUFFIX do
		if tail == s or #s == 1 and tail == string.lower(s) then
			return mant, (i - 1) * 3
		end
	end
	return nil, 0
end
function Logic.parseNum(text) -- a plain number (math.huge from 1e309 on); nil when it is none
	local m, e = parse(text)
	return m and (m == 0 and 0 or m * 10 ^ e) or nil
end
function Logic.parseLg(text) -- its log10; -math.huge for 0, negatives and junk
	local m, e = parse(text)
	return m and m > 0 and math.log10(m) + e or -math.huge
end
function Logic.lgSub(a, b) -- log10(10^a - 10^b); -math.huge when nothing is left
	if b >= a then
		return -math.huge
	elseif a - b > 15 then
		return a
	end
	return a + math.log10(1 - 10 ^ (b - a))
end
function Logic.clock(s)
	if type(s) ~= "number" or s ~= s or s >= 2 ^ 53 then
		return "-"
	end
	s = math.max(0, math.floor(s))
	if s >= 3600 then
		return string.format("%dh%02dm", s // 3600, (s % 3600) // 60)
	elseif s >= 60 then
		return string.format("%dm%02ds", s // 60, s % 60)
	end
	return s .. "s"
end
function Logic.same(a, b) -- equal by content
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not Logic.same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end
-- runs the steps between the version of a settings file and the present one, each once
function Logic.migrate(t, version, steps)
	for v = math.max(1, tonumber(t.SettingsVersion) or 1) + 1, version do
		if steps[v] then
			pcall(steps[v], t)
		end
	end
end
-- the tabs of the panel: group, then { id, label, one line under the title, icon }. Ctx.option names a tab by its id. A tab or a group nobody puts
-- anything into stays hidden. A game may add groups of its own, six in all: { "Christmas", icon = "Gift", { "Xmas", "Christmas", "The winter event" } }.
-- Without icon the group shows the one of its first tab. Icons: H.ICONS in 95_hub
Logic.TABS = {
	{ "Main", { "Home", "Home", "What the farm does right now" }, { "Progress", "Progress", "How far you are and what comes next" } },
	{
		"Farm",
		{ "Farming", "Farming", "The main switches" },
		{ "Upgrades", "Upgrades", "What the farm buys by itself" },
		{ "Resets", "Resets", "When the farm does a rebirth" },
		{ "Rewards", "Rewards", "Free rewards the farm collects" },
	},
	{
		"Tools",
		{ "Teleports", "Teleports", "Go anywhere with one click" },
		{ "Player", "Player", "Speed, jump, flying and more" },
		{ "Visuals", "Visuals", "How the game looks on your screen" },
		{ "Server", "Server", "Rejoin, change server, notifications" },
	},
	{
		"Script",
		{ "Interface", "Interface", "Theme, size and keys of this panel" },
		{ "Profiles", "Profiles", "Save, load and reset your settings" },
		{ "Log", "Log", "Everything the farm did" },
	},
}
-- a long tab is cut into parts: tab -> { { one short word, { titles of its cards } }, ... }. A card named nowhere stands in the last part
Logic.SUBTABS = {
	Player = { { "Moving", { "Walking", "Flying", "Body", "Character" } }, { "Camera", { "View", "Free camera" } } },
	Visuals = {
		{ "FPS", { "Quick setup", "More FPS", "AFK screen" } },
		{ "Players", { "Players through walls", "Player radar", "Watch a player" } },
		{ "World", { "Picture", "World" } },
		{ "Screen", { "Less clutter", "Extra view", "Crosshair", "My character" } },
	},
	Server = { { "Server", { "Server", "Stay online", "More" } }, { "Discord", { "Discord" } } },
}
--PURE>>
