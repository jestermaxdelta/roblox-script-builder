-- 20_farm: the formulas against the game's own rules, a whole rebirth on the toy server, and every way a job can go wrong
local T = require("../testlib").toy()
local check, near = T.check, T.near
local G = T.G
local C = G.config()
local PARTS = { "10_core.luau", "20_farm.luau", "80_brain.luau" }
local function world(opts)
	opts.parts = opts.parts or PARTS
	if opts.server == nil then opts.server = true end
	return T.world(opts)
end
local function said(w, text) return select(2, string.gsub(table.concat(w.Ctx.LOG, "\n"), text, "")) end
local L = world({}).Logic

do -- formulas: the same numbers as the server, at the start, in the middle, at the end
	for _, s in { { Speed = 0, Value = 0, Rebirths = 0 }, { Speed = 17, Value = 9, Rebirths = 1 }, { Speed = 50, Value = 50, Rebirths = 4 } } do
		local server = { Speed = s.Speed, Value = s.Value, rebirths = s.Rebirths }
		near("income", L.farmIncome(C, s), G.clickCap(server) * G.pay(server))
		near("clicks", L.farmClicks(s), G.clickCap(server))
		for _, o in L.farmOffers(C, s, 1, 1) do
			near("price of " .. o.id, o.cost, G.price(o.id, s[o.id]))
			local after = table.clone(server)
			after[o.id] += 1
			near("gain of " .. o.id, o.gain, G.clickCap(after) * G.pay(after) - G.clickCap(server) * G.pay(server))
		end
	end
	check("a full upgrade is no offer", #L.farmOffers(C, { Speed = 50, Value = 50, Rebirths = 0 }, 1, 1) == 0)
	check("one the player left out neither", #L.farmOffers(C, { Speed = 0, Value = 0, Rebirths = 0 }, 1, 1, { Speed = true }) == 1)
end

local START = { Speed = 0, Value = 0, Rebirths = 0 }
do -- the way ahead in numbers. These are the numbers of references/efficiency.md
	local planned, last = L.farmPlay(C, START, 0, 1e5)
	near("first rebirth after 606 s", planned, 606.1, 0.1)
	check("stops buying at the right moment", last.Speed == 39 and last.Value == 28, last.Speed .. "/" .. last.Value)
	-- against every plan "buy up to these two levels, then save": 2601 of them
	local function fixed(most)
		local s, have, t = table.clone(START), 0, 0
		while true do
			local rate, list = L.farmIncome(C, s), {}
			for _, c in L.farmOffers(C, s, rate, 1) do if s[c.id] < most[c.id] then table.insert(list, c) end end
			local pick, why, target, wait = L.nextBuy(list, have)
			if pick then
				have -= pick.cost
				s[pick.id] += 1
			elseif why == "save" and wait < L.eta(have, 1e5, rate) then
				t += wait
				have = math.max(have + rate * wait, target.cost)
			else
				return t + L.eta(have, 1e5, rate)
			end
		end
	end
	local best = math.huge
	for speed = 0, 50 do for value = 0, 50 do best = math.min(best, fixed({ Speed = speed, Value = value })) end end
	check("as fast as the best of them", planned <= best + 0.01, ("%s / %s"):format(planned, best))
	near("buying everything first costs 2.7 times as long", fixed({ Speed = 50, Value = 50 }), 1665, 5)
	near("not buying at all", L.eta(0, 1e5, L.farmIncome(C, START)), 50000)
	near("500 cash at the start save 51 s", planned - L.farmPlay(C, START, 500, 1e5), 50.6, 0.5)
	near("half of the promised income: twice the time", L.farmPlay(C, START, 0, 1e5, nil, 2), planned * 2, 1)
	check("no way: buying nothing at no income", L.farmPlay(C, START, 0, 1e5, nil, math.huge) == math.huge)
	local regain = L.farmPlay(C, { Speed = 0, Value = 0, Rebirths = 1 }, 0, 1e6, L.farmIncome(C, last))
	near("104 s of climbing after it", regain, 104, 1)
end

do -- a whole round on the server
	local w = world({})
	local seen, could = nil, 0
	w.start()
	w.step(60)
	local from = w.state.counted
	local g = w.Ctx.brain.refresh().goal
	near("after a minute the time shown is right within 5 %", g.eta, 501, 25)
	while w.get("stats/rebirths") == 0 and w.now() < 1700 do
		seen = { w.get("upgrades/Speed"), w.get("upgrades/Value") }
		could += G.clickCap(w.state)
		w.step(1)
	end
	local took = w.now() - 1000
	check("first rebirth as calculated (555 s with the daily reward)", took < 555.5 * 1.05, took)
	check("same levels as calculated", seen[1] >= 38 and seen[1] <= 40 and seen[2] >= 27 and seen[2] <= 29, seen[1] .. "/" .. seen[2])
	check("no click thrown away", w.state.ignored <= 2, w.state.ignored)
	near("and all that count were sent", (w.state.counted - from) / could, 1, 0.02)
	check("the daily reward first", #w.sent("ClaimDaily") == 1 and w.get("daily/at") > 0)
	check("one call for one rebirth", #w.sent("Rebirth") == 1)
	w.step(60)
	check("goes on right after it", w.get("upgrades/Speed") > 5, w.get("upgrades/Speed"))
	check("says what it does", w.Farm.phase == "clicking for Rebirth 2", w.Farm.phase)
	w.Farm.running = false
	w.clear()
	w.step(20)
	check("STOP: nothing is sent any more", #w.log == 0, #w.log)
end

do -- every switch
	local w = world({ set = { ["stats/cash"] = 2e5 } })
	for _, key in { "AutoClick", "AutoBuy", "AutoRebirth", "AutoDaily" } do w.Ctx.CFG[key] = false end
	w.start() w.step(30)
	check("all off: nothing is sent", #w.log == 0, #w.log)
	w.Ctx.set("AutoBuy", true)
	w.Ctx.set("UpgradesOff", { Speed = true })
	w.step(10)
	check("only the upgrade that is allowed", w.get("upgrades/Speed") == 0 and w.get("upgrades/Value") > 10, w.get("upgrades/Value"))
	w.Ctx.set("AutoRebirth", true)
	w.set("stats/cash", 2e5)
	w.step(5)
	check("rebirth switched on", w.get("stats/rebirths") == 1)
	w.Ctx.set("AutoDaily", true)
	w.step(5)
	check("daily switched on", w.get("daily/at") > 0)
	check("still no click", #w.sent("Click") == 0)
end

do -- too early: a rebirth that would not pay back in the time the player still wants to play
	local w = world({ set = { ["stats/cash"] = 1.2e6, ["stats/rebirths"] = 1, ["upgrades/Speed"] = 40, ["upgrades/Value"] = 20 } })
	w.Ctx.CFG.RebirthHours = 0.01
	w.start() w.step(3)
	check("too early: buys instead", w.get("stats/rebirths") == 1 and w.get("upgrades/Value") > 20, w.Ctx.brain.refresh().resetWhy)
	w.set("upgrades/Speed", 50)
	w.set("upgrades/Value", 50)
	w.set("stats/cash", 1.2e6)
	w.step(5)
	check("nothing left to buy: now it is right", w.get("stats/rebirths") == 2)
end

do -- the server refuses every buy: no hammering, and the rest goes on
	local w = world({ set = { ["stats/cash"] = 5e4 } })
	local calls = {}
	w.onAsk = function(name) if name == "BuyUpgrade" then table.insert(calls, w.now()) return false end return nil end
	w.start() w.step(120)
	check("refused buys rest longer and longer", #calls >= 4 and #calls <= 8, #calls)
	check("clicking goes on meanwhile", w.state.counted > 200, w.state.counted)
	check("the log says it", said(w, "changed nothing, next try in 5s") == 2 and said(w, "next try in 5m") >= 1, said(w, "changed nothing, next try in 5s"))
	w.onAsk = nil
	w.step(300)
	check("later it works again", w.get("upgrades/Speed") > 5)
end

do -- the answer says no, the state says yes (and nothing answers at all): the state counts
	local w = world({ set = { ["stats/cash"] = 5e4 } })
	w.onAsk = function(name, ...) G.server(w, name, { ... }) return nil end
	w.start() w.step(20)
	check("bought although no answer came", w.get("upgrades/Speed") + w.get("upgrades/Value") > 20 and said(w, "changed nothing") == 0)
end

do -- the rebirth pad does not work: the money must not lie there for ever
	local w = world({ set = { ["stats/cash"] = 3e5, ["upgrades/Speed"] = 10, ["upgrades/Value"] = 10, ["daily/at"] = 1797941800 } })
	w.onAsk = function(name, ...) if name == "Rebirth" then return false end return G.server(w, name, { ... }) end
	w.start() w.step(60)
	check("goes on buying while the rebirth rests", w.get("upgrades/Value") > 20, w.get("upgrades/Value"))
	check("few tries", #w.sent("Rebirth") >= 2 and #w.sent("Rebirth") <= 4, #w.sent("Rebirth"))
end

do -- daily: not while it cools down, and shortly before a rebirth it waits for the time after it
	local w = world({ set = { ["daily/at"] = 1797941806 - 86000 } })
	w.Ctx.CFG.AutoRebirth = false
	w.start() w.step(390)
	check("still cooling down", #w.sent("ClaimDaily") == 0)
	w.step(20)
	check("ready: one claim", #w.sent("ClaimDaily") == 1 and w.get("daily/at") > 1797941806)
	w = world({ set = { ["stats/cash"] = 5e4, ["upgrades/Speed"] = 39, ["upgrades/Value"] = 28 } })
	w.start() w.step(60)
	check("three minutes before the rebirth it waits", #w.sent("ClaimDaily") == 0 and w.get("stats/rebirths") == 0, w.Ctx.goal())
	w.step(140)
	check("and comes right after it", w.get("stats/rebirths") == 1 and #w.sent("ClaimDaily") == 1)
	w = world({ server = false })
	w.start() w.step(60)
	check("a claim nobody answers rests too", #w.sent("ClaimDaily") >= 2 and #w.sent("ClaimDaily") <= 4, #w.sent("ClaimDaily"))
end

do -- promise and reality: a server that counts only half of the clicks
	local w = world({ set = { ["upgrades/Speed"] = 39, ["upgrades/Value"] = 28, ["daily/at"] = 1797941800 } })
	local n = 0
	w.onSend = function(name, ...) if name == "Click" then n += 1 if n % 2 == 0 then return end end G.server(w, name, { ... }) end
	w.start() w.step(60)
	near("the measured rate is used", w.Ctx.farmRate(), 142.1, 8)
	near("and the time shown fits it", w.Ctx.brain.refresh().goal.eta, (1e5 - w.get("stats/cash")) / 142.1, 60)
	near("before anything is measured the formula counts", world({}).Ctx.farmRate(), 2)
end

do -- a potion of x5 for a minute: the plan goes on with the income that stays
	for _, told in { true, false } do
		local w = world({ set = { ["upgrades/Speed"] = 39, ["upgrades/Value"] = 28, ["daily/at"] = 1797941800 } })
		w.Ctx.CFG.AutoBuy, w.Ctx.CFG.AutoRebirth = false, false
		local ends = w.Ctx.srvNow() + 60
		w.onSend = function(name, ...)
			local before = w.get("stats/cash")
			G.server(w, name, { ... })
			if name == "Click" and w.time() < ends then w.set("stats/cash", before + 5 * (w.get("stats/cash") - before)) end
		end
		if told then w.Ctx.boost("potion", 5, ends) end
		local real = L.farmIncome(C, { Speed = 39, Value = 28, Rebirths = 0 })
		w.start() w.step(50)
		local during = w.Ctx.farmRate()
		if told then
			near("potion: the planned income is the one that stays", during, real, real * 0.05)
			w.step(40)
			near("and after it", w.Ctx.farmRate(), real, real * 0.05)
		else
			check("the trap: without Ctx.boost it reads five times as much", during > 4 * real, during)
		end
	end
end

do -- a call that never went out is no failed try
	local w = world({ set = { ["stats/cash"] = 5e4 } })
	w.Ctx.CFG.AutoRebirth, w.Ctx.CFG.AutoDaily = false, false
	w.Ctx.ALLOW.BuyUpgrade.gap = 1
	w.start() w.step(20)
	check("asked too early: simply asks again", #w.sent("BuyUpgrade") >= 15 and w.Ctx.stats.early.BuyUpgrade > 10 and said(w, "changed nothing") == 0, #w.sent("BuyUpgrade") .. " " .. said(w, "changed nothing"))
	w.Ctx.ALLOW.BuyUpgrade.check = function() return "it would cost Robux" end
	w.step(60)
	check("refused: rests for minutes, one line in the log", w.Ctx.stats.refused.BuyUpgrade == 2 and said(w, "changed nothing") == 0 and said(w, "refused BuyUpgrade") == 1, w.Ctx.stats.refused.BuyUpgrade)
	w.Ctx.ALLOW.BuyUpgrade.check = nil
	w.step(300)
	check("and then goes on", w.Ctx.stats.refused.BuyUpgrade <= 4 and #w.sent("BuyUpgrade") > 40, #w.sent("BuyUpgrade"))
	-- a place that cannot be reached
	w = world({})
	w.workspace.Pads.Daily.Parent = nil
	w.start() w.step(1)
	check("a pad that is gone: no waiting for an answer to nothing", said(w, "daily could not be reached") == 1)
	w.step(59)
	check("a pad that is gone: says so and rests", said(w, "daily could not be reached, next try in 5s") == 1 and said(w, "daily could not be reached, next try in 30s") == 1 and #w.sent("ClaimDaily") == 0 and w.state.counted > 50, said(w, "daily could not"))
end

do -- without the planner (its section could not start) the farm still plays
	local w = world({})
	w.Ctx.brain = nil
	w.start() w.step(120)
	check("buys the cheapest", w.get("upgrades/Speed") > 10 and w.get("upgrades/Value") > 5)
	check("no rebirth without a plan", #w.sent("Rebirth") == 0)
end

do -- the last question before every payment, here without the planner, which would ask too
	local w = world({ set = { ["stats/cash"] = 5e4 } })
	w.Ctx.brain = nil
	w.Ctx.reserve("potion", "stats/cash", function() return 1e9 end)
	w.start() w.step(20)
	local tiny = 5e4 / 100
	check("what another section keeps back is not spent", w.get("stats/cash") > 4e4 and #w.sent("BuyUpgrade") > 0 and G.price("Speed", w.get("upgrades/Speed")) > tiny * 0.8, w.get("stats/cash"))
	w = world({ set = { ["stats/cash"] = 5e4 } })
	w.Ctx.brain = nil
	w.Ctx.premium["stats/cash"] = true
	w.start() w.step(20)
	check("money that is sold for Robux is never spent", #w.sent("BuyUpgrade") == 0 and #w.sent("Click") > 0, #w.sent("BuyUpgrade"))
end

do -- what the pages Home and Progress show
	local w = world({ set = { ["stats/cash"] = 5e5, ["stats/rebirths"] = 1, ["upgrades/Speed"] = 12, ["upgrades/Value"] = 50 } })
	local goals, tiles = w.Ctx.home.goals(), w.Ctx.home.tiles()
	check("goals: the rebirth", goals[1].name == "Rebirth 2" and goals[1].what == "Cash" and goals[1].have == 5e5 and goals[1].need == 1e6 and goals[1].stops == nil)
	check("goals: the upgrades", #goals == 3 and goals[2].name == "Speed" and goals[2].have == 12 and goals[2].need == 50 and goals[3].have == 50)
	check("tiles", #tiles == 3 and tiles[1][2] == 1 and tiles[2][2] == "12 of 50" and tiles[3][2] == "50 of 50")
	w.Ctx.CFG.AutoRebirth = false
	check("switched off is said", w.Ctx.home.goals()[1].stops == "rebirths are switched off")
end

do -- dies on the way, comes back
	local w = world({})
	w.start() w.step(20)
	w.die(5)
	w.step(20)
	local cash = w.state.counted
	w.step(20)
	check("goes on after a death", w.state.counted > cash and w.Farm.job ~= "idle", w.Farm.job)
end
T.done("farm")
