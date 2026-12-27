-- the window: layout, tabs, search, status and problem line, small bar, drag, resize, phone, saved state, broken executors
local T = require("../testlib").toy()
local roblox = require("@lune/roblox")
local Vector3, Vector2, UDim2, Enum = roblox.Vector3, roblox.Vector2, roblox.UDim2, roblox.Enum

local PARTS = { "95_hub.luau", "97_ui.luau" } -- the smallest script with a panel. Without a style file it is Classic; Refined is tested in test_styles
local function world(opts)
	opts = opts or {}
	opts.parts = opts.parts or PARTS
	return T.world(opts)
end
local function saved(w)
	return w.Ctx.HttpService:JSONDecode(w.files[w.Ctx.SETTINGS_FILE] or "{}")
end
local function logged(w, part)
	local n = 0
	for _, l in w.Ctx.LOG do
		if string.find(l, part, 1, true) then
			n += 1
		end
	end
	return n
end
local FULL = "Panel/Full/"
local HEAD, NAV, FOOT, STAGE = FULL .. "Header", FULL .. "Side/Nav/", FULL .. "Side/Foot/", FULL .. "Stage/"
local PAGES = STAGE .. "Pages/"
local function rows(tab, side, card) return PAGES .. tab .. "/Scroll/Content/Columns/" .. side .. "/" .. card .. "/Rows/" end

local function zoomOf(panel)
	local scaler = panel:FindFirstChildOfClass("UIScale")
	return scaler and scaler.Scale
end

-- The tests put their options into tabs of this game that are empty in the smallest script, whatever they are called:
-- A and D1 to D3 are such tabs, B is one in another group than A. FIRST is the tab with the switches of the skeleton
local A, B, D, FIRST = nil, nil, {}, nil
-- pure code --------------------------------------------------------------------------------
local w = world()
local C, L, H, Farm = w.Ctx, w.Logic, w.Ctx.Hub, w.Farm
local SETTINGS, NAME = C.SETTINGS_FILE, L.hubName(C.GAME.name)
local GROUP = {} -- tab -> name of its heading in the sidebar
local LABEL = {}
for _, g in L.TABS do for i = 2, #g do GROUP[g[i][1]], LABEL[g[i][1]] = "Group" .. g[1], g[i][2] end end
for _, v in { { 1920, 1022 }, { 1280, 662 }, { 1024, 582 }, { 812, 317 }, { 667, 317 }, { 375, 754 }, { 360, 582 }, { 2560, 1382 }, { 3840, 2102 } } do
	for _, zoom in { 0.8, 1, 1.4 } do
		local scale, width, height, wide, phone = L.uiFit(v[1], v[2], nil, nil, zoom)
		T.check(("panel fits %dx%d at %.1f"):format(v[1], v[2], zoom), width * scale <= v[1] - 16 and height * scale <= v[2] - 16 and height >= 264 and width >= 304 and wide == (width >= 520) and (phone or wide), width .. "x" .. height .. " " .. scale)
	end
	T.check(("text size %dx%d"):format(v[1], v[2]), 16 * L.uiFit(v[1], v[2]) / 1.26 >= 11, L.uiFit(v[1], v[2]))
end
local _, dw, dh = L.uiFit(1920, 1022)
local _, w1, h1 = L.uiFit(1920, 1022, 5000, 5000)
local _, w2, h2 = L.uiFit(1920, 1022, 10, 10)
T.check("size limits", dw == 780 and dh == 520 and w1 == 1904 and h1 == 1006 and w2 == 520 and h2 == 360, w1 .. " " .. h1 .. " " .. w2 .. " " .. h2)
T.check("a phone gets the whole screen", select(5, L.uiFit(375, 754)) == true and select(2, L.uiFit(375, 754)) == 359 and select(3, L.uiFit(375, 754)) == 738 and select(4, L.uiFit(812, 317)) == true)
T.check("spans", L.uiSpan(45) == "45s" and L.uiSpan(750) == "12m" and L.uiSpan(4320) == "1h 12m" and L.uiSpan(183600) == "2d 3h" and L.uiSpan(-4) == "0s" and L.uiSpan(nil) == "0s")
-- the title bar: a long name must not push the status away
for _, v in { { 520, 64, 130 }, { 640, 64, 130 }, { 780, 64, 200 }, { 1240, 64, 200 }, { 796, 158, 174 }, { 640, 158, 130 } } do
	for _, name in { 40, 91, 190, 400 } do
		local titleW, both, x, max = L.uiHead(v[1], v[2], v[3], name, 44)
		T.check(("title bar %d, name %d"):format(v[1], name), titleW >= 60 - 20 and titleW <= name and max >= 120 and x + max <= v[1] - v[2] - v[3] and (not both or titleW == name), titleW .. " " .. tostring(both) .. " " .. x .. " " .. max)
	end
end
T.check("a short name is whole and has its version", select(1, L.uiHead(780, 64, 200, 91, 44)) == 91 and select(2, L.uiHead(780, 64, 200, 91, 44)) == true and select(2, L.uiHead(520, 64, 130, 91, 44)) == false)
T.check("share", L.goalShare(100, 200) > 0.49 and L.goalShare(100, 200) <= 0.5 and L.goalShare(210, 207) == 1 and L.goalShare(206.999, 207) < 1)
T.check("share odd values", L.goalShare(-math.huge, 207) == 0 and L.goalShare(nil, 207) == 0 and L.goalShare(5, nil) == 0 and L.goalShare(0 / 0, 5) == 0
	and L.goalShare(-math.huge, -math.huge) == 0 and L.goalShare(-math.huge, 0) == 0)
T.check("steady amounts are shared evenly", math.abs(L.uiShare(math.log10(1.38e12), 13, nil) - 0.138) < 0.01 and L.uiShare(12.9999, 13, nil) < 1 and L.uiShare(13, 13, nil) == 1)
T.check("huge amounts are shared by their exponent", L.uiShare(103.5, 207) > 0.49 and L.uiShare(4, 8, true) > 0.49 and L.uiShare(4, 8, "Cash") < 0.01 and L.uiShare(150, 200) > 0.7)
T.check("even share odd values", L.uiShare(-math.huge, 13) == 0 and L.uiShare(nil, 13) == 0 and L.uiShare(3, nil) == 0 and L.uiShare(0 / 0, 5) == 0)
-- the time of a goal right after a reset, seen live: 32h, 13h40m a minute later, 31m eleven minutes later
T.check("a time that collapses is not shown", not L.uiCalm({ { t = 0, eta = 115200 }, { t = 60, eta = 52000 } }, false) and not L.uiCalm({ { t = 0, eta = 115200 }, { t = 60, eta = 52000 } }, true))
T.check("a long time has to prove itself", not L.uiCalm({ { t = 0, eta = 9000 } }, false) and L.uiCalm({ { t = 0, eta = 9000 }, { t = 30, eta = 8950 } }, false))
T.check("a time that runs like a clock", L.uiCalm({ { t = 0, eta = 9000 }, { t = 60, eta = 8300 } }, false) and L.uiCalm({ { t = 0, eta = 9000 }, { t = 60, eta = 7200 } }, true)
	and not L.uiCalm({ { t = 0, eta = 9000 }, { t = 60, eta = 7200 } }, false))
T.check("short times at once, endless ones never", L.uiCalm({ { t = 0, eta = 600 } }, false) and not L.uiCalm({ { t = 0, eta = math.huge } }, true) and not L.uiCalm({}, true))
T.check("short", L.shortLg(207) == "1e207" and L.shortLg(math.log10(1.5) + 9) == "1.5B" and L.shortLg(math.log10(1.05) + 207) == "1.05e207", L.shortLg(math.log10(1.05) + 207))
T.check("records", (function()
	local r, new = L.uiRecord(nil, 5) if r ~= 5 or new ~= nil then return false end
	r, new = L.uiRecord(r, 3) if r ~= 5 or new ~= nil then return false end
	r, new = L.uiRecord(r, 0 / 0) if r ~= 5 or new ~= nil then return false end
	r, new = L.uiRecord(r, 29, 10) if r ~= 20 or new ~= 20 then return false end
	r, new = L.uiRecord({ a = true }, { a = true, c = 2, b = true, d = 0 })
	return new == "b" and r.a and r.b and r.c and not r.d and L.uiRecord(nil, true) == 1
end)())
T.check("milestone texts", L.uiMilestone("rebirth", 4) == "Rebirth 4 reached" and L.uiMilestone("zone", "Desert") == "New zone: Desert" and L.uiMilestone("level", 2.5e6) == "Level 2.5M reached", L.uiMilestone("level", 2.5e6))
T.check("log keys", L.logKey("used 5 at 1.5e10") == L.logKey("used 12K at 3Qa") and L.logKey("used apple") ~= L.logKey("used banana"))
local g = { label = "Rebirth 3", key = "wood", have = math.log10(1.38e12), req = 13, eta = 5400 }
local t1, t2, t3, t4 = L.goalTexts(g, nil, true)
T.check("goal with a time", t1 == "1h30m" and t2 == "to Rebirth 3" and string.find(t3, "1.38T of 10T, 13%", 1, true) ~= nil and t4 < 0.14, t1 .. "|" .. t3)
g.eta = math.huge
t1, t2, t3 = L.goalTexts(g, nil, true)
T.check("goal without growth", t1 == "13%" and string.find(t3, "not growing") ~= nil, t3)
g.eta = nil
t1, t2, t3 = L.goalTexts(g, nil, true)
T.check("goal still measured", t1 == "13%" and t3 == "Wood 1.38T of 10T, time not known yet" and select(3, L.goalTexts(g, nil, false)) == "Wood 1.38T of 10T", t3)
g.eta = 115200
t1, t2, t3 = L.goalTexts(g, nil, true, false)
T.check("a wild time is not shown", t1 == "13%" and t2 == "to Rebirth 3" and t3 == "Wood 1.38T of 10T, getting faster", t1 .. "|" .. t3)
t1, t2, t3, t4 = L.goalTexts({ label = "Rebirth 3", note = "ready" }, nil, true)
T.check("goal ready", t1 == "Ready" and t2 == "for Rebirth 3" and t3 == "" and t4 == 1)
t1, t2, t3, t4 = L.goalTexts({ label = "Rebirth 1", note = "needs the second island" }, nil, true)
T.check("something that is missing is not ready", t1 == "Waiting" and t2 == "for Rebirth 1" and t3 == "Needs the second island" and t4 < 1, t1 .. "|" .. t3)
t1, t2, t3 = L.goalTexts({ label = "Zone 13", key = "cash", have = 232, req = 240, eta = 9e5, wall = { key = "gems", have = 9, req = 13 } }, nil, true)
T.check("a wall names what comes first", t1 == "96%" and t3 == "Cash 1e232 of 1e240. Gems first, 1B of 10T", t1 .. "|" .. t3)
t1, t2, t3 = L.goalTexts({ label = "Zone 13", key = "cash", have = 232, req = 240, wall = {} }, nil, true)
T.check("a wall without a name", t3 == "Cash 1e232 of 1e240, other boosts come first", t3)
t1, t2 = L.goalTexts(nil, "Zone 8 at 1e111 cash", false)
T.check("goal text only", t1 == "Stopped" and t2 == "Zone 8 at 1e111 cash" and select(2, L.goalTexts(nil, nil, true)) == "No goal yet")
for i, v in { { 100, 300, "8,300" }, { 700, 300, "852,300" }, { 400, 60, "400,8" }, { 400, 600, "400,656" } } do
	local x, y = L.uiSnap(1280, 720, v[1], v[2], 420, 56)
	T.check("snap " .. i, x .. "," .. y == v[3], x .. "," .. y)
end

for _, g in L.TABS do
	for i = 2, #g do
		local id = g[i][1]
		if w.seen(NAV .. id) then FIRST = FIRST or id
		elseif id ~= "Home" and id ~= "Log" then
			if not A then A = id elseif not B and GROUP[id] ~= GROUP[A] and w.at(NAV .. GROUP[id]).Visible == false then B = id else table.insert(D, id) end
		end
	end
end
-- the window, stopped -----------------------------------------------------------------------
local function pill() return w.text(HEAD .. "/Status/Text") end
T.check("one panel", w.at("Panel") ~= nil and #C.LocalPlayer.PlayerGui:GetChildren() == 1)
T.check("title and version", w.text(HEAD .. "/Brand/Title") == NAME and w.text(HEAD .. "/Brand/Version") == "v" .. C.GAME.version and w.text(HEAD .. "/Brand/Logo/Letter") == L.hubLetter(NAME))
T.check("stopped", w.text(FOOT .. "Start") == "START" and pill() == "Ready to start" and w.at(FOOT .. "Start").BackgroundColor3 == H.colors.accent, pill())
T.check("Anti AFK rests until the first START", w.text(FOOT .. "Afk") == "Anti AFK paused", w.text(FOOT .. "Afk"))
T.check("the wide layout has one START and no menu", w.at(HEAD .. "/Start").Visible == false and w.at(HEAD .. "/Menu").Visible == false and w.at(FOOT .. "Start").Visible ~= false)
T.check("first filled tab is open", w.at(PAGES .. FIRST).Visible == true and w.at(NAV .. FIRST .. "/Mark").Visible == true)
T.check("empty tabs are hidden", w.at(NAV .. A).Visible == false and w.at(NAV .. GROUP[B]).Visible == false and w.at(NAV .. FIRST).Visible == true and w.at(NAV .. GROUP[FIRST]).Visible == true)

-- start and stop ---------------------------------------------------------------------------
w.step(5)
w.click(FOOT .. "Start")
T.check("start click", Farm.running == true and Farm.started == w.now() and logged(w, "started") == 1)
T.check("button says stop", w.text(FOOT .. "Start") == "STOP" and w.at(FOOT .. "Start").BackgroundColor3 ~= H.colors.accent and w.at(HEAD .. "/Status/Dot").BackgroundColor3 == H.colors.good)
C.job("click", 900, function() Farm.phase = "clicking the button" return true end)
w.step(75)
T.check("run time in the title bar", pill() == "Running 1m", pill())
T.check("what it does, for the pages", H.now() == "Clicking the button", H.now())
local began = Farm.started
C.setRunning(true)
T.check("second start keeps the clock", Farm.started == began and logged(w, "started") == 1)
w.click(FOOT .. "Start")
T.check("stop click", Farm.running == false and logged(w, "stopped") == 1 and w.text(FOOT .. "Start") == "START" and pill() == "Stopped by you", pill())
T.check("STOP is remembered for the next server", C.CFG.StoppedAt > 0 and saved(w).StoppedAt == C.CFG.StoppedAt)
C.setRunning(nil)
T.check("nil means off", Farm.running == false and logged(w, "stopped") == 1)
T.check("AutoStart untouched", C.CFG.AutoStart == false)
C.job("idle", 1, function() return false end)

-- tabs ---------------------------------------------------------------------------------------------
C.option({ tab = A, section = "Packs", kind = "toggle", key = "PackA", default = true, title = "Open packs", hint = "Stands at the best pack" })
C.option({ tab = A, section = "Snow packs", kind = "toggle", key = "PackB", default = true, title = "Open snow packs" })
C.option({ tab = B, section = "Walking", kind = "slider", key = "WalkSpeed", default = 60, min = 16, max = 200, title = "Walk speed" })
C.option({ tab = "Nowhere", section = "Lost", kind = "toggle", key = "Lost", default = false, title = "From an unknown tab" })
C.setting("Mystery", false)
C.toggle("Mystery", "Mystery switch")
w.step(1)
T.check("late options bring their tabs", w.at(NAV .. A).Visible == true and w.at(NAV .. B).Visible == true and w.at(NAV .. GROUP[B]).Visible == true)
T.check("only the open page is built", w.at(PAGES .. A) == nil)
T.check("a switch declared the old way still shows", w.at(rows(FIRST, "Left", "More switches") .. "Mystery") ~= nil or w.at(rows(FIRST, "Right", "More switches") .. "Mystery") ~= nil)
T.check("an unknown tab ends beside the main switches", w.at(rows(FIRST, "Left", "Lost") .. "Lost") ~= nil or w.at(rows(FIRST, "Right", "Lost") .. "Lost") ~= nil)
w.click(NAV .. A)
T.check("page switched", w.at(PAGES .. A).Visible == true and w.at(PAGES .. FIRST).Visible == false and saved(w).Ui.page == A and w.at(NAV .. A .. "/Mark").Visible == true and w.at(NAV .. FIRST .. "/Mark").Visible == false)
T.check("heading of the page", w.text(PAGES .. A .. "/Scroll/Content/Head/Title") == LABEL[A] and #w.text(PAGES .. A .. "/Scroll/Content/Head/Line") > 5)
T.check("cards in two columns", w.at(rows(A, "Left", "Packs") .. "PackA") ~= nil and w.at(rows(A, "Right", "Snow packs") .. "PackB") ~= nil
	and w.at(PAGES .. A .. "/Scroll/Content/Columns/Right").Visible == true)
w.click(rows(A, "Left", "Packs") .. "PackA")
T.check("a switch works through the window", C.CFG.PackA == false and saved(w).PackA == false)
C.option({ tab = A, section = "Packs", kind = "toggle", key = "PackC", default = true, title = "Added later" })
w.step(1)
T.check("an option added to the open page shows up", w.at(rows(A, "Left", "Packs") .. "PackC") ~= nil and #w.at(STAGE .. "Pages"):GetChildren() == 2)
-- a card with nothing but live values is a strip above the columns
local packs = 5
C.option({ tab = A, section = "Right now", kind = "info", title = "Opening", fn = function() return "nothing yet" end })
C.option({ tab = A, section = "Right now", kind = "info", title = "Opened", fn = function() return packs, "good" end })
C.option({ tab = A, section = "Right now", kind = "info", title = "Broken value", fn = function() error("no data") end })
w.step(1)
local STRIP = PAGES .. A .. "/Scroll/Content/Wide/Right now/Line1/"
T.check("live values stand in a strip", w.text(STRIP .. "Opening/Texts/Value") == "Nothing yet" and w.text(STRIP .. "Opened/Texts/Value") == "5" and w.at(PAGES .. A .. "/Scroll/Content/Wide").Visible == true, w.text(STRIP .. "Opening/Texts/Value"))
do -- the colour the row returns was dropped in a strip (seen in a picture: "None left" and "Runs 57s" were both plain white)
	local a, b, c = w.at(STRIP .. "Opening/Texts/Value").TextColor3, w.at(STRIP .. "Opened/Texts/Value").TextColor3, w.at(STRIP .. "Broken value/Texts/Value").TextColor3
	T.check("a live value in a strip has its colour", a ~= b and b ~= c and a ~= c)
end
T.check("a live value that fails shows a dash", w.text(STRIP .. "Broken value/Texts/Value") == "-" and logged(w, "row Broken value error") == 1)
packs = 6
w.step(1)
T.check("the strip follows", w.text(STRIP .. "Opened/Texts/Value") == "6")
w.type(HEAD .. "/Search/Field", "opened")
T.check("the search finds a live value", w.at("Popup/List/Scroll/Line1/Text").Text == "Opened", w.text("Popup/List/Scroll/Line1/Text"))
w.type(HEAD .. "/Search/Field", "")
T.check("no second build while nothing changed", (function() local before = w.at(PAGES .. A) w.step(2) return w.at(PAGES .. A) == before end)())
local layout = w.at(PAGES .. A .. "/Scroll/Content"):FindFirstChildOfClass("UIListLayout")
T.check("the page has a layout", layout ~= nil)
layout.AbsoluteContentSize = Vector2.new(200, 900)
w.step(1)
T.check("canvas follows the rows", w.at(PAGES .. A .. "/Scroll").CanvasSize.Y.Offset == 932, w.at(PAGES .. A .. "/Scroll").CanvasSize)

-- search ------------------------------------------------------------------------------------------------
local FIELD, HIT = HEAD .. "/Search/Field", "Popup/List/Scroll/Line"
w.type(FIELD, "walk")
T.check("search over all tabs", w.at("Popup").Visible == true and w.text(HIT .. "1/Text") == "Walk speed" and w.text(HIT .. "1/Note") == LABEL[B], w.text(HIT .. "1/Text"))
w.click(HIT .. "1")
T.check("a hit opens its page and marks the row", w.at(PAGES .. B).Visible == true and w.text(FIELD) == "" and w.at("Popup").Visible == false and H.rowOf("WalkSpeed").BackgroundTransparency == 0)
w.type(FIELD, string.lower(LABEL[A]))
T.check("tabs are found too", w.text(HIT .. "1/Text") == LABEL[A] and w.text(HIT .. "1/Note") == "Tab")
w.type(FIELD, "best pack")
T.check("words of the hint count", w.text(HIT .. "1/Text") == "Open packs")
w.type(FIELD, "zzz")
T.check("nothing found is said", w.at("Popup/List/Empty").Visible == true)
w.type(FIELD, "")
T.check("an empty search closes the list", w.at("Popup").Visible == false)
w.type(FIELD, "snow")
w.at(FIELD):ReleaseFocus(true)
T.check("Enter takes the first hit", w.at(PAGES .. A).Visible == true and w.text(FIELD) == "" and w.at("Popup").Visible == false)
w.click(HEAD .. "/Status")
T.check("a page that is not there stays closed", w.at(PAGES .. A).Visible == true)

-- an unchanged refresh writes nothing and makes nothing, on every page and as a small bar ---------
w.step(8)
local meta = w.space.class
local writes, plain, last = 0, meta.__newindex, ""
local function quiet(name)
	w.step(1)
	writes = 0
	local made, tweens = w.genv.made, w.genv.tweens
	meta.__newindex = function(self, k, v)
		if self:IsDescendantOf(C.LocalPlayer.PlayerGui) then
			writes += 1
			last = self.Name .. "." .. tostring(k)
		end
		plain(self, k, v)
	end
	w.step(3)
	meta.__newindex = plain
	T.check("unchanged " .. name .. " does no work", writes == 0 and w.genv.made == made and w.genv.tweens == tweens, writes .. " writes, last " .. last)
end
for _, name in { FIRST, A, B } do
	w.click(NAV .. name)
	quiet(name)
end

-- motion ---------------------------------------------------------------------------------------
local before = w.genv.tweens
w.click(NAV .. A)
local info = w.genv.lastTween
T.check("page change moves", w.genv.tweens > before and info.Time >= 0.1 and info.Time <= 0.35 and info.EasingStyle == Enum.EasingStyle.Quint and info.EasingDirection == Enum.EasingDirection.Out)
T.check("page ends in place", w.at(PAGES .. A).Position.Y.Offset == 0)
C.set("ReduceMotion", true)
w.step(1)
before = w.genv.tweens
w.click(NAV .. B)
T.check("reduce motion: nothing moves, the result is the same", w.genv.tweens == before and w.at(PAGES .. B).Visible == true and w.at(PAGES .. B).Position.Y.Offset == 0)
C.set("ReduceMotion", false)

-- milestones -------------------------------------------------------------------------------------
local function toasts()
	local out = {}
	for i = 1, 4 do
		local x = w.at("Toasts/Toast" .. i)
		if x and x.Visible then table.insert(out, w.text("Toasts/Toast" .. i .. "/Card/Text")) end
	end
	table.sort(out)
	return table.concat(out, ",")
end
local n = { rebirths = 3, zone = 7, speed = 4, lands = nil :: any, tree = 2 }
local val = C.val
C.val = function(path, default) if type(path) == "table" and path[1] == "test" then return n.tree end return val(path, default) end
C.REPORT = { marks = {
	{ name = "zone", get = function() return n.zone end },
	{ name = "rebirth", get = function() return n.rebirths end, run = true },
	{ name = "speed", get = function() return n.speed end, step = 10, kind = "Levels", say = function(v) return ("Speed is %d now"):format(v) end },
	{ name = "land", get = function() return n.lands end },
	{ name = "tree level", path = { "test", "tree" }, best = function() return 6 end },
	{ name = "broken", get = function() error("no data") end },
} }
w.step(1)
T.check("no message so far", toasts() == "", toasts())
T.check("kinds for the switches under Interface", (function() local k = {} for _, m in C.milestones do table.insert(k, m.kind) end return table.concat(k, ",") end)() == "Milestones,Resets,Levels,Milestones,Milestones,Milestones")
T.check("a milestone that fails is one log line", logged(w, "milestone broken error") == 1, logged(w, "milestone broken error"))
n.zone = 8
w.step(0.6)
T.check("a record is a message", toasts() == "Zone 8 reached", toasts())
w.step(5)
T.check("it leaves", toasts() == "", toasts())
n.speed = 9
w.step(1)
T.check("every tenth level is one", toasts() == "", toasts())
n.speed = 12
w.step(0.6)
T.check("said in the words of the game", toasts() == "Speed is 10 now", toasts())
w.step(5)
n.tree = 5
w.step(0.6)
T.check("below the best of all time is no news", toasts() == "", toasts())
n.tree = 7
w.step(0.6)
T.check("a path of the game's data", toasts() == "Tree level 7 reached", toasts())
w.step(5)
n.lands = { Forest = true, Desert = false }
w.step(1)
T.check("data that arrives late is no news", toasts() == "", toasts())
n.lands = { Forest = true, Desert = true }
w.step(0.6)
T.check("a new name is", toasts() == "New land: Desert", toasts())
w.step(5)
n.zone, n.rebirths = 0, 4 -- a reset takes the zones away
w.step(0.6)
T.check("reset message", toasts() == "Rebirth 4 reached", toasts())
-- the climb back, one zone a second as in a live run: old zones are no news
local shownFor, others = 0, {}
for i = 1, 14 do
	n.zone = math.min(i, 8)
	w.step(1)
	local now = toasts()
	if now == "Rebirth 4 reached" then shownFor += 1 elseif now ~= "" then table.insert(others, now) end
end
T.check("a reset stays on screen for 8 s and nothing else is news", shownFor >= 6 and shownFor <= 8 and #others == 0, shownFor .. " " .. table.concat(others, ", "))
n.zone = 9
w.step(0.6)
T.check("a new record is news", toasts() == "Zone 9 reached", toasts())
w.step(5)
n.zone, n.rebirths = 10, 5
w.step(0.6)
T.check("two at once: the more important one", toasts() == "Rebirth 5 reached", toasts())
w.step(9)
C.CFG.HubNotifyOff = { Milestones = true }
n.zone = 11
w.step(0.6)
T.check("a kind can be switched off", toasts() == "", toasts())
C.news("Milestones", "Zone 12 reached", "good")
T.check("also for a message of a part", toasts() == "", toasts())
C.news("Labs", "Research finished: Oak II")
T.check("a part can send a message", toasts() == "Research finished: Oak II", toasts())
C.CFG.HubNotifyOff = {}
w.step(6)

-- health: a broken farm does not look like a healthy one ------------------------------------------
local ALERT, DOT = STAGE .. "Alert", HEAD .. "/Status/Dot"
local function open() return w.at(ALERT).Visible == true and w.text(ALERT .. "/Text") or nil end
H.page({ id = "Log", build = function(p) H.text(p.wide, "body", { Name = "Lines", Text = "lines" }) end })
w.step(1)
T.check("healthy", open() == nil and w.at(STAGE .. "Pages").Position.Y.Offset == 0, open())
C.setRunning(true)
C.stats.errors += 1
C.log("merchants error: boom")
w.step(1)
T.check("an error is seen at once", open() == "1 error in the last 10 minutes" and w.at(DOT).BackgroundColor3 == H.colors.warn and (pill() == "1 error in the last 10 minutes" or pill() == "1 problem") and w.at(STAGE .. "Pages").Position.Y.Offset == 48, open())
T.check("the pages can read it", H.troubles()[1][1] == open() and H.troubles()[1][2] == "Log" and w.text(ALERT .. "/Page") == "Log")
w.click(ALERT)
T.check("a click opens the log", w.at(PAGES .. "Log").Visible == true)
w.step(1)
T.check("no word for the page that is open", w.text(ALERT .. "/Page") == "")
w.step(588)
C.stats.errors += 2
w.step(1)
T.check("errors add up", open() == "3 errors in the last 10 minutes", open())
w.step(15)
T.check("old errors are dropped", open() == "2 errors in the last 10 minutes", open())
w.step(600)
T.check("over after 10 quiet minutes", open() == nil and w.at(DOT).BackgroundColor3 == H.colors.good and w.at(STAGE .. "Pages").Position.Y.Offset == 0, open())
L.UI_PARTS.castle = "castle runs"
C.part("50_castle", function() error("boom") end)
w.step(1)
T.check("a section that is off", open() == "Castle runs could not start" and H.offNames()[1] == "castle runs", open())
C.part("55_pets", function() error("boom") end) -- without a name for the player: the name of the file
w.step(1)
T.check("two sections", open() == "Castle runs and pets could not start", open())
C.part("60_garden", function() error("boom") end)
C.stats.errors += 1
w.step(1)
T.check("two lines", open() == "3 parts of the farm could not start\n1 error in the last 10 minutes" and w.at(ALERT).Size.Y.Offset == 54, open())
w.step(610)
T.check("a dead section stays on screen", open() == "3 parts of the farm could not start" and w.at(ALERT).Size.Y.Offset == 36, open())
w.click(HEAD .. "/Collapse")
w.step(1)
T.check("the small bar shows it too", w.at("Panel/Mini/Dot").BackgroundColor3 == H.colors.warn and w.text("Panel/Mini/State") == "3 parts of the farm could not start")
C.stats.errors += 1
w.step(1)
T.check("a new problem is a message while the panel is small", toasts() == "1 error in the last 10 minutes", toasts())
w.click("Panel/Mini/Expand")
table.clear(C.off)
C.stats.errors = 0
w.step(8)
T.check("healthy again", open() == nil, open())

-- Anti AFK
C.CFG.AntiAfk = true
C.setRunning(true)
w.step(1)
local taps = nil
for _, r in C.rows do
	if r.label == "Anti AFK" then taps = r end
end
local function afk() return w.text(FOOT .. "Afk") end
local realTaps = taps.fn
taps.fn = function() return "60 of 60 key taps arrived, 28 min on this server" end
w.step(1)
T.check("Anti AFK beside the button", afk() == "Anti AFK works" and open() == nil, afk())
taps.fn = function() return "0 of 5 key taps arrived, 4 min on this server" end
w.step(1)
T.check("Anti AFK that does nothing", afk() == "Anti AFK fails" and open() == "Anti AFK fails, the game does not see the key taps", open())
T.check("a text too long for the title bar is counted", pill() == "1 problem", pill())
taps.fn = function() return "0 of 0 key taps arrived, 1 min on this server" end
w.step(1)
T.check("Anti AFK before the first taps", afk() == "Anti AFK on" and open() == nil)
C.setRunning(false)
T.check("Anti AFK goes on after a stop", afk() == (C.afkTaps() and "Anti AFK on" or "Anti AFK paused"), afk())
local realGate = C.afkTaps
C.afkTaps = function() return false end
w.step(1)
T.check("Anti AFK rests when nothing is pressed", afk() == "Anti AFK paused", afk())
C.afkTaps = realGate
C.CFG.AntiAfk = false
w.step(1)
T.check("Anti AFK off", afk() == "Anti AFK off")
taps.fn = realTaps

-- a job that never comes back
C.setRunning(true)
local hang = true
C.job("hang", 0, function() while hang do Farm.phase = "waiting for a door" C.waitFor(function() return not hang end, 60) end return true end)
w.step(600)
T.check("a long job is fine", open() == nil, open())
w.step(320)
T.check("a stuck job is not", open() ~= nil and string.find(open(), "^Stuck for 15m") ~= nil, open())
hang = false
w.step(3)
T.check("it goes on", open() == nil, open())

-- the script stops itself: the reason stays until packets go out again
Farm.running = false
Farm.phase = "stopped: the game can no longer send, please rejoin"
w.step(1)
T.check("the reason is shown", H.now() == "Stopped by itself" and open() == "The game can no longer send, please rejoin", open())
w.click(HEAD .. "/Collapse")
T.check("on the small bar as well", w.text("Panel/Mini/State") == "The game can no longer send, please rejoin", w.text("Panel/Mini/State"))
w.click("Panel/Mini/Start")
w.click("Panel/Mini/Expand")
w.step(2)
T.check("START does not hide it", Farm.running == true and open() == "The game can no longer send, please rejoin", open())
C.stats.sent.Click = (C.stats.sent.Click or 0) + 1
w.step(1)
T.check("gone once packets go out", open() == nil, open())
C.setRunning(false)
T.check("a stop by the script is not one by the player", pill() == "Stopped", pill())
C.stats.errors = 0
-- the same inside a job that does not stop at once and writes what it does: 99_main puts the reason back
local boom = true
C.job("broken", -1, function()
	if not boom then return false end
	boom = false
	Farm.running = false
	Farm.phase = "stopped: the game can no longer send, please rejoin"
	Farm.halt = Farm.phase
	Farm.phase = "standing at the button"
	return true
end)
C.setRunning(true)
w.step(3)
T.check("a stop inside a job keeps its reason", Farm.running == false and H.now() == "Stopped by itself" and string.find(open() or "", "The game can no longer send, please rejoin", 1, true) == 1, H.now() .. " | " .. tostring(open()))
C.setRunning(true)
C.stats.sent.Click = (C.stats.sent.Click or 0) + 1
w.step(1)
C.setRunning(false)
C.stats.errors = 0
w.step(1)

-- a pause is not a stop: the title bar says how long it takes. Ctx.resting comes from 99_main
local resting, phase = C.resting, Farm.phase
C.setRunning(true)
C.setRunning(false)
C.resting = function() return "Paused, 14m55s left" end
Farm.phase = "paused, goes on in 14m55s"
H.refresh()
T.check("pause in the title bar", pill() == "Paused, 14m55s left" and w.text(FOOT .. "Start") == "START" and w.at(HEAD .. "/Status/Dot").BackgroundColor3 == H.colors.accent, pill())
T.check("pause for the pages", H.now() == "Paused, goes on in 14m55s", H.now())
C.resting = resting
Farm.phase = phase
w.click(FOOT .. "Start")
T.check("START ends the pause", Farm.running == true and string.find(pill(), "^Running") ~= nil, pill())
C.resting = function() return "Waiting, 10s left" end
H.refresh()
T.check("waiting for the player in the title bar", pill() == "Waiting, 10s left", pill())
C.resting = resting
C.setRunning(false)
w.step(1)
T.check("and stopped again", pill() == "Stopped", pill())
w.step(1)

-- drag ----------------------------------------------------------------------------------------
local UIS = C.UserInputService
local function input(kind, x, y, key)
	return { UserInputType = Enum.UserInputType[kind], KeyCode = key and Enum.KeyCode[key] or Enum.KeyCode.A, Position = Vector3.new(x or 0, y or 0, 0) }
end
local function where() local p = w.at("Panel").Position return p.X.Offset .. "," .. p.Y.Offset end
local function size() local p = w.at("Panel").Size return p.X.Offset .. "x" .. p.Y.Offset end
local function drag(part, x0, y0, x1, y1)
	w.at(part).InputBegan:Fire(input("MouseButton1", x0, y0))
	UIS.InputChanged:Fire(input("MouseMovement", x1, y1))
	UIS.InputEnded:Fire(input("MouseButton1", x1, y1))
end
local start = where()
T.check("default size", size() == "780x520", size())
UIS.InputChanged:Fire(input("MouseMovement", 500, 500))
T.check("no drag without a press", where() == start)
drag(HEAD, 100, 30, 101, 31)
T.check("a click is no drag", where() == start and saved(w).Ui.x == nil)
local sx, sy = w.at("Panel").Position.X.Offset, w.at("Panel").Position.Y.Offset
w.at(HEAD).InputBegan:Fire(input("MouseButton1", 100, 30))
UIS.InputChanged:Fire(input("MouseMovement", 110, 50))
T.check("drag", where() == (sx + 10) .. "," .. (sy + 20), where())
UIS.InputChanged:Fire(input("MouseMovement", 5000, -900))
T.check("drag stays on screen", where() == (1280 - 780) .. ",0", where())
UIS.InputEnded:Fire(input("MouseButton1", 300, 50))
UIS.InputChanged:Fire(input("MouseMovement", 100, 30))
T.check("drag ends and is saved", where() == (1280 - 780) .. ",0" and saved(w).Ui.x == 1280 - 780 and saved(w).Ui.y == 0, where())
local finger, thumb = input("Touch", 1000, 20), input("Touch", 50, 600)
w.at(HEAD).InputBegan:Fire(finger)
UIS.InputChanged:Fire(thumb)
finger.Position = Vector3.new(540, 40, 0)
UIS.InputChanged:Fire(finger)
T.check("touch drag ignores the other finger", where() == "40,20", where())
UIS.InputEnded:Fire(finger)

-- resize ----------------------------------------------------------------------------------------
drag(FULL .. "Grip", 800, 540, 900, 590)
T.check("grip resizes, the corner stays", size() == "880x570" and where() == "40,20" and saved(w).Ui.w == 880 and saved(w).Ui.h == 570, size())
drag(FULL .. "Grip", 900, 590, 100, 0)
T.check("smallest size keeps the sidebar, one column", size() == "520x360" and w.at(HEAD .. "/Menu").Visible == false and w.at(FULL .. "Side").Position.X.Offset == 0, size())
w.click(NAV .. A)
T.check("the cards stand in one column", w.at(rows(A, "Left", "Snow packs") .. "PackB") ~= nil and w.at(PAGES .. A .. "/Scroll/Content/Columns/Right").Visible == false)
drag(FULL .. "Grip", 100, 100, 4000, 4000)
T.check("resize ends at the screen", size() == "1240x700", size())
T.check("and in two again", w.at(rows(A, "Right", "Snow packs") .. "PackB") ~= nil)
drag(FULL .. "Grip", 1200, 700, 1200 - 460, 700 - 180)
T.check("back to the usual size", size() == "780x520", size())

-- small bar -------------------------------------------------------------------------------------
w.click(HEAD .. "/Collapse")
T.check("collapsed", w.at("Panel/Full").Visible == false and w.at("Panel/Mini").Visible == true and size() == "420x56" and saved(w).Ui.mini == true, size())
C.goal = function() return "Zone 8 at 1e111 cash" end
w.step(1)
T.check("small bar texts", w.text("Panel/Mini/Goal") == "Zone 8 at 1e111 cash" and w.text("Panel/Mini/Start") == "START", w.text("Panel/Mini/Goal"))
w.click("Panel/Mini/Start")
T.check("start from the small bar", Farm.running == true and w.text("Panel/Mini/Start") == "STOP")
C.brain = { refresh = function() return { goal = { label = "Rebirth 5", key = "cash", have = 210, req = 355, eta = 600 } } end }
w.step(1)
T.check("small bar goal with time", w.text("Panel/Mini/Goal") == "Rebirth 5 in 10m00s", w.text("Panel/Mini/Goal"))
C.goal = function() error("no goal") end
C.brain = nil
w.step(1)
T.check("goal that errors", w.text("Panel/Mini/Goal") == "No goal yet" and logged(w, "goal error") == 1, w.text("Panel/Mini/Goal"))
C.goal = nil
C.setRunning(false)
C.stats.errors = 0
w.step(1)
quiet("small bar")
drag("Panel/Mini", 100, 20, 500, 80)
T.check("small bar snaps to the edge", where() == "440,8" and saved(w).Ui.mx == 440 and saved(w).Ui.my == 8, where())
drag("Panel/Mini", 100, 20, 900, 400)
T.check("small bar snaps to the right", where() == (1280 - 428) .. ",388", where())
w.click("Panel/Mini/Expand")
T.check("expanded where the panel was", w.at("Panel/Full").Visible == true and size() == "780x520" and where() == "40,20" and saved(w).Ui.mini == false, where())

-- a part that makes room for a window of the game -------------------------------------------------
H.small(true)
T.check("a part can shrink the panel", w.at("Panel/Mini").Visible == true)
C.saveSettings()
T.check("the file says that it was not the player", saved(w).Ui.mini == true and saved(w).Ui.forced == true)
H.small(false)
T.check("and give it back", w.at("Panel/Full").Visible == true and C.CFG.Ui.forced == nil)
w.click(HEAD .. "/Collapse")
H.small(true)
H.small(false)
T.check("a panel the player made small stays small", w.at("Panel/Mini").Visible == true)
w.click("Panel/Mini/Expand")

-- hide key ---------------------------------------------------------------------------------------
local function key(name, processed) UIS.InputBegan:Fire(input("Keyboard", 0, 0, name), processed == true) end
key("RightControl", true)
T.check("key used by a text box is ignored", w.at("Panel").Visible == true)
key("RightControl")
T.check("hidden", w.at("Panel").Visible == false and w.at("Round").Visible == false)
C.setRunning(true)
n.zone = 12
w.step(0.6)
T.check("messages still come", toasts() == "Zone 12 reached", toasts())
w.step(6)
quiet("hidden panel")
C.setRunning(false)
T.check("stop while hidden", Farm.running == false)
key("RightControl")
T.check("shown and up to date", w.at("Panel").Visible == true and w.text(FOOT .. "Start") == "START")
C.set("HubKey", "K")
key("RightControl")
T.check("the old key does nothing after a change", w.at("Panel").Visible == true)
w.click(HEAD .. "/Hide")
T.check("the close button hides and says how to get back", w.at("Panel").Visible == false and toasts() == "Press K to open the panel again", toasts())
H.open(A)
T.check("opening a page brings the window back", w.at("Panel").Visible == true)
key("K")
key("K")
T.check("the new key works", w.at("Panel").Visible == true)

-- size and see-through from the settings
C.set("HubScale", 120)
C.set("HubAlpha", 40)
w.step(1)
T.check("scale and see-through", zoomOf(w.at("Panel")) == 1.2 and w.at("Panel").BackgroundTransparency == 0.4)
C.set("HubScale", 100)
C.set("HubAlpha", 0)
w.step(1)

-- Walk mode: stopping also cancels the walk
local walked = 0
C.CFG.Move = "Walk"
local realMove = w.hum._p.MoveTo
w.hum._p.MoveTo = function(...) walked += 1 return realMove(...) end
C.setRunning(true)
C.setRunning(false)
w.step(1)
T.check("walk cancelled", walked == 1, walked)

-- destroy ------------------------------------------------------------------------------------------
Farm.stop()
T.check("destroyed", w.at("Panel") == nil and Farm.alive == false)
w.step(2)
C.setRunning(true)
C.setRunning(false)
H.open(A)
key("K")
T.check("calls after destroy are harmless", w.at("Panel") == nil and w.lastError == nil and C.stats.errors == 0, w.lastError)
C.uiDestroy()

-- first place on the screen: beside what the game shows all the time -----------------------------------------
-- a common HUD, GAME.hud: path below PlayerGui, centre x, centre y, width, height as shares of the screen, weight
local HUD = { { "Main/Gems", 0.077, 0.46, 0.145, 0.05, 50 }, { "Main/Cash", 0.085, 0.53, 0.163, 0.057, 50 }, { "Main/Level", 0.085, 0.599, 0.163, 0.045, 50 }, { "Main/Boosts", 0.12, 0.9, 0.229, 0.089, 50 }, { "Main/Bottom", 0.5, 0.945, 0.3, 0.08, 50 },
	{ "Main/Event", 0.915, 0.49, 0.143, 0.09, 50 }, { "Main/Auto", 0.918, 0.56, 0.127, 0.04, 50 }, { "Main/PopUp", 0.5, 0.85, 0.382, 0.091, 1 } }
local function covers(world, h) -- does the panel lie over this one, by more than a hair
	local p, vw, vh = world.at("Panel"), world.workspace.CurrentCamera.ViewportSize.X, world.workspace.CurrentCamera.ViewportSize.Y
	local s = zoomOf(p)
	local x, y = p.Position.X.Offset, p.Position.Y.Offset
	return x + 4 < (h[2] + h[4] / 2) * vw and x + p.Size.X.Offset * s - 4 > (h[2] - h[4] / 2) * vw and y + 4 < (h[3] + h[5] / 2) * vh and y + p.Size.Y.Offset * s - 4 > (h[3] - h[5] / 2) * vh
end
w = world()
w.Ctx.GAME.hud = HUD
for _, v in { { 1920, 1022 }, { 1280, 662 }, { 1366, 710 }, { 1600, 842 }, { 2560, 1382 } } do
	w.view(v[1], v[2])
	w.step(1)
	local p = w.at("Panel")
	local s = zoomOf(p)
	local x, y = p.Position.X.Offset, p.Position.Y.Offset
	local hit = "nothing"
	for _, h in HUD do
		if h[6] >= 50 and covers(w, h) then hit = h[1] end
	end
	T.check(("clear of the HUD at %dx%d"):format(v[1], v[2]), hit == "nothing" and x >= 8 and y >= 8 and x + p.Size.X.Offset * s <= v[1] - 8 and y + p.Size.Y.Offset * s <= v[2] - 8, hit .. " at " .. where())
end
local gui = w.inst("ScreenGui", "Main", w.Ctx.LocalPlayer.PlayerGui) -- the live frame wins over the shares of the dump
w.inst("Frame", "Bottom", gui, { Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(700, 500) })
w.view(1920, 1024)
w.step(1)
T.check("live HUD frames are avoided", w.at("Panel").Position.X.Offset >= 700 or w.at("Panel").Position.Y.Offset >= 500, where())
w.Farm.stop()
-- without a list the frames on the screen are measured, also those that come after the script
w = world()
w.view(1280, 662)
w.step(1)
T.check("an empty screen: top left", where() == "8,8", where())
gui = w.inst("ScreenGui", "Hud", w.Ctx.LocalPlayer.PlayerGui)
local whole = w.inst("Frame", "Whole", gui, { Size = UDim2.fromScale(1, 1) }) -- only a container
w.inst("Frame", "Coins", whole, { Position = UDim2.fromOffset(0, 200), Size = UDim2.fromOffset(200, 60) })
w.inst("Frame", "Hidden", whole, { Position = UDim2.fromOffset(300, 0), Size = UDim2.fromOffset(200, 200), Visible = false })
w.inst("ScreenGui", "Closed", w.Ctx.LocalPlayer.PlayerGui, { Enabled = false })
w.inst("Frame", "Shop", w.Ctx.LocalPlayer.PlayerGui.Closed, { Position = UDim2.fromOffset(600, 100), Size = UDim2.fromOffset(300, 200) })
w.step(3)
T.check("the panel moves aside once", where() == "200,8", where())
w.inst("Frame", "Late", whole, { Position = UDim2.fromOffset(500, 300), Size = UDim2.fromOffset(100, 60) })
w.step(60)
T.check("not for a window that is opened later", (function() local at = where() w.inst("Frame", "Later", whole, { Position = UDim2.fromOffset(300, 100), Size = UDim2.fromOffset(100, 60) }) w.step(60) return where() == at end)(), where())
w.Farm.stop()

-- the sidebar shows the open tab, wherever it is ----
local filled = {}
for _, id in { "Refined", "Classic" } do
	w = T.world({ files = { [SETTINGS] = w.Ctx.HttpService:JSONEncode({ HubStyle = id }) } }) -- with every section of the farm, and something in every tab
	for _, g in w.Logic.TABS do for i = 2, #g do w.Ctx.option({ tab = g[i][1], section = "Test", kind = "toggle", key = "Fill" .. g[i][1], default = false, title = "Something" }) end end
	w.view(1280, 662)
	w.step(1)
	T.check("the look " .. id, w.Ctx.Hub.look.id == id)
	local nav = w.at(FULL .. "Side/Nav")
	local function inSight(tab)
		local x = w.at(NAV .. tab)
		local y, high = x.Position.Y.Offset - nav.CanvasPosition.Y, nav.Size.Y.Offset + w.at("Panel").Size.Y.Offset - w.at(FULL .. "Header").Size.Y.Offset
		return x.Visible and y >= 0 and y + x.Size.Y.Offset <= high, ("%s at %d of %d"):format(tab, y, high)
	end
	table.clear(filled)
	for _, g in w.Logic.TABS do for i = 2, #g do if w.Ctx.Hub.filled(g[i][1]) then table.insert(filled, g[i][1]) end end end
	T.check("every tab has something", #filled >= 13, #filled)
	for i = 1, #filled do -- from the end to the start and back
		local tab = filled[i % 2 == 1 and #filled - i // 2 or i // 2]
		w.Ctx.Hub.open(tab)
		w.step(0.5)
		T.check(id .. ": the open tab is in sight: " .. tab, inSight(tab))
	end
	w.Ctx.Hub.open(filled[1])
	w.Ctx.Hub.open(filled[#filled - 1])
	w.step(0.5)
	w.view(812, 317)
	w.step(1)
	T.check(id .. ": also after the window got lower", inSight(filled[#filled - 1]))
	w.Farm.stop()
end

-- a low, wide window (a phone held sideways): START/STOP is in the title bar, the tabs get its room ------
w = world()
w.view(1280, 662)
w.step(1)
T.check("normal window: the button is below the tabs", w.at(HEAD .. "/Start").Visible == false and w.at(FULL .. "Side/Foot/Start").Visible == true)
w.view(812, 317)
w.step(1)
T.check("low window: the button is in the title bar", w.at(HEAD .. "/Start").Visible == true and w.at(FULL .. "Side/Foot/Start").Visible == false and w.at(HEAD .. "/Menu").Visible == false, size())
w.click(HEAD .. "/Start")
T.check("low window: it starts", w.Farm.running == true and w.text(HEAD .. "/Start") == "STOP")
w.click(HEAD .. "/Start")
T.check("low window: it stops", w.Farm.running == false)
w.view(1280, 662)
w.step(1)
T.check("and back again", w.at(HEAD .. "/Start").Visible == false and w.at(FULL .. "Side/Foot/Start").Visible == true)
w.Farm.stop()

-- phone ------------------------------------------------------------------------------------------------
w = T.world({ prefix = 'game:GetService("UserInputService").TouchEnabled = true\n' }) -- with every section of the farm, and something in every tab
for _, g in w.Logic.TABS do for i = 2, #g do w.Ctx.option({ tab = g[i][1], section = "Test", kind = "toggle", key = "Fill" .. g[i][1], default = false, title = "Something" }) end end
w.view(375, 754)
w.step(1)
T.check("phone layout", size() == "359x738" and w.at(HEAD .. "/Start").Visible == true and w.at(HEAD .. "/Menu").Visible == true and w.at(HEAD .. "/Brand").Visible == false and w.at(FULL .. "Grip").Visible == false, size())
T.check("the menu waits outside", w.at(FULL .. "Side").Position.X.Offset < -200 and w.at(FULL .. "Side/Search/Field") ~= nil and w.at(FULL .. "Shade").Visible == false)
w.click(HEAD .. "/Menu")
T.check("menu slides in", w.at(FULL .. "Side").Position.X.Offset == 0 and w.at(FULL .. "Shade").Visible == true)
w.click(NAV .. filled[2])
T.check("a tab closes it", w.at(FULL .. "Side").Position.X.Offset < -200 and w.at(PAGES .. filled[2]).Visible == true)
w.click(HEAD .. "/Menu")
w.click(FULL .. "Shade")
T.check("so does a tap beside it", w.at(FULL .. "Side").Position.X.Offset < -200)
w.click(HEAD .. "/Start")
T.check("START in the title bar", w.Farm.running == true and w.text(HEAD .. "/Start") == "STOP")
w.click(HEAD .. "/Start")
for _, group in w.Logic.TABS do
	for i = 2, #group do
		if w.Ctx.Hub.filled(group[i][1]) then
			w.Ctx.Hub.open(group[i][1])
			w.step(0.6)
			T.check("page " .. group[i][1] .. " of the farm opens", w.at(PAGES .. group[i][1]) ~= nil and w.at(PAGES .. group[i][1]).Visible == true)
		else
			print("note: nothing in the tab " .. group[i][1])
		end
	end
end
T.check("without an error", logged(w, "error") == 0 and w.lastError == nil, w.lastError)
local small, buttons = {}, 0
local function touchSizes(x)
	if not x:IsA("GuiObject") then return end
	if x.Visible == false and x.Parent.Name ~= "Pages" then return end
	if x.ClassName == "TextButton" then
		local z, up = x.Size, x.Parent
		local h = z.Y.Offset + z.Y.Scale * (up.Size and up.Size.Y.Offset or 0)
		buttons += 1
		if h < 36 and x.AutomaticSize ~= Enum.AutomaticSize.Y and x.Name ~= "Status" then table.insert(small, x:GetFullName() .. " " .. h) end
	end
	for _, c in x:GetChildren() do touchSizes(c) end
end
touchSizes(w.at("Panel"))
T.check("buttons are 36 px or higher", #small == 0 and buttons > 30, #small .. " of " .. buttons .. ": " .. table.concat(small, ", ", 1, math.min(#small, 6)))
w.click(HEAD .. "/Hide")
T.check("a round button brings the hidden panel back", w.at("Panel").Visible == false and w.at("Round").Visible == true)
w.click("Round")
T.check("back", w.at("Panel").Visible == true and w.at("Round").Visible == false)
w.click(HEAD .. "/Collapse")
T.check("phone bar", size() == "359x64", size())
w.Farm.stop()

-- saved place, size, page and collapsed state come back ---------------------------------------------------
local function load(ui, more)
	local all = more or {}
	all.Ui = ui
	return world({ files = { [SETTINGS] = w.Ctx.HttpService:JSONEncode(all) } })
end
w = load({ v = 2, x = 100, y = 50, w = 840, h = 420, page = FIRST, mini = false })
T.check("state restored", where() == "100,50" and size() == "840x420" and w.at(PAGES .. FIRST).Visible == true, where() .. " " .. size())
w.Farm.stop()
w = load({ v = 2, x = 100, y = 50, mx = 8, my = 300, mini = true })
T.check("small bar restored", where() == "8,300" and size() == "420x56" and w.at("Panel/Full").Visible == false, where())
w.Farm.stop()
w = load({ x = 5, y = 6, w = 584, h = 400, mx = 7, my = 8, page = "Settings", mini = false })
T.check("place and page of the old panel are dropped", size() == "780x520" and where() ~= "5,6" and w.at(PAGES .. FIRST).Visible == true and w.Ctx.CFG.Ui.v == 2 and w.Ctx.CFG.Ui.mx == nil, where() .. " " .. size())
w.Farm.stop()
w = load({ v = 2, x = 9000, y = 9000, w = "wide", h = -5, page = 7, mini = "no" })
T.check("odd saved values", where() == (1280 - 780) .. "," .. (720 - 360) and size() == "780x360" and w.at(PAGES .. FIRST).Visible == true and logged(w, "error") == 0, where() .. " " .. size())
w.Farm.stop()
w = load("text", { HubKey = 5, HubScale = "big", HubAlpha = {}, HubTheme = 3, HubNotifyOff = "x", HubStartMini = "yes" })
w.step(1)
T.check("saved values of another type", w.at(PAGES .. FIRST).Visible == true and logged(w, "error") == 0 and w.lastError == nil, w.lastError)
w.Farm.stop()
w = load({ v = 2, mini = true, forced = true })
T.check("small only for a game window: whole again at the next start", w.at("Panel/Full").Visible == true and w.Ctx.CFG.Ui.mini == false)
w.Farm.stop()
w = load(nil, { HubStartMini = true })
T.check("starts as a small bar", size() == "420x56" and w.at("Panel/Mini").Visible == true, size())
w.Farm.stop()

-- load variants --------------------------------------------------------------------------------------
w = world({ prefix = 'do local old = Instance.new("ScreenGui") old.Name = "ScriptFarmPanel" old:SetAttribute("Marker", true) old.Parent = gethui() end\n' })
T.check("old panel replaced", #w.Ctx.LocalPlayer.PlayerGui:GetChildren() == 1 and w.at("Panel").Parent:GetAttribute("Marker") == nil)
w.Farm.stop()
w = world({ env = { gethui = false } })
T.check("without gethui: CoreGui", w.at("Panel") ~= nil and w.at("Panel").Parent.Parent == w.service("CoreGui") and w.lastError == nil)
w.Farm.stop()
w = world({ env = { gethui = false }, prefix = [[do local real = game
	game = setmetatable({ GetService = function(_, n) if n == "CoreGui" then error("no access") end return real:GetService(n) end }, { __index = function(_, k) return real[k] end }) end
]] })
T.check("without both: PlayerGui", w.at("Panel") ~= nil and w.at("Panel").Parent.Parent == w.Ctx.LocalPlayer.PlayerGui and w.lastError == nil)
w.Farm.stop()
w = world({ prefix = 'Instance = { new = function() error("no ui here") end }\n' })
w.start()
T.check("farm works without a panel", w.Farm.running == true and logged(w, "panel error") == 1 and logged(w, "loaded v") == 1, logged(w, "panel error"))
w.step(3)
T.check("and nothing complains later", logged(w, "error") == 1 and w.at("Panel") == nil, logged(w, "error"))
w.Farm.stop()
w = world({ parts = { "97_ui.luau" } })
w.start()
T.check("farm works without the library", w.Farm.running == true and logged(w, "panel error") == 1, logged(w, "panel error"))
w.Farm.stop()
-- live: the drawing thread lost the right to create instances and the page stayed half drawn
local LOSE = [[
local id, real, made = 8, Instance.new, 0
Instance = { new = function(c, p)
	made += 1
	if genv0.loseAt and made >= genv0.loseAt then id = 2 genv0.loseAt = nil end
	if id < 8 then error("The current thread cannot access 'Instance' (lacking capability Plugin)") end
	return real(c, p)
end }
genv0.lose = function(after) if after then genv0.loseAt = made + after else id = 2 end end
]]
for _, case in { { "before", nil }, { "in the middle of a page", 9 }, { "inside a row", 40 } } do
	w = world({ prefix = "local genv0 = getgenv()\n" .. LOSE .. "setthreadidentity = function(n) id = n end\n" })
	for _, tab in { A, B } do
		for i = 1, 3 do w.Ctx.option({ tab = tab, section = "Card", kind = "toggle", key = tab .. i, default = true, title = "Switch " .. i, hint = "Words" }) end
	end
	w.start()
	w.step(1)
	w.genv.lose(case[2])
	for _, name in { A, B } do
		w.click(NAV .. name)
		w.step(1)
		local n = 0
		for _, c in w.at(STAGE .. "Pages"):GetChildren() do n += c.Name == name and 1 or 0 end
		T.check("rights lost " .. case[1] .. ": page " .. name .. " is there once and whole", n == 1 and w.at(PAGES .. name).Visible == true and w.at(rows(name, "Left", "Card") .. name .. "3/Right/Switch/Knob") ~= nil, n)
	end
	T.check("rights lost " .. case[1] .. ": nothing in the log", logged(w, "lacking capability") == 0, logged(w, "lacking capability"))
	w.Farm.stop()
end

-- live: placing the cards of a page lost the right twice in a row, the page stayed as it was and the log got a line
do
	local r = world({ prefix = "setthreadidentity = function() end\n" })
	r.start()
	r.step(1)
	local function failing(times)
		local n = 0
		return function(x)
			n += 1
			if n <= times then error("The current thread cannot access 'Instance' (lacking capability Plugin)") end
			return x
		end, function() return n end
	end
	local fn, calls = failing(5)
	r.Ctx.Hub.guard("panel page", fn, 7)
	r.step(3)
	T.check("rights lost again and again: the page step comes back later", calls() == 6 and logged(r, "panel page error") == 0, calls() .. " " .. logged(r, "panel page error"))
	fn, calls = failing(100)
	r.Ctx.Hub.guard("panel page", fn, 7)
	r.step(20)
	T.check("rights never back: a few tries and one line", calls() == 12 and logged(r, "panel page error") == 1, calls() .. " " .. logged(r, "panel page error"))
	fn, calls = failing(1)
	T.check("one loss: the result comes at once", r.Ctx.Hub.guard("anything", fn, 7) == 7 and calls() == 2)
	fn, calls = failing(100)
	r.Ctx.Hub.guard("button X", fn, 7)
	r.step(5)
	T.check("a button is not pressed again later", calls() == 2 and logged(r, "button X error") == 1, calls())
	r.Farm.stop()
end

w = world({ files = { [SETTINGS] = '{"AutoStart":true}' } })
T.check("starts by itself", w.Farm.running == true and w.lastError == nil and logged(w, "error") == 0)
w.step(2)
T.check("still fine", logged(w, "error") == 0 and w.lastError == nil)
w.Farm.stop()

-- Farm.stop() runs functions of the game (its "stop listening") right before the panel goes. They may cost this thread its rights
do
	local r = world({ prefix = [[
local id, genv0, I = 8, getgenv(), getmetatable(workspace)
local destroy = I.Destroy
function I:Destroy()
	if id < 8 then error("The current thread cannot access 'Instance' (lacking capability Plugin)") end
	return destroy(self)
end
genv0.lose = function() id = 2 end
setthreadidentity = function(n) id = n end
]] })
	table.insert(r.Ctx.conns, { Disconnect = r.genv.lose })
	r.Farm.stop()
	T.check("rights lost while unloading: no dead panel stays", #r.Ctx.LocalPlayer.PlayerGui:GetChildren() == 0 and logged(r, "removing the panel") == 0)
end

-- a tab whose page fails is not built twice a second for good, and leaves nothing behind
do
	local r = world()
	local H2, tries, bad, piece = r.Ctx.Hub, 0, true, nil
	r.Ctx.option({ tab = A, section = "Card", kind = "toggle", key = "R1", default = true, title = "Switch" })
	H2.page({ id = D[1], build = function(p)
		tries += 1
		piece = H2.text(p.left, "body", { Name = "Piece", Text = "x" })
		if bad then error("gone after an update") end
		return {}
	end })
	local function lost() local x = r.at(STAGE .. "Lost") return x ~= nil and x.Visible end
	r.start()
	r.step(1)
	H2.open(A)
	r.step(1)
	r.click(NAV .. D[1])
	T.check("broken page: the last page is gone and a line says why", r.at(PAGES .. A).Visible == false and lost() and r.at(PAGES .. D[1]) == nil)
	r.step(120)
	T.check("broken page: 2 minutes, a few tries", tries >= 5 and tries <= 9, tries)
	T.check("broken page: one line in the log", logged(r, "gone after an update") == 1, logged(r, "gone after an update"))
	local old, was = piece, piece.TextColor3
	r.Ctx.set("HubTheme", "Forest")
	r.step(1)
	T.check("broken page: the panel lets go of what it removed", old.TextColor3 == was and H2.colors.text ~= was)
	local n = tries
	r.click(NAV .. D[1])
	r.step(1)
	T.check("broken page: a click tries again, once", tries == n + 1, tries - n)
	r.click(NAV .. A)
	T.check("broken page: the other tabs work", r.at(PAGES .. A).Visible == true and not lost())
	bad = false
	r.click(NAV .. D[1])
	T.check("broken page: fine again", r.at(PAGES .. D[1]).Visible == true and not lost() and r.at(PAGES .. A).Visible == false)
	r.Farm.stop()
end
-- only the open tab follows the mouse while the window gets another size, and only what can be seen fades to a new theme
do
	local r = world()
	local H2, L2, UIS2 = r.Ctx.Hub, r.Logic, r.Ctx.UserInputService
	for _, tab in { A, B, D[1] } do
		for i = 1, 4 do r.Ctx.option({ tab = tab, section = "Card " .. i, kind = "toggle", key = tab .. i, default = true, title = "Switch " .. i, hint = "Words" }) end
	end
	r.start()
	r.step(1)
	local themes = { "Forest", "Ocean" }
	local function fade() -- tweens of a new theme
		local before = r.genv.tweens
		r.Ctx.set("HubTheme", table.remove(themes))
		r.step(1)
		return r.genv.tweens - before
	end
	H2.open(A)
	r.step(1)
	local one = fade()
	for _, tab in { B, D[1], A } do H2.open(tab) r.step(1) end
	local all = fade()
	T.check("new theme: hidden tabs start no tweens", one > 20 and all == one, all .. " with three tabs built, " .. one .. " with one")
	T.check("new theme: they have the new colours", r.at(PAGES .. B .. "/Scroll/Content/Head/Title").TextColor3 == H2.colors.text and r.at(rows(D[1], "Left", "Card 1")).Parent.BackgroundColor3 == H2.colors.card)
	local function drag(dx) -- how many cards are measured while the corner moves
		local grip, plain, n = r.at("Panel/Full/Grip"), L2.hubCardHeight, 0
		L2.hubCardHeight = function(...) n += 1 return plain(...) end
		local input = { UserInputType = Enum.UserInputType.MouseButton1, Position = Vector3.new(900, 600, 0) }
		grip.InputBegan:Fire(input)
		for i = 1, 10 do UIS2.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = Vector3.new(900 + dx * i / 10, 600, 0) }) end
		UIS2.InputEnded:Fire(input)
		L2.hubCardHeight = plain
		return n
	end
	T.check("two columns before", r.at(PAGES .. B .. "/Scroll/Content/Columns/Right/Card 2") ~= nil)
	local n = drag(-240)
	T.check("new size: only the open tab is laid out", n > 0 and n <= 40, n)
	T.check("new size: the open tab is right", r.at(PAGES .. A .. "/Scroll/Content/Columns/Right").Visible == false and r.at(PAGES .. A .. "/Scroll/Content/Columns/Left/Card 2") ~= nil)
	H2.open(B)
	T.check("new size: another tab is right when it opens", r.at(PAGES .. B .. "/Scroll/Content/Columns/Right").Visible == false and r.at(PAGES .. B .. "/Scroll/Content/Columns/Left/Card 2") ~= nil)
	T.check("new size: no error", logged(r, "error") == 0 and r.lastError == nil, r.lastError)
	r.Farm.stop()
end

table.clear(C.off) -- the sections that failed on purpose
T.done("ui")
