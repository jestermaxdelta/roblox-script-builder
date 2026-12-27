-- The pages Home, Progress and Log (96_pages.luau) with the real library 95_hub.luau. The window around them is a stand-in: a plain ScreenGui
-- with the areas a page gets (wide, left, right, below), so this test does not need 97_ui.luau.
local T = require("../testlib").toy()
local roblox = require("@lune/roblox")
local UDim2, Enum = roblox.UDim2, roblox.Enum

local function window(w) -- win.open("Home"), win.paint(), win.narrow
	local H = w.Ctx.Hub
	H.screen = H.new("ScreenGui", { Name = "Stand", Enabled = true, Parent = w.player.PlayerGui })
	local win = { narrow = false, pages = {}, page = nil }
	function win.open(id)
		if not win.pages[id] then
			local f = H.box({ Name = id, Size = UDim2.fromScale(1, 1), Parent = H.screen }, { H.list(12) })
			local p = { narrow = function() return win.narrow end }
			for i, side in { "wide", "left", "right", "below" } do
				p[side] = H.box({ Name = side, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = f }, { H.list(12) })
			end
			win.pages[id] = H.pages[id].build(p)
		end
		win.page = id
		win.paint()
	end
	function win.paint() w.step(0.45) win.pages[win.page].paint() end -- the lists of the game part are kept for 0.4 s
	function win.step(seconds) for _ = 1, math.floor(seconds * 2 + 0.5) do w.step(0.5) win.pages[win.page].paint() end end
	return win
end
local function logged(w, part)
	local n = 0
	for _, l in w.Ctx.LOG do if string.find(l, part, 1, true) then n += 1 end end
	return n
end

-- pure code --------------------------------------------------------------------------------
local w = T.world({ name = "pages", parts = { "95_hub.luau", "96_pages.luau" }, set = { ["stats/cash"] = 1234567, ["stats/rebirths"] = 3 } })
local C, L, Farm, H = w.Ctx, w.Logic, w.Farm, w.Ctx.Hub
T.check("the part runs", C.off[1] == nil and H ~= nil, C.off[1])
for lg, want in { [math.log10(1.2345e17)] = "123Qa", [math.log10(1.2345e16)] = "12.3Qa", [math.log10(1.38e12)] = "1.38T", [207] = "1e207", [210.0913] = "1.23e210", [0] = "1", [math.log10(4.5)] = "4.5", [2.5] = "316", [-math.huge] = "0", [6] = "1M" } do
	T.check("amount " .. want, L.pageAmount(lg) == want, L.pageAmount(lg))
end
T.check("share of an exponent", math.abs(L.pageShare(103.5, 207) - 0.5) < 0.01 and math.abs(L.pageShare(5, 10, true) - 0.5) < 0.01)
T.check("plain share", math.abs(L.pageShare(math.log10(1.4e12), 13) - 0.14) < 0.01)
T.check("share is never full before it is met", L.pageShare(206.9999, 207) < 1 and L.pageShare(12.99999, 13) < 1 and L.pageShare(13, 13) == 1)
for name, v in { nothing = L.pageShare(nil, 5), infinite = L.pageShare(5, math.huge), zero = L.pageShare(-math.huge, 207), nan = L.pageShare(0 / 0, 5) } do T.check("share of " .. name, v == 0, v) end

T.check("a short time is shown at once", L.pageCalm({ { t = 0, eta = 600 } }, false))
T.check("a long time waits", not L.pageCalm({ { t = 0, eta = 7200 }, { t = 10, eta = 7190 } }, false) and L.pageCalm({ { t = 0, eta = 7200 }, { t = 25, eta = 7175 } }, false))
T.check("a time that falls apart is not shown", not L.pageCalm({ { t = 0, eta = 86400 }, { t = 30, eta = 40000 } }, true) and not L.pageCalm({ { t = 0, eta = 86400 * 40 } }, true) and not L.pageCalm({}, true))

local g = { label = "Rebirth 4", key = "cash", have = math.log10(1.38e12), req = 13, eta = 5400 }
local t = L.pageGoal(g, nil, true)
T.check("goal with a time", t.big == "1h30m" and t.under == "to go" and t.name == "Rebirth 4" and t.detail == "Cash 1.38T of 10T" and t.timed == true and t.share < 0.14, t.big .. "|" .. t.detail)
g.eta = math.huge
t = L.pageGoal(g, nil, true)
T.check("goal without growth", t.big == "13%" and t.under == "done" and not t.timed and t.detail == "Cash 1.38T of 10T, not growing right now", t.detail)
g.eta = nil
T.check("time not known yet", L.pageGoal(g, nil, true).detail == "Cash 1.38T of 10T, time not known yet" and L.pageGoal(g, nil, false).detail == "Cash 1.38T of 10T")
g.eta = 115200
t = L.pageGoal(g, nil, true, false)
T.check("a wild time is not shown", t.big == "13%" and t.detail == "Cash 1.38T of 10T, getting faster", t.detail)
g.key = nil
T.check("an amount without a name", L.pageGoal(g, nil, false).detail == "1.38T of 10T", L.pageGoal(g, nil, false).detail)
t = L.pageGoal({ label = "Rebirth 4", note = "ready" }, nil, true)
T.check("goal ready", t.big == "Ready" and t.share == 1)
t = L.pageGoal({ label = "Rebirth 4", note = "needs the red key" }, nil, true)
T.check("one thing missing is not ready", t.big == "Waiting" and t.detail == "Needs the red key" and t.share < 1)
t = L.pageGoal({ label = "Zone 13", key = "cash", have = 232, req = 240, eta = 9e5, wall = { key = "gems", have = 9, req = 13 } }, nil, true)
T.check("a wall names what comes first", t.big == "96%" and t.detail == "Cash 1e232 of 1e240. Gems first, 1B of 10T", t.detail)
T.check("goal text only", L.pageGoal(nil, "everything done", true).name == "Everything done" and L.pageGoal(nil, nil, true).name == "No goal yet" and L.pageGoal(nil, nil, false).detail == "Press START and the farm picks one")
T.check("a goal without an amount", L.pageGoal({ label = "Boss" }, nil, true).big == "Running")

local bars = L.pageChart({ false, false, 100, 101, 102 })
T.check("chart", bars[1] == 0 and bars[3] > 0.1 and bars[4] > bars[3] and bars[5] == 1)
bars = L.pageChart({ 200, 200, 200 })
T.check("a flat line sits in the middle", math.abs(bars[1] - 0.56) < 0.03, bars[1])
local climb = {}
for i = 1, 40 do climb[i] = 280 + i * 0.3 end
climb[10], climb[20] = 13, 40
bars = L.pageChart(climb)
T.check("resets are notches", bars[10] < 0.13 and bars[20] < 0.13 and bars[1] < 0.2 and bars[40] == 1 and bars[30] > bars[25], bars[1])
local rec = { step = 10 }
for i = 0, 1000 do L.pageRecord(rec, i * 5, i, 60) end
T.check("the long chart keeps the whole session", #rec >= 29 and #rec < 60 and rec.step * #rec > 4000 and rec.step * #rec < 5700 and rec[1] < 60 and rec[#rec] > 960, #rec .. " x " .. rec.step)

T.check("log line", select(3, L.pageLogLine("04:30:32 rebirth 3 done")) == "milestone" and select(3, L.pageLogLine("04:30:32 shop error: x")) == "problem"
	and select(3, L.pageLogLine("04:30:32 loaded v1.0.0: Cash 5")) == "quiet" and select(3, L.pageLogLine("04:30:32 started")) == "info" and L.pageLogLine("no time") == "")
T.check("a problem with a rebirth is a problem", select(3, L.pageLogLine("04:30:32 rebirth changed nothing, next try in 30s")) == "problem")
for _, line in { "the server does not answer, please rejoin", "the game holds your character in place", "the farm finds nothing to do", "nothing has grown for a while", "the settings file was damaged, its copy is used" } do
	T.check("a problem: " .. line, select(3, L.pageLogLine("04:30:32 " .. line)) == "problem")
end
T.check("a line that came more than once", select(2, L.pageLogLine("04:30:32 no pad (12 times)")) == "no pad" and select(4, L.pageLogLine("04:30:32 no pad (12 times)")) == 12)
local LOG = { "04:00:01 started", "04:00:02 rebirth 1 done", "04:00:03 rebirth 2 done", "04:00:04 used Potion 1", "04:00:05 used Potion 2", "04:00:06 used Potion 3 (4 times)", "04:00:07 shop error: a 1", "04:00:08 started", "04:00:09 shop error: a 2" }
local list, count = L.pageLog(LOG, nil, 60)
T.check("newest first, equal lines joined", #list == 7 and list[1].at == "04:00:09" and list[4].same == 6 and list[4].at == "04:00:06" and list[7].text == "started", #list)
T.check("milestones stay on their own", list[5].text == "rebirth 2 done" and list[6].text == "rebirth 1 done")
T.check("counts", count.all == 9 and count.milestone == 2 and count.problem == 2)
list = L.pageLog(LOG, "problem", 60)
T.check("problems only", #list == 1 and list[1].same == 2)
T.check("a limit", #(L.pageLog(LOG, nil, 3)) == 3 and select(2, L.pageLog(LOG, nil, 3)).problem == 2 and #(L.pageLog({}, nil, 3)) == 0)
local FILE = table.concat({
	"2026-12-22 23:58:01 | rebirth 3 | Speed 20 + zone Desert | Cash 1.04e240", "2026-12-23 04:30:32 | rebirth 4 | rebirth 4 | Cash 0", "broken line",
	"2026-12-23 04:31:00 | rebirth 4 | farm stopped | Cash 5", "2026-12-23 04:32:00 | rebirth 4 | Speed 10 | Cash 7K\r", "" }, "\n")
list = L.pageHistory(FILE, 9, "2026-12-23")
T.check("history", #list == 3 and list[1].title == "Speed 10" and list[2].title == "Rebirth 4" and list[2].at == "04:30" and list[1].sub == "Rebirth 4, Cash 7K", #list > 0 and list[1].sub)
T.check("history of another day", list[3].title == "Speed 20, Zone Desert" and list[3].sub == "22 Dec, rebirth 3, Cash 1.04e240", list[3].sub)
T.check("history limit and junk", #L.pageHistory(FILE, 1, "x") == 1 and #L.pageHistory("", 3, "x") == 0 and L.pageHistory("2026-13-99 04:30:32 | rebirth 4 | Speed 2 | Cash 1", 3, "x")[1].sub == "Rebirth 4, Cash 1")
if L.repHistoryLine then -- 90_report writes it
	T.check("the line of 90_report is understood", L.pageHistory(L.repHistoryLine("2026-12-23 04:30:32", "rebirth", 4, "Speed 20 + zone Desert", "Cash 1.2M"), 1, "2026-12-23")[1].title == "Speed 20, Zone Desert")
end

-- Home, stopped, nothing filled in -------------------------------------------------------------------
T.check("three pages", H.pages.Home ~= nil and H.pages.Progress ~= nil and H.pages.Log ~= nil)
C.home, C.MONEY, C.brain, C.goal = nil, nil, nil, nil
local win = window(w)
win.open("Home")
local GOAL, NEEDS, CASH, NEWS, TILES = "Home/wide/Goal/Rows/", "Home/left/Needs/", "Home/right/Money/", "Home/left/Milestones/Rows/", "Home/below/Tiles/"
T.check("stopped", w.text(GOAL .. "Next/Big") == "Stopped" and w.text(GOAL .. "Now/Text") == "Ready to start" and w.text(GOAL .. "Next/What/Name") == "No goal yet" and w.text(GOAL .. "Detail") == "Press START and the farm picks one", w.text(GOAL .. "Now/Text"))
T.check("empty: no goals, no money, no next buy", not w.at(NEEDS).Visible and not w.at(CASH).Visible and not w.at(GOAL .. "Buy").Visible)
T.check("no milestones yet", w.at(NEWS .. "None").Visible and not w.at(NEWS .. "M1").Visible)
local function tile(name) for i = 1, 12 do if w.text(TILES .. "T" .. i .. "/Label") == name and w.at(TILES .. "T" .. i).Visible then return w.text(TILES .. "T" .. i .. "/Value") end end return nil end
T.check("the numbers of the session are always there", tile("Running for") == "Stopped" and tile("Actions sent") == "0" and tile("Errors") == "0", tile("Actions sent"))
win.open("Progress")
T.check("empty Progress says so", w.at("Progress/wide/Empty").Visible and not w.at("Progress/wide/History").Visible)

-- filled by the game part -----------------------------------------------------------------------------
C.MONEY = { path = { "stats", "cash" }, label = "Cash" }
local need, done = 1e8, false
C.home = {
	goals = function()
		return {
			{ name = "Rebirth 3", have = 3, need = 3, group = "Rebirths" },
			{ name = "Rebirth 4", what = "Cash", have = C.val("stats/cash"), need = need, group = "Rebirths" },
			{ name = "Speed", have = 12, need = 50, group = "Upgrades" },
			{ name = "Value", have = 5, need = 10, steps = true, group = "Upgrades" },
			{ name = "Daily reward", done = done, group = "Rewards" },
			{ name = "Moon", locked = true, value = "opens at rebirth 9", group = "Zones" },
			{ name = "Big number", have = "1e200", need = "1e400", group = "Zones" },
		}
	end,
	tiles = function() return { { "Rebirths", C.num("stats/rebirths") }, { "Speed", "12 of 50" }, { "Best click ever", "1.5e404", "Best" }, { "Nothing", nil } } end,
}
win.open("Home")
T.check("money", w.at(CASH).Visible and w.text(CASH .. "Title") == "Cash" and w.text(CASH .. "Rows/Now/Value") == "1.23M" and w.text(CASH .. "Rows/Pace/Text") == "The farm is stopped", w.text(CASH .. "Rows/Now/Value"))
T.check("the first open goal is the next one", w.text(GOAL .. "Next/What/Name") == "Rebirth 4" and w.text(GOAL .. "Next/Big") == "1%" and w.text(GOAL .. "Detail") == "Cash 1.23M of 100M", w.text(GOAL .. "Detail"))
local function row(i) return NEEDS .. "Rows/Check" .. i .. "/" end
T.check("what comes after it", w.at(NEEDS).Visible and w.text(NEEDS .. "Title") == "After that" and w.text(NEEDS .. "Title/Side") == "1 of 7 done" and w.text(row(1) .. "Label") == "Speed" and w.text(row(1) .. "Value") == "12 of 50" and w.at(row(4)).Visible and w.at(row(5)) == nil, w.text(NEEDS .. "Title/Side"))
T.check("a goal without amounts", w.text(row(3) .. "Label") == "Daily reward" and w.text(row(3) .. "Value") == "open" and w.at(row(3) .. "Bar/Fill").Size.X.Scale == 0, w.text(row(3) .. "Value"))
T.check("a locked goal", w.text(row(4) .. "Value") == "opens at rebirth 9" and w.at(row(4) .. "Label").TextColor3 == H.colors.soft)
T.check("tiles of the game first", tile("Rebirths") == "3" and tile("Speed") == "12 of 50" and tile("Best click ever") == "1.5e404" and tile("Nothing") == "-" and tile("Errors") == "0", tile("Best click ever"))
local last = w.at(TILES .. "T7")
T.check("the last tile takes the rest of its line", math.abs(last.Size.X.Scale - 1) < 0.001 and w.at("Home/below/Tiles").Size.Y.Offset == 3 * 64 - 8, last.Size)
win.narrow = true
win.paint()
T.check("short names on a phone", w.text(TILES .. "T3/Label") == "Best" and w.text(TILES .. "T5/Label") == "Running")
win.narrow = false

-- running ---------------------------------------------------------------------------------------
C.setRunning(true)
Farm.started = w.now()
w.step(0.01)
Farm.phase = "clicking for Rebirth 4"
local income, pace, words = 1e4, nil, "10K a second"
C.income = function() return income end
C.cashPace = function() return pace end
C.cashPaceText = function() return words end
win.paint()
Farm.phase = "clicking for Rebirth 4" -- the main loop has no jobs here and says so
win.pages.Home.paint()
T.check("what it does now", w.text(GOAL .. "Now/Text") == "Clicking for Rebirth 4", w.text(GOAL .. "Now/Text"))
T.check("time from the income", w.text(GOAL .. "Next/Big") == "50%" or w.text(GOAL .. "Next/Big") == "1%", w.text(GOAL .. "Next/Big"))
T.check("a long time waits until it is proven", w.text(GOAL .. "Next/Under") == "done" and string.find(w.text(GOAL .. "Detail"), ", getting faster", 1, true) ~= nil, w.text(GOAL .. "Detail"))
T.check("pace", w.text(CASH .. "Rows/Pace/Text") == "10K a second")
income = 1e5
win.step(2)
T.check("a short one is the big number at once", w.text(GOAL .. "Next/Big") == "16m27s" and w.text(GOAL .. "Next/Under") == "to go" and w.text(GOAL .. "Progress/Percent") == "1%" and w.at(GOAL .. "Next/Big").TextColor3 == H.colors.accent, w.text(GOAL .. "Next/Big"))
pace, need = 2, 1e10
win.paint()
T.check("x10 every 30 s goes on like that", w.text(GOAL .. "Next/Big") == "1m57s", w.text(GOAL .. "Next/Big"))
pace, need, words = nil, 1e8, "x10 every 2m00s"
win.paint()
T.check("pace of a game that explodes", w.text(CASH .. "Rows/Pace/Text") == "Grows x10 every 2m00s")
income = 0
win.paint()
T.check("no income", string.find(w.text(GOAL .. "Detail"), "not growing right now", 1, true) ~= nil, w.text(GOAL .. "Detail"))
T.check("running for", string.find(tile("Running for"), "^%ds$") ~= nil, tile("Running for"))

-- the planner: its goal and its next buy win
local plan: any = { goal = { label = "Rebirth 4", key = "cash", have = 6, req = 8, eta = 600 }, target = { id = "Speed", label = "Speed 13", cost = 2e6 }, wait = 75 }
C.brain = { refresh = function() return plan end }
win.paint()
T.check("the planner's goal", w.text(GOAL .. "Next/Big") == "10m00s" and w.text(GOAL .. "Detail") == "Cash 1M of 100M", w.text(GOAL .. "Detail"))
T.check("what it saves for", w.at(GOAL .. "Buy").Visible and w.text(GOAL .. "Buy/What") == "Speed 13 at 2M" and w.text(GOAL .. "Buy/When") == "about 1m15s", w.text(GOAL .. "Buy/What"))
plan.buy, plan.target, plan.wait = { id = "Value", cost = 5 }, nil, 0
win.paint()
T.check("what it buys now", w.text(GOAL .. "Buy/What") == "Value" and w.text(GOAL .. "Buy/When") == "affordable now", w.text(GOAL .. "Buy/What"))
plan.buy, plan.target, plan.wait = nil, { id = "x", cost = 1e8 }, 5
win.paint()
T.check("the goal is not named twice", not w.at(GOAL .. "Buy").Visible)
local shared, said = H.nextGoal()
T.check("the small bar gets the same goal", shared.label == "Rebirth 4" and said == nil, said)
C.brain = nil

-- a goal with a checklist
local goals = C.home.goals
C.home.goals = function() return { { name = "Rebirth 4", stops = nil, needs = { { name = "Cash", have = 5e7, need = 1e8 }, { name = "Gems", have = 8, need = 500 }, { name = "Red key", done = true } } } } end
win.paint()
T.check("checklist", w.text(NEEDS .. "Title") == "Rebirth 4 needs" and w.text(NEEDS .. "Title/Side") == "1 of 3 done" and w.text(row(1) .. "Value") == "50M of 100M" and w.at(row(3) .. "Done").Visible and w.text(row(3) .. "Value") == "done" and not w.at(row(4)).Visible, w.text(NEEDS .. "Title/Side"))
T.check("the requirement furthest away stands for the goal", w.text(GOAL .. "Next/Big") == "1%" and w.text(GOAL .. "Detail") == "Gems 8 of 500, time not known yet", w.text(GOAL .. "Detail"))
C.home.goals = function() return { { name = "Rebirth 4", what = "Cash", have = 5, need = 10, stops = "stops at Rebirth 3" } } end
win.paint()
T.check("the player goes no further", w.text(GOAL .. "Detail") == "Cash 5 of 10, stops at Rebirth 3" and not w.at(NEEDS).Visible, w.text(GOAL .. "Detail"))
C.home.goals = function() return { { name = "All", done = true } } end
win.paint()
T.check("everything done", w.text(GOAL .. "Next/What/Name") == "Everything done" and w.text(GOAL .. "Next/Big") == "Done" and w.at(GOAL .. "Progress/Bar/Fill").Size.X.Scale == 1)
C.home.goals = function() error("no data yet") end
win.step(2)
T.check("goals that error are said once, the page lives", logged(w, "home goals error") == 1 and w.text(GOAL .. "Next/What/Name") == "No goal yet" and tile("Rebirths") == "3", logged(w, "home goals error"))
C.home.goals = goals

-- the chart: one column per 15 s, the last one is live
local function filled() local n = 0 for i = 1, 40 do if w.at(CASH .. "Rows/Chart/Columns/C" .. i).Size.Y.Scale > 0 then n += 1 end end return n end
T.check("chart fills from the right", w.at(CASH .. "Rows/Chart/Columns/C40").Size.Y.Scale > 0 and w.at(CASH .. "Rows/Chart/Columns/C1").Size.Y.Scale == 0 and w.at(CASH .. "Rows/Chart/Columns/C40").BackgroundColor3 == H.colors.accent)
w.step(620) -- also while nobody looks
win.paint()
T.check("chart is full after 10 minutes", filled() == 40, filled())

-- the farm stops itself
Farm.running = false
Farm.phase = "stopped: the game can no longer send, please rejoin"
win.paint()
T.check("the reason of a stop", w.text(GOAL .. "Now/Text") == "Stopped by itself: the game can no longer send, please rejoin" and w.at(GOAL .. "Now/Dot").BackgroundColor3 == H.colors.warn, w.text(GOAL .. "Now/Text"))
Farm.phase, C.CFG.StoppedAt = "stopped", 5
win.paint()
T.check("stopped by the player", w.text(GOAL .. "Now/Text") == "Stopped by you")
Farm.phase = "paused, goes on in 4m59s" -- 99_main writes it again with every round
win.pages.Home.paint()
T.check("a pause is not a stop", w.text(GOAL .. "Now/Text") == "Paused, goes on in 4m59s", w.text(GOAL .. "Now/Text"))

-- milestones: from the log, then from the file
C.log("rebirth 3 done")
C.log("zone Desert unlocked")
win.paint()
T.check("milestones of the log", w.text(NEWS .. "M1/Texts/Title") == "Zone Desert unlocked" and w.text(NEWS .. "M2/Texts/Title") == "Rebirth 3 done" and not w.at(NEWS .. "M3").Visible and not w.at(NEWS .. "None").Visible)
w.files[T.GAME.slug .. "_history.txt"] = FILE
win.step(11)
T.check("milestones of the file", w.text(NEWS .. "M1/Texts/Title") == "Speed 10" and w.text(NEWS .. "M2/Texts/Title") == "Rebirth 4" and w.at(NEWS .. "M3").Visible and w.text(NEWS .. "M2/At") == "04:30")

-- Progress -------------------------------------------------------------------------------------------
win.open("Progress")
local P = "Progress/"
T.check("history chart", w.at(P .. "wide/History").Visible and w.text(P .. "wide/History/Title") == "Cash since the start" and w.at(P .. "wide/History/Rows/Chart/Columns/C60").Size.Y.Scale > 0 and string.find(w.text(P .. "wide/History/Rows/Axis/From"), "^%d+ min ago$") ~= nil, w.text(P .. "wide/History/Rows/Axis/From"))
T.check("a card for each group, side by side", w.at(P .. "left/Rebirths") ~= nil and w.at(P .. "right/Upgrades") ~= nil and w.at(P .. "left/Rewards") ~= nil and w.at(P .. "right/Zones") ~= nil and not w.at(P .. "wide/Empty").Visible)
T.check("counts", w.text(P .. "left/Rebirths/Title/Side") == "1 of 2 done" and w.text(P .. "left/Rewards/Title/Side") == "")
T.check("a met goal", w.at(P .. "left/Rebirths/Rows/Check1/Done").Visible and w.at(P .. "left/Rebirths/Rows/Check1/Bar/Fill").BackgroundColor3 == H.colors.good)
local UP = P .. "right/Upgrades/Rows/"
T.check("a bar", w.at(UP .. "Check1/Bar").Visible and math.abs(w.at(UP .. "Check1/Bar/Fill").Size.X.Scale - 0.24) < 0.01)
T.check("steps", not w.at(UP .. "Check2/Bar").Visible and w.at(UP .. "Check2/Steps/S5").BackgroundColor3 == H.colors.accent and w.at(UP .. "Check2/Steps/S6").BackgroundColor3 == H.colors.raised and w.at(UP .. "Check2/Steps/S10") ~= nil and w.at(UP .. "Check2/Steps/S11") == nil)
T.check("beyond 1e308", w.text(P .. "right/Zones/Rows/Check2/Value") == "1e200 of 1e400" and math.abs(w.at(P .. "right/Zones/Rows/Check2/Bar/Fill").Size.X.Scale - 0.5) < 0.01, w.text(P .. "right/Zones/Rows/Check2/Value"))
done = true
win.paint()
T.check("a goal gets done", w.text(P .. "left/Rewards/Rows/Check1/Value") == "done")
C.home.goals = function() return { { name = "Only one", have = 1, need = 2 } } end
win.paint()
T.check("groups that are gone", w.at(P .. "left/Goals") ~= nil and w.at(P .. "left/Goals").Visible and not w.at(P .. "left/Rebirths").Visible)
C.home.goals = goals

-- Log -------------------------------------------------------------------------------------------------
table.clear(C.LOG)
for _, l in LOG do table.insert(C.LOG, l) end
win.open("Log")
local LINES, TOOLS = "Log/wide/Lines/Rows/", "Log/wide/Tools/"
T.check("log", w.text(LINES .. "Line1/Texts/Text") == "Shop error: a 2" and string.find(w.text(LINES .. "Note"), "^Newest first") ~= nil and w.text(LINES .. "Line4/Texts/Text") == "Used Potion 3 (6 times)" and w.text(LINES .. "Line1/At") == "04:00:09" and w.at(LINES .. "Line8") == nil, w.text(LINES .. "Line4/Texts/Text"))
T.check("colours of the log", w.at(LINES .. "Line1/Texts/Text").TextColor3 == H.colors.warn and w.at(LINES .. "Line5/Texts/Text").TextColor3 == H.colors.accent and w.at(LINES .. "Line4/Texts/Text").TextColor3 == H.colors.soft)
T.check("filters with counts", w.text(TOOLS .. "Problems") == "Problems 2" and w.text(TOOLS .. "Milestones") == "Milestones 3" and w.text(TOOLS .. "All") == "All", w.text(TOOLS .. "Milestones"))
w.click(TOOLS .. "Problems")
T.check("problems filter", w.text(LINES .. "Line1/Texts/Text") == "Shop error: a 2 (2 times)" and not w.at(LINES .. "Line2").Visible and w.at(TOOLS .. "Problems").BackgroundColor3 == H.colors.accent and w.at(TOOLS .. "All").BackgroundColor3 ~= H.colors.accent)
w.click(TOOLS .. "Copy")
T.check("copy takes what is shown", w.genv.clip == "04:00:07 shop error: a 1\n04:00:09 shop error: a 2" and w.text(TOOLS .. "Copy") == "Copied", w.genv.clip)
w.step(2)
T.check("copy button is back", w.text(TOOLS .. "Copy") == "Copy")
w.click(TOOLS .. "Milestones")
T.check("milestones of all sessions", w.text(LINES .. "Line1/Texts/Text") == "Speed 10" and w.at(LINES .. "Line3/Texts/Sub").Visible and w.text(LINES .. "Line3/Texts/Sub") == "22 Dec, rebirth 3, Cash 1.04e240", w.text(LINES .. "Line3/Texts/Sub"))
w.files[T.GAME.slug .. "_history.txt"] = nil
win.step(11)
T.check("without the file the log is used", w.text(LINES .. "Line1/Texts/Text") == "Rebirth 2 done" and not w.at(LINES .. "Line1/Texts/Sub").Visible, w.text(LINES .. "Line1/Texts/Text"))
w.click(TOOLS .. "All")
w.click(TOOLS .. "Copy")
T.check("copy all", w.genv.clip == table.concat(C.LOG, "\n"))
for i = 1, 90 do C.log("line " .. string.char(65 + i % 26) .. string.rep("x", i)) end
win.step(1)
T.check("at most 60 lines", w.at(LINES .. "Line60") ~= nil and w.at(LINES .. "Line61") == nil)
local made = w.genv.made
win.step(5)
T.check("a quiet page makes nothing new", w.genv.made == made)
table.clear(C.LOG)
w.click(TOOLS .. "Problems")
T.check("empty", w.text(LINES .. "Note") == "No problems. Good." and not w.at(LINES .. "Line1").Visible, w.text(LINES .. "Note"))
table.insert(L.LOG_MILESTONE, "^zone %d+ ")
T.check("a game adds its own words", select(3, L.pageLogLine("04:30:32 zone 4 open")) == "milestone")

-- every colour of the pages follows the theme, and nothing is built again
made = w.genv.made
C.CFG.HubTheme = "Crimson"
H.retheme()
T.check("theme", w.at("Home/wide/Goal").BackgroundColor3 == H.colors.card and w.genv.made == made)
w.errorsOk = true -- the one of home.goals above
T.check("no other error", C.stats.errors <= 1 and logged(w, " error: ") == 0, C.stats.errors)
Farm.stop()

-- the whole script with the toy server: the real window, brain and report ------------------------------
do
	local w2 = T.world({ name = "pagesfull", server = true })
	local C2 = w2.Ctx
	w2.view(1280, 662)
	w2.start()
	w2.step(60)
	for _, id in { "Home", "Progress", "Log", "Home" } do
		C2.Hub.open(id)
		w2.step(1)
	end
	local HOME = "Panel/Full/Stage/Pages/Home/Scroll/Content/"
	T.check("Home in the real window", w2.seen(HOME .. "Wide/Goal/Rows/Next/Big") and w2.text(HOME .. "Columns/Right/Money/Title") == "Cash", w2.text(HOME .. "Columns/Right/Money/Title"))
	local bad = {}
	for _, l in C2.LOG do if string.find(l, "home ", 1, true) or string.find(l, "progress ", 1, true) then table.insert(bad, l) end end
	T.check("no page error with the real sections", #bad == 0, table.concat(bad, "; "))
	w2.Farm.stop()
end
T.done("pages")
