-- the engine of the script: server calls, jobs, movement, START / STOP / pause, anti AFK, settings, unload, second start.
-- Generic except for the block "the adapter of this game": keep the rest as it is in a new project
local T = require("../testlib").toy()
local roblox = require("@lune/roblox")
local CFrame, Vec, Enum = roblox.CFrame, roblox.Vector3, roblox.Enum
local F, check = T.F, T.check
local FILE, STATUS = T.GAME.slug .. "_settings.json", T.GAME.slug .. "_status.txt"
local BASE = 1797941806 -- every world starts at this os.time
local HOME = CFrame.new(0, 5, 0)

local function flat(a, b) return Vec.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end
local function world(name, opts)
	opts = opts or {}
	opts.name, opts.parts = name, opts.parts or {}
	return T.world(opts)
end
local function count(t) local n = 0 for _ in t do n += 1 end return n end
local function lines(C, text) local n = 0 for _, l in C.LOG do if string.find(l, text, 1, true) then n += 1 end end return n end
local function option(C, title) for _, o in C.options do if o.title == title then return o end end error("no option " .. title) end
local function row(C, label) for _, r in C.rows do if r.label == label then return r.fn() end end return nil end
local function countTaps(w)
	local taps = { n = 0 }
	w.service("UserInputService").InputBegan:Connect(function(input) if input.KeyCode == Enum.KeyCode.F15 then taps.n += 1 end end)
	return taps
end

do -- amounts and reading
	local w = world("amounts", { set = { ["stats/cash"] = 1500, ["upgrades/Speed"] = 3 } })
	local C, L = w.Ctx, w.Logic
	check("ctx up", C ~= nil and C.GAME.slug == T.GAME.slug and w.genv.ScriptFarm == w.Farm)
	check("val: table and text path", C.val({ "stats", "cash" }) == 1500 and C.val("stats/cash") == 1500 and C.val("upgrades/Speed") == 3)
	check("val: unknown path gives the default", C.val("stats/nope", 7) == 7 and C.val({ "a", "b" }) == nil and C.val("upgrades/Nope", 0) == 0)
	check("num", C.num({ "stats", "cash" }) == 1500 and C.num(5) == 5 and C.num("1.5K") == 1500 and C.num(nil, 3) == 3 and C.num(0 / 0) == 0 and C.num("1e500") == math.huge and C.num("-2K") == -2000 and C.num("junk") == 0)
	check("lg", math.abs(C.lg("1.5e404") - 404.176) < 1e-3 and C.lg(1000) == 3 and math.abs(C.lg("stats/cash") - 3.176) < 1e-3)
	check("lg of nothing", C.lg(0) == -math.huge and C.lg(-5) == -math.huge and C.lg(nil) == -math.huge and C.lg("junk") == -math.huge)
	check("gte", C.gte("1e404", "1e403") and not C.gte("1e403", "1e404") and C.gte(5, 5) and not C.gte(5, 6) and not C.gte(nil, 1) and C.gte("1e404", 5) and C.gte("1e404", "1e404"))
	for text, lg in { ["12,345"] = math.log10(12345), ["$1.5M"] = math.log10(1.5e6), ["3qa"] = -math.huge, ["2Qa"] = math.log10(2e15), ["7b"] = math.log10(7e9), ["0"] = -math.huge, ["1e+20"] = 20 } do
		check("text " .. text, L.parseLg(text) == lg or math.abs(L.parseLg(text) - lg) < 1e-9, L.parseLg(text))
	end
	check("texts", L.fmtLg(math.log10(1500)) == "1.5K" and L.fmtLg(417.2) == "1.58e417" and L.fmtLg(-math.huge) == "0" and L.fmtLg(0 / 0) == "-" and L.clock(3725) == "1h02m" and L.clock(math.huge) == "-")
	-- money kept back
	C.reserve("goal", { "stats", "cash" }, function() return 1000 end)
	check("spend: tiny is always fine", C.canSpend({ "stats", "cash" }, 15))
	check("spend: above the reserve", C.canSpend("stats/cash", 500))
	check("spend: into the reserve", not C.canSpend("stats/cash", 501) and not C.canSpend("stats/cash", 1501))
	check("spend: the bigger reserve counts", (function() C.reserve("more", "stats/cash", function() return "1.2K" end) return not C.canSpend("stats/cash", 400) and C.canSpend("stats/cash", 250) end)())
	C.reserve("more", "stats/cash", function() error("a broken goal") end)
	check("spend: a goal that fails blocks nothing", C.canSpend("stats/cash", 400))
	C.premium["stats/cash"] = true
	check("spend: never a currency that is sold for Robux", not C.canSpend({ "stats", "cash" }, 1))
	w.Farm.stop()
end

do -- the adapter of this game
	local w = world("adapter", { set = { ["stats/cash"] = 5 } })
	local C = w.Ctx
	check("the game's own price table", C.Game.Config.Upgrades.Speed.base == 10)
	local seen = {}
	C.watch({ "stats", "cash" }, function(v) table.insert(seen, v) end)
	C.watch("upgrades/Speed", function(v) table.insert(seen, "speed " .. v) end)
	w.set("stats/cash", 6)
	w.set("upgrades/Speed", 2)
	check("watch: hears a value and an attribute", seen[1] == 6 and seen[#seen] == "speed 2", table.concat(seen, ","))
	check("watch: nothing to watch", C.watch("nope/x", function() end) == nil)
	check("pads", C.pad("Daily") == w.workspace.Pads.Daily and C.pad("Nope") == nil)
	for _, p in C.PLACES do check("place " .. p.title, p.at ~= nil or C.pad(p.pad) ~= nil) end
	w.Farm.stop()
end

do -- the ALLOW list
	local w = world("allow")
	local C = w.Ctx
	check("BuyGems is not on the list", C.ALLOW.BuyGems == nil and w.replicated.Remotes:FindFirstChild("BuyGems") ~= nil)
	w.start()
	local sent, why = C.fire("BuyGems", 100)
	check("a purchase is refused", sent == false and why == "refused" and C.stats.refused.BuyGems == 1)
	for _ = 1, 20 do C.fire("BuyGems", 100) C.ask("BuyGems", 100) end
	w.step(1)
	check("refused: nothing goes out, one line in the log", #w.sent("BuyGems") == 0 and lines(C, "refused BuyGems") == 1 and C.stats.refused.BuyGems == 41, C.stats.refused.BuyGems)
	check("refused: names nobody knows", C.fire("Nope") == false and C.ask(nil) == nil and C.fire({}) == false)
	check("refused: an event is not a question and the other way round", C.fire("BuyUpgrade", "Speed") == false and C.ask("Click") == nil and #w.log == 0)
	C.ALLOW.Click.check = function(p) return type(p) == "table" and p.robux and "costs Robux" or nil end
	check("refused: a dear variant of a good call", C.fire("Click", { robux = true }) == false and lines(C, "refused Click: costs Robux") == 1)
	C.ALLOW.Click.check = function() error("x") end
	check("refused: when the check fails", C.fire("Click") == false)
	C.ALLOW.Click.check = nil
	check("sent", C.fire("Click") == true and #w.sent("Click") == 1 and C.stats.sent.Click == 1)
	sent, why = C.fire("Click")
	check("not faster than the gap", sent == false and why == "early" and #w.sent("Click") == 1 and C.stats.early.Click == 1)
	w.step(0.06)
	check("after the gap", C.fire("Click") == true)
	C.pressStart()
	sent, why = C.fire("Click")
	check("nothing goes out while stopped", sent == false and why == "stopped" and #w.sent("Click") == 2)
	check("status file: refusals are a problem", (function() w.step(11) return string.find(w.files[STATUS], "BuyGems refused 41x", 1, true) ~= nil end)(), w.files[STATUS])
	w.Farm.stop()
end

do -- answers and ignored calls
	local w = world("answers")
	local C = w.Ctx
	local reply = function() return true, "extra" end
	w.onAsk = function(...) return reply(...) end
	w.start()
	local a, b = C.ask("BuyUpgrade", "Speed")
	check("ask: the answer with everything in it", a == true and b == "extra" and w.sent("BuyUpgrade")[1][1] == "Speed")
	reply = function() return false end
	w.step(1)
	check("ask: no is an answer, and counted as ignored", C.ask("BuyUpgrade", "Speed") == false and C.stats.ignored.BuyUpgrade == 1)
	reply = function() coroutine.yield() end -- a server that never answers
	w.step(1)
	local t0 = w.now()
	local none, why = C.ask("BuyUpgrade", "Speed")
	check("ask: ends after 5 s", none == nil and why == "timeout" and w.now() - t0 >= 5 and w.now() - t0 < 5.2, tostring(why) .. " " .. w.now() - t0)
	reply = function() error("server error") end
	none, why = C.ask("BuyUpgrade", "Speed")
	check("ask: an error of the server ends nothing", none == nil and why == "error" and w.Farm.running and C.stats.errors == 1)
	w.errorsOk = true
	reply = function() return true end
	w.step(1)
	check("ask: goes on afterwards", C.ask("BuyUpgrade", "Speed") == true and lines(C, "ask BuyUpgrade failed") == 1)
	-- events have no answer: the value that has to change tells
	for _ = 1, 30 do C.fire("Click") w.step(1) end
	check("fire: ignored clicks are counted", C.stats.ignored.Click >= 5 and C.stats.sent.Click == 30, C.stats.ignored.Click)
	check("fire: and said once", lines(C, "the server ignores Click") == 1)
	local was = C.stats.ignored.Click
	w.onSend = function() w.set("stats/cash", w.get("stats/cash") + 1) end
	for _ = 1, 30 do C.fire("Click") w.step(1) end
	check("fire: accepted ones are not", C.stats.ignored.Click <= was + 1, C.stats.ignored.Click - was)
	w.Farm.stop()
end

do -- a call the game's library cannot write: that kind is not sent again, two kinds in a row stop the farm and the reason stays readable
	local w = world("broken")
	w.errorsOk = true
	local C, Farm = w.Ctx, w.Farm
	local REASON = "stopped: the game can no longer send, please rejoin"
	local calls, bad, later = 0, true, 0
	C.allow({ A = {}, B = {}, C = {} }, { fire = function() calls += 1 if bad then error("cannot write") end end })
	local boom = false
	C.job("first", 1, function()
		Farm.phase = "at work"
		if boom then
			boom, later = false, 0
			C.fire("A") C.fire("A")
			C.fire("B")
			C.waitFor(function() return false end, 5) -- a job that does not look
			Farm.phase = "going somewhere"
		end
		return false
	end)
	C.job("second", 2, function() later += 1 Farm.phase = "at the second job" return false end)
	w.start() w.step(2)
	check("halt: both jobs run", later > 10, later)
	boom = true
	w.step(2.5)
	check("halt: a broken kind goes out once", calls == 2, calls)
	check("halt: two kinds in a row stop the farm, while the job still runs", Farm.running == false and Farm.phase == REASON, Farm.phase)
	w.step(15)
	check("halt: the reason stays, no other job started", Farm.phase == REASON and Farm.job == "-" and later == 0, Farm.phase .. " " .. later)
	check("halt: in the status file", string.find(w.files[STATUS], "NOT running\nphase: " .. REASON, 1, true) ~= nil, string.sub(w.files[STATUS], 1, 200))
	local taps = countTaps(w)
	w.step(600)
	check("halt: no key taps, a new server is the way out", taps.n == 0 and C.CFG.StoppedAt == 0, taps.n)
	bad = false
	w.start() w.step(1)
	check("halt: START goes on", later > 3 and Farm.phase ~= REASON, Farm.phase)
	check("halt: another kind works", C.fire("C") == true)
	C.pressStart() w.step(3)
	check("halt: a later STOP is a plain one", Farm.phase == "stopped", Farm.phase)
	Farm.stop()
end

do -- jobs: order, one that fails, one section that cannot start
	local w = world("jobs")
	w.errorsOk = true
	local C = w.Ctx
	local order = {}
	for i, j in { { "late", 9 }, { "a", 5 }, { "b", 5 }, { "c", 5 }, { "first", 1 } } do C.job(j[1], j[2], function() if #order < 5 then table.insert(order, j[1]) end return false end) end
	w.start() w.step(0.3)
	check("jobs run by priority, equal ones as they came", table.concat(order, " ") == "first a b c late", table.concat(order, " "))
	check("nothing to do", w.Farm.job == "idle" and w.Farm.phase == "nothing to do")
	local tries, others, below = 0, 0, 0
	C.job("bad", 1, function() tries += 1 error("no such thing") end)
	C.job("good", 2, function() others += 1 return true end)
	C.job("below", 3, function() below += 1 return true end)
	w.step(120)
	check("a failing job is logged once and rests 5 s, 30 s, 5 min", lines(C, "no such thing") == 1 and tries == 3, lines(C, "no such thing") .. " " .. tries)
	check("the others go on", others > 500, others)
	check("a job that did something starts the round again", below == 0 and w.Farm.job == "good", below)
	C.part("70_event", function() local t = nil :: any; return t.x end)
	local loaded = false
	C.part("71_ok", function() loaded = true end)
	check("a broken section is named, the next one loads", C.off[1] == "event" and row(C, "Switched off") == "event" and loaded and w.Farm.alive, C.off[1])
	table.clear(C.off)
	local jobRan = 0
	C.ticker("sameName", 1, function() error("broken ticker") end)
	w.step(8)
	check("a broken ticker does not pause the job of the same name", C.try("sameName", function() jobRan += 1 return true end) == true and jobRan == 1)
	-- the log
	for _ = 1, 5 do C.log("the same") end
	check("log: the same text again is one line", lines(C, "the same") == 1 and string.find(C.LOG[#C.LOG], "the same (5 times)", 1, true) ~= nil, C.LOG[#C.LOG])
	for i = 1, 200 do C.log("line " .. i) end
	check("log: stays short", #C.LOG == 100)
	-- the game's reset flag
	local flag = true
	C.resetFlag = function() return flag end
	check("reset flag: trusted at first", C.resetting() == true)
	w.step(50) C.resetting()
	check("reset flag: still trusted", C.resetting() == true)
	w.step(20)
	check("reset flag: ignored after a minute", C.resetting() == false)
	flag = false C.resetting() flag = true
	check("reset flag: a new reset counts again", C.resetting() == true)
	w.Farm.stop()
end

do -- movement: pads, death, far trips
	local w = world("moves")
	local C = w.Ctx
	local got = {}
	local todo
	C.job("trip", 1, function() if todo then local f = todo todo = nil f() return true end return false end)
	local function run(f, seconds) todo = f w.step(seconds or 3) end
	w.start()
	run(function() got.stand = C.stand("Rebirth") end)
	check("stands on a pad", got.stand == true and C.onPad("Rebirth") and not C.onPad("Daily"), tostring(w.root.Position))
	check("feet on the ground, not in it", math.abs(w.root.Position.Y - (1.5 + 3)) < 0.01, w.root.Position.Y)
	for _, d in { { 8.5, true }, { 9.5, false } } do -- the server takes 10 studs, one is kept back
		w.root.CFrame = CFrame.new(60 + d[1], 1, 0)
		check("pad from " .. d[1] .. " studs", C.onPad("Rebirth") == d[2])
	end
	-- a pad that works by touch is a turned box
	C.padReach = nil
	local p = w.part("Turned", w.workspace.Pads, 100, 1, 100, 15, 1, 10)
	p.CFrame = CFrame.new(100, 1, 100) * CFrame.Angles(0, math.rad(70), 0)
	local function at(right, front)
		local q = p.Position + p.CFrame.RightVector * right + p.CFrame.LookVector * front
		w.root.CFrame = CFrame.new(q.X, q.Y + 3, q.Z)
		return C.onPad("Turned")
	end
	check("on the turned pad", at(0, 0) and at(6.8, 4.3) and at(-6.8, -4.3) and at(7.2, 0))
	check("beside the turned pad", not at(0, 5.5) and not at(7.8, 0) and not at(0, -7))
	p.Parent = nil
	check("a pad that is put away is not found, and found again", (function() local gone = C.pad("Turned") == nil p.Parent = w.workspace.Pads return gone and C.pad("Turned") == p end)())
	C.padReach = 10
	-- one-shot pads
	local pressed
	run(function() pressed = C.press("Daily", function() return w.now() % 1 > 0.5 end, 4) end)
	check("press: sees that it worked", pressed == true)
	run(function() local t0 = w.now() got.press, got.took = C.press("Daily", function() return false end, 4), w.now() - t0 end, 8)
	check("press: gives up", got.press == false and got.took > 4 and got.took < 6, got.took)
	run(function() got.touch = C.touch(w.workspace.Pads.Rebirth) end)
	check("touch", got.touch == true and flat(w.root.Position, Vec.new(60, 0, 0)) < 1)
	-- far away: in hops, and by the game's own teleport when it has one
	local far, hops, last = Vec.new(1500, 5, 0), 0, nil
	w.root.CFrame = HOME
	todo = function() got.far = C.travel(far) end
	for _ = 1, 120 do
		w.step(1 / 60)
		if last and flat(last, w.root.Position) > 1 then hops = math.max(hops, flat(last, w.root.Position)) end
		last = w.root.Position
	end
	check("travel: hops of at most 400 studs", got.far == true and flat(w.root.Position, far) < 1 and hops <= 401 and hops > 300, hops)
	local zones = {}
	C.zoneTeleport = function(zone, location) table.insert(zones, { zone, location, w.now() }) w.root.CFrame = CFrame.new(1490, 5, 0) return true end
	w.root.CFrame = HOME
	run(function() got.a = C.travel(far, "Desert", "Shop") got.b = C.goZone("Desert") end, 6)
	check("travel: by the game's teleport", got.a == true and #zones == 2 and zones[1][1] == "Desert" and zones[1][2] == "Shop", #zones)
	check("travel: the second trip waits for its turn instead of failing", got.b == true and zones[2][3] - zones[1][3] >= 1.45, #zones == 2 and zones[2][3] - zones[1][3])
	C.zoneTeleport = nil
	-- death
	local rounds = 0
	C.job("rounds", 0, function() rounds += 1 return false end)
	w.root.CFrame = HOME
	w.die(5)
	local before = rounds
	w.step(4)
	check("dead: no job runs", rounds <= before + 1 and w.Farm.phase == "waiting for the character" and C.character() == nil and C.goTo(far) == false, w.Farm.phase)
	w.step(3)
	run(function() got.again = C.stand("Rebirth") end)
	check("back: goes on with the new character", rounds > before + 5 and got.again == true and C.onPad("Rebirth"))
	w.root.Anchored = true -- the game holds the character: a cutscene, a trade
	check("held by the game: no teleport", C.goTo(Vec.new(0, 5, 0)) == false)
	w.Farm.stop()
end

do -- teleports that never stick: walking for five minutes, never after a few seconds, never saved
	local w = world("stick")
	local C, held = w.Ctx, true
	C.job("hop", 1, function() C.goTo(Vec.new(30, 2, 0)) return true end)
	local function hold(seconds)
		for _ = 1, seconds * 20 do
			if held then w.root.CFrame = HOME end
			w.step(0.05)
		end
	end
	w.start() hold(8)
	check("held for 8 s: still teleporting", C.moveMode() == "Teleport")
	hold(25)
	check("never sticks: walks", C.moveMode() == "Walk")
	C.saveSettings()
	check("the setting stays", C.CFG.Move == "Teleport" and string.find(w.files[FILE], '"Move"', 1, true) == nil, w.files[FILE])
	held = false
	w.step(310)
	check("teleports again after 5 minutes", C.moveMode() == "Teleport")
	w.Farm.stop()
	-- a nudge steps off the pad and back on purpose: that is not an undone teleport
	w = world("nudge")
	C = w.Ctx
	local nudges = 0
	C.job("nudge", 1, function()
		nudges += 1
		C.stand("Rebirth") C.nudge() C.stand("Rebirth")
		C.waitFor(function() return false end, 8)
		return true
	end)
	w.start()
	for _ = 1, 600 do
		w.step(0.1)
		if C.moveMode() == "Walk" then break end
	end
	check("nudging a dead pad never turns teleports off", nudges >= 5 and C.moveMode() == "Teleport", nudges)
	w.Farm.stop()
end

do -- STOP while a job is on its way: nothing moves the character, nothing is sent, the job ends
	local w = world("midway")
	local C, Farm = w.Ctx, w.Farm
	local todo, later = nil, 0
	C.job("trip", 1, function()
		if todo then
			local f = todo
			todo = nil
			f()
			return true
		end
		return false
	end)
	C.job("second", 2, function() later += 1 C.goTo(Vec.new(90, 5, -60)) return false end)
	local function stopIn(f, after) -- runs f as a job, presses STOP `after` seconds later: how far the character went from then on
		w.start() w.step(1)
		w.root.CFrame = HOME
		todo = f
		repeat w.step(1 / 60) until todo == nil
		w.step(after)
		C.pressStart()
		later = 0
		w.clear()
		local from, far = w.root.Position, 0
		for _ = 1, 300 do
			w.step(1 / 30)
			far = math.max(far, flat(w.root.Position, from))
		end
		return far
	end
	local got, took
	local far = stopIn(function()
		C.waitFor(function() return not Farm.running end, 5)
		local t0 = w.now()
		got = { C.goTo(Vec.new(50, 5, -60)), C.goTo(Vec.new(50, 5, -60), { exact = true }), C.touch(C.pad("Rebirth")), C.stand("Rebirth"), C.travel(Vec.new(1500, 5, 0)), C.goZone("Desert"),
			C.press("Rebirth", function() return false end, 4), C.fire("Click"), C.ask("Rebirth") or false }
		C.nudge()
		took = w.now() - t0
		Farm.phase = "going somewhere"
	end, 0.5)
	local yes = 0
	for i = 1, 9 do if got[i] ~= false then yes += 1 end end
	check("midway: the character stays where it is", far == 0, far)
	check("midway: every trip and every call says no", yes == 0, yes)
	check("midway: and none waits long", took < 1, took)
	check("midway: nothing is sent, no other job starts", #w.log == 0 and later == 0 and Farm.phase == "stopped", #w.log .. " " .. later .. " " .. Farm.phase)
	far = stopIn(function() C.nudge() end, 0.2)
	check("midway: a nudge does not jump back", far == 0, far)
	local press
	far = stopIn(function() local t0 = w.now() C.press("Daily", function() return false end, 60) press = w.now() - t0 end, 1)
	check("midway: waiting on a pad ends at once", far == 0 and type(press) == "number" and press < 2, press)
	-- on foot: the last order must be to stand still, or the character walks on for up to 8 s
	C.CFG.Move = "Walk"
	w.start() w.step(1)
	w.root.CFrame = HOME
	todo = function() C.goTo(Vec.new(150, 5, 0)) end
	w.step(2)
	check("midway: the character walks", w.root.Position.X > 10, w.root.Position.X)
	C.pressStart()
	w.step(0.3)
	local from = w.root.Position
	w.step(4)
	check("midway: STOP ends the walk", flat(from, w.root.Position) < 0.1, flat(from, w.root.Position))
	w.Farm.stop()
end

do -- STOP has to last: the settings file as the next server finds it, `away` seconds later. Its clock starts at BASE again
	local function nextServer(w, away)
		local HTTP = w.Ctx.HttpService
		local t = HTTP:JSONDecode(w.files[FILE])
		if t.StoppedAt then t.StoppedAt = t.StoppedAt - (w.now() - 1000) - away end
		return { [FILE] = HTTP:JSONEncode(t) }
	end
	local w = world("stay", { files = { [FILE] = '{"AutoStart":true,"StoppedAt":' .. BASE - 86400 .. ',"KeyOfAnotherSection":false}' } })
	local C = w.Ctx
	w.step(12)
	check("stop: one from yesterday does not count, and is gone", w.Farm.running and C.CFG.StoppedAt == 0, C.CFG.StoppedAt)
	check("status: time and running", string.find(w.files[STATUS], "^" .. T.plain(T.GAME.name .. " autofarm v" .. T.GAME.version) .. ", written %d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d, running for 10s\nphase: ") ~= nil and string.find(w.files[STATUS], "Problems: none", 1, true) ~= nil, w.files[STATUS])
	w.step(400)
	check("stop: nothing is noted while the farm runs", C.CFG.StoppedAt == 0)
	C.pressStart()
	check("stop: remembered at once", w.Farm.running == false and C.CFG.StoppedAt > 0 and C.HttpService:JSONDecode(w.files[FILE]).StoppedAt > 0)
	check("stop: a key of a section that did not load stays in the file", C.HttpService:JSONDecode(w.files[FILE]).KeyOfAnotherSection == false, w.files[FILE])
	w.step(12)
	check("status: says that nothing runs", string.find(w.files[STATUS], "NOT running\nphase: stopped", 1, true) ~= nil, string.sub(w.files[STATUS], 1, 120))
	w.step(2200)
	local second = world("stay2", { files = nextServer(w, 60) })
	second.step(5)
	check("stop: still holds after 37 minutes, on the next server", second.Farm.running == false and second.Farm.phase == "stopped", second.Farm.phase)
	second.step(1900)
	local third = world("stay3", { files = nextServer(second, 60) })
	third.step(5)
	check("stop: and on the server after that", third.Farm.running == false)
	third.Farm.stop()
	third = world("stay4", { files = nextServer(second, 1800) })
	third.step(5)
	check("stop: a new game half an hour later starts", third.Farm.running == true)
	third.Farm.stop() second.Farm.stop()
	C.pressStart()
	check("stop: START clears it", w.Farm.running == true and C.CFG.StoppedAt == 0 and C.stoppedByHand() == false)
	w.Farm.stop()
	local off = world("stay5", { files = { [FILE] = '{"StoppedAt":' .. BASE - 86400 .. "}" } })
	off.step(900)
	check("stop: without auto start an old one is not renewed", off.Ctx.CFG.StoppedAt == 0 and off.Farm.phase == "idle", off.Ctx.CFG.StoppedAt)
	off.Farm.stop()
end

do -- pause, and "wait while I move"
	local w = world("pause", { files = { [FILE] = '{"AutoStart":true}' } })
	local C = w.Ctx
	local rounds = 0
	C.job("count", 1, function() rounds += 1 return true end)
	local function roundsIn(s) local a = rounds w.step(s) return rounds - a end
	w.hum.MoveDirection = Vec.new(1, 0, 0)
	check("moving: ignored while the option is off", roundsIn(5) > 30)
	C.set("WaitWhileMoving", true)
	w.step(0.5)
	check("moving: the farm waits", roundsIn(5) == 0 and w.Farm.phase == "waiting while you move, goes on in 10s" and w.Farm.running and C.resting() == "Waiting, 10s left", w.Farm.phase)
	w.hum.MoveDirection = Vec.new(0, 0, 0)
	check("moving: until 10 s after the last step", roundsIn(9) == 0 and roundsIn(5) > 20 and C.resting() == nil)
	C.CFG.Move = "Walk"
	w.hum.MoveDirection = Vec.new(1, 0, 0)
	check("walking: the farm's own steps do not stop it", roundsIn(3) > 15)
	w.key("W", "down")
	w.step(0.5)
	check("walking: the keys do", roundsIn(3) == 0)
	w.key("W", "up")
	C.CFG.WaitWhileMoving, C.CFG.Move = false, "Teleport"
	local pause, line = option(C, "Pause the farm"), option(C, "Pause ends")
	C.set("PauseMinutes", 10)
	check("pause: starts", pause.fn() == "Paused for 10 minutes" and w.Farm.running == false and C.CFG.StoppedAt == 0 and string.find(w.files[FILE], '"PausedUntil":%d%d%d%d') ~= nil and C.resting() == "Paused, 10m00s left", C.resting())
	check("pause: nothing runs", roundsIn(300) == 0 and string.find(w.Farm.phase, "paused, goes on in ", 1, true) ~= nil and string.find(line.fn(), "^in [45]m") ~= nil, w.Farm.phase .. " " .. line.fn())
	w.step(305)
	check("pause: goes on by itself", w.Farm.running == true and C.CFG.PausedUntil == 0 and line.fn() == "not paused", line.fn())
	pause.fn() w.step(5) C.pressStart()
	check("pause: START ends it", w.Farm.running == true and C.CFG.PausedUntil == 0)
	C.pressStart()
	check("pause: STOP stays", w.Farm.running == false and pause.fn() == "The farm is not running")
	C.pressStart() pause.fn()
	check("pause: pressed again = stopped for good", pause.fn() == "Pause over, the farm stays stopped" and w.Farm.phase == "stopped" and C.CFG.StoppedAt > 0)
	w.step(700)
	check("pause: stopped for good", w.Farm.running == false)
	C.pressStart() pause.fn()
	local file = string.gsub(w.files[FILE], '"PausedUntil":%d+', '"PausedUntil":' .. BASE + 600)
	w.Farm.stop()
	local again = world("paused", { files = { [FILE] = file } })
	again.step(20)
	local held = again.Farm.running
	again.step(640)
	check("pause: holds on the next server, then the farm starts", held == false and again.Farm.running == true, tostring(held))
	again.Farm.stop()
	local plain = world("paused2", { files = { [FILE] = (string.gsub(file, '"AutoStart":true', '"AutoStart":false')) } })
	plain.step(700)
	check("pause: without auto start nothing starts by itself", plain.Farm.running == false and plain.Ctx.CFG.PausedUntil == 0)
	plain.Ctx.set("StatusFile", false)
	plain.files[STATUS] = nil
	plain.step(30)
	check("status file: can be switched off", plain.files[STATUS] == nil)
	plain.Farm.stop()
end

do -- anti AFK
	local w = world("afk")
	local C = w.Ctx
	local taps = countTaps(w)
	-- a client that counts by itself (seen in Rarity RNG): the first press opens 30 s, only the fourth one inside them reports activity
	local reports, last, gap, window, n = 0, w.now(), 0, -100, 0
	w.service("UserInputService").InputBegan:Connect(function()
		if w.now() - window >= 30 then window, n = w.now(), 0 end
		n += 1
		if n == 4 then
			reports += 1
			gap, last = math.max(gap, w.now() - last), w.now()
		end
	end)
	w.idle() w.step(600)
	check("afk: nothing before the first START", taps.n == 0 and C.afkTaps() == false, taps.n)
	last = w.now()
	w.start()
	for _ = 1, 60 do w.step(60) end
	check("afk: activity at least every 5 minutes", reports >= 13 and gap < 300, ("%d reports, longest gap %d s"):format(reports, gap))
	check("afk: the row counts what arrived", string.find(row(C, "Anti AFK"), "^(%d+) of %1 key taps arrived") ~= nil, row(C, "Anti AFK"))
	w.step(20) taps.n = 0
	w.idle() w.step(10)
	check("afk: Idled is answered with 5 taps", taps.n == 5, taps.n)
	w.typing = w.inst("TextBox", "Chat")
	taps.n = 0
	w.idle() w.step(500)
	check("afk: never while the player types", taps.n == 0, taps.n)
	w.typing = nil
	C.set("AntiAfk", false)
	w.idle() w.step(500)
	check("afk: can be switched off", taps.n == 0 and row(C, "Anti AFK") == "off", taps.n)
	C.set("AntiAfk", true)
	C.pressStart()
	w.step(500)
	check("afk: goes on after STOP", taps.n >= 10 and not w.Farm.running, taps.n)
	-- no key presses in this executor: the right click instead of them never comes while the player may be at the mouse
	w.service("VirtualInputManager")._p.SendKeyEvent = function() error("not here") end
	local clicks = function() return w.genv.virtualClicks or 0 end
	w.step(500)
	check("afk: no clicks after STOP", clicks() == 0, clicks())
	w.idle() w.step(10)
	check("afk: only when Roblox reports idling", clicks() == 5, clicks())
	w.start() w.step(250)
	check("afk: and while the farm runs", clicks() >= 10, clicks())
	w.Farm.stop()
	local after = world("afk2", { files = { [FILE] = '{"AutoStart":true,"StoppedAt":' .. BASE - 600 .. "}" } })
	taps = countTaps(after)
	after.step(500)
	check("afk: also on the server after a STOP", taps.n >= 5 and not after.Farm.running, taps.n)
	after.Farm.stop()
	-- a job that never comes back must not be kept alive by the key taps: the kick or the move to a new server starts everything fresh
	w = world("hang")
	taps = countTaps(w)
	local hang, stuck = false, nil
	w.Ctx.job("hang", 10, function() while hang do stuck = coroutine.running() coroutine.yield() end return false end)
	w.start() w.step(1500)
	check("hang: taps while all is well", taps.n >= 25, taps.n)
	hang = true
	w.step(1300)
	local before = taps.n
	w.step(1500)
	check("hang: no more taps, said once", taps.n == before and lines(w.Ctx, "stuck for 15 min") == 1, ("%d, then %d"):format(before, taps.n))
	hang = false
	w.run(stuck) w.step(600)
	check("hang: taps again when it comes back", taps.n > before, taps.n)
	w.Farm.stop()
end

do -- options and the settings file
	local n = 0
	local function load(text) n += 1 return world("set" .. n, { files = { [FILE] = text } }) end
	local w = load('{"OptA":false,"OptM":{"Oni":true},"Move":"Fly","PauseMinutes":9000,"AntiAfk":"yes","PausedUntil":"soon","Place":"Old place"}')
	local C = w.Ctx
	local heard, before = nil, #C.options
	C.option({ tab = "Upgrades", section = "S", kind = "toggle", key = "OptA", default = true, title = "A", changed = function(v) heard = v end })
	C.option({ tab = "Upgrades", section = "S", kind = "multi", key = "OptM", default = {}, title = "M" })
	C.option({ tab = "Upgrades", section = "S", kind = "choice", key = "Place", default = "", values = function() return { "" } end, title = "P" })
	check("option: a saved false wins over a default of true", C.CFG.OptA == false and #C.options == before + 3)
	check("option: a toggle is also in the list of toggles", C.toggles[#C.toggles].key == "OptA")
	check("option: multi stores what is off", C.allowed("OptM", "Oni") == false and C.allowed("OptM", "Basic") == true and C.allowed("Nothing", "x") == true)
	check("saved: a choice that is gone falls back", C.CFG.Move == "Teleport", C.CFG.Move)
	check("saved: a number stays on its slider", C.CFG.PauseMinutes == 120, C.CFG.PauseMinutes)
	check("saved: another type is ignored", C.CFG.AntiAfk == true and C.CFG.PausedUntil == 0)
	check("saved: a list made while playing keeps the name", C.CFG.Place == "Old place")
	check("set: tells the section and saves", C.set("OptA", true) == true and heard == true and string.find(w.files[FILE], '"OptA"', 1, true) == nil and string.find(w.files[FILE], '"OptM"', 1, true) ~= nil, w.files[FILE])
	check("set: refuses another type, an unknown key and a number that is none", C.set("OptA", "yes") == false and C.set("Nope", 1) == false and C.set("PauseMinutes", 0 / 0) == false and C.CFG.OptA == true)
	w.Farm.stop()
	local function kept(x) x.Ctx.saveSettings() return x.Ctx.HttpService:JSONDecode(x.files[FILE]) end
	w = load("{}")
	check("file: nothing but the version by default", count(kept(w)) == 1 and kept(w).SettingsVersion == 1, w.files[FILE])
	w.Ctx.set("Move", "Walk") w.Ctx.set("AntiAfk", false)
	check("file: what the player changed", count(kept(w)) == 3 and kept(w).Move == "Walk" and kept(w).AntiAfk == false, w.files[FILE])
	w.Ctx.set("Move", "Teleport")
	check("file: back to the default", kept(w).Move == nil)
	w.Ctx.option({ tab = "Upgrades", section = "S", kind = "multi", key = "List", default = {}, title = "L" })
	w.Ctx.option({ tab = "Upgrades", section = "S", kind = "slider", key = "Number", default = 20, min = 0, max = 100, title = "N" })
	w.Ctx.CFG.List.Oni = true -- the panel changes the list in place
	check("file: a changed list is in, the untouched number not", kept(w).List.Oni == true and kept(w).Number == nil, w.files[FILE])
	w.Farm.stop()
	w = load(w.files[FILE])
	w.Ctx.option({ tab = "Upgrades", section = "S", kind = "slider", key = "Number", default = 5, min = 0, max = 100, title = "N" })
	check("file: a better default reaches everybody, a key nobody knows yet stays", w.Ctx.CFG.Number == 5 and kept(w).List.Oni == true and kept(w).AntiAfk == false)
	local L = w.Logic
	w.Farm.stop()
	w = load("this is no JSON")
	check("file: a broken one is no reason not to start", w.Ctx ~= nil and w.Ctx.CFG.AntiAfk == true)
	w.Farm.stop()
	-- a key gets another meaning: each step once, in order, whatever the version field says
	local steps = { [2] = function(t) if t.Share == 20 then t.Share = nil end end, [3] = function(t) t.Third = true error("a bad step") end }
	local function migrated(t, version) L.migrate(t, version, steps) return t end
	check("migrate: an old value goes, another one stays", migrated({ Share = 20 }, 2).Share == nil and migrated({ Share = 2 }, 2).Share == 2)
	check("migrate: not again", migrated({ Share = 20, SettingsVersion = 2 }, 2).Share == 20)
	check("migrate: a broken version field or step", migrated({ Share = 20, SettingsVersion = "x" }, 3).Third == true and migrated({ Share = 20, SettingsVersion = -5 }, 2).Share == nil)
end

-- the assembled script as a function, to start it more than once in one world --------------------------------------------------------
local SCRIPT = T.script({ "10_core.luau" })
local START = "getgenv().start = function()\n" .. SCRIPT .. "\nend\n"

do -- unload and a second start
	local w = world("twice", { source = START, server = true, files = { [FILE] = '{"AutoStart":true}' } })
	local uis, cash = w.service("UserInputService"), w.player.leaderstats.Cash
	w.run(w.genv.start)
	local first = w.genv.ScriptFarm
	local old, ran, put, order = first.ctx, 0, 0, {}
	old.job("work", 1, function() ran += 1 return false end)
	old.ticker("beside", 1, function() ran += 1 end)
	old.cleanup(function() table.insert(order, "first") put += 1 end)
	old.cleanup(function() table.insert(order, "second") error("one that fails") end)
	local panels = 0
	old.uiDestroy = function() panels += 1 end
	w.step(5)
	check("first copy runs", first.running and ran > 20 and F.listeners(uis.InputBegan) == 1 and F.listeners(cash.Changed) == 1, ran)
	w.run(w.genv.start)
	local second = w.genv.ScriptFarm
	ran = 0
	check("second start: a new copy takes over", second ~= first and first.alive == false and first.running == false and second.alive)
	w.step(30)
	check("second start: the old one does nothing any more", ran == 0 and second.running, ran)
	check("second start: nothing is connected twice", F.listeners(uis.InputBegan) == 1 and F.listeners(cash.Changed) == 1 and F.listeners(w.player.Idled) == 1 and #old.conns == 0)
	check("second start: cleans up newest first, also after an error, and takes the panel down", table.concat(order, " ") == "second first" and put == 1 and panels == 1, table.concat(order, " "))
	local text = w.files[STATUS]
	second.stop() second.stop()
	w.files[STATUS] = nil
	w.step(300)
	check("unload: nothing is left", F.listeners(uis.InputBegan) == 0 and F.listeners(cash.Changed) == 0 and F.listeners(w.player.Idled) == 0 and w.files[STATUS] == nil and text ~= nil)
	-- a copy that still waits for the game while the next one starts
	local stats = w.player.leaderstats
	stats.Parent = nil
	w.run(w.genv.start)
	local third = w.genv.ScriptFarm
	w.run(w.genv.start)
	local fourth = w.genv.ScriptFarm
	w.step(2)
	check("waits for the player's data instead of reading zeros", fourth.alive and not fourth.running and #fourth.ctx.options < 8, #fourth.ctx.options)
	third.ctx.bind(uis.InputBegan, function() end) -- a section of the replaced copy that was on its way
	stats.Parent = w.player
	w.step(5)
	check("started while loading: only the last copy lives", third ~= fourth and not third.alive and not third.running and fourth.alive and fourth.running)
	check("started while loading: the other one left nothing", #third.ctx.conns == 0 and #third.ctx.jobs == 0 and F.listeners(uis.InputBegan) == 1, #third.ctx.conns)
	fourth.stop()
end

do -- a game that is not the one, or not the same any more
	local w = world("place", { source = START, place = 99 })
	w.run(w.genv.start)
	check("wrong place: nothing starts", w.genv.ScriptFarm == nil and string.find(w.warnings[1] or "", "wrong game: place 99", 1, true) ~= nil, w.warnings[1])
	-- without the adapter nothing works: the script stops by itself and says why where it can be read
	w = world("changed", { source = START })
	w.replicated.Remotes.Name = "Net"
	w.run(w.genv.start)
	w.step(40)
	local Farm = w.genv.ScriptFarm
	check("renamed folder: not started, and the file says why", Farm.alive == false and string.find(w.files[STATUS], "NOT running\nphase: not started: the game changed: .*Remotes") ~= nil, w.files[STATUS])
	check("renamed folder: nothing is left", #Farm.ctx.conns == 0 and #Farm.ctx.jobs == 0)
	-- an adapter without a main currency is not finished, but it starts
	local line = 'Ctx.MONEY = { path = { "stats", "cash" }, label = "Cash", resets = { "stats", "rebirths" } }'
	local full = T.script({ "10_core.luau" })
	local a, b = string.find(full, line, 1, true)
	if a then -- a project has its own line there
		w = world("no money", { source = string.sub(full, 1, a - 1) .. string.sub(full, b + 1) })
		local C = w.Ctx
		w.start() w.step(12)
		check("without Ctx.MONEY: starts and runs", C.MONEY == nil and w.Farm.alive and w.Farm.running and C.stats.errors == 0 and #C.off == 0, C.LOG[1])
		check("without Ctx.MONEY: the log and the short status have no money line", w.logged("loaded v" .. C.VERSION .. ": jobs none") == 1 and not string.find(w.files[STATUS], "Cash", 1, true) and string.find(w.files[STATUS], "\nProblems: none\n", 1, true) ~= nil, w.files[STATUS])
		w.Farm.stop()
	end
	-- one remote is gone: only that call is
	w = world("remote", { source = START, server = true })
	w.replicated.Remotes.ClaimDaily.Name = "ClaimDaily2"
	w.run(w.genv.start)
	w.step(12)
	local C = w.genv.ScriptFarm.ctx
	C.setRunning(true)
	check("renamed remote: the farm runs, that call is refused, the log says it", C.fire("ClaimDaily") == false and C.fire("Click") == true and lines(C, "the game changed, missing: ClaimDaily") == 1 and C.stats.missing[1] == "ClaimDaily" and C.stats.errors == 0, C.stats.errors)
	w.genv.ScriptFarm.stop()
end

do -- boosts that end
	local w = world("boost", {})
	local C = w.Ctx
	check("boost: none", C.boosted() == 1)
	C.boost("potion", 5, C.srvNow() + 10) C.boost("event", 2)
	check("boost: together", C.boosted() == 10, C.boosted())
	w.step(11)
	check("boost: over by itself", C.boosted() == 2, C.boosted())
	C.boost("event", nil) C.boost("junk", 0)
	check("boost: told that it is over", C.boosted() == 1, C.boosted())
	w.Farm.stop()
end

do -- texts of the options of these parts: short, known tabs, no doubles, no long dashes
	local w = world("texts", { parts = { "10_core.luau" } })
	local tabs, bad, seen = {}, {}, {}
	for _, g in w.Logic.TABS do for i = 2, #g do tabs[g[i][1]] = true end end
	for _, o in w.Ctx.options do
		local id = tostring(o.tab) .. "/" .. tostring(o.section) .. "/" .. tostring(o.title)
		if not tabs[o.tab] or not o.section or #string.split(o.title, " ") > 4 or #(o.hint or "") > 60 or seen[id] or string.find((o.title or "") .. (o.hint or ""), "\226\128") or (o.needs and type(w.Ctx.CFG[o.needs]) ~= "boolean") then
			table.insert(bad, id)
		end
		seen[id] = true
	end
	check("option texts", #bad == 0 and #w.Ctx.options >= 8, table.concat(bad, "; "))
	w.Farm.stop()
end
T.done("skeleton")
