--<<PURE
-- The game's own formulas, so that a buy is weighed BEFORE it is paid. C = the game's Config module, s = { Speed, Value, Rebirths }
Logic.FARM = { clicks = 2, perSpeed = 0.2 } -- clicks a second that count. Server rule, not in Config
function Logic.farmClicks(s)
	return Logic.FARM.clicks + Logic.FARM.perSpeed * s.Speed
end
function Logic.farmIncome(C, s)
	return Logic.farmClicks(s) * (1 + s.Value) * (1 + C.Rebirth.bonus * s.Rebirths)
end
-- what can be bought, as candidates for 80_brain. rate = measured income, slow = promise / measured, off = { name = true } left out by the player
function Logic.farmOffers(C, s, rate, slow, off)
	local out, now = {}, Logic.farmIncome(C, s)
	for name, u in C.Upgrades do
		if s[name] and s[name] < u.max and not (off and off[name]) then
			local after = table.clone(s)
			after[name] += 1
			table.insert(out, { id = name, cost = u.base * u.growth ^ s[name], gain = Logic.farmIncome(C, after) - now, rate = rate, slow = slow })
		end
	end
	table.sort(out, function(a, b) -- a table has no order: without this two equal offers change places from look to look
		return a.id < b.id
	end)
	return out
end
--[[ Plays on in numbers, with the same planner, until `goal` cash is held or the income is `income`. For the time to show and for what a reset costs:
	with the income of the first second the first rebirth looks 14 hours away, it takes 10 minutes. returns seconds, state then ]]
function Logic.farmPlay(C, s, have, goal, income, slow, off)
	s, slow = table.clone(s), slow or 1
	local t = 0
	for _ = 1, 1000 do
		local rate = Logic.farmIncome(C, s) / slow
		if income and rate * slow >= income then
			return t, s
		end
		local pick, why, target, wait = Logic.nextBuy(Logic.farmOffers(C, s, rate, slow, off), have, { goal = goal, rate = rate })
		if pick then
			have -= pick.cost
			s[pick.id] += 1
		elseif why == "none" or t + wait > 1e7 then
			break
		else
			t += wait
			have = math.max(have + rate * wait, target and target.cost or goal)
			if why == "goal" then
				return t, s
			end
		end
	end
	return math.huge, s
end
--PURE>>
do
	--[[ The jobs of the game, written as the example to copy. Four rules hold for each of them:
		- an option to switch it off, with the automatic choice as the default
		- calls only through Ctx.fire / Ctx.ask, and the STATE has to prove that it worked. An answer proves nothing, no answer neither
		- what fails rests 5 s, 30 s, 5 min. A refused call in a loop is noise for the server and time lost for everything else
		- whoever pays asks Ctx.canSpend right before, also when the planner chose
		What needs the character is a job (small number = first), what does not is a ticker and goes on during every trip ]]
	local api = Ctx :: any
	local C = Ctx.Game.Config
	local CASH, REBIRTHS, DAILY = Ctx.MONEY.path, { "stats", "rebirths" }, { "daily", "at" }
	local function again() -- a switch was changed: decide anew at once
		if api.brain then
			api.brain.again()
		end
	end
	local function names()
		local out = {}
		for name in C.Upgrades do
			table.insert(out, name)
		end
		table.sort(out)
		return out
	end
	Ctx.option({ tab = "Farming", section = "Clicking", kind = "toggle", key = "AutoClick", default = true, title = "Click", hint = "As fast as the game counts it" })
	Ctx.option({ tab = "Upgrades", section = "Upgrades", kind = "toggle", key = "AutoBuy", default = true, title = "Buy upgrades", hint = "Always the one that pays back first", changed = again, order = 1 })
	Ctx.option({ tab = "Upgrades", section = "Upgrades", kind = "multi", key = "UpgradesOff", default = {}, title = "Which ones", needs = "AutoBuy", values = names, changed = again, order = 2 })
	-- On here because the toy's reset is known and tested. In a real game: default = false until the test with a finished account has passed and
	-- the first live run was looked at. A reset at the wrong moment cannot be taken back
	Ctx.option({ tab = "Resets", section = "Rebirth", kind = "toggle", key = "AutoRebirth", default = true, title = "Rebirth", hint = "When it earns back what it wipes", changed = again, order = 1 })
	Ctx.option({ tab = "Resets", section = "Rebirth", kind = "slider", key = "RebirthHours", default = 24, min = 1, max = 48, step = 1, unit = "h", title = "Must pay back within", needs = "AutoRebirth",
		hint = "Set it to the time you still want to play", changed = again, order = 2 })
	Ctx.option({ tab = "Rewards", section = "Daily reward", kind = "toggle", key = "AutoDaily", default = true, title = "Daily reward", hint = "Goes there when it is ready" })

	local function state()
		local s = { Rebirths = Ctx.num(REBIRTHS) }
		for name in C.Upgrades do
			s[name] = Ctx.num({ "upgrades", name })
		end
		return s
	end

	-- tries that changed nothing
	-- These rests are for what can be asked again. A consumable (potion, ticket, key) needs { 30, 120, 600 } and is never used while one still runs:
	-- the state can come seconds late, and then the second try costs a second item
	local REST = { 5, 30, 300 }
	local tries = {}
	local function resting(key)
		return tries[key] ~= nil and os.clock() < tries[key].untilT
	end
	-- Wait for the proof in the state, rest longer after every miss. why = the second result of Ctx.fire / Ctx.ask, "away" = the place was not reached.
	-- A call that never went out is no failed try: "early" and "stopped" are asked again next round, "refused" and "broken" change nothing for minutes
	local function proven(key, why, done, seconds)
		if why == "early" or why == "stopped" then
			return false
		elseif why == "refused" or why == "broken" then -- the log has the reason already
			tries[key] = { n = tries[key] and tries[key].n or 0, untilT = os.clock() + 300 }
			again()
			return false
		end
		if why ~= "away" and Ctx.waitFor(function()
			return done() or not Farm.running
		end, seconds or 3) and done() then
			tries[key] = nil
			again()
			return true
		elseif not Farm.running then
			return false -- STOP is not a failure
		end
		local n = (tries[key] and tries[key].n or 0) + 1
		tries[key] = { n = n, untilT = os.clock() + REST[math.min(n, #REST)] }
		Ctx.log(("%s %s, next try in %s"):format(key, why == "away" and "could not be reached" or "changed nothing", Logic.clock(REST[math.min(n, #REST)])))
		again()
		return false
	end

	-- promise against reality: what the formula says and what really came in over the same seconds. A formula that misses a boost, a server that
	-- counts fewer clicks, lag: all of it is in this one number, and every time shown or compared uses it
	local pace: any = { got = 0, said = 0, secs = 0 }
	Ctx.ticker("pace", 1, function()
		local now, cash = os.clock(), Ctx.num(CASH)
		local says = Logic.farmIncome(C, state()) * (now - (pace.at or now))
		local came = (cash - (pace.cash or cash)) / Ctx.boosted() -- a potion is no better income: it ends
		-- less = something was bought, much more = a reward: neither is income. For a game that pays in lumps (a sold load) this filter throws the income
		-- away: count what came in over 1 to 3 minutes there instead
		if came >= 0 and came < 10 * says and CFG.AutoClick then
			pace.got, pace.said = pace.got + came, pace.said + says
			pace.secs += now - (pace.at or now)
			if pace.secs > 60 then -- the last minutes count most
				pace.got, pace.said, pace.secs = pace.got / 2, pace.said / 2, pace.secs / 2
			end
		end
		pace.at, pace.cash = now, cash
	end)
	local function slow() -- 2 = half of the promise comes in
		return pace.secs >= 10 and math.clamp(pace.said / math.max(pace.got, 1e-9), 0.05, 20) or 1
	end
	function Ctx.farmRate() -- cash a second, measured, without temporary boosts
		return CFG.AutoClick and Logic.farmIncome(C, state()) / slow() or 0
	end

	-- what 80_brain chooses from
	local ahead: any = {} -- the calculation ahead, kept for 5 s: { at, key, eta, regain }
	local function offers()
		local s, have, rate = state(), Ctx.num(CASH), Ctx.farmRate()
		local list = {}
		for _, c in CFG.AutoBuy and Logic.farmOffers(C, s, rate, slow(), CFG.UpgradesOff) or {} do
			if not resting(c.id) then
				c.label = c.id .. " " .. s[c.id] + 1
				table.insert(list, c)
			end
		end
		local goal, reset = nil, nil
		if CFG.AutoRebirth and not resting("rebirth") then -- while the pad does not work, the money goes on working
			local cost, bonus = C.Rebirth.base * C.Rebirth.growth ^ s.Rebirths, C.Rebirth.bonus
			local key = s.Rebirths .. "/" .. s.Speed .. "/" .. s.Value
			if ahead.key ~= key or os.clock() - ahead.at > 5 then
				local off = CFG.AutoBuy and CFG.UpgradesOff or C.Upgrades
				local after = { Speed = 0, Value = 0, Rebirths = s.Rebirths + 1 }
				ahead = {
					key = key, at = os.clock(),
					eta = rate > 0 and Logic.farmPlay(C, s, have, cost, nil, slow(), off) or math.huge,
					regain = Logic.farmPlay(C, after, 0, cost * C.Rebirth.growth, Logic.farmIncome(C, s), slow(), off),
				}
			end
			goal = { label = "Rebirth " .. s.Rebirths + 1, key = "cash", cost = cost, eta = have >= cost and 0 or ahead.eta }
			reset = { mult = (1 + bonus * (s.Rebirths + 1)) / (1 + bonus * s.Rebirths), regain = ahead.regain, left = CFG.RebirthHours * 3600, idle = #list == 0 }
		end
		return { list = list, have = have, rate = rate, goal = goal, reset = reset } -- no `path`: it is Ctx.MONEY
	end
	Ctx.offer("farm", offers) -- a second system, another money or a second kind of reset is one more Ctx.offer in its own section

	-- for the pages Home and Progress (96_pages lists the fields). The next goal and the next buy they take from Ctx.brain
	api.home = {
		goals = function()
			local s = state()
			local out: any = { {
				name = "Rebirth " .. s.Rebirths + 1, what = Ctx.MONEY.label, group = "Rebirths",
				have = Ctx.num(CASH), need = C.Rebirth.base * C.Rebirth.growth ^ s.Rebirths, stops = not CFG.AutoRebirth and "rebirths are switched off" or nil,
			} }
			for _, name in names() do
				table.insert(out, { name = name, what = "Level", have = s[name], need = C.Upgrades[name].max, group = "Upgrades" })
			end
			return out
		end,
		tiles = function()
			local s = state()
			local out: any = { { "Rebirths", s.Rebirths } }
			for _, name in names() do
				table.insert(out, { name, ("%d of %d"):format(s[name], C.Upgrades[name].max) })
			end
			return out
		end,
	}

	-- Clicking needs no place, so it is a ticker. Exactly as many clicks as the server counts: more are dropped there and look like a cheat
	local due, clickedAt = 0, nil
	Ctx.ticker("click", 0.05, function()
		local now = os.clock()
		if not CFG.AutoClick then
			clickedAt = nil
			return
		end
		local rate = Logic.farmClicks(state())
		due = math.min(due + (now - (clickedAt or now)) * rate, rate) -- after a pause at most one second of clicks
		clickedAt = now
		if due >= 1 and Ctx.fire("Click") then -- one a round: 05_game allows one call in 0.05 s, 20 a second are enough
			due -= 1
		end
	end)

	Ctx.ticker("buy", 0.2, function()
		if not CFG.AutoBuy then
			return
		end
		local pick
		if api.brain then
			pick = api.brain.buy("farm")
		else -- 80_brain is switched off: the cheapest one is better than standing still
			for _, c in offers().list do
				pick = c.cost <= Ctx.num(CASH) and (pick == nil or c.cost < pick.cost) and c or pick
			end
		end
		if not pick or not Ctx.canSpend(CASH, pick.cost) then
			return
		end
		local path = { "upgrades", pick.id }
		local before = Ctx.num(path)
		local answer, why = Ctx.ask("BuyUpgrade", pick.id)
		proven(pick.id, why, function()
			return Ctx.num(path) > before
		end, answer == false and 0.5 or 3)
	end)

	Ctx.job("rebirth", 100, function()
		if not CFG.AutoRebirth or resting("rebirth") or not api.brain or not api.brain.due("farm") then
			return false
		end
		Farm.phase = "rebirth"
		local before, why = Ctx.num(REBIRTHS), "away"
		if Ctx.stand("Rebirth") then
			_, why = Ctx.ask("Rebirth") -- no Ctx.canSpend: the money is kept back for exactly this. Premium money and a running reset are refused by due()
		end
		if proven("rebirth", why, function()
			return Ctx.num(REBIRTHS) > before
		end) then
			Ctx.log("rebirth " .. before + 1 .. " done")
		end
		return true
	end)

	-- A cooldown reward: a few seconds of a trip for a fixed sum. That sum is worth the most when the income is smallest, so shortly before a reset
	-- it waits for the time right after it
	local HOLD = 300
	Ctx.job("daily", 200, function()
		if not CFG.AutoDaily or resting("daily") or Ctx.srvNow() - Ctx.num(DAILY) < C.Daily.cooldown or Ctx.holdStill() then
			return false
		end
		local soon = api.brain and api.brain.refresh().resetIn
		if soon and soon < HOLD then
			return false
		end
		Farm.phase = "daily reward"
		local before, why = Ctx.num(DAILY), "away"
		if Ctx.stand("Daily") then
			_, why = Ctx.fire("ClaimDaily")
		end
		if proven("daily", why, function()
			return Ctx.num(DAILY) > before
		end) then
			Ctx.log("daily reward taken")
		end
		return true
	end)

	Ctx.job("earn", 950, function() -- after everything else: say what the farm is waiting for, a panel that shows "nothing to do" looks broken
		if not CFG.AutoClick then
			return false
		end
		local p = api.brain and api.brain.refresh()
		Farm.phase = "clicking" .. (p and p.goal and " for " .. p.goal.label or "")
		return true
	end)
end
