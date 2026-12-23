-- 80_brain: the pure planner first (one block per trap), then the part that asks 20_farm and stands at places
local T = require("../testlib").toy()
local check, near = T.check, T.near
local function world(opts)
	opts = opts or {}
	opts.parts = opts.parts or { "10_core.luau", "80_brain.luau" }
	return T.world(opts)
end
local w0 = world()
local L = w0.Logic
local function id(x) return x and x.id or "-" end

do -- eta
	check("already there", L.eta(5, 5, 0) == 0)
	check("no income", L.eta(0, 5, 0) == math.huge and L.eta(0, 5, nil) == math.huge and L.eta(0, 5, 0 / 0) == math.huge)
	near("plain", L.eta(10, 110, 4), 25)
	near("growing income is quicker", L.eta(0, 1e5, 2, 0.01), math.log(1 + 0.01 * 5e4) / 0.01, 1e-6) -- 621 s, not 50000
	check("growth is trusted for as long as it was seen, not longer", L.eta(0, 1e5, 2, 0.01, 100) > 10000 and L.eta(0, 1e5, 2, 0.01, 100) < 50000, L.eta(0, 1e5, 2, 0.01, 100))
	near("beyond 1e300", L.inSeconds(404, 402), 100, 1e-9)
	check("nothing and too much", L.inSeconds(-math.huge, 5) == 0 and L.inSeconds(9e9, 0) == 1e300 and L.inSeconds(5, -math.huge) == 1e300)
end

do -- payback
	near("payback", L.payback({ cost = 100, gain = 4 }), 25)
	near("the promise came true by half", L.payback({ cost = 100, gain = 4, slow = 2 }), 50)
	check("brings nothing", L.payback({ cost = 100, gain = 0 }) == math.huge and L.payback({ cost = 1, gain = -3 }) == math.huge)
end

do -- nextBuy
	local function buy(list, have, o) local p, why, target, wait = L.nextBuy(list, have, o) return id(p), why, id(target), wait end
	local a, why, target, wait = buy({ { id = "A", cost = 10, gain = 1, rate = 2 }, { id = "B", cost = 20, gain = 4, rate = 2 } }, 100)
	check("the one that pays back first", a == "B" and why == "buy", a)
	a, why, target, wait = buy({ { id = "A", cost = 1000, gain = 1, rate = 2 }, { id = "B", cost = 2000, gain = 4, rate = 2 } }, 0)
	check("nothing affordable: it says what it waits for", a == "-" and why == "save" and target == "A" and wait == 500, target .. " " .. wait)
	-- trap: the small one is always affordable and eats the money for the big one
	a, why, target = buy({ { id = "small", cost = 100, gain = 0.05, rate = 10 }, { id = "big", cost = 3000, gain = 30, rate = 10 } }, 150)
	check("a small buy that pays back late does not keep the big one away", a == "-" and target == "big", a)
	a = buy({ { id = "small", cost = 100, gain = 2, rate = 10 }, { id = "big", cost = 3000, gain = 30, rate = 10 } }, 150)
	check("a small buy that pays back before that day goes first", a == "small", a)
	-- trap: saving for ever
	a, why, target, wait = buy({ { id = "big", cost = 1e9, gain = 1e9, rate = 0 }, { id = "small", cost = 100, gain = 0.05, rate = 0 } }, 150)
	check("no income: what can be paid is bought", a == "small", a)
	a, why, target, wait = buy({ { id = "big", cost = 1e9, gain = 1e9, rate = 0 }, { id = "mid", cost = 200, gain = 1, rate = 0 } }, 150)
	check("no income and nothing affordable: no saving, but the next thing has a name", a == "-" and why == "none" and target == "mid" and wait == math.huge, why)
	a, why = buy({}, 1e9)
	check("empty list", a == "-" and why == "none")
	-- trap: a payback of 25 h and the money in hand. It lay there, and the panel said "no income"
	local long, better = { id = "long", cost = 90000, gain = 1, rate = 1 }, { id = "better", cost = 2e5, gain = 100, rate = 1 }
	a, why = buy({ long }, 1e5)
	check("25 h, but nothing else to buy: bought", a == "long" and why == "buy", why)
	a, why, target = buy({ long, better }, 1e5)
	check("something better within a day: saves for that", a == "-" and why == "save" and target == "better", target)
	a = buy({ long, better }, 1e5, { most = 1e7 })
	check("the limit can be moved", a == "long", a)
	a = buy({ long }, 1e5, { goal = 1e6, rate = 1 })
	check("a reset after it has paid back does not forbid it", a == "long", a)
	local p, w5, t5, at, skip = L.nextBuy({ long }, 1e5, { till = 36000 })
	check("a reset before that does", p == nil and w5 == "goal" and at == 36000 and skip == long, w5)
	local function text(t) t.left = t.left or 1 return L.planText(t) end
	check("text: the true reason", text({ why = "goal", skip = long, skipIn = 90000, wait = 36000 }) == "long pays back only in 25h00m, the reset comes in 10h00m", text({ why = "goal", skip = long, skipIn = 90000, wait = 36000 }))
	check("text: bought with a long payback", text({ why = "buy", buy = long }) == "long now, pays back only in 25h00m" and text({ why = "buy", buy = better }) == "better now", text({ why = "buy", buy = long }))
	check("text: no income only when there is none", text({ why = "none", skip = { id = "x", rate = 0 } }) == "no income for x" and text({ why = "none", skip = { id = "x" } }) == "waiting for the money for x"
		and text({ why = "none", skip = { id = "x", rate = 0, late = true } }) == "saving for x took too long, trying again later")
	check("text: nothing", text({ why = "none", left = 0 }) == "nothing left" and text({ why = "none", left = 2 }) == "what is left brings nothing" and text({ why = "goal", left = 0 }) == "nothing left before the reset")
	-- trap: buying until the reset that wipes it
	local list = { { id = "A", cost = 1000, gain = 1, rate = 100 } }
	a, why, target, wait = buy(list, 1000, { goal = 5000, rate = 100 })
	check("40 s before the reset nothing with 1000 s payback", a == "-" and why == "goal" and wait == 40, why)
	a = buy(list, 1000, { goal = 5e5, rate = 100 })
	check("but long before it", a == "A")
	a, why = buy(list, 6000, { goal = 5000, rate = 100 })
	check("the price of the reset is there: nothing else", a == "-" and why == "goal")
	a = buy(list, 1000, { goal = 5e5, rate = 0 })
	check("a goal without income does not block", a == "A")
	-- the rule itself: a buy goes first exactly when it does not delay the other one
	local r, wrong = Random and Random.new(3) or nil, 0
	math.randomseed(3)
	for _ = 1, 2000 do
		local rate, have = 1 + math.random() * 50, math.random() * 500
		local c, goal = { id = "c", cost = math.random() * have, gain = math.random() * 5 + 0.01, rate = rate }, have + 1 + math.random() * 5000
		local with, without = (goal - have + c.cost) / (rate + c.gain), (goal - have) / rate
		local bought = L.nextBuy({ c }, have, { goal = goal, rate = rate }) ~= nil
		if bought ~= (with < without) and math.abs(with - without) > 1e-9 then wrong += 1 end
	end
	check("2000 random cases: bought exactly when the goal comes sooner", wrong == 0, wrong)
end

do -- resetWorth
	local function reset(s) return L.resetWorth(s) end
	local yes, even, why, wait = reset({ mult = 1.5, regain = 104 })
	check("+50 % after 104 s of climbing is even after 312 s", yes and math.abs(even - 312) < 1e-9 and why == "worth it", even)
	yes, even, why = reset({ mult = 1.01, regain = 600, left = 3600 })
	check("trap, too early: 1 % for ten minutes of climbing is even after 17 h", not yes and why == "too early" and even > 60000, even)
	yes, even, why = reset({ mult = 1, regain = 1 })
	check("no gain", not yes and why == "no gain" and even == math.huge)
	yes = reset({ mult = 0 / 0, regain = 1 })
	check("junk is no reason to wipe everything", yes == false)
	yes = reset({ mult = 1.01, regain = 600, left = 3600, idle = true })
	check("the money buys nothing any more: any gain is right", yes == true)
	-- a gain that grows while you wait: Mutation in Rarity RNG, 60 s of climbing
	yes, even, why, wait = reset({ mult = 1.2, regain = 60, later = { { mult = 3, wait = 60 }, { mult = 3.2, wait = 600 } } })
	check("too early while waiting pays", not yes and why == "wait" and wait == 60, why)
	yes = reset({ mult = 10, regain = 60, later = { { mult = 11, wait = 60 }, { mult = 30, wait = 600 } } })
	check("and not too late either", yes)
	yes = reset({ mult = 2, regain = 0 })
	check("a reset that costs nothing", yes)
end

do -- two kinds of reset for the same money
	local small, big = { mult = 1.5, regain = 100, eta = 60 }, { mult = 10, regain = 1000, eta = 3000 }
	check("the small one first while the big one is far", L.pickReset({ big, small }) == 2 and L.pickReset({ small, big }) == 1)
	check("waiting counts, not only the climb", L.pickReset({ { mult = 10, regain = 100, eta = 3000 }, small }) == 2)
	check("the big one when it is near", L.pickReset({ small, { mult = 10, regain = 400, eta = 60 } }) == 2)
	check("what its section has decided goes first, none is none", L.pickReset({ small, { eta = 500 } }) == 2 and L.pickReset({}) == 0)
end

do -- pickStand
	local pick = L.pickStand
	local function P(name, cost, rate, slow, gain) return { id = name, cost = cost, rate = rate, slow = slow, gain = gain } end
	check("nothing there", pick({}, nil, 0) == nil and select(2, pick({}, "A", 99)) == "nothing to do")
	check("soonest done", pick({ P("A", 1000, 1), P("B", 100, 1) }, nil, 0) == "B")
	check("slow phases count: 100 s at full speed, dry nine tenths of the time", pick({ P("A", 100, 1, 10), P("B", 400, 1) }, nil, 0) == "B")
	check("worth counts", pick({ P("A", 100, 1, 1, 10), P("B", 50, 1) }, nil, 0) == "A")
	check("minimum stay", pick({ P("A", 1000, 1), P("B", 10, 1) }, "A", 5) == "A")
	check("after it the much better one", pick({ P("A", 1000, 1), P("B", 10, 1) }, "A", 31) == "B")
	check("a bit better is no reason to go", pick({ P("A", 1000, 1), P("B", 600, 1) }, "A", 999) == "A")
	check("done: left at once", pick({ P("A", 0, 1), P("B", 600, 1) }, "A", 1) == "B")
	check("closed: left at once", pick({ P("B", 600, 1) }, "A", 1) == "B")
	check("brings nothing", pick({ P("A", 10, 0) }, nil, 0) == nil)
	check("dry for a moment is no reason to leave within the stay", pick({ P("A", 10, 0), P("B", 10, 1) }, "A", 10) == "A")
	check("but after it", pick({ P("A", 10, 0), P("B", 10, 1) }, "A", 31) == "B")
	check("without an end the rate decides", pick({ P("A", nil, 1), P("B", nil, 3) }, "A", 60) == "B" and pick({ P("A", nil, 1), P("B", nil, 1.5) }, "A", 60) == "A")
	local name, why = pick({ P("A", 1000, 1), P("new", 50, nil) }, nil, 0)
	check("a place nobody has measured is tried when the known one is long", name == "new" and why == "measuring", name)
	check("not when the known one is nearly done", pick({ P("A", 20, 1), P("new", 50, nil) }, nil, 0) == "A")
	check("a place that stays unknown is left after its stay", pick({ P("A", 1000, 1), P("new", 50, nil) }, "new", 31) == "A")

	-- trap: hopping. Thorn is rich for a moment, dry for the next, as in Rarity RNG at 15:32. Oni runs all the time
	local function play(choose)
		local cur, since, changes, cash = nil, 0, 0, 5
		for t = 0, 1200 do -- 120 s in steps of 0.1 s
			local now = t / 10
			cash = cur == "Thorn" and math.max(0, cash - 1) or math.min(5, cash + 0.2)
			local list = { P("Oni", 1000, 1), P("Thorn", 1000, cash > 0 and 100 or 0.01) }
			local new = choose(list, cur, now - since)
			if new ~= cur then cur, since, changes = new, now, changes + 1 end
		end
		return changes
	end
	local naive = play(function(list) table.sort(list, function(a, b) return a.cost / a.rate < b.cost / b.rate end) return list[1].id end)
	local calm = play(pick)
	check("hopping: always to the fastest changes place all the time", naive > 50, naive)
	check("hopping: the stay keeps it to one change in 30 s", calm <= 5, calm)
end

local function buying(w) for _, r in w.Ctx.rows do if r.label == "Buying" then return r.fn() end end return nil end
-- the part that asks and stands -------------------------------------------------------------------------------------------
do -- no farming section: nothing to plan, nothing breaks
	local w = world()
	w.start() w.step(5)
	check("without offers", w.Ctx.goal() == "everything done" and w.Ctx.brain.refresh().why == "none" and w.Farm.job == "idle", w.Farm.job)
end
do -- offers, reserves, a wait that never ends
	local w = world({ set = { ["stats/cash"] = 500 } })
	local list = { { id = "small", cost = 100, gain = 0.05, rate = 10 }, { id = "big", label = "Big one", cost = 3000, gain = 30, rate = 10 } }
	local goal, reset = nil, nil
	w.Ctx.offers = function() return { list = list, have = w.Ctx.num("stats/cash"), rate = 10, goal = goal, reset = reset } end
	w.start() w.step(1)
	local p = w.Ctx.brain.refresh()
	check("saves for the big one", p.why == "save" and p.target.id == "big" and p.wait == 250, p.why)
	check("the goal has a name", w.Ctx.goal() == "Big one: 500 of 3K (about 4m10s)", w.Ctx.goal())
	check("others leave that money alone", w.Ctx.canSpend("stats/cash", 100) == false and w.Ctx.canSpend("stats/cash", 4) == true)
	check("half a second later still the same plan", w.Ctx.brain.refresh().target.id == "big")
	w.step(540)
	check("twice the time and still not there: the small one gets its turn", w.Ctx.brain.refresh().buy ~= nil and w.Ctx.brain.refresh().buy.id == "small", w.Ctx.brain.refresh().why)
	check("said once in the log", string.find(table.concat(w.Ctx.LOG, "\n"), "saving for big takes too long", 1, true) ~= nil)
	list = { list[2] }
	w.step(1)
	check("and the panel says why nothing is saved for", buying(w) == "saving for Big one took too long, trying again later", buying(w))
	w.step(900)
	w.set("stats/cash", 3000)
	w.step(1)
	check("later it counts in full again", w.Ctx.brain.refresh().buy.id == "big")
	w.Ctx.reserve("potion", "stats/cash", function() return 2950 end)
	w.step(1)
	check("what another section keeps back is not spent", w.Ctx.brain.refresh().buy == nil, id(w.Ctx.brain.refresh().buy))
	w.Ctx.reserves.potion = nil
	-- resets
	list, goal, reset = {}, { label = "Rebirth 1", key = "cash", cost = 2500 }, { mult = 1.01, regain = 600, left = 3600 }
	w.step(1)
	check("a reset that is not worth it is no goal", w.Ctx.brain.refresh().reset == false and w.Ctx.brain.refresh().resetWhy == "too early")
	reset = { mult = 1.5, regain = 100 }
	w.step(1)
	check("one that is", w.Ctx.brain.refresh().reset == true and w.Ctx.goal() == "Rebirth 1: 3K of 2.5K (ready)", w.Ctx.goal())
	goal.cost = 1e5
	w.step(1)
	check("not affordable yet", w.Ctx.brain.refresh().reset == false and w.Ctx.brain.refresh().why == "goal")
	check("the price of the reset is kept too", w.Ctx.canSpend("stats/cash", 1000) == false)
end
local function plain(name, text) return { id = name, label = text, cost = 100, gain = 1 } end
local function gems(w, n) -- a second money
	w.inst("NumberValue", "gems", w.player.leaderstats, { Value = n })
	return w.Ctx.brain
end
do -- two sources, one money: one plan, each buys its own
	local w = world({ set = { ["stats/cash"] = 500 } })
	local B, C = w.Ctx.brain, w.Ctx
	local pets = { { id = "Speed", cost = 100, gain = 4 } }
	C.offer("farm", function() return { list = { { id = "Speed", cost = 100, gain = 1 } }, rate = 1 } end)
	C.offer("pets", function() return { list = pets, rate = 1 } end)
	w.start() w.step(1)
	check("the better one of both", B.buy("pets") ~= nil and B.buy("farm") == nil and B.refresh().buy.from == "pets")
	pets = {}
	w.step(1)
	check("then the other one", B.buy("pets") == nil and B.buy("farm").id == "Speed" and B.buy("nobody") == nil)
	C.offers = function() return { list = { { id = "old", cost = 10, gain = 9 } }, rate = 1 } end
	w.step(1)
	check("the short form is one more source", B.buy("offers").id == "old")
	C.offers = nil
	C.offer("farm", function() return { list = { { id = "new", cost = 100, gain = 1 } }, rate = 1 } end)
	w.step(1)
	check("the same name again replaces", #C.sources == 2 and B.buy("farm").id == "new")
	-- one that breaks
	C.offer("pets", function() return { list = { { id = "broken" } } } end)
	w.step(2)
	check("a source that fails does not stop the others", B.buy("farm") ~= nil and w.logged("an offer needs a cost and a gain: broken") == 1)
	w.errorsOk = true
end
do -- a source of the main money without a rate: the measured income, a potion left out
	local w = world({ set = { ["stats/cash"] = 0 } })
	local C, sum = w.Ctx, 0
	C.boost("potion", 5)
	C.ticker("pay", 0.5, function() w.set("stats/cash", w.get("stats/cash") + 50) end)
	C.offer("farm", function() return { list = { { id = "Big", cost = 1e5, gain = 1000 } } } end)
	w.start() w.step(40)
	sum = (1e5 - w.get("stats/cash")) / 20
	near("no rate given: 100 a second come in, 20 are planned with", C.brain.refresh().wait, sum, sum * 0.05)
end
do -- a second money: planned by itself
	local w = world({ set = { ["stats/cash"] = 50 } })
	local B, C = gems(w, 500), w.Ctx
	C.offer("farm", function() return { list = { plain("Speed", "Speed 2") }, rate = 1 } end)
	C.offer("luck", function() return { path = "stats/gems", list = { plain("Luck", "Luck 1"), { id = "Big", label = "Big luck", cost = 2000, gain = 1000 } }, rate = 2 } end)
	w.start() w.step(1)
	check("saves cash and buys nothing with it", B.buy("farm") == nil and B.refresh().target.id == "Speed" and B.refresh("stats/cash").why == "save")
	check("while gems are bought", B.buy("luck").id == "Luck" and B.refresh({ "stats", "gems" }).buy.id == "Luck")
	check("both are said", buying(w) == "saving for Speed 2, 50s; gems: Luck 1 now", buying(w))
	check("the goal is that of the main money", C.goal() == "Speed 2: 50 of 100 (about 50s)", C.goal())
	C.offer("luck", function() return { path = "stats/gems", list = { { id = "Big", label = "Big luck", cost = 2000, gain = 1000 } }, rate = 2 } end)
	w.step(1)
	check("what is saved for is kept in each money", B.refresh("stats/gems").why == "save" and not C.canSpend("stats/gems", 100) and C.canSpend("stats/gems", 4) and not C.canSpend("stats/cash", 40))
	C.offer("luck", function() return { path = "stats/gems", list = { plain("Luck", "Luck 1") } } end)
	w.set("stats/cash", 500) w.player.leaderstats.gems.Value = 20
	w.step(1)
	check("nobody measured the second money: no false reason", buying(w) == "Speed 2 now; gems: waiting for the money for Luck 1", buying(w))
	-- sold for Robux
	w.player.leaderstats.gems.Value = 5000
	C.offer("luck", function() return { path = "stats/gems", list = { plain("Luck", "Luck 1") }, rate = 2, goal = { label = "Gem reset", cost = 100, wipes = { "stats/cash" } } } end)
	w.step(1)
	check("before", B.due("luck") == true and B.buy("farm") == nil)
	C.premium["stats/gems"] = true
	w.step(1)
	check("premium money: no purchase and no reset, whatever a section offers", B.buy("luck") == nil and B.due("luck") == false and B.buy("farm") ~= nil)
	check("and it is said", string.find(buying(w), "gems: never spent, it is sold for Robux", 1, true) ~= nil, buying(w))
end
do -- a second kind of reset, paid with another money, that takes the cash too
	local w = world({ set = { ["stats/cash"] = 500, ["stats/rebirths"] = 3 } })
	local B, C = w.Ctx.brain, w.Ctx
	local eta = 200
	C.offer("farm", function() return { list = { { id = "Speed", cost = 100, gain = 1 }, { id = "Value", cost = 400, gain = 1 } }, rate = 10,
		goal = { label = "Rebirth 4", cost = 1e5 }, reset = { mult = 1.5, regain = 100 } } end)
	C.offer("prestige", function() return { path = "stats/rebirths", goal = { label = "Prestige 1", cost = 5, eta = eta, wipes = { "stats/cash" } }, reset = { mult = 5, regain = 900 } } end)
	w.start() w.step(1)
	check("far enough away: buys", B.buy("farm").id == "Speed" and not B.due("prestige") and not B.due("farm"))
	eta = 50
	w.step(1)
	check("50 s before it takes the cash: no payback of 100 s", B.buy("farm") == nil and B.refresh().why == "goal")
	check("with the reason", string.find(buying(w), "^Speed pays back only in 1m40s, the reset comes in 50s") ~= nil, buying(w))
	eta = 0
	w.set("stats/rebirths", 5)
	w.step(1)
	check("due, and only that one", B.due("prestige") and not B.due("farm") and B.refresh("stats/rebirths").reset == true and B.refresh().reset == false)
	C.offer("prestige", function() return nil end)
	w.set("stats/cash", 2e5)
	w.step(1)
	check("then the other one", B.due("farm") and not B.due("prestige"))
	-- the game is in the middle of a reset
	local flag = true
	C.resetFlag = function() return flag end
	w.step(1)
	check("while the game resets: no purchase, no reset", B.due("farm") == false and B.buy("farm") == nil and C.canSpend("stats/cash", 1) == false and buying(w) == "waiting for the game's reset", buying(w))
	check("but the goal stays on the panel", string.find(C.goal(), "Rebirth 4", 1, true) ~= nil, C.goal())
	flag = false
	w.step(1)
	check("and goes on after it", B.due("farm") and C.canSpend("stats/cash", 1))
	-- both for cash
	C.offer("ascend", function() return { goal = { label = "Ascend", cost = 1e5 }, reset = { mult = 10, regain = 100 } } end)
	w.step(1)
	check("two resets for the same money: the one with more growth", B.due("ascend") and not B.due("farm") and B.refresh().goal.label == "Ascend")
end
do -- a source that asks for the plan itself, and a game without a main currency
	local w = world({ set = { ["stats/cash"] = 500 } })
	w.Ctx.offer("farm", function() return { list = { plain("Speed", "Speed 2") }, rate = 1, goal = w.Ctx.brain.refresh().buy and { label = "R", cost = 1e9 } or nil } end)
	w.start() w.step(1)
	check("no endless circle", w.Ctx.brain.buy("farm") ~= nil and w.Ctx.goal() == "everything done")
	w.step(1)
	check("it got the plan of the look before", string.find(w.Ctx.goal(), "^R: 500 of 1B") ~= nil, w.Ctx.goal())
	local full = T.script({ "80_brain.luau" })
	local line = 'Ctx.MONEY = { path = { "stats", "cash" }'
	if string.find(full, line, 1, true) then
		w = world({ source = (string.gsub(full, T.plain(line), "local _ = { path = { 'x' }", 1)) })
		w.Ctx.spot({ name = "Pad", id = "Rebirth", count = function() return w.now() end })
		w.start() w.step(5)
		check("without Ctx.MONEY: stands, plans nothing", w.Ctx.MONEY == nil and #w.Ctx.off == 0 and w.Ctx.brain.cur == "Pad" and w.Ctx.brain.refresh().why == "none" and w.Ctx.goal() == "everything done")
		gems(w, 500)
		w.Ctx.offer("luck", function() return { path = "stats/gems", list = { plain("Luck", "Luck 1") } } end)
		w.step(1)
		check("but any money that is offered", w.Ctx.brain.buy("luck") ~= nil and w.Ctx.brain.refresh().buy.id == "Luck")
	end
end
do -- places
	local w = world()
	local count, changes, last = { A = 0, B = 0, Dead = 0 }, 0, nil
	local at = nil
	local need = { A = 2000, B = 6000 }
	for _, name in { "A", "B", "Dead" } do
		w.Ctx.spot({ name = name, count = function() return count[name] end, need = function() return need[name] and need[name] - count[name] or 500 end,
			go = function() at = name return true end })
	end
	local pace = { A = 1, B = 10, Dead = 0 }
	w.Ctx.ticker("server", 0.5, function()
		if at then count[at] += pace[at] * 0.5 end
		if at ~= last then changes, last = changes + 1, at end
	end)
	w.start()
	w.step(88)
	check("every place measured once, 30 s each", changes == 3 and count.A > 20 and count.B > 200, ("%d %s %s"):format(changes, count.A, count.B))
	w.step(150)
	check("then the one that is done first", at == "B" and changes == 4, at .. " " .. changes)
	check("a place that brings nothing is said once", select(2, string.gsub(table.concat(w.Ctx.LOG, "\n"), "Dead brings nothing", "")) == 1)
	check("phase and reason", w.Farm.phase == "standing at B" and w.Ctx.brain.why == "still the best", w.Farm.phase .. " / " .. w.Ctx.brain.why)
	w.step(600)
	check("B done: on to the rest at once", count.B >= 6000 and count.B < 6010 and at ~= "B", at)
	local busy = 0
	w.Ctx.job("trip", 300, function() if busy > 0 then busy -= 1 at = nil return true end return false end)
	w.step(400)
	local before = changes
	busy = 20
	w.step(10)
	check("a job with a smaller number goes first, then back to the same place", busy == 0 and at ~= nil and changes - before <= 2, changes - before)
	w.Farm.running = false
	before = count.A
	at = nil
	w.step(30)
	check("STOP: stands nowhere new", at == nil and count.A == before)
end
do -- a place that cannot be reached, a real pad, the switch
	local w = world()
	local tries = 0
	w.Ctx.spot({ name = "Locked", go = function() tries += 1 return false end })
	w.Ctx.spot({ name = "Pad", id = "Rebirth", count = function() return w.now() end })
	w.start()
	w.step(60)
	check("three tries, then two minutes without it", tries == 3, tries)
	check("the pad it is", w.Ctx.onPad("Rebirth") and w.Ctx.brain.cur == "Pad", tostring(w.Ctx.brain.cur))
	w.step(130)
	check("later again", tries > 3 and tries <= 6, tries)
	w.Ctx.CFG.AutoStand = false
	w.step(1)
	check("switched off", w.Ctx.brain.cur == nil and w.Farm.job == "idle", w.Farm.job)
end
T.done("brain")
