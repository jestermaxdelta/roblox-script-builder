--[[ A fake server for the toy game. It runs in the test world of testlib.luau, on the virtual clock of that world.
	local S = require("../sim/server")
	local w = T.world({ name = "sim" })                  -- without server = true: that is the small server for single tests
	local srv = S.attach(w, { speed = 1, seed = 1 })     -- before w.start()
	w.start() w.step(60)                                 -- the server runs along with w.step
Options: speed (income factor, 1 = real), tick (server step in s, 0.25), seed, latency (s, or { min, max }), onEvent(text, kind)
Result:
	srv.events { t, kind, text }                         milestones
	srv.violations / srv.late / srv.notes { [text] = { count, first, last, example } }
		violations = not allowed by the state at the moment of sending: a fault of the script, or a wrong rule in here
		late       = allowed when sent, not any more when the server handled it (sent twice, or a reset in between)
		notes      = allowed but useless
	srv.spots { [place] = s }, srv.packets { [remote] = count }, srv.boosts, srv.explain(boost), srv.idle() s without progress, srv.save(), srv.text()
For a new game: keep the frame (sections 1, 2, 6 to 8), replace the state, the boosts, the handlers and the clock (3 to 5, everySecond).
	Prices, caps, chances and growth come from the game's own modules (gamelib.luau loads them), never typed in here: a typed copy is wrong after the next update.
	A number that is not in the dump but was measured live goes into MEASURED with date and source, nowhere else.
	A rule nobody has seen yet goes into GUESSES: the list of what the first live run has to answer. run_sim prints it. ]]
local G = require("../gamelib")
local S = {}

-- 1. what the dump does not tell -----------------------------------------------------------------------
S.MEASURED = {
	latency = { 0.05, 0.2 }, -- toy value. Rarity RNG live: 0.4 to 0.9 s from the packet to the new state
	clickWindow = 1, -- toy value: s of clicks the server lets through at once
	-- factors of this account that no formula of the dump holds: passes, group, likes, players online, a weekend event. Forgetting them made
	-- the Rarity simulator 47 times too poor. { boost, "add" or "mul", value, source }
	account = {} :: { { any } },
}
S.GUESSES = { "a rebirth keeps the daily timer", "clicks over the limit are dropped, not punished", "BuyUpgrade works from every distance" }

-- live/state_tail.luau records what the client shows: these names become the paths of Ctx.val
local RECORDED = { ["leaderstats/Cash"] = "stats/cash", ["leaderstats/Rebirths"] = "stats/rebirths", ["@Upgrade_Speed"] = "upgrades/Speed", ["@Upgrade_Value"] = "upgrades/Value",
	["@DailyAt"] = "daily/at" }
function S.start(t) -- a decoded state file -> what T.world{ set = } takes, the clock of the recording, the keys nobody knows
	local set, unknown = {}, {}
	-- value by value: writing a whole branch at once left parts of the client on the old values, and one night of Rarity runs was void
	local function flat(x, path)
		for k, v in x do
			local p = path == "" and tostring(k) or path .. "/" .. tostring(k)
			if type(v) == "table" then
				flat(v, p)
			elseif G.paths[RECORDED[p] or p] then
				set[RECORDED[p] or p] = v
			elseif p ~= "_written" then
				table.insert(unknown, p)
			end
		end
	end
	flat(t, "")
	table.sort(unknown)
	return set, tonumber(t._written), unknown
end

function S.attach(w: any, opts: any)
	opts = opts or {}
	local Config = G.config()
	local TICK, speed = opts.tick or 0.25, opts.speed or 1
	local srv: any = { events = {}, violations = {}, late = {}, notes = {}, spots = {}, packets = {}, boosts = {}, started = w.now(), lastMilestone = w.now(), place = "?" }

	-- 2. small tools -----------------------------------------------------------------------------------
	-- the server has its own random numbers: with math.random one more call in the script would change all luck after it, and two versions
	-- with the same seed could not be compared any more
	local rnd = (opts.seed or 1) * 7919 % 2147483647
	local function random(a: number, b: number)
		rnd = rnd * 48271 % 2147483647
		return a + (b - a) * rnd / 2147483647
	end
	local function latency()
		local l = opts.latency or S.MEASURED.latency
		return type(l) == "table" and random(l[1], l[2]) or l
	end
	local function mark(list, text, example)
		local m = list[text]
		if not m then
			m = { count = 0, first = w.now() - srv.started, example = example or "" }
			list[text] = m
		end
		m.count += 1
		m.last = w.now() - srv.started
	end
	local function event(kind, text)
		srv.lastMilestone = w.now()
		table.insert(srv.events, { t = w.now() - srv.started, kind = kind, text = text })
		if opts.onEvent then
			opts.onEvent(text, kind)
		end
	end
	local seen = {}
	local function once(key, kind, text)
		if not seen[key] then
			seen[key] = true
			event(kind, text)
		end
	end

	-- 3. state: one table, the same that a test sets and a recording fills. w.push() shows it to the client --------------
	local state = w.state -- cash, rebirths, Speed, Value, dailyAt
	local serverTime = w.time
	function srv.save() -- as a start state for run_sim.luau: same paths as Ctx.val
		local o = { _written = math.floor(serverTime()) }
		for path, key in G.paths do
			o[path] = state[key]
		end
		return o
	end
	function srv.text() -- in one line
		return ("R%d Speed %d Value %d cash %.4g"):format(state.rebirths, state.Speed, state.Value, state.cash)
	end
	local best = state.cash -- most cash since the last reset, see srv.idle
	local function pay(v)
		state.cash += v
		if v > 0 and state.cash > best * 1.005 then
			best = state.cash
			srv.lastGrowth = w.now()
			local d = math.floor(math.log10(math.max(1, best)) + 1e-9)
			if d >= 3 then
				once(("cash %d %d"):format(state.rebirths, d), "cash", "cash 1e" .. d)
			end
		end
	end
	function srv.idle() -- s without a milestone and without half a percent more cash than ever since the reset
		return w.now() - math.max(srv.lastMilestone, srv.lastGrowth or 0)
	end
	local function near(name)
		return w.root ~= nil and (w.root.Position - G.PADS[name]).Magnitude <= G.REACH
	end

	-- 4. boosts: every source pushes its part, one place adds them up ------------------------------------------
	local BASE = { click = 1, clicksPerSecond = 2 }
	local dirty = true
	local function boosts(without) -- without = leave one source out, for srv.explain
		local add, mul, names = {}, {}, {}
		local function push(name, op, v, source)
			names[source] = true
			if source == without then
				return
			elseif op == "add" then
				add[name] = (add[name] or 0) + v
			else
				mul[name] = (mul[name] or 1) * v
			end
		end
		push("click", "add", state.Value, "upgrade Value")
		push("clicksPerSecond", "add", 0.2 * state.Speed, "upgrade Speed")
		push("click", "mul", 1 + Config.Rebirth.bonus * state.rebirths, "rebirths")
		push("click", "mul", speed, "option speed")
		for _, b in S.MEASURED.account do
			push(b[1], b[2], b[3], b[4])
		end
		local out = {}
		for name, base in BASE do
			out[name] = (base + (add[name] or 0)) * (mul[name] or 1)
		end
		return out, names
	end
	local function recompute()
		dirty = false
		srv.boosts = boosts()
	end
	srv.recompute = recompute
	function srv.explain(name) -- { [source] = factor this source is worth right now }
		local out = {}
		local now, names = boosts()
		for source in names do
			local f = now[name] / boosts(source)[name]
			if math.abs(f - 1) > 1e-9 then
				out[source] = f
			end
		end
		return out
	end

	-- 5. the remotes: one handler each, with ALL checks of the server. It returns why it refuses, or nil and the function that does it.
	--    It is asked twice: when the script sends (sending = true, distance counts only then) and when the server gets to it ----------
	local H: { [string]: any } = {}
	local clicks = math.huge -- clicks the server would still count; the clock cuts it to one window
	function H.Click()
		return nil, function()
			if clicks >= 1 then
				clicks -= 1
				pay(srv.boosts.click)
				once("click", "start", "first click")
			else
				mark(srv.notes, "Click: over the limit, pays nothing")
			end
		end
	end
	function H.BuyUpgrade(sending, name)
		local u = type(name) == "string" and Config.Upgrades[name]
		if not u then
			return "no such upgrade"
		end
		local n = state[name]
		local price = G.price(name, n)
		if n >= u.max then
			return "already at the maximum"
		elseif state.cash < price then
			return "not affordable"
		end
		return nil, function()
			pay(-price)
			state[name] = n + 1
			dirty = true
			if n + 1 == u.max then
				event("upgrade", name .. " at the maximum")
			elseif (n + 1) % 10 == 0 then
				event("upgrade", ("%s %d"):format(name, n + 1))
			end
		end
	end
	function H.Rebirth(sending)
		if sending and not near("Rebirth") then
			return "too far from the pad"
		elseif state.cash < G.rebirthPrice(state.rebirths) then
			return "not affordable"
		end
		return nil, function()
			state.cash, best = 0, 0
			for name in Config.Upgrades do
				state[name] = 0
			end
			state.rebirths += 1
			dirty = true
			event("rebirth", "Rebirth " .. state.rebirths)
		end
	end
	function H.ClaimDaily(sending)
		if sending and not near("Daily") then
			return "too far from the pad"
		elseif serverTime() < state.dailyAt + Config.Daily.cooldown then
			return "cooldown"
		end
		return nil, function()
			state.dailyAt = serverTime()
			pay(Config.Daily.reward)
			event("daily", "daily reward")
		end
	end
	function H.BuyGems()
		return "asks for a purchase"
	end

	-- 6. the mail: a packet is judged while the script is still in its send call, because a frame later the character may be elsewhere. It is
	--    done after the latency, so the script sees the new state late, as in the real game --------------------------------------------
	local queue = {}
	function srv.receive(name, answer, ...) -- answer(result) for a RemoteFunction, nil for a RemoteEvent
		srv.packets[name] = (srv.packets[name] or 0) + 1
		local h = H[name]
		local why = "no such remote here"
		if h then
			if dirty then
				recompute()
			end
			why = h(true, ...)
		end
		if why then
			mark(srv.violations, name .. ": " .. why, srv.text() .. " at " .. srv.place)
		end
		table.insert(queue, { at = w.now() + latency(), name = name, h = not why and h or nil, args = { ... }, answer = answer })
	end
	local function work()
		local i = 1
		while queue[i] do
			local q = queue[i]
			if q.at > w.now() + 1e-9 then
				i += 1
				continue
			end
			table.remove(queue, i)
			local done = false
			if q.h then
				if dirty then
					recompute()
				end
				local why, fn = q.h(false, table.unpack(q.args))
				if why then
					mark(srv.late, q.name .. ": " .. why, srv.text() .. " at " .. srv.place)
				else
					fn()
					done = true
				end
			end
			if q.answer then
				q.answer(done)
			end
		end
	end

	-- 7. the clock -------------------------------------------------------------------------------------------
	local second = 0
	local function everySecond() -- timers, restocks, passive income, events by the hour
		if serverTime() >= state.dailyAt + Config.Daily.cooldown then
			srv.dailyOpen = (srv.dailyOpen or 0) + 1 -- s a finished timer was left lying
		end
	end
	function srv.tick(dt)
		if dirty then
			recompute()
		end
		clicks = math.min(clicks + srv.boosts.clicksPerSecond * dt, math.max(1, srv.boosts.clicksPerSecond * S.MEASURED.clickWindow))
		work()
		second += dt
		if second >= 1 - 1e-9 then
			second -= 1
			everySecond()
		end
		w.push()
		srv.place = near("Daily") and "Daily pad" or near("Rebirth") and "Rebirth pad" or "elsewhere"
		srv.spots[srv.place] = (srv.spots[srv.place] or 0) + dt
	end

	-- 8. the wires to the test world: the only lines that know testlib.luau ---------------------------------------
	for _, r in w.replicated:GetDescendants() do
		local name = r.Name
		local function note(...)
			table.insert(w.log, { name = name, args = table.pack(...), at = w.now() })
		end
		if r:IsA("RemoteFunction") then
			function r._p.InvokeServer(_, ...)
				note(...)
				local co = coroutine.running()
				srv.receive(name, function(result)
					w.run(co, result)
				end, ...)
				return coroutine.yield()
			end
		elseif r:IsA("BaseRemoteEvent") then
			function r._p.FireServer(_, ...)
				note(...)
				srv.receive(name, nil, ...)
			end
		end
	end
	local step = w.step
	function w.step(seconds)
		local stop = w.now() + seconds
		while w.now() < stop - 1e-6 do
			local dt = math.min(TICK, stop - w.now())
			step(dt) -- first the script, then the server: the script never sees a change earlier than a real client
			srv.tick(dt)
		end
	end
	recompute()
	table.clear(srv.events)
	return srv
end
return S
