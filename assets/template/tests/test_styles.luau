-- the UI styles: Refined in Graphite is the standard, Classic stands in when its file is missing or broken, and a change of the style loses nothing
local T = require("../testlib").toy()
local roblox = require("@lune/roblox")
local Vector2, Vector3, Enum = roblox.Vector2, roblox.Vector3, roblox.Enum
local serde = require("@lune/serde")
local TOUCH = 'game:GetService("UserInputService").TouchEnabled = true\n'
local FULL = "Panel/Full/"
local NAV, RAIL, PAGES = FULL .. "Side/Nav/", FULL .. "Side/Rail/", FULL .. "Stage/Pages/"
-- Roblox refuses gradients whose points do not run from exactly 0 to exactly 1, in order, at most 20. The bench would take them
local STRICT = [[
do
	local function strict(real, kind)
		return setmetatable({ new = function(a, ...)
			if type(a) == "table" then
				if #a < 2 or #a > 20 then error(kind .. ": " .. #a .. " points") end
				if a[1].Time ~= 0 or a[#a].Time ~= 1 then error(kind .. ": from " .. a[1].Time .. " to " .. a[#a].Time) end
				for i = 2, #a do if a[i].Time < a[i - 1].Time then error(kind .. ": points not in order") end end
			end
			return real.new(a, ...)
		end }, { __index = real })
	end
	NumberSequence, ColorSequence = strict(NumberSequence, "NumberSequence"), strict(ColorSequence, "ColorSequence")
end
]]
STRICT = string.gsub(STRICT, "%s*\n%s*", " ") .. "\n"
local db = roblox.getReflectionDatabase()
local PROPS = {}
local function props(class)
	if not PROPS[class] then
		local list, c = {}, db:FindClass(class)
		while c do
			for k, v in c.Properties do list[k] = v.Datatype end
			c = c.Superclass and db:FindClass(c.Superclass)
		end
		PROPS[class] = list
	end
	return PROPS[class]
end
local function wrong(root) -- values of another type than the engine takes
	local seen, out = {}, {}
	for _, d in root:GetDescendants() do
		local list = props(d.ClassName)
		for k, v in rawget(d, "_p") do
			if list[k] and k ~= "Name" and k ~= "Parent" and type(v) ~= "table" and type(v) ~= "function" then
				local kind = list[k]
				local is = typeof(v) == "EnumItem" and "Enum." .. string.gsub(tostring(v.EnumType), "^Enum%.", "") or typeof(v)
				local same = kind == is or is == "number" and v == v and (string.find(kind, "Float", 1, true) or string.find(kind, "Int", 1, true)) or is == "boolean" and kind == "Bool" or is == "string" and (kind == "String" or kind == "ContentId")
				if not same then seen[d.ClassName .. "." .. k .. " is " .. is .. ", wants " .. tostring(kind) .. " (" .. d.Name .. ")"] = true end
			end
		end
	end
	for k in seen do table.insert(out, k) end
	return out
end
local function under(inst, name): any
	for _, x in inst and inst:GetDescendants() or {} do if x.Name == name then return x end end
	return nil
end
local function errors(C, from) -- the first line of the log that names an error
	for i = (from or 0) + 1, #C.LOG do
		if string.find(C.LOG[i], "error", 1, true) or string.find(C.LOG[i], "could not be drawn", 1, true) then return C.LOG[i] end
	end
	return nil
end
local function panels(w) -- windows of the script on the screen
	local n = 0
	for _, c in w.Ctx.Hub.screen and w.Ctx.Hub.screen.Parent:GetChildren() or {} do if c.Name == "ScriptFarmPanel" then n += 1 end end
	return n
end
local function option(C, key) for _, o in C.options do if o.key == key or o.title == key then return o end end return nil end
local function names(values) local out = {} for _, v in type(values) == "function" and values() or values do table.insert(out, type(v) == "table" and v[1] or v) end return table.concat(out, ",") end
local function rgb(c) return ("%d,%d,%d"):format(math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255)) end
-- the whole script with a change in its text: { { "from", "to" }, ... }, each found exactly once
local function changed(list, below)
	local src = T.script(below)
	for _, v in list do
		local a, b = string.find(src, v[1], 1, true)
		assert(a and not string.find(src, v[1], b + 1, true), "the test changes this line, it has to stand in the script once: " .. v[1])
		src = string.sub(src, 1, a - 1) .. v[2] .. string.sub(src, b + 1)
	end
	return src
end

-- the standard ---------------------------------------------------------------------------------------
local w = T.world({ server = true })
local C, H, L = w.Ctx, w.Ctx.Hub, w.Logic
w.step(1)
T.check("Refined in Graphite is the standard", C.CFG.HubStyle == "Refined" and C.CFG.HubTheme == "Graphite" and H.look.id == "Refined" and rgb(H.colors.card) == table.concat(L.hubPalette("Graphite").card, ","), H.look.id .. " " .. C.CFG.HubTheme)
T.check("only the styles that are there", names(option(C, "HubStyle").values) == "Classic,Refined" and option(C, "HubStyle").default == "Refined", names(option(C, "HubStyle").values))
T.check("two styles need no button for the next one", option(C, "Next style") == nil)
T.check("no line for colours of a style: none of them has any", not string.find(names(option(C, "HubTheme").values), "Style", 1, true) and #option(C, "HubTheme").values == #L.HUB_THEMES)
T.check("its own window size", w.at("Panel").Size.X.Offset == 852 and w.at("Panel").Size.Y.Offset == 556, w.at("Panel").Size)
T.check("name of the game, name of the page", w.text(FULL .. "Header/Brand/Title") == L.hubName(C.GAME.name) and w.text(FULL .. "Header/PageName") == "Home" and w.text(FULL .. "Side/Foot/Version") == "v" .. C.GAME.version, w.text(FULL .. "Header/PageName"))
w.click(RAIL .. "Tools")
w.step(0.6)
T.check("a group opens its first tab", C.CFG.Ui.page == "Teleports" and w.at(NAV .. "Player").Visible == true and w.at(NAV .. "Farming").Visible == false and w.text(FULL .. "Header/PageName") == "Teleports", C.CFG.Ui.page)
w.click(NAV .. "Server")
w.click(RAIL .. "Main")
w.click(RAIL .. "Tools")
w.step(0.6)
T.check("and later the one that was open last", C.CFG.Ui.page == "Server", C.CFG.Ui.page)
T.check("a style of its own colours gets a line", (function()
	local v = T.world({ source = changed({ { '\t\t\tid = "Refined",', '\t\t\tid = "Refined", palette = Logic.HUB_THEMES[3][2],' } }) })
	return names(option(v.Ctx, "HubTheme").values) == "Style," .. names(option(C, "HubTheme").values)
end)())
w.Farm.stop()
T.check("all gone after the end", H.screen == nil or H.screen.Parent == nil)

-- what a player saved stays -----------------------------------------------------------------------------
local SETS = "toy_settings.json"
w = T.world({ files = { [SETS] = serde.encode("json", { HubTheme = "Ocean", HubAccent = "Pink", Ui = { v = 2, x = 30, y = 20, w = 900, h = 500, page = "Upgrades" } }) } })
w.step(1)
T.check("saved theme, accent, place and size stay", w.Ctx.CFG.HubTheme == "Ocean" and w.Ctx.CFG.HubAccent == "Pink" and w.at("Panel").Position.X.Offset == 30 and w.at("Panel").Size.X.Offset == 900 and w.Ctx.CFG.Ui.page == "Upgrades" and w.Ctx.Hub.look.id == "Refined")
w.Farm.stop()
w = T.world({ files = { [SETS] = serde.encode("json", { HubStyle = "Classic" }) } })
w.step(1)
T.check("Classic stays when it was chosen", w.Ctx.Hub.look.id == "Classic" and w.at(FULL .. "Side/Rail") == nil and w.at(NAV .. "GroupFarm").Visible == true)
w.Farm.stop()

-- the file of the style is missing or broken: Classic, and the farm works --------------------------------------
local without = {}
for _, p in T.parts() do if p ~= "95_style_refined.luau" then table.insert(without, p) end end
w = T.world({ server = true, parts = without })
w.start()
w.step(3)
C = w.Ctx
T.check("no file: Classic without a word", C.Hub.look.id == "Classic" and panels(w) == 1 and errors(C) == nil and #C.off == 0 and w.Farm.running and w.at(FULL .. "Side/Foot/Start").Visible == true, errors(C))
T.check("no file: nothing to choose", option(C, "HubStyle") == nil and C.CFG.HubStyle == "Refined" and C.CFG.HubTheme == "Graphite")
w.Farm.stop()
local START = '\t\tH.addStyle({\n\t\t\tid = "Refined",\n'
local function broken(where, from, to, says)
	local v = T.world({ server = true, source = changed({ { from, to } }) })
	v.errorsOk = true
	v.start()
	v.step(2)
	local c = v.Ctx
	c.Hub.open("Farming") -- cards and switches are drawn with the page they are on
	v.step(2)
	c.Hub.open("Home")
	v.step(1)
	T.check(where .. ": Classic takes over", c.Hub.look.id == "Classic" and panels(v) == 1 and v.at(PAGES .. "Home") ~= nil and v.at(PAGES .. "Home").Visible == true and v.at(FULL .. "Side/Rail") == nil, c.Hub.look.id .. " " .. panels(v))
	T.check(where .. ": the farm goes on, the log says why", v.Farm.running == true and v.logged("boom") >= 1 and v.logged(says) == 1, v.logged("boom") .. " " .. v.logged(says))
	T.check(where .. ": the choice is not lost", c.CFG.HubStyle == "Refined")
	for _, id in { "Farming", "Visuals", "Interface" } do
		c.Hub.open(id)
		v.step(0.6)
		T.check(where .. ": page " .. id, v.at(PAGES .. id) ~= nil and v.at(PAGES .. id).Visible == true and v.at(FULL .. "Stage/Lost").Visible == false)
	end
	v.Farm.stop()
	return v
end
local FELL = "could not be drawn, the panel uses Classic"
local v = broken("the file throws", START, '\t\terror("boom")\n' .. START, "boom")
T.check("the panel names the part", v.Ctx.Hub.offNames()[1] == "the UI style Refined", v.Ctx.Hub.offNames()[1])
broken("its window throws", "\t\t\twindow = function(E)\n", '\t\t\twindow = function(E)\n\t\t\t\terror("boom")\n', FELL)
broken("its layout throws", "\t\t\tarrange = function(E, w, h, wide, phone)\n", '\t\t\tarrange = function(E, w, h, wide, phone)\n\t\t\t\terror("boom")\n', FELL)
broken("its list of tabs throws", "\t\t\tplaceTabs = function(E, shown)\n", '\t\t\tplaceTabs = function(E, shown)\n\t\t\t\terror("boom")\n', FELL)
broken("its cards throw", "\t\t\t\tcard = function(_, parent, title, order)\n", '\t\t\t\tcard = function(_, parent, title, order)\n\t\t\t\t\terror("boom")\n', FELL)
broken("its switches throw", "\t\t\t\ttoggle = function(base, card, o)\n", '\t\t\t\ttoggle = function(base, card, o)\n\t\t\t\t\terror("boom")\n', FELL)
w = T.world({ source = changed({ { "\t\t\tpage = function(E, p, id)\n", '\t\t\tpage = function(E, p, id)\n\t\t\t\terror("boom")\n' } }) })
w.step(2)
T.check("a page it cannot dress stays plain, the look stays", w.Ctx.Hub.look.id == "Refined" and w.at(PAGES .. "Home").Visible == true and w.logged("page Home error") == 1 and w.at(FULL .. "Stage/Lost").Visible == false)
-- an error of the game's own page is not the fault of the style
w.Ctx.Hub.page({ id = "Rewards", build = function(p) w.Ctx.Hub.row(w.Ctx.Hub.card(p.left, "Own"), { title = {}, hint = 5 .. "" }) w.Ctx.Hub.row(nil, { width = "x" }) end })
w.Ctx.Hub.open("Rewards")
w.step(2)
T.check("a broken page of the game does not cost the look", w.Ctx.Hub.look.id == "Refined" and w.at(FULL .. "Stage/Lost").Visible == true)
w.errorsOk = true
w.Farm.stop()

-- there and back, on a PC and on a phone: every tab, every setting, nothing left behind -------------------------------
for _, touch in { false, true } do
	w = T.world({ server = true, prefix = STRICT .. (touch and TOUCH or "") })
	C, H = w.Ctx, w.Ctx.Hub
	w.view(touch and 375 or 1280, touch and 754 or 662)
	w.start()
	w.step(3)
	C.set("HubTheme", "Forest")
	C.set("HubAccent", "Orange")
	C.set("HubScale", 105)
	local tabs = {}
	for _, g in w.Logic.TABS do for i = 2, #g do if H.filled(g[i][1]) then table.insert(tabs, g[i][1]) end end end
	T.check("every tab is filled", #tabs == 13, #tabs)
	local before = {}
	for k, x in C.CFG do if k ~= "Ui" and k ~= "HubStyle" and type(x) ~= "table" then before[k] = x end end
	for _, id in { "Classic", "Refined" } do
		local who, from = id .. (touch and " on a phone" or ""), #C.LOG
		H.restyle(id)
		w.step(0.6)
		T.check(who .. ": stands", H.look.id == id and panels(w) == 1 and w.Farm.running == true, H.look.id .. " " .. panels(w))
		for _, tab in tabs do
			H.open(tab)
			w.step(0.6)
		end
		local odd = wrong(H.screen)
		T.check(who .. ": only values Roblox takes", #odd == 0, table.concat(odd, " | ", 1, math.min(#odd, 6)))
		local shown = 0
		for _, p in w.at(FULL .. "Stage/Pages"):GetChildren() do shown += p.Visible and 1 or 0 end
		T.check(who .. ": one page is open", shown == 1, shown)
		H.open("Interface", "ReduceMotion")
		w.step(0.6)
		H.rowOf("ReduceMotion").Activated:Fire()
		w.step(0.3)
		T.check(who .. ": a switch works", C.CFG.ReduceMotion == true and w.seen(PAGES .. "Interface"))
		H.rowOf("ReduceMotion").Activated:Fire()
		w.step(0.3)
		w.click(FULL .. "Header/Collapse")
		w.step(0.6)
		T.check(who .. ": small bar", w.at("Panel/Mini").Visible == true and w.at("Panel/Full").Visible == false)
		w.click("Panel/Mini/Expand")
		w.step(0.6)
		for _, s in touch and { { 812, 317 }, { 360, 582 }, { 375, 754 } } or { { 965, 942 }, { 560, 420 }, { 2560, 1382 }, { 1280, 662 } } do
			w.view(s[1], s[2])
			w.step(0.6)
			local panel = w.at("Panel")
			local scale = panel:FindFirstChildOfClass("UIScale").Scale
			T.check(who .. (": inside the screen at %dx%d"):format(s[1], s[2]), panel.Position.X.Offset >= 0 and panel.Position.Y.Offset >= 0 and panel.Position.X.Offset + panel.Size.X.Offset * scale <= s[1] and panel.Position.Y.Offset + panel.Size.Y.Offset * scale <= s[2])
			H.open("Farming")
			w.step(0.6)
		end
		C.stats.errors += 1 -- the yellow line
		w.step(1.2)
		T.check(who .. ": problem line", w.at(FULL .. "Stage/Alert").Visible == true)
		C.stats.errors -= 1
		w.step(1.2)
		H.notify("Zone 4 is open", "good", 1)
		w.step(1.5)
		T.check(who .. ": without one error", errors(C, from) == nil, errors(C, from))
	end
	local lost = {}
	for k, x in before do if C.CFG[k] ~= x then table.insert(lost, k) end end
	T.check("every setting is as before", #lost == 0 and C.CFG.HubTheme == "Forest" and C.CFG.HubAccent == "Orange" and C.CFG.HubScale == 105, table.concat(lost, ", "))
	local file = serde.decode("json", w.files[SETS])
	T.check("and in the file", file.HubTheme == "Forest" and file.HubAccent == "Orange" and file.HubStyle == nil, file.HubStyle) -- only what differs from the default is written
	-- every style keeps its own place, the small bar has one
	local ui = C.CFG.Ui
	ui.x, ui.y, ui.w, ui.mx, ui.my = 40, 30, 700, 12, 345
	H.restyle("Classic")
	w.step(0.6)
	T.check("another style does not take over the place", ui.x ~= 40 and ui.w ~= 700 and ui.mx == 12 and ui.my == 345)
	H.restyle("Refined")
	w.step(0.6)
	T.check("the place comes back", ui.x == 40 and ui.y == 30 and ui.w == 700, tostring(ui.x) .. " " .. tostring(ui.w))
	ui.x, ui.y, ui.w, ui.mx, ui.my = nil, nil, nil, nil, nil
	local count = #H.screen:GetDescendants()
	for _ = 1, 3 do H.restyle("Classic") w.step(0.6) H.restyle("Refined") w.step(0.6) end
	T.check("nothing is left behind", panels(w) == 1 and math.abs(#H.screen:GetDescendants() - count) <= 5, #H.screen:GetDescendants() .. " " .. count)
	-- a step that waited while the window went says nothing
	local log, window = #C.LOG, H.screen
	H.guard("page Old", function() H.screen = {} error("its window is gone") end)
	H.screen = window
	T.check("a page of a window that is gone says nothing", #C.LOG == log)
	-- sliders and the key picker still listen after the window was built again
	H.open("Interface", "HubScale")
	w.step(1)
	local area = under(H.rowOf("HubScale"), "Area")
	local track = area and under(area, "Track")
	T.check("a slider is there", track ~= nil)
	if track then
		local UIS = C.UserInputService
		local function mouse(kind, x) return { UserInputType = Enum.UserInputType[kind], Position = Vector3.new(x, 0, 0), KeyCode = Enum.KeyCode.Menu } end
		track.AbsolutePosition, track.AbsoluteSize = Vector2.new(100, 0), Vector2.new(200, 6)
		area.InputBegan:Fire(mouse("MouseButton1", 150))
		UIS.InputChanged:Fire(mouse("MouseMovement", 200))
		UIS.InputEnded:Fire(mouse("MouseButton1", 200))
		T.check("it can be dragged after a change of the style", C.CFG.HubScale == 110, C.CFG.HubScale)
		C.set("HubScale", 100)
	end
	-- the choice in the panel, and a reset
	C.set("HubStyle", "Classic")
	w.step(0.6)
	T.check("the choice switches it", H.look.id == "Classic")
	C.profiles.reset()
	w.step(0.6)
	T.check("a reset brings the standard back", H.look.id == "Refined" and C.CFG.HubTheme == "Graphite")
	w.Farm.stop()
end

-- parts of a long tab ----------------------------------------------------------------------------------------------
w = T.world({ server = true })
C, H, L = w.Ctx, w.Ctx.Hub, w.Logic
for _, id in { "Refined", "Classic" } do
	H.restyle(id)
	w.step(0.6)
	H.open("Visuals")
	w.step(0.6)
	local bar = PAGES .. "Visuals/Scroll/Content/Segments"
	T.check(id .. ": the parts of the tab", w.at(bar .. "/FPS") ~= nil and w.at(bar .. "/Screen") ~= nil and w.at(PAGES .. "Farming/Scroll/Content/Segments") == nil)
	local key = nil
	for _, o in C.options do if o.tab == "Visuals" and o.section == "Crosshair" and o.key and not o.needs then key = key or o.key end end
	H.open("Visuals", key)
	w.step(0.6)
	T.check(id .. ": a setting is found in its part", C.CFG.Ui.sub.Visuals == "Screen" and H.rowOf(key).Visible == true and H.rowOf(key).Parent.Parent.Visible == true, tostring(C.CFG.Ui.sub and C.CFG.Ui.sub.Visuals))
	local other = nil
	for _, o in C.options do if o.tab == "Visuals" and o.section == "More FPS" and o.key then other = other or o.key end end
	T.check(id .. ": the cards of the other parts are away", H.rowOf(other).Parent.Parent.Visible == false)
	w.click(bar .. "/FPS")
	w.step(0.6)
	T.check(id .. ": a click opens a part", H.rowOf(other).Parent.Parent.Visible == true and H.rowOf(key).Parent.Parent.Visible == false and C.CFG.Ui.sub.Visuals == "FPS")
end
do -- every card named in Logic.SUBTABS exists, or a part of a tab would be empty
	local cards, gone = {}, {}
	for _, o in C.options do cards[tostring(o.tab) .. "/" .. tostring(o.section)] = true end
	for tab, parts in L.SUBTABS do for _, p in parts do for _, title in p[2] do if not cards[tab .. "/" .. title] then table.insert(gone, tab .. "/" .. title) end end end end
	T.check("the parts name cards that are there", #gone == 0, table.concat(gone, ", "))
end
w.Farm.stop()

-- another style: the short example of references/hub-ui.md, part 12 -------------------------------------------------------------
w = T.world({ server = true, source = changed({ { START, [[
		H.addStyle({
			id = "Paper", title = "Paper",
			metrics = { W = 800, H = 540 },
			texts = { title = { size = 24 } },
			shades = { cloud = false },
			over = { card = function(base, ...)
				local rows, card = base(...)
				return rows, card
			end },
		})
]] .. START } }) })
C, H = w.Ctx, w.Ctx.Hub
w.view(1280, 662)
w.step(1)
T.check("a third style: in the list, with a button for the next one", names(option(C, "HubStyle").values) == "Classic,Paper,Refined" and option(C, "Next style") ~= nil, names(option(C, "HubStyle").values))
C.set("HubStyle", "Paper")
w.step(0.6)
for _, g in w.Logic.TABS do for i = 2, #g do H.open(g[i][1]) w.step(0.6) end end
T.check("it draws every tab in its own size", H.look.id == "Paper" and w.at("Panel").Size.X.Offset == 800 and w.at("Panel").Size.Y.Offset == 540 and panels(w) == 1 and errors(C) == nil, errors(C) or H.look.id)
T.check("it is saved", serde.decode("json", w.files[SETS]).HubStyle == "Paper")
w.Farm.stop()

-- groups of the game: signs, names, up to six of them, in every size ------------------------------------------------------
local MORE = [[table.insert(Logic.TABS, 3, { "Christmas", icon = "Gift", { "Xmas", "Christmas", "The winter event" } })
table.insert(Logic.TABS, 4, { "Zones", { "Caves", "Caves", "Runs through the caves", "Castle" }, { "Sea", "Sea", "Fishing and diving" } })
table.insert(Logic.TABS, { "Empty", { "Nothing", "Nothing", "Nobody puts anything here" } })
Logic.SUBTABS = Logic.SUBTABS or {}]]
local GROUPS = { "Main", "Farm", "Christmas", "Zones", "Tools", "Script" }
for _, touch in { false, true } do
	w = T.world({ server = true, prefix = STRICT .. (touch and TOUCH or ""), source = changed({ { "Logic.SUBTABS = Logic.SUBTABS or {}", MORE } }) })
	C, H = w.Ctx, w.Ctx.Hub
	local who = touch and " on a phone" or ""
	w.view(touch and 375 or 1280, touch and 754 or 662)
	w.step(1)
	T.check("a group without anything stays hidden" .. who, w.at(RAIL .. "Christmas").Visible == false and w.at(RAIL .. "Zones").Visible == false and w.at(RAIL .. "Empty").Visible == false and w.at(RAIL .. "Tools").Visible == true)
	local at = w.at(RAIL .. "Tools").Position.Y.Offset
	C.option({ tab = "Xmas", section = "Event", kind = "toggle", key = "XmasOn", default = true, title = "Collect presents" })
	C.option({ tab = "Caves", section = "Caves", kind = "toggle", key = "CavesOn", default = true, title = "Run through the caves" })
	w.step(1)
	T.check("it comes with its first setting and has its place" .. who, w.at(RAIL .. "Christmas").Visible == true and w.at(RAIL .. "Zones").Visible == true and w.at(RAIL .. "Tools").Position.Y.Offset > at and w.at(RAIL .. "Empty").Visible == false)
	T.check("its own sign, or the one of its first tab" .. who, #w.at(RAIL .. "Christmas/Icon"):GetChildren() == #H.ICONS.Gift and #w.at(RAIL .. "Zones/Icon"):GetChildren() == #H.ICONS.Castle)
	w.click(RAIL .. "Christmas")
	if touch then w.click(NAV .. "Xmas") end
	w.step(0.6)
	T.check("its tab opens" .. who, C.CFG.Ui.page == "Xmas" and w.at(PAGES .. "Xmas").Visible == true and w.at(NAV .. "Xmas").Visible == true and (touch or w.text(FULL .. "Header/PageLine") == "The winter event"), C.CFG.Ui.page)
	C.set("XmasOn", false)
	w.step(1)
	T.check("a tab whose switches are all off says so" .. who, w.text(NAV .. "Xmas/Note") == "off", w.text(NAV .. "Xmas/Note"))
	for _, s in touch and { { 375, 754 }, { 360, 582 }, { 812, 317 }, { 667, 317 } } or { { 1280, 662 }, { 1920, 1022 }, { 700, 420 }, { 620, 400 }, { 2560, 1382 } } do
		C.CFG.Ui.w, C.CFG.Ui.h = nil, nil
		w.view(s[1], s[2])
		w.step(0.6)
		local rail, high = w.at(FULL .. "Side/Rail"), w.at("Panel").Size.Y.Offset - w.at(FULL .. "Header").Size.Y.Offset
		local foot = w.at(FULL .. "Side/Foot")
		local wide = w.at(FULL .. "Header/Menu").Visible == false
		local floor = foot.Position.X.Offset >= rail.Size.X.Offset and high or high - foot.Size.Y.Offset -- the rail may run down beside the foot
		local bad, last = {}, -1
		for _, g in GROUPS do
			local b = w.at(RAIL .. g)
			local y, h = b.Position.Y.Offset + rail.Position.Y.Offset, b.Size.Y.Offset
			local word = math.ceil(w.Logic.hubTextWidth(g) * 14 / 18)
			if not b.Visible or y < last or y + h > floor or h < 32 or word > b.Size.X.Offset or b.Size.X.Offset > rail.Size.X.Offset then table.insert(bad, ("%s %d+%d of %d"):format(g, y, h, floor)) end
			last = y + h
		end
		T.check(("six groups fit at %dx%d"):format(s[1], s[2]) .. who, #bad == 0, table.concat(bad, ", "))
		if wide then
			local left = foot.Position.X.Offset
			T.check(("the state and the button have room at %dx%d"):format(s[1], s[2]) .. who, w.at(FULL .. "Side").Size.X.Offset - left >= 124, w.at(FULL .. "Side").Size.X.Offset - left)
		end
	end
	if touch then -- the narrowest title bar that has the name of the page
		w.view(667, 317)
		w.step(0.6)
		for _, id in { "Xmas", "Teleports", "Interface", "Upgrades" } do
			H.open(id)
			w.step(0.6)
			local n = w.at(FULL .. "Header/PageName")
			T.check("the name of the page is not cut: " .. id, n.Visible and L.hubTextWidth(n.Text) * n.TextSize / 24 * 1.53 <= n.Size.X.Offset and n.TextSize >= 17 and n.Position.X.Offset + n.Size.X.Offset <= w.at(FULL .. "Header").Size.X.Offset + w.at("Panel").Size.X.Offset, n.TextSize .. " in " .. n.Size.X.Offset)
		end
	end
	T.check("no error with groups of the game" .. who, errors(C) == nil, errors(C))
	w.Farm.stop()
end

-- a game with a long name, a long version ---------------------------------------------------------------------------------
w = T.world({ parts = { "95_hub.luau", "95_style_refined.luau", "97_ui.luau" } })
H = w.Ctx.Hub
for _, name in { "Toy", "Run a Giant Sawmill", "[UPD 12] Become the Very Best Lumber King (x2)" } do
	w.Ctx.GAME.name = name
	H.restyle("Refined")
	w.step(0.6)
	local title, brand = w.at(FULL .. "Header/Brand/Title"), w.at(FULL .. "Header/Brand")
	T.check("name of the game: " .. name, title.Text == w.Logic.hubName(name) and title.TextSize >= 14 and title.TextSize <= 17 and brand.Position.X.Offset + title.Position.X.Offset + title.Size.X.Offset <= w.at(FULL .. "Stage").Position.X.Offset, title.TextSize)
end
w.Farm.stop()

-- the colours of Refined in Graphite can be read --------------------------------------------------------------------------
do
	local p = L.hubPalette("Graphite", "Theme")
	local function light(c) return L.uiLuminance(c[1] / 255, c[2] / 255, c[3] / 255) end
	for _, x in { -- text, what lies below it, the least contrast
		{ "text", "side", 7 }, { "text", "bg", 7 }, { "text", "card", 7 }, { "text", "tint", 7 }, -- names of tabs, page, rows, the goal and the open tab
		{ "soft", "side", 5 }, { "soft", "bg", 5 }, { "soft", "card", 5 }, { "soft", "tint", 4.5 }, -- hints, groups, the line under the title
		{ "accent", "card", 4.5 }, { "accent", "tint", 4.5 }, { "onAccent", "accent", 4.5 }, -- time of the goal, sign of the open tab, START
		{ "text", "raised", 7 }, { "warn", "side", 7 }, { "warn", "warnBack", 7 }, { "good", "card", 4.5 }, { "bad", "card", 4.5 },
		{ "faint", "card", 2.5 }, { "knob", "accent", 3 }, { "dim", "raised", 1.7 }, -- no text: ring of a switch, its knob, a bar
	} do
		local c = L.uiContrast(light(p[x[1]]), light(p[x[2]]))
		T.check(("Graphite: %s on %s"):format(x[1], x[2]), c >= x[3], ("%.2f, at least %.1f"):format(c, x[3]))
	end
end
T.done("styles")
