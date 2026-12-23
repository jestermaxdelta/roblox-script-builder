--<<PURE
--[[ What to buy, where to stand, when to reset. Everything the farm could do next has one shape, { id, cost, gain, rate, slow }:
	         something to buy                             a place to stand at
	cost     price                                        amount still missing there (nil = no end, it always pays)
	gain     income a second it adds, by the formula      worth of being done there (nil = 1)
	rate     income a second of the money it costs        amount a second that comes in there, measured (nil = nobody knows yet)
	slow     promise / what really came in (nil = 1)      time over all / time at full speed: a place that runs dry is slow, not dead (nil = 1)
	One list = one kind of money, plain numbers. Beyond 1e300: divide by the income (Logic.inSeconds) and give rate = 1 ]]
Logic.PLAN = {
	most = 86400, -- what pays back later than this waits until nothing better is left. No hard limit: with one of 4 h Realty Empire grew x1.15 in 6 h, without x2.64 (calc)
	stay = 30, -- seconds a place is kept at least. Live without it: 229 changes of place in 120 s
	factor = 2, -- and then only left for one that is done in half the time
	travel = 3, -- seconds a change of place costs
	look = 10, -- a place nobody has measured is tried when the best known one needs more than so many stays
}
function Logic.inSeconds(lgAmount, lgRate) -- log10 amount and income -> the amount in seconds of income
	return lgAmount == -math.huge and 0 or 10 ^ math.clamp(lgAmount - lgRate, -300, 300)
end
-- Seconds until `need` is held. An income that grows gets there much sooner than need / rate says: grow = growth of the income a second
-- (0.01 = 1 %), seen = seconds it has grown like that. It is trusted for as long again, not longer
function Logic.eta(have, need, rate, grow, seen)
	if have >= need then
		return 0
	elseif rate == nil or not (rate > 0) then
		return math.huge
	end
	local t = (need - have) / rate
	if grow and grow > 1e-9 and t < math.huge then
		local quick, last = math.log(1 + grow * t) / grow, seen or math.huge
		if quick <= last then
			return quick
		end
		local up = math.exp(math.min(grow * last, 300))
		return last + (t - (up - 1) / grow) / up
	end
	return t
end
-- seconds until a buy has earned its price, with what it really brings, not with what it promises
function Logic.payback(c)
	return c.gain > 0 and math.max(0, c.cost) * (c.slow or 1) / c.gain or math.huge
end
--[[ The next buy. have = money that may be spent, o = { goal = amount saved for anyway (the price of the reset), rate = income for it,
	till = seconds until another reset takes this money, most = payback from which on a buy waits for better ones }
	The smallest (seconds until it can be paid + payback) wins, affordable or not. So nothing small that pays back late keeps the big one away,
	and whatever pays back before the big one can be paid still goes first: it brings that day closer. The same holds for the goal:
	a buy that has not paid back by then only delays it, or is wiped by it.
	Money that lies there earns nothing: when all that is left pays back later than `most`, it is bought all the same.
	returns buy or nil, why ("buy", "save", "goal", "none"), what is saved for, seconds until then, the best one that was refused (for the text) ]]
function Logic.nextBuy(list, have, o)
	o = o or {}
	local goalIn = math.min(o.goal and Logic.eta(have, o.goal, o.rate) or math.huge, o.till or math.huge)
	local best, score, wait, slow = nil, math.huge, math.huge, false
	local skip, skipScore = nil, math.huge
	for _, c in list do
		local back, w = Logic.payback(c), Logic.eta(have, c.cost, c.rate)
		local long = back > (o.most or Logic.PLAN.most)
		if w + back < goalIn then
			if best == nil or slow and not long or slow == long and w + back < score then
				best, score, wait, slow = c, w + back, w, long
			end
		elseif back < math.huge and (skip == nil or w + back < skipScore or w + back == skipScore and c.cost < skip.cost) then
			skip, skipScore = c, w + back
		end
	end
	if best and wait <= 0 then
		return best, "buy", nil, 0, nil
	elseif best then
		return nil, "save", best, wait, nil
	elseif goalIn < math.huge then
		return nil, "goal", nil, goalIn, skip
	end
	return nil, "none", skip, skip and Logic.eta(have, skip.cost, skip.rate) or math.huge, skip -- no income: say at least what comes next
end
-- Several resets paid with the same money, all of them worth it: list = { { mult, regain, eta = seconds until it can be paid }, ... }
-- The most growth a second wins, the waiting and the climb included. One without mult was decided by its section and goes first. returns the index
function Logic.pickReset(list)
	local at, best = 0, -1
	for i, r in list do
		local score = r.mult and math.log(r.mult) / math.max((r.regain or 0) + r.eta, 1) or 1e9 / (1 + r.eta)
		if score > best then
			at, best = i, score
		end
	end
	return at
end
-- The plan of one money in words. When nothing is bought it names the true reason: "no income" for a payback of 25 hours sent us looking in the wrong place
function Logic.planText(p)
	local function name(c)
		return tostring(c.label or c.id)
	end
	local s = p.skip
	if p.buy then
		local back = Logic.payback(p.buy)
		return name(p.buy) .. " now" .. (back > Logic.PLAN.most and ", pays back only in " .. Logic.clock(back) or "")
	elseif p.why == "premium" then
		return "never spent, it is sold for Robux"
	elseif p.why == "reset" then
		return "waiting for the game's reset"
	elseif p.why == "save" then
		return ("saving for %s, %s"):format(name(p.target), Logic.clock(p.wait))
	elseif s == nil then
		return p.left > 0 and "what is left brings nothing" or p.why == "goal" and "nothing left before the reset" or "nothing left"
	elseif p.why == "goal" and p.skipIn < math.huge then
		return ("%s pays back only in %s, the reset comes %s"):format(name(s), Logic.clock(p.skipIn), p.wait > 0 and "in " .. Logic.clock(p.wait) or "now")
	elseif s.late then
		return ("saving for %s took too long, trying again later"):format(name(s))
	end
	return s.rate == nil and "waiting for the money for " .. name(s) or "no income for " .. name(s)
end
--[[ Is a reset worth it now? s = { mult = income after it / income now (both with everything bought back), regain = seconds until the income is back
	where it is now, left = seconds the better income gets used (end of play, a bigger reset that wipes it; nil = no end),
	idle = true when the money buys nothing any more, later = { { mult, wait } } = what the reset gives when it waits so many seconds, for a gain that grows }
	Nothing comes in for `regain` seconds, then mult times as much: even after regain * mult / (mult - 1).
	A growing gain: the cycle with the most growth a second wins, ln(mult) / (regain + wait). Too early wastes the climbs, too late the time.
	returns yes, seconds until it has paid, why ("worth it", "no gain", "too early", "wait"), seconds to wait ]]
function Logic.resetWorth(s)
	if not (s.mult > 1) then
		return false, math.huge, "no gain", nil
	end
	local even = s.regain * s.mult / (s.mult - 1)
	if even > (s.left or math.huge) and not s.idle then
		return false, even, "too early", nil
	end
	local pace, wait = math.log(s.mult) / math.max(s.regain, 1), nil
	for _, l in s.later or {} do
		local p = math.log(l.mult) / math.max(s.regain + l.wait, 1)
		if p > pace then
			pace, wait = p, l.wait
		end
	end
	if wait then
		return false, even, "wait", wait
	end
	return true, even, "worth it", nil
end
-- how good a place is. With an end: worth / seconds until done, the way there included. Without: worth a second over one stay
local function standScore(c, travel, stay)
	if c.rate == nil then
		return nil, math.huge
	elseif c.rate <= 0 then
		return 0, math.huge
	elseif c.cost == nil then
		return (c.gain or 1) * c.rate / (c.slow or 1) * stay / (stay + travel), math.huge
	end
	local secs = c.cost * (c.slow or 1) / c.rate
	return (c.gain or 1) / math.max(secs + travel, 0.1), secs
end
--[[ One character, one place at a time. list = the places that are open, cur = where we stand, stood = seconds there, o = { stay, factor, travel }.
	Real times count, slow phases and the way included. A place is kept for `stay` seconds even when nothing comes in for a moment, and after that
	left only for one that is `factor` times as good. Done (cost <= 0) or closed (not in the list) = left at once.
	A place without a rate is tried once. The caller must write down rate = 0 when a stay brought nothing, or it is tried for ever.
	returns id (nil = nowhere), why, seconds until done there ]]
function Logic.pickStand(list, cur, stood, o)
	o = o or {}
	local stay, travel = o.stay or Logic.PLAN.stay, o.travel or Logic.PLAN.travel
	local best, bestScore, bestSecs, now, nowScore, nowSecs, new = nil, 0, math.huge, nil, 0, math.huge, nil
	for _, c in list do
		if c.cost == nil or c.cost > 0 then
			local score, secs = standScore(c, c.id == cur and 0 or travel, stay)
			if c.id == cur then
				now, nowScore, nowSecs = c, score or 0, secs
			elseif score == nil then
				new = new or c
			end
			if score and score > bestScore then
				best, bestScore, bestSecs = c, score, secs
			end
		end
	end
	if now and stood < stay then
		return now.id, now.rate == nil and "measuring" or "minimum stay", nowSecs
	elseif new and (best == nil or bestSecs > stay * Logic.PLAN.look) then
		return new.id, "measuring", math.huge
	elseif now and nowScore > 0 and bestScore < nowScore * (o.factor or Logic.PLAN.factor) then
		return now.id, "still the best", nowSecs
	elseif best then
		return best.id, best.id == cur and "still the best" or "better place", bestSecs
	end
	return nil, "nothing to do", math.huge
end
--PURE>>
do
	--[[ Asks the sections what there is and decides. It never buys, moves for a buy or resets by itself: the section does, after asking here.
		Ctx.offer(name, fn) (as many as there are sections), fn() -> {
			list = candidates, path = the money they cost (nil = Ctx.MONEY.path), have = amount of it (nil = read from path), rate = measured income of it without boosts,
			goal = { label, key, cost, eta, wipes = { paths of other money this reset takes } } or nil, reset = what Logic.resetWorth needs }
		Sources with the same money are planned together: one list, and of their resets the one that brings the most growth a second. Every other money
		has its own plan. Ctx.offers = fn is the short form for one source, its name is "offers".
		In the section:  local c = Ctx.brain.buy("farm")  if c and Ctx.canSpend(path, c.cost) then ... end       if Ctx.brain.due("farm") then ... end
		Ctx.brain.refresh(path) (nil = the main money) -> { buy, why, target, wait, skip, reset = true when it is time, resetIn = seconds until then
			(nil = none planned), resetWhy, goal = { label, key, have, req (log10), eta } for the panel } ]]
	local api = Ctx :: any
	local MONEY = Ctx.MONEY
	local MAIN = MONEY and Ctx.key(MONEY.path) or nil
	local B: any = { why = "", cur = nil }
	api.brain = B
	local plans: any, order: any, planAt = {}, {}, -math.huge
	local EMPTY = { why = "none", wait = math.huge, reset = false, left = 0 }
	function B.again() -- something was bought or changed: look anew at once
		planAt = -math.huge
	end

	-- Saving for ever: somebody else spends the money, or the income is not what was measured. After twice the time that was thought nothing is
	-- saved for it for 15 minutes (it is still bought when the money is there) and the next best one gets its turn
	local saving: any, late: any = {}, {} -- late = { ["source/id"] = time until which nothing is saved for it }
	local function tag(c)
		return c.from .. "/" .. tostring(c.id)
	end
	local function overdue(key, target, wait, now)
		local s = saving[key]
		if not target or wait == math.huge then
			saving[key] = nil
		elseif not s or s.id ~= tag(target) or s.cost ~= target.cost then
			saving[key] = { id = tag(target), cost = target.cost, since = now, wait = wait }
		elseif now - s.since > 2 * s.wait + 30 then
			late[tag(target)], saving[key] = now + 900, nil
			Ctx.log(("saving for %s takes too long, looking at the rest again"):format(tostring(target.id)))
		end
	end

	local guarded = {}
	local function guard(key, path) -- the other way round: whoever asks Ctx.canSpend leaves alone what is being saved
		if not guarded[key] then
			guarded[key] = true
			Ctx.reserve(key == MAIN and "planner" or "planner " .. key, path, function()
				return Farm.running and B.refresh(path).save or nil
			end)
		end
	end
	local function take(all, seen, name, fn, now) -- one source into the plan of its money. Runs in Ctx.try: a source that fails does not stop the others
		local o = fn()
		local path = o and (o.path or MONEY and MONEY.path)
		if not path then
			return
		end
		local key, list, have = Ctx.key(path), {}, o.have or Ctx.num(path)
		local rate = o.rate or key == MAIN and Ctx.income and Ctx.income(true) or nil -- 10_core measures the main money only
		for _, c in o.list or {} do
			assert(type(c.cost) == "number" and type(c.gain) == "number", "an offer needs a cost and a gain: " .. tostring(c.id))
			c = table.clone(c)
			c.from = name
			if c.rate == nil then
				c.rate = rate
			end
			if late[tag(c)] and now < late[tag(c)] then
				c.rate, c.late = 0, true
			end
			table.insert(list, c)
		end
		local m = all[key]
		if not m then
			m = { key = key, path = path, list = {}, goals = {}, have = have }
			all[key] = m
			table.insert(seen, key)
		end
		table.move(list, 1, #list, #m.list + 1, m.list)
		m.rate = rate and math.max(rate, m.rate or 0) or m.rate
		if o.goal then
			local yes, _, why = true, 0, nil
			if o.reset then
				yes, _, why = Logic.resetWorth(o.reset)
			end
			m.resetWhy = m.resetWhy or why
			if yes then
				local g = table.clone(o.goal)
				g.from, g.why, g.eta = name, why, g.eta or Logic.eta(have, g.cost, rate)
				g.mult, g.regain = o.reset and o.reset.mult, o.reset and o.reset.regain
				table.insert(m.goals, g)
			end
		end
	end
	local function short(key): string -- "stats/gems" -> "gems"
		return string.match(key, "[^/]+$") or key
	end
	local function planOf(m, now)
		if Ctx.premium[m.key] then -- sold for Robux: no purchase, no reset, whatever a section offers
			return { why = "premium", wait = math.huge, reset = false, left = #m.list }
		elseif Ctx.resetting() then -- half of the state is wiped already: every number is wrong now
			return { why = "reset", wait = math.huge, reset = false, left = #m.list, goal = plans[m.key] and plans[m.key].goal }
		end
		local goal, keep = m.goal, 0
		for name, r in Ctx.reserves do -- what other sections keep back is not ours to spend
			if r.path == m.key and string.sub(name, 1, 7) ~= "planner" then
				local ok, v = pcall(r.fn)
				keep = math.max(keep, ok and Ctx.num(v) or 0)
			end
		end
		local buy, why, target, wait, skip = Logic.nextBuy(m.list, math.max(0, m.have - keep), { goal = goal and goal.cost, rate = m.rate, till = m.till })
		overdue(m.key, target, wait, now)
		local name, show = short(m.key), nil
		if goal then
			show = { label = goal.label, key = goal.key or name, have = Ctx.lg(m.have), req = Ctx.lg(goal.cost), eta = goal.eta }
		elseif target then
			show = { label = target.label or tostring(target.id), key = name, have = Ctx.lg(m.have), req = Ctx.lg(target.cost), eta = wait, unknown = target.rate == nil }
		end
		return {
			buy = buy, why = why, target = target, wait = wait, skip = skip, left = #m.list, goal = show,
			skipIn = skip and Logic.eta(m.have - keep, skip.cost, skip.rate) + Logic.payback(skip) or nil,
			save = why == "save" and target.cost or why == "goal" and goal and goal.cost or nil,
			reset = goal ~= nil and m.have >= goal.cost, resetFrom = goal and goal.from, resetIn = goal and goal.eta, resetWhy = goal and goal.why or m.resetWhy,
		}
	end
	local function look(now)
		local all, seen, new = {}, {}, {}
		if api.offers then
			Ctx.try("offers", function()
				take(all, seen, "offers", api.offers, now)
			end)
		end
		for _, s in Ctx.sources do
			Ctx.try("offers of " .. s.name, function()
				take(all, seen, s.name, s.fn, now)
			end)
		end
		for _, m in all do
			m.goal = not Ctx.premium[m.key] and m.goals[Logic.pickReset(m.goals)] or nil
		end
		for _, m in all do -- a reset paid with one money can take another one: there only what pays back before it is bought
			for _, path in m.goal and m.goal.wipes or {} do
				local other = all[Ctx.key(path)]
				if other and other ~= m then
					other.till = math.min(other.till or math.huge, m.goal.eta)
				end
			end
		end
		for _, key in seen do
			new[key] = planOf(all[key], now)
			guard(key, all[key].path)
		end
		plans, order = new, seen
	end
	function B.refresh(path)
		local now = os.clock()
		if now - planAt >= 0.5 then
			planAt = now -- first: a source may ask for the plan itself and gets the last one
			look(now)
		end
		return plans[path and Ctx.key(path) or MAIN or order[1]] or EMPTY
	end
	function B.buy(name) -- what this source is to buy now, or nil. The caller asks Ctx.canSpend and pays
		B.refresh()
		for _, p in plans do
			if p.buy and p.buy.from == name then
				return p.buy
			end
		end
		return nil
	end
	function B.due(name) -- true when the reset of this source is worth it and can be paid
		B.refresh()
		for _, p in plans do
			if p.reset and p.resetFrom == name then
				return true
			end
		end
		return false
	end
	local function each(fn) -- the main money first
		local out = { MAIN and plans[MAIN] and fn(plans[MAIN], MAIN) or nil }
		for _, key in order do
			table.insert(out, key ~= MAIN and fn(plans[key], key) or nil)
		end
		return out
	end
	function api.goal() -- one line for the panel, the status file and Discord
		B.refresh()
		local g = each(function(p)
			return p.goal
		end)[1]
		if not g then
			return "everything done"
		end
		local when = g.unknown and "time not known" or g.eta == math.huge and "not growing" or g.eta <= 0 and "ready" or "about " .. Logic.clock(g.eta)
		return ("%s: %s of %s (%s)"):format(g.label, Logic.fmtLg(g.have), Logic.fmtLg(g.req), when)
	end
	Ctx.row("Goal", api.goal)
	Ctx.row("Buying", function()
		B.refresh()
		local out = each(function(p, key)
			return (key == MAIN and "" or short(key) .. ": ") .. Logic.planText(p)
		end)
		return #out > 0 and table.concat(out, "; ") or "nothing left"
	end)

	--[[ Where to stand. A section registers a place with Ctx.spot{ name, id = pad (or go = fn() -> true when there), zone, ready = fn, gain = worth,
		count = fn() -> the number that must grow while standing there, need = fn() -> how much of it is still missing (nil = no end), slow = fn, tick = fn }.
		The rate is measured over whole stays, so the slow phases of a place are in it ]]
	if #Ctx.spots > 0 then
		Ctx.option({ tab = "Farming", section = "Where to stand", kind = "toggle", key = "AutoStand", default = true, title = "Pick the best place",
			hint = "Stands where the next goal is reached first", changed = B.again })
	end
	local seen = {} -- [name] = { got, secs, last (count), dead (brought nothing: try again at that time), lows (how often) }
	local arrived, lastOn, fails, blocked = nil, -math.huge, 0, {}
	local ENOUGH = Logic.PLAN.stay * 0.8 -- the way there and the first look are not measured, so a stay has less than its full time
	local function rateOf(m, now)
		if m and m.dead and now >= m.dead then
			m.got, m.secs, m.dead = 0, 0, nil
		end
		return m and (m.got > 0 and m.secs >= 10 or m.secs >= ENOUGH) and m.got / m.secs or nil
	end
	local function measure(s, now)
		local m = seen[s.name] or { got = 0, secs = 0 }
		seen[s.name] = m
		local v = s.count and Ctx.num(s.count()) or nil
		if v and m.last and now - lastOn <= 1 then
			m.got += math.max(0, v - m.last) -- spending is not a loss of pace
			m.secs += now - lastOn
			if m.secs > 1200 then -- old measurements fade
				m.got, m.secs = m.got / 2, m.secs / 2
			end
			if m.got == 0 and m.secs >= ENOUGH and not m.dead then
				m.lows = math.min((m.lows or 0) + 1, 4)
				local rest = 300 * 2 ^ (m.lows - 1)
				m.dead = now + rest
				Ctx.log(("%s brings nothing: not used for %s"):format(s.name, Logic.clock(rest)))
			end
		end
		m.last = v
	end
	function Ctx.holdStill() -- true during the minimum stay: trips that can wait do
		return B.cur ~= nil and arrived ~= nil and os.clock() - arrived < Logic.PLAN.stay
	end
	Ctx.job("stand", 900, function() -- last of all jobs: only when nothing else needs the character
		if #Ctx.spots == 0 or CFG.AutoStand == false then
			B.cur = nil
			return false
		end
		local now = os.clock()
		local list, byName = {}, {}
		for _, s in Ctx.spots do
			if (blocked[s.name] or 0) <= now and (s.ready == nil or s.ready()) then
				byName[s.name] = s
				table.insert(list, { id = s.name, cost = s.need and s.need() or nil, gain = s.gain, rate = rateOf(seen[s.name], now), slow = s.slow and s.slow() or nil })
			end
		end
		local name, why = Logic.pickStand(list, B.cur, arrived and now - arrived or 0)
		if name ~= B.cur then
			Ctx.log(name and ("stand at %s (%s)"):format(name, why) or "no place to stand")
			arrived, fails = nil, 0
		end
		B.cur, B.why = name, why
		local s = name and byName[name]
		if not s then
			return false
		end
		Farm.phase = "standing at " .. name
		if not (if s.go then s.go() else Ctx.stand(s.id, s.zone)) then
			fails += 1
			if fails >= 3 then
				blocked[name], fails, B.cur, arrived = now + 120, 0, nil, nil
				Ctx.log("could not reach " .. name .. ", trying again in 2 minutes")
			end
			return true
		end
		fails = 0
		now = os.clock()
		arrived = arrived or now
		measure(s, now)
		lastOn = now
		if s.tick then
			s.tick()
		end
		return true
	end)
end
