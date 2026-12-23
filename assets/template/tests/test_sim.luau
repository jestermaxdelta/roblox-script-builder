-- The fake server (sim/server.luau): first single packets without a script, then the whole script plays until the third rebirth
local T = require("../testlib").toy()
local S = require("./toy/sim/server")
local G = T.G
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function world(set, opts)
	local w = T.world({ name = "sim", source = "return", set = set })
	local srv = S.attach(w, opts or { latency = 0.1 })
	return w, srv, w.replicated.Remotes
end
local function marks(list, text) -- how many packets were marked with these words
	local n = 0
	for kind, m in list do
		if string.find(kind, text, 1, true) then
			n += m.count
		end
	end
	return n
end
local function at(w, pad)
	w.root.CFrame = CFrame.new(G.PADS[pad] + Vector3.new(0, 3, 0))
end
local function ask(w, remote, ...) -- a call that waits, from a thread of the world
	local out = {}
	w.run(function(...)
		out.answer = remote:InvokeServer(...)
	end, ...)
	w.step(1)
	return out.answer
end

-- clicks: what one pays, and the limit
do
	local w, srv, R = world({ ["upgrades/Value"] = 3, ["stats/rebirths"] = 2 })
	R.Click:FireServer()
	T.check("nothing before the answer time is over", w.get("stats/cash") == 0)
	w.step(1)
	T.near("one click pays (1 + Value) * (1 + 0.5 * Rebirths)", w.get("stats/cash"), 8)
	T.near("the client sees it", w.player.leaderstats.Cash.Value, 8)
	for _ = 1, 50 do -- 5 s, 10 clicks a second, 2 count
		R.Click:FireServer()
		w.step(0.1)
	end
	T.check("only 2 clicks a second count", math.abs(w.get("stats/cash") / 8 - 12) <= 2, w.get("stats/cash") / 8)
	T.check("the others are noted", marks(srv.notes, "over the limit") >= 36, marks(srv.notes, "over the limit"))
	T.near("explain: what each source is worth", srv.explain("click")["upgrade Value"], 4)
	T.near("explain: rebirths", srv.explain("click").rebirths, 2)
	T.check("no violation", next(srv.violations) == nil)
end
-- a factor from outside the dump (pass, group, players online) counts and is named
do
	S.MEASURED.account = { { "click", "mul", 6.5, "players online" } }
	local w, srv, R = world()
	R.Click:FireServer()
	w.step(1)
	T.near("account factors count", w.get("stats/cash"), 6.5)
	T.near("and explain names them", srv.explain("click")["players online"], 6.5)
	S.MEASURED.account = {}
end
-- upgrades
do
	local w, srv, R = world({ ["stats/cash"] = 21 })
	T.check("bought", ask(w, R.BuyUpgrade, "Speed") == true and w.get("upgrades/Speed") == 1)
	T.near("paid", w.get("stats/cash"), 11)
	T.check("too dear: refused and marked", ask(w, R.BuyUpgrade, "Speed") == false and marks(srv.violations, "not affordable") == 1)
	T.check("unknown name", ask(w, R.BuyUpgrade, "Luck") == false and marks(srv.violations, "no such upgrade") == 1)
	w.set("stats/cash", 12)
	w.run(function() R.BuyUpgrade:InvokeServer("Speed") end)
	w.run(function() R.BuyUpgrade:InvokeServer("Speed") end)
	w.step(1)
	T.check("the same purchase sent twice: once done, once late", w.get("upgrades/Speed") == 2 and marks(srv.late, "not affordable") == 1, w.get("upgrades/Speed"))
end
-- rebirth and daily: distance, price, cooldown
do
	local w, srv, R = world({ ["stats/cash"] = 1e5, ["upgrades/Speed"] = 4 })
	T.check("rebirth from afar", ask(w, R.Rebirth) == false and marks(srv.violations, "Rebirth: too far") == 1)
	at(w, "Rebirth")
	T.check("rebirth", ask(w, R.Rebirth) == true and w.get("stats/rebirths") == 1)
	T.check("it wipes cash and upgrades", w.get("stats/cash") == 0 and w.get("upgrades/Speed") == 0)
	R.ClaimDaily:FireServer()
	w.step(1)
	T.check("daily from afar", marks(srv.violations, "ClaimDaily: too far") == 1)
	at(w, "Daily")
	R.ClaimDaily:FireServer()
	w.step(1)
	T.near("daily pays", w.get("stats/cash"), 500)
	R.ClaimDaily:FireServer()
	w.step(1)
	T.check("daily has a cooldown", marks(srv.violations, "cooldown") == 1 and w.get("stats/cash") == 500)
	T.near("time at the pads is counted", (srv.spots["Daily pad"] or 0) + (srv.spots["Rebirth pad"] or 0) + (srv.spots.elsewhere or 0), w.now() - srv.started, 0.01)
end
-- a purchase is always a violation and does nothing
do
	local w, srv, R = world()
	w.neverOk = true
	R.BuyGems:FireServer()
	w.step(1)
	T.check("purchases are marked", marks(srv.violations, "asks for a purchase") == 1)
end
-- the small server of gamelib.luau and this one follow the same rules
do
	local w, _, R = world({ ["upgrades/Value"] = 7, ["upgrades/Speed"] = 10 })
	local s = G.new()
	s.Value, s.Speed = 7, 10
	for i = 1, 600 do
		R.Click:FireServer()
		w.step(0.1)
		G.handle(s, "Click", {}, i * 0.1, nil)
	end
	T.check("same income as gamelib's rules", math.abs(w.get("stats/cash") / s.cash - 1) < 0.05, w.get("stats/cash") .. " against " .. s.cash)
end
-- start states: own SAVE, a live recording, unknown keys
do
	local w, srv = world({ ["stats/cash"] = 77, ["upgrades/Speed"] = 5 })
	local set, written, unknown = S.start(srv.save())
	T.check("save and load", set["stats/cash"] == 77 and set["upgrades/Speed"] == 5 and #unknown == 0)
	T.near("with the clock", written, w.time(), 1)
	set, written, unknown = S.start({ ["leaderstats/Cash"] = 9, ["@Upgrade_Value"] = 3, ["@Skin"] = "red", stats = { rebirths = 2 }, _written = 123 })
	T.check("a live recording", set["stats/cash"] == 9 and set["upgrades/Value"] == 3 and written == 123)
	T.check("nested tables", set["stats/rebirths"] == 2)
	T.check("unknown keys are named", unknown[1] == "@Skin" and #unknown == 1, table.concat(unknown, ","))
end
-- the whole script: three rebirths, no fault, never standing still
do
	local w = T.world({ name = "sim_play", parts = T.parts(90) })
	local srv = S.attach(w, { seed = 1 })
	w.start()
	local longest = 0
	while w.get("stats/rebirths") < 3 and w.now() - srv.started < 5 * 3600 do
		w.step(5)
		w.clear()
		longest = math.max(longest, srv.idle())
	end
	local hours = (w.now() - srv.started) / 3600
	T.check("three rebirths within 4 hours", w.get("stats/rebirths") >= 3 and hours < 4, ("%d after %.2f h"):format(w.get("stats/rebirths"), hours))
	T.check("never 10 minutes without progress", longest < 600, longest)
	T.check("no packet the server would refuse", next(srv.violations) == nil, next(srv.violations))
	T.check("nothing refused by the ALLOW list", next(w.Ctx.stats.refused) == nil, next(w.Ctx.stats.refused))
	T.check("no purchase", srv.packets.BuyGems == nil)
	T.check("the daily reward was taken", w.get("daily/at") > 0 and (srv.dailyOpen or 0) < 600, srv.dailyOpen)
	T.check("no click thrown away", marks(srv.notes, "over the limit") < 0.01 * srv.packets.Click, marks(srv.notes, "over the limit"))
	print(("   third rebirth after %.2f virtual hours"):format(hours))
end
-- run_sim.luau: the last line, going on from SAVE, same seed = same run, and it notices a script that does nothing
do
	local process, serde, fs = require("@lune/process"), require("@lune/serde"), require("@lune/fs")
	local function play(args, env)
		env.TOY = "1"
		local r = process.exec("lune", { "run", "sim/run_sim.luau", table.unpack(args) }, { cwd = T.ROOT, env = env })
		local line = string.match(r.stdout, "RESULT (%b{})")
		return line and serde.decode("json", line) or {}, r.stdout .. r.stderr
	end
	local file = "tests/_sim_save.json"
	local a, out = play({ "0.2" }, { SEED = "4", SAVE = file })
	T.check("run_sim: first rebirth", a.reached ~= nil and a.reached["Rebirth 1"] ~= nil, string.sub(out, -600))
	local b = play({ "0.2" }, { SEED = "4" })
	T.check("same seed, same run", a.final ~= nil and serde.encode("json", a) == serde.encode("json", b))
	local c = play({ "0.05", "1", file }, { SEED = "4" })
	T.check("goes on from the saved state", c.final ~= nil and c.final["stats/rebirths"] == a.final["stats/rebirths"] and c.final._written > a.final._written)
	local d = play({ "0.1" }, { STUCK = "2", PARTS = "10_core.luau" })
	T.check("a script that does nothing is stuck", (d.stuck or 0) >= 1, d.stuck)
	local e, text = play({ "0.1" }, { SET = "AutoBuy=false, RebirthHours=3" })
	T.check("SET: an option by its key, with its real type", e.final ~= nil and e.final["upgrades/Speed"] == 0 and string.find(text, "RebirthHours = 3", 1, true) ~= nil, string.sub(text, -300))
	for set, why in { ["AutoBuy=maybe"] = "takes a boolean", ["Nope=1"] = "no option Nope" } do
		local r, said = play({ "0.01" }, { SET = set })
		T.check("SET: " .. set .. " ends the run", r.final == nil and string.find(said, why, 1, true) ~= nil, string.sub(said, 1, 200))
	end
	fs.removeFile(T.ROOT .. file)
end
T.done("sim")
