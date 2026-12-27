--[[ Runs the assembled script on the test bench, plays the scene of scene.luau and writes the panel as JSON for every screen size and tab:
	ui_preview/out/<width>x<height>_<tab>.json. render.py starts this file and turns the JSON into pictures; alone:
	lune run ui_preview/export.luau [sizes=1280x720,375x812] [tabs=Home,Log] [themes=Midnight,Ocean] [style=Classic] [extra=0] [seconds=60] [script=build/script.luau]
	A size lower or narrower than 480 is a phone: touch, big buttons, another start of the script. ]]
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local roblox: any = require("@lune/roblox")
local Vector2, Enum = roblox.Vector2, roblox.Enum
local T = require("../testlib")
local scene: any = require("./scene")
local OUT = T.ROOT .. "ui_preview/out/"
local arg: any = {}
for _, a in process.args do
	local k, v = string.match(a, "^(%w+)=(.*)$")
	if k and v ~= "" then arg[k] = v end
end
local function split(text) return text and string.split(text, ",") or nil end
local function has(list, x) return list == nil or table.find(list, x) ~= nil end
if fs.isDir(OUT) then fs.removeDir(OUT) end -- an old picture must never pass for a new one
fs.writeDir(OUT)

-- the first two sizes get every tab, the others the pages that change their shape
local PC, PHONE = { 1280, 720 }, { 375, 812 }
local SIZES = { PC, { 1920, 1080 }, { 2560, 1440 }, { 965, 1000 }, { 560, 480 }, PHONE, { 812, 375 } }
if arg.sizes then
	SIZES = {}
	for _, s in split(arg.sizes) do
		local x, y = string.match(s, "^(%d+)x(%d+)$")
		assert(x, "a size looks like 1280x720, not " .. s)
		table.insert(SIZES, { tonumber(x), tonumber(y) })
	end
end
local TABS, EXTRA = split(arg.tabs), arg.extra ~= "0"
local SOME = { Home = true, Progress = true, Farming = true, Profiles = true }
local BAR = 58 -- the top bar of Roblox: the ScreenGui starts below it
local function isPhone(s) return math.min(s[1], s[2]) < 480 end

local KEEP = { "Position", "Size", "AnchorPoint", "Visible", "ZIndex", "LayoutOrder", "BackgroundColor3", "BackgroundTransparency", "ClipsDescendants", "AutomaticSize",
	"Text", "Font", "TextSize", "TextColor3", "TextTransparency", "TextXAlignment", "TextYAlignment", "TextWrapped", "TextTruncate", "PlaceholderText", "PlaceholderColor3", "CanvasSize",
	"CanvasPosition", "CornerRadius", "Thickness", "Color", "Padding", "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom", "Scale", "ScrollBarThickness", "ScrollBarImageColor3",
	"Enabled", "FillDirection", "Rotation", "Offset", "Transparency", "FontFace" }
local function plain(v)
	local t = typeof(v)
	if t == "UDim2" then return { v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset }
	elseif t == "UDim" then return { v.Scale, v.Offset }
	elseif t == "Vector2" then return { v.X, v.Y }
	elseif t == "Color3" then return { math.round(v.R * 255), math.round(v.G * 255), math.round(v.B * 255) }
	elseif t == "EnumItem" then return v.Name
	elseif t == "Font" then return string.match(v.Family, "([%w]+)%.json$") .. (v.Weight == Enum.FontWeight.Bold and "Bold" or "")
	elseif t == "ColorSequence" then
		local out = {}
		for i, k in v.Keypoints do out[i] = { k.Time, k.Value.R, k.Value.G, k.Value.B } end
		return out
	elseif t == "NumberSequence" then
		local out = {}
		for i, k in v.Keypoints do out[i] = { k.Time, k.Value } end
		return out
	end
	return v
end
local function dump(x)
	local node = { c = x.ClassName, n = x.Name, p = {}, k = {} }
	for _, k in KEEP do
		local v = rawget(x, "_p")[k]
		if v ~= nil then node.p[k] = plain(v) end
	end
	for _, c in x:GetChildren() do table.insert(node.k, dump(c)) end
	return node
end

local index, notes = {}, {}
local function note(text) table.insert(notes, text) print("NOTE " .. text) end

local function run(touch, sizes)
	local files = {}
	if arg.style then files[T.GAME.slug .. "_settings.json"] = serde.encode("json", { HubStyle = arg.style }) end
	local w = T.world({
		name = touch and "phone" or "pc", server = true, set = scene.set, files = files, script = arg.script,
		prefix = touch and "game:GetService(\"UserInputService\").TouchEnabled = true\n" or nil,
	})
	local C = w.Ctx
	assert(C and C.Hub, "the panel did not load: " .. table.concat(C and C.off or {}, ", "))
	local H = C.Hub
	if scene.history then files[C.GAME.slug .. "_history.txt"] = table.concat(scene.history, "\n") .. "\n" end
	w.view(sizes[1][1], sizes[1][2] - BAR)
	w.start()
	w.step(tonumber(arg.seconds) or scene.seconds or 120)
	for _, name in C.profiles and scene.profiles or {} do C.profiles.save(name) end
	if #C.off > 0 then note("sections that did not load: " .. table.concat(C.off, ", ")) end

	local function shot(s, what, extra)
		local info = { name = s[1] .. "x" .. s[2] .. "_" .. what, w = s[1], h = s[2], bar = BAR, tree = dump(H.screen), faint = { plain(H.colors.faint) }, hud = C.GAME.hud }
		for k, v in extra or {} do info[k] = v end
		fs.writeFile(OUT .. info.name .. ".json", serde.encode("json", info))
		table.insert(index, info.name)
	end
	local function look(s) w.view(s[1], s[2] - BAR) w.step(0.6) end

	local all = {}
	for _, group in w.Logic.TABS do
		for i = 2, #group do
			local id = group[i][1]
			if H.filled(id) and has(TABS, id) then table.insert(all, id) end -- a style may show only the tabs of the open group
		end
	end
	if arg.style and H.look.id ~= arg.style then note("no style " .. arg.style) end
	for _, id in not touch and TABS or {} do if not table.find(all, id) then note("no tab " .. id) end end
	local nav = w.at("Panel/Full/Side/Nav")
	if nav then nav.CanvasPosition = Vector2.new(0, 0) end
	for _, s in sizes do
		look(s)
		local every = TABS ~= nil or arg.sizes ~= nil or s == PC or s == PHONE
		for _, id in all do
			if every or SOME[id] then
				H.open(id)
				w.step(0.6)
				local parts = every and w.Logic.SUBTABS[id] or {} -- a long tab: one picture of each part
				for i, part in parts do
					local b = w.at(("Panel/Full/Stage/Pages/%s/Scroll/Content/Segments/%s"):format(id, part[1]))
					if b and b.Visible then
						b.Activated:Fire()
						w.step(0.6)
						shot(s, i == 1 and id or id .. "_" .. part[1])
					end
				end
				if #parts == 0 then shot(s, id) end
			end
		end
	end

	-- is every option of the script drawn on its tab?
	local names = {}
	local function walk(x) names[x.Name] = true for _, c in x:GetChildren() do walk(c) end end
	for _, id in all do
		table.clear(names)
		local page = w.at("Panel/Full/Stage/Pages/" .. id)
		if page then walk(page) end
		for _, o in C.options do
			if o.tab == id and not names[tostring(o.key or o.title)] then note(("option not drawn: %s, %s"):format(id, tostring(o.title))) end
		end
	end
	if not EXTRA then return w.Farm.stop() end

	-- what opens on top of a page, and the states nobody looks at
	local s = sizes[1]
	look(s)
	local function path(x)
		local out = ""
		while x and x ~= H.screen do
			out = "/" .. x.Name .. out
			x = x.Parent
		end
		return out
	end
	for _, kind in { "choice", "multi" } do
		for _, o in C.options do
			local row = o.kind == kind and o.key and C.CFG[o.key] ~= nil and has(all, o.tab) and (H.open(o.tab) or w.step(0.6) or H.rowOf(o.key))
			local b = row and row:FindFirstChild("Value", true)
			if b and b.ClassName == "TextButton" then
				b.Activated:Fire()
				shot(s, "list_" .. kind, { anchor = path(b) })
				H.closeList()
				break
			end
		end
	end
	if touch and w.seen("Panel/Full/Header/Menu") then
		w.click("Panel/Full/Header/Menu")
		w.step(0.6)
		shot(s, "menu")
	end
	local field = touch and "Panel/Full/Side/Search" or "Panel/Full/Header/Search"
	if w.at(field .. "/Field") then
		w.type(field .. "/Field", "re")
		w.step(0.6)
		shot(s, "search", { anchor = "/" .. field })
		w.type(field .. "/Field", "")
	end
	H.open("Home")
	for _, n in scene.news or {} do H.notify(n[1], n[2], 60) end
	w.click("Panel/Full/Header/Collapse")
	w.step(0.6)
	shot(s, "small")
	w.click("Panel/Mini/Expand")
	w.step(61)
	for i, t in not touch and w.Logic.HUB_THEMES or {} do
		if i > 1 and has(split(arg.themes), t[1]) then
			C.set("HubTheme", t[1])
			H.open("Home")
			w.step(0.6)
			shot(s, "theme_" .. t[1])
		end
	end
	C.set("HubTheme", w.Logic.HUB_THEMES[1][1])
	local own = H.look.id
	for _, st in not touch and H.styles or {} do
		if st.id ~= own then
			H.restyle(st.id)
			w.step(0.6)
			shot(s, "style_" .. st.id)
		end
	end
	H.restyle(own)
	w.step(0.6)
	C.part("50_example", function() error("attempt to index nil with Boss") end)
	C.stats.errors += 3
	w.step(1)
	shot(s, "problem")
	C.pressStart()
	w.step(1)
	shot(s, "stopped")
	w.Farm.stop()
end

for _, touch in { false, true } do
	local sizes = {}
	for _, s in SIZES do if isPhone(s) == touch then table.insert(sizes, s) end end
	if #sizes > 0 then run(touch, sizes) end
end
fs.writeFile(OUT .. "index.json", serde.encode("json", { names = index, notes = notes }))
print("exported " .. #index)
