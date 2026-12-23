--<<PURE
-- samples = { { t = seconds, lg = log10 amount }, ... }, oldest first. Keeps about `window` seconds.
-- Starts over after a reset or a big spend (more than 90% gone) and after a pause, so the rate never mixes two runs.
function Logic.addSample(samples, t, lg, window)
	local last = samples[#samples]
	if lg == -math.huge or (last and (lg < last.lg - 1 or t - last.t > window / 2)) then
		table.clear(samples)
	end
	if lg ~= -math.huge then
		table.insert(samples, { t = t, lg = lg })
	end
	while samples[2] and samples[2].t <= t - window do
		table.remove(samples, 1)
	end
end
-- decades (log10) per minute from the oldest to the newest sample; 0 when unknown, too short or shrinking
function Logic.decadesPerMin(samples, minSpan)
	local a, b = samples[1], samples[#samples]
	if not a or b.t - a.t < minSpan then
		return 0
	end
	return math.max(0, (b.lg - a.lg) / (b.t - a.t) * 60)
end
-- The pace now, for texts: like decadesPerMin, but the steep climb back after a reset is left out. A step is climb when it makes more
-- than three decades a minute and three times what the time after it made. nil = too short to tell, also until `tail` seconds after the climb.
function Logic.paceNow(samples, minSpan, tail)
	local from, last = samples[1], samples[#samples]
	if not last or last.t - from.t < minSpan then
		return nil
	end
	for i = 2, #samples - 1 do
		local a, b = samples[i - 1], samples[i]
		local step, rest = (b.lg - a.lg) / (b.t - a.t) * 60, (last.lg - b.lg) / (last.t - b.t) * 60
		if step > 3 and step > 3 * rest then
			from = b
		end
	end
	if last.t - from.t < tail then
		return nil
	end
	return math.max(0, (last.lg - from.lg) / (last.t - from.t) * 60)
end
function Logic.paceText(perMin) -- decades a minute, said as the time the money needs to grow ten times
	if type(perMin) ~= "number" or perMin ~= perMin or math.abs(perMin) == math.huge then
		return "measuring the pace"
	elseif math.abs(perMin) < 0.0005 then
		return "not growing"
	elseif perMin < 0 then
		return "falling"
	elseif perMin >= 60 then
		local e = math.floor(perMin / 60 + 0.5)
		return (e < 4 and "x" .. string.format("%d", 10 ^ e) or "x1e" .. e) .. " per second"
	end
	return "x10 every " .. Logic.clock(math.max(1, 60 / perMin))
end
-- Money earned, spending left out: marks = { { t = seconds, sum = earned so far }, ... }. nil until `minSpan` seconds are measured
function Logic.earnedPerSec(marks, minSpan, key) -- key = "plain": without temporary boosts
	local a, b = marks[1], marks[#marks]
	key = key or "sum"
	if not a or b.t - a.t < minSpan then
		return nil
	end
	return (b[key] - a[key]) / (b.t - a.t)
end
--PURE>>
do
	local MONEY = Ctx.MONEY
	if not MONEY then -- a game without one main currency, or an adapter that is not finished: no pace and no money line, the rest goes on
		return
	end
	-- growth in decades: right for games whose numbers explode, where "per second" says nothing after a minute -----------------
	local samples = {}
	local resetAt = -math.huge -- the last real reset
	-- income per second: right for games with plain numbers, and what a payback time is computed from. Only the rises count: a purchase that
	-- takes all the money is no reset. (It was one here once: a farm that buys every few seconds never got a number.)
	local marks, sum, plain, before = {}, 0, 0, nil
	local spentAt = -math.huge -- the last time the money went down without a reset
	local function note() -- on every change, and by the clock where the game gives no signal
		local now = Ctx.num(MONEY.path)
		if before and now > before and now ~= math.huge then
			sum += now - before
			plain += (now - before) / Ctx.boosted()
		elseif before and now < before then
			spentAt = os.clock()
		end
		before = now
	end
	if Ctx.watch then
		Ctx.watch(MONEY.path, note)
	end
	Ctx.ticker("income", 0.5, note)
	local resets = MONEY.resets and Ctx.val(MONEY.resets)
	local function wasReset(fell) -- the game's own counter says it. Without one: more than 90% of the money is gone
		if not MONEY.resets then
			return fell
		end
		local n = Ctx.val(MONEY.resets)
		local changed = n ~= resets
		resets = n
		return changed
	end
	Ctx.ticker("cashRate", 5, function()
		local now, last, lg = os.clock(), samples[#samples], Ctx.lg(MONEY.path)
		local reset = wasReset(last ~= nil and lg < last.lg - 1)
		if reset then
			resetAt, spentAt = now, -math.huge
			table.clear(samples) -- the new life can have more money at the first look than the old one had after a purchase
		end
		Logic.addSample(samples, now, lg, 60)
		if reset and MONEY.resets or marks[1] and now - marks[#marks].t > 20 then -- another life, or the farm stood still
			table.clear(marks)
		end
		table.insert(marks, { t = now, sum = sum, plain = plain })
		while marks[2] and marks[2].t <= now - 60 do
			table.remove(marks, 1)
		end
	end)
	local function fresh(list)
		local last = list[#list]
		return last ~= nil and os.clock() - last.t <= 20
	end
	function Ctx.cashRate() -- decades a minute over the last minute, 0 when unknown
		return fresh(samples) and Logic.decadesPerMin(samples, 15) or 0
	end
	-- money per second over the last minute, spending left out; nil while nobody can tell (also for amounts beyond 1e308).
	-- withoutBoosts = true: what comes in when potions and events (Ctx.boost) are over, the number to plan with
	function Ctx.income(withoutBoosts)
		return before ~= math.huge and fresh(marks) and Logic.earnedPerSec(marks, 10, withoutBoosts and "plain" or "sum") or nil
	end
	-- for the panel: decades per minute without the climb back after a reset. nil while nobody can tell: too few samples or still climbing
	local CLIMB = 60 -- x10 per second
	local function paceRaw()
		return fresh(samples) and Logic.paceNow(samples, 15, 9.5) or nil -- samples come every 5 s
	end
	local function justSpent() -- the balance climbs back after a purchase, which is no growth: Ctx.income() says the truth then
		return Ctx.income() ~= nil and os.clock() - spentAt <= 60
	end
	function Ctx.cashPace()
		local r = paceRaw()
		return r and r < CLIMB and not justSpent() and r or nil
	end
	function Ctx.cashPaceText()
		local r = paceRaw()
		if r and r >= CLIMB or not r and os.clock() - resetAt < 60 then
			return "catching up after a reset"
		end
		local perSec = Ctx.income()
		-- slower than x10 a minute: an amount per second says more. After a purchase the balance climbs back from the bottom, which is no growth:
		-- the panel said "x10 every 26s" next to "18h22m to go"
		local spent = justSpent()
		if perSec and perSec > 0 and (spent or not r or r < 1) then
			return Logic.fmtLg(Ctx.lg(perSec)) .. " a second"
		elseif r and not spent then
			return Logic.paceText(r)
		end
		return perSec and "not growing" or "measuring the pace"
	end
	Ctx.row(MONEY.label, function()
		return Logic.fmtLg(Ctx.lg(MONEY.path)) .. (Farm.running and ", " .. Ctx.cashPaceText() or "")
	end)
end
