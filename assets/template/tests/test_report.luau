-- 90_report: the files somebody outside the game reads. Most worlds have no jobs, the test itself plays farm and server
local T = require("../testlib").toy()
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local G, check, near = T.G, T.check, T.near
local STATUS, REPORT, HISTORY, STATE, ASK = T.GAME.slug .. "_status.txt", T.GAME.slug .. "_report.txt", T.GAME.slug .. "_history.txt", T.GAME.slug .. "_state.json", T.GAME.slug .. "_ask.txt"
local zones = {} -- what the "zone" mark sees
local function spec() -- what a game's 05_game.luau would hold
	return {
		money = { { name = "Cash", path = { "stats", "cash" } } },
		marks = {
			{ name = "rebirth", path = { "stats", "rebirths" }, run = true },
			{ name = "Speed", path = { "upgrades", "Speed" }, step = 5 },
			{ name = "Value", path = { "upgrades", "Value" } },
			{ name = "zone", get = function() return zones end },
		},
		requests = {
			Click = "up stats/cash",
			BuyUpgrade = { change = "up upgrades/{1}", by = 1, price = function(name) return G.price(name, 0), { "stats", "cash" } end },
			Rebirth = { change = "up stats/rebirths", at = function() return G.PADS.Rebirth, "rebirth pad" end },
			ClaimDaily = "change daily/at",
		},
		spots = {
			{ name = "Daily pad", at = function() return G.PADS.Daily end, gives = "daily/at", count = true },
			{ name = "Rebirth pad", at = function() return G.PADS.Rebirth end, gives = "stats/rebirths", count = true },
		},
		words = { Rebirth = "Rebirth", Daily = "ClaimDaily" },
	}
end
local function world(name, set, more)
	local o = { name = "report " .. name, parts = { "90_report.luau" }, set = set }
	for k, v in more or {} do o[k] = v end
	zones = {}
	local w = T.world(o)
	w.Ctx.REPORT = spec()
	return w
end
local function has(text, s) return string.find(text or "", s, 1, true) ~= nil end
local function lineOf(text, s)
	for _, l in string.split(text or "", "\n") do if has(l, s) then return l end end
	return ""
end
local function count(text, s) local n = 0 for _, l in string.split(text or "", "\n") do if has(l, s) then n += 1 end end return n end
local function report(w) w.Farm.stop() return w.files[REPORT] or "" end
local function row(w) for _, r in w.Ctx.rows do if r.label == "Requests" then return r.fn() end end return nil end
local function option(w, title) for _, o in w.Ctx.options do if o.title == title and o.tab == "Farming" then return o end end error("no option " .. title) end

do -- pure functions
	local L = world("pure").Logic
	local one = L.repWatch("up upgrades/{1}", { "Speed" })
	check("watch: argument in the path", #one == 1 and one[1].how == "up" and table.concat(one[1].path, "/") == "upgrades/Speed")
	local two = L.repWatch("is equipped/{slot} {item}|count bag", { { slot = "head", item = "Hat" } })
	check("watch: fields and alternatives", #two == 2 and table.concat(two[1].path, "/") == "equipped/head" and two[1].want == "Hat" and two[2].how == "count" and two[2].path[1] == "bag")
	check("watch: nothing to watch", L.repWatch("-", {}) == nil and L.repWatch(nil, {}) == nil)
	local up = { how = "up" }
	check("changed: up", L.repChanged(up, -math.huge, 0) and not L.repChanged(up, 5, 5) and not L.repChanged(up, 5, 4))
	check("changed: down, is, change", L.repChanged({ how = "down" }, 5, 4) and L.repChanged({ how = "is", want = "A" }, "", "A") and not L.repChanged({ how = "is", want = "A" }, "", "B") and L.repChanged({ how = "change" }, 1, 0))
	check("count", L.repCount({ a = { true, false, true }, b = 0, c = 2, d = "x" }) == 4)
	local payload = L.repPayload(table.pack("Speed", { max = true, free = false }, nil))
	check("payload", payload == "Speed max=true", payload)
	check("charged", L.repCharged(12.3, -math.huge, 12) == "yes" and L.repCharged(12, -math.huge, 12) == "yes")
	check("not charged", L.repCharged(12, 12.01, 12) == "no" and L.repCharged(12.3, 12.3, 12) == "no")
	check("a price too small to see", L.repCharged(20, 20, 12) == "unknown")
	check("repeats", L.repRepeats(0, 0) == "unknown" and has(L.repRepeats(2, 0), "yes") and has(L.repRepeats(0, 1), "no (1"))
	local clean = L.repClean("<b>Hi Tes.ter</b>, @someone 1234567890 join", { "Tes.ter", "" })
	check("clean: no names, no long numbers", clean == "Hi (player), (player) (number) join", clean)
	check("take", #L.repTake({ "a", "b", "c", "d" }, 3) == 3 and has(L.repTake({ "a", "b", "c", "d" }, 3)[3], "2 more"))
	check("mark: steps, lists, junk", L.repMark(27, 5) == 25 and L.repMark({ A = true, B = 0, C = 3 }).C == 1 and L.repMark({ B = 0 }).B == 0 and L.repMark(0 / 0) == 0 and L.repMark(nil) == 0 and L.repMark(true) == 1)

	-- growth: a rate over the window, starting again after a reset
	local s = {}
	for t = 0, 60, 5 do L.repSample(s, t, math.log10(100 + t), 60) end
	local gain, decades = L.repPace(s, 20)
	near("pace: 60 a minute", 10 ^ gain, 60, 0.01)
	check("pace: hardly any decades", decades > 0 and decades < 0.3, decades)
	check("pace: too short to tell", L.repPace({ { t = 0, lg = 1 }, { t = 5, lg = 2 } }, 20) == nil and L.repPaceText(nil, nil) == "measuring")
	L.repSample(s, 65, 0.5, 60)
	check("pace: a reset starts over", #s == 1, #s)
	check("pace: texts", has(L.repPaceText(math.log10(60), 0), "+60 a minute") and has(L.repPaceText(3, 0.5), "x10 every 2m00s") and L.repPaceText(-math.huge, 0) == "not growing" and L.repPaceText(-math.huge, -1) == "falling")
	near("time left: steady", L.repLeft(2, 3, math.log10(90), 0), 600, 0.1)
	near("time left: growing", L.repLeft(2, 12, 2, 1), 600, 0.1)
	check("time left: ready, unknown", L.repLeft(3, 3, nil, 0) == 0 and L.repLeft(2, 3, -math.huge, 0) == nil and L.repLeft(2, 3, nil, 0) == nil)

	-- the time line
	local order = { { name = "tier" }, { name = "level", step = 10 }, { name = "zone" } }
	local function snap(run, tier, level, zone) return { run = run, marks = { tier = tier, level = level, zone = zone or {} } } end
	local line = {}
	L.repTimeline(line, 0, snap(0, 1, 20, { Spawn = 1, Desert = 0 }), order)
	L.repTimeline(line, 60, snap(0, 3, 0, { Spawn = 1, Desert = 1 }), order)
	L.repTimeline(line, 90, snap(0, 3, 10), order)
	L.repTimeline(line, 95, snap(0, 3, 0), order)
	L.repTimeline(line, 99, snap(0, 3, 10), order)
	L.repTimeline(line, 200, snap(1, 0, 0), order)
	L.repTimeline(line, 230, snap(1, 1, 0), order)
	local text = table.concat(L.repTimelineText(line, order, "rebirth", 170), "\n")
	check("time line: start", has(text, "at the start: rebirth 0, tier 1, level 20, zone Spawn"), text)
	check("time line: one entry per step", has(text, "tier: 2 1m00s, 3 1m00s") and has(text, "zone: Desert 1m00s\n"), text)
	check("time line: each milestone once per run", has(text, "level: 10 1m30s\n"), text)
	check("time line: a new run", has(text, "rebirth 1 from 3m20s\n    tier: 1 3m50s"), text)
	for i = 1, 60 do L.repTimeline(line, 300 + i, snap(1 + i, 0, 0), order) end
	check("time line: a night of quick resets", #line.runs == 30, #line.runs)

	-- which request does a server message belong to?
	local A = L.repAddressee
	local W = { Tier = "Tier", Element = "Element", Upgrade = "Buy" }
	local house1, house2, tier, element = { key = "House", label = "House" }, { key = "House", label = "House" }, { key = "Tier", label = "Tier" }, { key = "Element", label = "Element" }
	local cash, gems = { key = "Buy", label = "Buy Cash" }, { key = "Buy", label = "Buy Gems" }
	check("message: named", A("You can not buy this Tier yet!", { house1, tier }, W) == tier and A("You can not afford this Element!", { tier, element }, W) == element and A("No such Upgrade!", { house1, gems }, W) == gems)
	check("message: named, but not waiting", A("You can not buy this Tier yet!", { house1 }, W) == nil)
	check("message: two kinds with the same word", A("You can not buy this Upgrade!", { cash, gems }, W) == nil)
	check("message: no word, one kind", A("None left!", { house1, house2 }, W) == house1)
	house1.said = "None left!"
	check("message: one text for one request", A("None left!", { house1, house2 }, W) == house2)
	check("message: nobody knows", A("None left!", { house2, tier }, W) == nil and A("None left!", {}, W) == nil and A("Upgraded Tiers", { house2, tier }, W) == nil)

	-- history
	local old = "2026-12-23 03:00:00 | rebirth 3 | Speed 12 | Cash 1e200\r\n2026-12-23 03:55:07 | rebirth 4 | rebirth 4 | Cash 1e323\n"
		.. "2026-12-23 03:55:20 | rebirth 4 | Speed 7 + zone Fire | Cash 5\n2026-12-23 03:56:00 | rebirth 4 | zone Crimson Forest | Cash 0\n"
	local k = L.repKnown(old, 4)
	check("history: what the file knows", k.best.Speed == 7 and k.seen["zone Fire"] and k.seen["zone Crimson Forest"] and not k.seen["Speed 12"], k.best.Speed)
	check("history: another run knows nothing", next(L.repKnown(old, 5).seen) == nil and next(L.repKnown("", 4).seen) == nil and next(L.repKnown("junk\n\n1 2 3", 0).seen) == nil)
	text = ""
	for i = 1, 305 do text = L.repAppend(text, "line " .. i, 300) end
	local lines = string.split(text, "\n")
	check("history: 300 lines are kept", #lines == 301 and lines[1] == "line 6" and lines[300] == "line 305" and lines[301] == "", #lines)
	check("history: windows line ends", L.repAppend("a\r\nb", "c", 300) == "a\nb\nc\n")

	-- the state as flat paths
	local shared = { x = 1 }
	local loop: any = { y = 2 }
	loop.me = loop
	local flat, n = L.repFlat({ stats = { cash = 5, big = { m = 1.5, e = 404 }, bad = 0 / 0, more = math.huge, on = false }, list = { 7, 8 }, a = shared, b = shared, loop = loop, fn = print },
		function(t) return t.e and t.m .. "e" .. t.e or nil end)
	check("state: flat", flat["stats/cash"] == 5 and flat["stats/big"] == "1.5e404" and flat["stats/on"] == false and flat["list/2"] == 8, serde.encode("json", flat))
	check("state: no nan, inf or function", flat["stats/bad"] == nil and flat["stats/more"] == nil and flat.fn == nil)
	check("state: a table in two places, and one in itself", flat["a/x"] == 1 and flat["b/x"] == 1 and flat["loop/y"] == 2 and flat["loop/me/y"] == nil)
	check("state: count", n == 8, n)
end

do -- the status file
	local w = world("status", { ["stats/cash"] = 1000 }, { files = { [STATUS] = "the session before" } })
	local C = w.Ctx
	w.step(11)
	local s = w.files[STATUS]
	local l = string.split(s or "", "\n")
	check("status: written while stopped, and says so", string.find(l[1], "^" .. T.plain(T.GAME.name .. " autofarm v" .. T.GAME.version) .. ", written %d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d, NOT running$") ~= nil, l[1])
	check("status: line 2 is the phase", l[2] == "phase: idle", l[2])
	check("status: the last one before is kept", w.files[T.GAME.slug .. "_status_last.txt"] == "the session before")
	check("status: ends with the mark for a whole file", l[#l] == "== end", l[#l])
	C.goal = function() return "Rebirth 1", 1e6, "stats/cash" end
	C.statusLines = { { "Pets", function() return 3 end }, function() return "Eggs: 2 open" end, { "Broken", function() error("boom") end }, { "Hidden", function() return nil end } }
	C.row("Daily", function() return "ready" end)
	w.start()
	for _ = 1, 40 do w.set("stats/cash", w.get("stats/cash") + 100) w.step(1) end
	C.log("hello")
	w.step(10)
	s = w.files[STATUS]
	check("status: running with its time", not has(s, "NOT running") and string.find(s, ", running for %d+s\n") ~= nil, s)
	check("status: money with its pace", string.find(lineOf(s, "Cash: "), "^Cash: 5K, %+%d+%.?%d*K? a minute") ~= nil, lineOf(s, "Cash: "))
	check("status: goal with the time left", string.find(lineOf(s, "Goal: "), "^Goal: Rebirth 1, about %d+") ~= nil, lineOf(s, "Goal: "))
	check("status: lines of the game", has(s, "\nPets: 3\n") and has(s, "\nEggs: 2 open\n") and has(s, "\nBroken: error\n") and not has(s, "Hidden") and has(s, "\nDaily: ready\n"), s)
	check("status: no problems", has(s, "\nProblems: none\n"), lineOf(s, "Problems"))
	check("status: the log is below an empty line", string.find(s, "\n\n%d%d:%d%d:%d%d ") ~= nil and has(s, " hello\n"), s)
	check("status: this part writes it, not the short one of 99_main", has(s, "\njob: "), s)
	local old = s
	C.set("StatusFile", false) w.step(20)
	check("status: switched off", w.files[STATUS] == old)
	C.set("StatusFile", true)
	C.goal = nil
	C.row("Goal", function() return "from the planner" end)
	C.row("Cash", function() return "from the money part" end)
	w.step(11)
	check("status: a line another part shows is not written twice", count(w.files[STATUS], "Goal: ") == 1 and count(w.files[STATUS], "Cash: ") == 1, w.files[STATUS])
	C.off = { "farm" }
	C.goal = function() error("boom") end
	w.Farm.stop()
	s = w.files[STATUS]
	check("status: unloading writes a last one that says NOT running", has(string.split(s, "\n")[1], "NOT running") and has(s, "phase: the script was unloaded"), s)
	check("status: parts that are off", has(lineOf(s, "Problems: "), "switched off: farm"), lineOf(s, "Problems: "))
	C.off = {}
	local t = world("goal").Ctx
	check("goal: none", t.goalText() == nil)
	t.goal = function() return { text = "Rebirth 2", eta = 90 } end
	check("goal: a table with its own time", t.goalText() == "Rebirth 2, about 1m30s", t.goalText())
	t.goal = function() return "all done" end
	check("goal: only a text", t.goalText() == "all done")
	t.goal = function() return "Rebirth 2", 0 end
	check("goal: ready", t.goalText() == "Rebirth 2, ready", t.goalText())
	t.goal = function() return "Rebirth 2", 1e9 end
	check("goal: nothing measured yet", t.goalText() == "Rebirth 2, time unknown", t.goalText())
end

do -- without the table Ctx.REPORT: money from Ctx.MONEY, requests from the ALLOW list
	local w = world("bare", { ["stats/cash"] = 500 }, { server = true })
	w.Ctx.REPORT = nil
	w.start() w.step(1)
	w.Ctx.fire("Click") w.step(1)
	w.Ctx.ask("BuyUpgrade", "Speed") w.step(1)
	w.Ctx.ask("Rebirth") w.step(1)
	w.Ctx.fire("ClaimDaily") w.step(50)
	local r = report(w)
	check("bare: proof of the ALLOW list", has(lineOf(r, "  Click:"), "sent 1, worked 1") and has(lineOf(r, "  ClaimDaily:"), "sent 1, worked 0, ignored 1"), r)
	check("bare: a RemoteFunction is judged by its answer", has(lineOf(r, "  BuyUpgrade:"), "sent 1, worked 1") and has(lineOf(r, "  Rebirth:"), "sent 1, worked 0, ignored 1"), r)
	check("bare: money", string.find(w.files[STATUS], "\nCash: %d+") ~= nil, w.files[STATUS])
	check("bare: a start state at least", has(w.files[STATE], '"stats/cash"'), w.files[STATE])
	check("bare: no errors of its own", not has(r, "errors in this report"), lineOf(r, "errors in this report"))
end

do -- the wrapped functions behave like the originals
	local a, b = world("wrap a", { ["stats/cash"] = 1e6 }, { server = true }), T.world({ name = "report wrap b", parts = {}, set = { ["stats/cash"] = 1e6 }, server = true })
	a.start() b.start()
	check("one world with the part, one without", row(a) ~= nil and row(b) == nil)
	local got = {}
	for i, w in { a, b } do
		local r = {}
		got[i] = r
		local C = w.Ctx
		w.errorsOk = true
		w.run(function()
			r.fire = table.pack(C.fire("Click"))
			r.early = table.pack(C.fire("Click"))
			r.refused = table.pack(C.fire("BuyGems", 1))
			r.wrongKind = table.pack(C.fire("Rebirth"))
			r.ask = table.pack(C.ask("BuyUpgrade", "Speed"))
			r.no = table.pack(C.ask("Rebirth"))
			r.nothing = table.pack(C.fire())
			r.goTo = table.pack(C.goTo(Vector3.new(60, 0, 10), { exact = true }))
			r.at = w.root.Position
			local home = w.root.Position
			r.nudge = table.pack(C.nudge())
			r.back = (w.root.Position - home).Magnitude < 0.01
			w.hum.Health = 0
			r.dead = table.pack(C.goTo(Vector3.new(0, 5, 0)))
			w.hum.Health = 100
			r.try = table.pack(C.try("fine", function() return 5 end))
			r.throws = table.pack(C.try("bad", function() error("boom", 0) end))
			r.rests = table.pack(C.try("bad", function() return 5 end))
			C.Farm.running = false
			r.stopped = table.pack(C.fire("Click"))
			C.Farm.running = true
		end)
		w.step(5)
	end
	for what, x in got[1] do
		local y = got[2][what]
		local same = type(x) == "table" and x.n == y.n or x == y
		if type(x) == "table" then for i = 1, x.n do same = same and x[i] == y[i] end end
		check("same result: " .. what, same, tostring(type(x) == "table" and x[1] or x) .. " / " .. tostring(type(y) == "table" and y[1] or y))
	end
	local r = got[1]
	check("the interesting ones", r.stopped ~= nil and r.fire[1] == true and r.early[2] == "early" and r.refused[2] == "refused" and r.ask[1] == true and r.back and r.dead[1] == false and r.stopped[2] == "stopped" and r.try[2] == 5)
	check("same requests", #a.log == #b.log and #a.log > 0, #a.log .. " / " .. #b.log)
	check("same counts", a.Ctx.stats.errors == b.Ctx.stats.errors and a.Ctx.stats.sent.Click == b.Ctx.stats.sent.Click and a.Ctx.stats.refused.BuyGems == 1 and b.Ctx.stats.refused.BuyGems == 1)
	check("kept back by the script = not sent", has(row(a), "3 sent, "), row(a))
end

do -- a server that answers some requests and ignores others
	local w
	w = world("server", { ["stats/cash"] = 1e4 }, {
		onAsk = function(name, upgrade)
			if name == "BuyUpgrade" and upgrade == "Speed" then
				w.set("upgrades/Speed", w.get("upgrades/Speed") + 1)
				return true
			elseif name == "Rebirth" then
				w.Ctx.heard("<b>Tester</b> needs more Cash for this Rebirth!")
				w.Ctx.heard("Welcome back!")
			end
			return false
		end,
	})
	local C = w.Ctx
	w.start() w.step(1)
	for _ = 1, 4 do C.ask("BuyUpgrade", "Speed") w.step(1) end
	for _ = 1, 5 do C.ask("BuyUpgrade", "Value") w.step(1) end
	C.ask("Rebirth")
	C.fire("ClaimDaily")
	w.step(4.9)
	check("nothing judged twice", has(row(w), "11 sent, 4 worked, 7 ignored"), row(w))
	w.step(0.3)
	w.set("daily/at", 77) -- the late answer
	w.step(12)
	check("late is not ignored", row(w) == "11 sent, 4 worked, 6 ignored, 1 answered late", row(w))
	check("all of them were sent", #w.log == 11, #w.log)
	local status = w.files[STATUS]
	local r = report(w)
	check("worked, counted per argument", has(lineOf(r, "  BuyUpgrade Speed:"), "sent 4, worked 4, ignored 0"), r)
	check("ignored", has(lineOf(r, "  BuyUpgrade Value:"), "sent 5, worked 0, ignored 5"), r)
	check("ignored ones come first", string.find(r, "BuyUpgrade Value:", 1, true) < string.find(r, "BuyUpgrade Speed:", 1, true))
	check("late answer", has(lineOf(r, "  ClaimDaily: sent"), "worked 0, ignored 0, answered late 1") and has(lineOf(r, "  ClaimDaily at"), "changed after 5."), lineOf(r, "  ClaimDaily: sent"))
	local _, n = string.gsub(r, "BuyUpgrade Value at ", "")
	check("three examples are kept", n == 3, n)
	local ex = lineOf(r, "BuyUpgrade Value at")
	check("example: arguments, money, price, place", has(ex, "| Value | Cash 10K") and has(ex, "cost " .. w.Logic.fmtLg(math.log10(G.price("Value", 0))) .. " of 10K cash") and has(ex, "standing at 0, 5, 0"), ex)
	check("example: distance to the place", has(lineOf(r, "  Rebirth at"), "60 studs from the rebirth pad") and has(lineOf(r, "  Rebirth: sent"), "ignored from 60 studs"), lineOf(r, "  Rebirth at"))
	check("message: at its request, without the name", has(lineOf(r, "  Rebirth at"), 'server: "(player) needs more Cash for this Rebirth!"'), lineOf(r, "  Rebirth at"))
	check("message: list", has(r, "1x (player) needs more Cash") and has(r, "1x Welcome back!"), r)
	check("no player name anywhere", not has(r, "Tester") and not has(status, "Tester"))
	check("problem: ignored in a row", has(lineOf(status, "Problems: "), "BuyUpgrade Value was ignored 5 times in a row"), lineOf(status, "Problems: "))
	check("problem: one that works is none", not has(lineOf(status, "Problems: "), "Speed"))
	check("status: calls", has(lineOf(status, "Calls: "), "BuyUpgrade 9 (5 ignored), ClaimDaily 1"), lineOf(status, "Calls: "))
	check("no farm errors", C.stats.errors == 0)
end

do -- secret arguments, a price that is taken or not, a request that never comes back, a crowd
	local w
	w = world("odd", { ["stats/cash"] = 1000 }, { onAsk = function(name, upgrade)
		if name == "BuyUpgrade" then
			w.set("upgrades/" .. upgrade, w.get("upgrades/" .. upgrade) + 1)
			if upgrade == "Value" then w.set("stats/cash", 100) end
			return true
		end
		coroutine.yield() -- Rebirth: no answer, ever
		return nil
	end })
	w.Ctx.REPORT.requests.Rebirth = { secret = true }
	w.Ctx.REPORT.requests.BuyUpgrade.price = function() return 900 end
	w.start() w.step(1)
	w.run(function() w.Ctx.ask("Rebirth", "MY-CODE-123") end)
	w.Ctx.ask("BuyUpgrade", "Speed") w.step(1)
	w.Ctx.ask("BuyUpgrade", "Value") w.step(1)
	for _ = 1, 40 do w.Ctx.fire("Click") w.step(0.06) end
	w.step(12)
	local r = report(w)
	check("secret arguments are never written", not has(r, "MY-CODE") and has(lineOf(r, "  Rebirth at"), "(not shown)"), lineOf(r, "  Rebirth at"))
	check("no answer", has(lineOf(r, "  Rebirth at"), 'server: "no answer"'), lineOf(r, "  Rebirth at"))
	check("a price that was not taken", has(lineOf(r, "  BuyUpgrade Speed:"), "took its price 0 of 1 times"), lineOf(r, "  BuyUpgrade Speed:"))
	check("a price that was taken", has(lineOf(r, "  BuyUpgrade Value:"), "took its price 1 of 1 times"), lineOf(r, "  BuyUpgrade Value:"))
	local l = lineOf(r, "  Click:")
	check("a crowd is counted, three are followed", has(l, "sent 40, worked 0, ignored 3, only counted 37"), l)

	local spend = world("spend", { ["stats/cash"] = 1000 })
	spend.start() spend.step(1)
	spend.Ctx.fire("Click")
	spend.set("stats/cash", 400) spend.step(0.5) -- a purchase right after the click
	spend.set("stats/cash", 401) spend.step(0.5)
	check("a click counts although money was spent in between", has(row(spend), "1 sent, 1 worked"), row(spend))
end

do -- spots: one that repeats while standing, one that gives once per visit
	local w = world("spots", { ["stats/cash"] = 5 })
	local C, inside, nextAt = w.Ctx, false, 0
	C.ticker("server", 0.1, function()
		if C.onPad("Rebirth") and w.now() >= nextAt then
			nextAt = w.now() + 1
			w.set("stats/rebirths", w.get("stats/rebirths") + 1)
		end
		local on = C.onPad("Daily")
		if on and not inside then w.set("daily/at", w.get("daily/at") + 1) end
		inside = on
	end)
	local where = nil
	C.job("stand", 1, function() if where then C.stand(where) end return true end)
	w.start() w.step(1)
	where = "Rebirth" w.step(6.5)
	where = "Daily" w.step(10)
	where = "Rebirth" w.step(3)
	where = "Daily" w.step(8)
	local r = report(w)
	local a, b = lineOf(r, "  Rebirth pad:"), lineOf(r, "  Daily pad:")
	check("spot: repeats", has(a, "2 stays") and has(a, "repeats while standing: yes (2 stays)"), a)
	local rate = tonumber(string.match(a, "([%d%.]+) per s while it worked"))
	check("spot: how often", rate ~= nil and rate > 0.8 and rate < 1.1, a)
	check("spot: once per visit", has(b, "2 stays") and has(b, "2 gains") and has(b, "repeats while standing: no (2 stays)") and has(b, "first after 0."), b)
	check("trips that held", has(lineOf(r, "  Teleport:"), "0 were pulled back within 1 s"), lineOf(r, "  Teleport:"))
	check("watching sends nothing", #w.log == 0, #w.log)
end

do -- a spot that gives nothing, and a value that also rises elsewhere
	local w = world("deaf", { ["stats/cash"] = 5 })
	local C, on = w.Ctx, false
	C.ticker("server", 1, function() if on then w.set("stats/rebirths", w.get("stats/rebirths") + 1) end end)
	local where = "Daily"
	C.job("stand", 1, function() C.stand(where) return true end)
	w.start() w.step(12)
	check("spot: not a problem yet", #C.problems() == 0, C.problems()[1])
	w.step(15)
	check("problem: standing for nothing", has(C.problems()[1], "standing at Daily pad for 2") and has(C.problems()[1], "without getting anything"), C.problems()[1])
	where = "Rebirth" w.step(4)
	on, where = true, "Daily" w.step(5)
	where = "Rebirth" w.step(5)
	local r = report(w)
	check("spot: nothing happened", has(lineOf(r, "  Daily pad:"), "nothing in 2 stays"), lineOf(r, "  Daily pad:"))
	check("spot: rose while nobody stood there", has(lineOf(r, "  Rebirth pad:"), "rose 1 times while nobody stood there"), lineOf(r, "  Rebirth pad:"))
end

do -- teleports that get pulled back
	local w = world("pull")
	local C, step, pullAt = w.Ctx, 0, nil
	local nextStep = 0
	C.job("go", 1, function()
		if w.now() < nextStep then return true end
		nextStep = w.now() + 3
		step += 1
		if step == 1 then C.goTo(Vector3.new(50, 0, -60)) elseif step == 2 then pullAt = w.now() + 0.5 C.goTo(Vector3.new(150, 0, -60)) end
		return true
	end)
	C.ticker("server", 0.1, function() if pullAt and w.now() >= pullAt then pullAt = nil w.root.CFrame = CFrame.new(50, 3, -60) end end)
	w.start() w.step(8)
	C.CFG.Move = "Walk"
	w.run(function() C.goTo(Vector3.new(60, 0, -60)) end)
	w.step(4)
	local r = report(w)
	check("trips: pulled back later", has(lineOf(r, "  Teleport:"), "2 trips, 0 ended more than 8 studs off, 1 were pulled back within 1 s, 1 held"), lineOf(r, "  Teleport:"))
	check("trips: where it happened", string.find(r, "trip of 100 studs to 150, %-?%d+, %-60, 1 s later 100 studs off") ~= nil, r)
	check("trips: on foot is counted apart", has(lineOf(r, "  Walk:"), "1 trips"), r)
end

do -- the report file: every 60 s of running, at the end, not when switched off
	local w = world("file", { ["stats/cash"] = 5 })
	w.step(100)
	check("report: nothing before the first start", w.files[REPORT] == nil)
	check("save now: says why not", option(w, "Save report now").fn() == "Nothing to report yet, press START first")
	w.start() w.step(50)
	check("report: not yet", w.files[REPORT] == nil)
	w.step(15)
	check("report: after 60 s", has(w.files[REPORT], "ran 1m00s of 2m"), w.files[REPORT])
	w.set("upgrades/Value", 1) zones = { Desert = true }
	w.step(2)
	w.Farm.stop()
	check("report: no older one to keep", w.files[T.GAME.slug .. "_report_last.txt"] == nil)
	check("report: at the end", has(w.files[REPORT], "Value: 1 1m0") and has(w.files[REPORT], "zone: Desert 1m0"), w.files[REPORT])
	check("report: clock time of the run", string.find(w.files[REPORT], "rebirth 0 from %d+s %(%d%d:%d%d:%d%d%)") ~= nil and has(w.files[REPORT], "since it was loaded at 20"), w.files[REPORT])
	check("report: whole file", string.sub(w.files[REPORT], -6) == "== end")
	check("stop still stops", w.Farm.alive == false and w.Farm.running == false)
	local text = w.files[STATUS]
	w.step(30)
	check("nothing is written after the unload", w.files[STATUS] == text)

	local again = world("again", { ["stats/cash"] = 5 }, { files = { [REPORT] = "first run" } })
	again.start() again.step(130)
	check("report: the last one is kept once", again.files[T.GAME.slug .. "_report_last.txt"] == "first run" and has(again.files[REPORT], "ran 2m"), again.files[T.GAME.slug .. "_report_last.txt"])

	local off = world("off", { ["stats/cash"] = 5 })
	off.Ctx.set("Report", false)
	off.start() off.step(70)
	check("off: requests pass", off.Ctx.fire("Click") == true and #off.sent("Click") == 1)
	off.Farm.stop()
	check("off: no report, no history", off.files[REPORT] == nil and off.files[HISTORY] == nil and row(off) == "off")
	check("off: the status goes on", has(off.files[STATUS], "phase: "))
end

do -- a file that cannot be written, a game whose functions break: the farm does not notice
	local w = world("disk", { ["stats/cash"] = 5 }, { env = { writefile = function(p) if p ~= T.GAME.slug .. "_settings.json" then error("disk full") end end } })
	w.start() w.step(130)
	local log = table.concat(w.Ctx.LOG, "\n")
	check("disk: said once per file", count(log, "cannot write " .. STATUS) == 1 and count(log, "cannot write " .. REPORT) == 1, log)
	check("disk: the farm goes on", w.Farm.running and w.Ctx.stats.errors == 0)

	local b = world("broken", { ["stats/cash"] = 1e6 }, { server = true })
	local C = b.Ctx
	local val = C.val
	b.start() b.step(1)
	C.val = function() error("boom") end
	C.REPORT.spots[1].at = function() error("boom") end
	check("broken: requests still go out", C.fire("Click") == true and #b.sent("Click") == 1)
	b.step(20)
	check("broken: no farm errors, the row still works", C.stats.errors == 0 and has(row(b), "sent"), table.concat(C.LOG, "\n"))
	C.val = val
	b.Farm.stop()
	check("broken: stop still works", b.Farm.alive == false)
	check("broken: its own errors are in both files", has(b.files[REPORT], "errors in this report") and has(b.files[STATUS], "errors in the report itself"), b.files[REPORT])
end

do -- worst case: everything ignored many times, many resets. Still short, no names
	local w = world("big", { ["stats/cash"] = 1e6 }, { onAsk = function() return false end })
	local C = w.Ctx
	w.start() w.step(1)
	for i = 1, 60 do C.ask("BuyUpgrade", "Kind" .. i) C.heard("Tester can not buy number " .. i) w.step(0.3) end
	for e = 0, 40 do
		w.set("stats/rebirths", e)
		for t = 1, 13 do w.set("upgrades/Value", t) w.set("upgrades/Speed", t * 5) w.step(1) end
	end
	local r = report(w)
	local n = #string.split(r, "\n")
	check("report: under 200 lines", n < 200 and n > 90, n)
	for _, h in { "Problems", "Milestones", "Requests", "Ignored or late requests", "Spots", "Movement", "Messages the server showed" } do check("heading: " .. h, has(r, "\n== " .. h), r) end
	check("report: no name", not has(r, "Tester"))
	check("report: no errors of its own", not has(r, "errors in this report"), lineOf(r, "errors in this report"))
	check("status: short enough to read often", #w.files[STATUS] < 12000, #w.files[STATUS])
end

do -- history: a night with restarts
	local function lines(w) local out = {} for _, l in string.split(w.files[HISTORY] or "", "\n") do if l ~= "" then table.insert(out, l) end end return out end
	local w = world("history", { ["stats/cash"] = 1e200, ["stats/rebirths"] = 3, ["upgrades/Value"] = 12 })
	w.step(5)
	check("history: nothing before the start", w.files[HISTORY] == nil)
	w.start() w.step(6)
	check("history: start line", #lines(w) == 1 and string.find(lines(w)[1], "^%d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d | rebirth 3 | farm started | Cash 1%.00e200$") ~= nil, w.files[HISTORY])
	w.set("upgrades/Speed", 4) w.step(6)
	check("history: below its step is no milestone", #lines(w) == 1, w.files[HISTORY])
	-- a rebirth takes cash and levels, then they come back
	w.set("stats/cash", 0) w.set("upgrades/Value", 0) w.set("stats/rebirths", 4) w.step(1.5)
	check("history: a rebirth with the cash before it", has(lines(w)[2], "| rebirth 4 | rebirth 4 | Cash 1.00e200"), w.files[HISTORY])
	w.step(5)
	for t = 1, 3 do w.set("upgrades/Value", t) w.step(1) end
	zones = { ["Crimson Forest"] = true } w.set("upgrades/Value", 0) w.step(1)
	for t = 1, 4 do w.set("upgrades/Value", t) w.step(1) end
	local text = w.files[HISTORY]
	check("history: each milestone once per run", count(text, "| Value 1 |") == 1 and count(text, "| Value 3 |") == 1 and count(text, "| Value 4 |") == 1 and count(text, "zone Crimson Forest") == 1, text)
	check("news: the last one is in the status", has(lineOf(w.Ctx.statusText(), "Last news: "), "Value 4"), lineOf(w.Ctx.statusText(), "Last news: "))
	w.Ctx.setRunning(false) w.step(1)
	check("history: stop line", has(lines(w)[#lines(w)], "farm stopped"), w.files[HISTORY])
	w.Ctx.setRunning(true) w.step(1)
	w.set("upgrades/Value", 0) w.step(0.5)
	local before = #lines(w)
	w.Farm.stop() w.Farm.stop()
	check("history: one stop line", #lines(w) == before + 1 and has(lines(w)[before + 1], "farm stopped"), w.files[HISTORY])

	local again = world("history 2", { ["stats/cash"] = 1e90, ["stats/rebirths"] = 4 }, { files = { [HISTORY] = w.files[HISTORY] } })
	zones = { ["Crimson Forest"] = true }
	again.start() again.step(6)
	for t = 1, 5 do again.set("upgrades/Value", t) again.step(1) end
	zones = { ["Crimson Forest"] = true, Ice = true } again.step(1.2)
	local l = lines(again)
	check("history: after a restart only what is really new", #l == before + 4 and has(l[before + 2], "farm started") and has(l[before + 3], "| Value 5 |") and has(l[before + 4], "| zone Ice |"), again.files[HISTORY])
	check("history: no names", not has(again.files[HISTORY], "Tester"))
	check("history: no errors in either run", not has(w.files[REPORT], "errors in this report") and not has(report(again), "errors in this report"))

	local broken = world("history broken", { ["stats/cash"] = 5 })
	broken.files[HISTORY] = 7 -- not a text: stands for a file that cannot be read
	broken.start() broken.step(6) broken.set("upgrades/Value", 1) broken.step(6)
	check("history: a file that cannot be read is left alone", broken.files[HISTORY] == 7, broken.files[HISTORY])
	check("history: the farm does not notice", broken.Ctx.stats.errors == 0)
end

do -- the state for the simulator
	local w = world("state", { ["stats/cash"] = 5, ["upgrades/Speed"] = 3 })
	w.step(39)
	check("state: not before 40 s", w.files[STATE] == nil)
	w.step(2)
	local s = serde.decode("json", w.files[STATE])
	check("state: without START, flat paths of Ctx.val", s["stats/cash"] == 5 and s["upgrades/Value"] == 0 and s["upgrades/Speed"] == 3, w.files[STATE])
	near("state: server time of the recording", s._written, w.time(), 2)
	for path in s do
		if path ~= "_written" then check("state: the simulator knows " .. path, G.paths[path] ~= nil) end
	end
	w.set("stats/cash", 6) w.step(200)
	check("state: not every minute", serde.decode("json", w.files[STATE])["stats/cash"] == 5 and w.files[T.GAME.slug .. "_state_prev.json"] == nil)
	w.step(100)
	check("state: every 5 min, the one before is kept", serde.decode("json", w.files[STATE])["stats/cash"] == 6 and serde.decode("json", w.files[T.GAME.slug .. "_state_prev.json"])["stats/cash"] == 5)
	w.Ctx.REPORT.record = { { "stats", "cash" }, "daily/at" }
	local said = option(w, "Save state now").fn()
	check("state: button", said == "2 values saved as " .. STATE, said)
	w.Ctx.REPORT.record = function() return { stats = { cash = w.Ctx.val("stats/cash"), big = { m = 1, e = 400 } } } end
	w.Ctx.REPORT.plain = function(t) return t.e and t.m .. "e" .. t.e end
	check("state: from a function, with the game's own numbers", w.Ctx.recordState() == 2 and serde.decode("json", w.files[STATE])["stats/big"] == "1e400", w.files[STATE])
	local before = w.files[STATE]
	w.Ctx.set("StateFile", false) w.set("stats/cash", 7) w.step(700)
	check("state: switched off", w.files[STATE] == before)
	check("state: the recorder of the autostart file has to end", type(w.genv.ScriptFarmRecorder) == "table")
end

do -- a wish from outside through the ask file
	local w = world("ask", { ["stats/cash"] = 5 })
	w.start() w.step(12)
	w.files[ASK] = "report and state\n"
	w.step(10.5)
	check("ask: done within 10 s", has(w.files[REPORT], "== end") and w.files[STATE] ~= nil and w.files[ASK] == "", w.files[ASK])
	w.files[REPORT] = nil
	w.step(20)
	check("ask: only once", w.files[REPORT] == nil)
end

do -- self-diagnosis
	local w = world("quiet", { ["stats/cash"] = 5 })
	w.Ctx.REPORT.quiet = 60
	w.start() w.step(55)
	check("quiet: not yet", #w.Ctx.problems() == 0, w.Ctx.problems()[1])
	w.step(20)
	check("quiet: nothing grew", string.find(w.Ctx.problems()[1] or "", "^nothing grew for 1m") ~= nil, w.Ctx.problems()[1])
	check("quiet: logged once", count(table.concat(w.Ctx.LOG, "\n"), "noticed: nothing grew") == 1)
	w.set("stats/cash", 10) w.step(8)
	check("quiet: gone when something grows", #w.Ctx.problems() == 0, w.Ctx.problems()[1])
	w.Ctx.setRunning(false) w.step(300)
	w.Ctx.setRunning(true) w.step(30)
	check("quiet: standing still on purpose does not count", #w.Ctx.problems() == 0, w.Ctx.problems()[1])

	local j = world("job", { ["stats/cash"] = 5 })
	j.errorsOk = true
	j.Ctx.job("eggs", 1, function() error("no egg here", 0) end)
	j.start() j.step(120)
	check("job: a job that throws", string.find(j.Ctx.problems()[1] or "", "^eggs failed %d times: .*no egg here$") ~= nil, j.Ctx.problems()[1])
	local line = lineOf(j.files[STATUS], "Problems: ")
	check("job: in the status file", has(line, "eggs failed") and has(line, "errors: "), line)

	local h = world("hang", { ["stats/cash"] = 5 })
	h.Ctx.job("eggs", 1, function() while true do h.Ctx.waitFor(function() return false end, 1) end end)
	h.start() h.step(100)
	check("stuck: not yet", #h.Ctx.problems() == 0, h.Ctx.problems()[1])
	h.step(60)
	check("stuck: a job that never comes back", has(table.concat(h.Ctx.problems(), "\n"), "has been busy for 2m"), h.Ctx.problems()[1])

	local d = world("body", { ["stats/cash"] = 5 })
	d.start() d.step(2)
	d.die(60) d.step(40)
	check("body: no character for long", has(table.concat(d.Ctx.problems(), "\n"), "no character for "), d.Ctx.problems()[1])
end

do -- buttons and options
	local w = world("options", { ["stats/cash"] = 5 }, { env = { setclipboard = false } })
	check("defaults", w.Ctx.CFG.Report == true and w.Ctx.CFG.ReportHistory == true and w.Ctx.CFG.StateFile == true and w.Ctx.CFG.StatusFile == true)
	local n = 0
	for _, o in w.Ctx.options do n += o.key == "StatusFile" and 1 or 0 end
	check("the status switch exists once", n == 1, n)
	w.Ctx.set("ReportHistory", false)
	w.start() w.step(6) w.set("upgrades/Value", 1) w.step(6)
	check("history off: no file", w.files[HISTORY] == nil and w.files[REPORT] == nil)
	check("save now", option(w, "Save report now").fn() == "Saved as " .. REPORT and has(w.files[REPORT], "Value 1"), w.files[REPORT])
	check("copy: says when it cannot", option(w, "Copy report").fn() == "Copying does not work here", option(w, "Copy report").fn())
	w.Ctx.set("ReportHistory", true)
	w.set("upgrades/Value", 2) w.step(6)
	check("history on again: from now on", has(w.files[HISTORY], "| Value 2 |") and not has(w.files[HISTORY], "| Value 1 |"), w.files[HISTORY])
	w.Ctx.set("Report", false)
	check("report off", option(w, "Save report now").fn() == "The run report is switched off")
	local c = world("copy", { ["stats/cash"] = 5 })
	c.start() c.step(2)
	check("copy", option(c, "Copy report").fn() == "Copied" and has(c.genv.clip, T.GAME.name .. " run report"))
	check("no errors of its own", not has(report(w), "errors in this report") and not has(report(c), "errors in this report"))
end
T.done("report")
