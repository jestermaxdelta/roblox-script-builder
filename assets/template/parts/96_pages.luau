--<<PURE
-- the texts and numbers behind the pages Home, Progress and Log
-- three digits are enough to read: 1e207, 1.38T, 12.3Qa, 123Qa
function Logic.pageAmount(lg)
	local s = Logic.fmtLg(lg)
	local whole, part, tail = string.match(s, "^(%d+)%.(%d+)(%a.*)$")
	if not whole then
		return s
	end
	part = string.gsub(string.sub(part, 1, math.max(0, 3 - #whole)), "0+$", "")
	return whole .. (part ~= "" and "." .. part or "") .. tail
end
function Logic.pageCapital(text)
	text = tostring(text)
	return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end
-- progress 0..1 from two log10 amounts, never 1 before it is met. An amount that grows by powers of ten (powers, or more than 1e30) gets the share
-- of its exponent, else its bar stays empty until the last minute; everything else is plain: 1.4T of 10T is 14%
function Logic.pageShare(haveLg, reqLg, powers)
	if type(haveLg) ~= "number" or type(reqLg) ~= "number" or haveLg ~= haveLg or reqLg ~= reqLg or math.abs(reqLg) == math.huge then
		return 0
	elseif haveLg >= reqLg then
		return 1
	end
	local share = 0
	if powers or reqLg > 30 then
		share = reqLg > 0 and math.clamp(haveLg / reqLg, 0, 1) or 0
	else
		share = 10 ^ (haveLg - reqLg)
	end
	return share == share and math.min(math.floor(share * 256 + 1e-6), 255) / 256 or 0
end
-- Is a time worth showing? points = { { t, eta } } of one goal, shown = it is on the page now. A short one is; a long one has to run down like a
-- clock. Right after a reset the estimate starts at a day and falls to minutes, because the income still doubles again and again.
function Logic.pageCalm(points, shown)
	local first, last = points[1], points[#points]
	if not last or last.eta >= 86400 * 30 then
		return false
	elseif last.eta < 1800 then
		return true
	elseif last.t - first.t < 20 then
		return shown == true
	end
	local fell = first.eta - last.eta - (last.t - first.t) -- more than the time that went by
	return fell < first.eta * (shown and 0.25 or 0.1)
end
-- the goal as texts: { big, under, name, detail, share, timed }. big = the time or the percentage, under = the word below it.
-- g = { label, key, have, req, eta, note, wall, stops, powers }, have and req as log10; text = Ctx.goal() or nil;
-- calm = false while the time is not worth showing
function Logic.pageGoal(g, text, running, calm): any
	if type(g) ~= "table" and text == "everything done" then
		return { big = "Done", under = "", name = "Everything done", detail = "", share = 1 }
	elseif type(g) ~= "table" or type(g.label) ~= "string" then
		return {
			big = running and "Running" or "Stopped",
			under = "",
			name = text and Logic.pageCapital(text) or "No goal yet",
			detail = (text or running) and "" or "Press START and the farm picks one",
			share = 0,
		}
	elseif g.note == "ready" then
		return { big = "Ready", under = "", name = g.label, detail = "Everything is met", share = 1 }
	elseif g.note then -- everything is met, only this is missing
		return { big = "Waiting", under = "", name = g.label, detail = Logic.pageCapital(g.note), share = 0.9 }
	elseif type(g.req) ~= "number" then
		return { big = running and "Running" or "Stopped", under = "", name = g.label, detail = "", share = 0 }
	end
	local function named(key)
		return Logic.pageCapital(((Logic :: any).BRAIN_NAMES and (Logic :: any).BRAIN_NAMES[key]) or key or "")
	end
	local share = Logic.pageShare(g.have, g.req, g.powers)
	local what = named(g.key)
	local out: any = {
		big = math.floor(share * 100) .. "%",
		under = "done",
		name = g.label,
		detail = ("%s%s of %s"):format(what ~= "" and what .. " " or "", Logic.pageAmount(g.have), Logic.pageAmount(g.req)),
		share = share,
	}
	local w = g.wall
	if g.stops then -- this is where the farm would go next, but the player wants it to stay
		out.detail ..= ", " .. g.stops
		return out
	elseif not running or share >= 1 then
		return out
	elseif type(w) == "table" then -- the money alone would take too long
		out.detail ..= w.key and (". %s first, %s of %s"):format(w.label or named(w.key), Logic.pageAmount(w.have), Logic.pageAmount(w.req)) or ", other boosts come first"
		return out
	end
	local known = type(g.eta) == "number"
	if known and g.eta < 86400 * 30 and calm ~= false then
		out.big, out.under, out.timed = Logic.clock(g.eta), "to go", true
	else
		out.detail ..= known and (g.eta < 86400 * 30 and ", getting faster" or ", not growing right now") or ", time not known yet"
	end
	return out
end
-- heights 0..1 for a chart from log10 values (false = no data). A flat line sits in the middle.
-- A reset wipes the money for a moment. Up to a fifth of the columns may drop off the scale, so the rest still shows how it grew; they stay as notches.
function Logic.pageChart(values)
	local sorted = {}
	for _, v in values do
		if v and v > -math.huge then
			table.insert(sorted, v)
		end
	end
	table.sort(sorted)
	local lo, hi = sorted[1] or 0, sorted[#sorted] or 0
	for i = 2, math.floor(#sorted / 5) + 1 do
		if hi - sorted[i] < (hi - lo) / 2 then
			lo = sorted[i]
		end
	end
	local span = math.max(hi - lo, 0.2)
	local base = (hi + lo) / 2 - span / 2
	local out = {}
	for i, v in values do
		out[i] = (v and v > -math.huge) and math.floor((0.12 + 0.88 * math.clamp((v - base) / span, 0, 1)) * 64 + 0.5) / 64 or 0
	end
	return out
end
-- one more value for the chart of the whole session: list = { step = seconds of a column, at = time of the last one, ... }.
-- A full chart joins its columns two by two and goes on half as fast, so it always shows everything since the start
function Logic.pageRecord(list, t, lg, max)
	if list.at and t - list.at < list.step - 0.5 then
		return
	end
	list.at = t
	table.insert(list, lg)
	if #list >= max then
		local half = #list // 2
		for i = 1, half do
			list[i] = math.max(list[2 * i - 1], list[2 * i])
		end
		for i = #list, half + 1, -1 do
			list[i] = nil
		end
		list.step *= 2
	end
end

-- the log ----------------------------------------------------------------------------------
-- what stays of a line when only its numbers differ: such lines in a row are shown once, with a count
function Logic.pageLogKey(text)
	return (string.gsub(string.gsub(text, "%d[%w%.]*", "#"), "[+-]#", "#"))
end
-- Patterns for lower case text. A game part adds its own: table.insert(Logic.LOG_MILESTONE, "^zone %d+ ")
Logic.LOG_PROBLEM = { "error", "failed", "could not", "did not", "does not", "do not", "not found", "not confirmed", "not loaded", "refused", "ignored", "changed nothing", "changes nothing",
	"nothing changed", "gives nothing", "opens nothing", "missing", "unknown", "pulled back", "switched off", "no longer", "^stuck ", "is stuck", "been stuck", "stays stopped", "cannot", "please rejoin",
	"finds nothing", "nothing has grown", "holds your character", "went missing", "damaged" }
Logic.LOG_QUIET = { "^stand at ", "^loaded ", "^used ", " on$", " off$" }
Logic.LOG_MILESTONE = { "^rebirth", "^prestige", "^ascen", "^evol", "unlocked", " reached", "new record" }
-- log line -> time, text, kind: "problem", "milestone", "quiet" or "info", and how often Ctx.log says it came
function Logic.pageLogLine(line)
	local at, text = string.match(line, "^(%d%d:%d%d:%d%d) (.*)$")
	text = text or line
	local said, times = string.match(text, "^(.*) %((%d+) times%)$")
	text = said or text
	local low = string.lower(text)
	local function has(patterns)
		for _, p in patterns do
			if string.find(low, p) then
				return true
			end
		end
		return false
	end
	return at or "", text, has(Logic.LOG_PROBLEM) and "problem" or has(Logic.LOG_QUIET) and "quiet" or has(Logic.LOG_MILESTONE) and "milestone" or "info", tonumber(times) or 1
end
-- the lines to show, newest first: { { at, text, kind, same } }, and how many there are of each kind. want = nil or one kind.
-- Equal lines that follow each other in the list are one entry; milestones always stay on their own
function Logic.pageLog(lines, want, max): (any, any)
	local out, count: any = {}, { all = #lines, milestone = 0, problem = 0 }
	local last: any, lastKey = nil, nil
	for i = #lines, 1, -1 do
		local at, text, kind, times = Logic.pageLogLine(lines[i])
		if count[kind] then
			count[kind] += 1
		end
		if want == nil or want == kind then
			local key = Logic.pageLogKey(text)
			if last and kind ~= "milestone" and key == lastKey then
				last.same += times
			elseif #out < max then
				last, lastKey = { at = at, text = text, kind = kind, same = times }, key
				table.insert(out, last)
			else
				last = nil
			end
		end
	end
	return out, count
end
local MONTHS: any = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
-- the milestones in the text of the history file (90_report), newest first: { { at = "04:30", title, sub } }. today = "2026-12-23".
-- A line: "2026-12-23 04:30:32 | rebirth 4 | Speed 20 + zone Desert | Cash 1.04e340"
function Logic.pageHistory(text, max, today)
	local out = {}
	local lines = string.split(text, "\n")
	for i = #lines, 1, -1 do
		if #out >= max then
			break
		end
		local cells = string.split((string.gsub(lines[i], "%s+$", "")), " | ")
		local day, month, date, at = string.match(cells[1], "^(%d+%-(%d+)%-(%d+)) (%d%d:%d%d)")
		if day and cells[4] and not string.find(cells[3], "^farm st") then -- "farm started" and "farm stopped" are no milestones
			local called = MONTHS[tonumber(month) or 0]
			local when = day ~= today and called and ("%d %s, "):format(tonumber(date) or 0, called) or ""
			local names = string.split(cells[3], " + ")
			for n, name in names do
				names[n] = Logic.pageCapital(name)
			end
			local sub = cells[2] .. ", " .. cells[4]
			table.insert(out, { at = at, title = table.concat(names, ", "), sub = when ~= "" and when .. sub or Logic.pageCapital(sub) })
		end
	end
	return out
end
--PURE>>
do
	--[[ The hand-made pages Home, Progress and Log, drawn with Ctx.Hub (95_hub). START/STOP, the running time and the yellow problem line belong to the
	window (97_ui) and are on every page, so Home does not repeat them. The game part fills this table; every field may be missing:
	Ctx.home = {
		money = { path = { "stats", "cash" }, name = "Cash" }, -- the number with the charts; Ctx.MONEY of 05_game when it is missing
		goals = function() return { { name = "Rebirth 4", what = "Cash", have = cash, need = price, group = "Rebirths" }, ... } end,
		tiles = function() return { { "Rebirths", 3 }, { "Speed", "12 of 50" }, ... } end, -- name, amount or text, shorter name for a phone
	}
	Amounts: a number, a text like "1.5e404" or what the game's big-number module makes (all through Ctx.lg).
	A goal: name, group (its card on Progress), and have + need, or only done = true/false. Optional: what (what is counted), eta (seconds), value (own text on
	the right), needs = { { name, have, need }, ... } (a checklist), steps = true (one segment per step, 2 to 14), locked, note = "ready" or what is missing,
	stops = "stops at Rebirth 3" (the player goes no further), powers = true (it grows by powers of ten).
	The next goal and the next buy are those of 80_brain: Ctx.brain.refresh() -> { goal = { label, key, have, req (log10), eta }, buy or target = { label,
	cost }, wait }. Without a goal there it is the first open one of goals(), with the time from the income 10_core measures. ]]
	local api = Ctx :: any -- home, goal, brain, cashPace come from other parts and may be missing
	local H: any = api.Hub
	if not H then
		return
	end
	local put, color, text, box = H.put, H.color, H.text, H.box
	local RIGHT = Enum.TextXAlignment.Right
	local AUTO = Enum.AutomaticSize.Y
	local INNER = 10 -- the rows of a card stand 4 px inside, texts start at 14
	local HISTORY = Ctx.GAME.slug .. "_history.txt" -- 90_report writes it with the first milestone
	local amount, capital = Logic.pageAmount, Logic.pageCapital

	-- values ------------------------------------------------------------------------------------
	local function ask(name, arg): any -- optional function of another part
		return type(api[name]) == "function" and H.guard(name, api[name], arg) or nil
	end
	local function home(): any
		return type(api.home) == "table" and api.home or {}
	end
	local cached: any = {}
	local function listOf(name): any -- home.goals() or home.tiles(), asked at most twice a second; {} after an error
		local c, now = cached[name], os.clock()
		if not c or now - c.at >= 0.4 then
			local fn = home()[name]
			local got = type(fn) == "function" and H.guard("home " .. name, fn) or fn
			c = { at = now, list = type(got) == "table" and got or {} }
			cached[name] = c
		end
		return c.list
	end
	local function money(): any -- { path, name } or nil
		local m = home().money or api.MONEY
		return type(m) == "table" and m.path and { path = m.path, name = tostring(m.name or m.label or "Money") } or nil
	end
	local function moneyLg(): number?
		local m = money()
		return m and Ctx.lg(Ctx.val(m.path)) or nil
	end
	local function moneyName(): string
		local m = money()
		return m and m.name or "Money"
	end
	local function timeTo(reqLg): number? -- seconds until the money is there, nil while nobody can tell
		local have = moneyLg()
		if not have or have >= reqLg then
			return have and 0
		end
		local income, pace = ask("income"), ask("cashPace")
		if pace and (reqLg > 300 or pace >= 1) then -- x10 in a minute or faster: it goes on like that, a fixed income would say years
			return pace > 0 and (reqLg - have) / pace * 60 or math.huge
		end
		return income and (income > 0 and (10 ^ reqLg - 10 ^ have) / income or math.huge) or nil
	end
	local function nowText(): (string, string) -- what the farm does, or why it does nothing, and the colour of the dot
		local phase = tostring(Farm.phase or "")
		if Farm.running then
			return capital(phase == "" and "running" or phase), "good"
		end
		local why = string.match(phase, "^stopped: (.+)$")
		if why then
			return "Stopped by itself: " .. why, "warn"
		elseif string.find(phase, "^paused") or string.find(phase, "^on a break") then
			return capital(phase), "soft"
		end
		return phase == "idle" and "Ready to start" or (tonumber(CFG.StoppedAt) or 0) > 0 and "Stopped by you" or "Stopped", "soft"
	end

	-- the money of the last 10 minutes for Home and of the whole session for Progress. Kept from the start, so that the charts are there when a page opens
	local CHART, CHART_STEP, LONG = 40, 15, 60 -- Home: 40 columns of 15 s. Progress: up to 60 columns
	local ten: any, session: any = {}, { step = 10 }
	local function sample()
		local lg = moneyLg()
		if not lg then
			return
		end
		local now = os.clock()
		if not ten.at or now - ten.at >= CHART_STEP - 0.5 then
			ten.at = now
			table.insert(ten, lg)
			if #ten >= CHART then -- the last column is the live value
				table.remove(ten, 1)
			end
		end
		Logic.pageRecord(session, now, lg, LONG)
	end
	task.spawn(function()
		while Farm.alive and H.alive do
			H.guard("money chart", sample)
			task.wait(5)
		end
	end)

	-- goals -----------------------------------------------------------------------------------------
	local function met(x): boolean
		if type(x.done) == "boolean" then
			return x.done
		end
		return x.need ~= nil and Ctx.lg(x.have) >= Ctx.lg(x.need)
	end
	local function lineOf(x, i): any -- one line of a list: name, text on the right, share, done, locked
		local done = met(x)
		local share, words = done and 1 or 0, x.value ~= nil and tostring(x.value) or nil
		if x.need ~= nil then
			local have, need = Ctx.lg(x.have), Ctx.lg(x.need)
			share = done and 1 or math.min(Logic.pageShare(have, need, x.powers), 0.99)
			words = words or amount(have) .. " of " .. amount(need)
		end
		return { name = tostring(x.name or "Goal " .. i), value = words or done and "done" or x.locked and "later" or "open", share = share, done = done, locked = x.locked == true and not done }
	end
	local function goalOf(x): any -- an entry of goals() -> the goal table the texts work with
		local g: any = { label = tostring(x.name or "Next goal"), key = x.what, eta = x.eta, note = x.note, stops = x.stops, powers = x.powers }
		local from = x
		if x.need == nil and type(x.needs) == "table" then -- the requirement that is furthest away stands for the goal
			local least = 2
			for i, n in x.needs do
				local l = lineOf(n, i)
				if not l.done and l.share < least and n.need ~= nil then
					least, from = l.share, n
				end
			end
			if from ~= x then
				g.key, g.powers = from.what or from.name, from.powers
			end
		end
		if from.need ~= nil then
			g.have, g.req = Ctx.lg(from.have), Ctx.lg(from.need)
			if g.eta == nil and string.lower(tostring(g.key)) == string.lower(moneyName()) then
				g.eta = timeTo(g.req)
			end
		end
		return g
	end
	local function goalNow(): (any, any) -- the next goal (nil without one) and the plain text of Ctx.goal()
		local g = nil
		pcall(function()
			g = api.brain.refresh().goal
		end)
		local said = ask("goal")
		if type(g) ~= "table" then
			g = nil
			local all = listOf("goals")
			local open = false
			for _, x in all do
				if not met(x) then
					open = true
					if not x.locked then
						g = goalOf(x)
						break
					end
				end
			end
			if #all > 0 and not open and said == nil then
				said = "everything done"
			end
		end
		return g, (said ~= nil and said ~= "") and tostring(said) or nil
	end
	-- the time of the goal, kept per goal: the brain may switch between two of them
	local etas: any = {}
	local function calm(g)
		if type(g) ~= "table" or type(g.eta) ~= "number" then
			return nil
		end
		local key, now = tostring(g.label) .. "/" .. tostring(g.key), os.clock()
		local e = etas[key]
		if not e then
			e = { points = {}, shown = false }
			etas[key] = e
		end
		local p = e.points
		if not p[1] or now - p[#p].t >= 2 then
			if p[1] and now - p[#p].t > 90 then
				table.clear(p)
			end
			table.insert(p, { t = now, eta = g.eta })
			if now - p[1].t > 60 then
				table.remove(p, 1)
			end
			e.shown = Logic.pageCalm(p, e.shown)
		end
		return e.shown
	end
	-- milestones of all sessions from the history file, else nil: then those still in the log are shown
	local readAt, kept: any = -math.huge, nil
	local function history(max): any
		if not (isfile and readfile) then
			return nil
		end
		if os.clock() - readAt >= 10 then
			readAt = os.clock()
			local ok, all = pcall(function()
				return isfile(HISTORY) and readfile(HISTORY) or nil
			end)
			kept = ok and type(all) == "string" and Logic.pageHistory(all, 100, os.date("%Y-%m-%d")) or nil
		end
		return kept and #kept > 0 and table.move(kept, 1, math.min(max, #kept), 1, {}) or nil
	end

	-- pieces ------------------------------------------------------------------------------------
	local function frameOf(rows): any -- the card around the rows
		return rows.Parent
	end
	local function side(rows, words): any -- a soft text at the right end of the card's title
		return text(frameOf(rows).Title, "small", { Name = "Side", Text = words or "", Size = UDim2.fromScale(1, 1), TextXAlignment = RIGHT })
	end
	local function block(rows, order, name, height): any -- a part of a card, as high as its content when no height is given
		local f = box({ Name = name, LayoutOrder = order, Size = UDim2.new(1, 0, 0, height or 0), Visible = true, Parent = rows })
		if not height then
			f.AutomaticSize = AUTO
		end
		return f
	end
	local function hairline(parent)
		return H.new("Frame", { Name = "Hairline", Position = UDim2.fromOffset(INNER, 0), Size = UDim2.new(1, -2 * INNER, 0, 1), BackgroundColor3 = "line", Parent = parent })
	end
	-- the sign in front of a step: a green tick, a ring in the accent colour (open) or a quiet ring (locked)
	local function mark(parent, x, y): any
		local ring = H.new("Frame", { Name = "Ring", Position = UDim2.fromOffset(x + 2, y + 2), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = "card", ZIndex = 2, Visible = true, Parent = parent }, { H.corner(6) })
		local edge = H.new("UIStroke", { Thickness = 2, Color = "off", Parent = ring })
		local disc = H.new("Frame", { Name = "Done", Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = "good", ZIndex = 2, Visible = false, Parent = parent }, { H.corner(8) })
		H.icon(disc, "tick", { tone = "side", ZIndex = 3 })
		return function(kind)
			put(disc, "Visible", kind == "done")
			put(ring, "Visible", kind ~= "done")
			color(edge, "Color", kind == "next" and "accent" or "off")
		end
	end
	-- a goal or a requirement: sign, name, "have of need" and a bar, or one segment per step
	local function check(rows, order): any
		local f = block(rows, order, "Check" .. order, 44)
		local sign = mark(f, INNER, 5)
		local title = text(f, "body", { Name = "Label", Position = UDim2.fromOffset(INNER + 26, 4), Size = UDim2.new(0.5, -INNER - 26, 0, 18) })
		local value = text(f, "small", { Name = "Value", Position = UDim2.new(0.5, 0, 0, 5), Size = UDim2.new(0.5, -INNER, 0, 16), TextXAlignment = RIGHT })
		local set, bar = H.bar(f, { Name = "Bar", Position = UDim2.fromOffset(INNER + 26, 29), Size = UDim2.new(1, -2 * INNER - 26, 0, 5) })
		local line = box({ Name = "Steps", Position = UDim2.fromOffset(INNER + 26, 28), Size = UDim2.new(1, -2 * INNER - 23, 0, 7), Visible = false, Parent = f })
		local steps = {}
		return {
			frame = f,
			paint = function(l, x)
				sign(l.done and "done" or l.locked and "locked" or "next")
				local room = math.clamp(math.ceil(Logic.hubTextWidth(l.value) * 0.92) + 8, 56, 190) -- the name gets all that the value leaves
				put(title, "Size", UDim2.new(1, -2 * INNER - 26 - room, 0, 18))
				put(value, "Position", UDim2.new(1, -INNER - room, 0, 5))
				put(value, "Size", UDim2.fromOffset(room, 16))
				put(title, "Text", l.name)
				color(title, "TextColor3", l.locked and "soft" or "text")
				put(value, "Text", l.value)
				local need = x.steps and tonumber(x.need) or 0
				local split = need >= 2 and need <= 14
				put(bar, "Visible", not split)
				put(line, "Visible", split)
				if not split then
					set(l.share, l.done and "good" or "accent")
					return
				end
				local have = tonumber(x.have) or 0
				for i = 1, math.max(need, #steps) do
					steps[i] = steps[i] or select(2, H.bar(line, { Name = "S" .. i }))
					put(steps[i], "Visible", i <= need)
					put(steps[i], "Position", UDim2.fromScale((i - 1) / need, 0))
					put(steps[i], "Size", UDim2.new(1 / need, -3, 0, 7))
					color(steps[i], "BackgroundColor3", i <= have and (l.done and "good" or "accent") or "raised")
				end
			end,
		}
	end
	local function checks(card): any -- paint(list of goals) reuses the rows and returns how many are done
		local rows = {}
		return function(list): number
			local done = 0
			for i, x in list do
				rows[i] = rows[i] or check(card, i)
				local l = lineOf(x, i)
				rows[i].paint(l, x)
				put(rows[i].frame, "Visible", true)
				done += l.done and 1 or 0
			end
			for i = #list + 1, #rows do
				put(rows[i].frame, "Visible", false)
			end
			return done
		end
	end
	local function chartOf(parent, order, count, height): any -- paint(values): false = no data yet, the last column is the live value
		local area = box({ Name = "Columns", Position = UDim2.fromOffset(INNER, 0), Size = UDim2.new(1, -2 * INNER, 0, height), Parent = block(parent, order, "Chart", height) })
		local columns = {}
		for i = 1, count do
			columns[i] = H.new("Frame", { Name = "C" .. i, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale((i - 1) / count, 1), Size = UDim2.new(1 / count, -1, 0, 2), BackgroundColor3 = "raised", Parent = area }, { H.shade(nil, "fade") })
		end
		return function(values)
			for i, h in Logic.pageChart(values) do
				color(columns[i], "BackgroundColor3", h == 0 and "raised" or i == count and "accent" or "dim")
				put(columns[i], "Size", h == 0 and UDim2.new(1 / count, -1, 0, 2) or UDim2.new(1 / count, -1, h, 0))
			end
		end
	end
	local function axisOf(parent, order, from): any -- the words below a chart; returns the left one
		local axis = block(parent, order, "Axis", 28)
		text(axis, "small", { Name = "To", Text = "now", Position = UDim2.new(0.5, 0, 0, 5), Size = UDim2.new(0.5, -INNER, 0, 16), TextXAlignment = RIGHT })
		return text(axis, "small", { Name = "From", Text = from, Position = UDim2.fromOffset(INNER, 5), Size = UDim2.new(0.5, -INNER, 0, 16) })
	end
	local function paceWords(): string
		if not Farm.running then
			return "The farm is stopped"
		end
		local said = tostring(ask("cashPaceText") or "measuring the pace")
		return string.sub(said, 1, 1) == "x" and "Grows " .. said or capital(said)
	end

	-- Home ----------------------------------------------------------------------------------------
	local function buildHome(p)
		local function narrow()
			return type(p.narrow) == "function" and p.narrow() == true
		end

		-- the goal: what the farm does now, where that leads to, and how long it takes
		local hero = H.card(p.wide, nil, 1)
		frameOf(hero).Name = "Goal"
		local now = block(hero, 1, "Now")
		H.pad(INNER, 13, INNER, 12).Parent = now
		local dot = H.new("Frame", { Name = "Dot", Position = UDim2.fromOffset(0, 5), Size = UDim2.fromOffset(8, 8), BackgroundColor3 = "soft", Parent = now }, { H.corner(4) })
		local doing = text(now, "body", { Name = "Text", Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -18, 0, 18), AutomaticSize = AUTO })
		local goal = block(hero, 2, "Next")
		hairline(goal)
		local left = box({ Name = "What", Position = UDim2.fromOffset(INNER, 14), Size = UDim2.new(0.54, -INNER, 0, 0), AutomaticSize = AUTO, Parent = goal }, { H.list(2) })
		text(left, "small", { Name = "Caption", Text = "Next goal", LayoutOrder = 1 })
		local goalName = text(left, "title", { Name = "Name", LayoutOrder = 2 })
		local big = text(goal, "number", { Name = "Big", TextSize = 36, Position = UDim2.new(0.54, 0, 0, 10), Size = UDim2.new(0.46, -INNER, 0, 36), TextXAlignment = RIGHT })
		local bigLight = H.shade(big, "beam")
		local under = text(goal, "small", { Name = "Under", Position = UDim2.new(0.54, 0, 0, 49), Size = UDim2.new(0.46, -INNER, 0, 16), TextXAlignment = RIGHT })
		local detail = text(hero, "small", { Name = "Detail", LayoutOrder = 3 })
		H.pad(INNER, 6, INNER, 8).Parent = detail
		local track = block(hero, 4, "Progress", 24)
		local setGoal, goalBar = H.bar(track, { Name = "Bar", Cells = 40, Position = UDim2.fromOffset(INNER, 3), Size = UDim2.new(1, -2 * INNER, 0, 10) })
		local percent = text(track, "small", { Name = "Percent", Font = H.BOLD, TextColor3 = "text", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -INNER, 0, 0), Size = UDim2.fromOffset(40, 16), TextXAlignment = RIGHT })
		local buy = block(hero, 5, "Buy", 26)
		text(buy, "small", { Name = "Caption", Text = "Next buy", Position = UDim2.fromOffset(INNER, 2), Size = UDim2.fromOffset(62, 16) })
		local buyWhat = text(buy, "small", { Name = "What", TextColor3 = "text", Position = UDim2.fromOffset(INNER + 66, 2), Size = UDim2.new(1, -2 * INNER - 66 - 104, 0, 16) })
		local buyWhen = text(buy, "small", { Name = "When", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -INNER, 0, 2), Size = UDim2.fromOffset(104, 16), TextXAlignment = RIGHT })

		-- what the next goal still needs, or the goals after it
		local needs = H.card(p.left, "After that", 1)
		frameOf(needs).Name = "Needs"
		local needsCount, paintChecks = side(needs), checks(needs)

		-- the last milestones
		local news = H.card(p.left, "Last milestones", 2)
		frameOf(news).Name = "Milestones"
		local lines = {}
		for i = 1, 3 do
			local f = block(news, i, "M" .. i)
			hairline(f)
			local texts = box({ Name = "Texts", Position = UDim2.fromOffset(INNER, 0), Size = UDim2.new(1, -2 * INNER, 0, 0), AutomaticSize = AUTO, Parent = f }, { H.list(2), H.pad(0, 10, 0, 9) })
			lines[i] = {
				frame = f,
				title = text(texts, "body", { Name = "Title", LayoutOrder = 1, Size = UDim2.new(1, -56, 0, 18), AutomaticSize = AUTO }),
				sub = text(texts, "small", { Name = "Sub", LayoutOrder = 2 }),
				at = text(f, "small", { Name = "At", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -INNER, 0, 11), Size = UDim2.fromOffset(52, 16), TextXAlignment = RIGHT }),
			}
		end
		local noNews = text(news, "small", { Name = "None", Text = "None yet. Big steps of the farm show up here.", LayoutOrder = 9 })
		H.pad(INNER, 0, INNER, 12).Parent = noNews

		-- the money with its last 10 minutes
		local money = H.card(p.right, "Money", 1)
		frameOf(money).Name = "Money"
		side(money, "last 10 minutes")
		local value = text(block(money, 1, "Now", 32), "number", { Name = "Value", Position = UDim2.fromOffset(INNER, 0), Size = UDim2.new(1, -2 * INNER, 0, 30) })
		local pace = text(block(money, 2, "Pace", 28), "small", { Name = "Text", Position = UDim2.fromOffset(INNER, 2), Size = UDim2.new(1, -2 * INNER, 0, 16) })
		local paintColumns = chartOf(money, 3, CHART, 60)
		axisOf(money, 4, "10 min ago")

		-- the small numbers: those of the game, then the ones of this session
		local TILE, GAP, ACROSS = 56, 8, 3
		local grid = box({ Name = "Tiles", LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), Parent = p.below or p.right })
		local tiles: any = {}
		local function tileAt(i): any
			if not tiles[i] then
				local f = H.new("Frame", { Name = "T" .. i, BackgroundColor3 = "card", Parent = grid }, { H.corner(12), H.rim(), H.shade(nil, "glass") })
				tiles[i] = {
					frame = f,
					label = text(f, "small", { Name = "Label", Position = UDim2.fromOffset(10, 9), Size = UDim2.new(1, -14, 0, 16) }),
					value = text(f, "heading", { Name = "Value", Position = UDim2.fromOffset(10, 28), Size = UDim2.new(1, -14, 0, 18) }),
				}
			end
			return tiles[i]
		end
		local function sentCalls(): number
			local n = 0
			for _, k in type(Ctx.stats.sent) == "table" and Ctx.stats.sent or {} do
				n += tonumber(k) or 0
			end
			return n
		end

		local function paintGoal()
			local g, said = goalNow()
			local t = Logic.pageGoal(g, said, Farm.running, calm(g))
			local what, tone = nowText()
			color(dot, "BackgroundColor3", tone)
			put(doing, "Text", what)
			put(goalName, "Text", t.name)
			put(big, "Text", t.big)
			put(big, "TextSize", string.find(t.big, "%d") and 36 or 26) -- a word is longer than a time
			color(big, "TextColor3", t.timed and "accent" or "text")
			put(bigLight, "Enabled", t.timed == true)
			put(under, "Text", t.under)
			put(detail, "Text", t.detail)
			put(detail, "Visible", t.detail ~= "")
			setGoal(t.share, t.share >= 1 and "good" or "accent")
			put(percent, "Text", t.timed and math.floor(t.share * 100) .. "%" or "") -- without a time the big number says it
			put(goalBar, "Size", UDim2.new(1, -2 * INNER - (t.timed and 46 or 0), 0, 10))
			local plan = nil
			pcall(function()
				plan = api.brain.refresh()
			end)
			local best = type(plan) == "table" and (plan.buy or plan.target) or nil
			local price = best and best.cost and Ctx.lg(best.cost)
			if price and g and g.req == price then -- the goal says it already
				best = nil
			end
			put(buy, "Visible", best ~= nil)
			if best then
				local eta = plan.buy and 0 or plan.wait or price and timeTo(price)
				local wait = eta and eta < 1 and "affordable now" or Farm.running and eta and eta < 86400 * 30 and (narrow() and "" or "about ") .. Logic.clock(eta) or ""
				local room = math.ceil(Logic.hubTextWidth(wait) * 0.92) + 6
				put(buyWhat, "Text", tostring(best.label or best.id) .. (price and not (eta and eta < 1) and " at " .. amount(price) or ""))
				put(buyWhat, "Size", UDim2.new(1, -2 * INNER - 66 - room, 0, 16))
				put(buyWhen, "Text", wait)
				put(buyWhen, "Size", UDim2.fromOffset(room, 16))
			end
		end
		local function paintNeeds()
			local all = listOf("goals")
			local first: any, list, done = nil, {}, 0
			for _, x in all do
				if met(x) then
					done += 1
				elseif not first and not x.locked then
					first = x
				elseif #list < 4 then
					table.insert(list, x)
				end
			end
			local own = first and type(first.needs) == "table" and #first.needs > 0 and first.needs or nil
			local n = paintChecks(own or list)
			put(frameOf(needs), "Visible", own ~= nil or #list > 0)
			put(frameOf(needs).Title, "Text", own and tostring(first.name) .. " needs" or "After that")
			put(needsCount, "Text", own and (first.stops or ("%d of %d done"):format(n, #own)) or ("%d of %d done"):format(done, #all))
		end
		local function paintMoney()
			local live = moneyLg()
			put(frameOf(money), "Visible", live ~= nil)
			if not live then
				return
			end
			put(frameOf(money).Title, "Text", moneyName())
			put(value, "Text", amount(live))
			put(pace, "Text", paceWords())
			local values: any = {}
			for i = 1, CHART - 1 do
				values[i] = ten[#ten - (CHART - 1) + i] or false
			end
			values[CHART] = live
			paintColumns(values)
		end
		local function paintTiles()
			local list = table.clone(listOf("tiles"))
			table.insert(list, { "Running for", Farm.running and Logic.clock(os.clock() - Farm.started) or "Stopped", "Running" })
			table.insert(list, { "Actions sent", sentCalls(), "Actions" })
			table.insert(list, { "Errors", Ctx.stats.errors })
			local short = narrow()
			for i, t in list do
				local w = tileAt(i)
				local col, row = (i - 1) % ACROSS, (i - 1) // ACROSS
				local span = i == #list and ACROSS - col or 1 -- the last one takes what is left of its line
				local v = t[2]
				local s = v == nil and "-" or type(v) == "string" and tonumber(v) == nil and v or amount(Ctx.lg(v))
				put(w.frame, "Position", UDim2.new(col / ACROSS, col * GAP / ACROSS, 0, row * (TILE + GAP)))
				put(w.frame, "Size", UDim2.new(span / ACROSS, -GAP * (ACROSS - span) / ACROSS, 0, TILE))
				put(w.frame, "Visible", true)
				put(w.label, "Text", tostring(short and t[3] or t[1]))
				put(w.value, "Text", s)
				color(w.value, "TextColor3", (s == "0" or s == "-" or s == "Stopped") and "soft" or "text")
			end
			for i = #list + 1, #tiles do
				put(tiles[i].frame, "Visible", false)
			end
			put(grid, "Size", UDim2.new(1, 0, 0, math.ceil(#list / ACROSS) * (TILE + GAP) - GAP))
		end
		local function paintNews()
			local list = history(3)
			if not list then
				list = {}
				for i, l in (Logic.pageLog(Ctx.LOG, "milestone", 3)) do
					list[i] = { at = string.sub(l.at, 1, 5), title = capital(l.text), sub = "" }
				end
			end
			for i, w in lines do
				local m = list[i]
				put(w.frame, "Visible", m ~= nil)
				if m then
					put(w.title, "Text", m.title)
					put(w.sub, "Text", m.sub)
					put(w.sub, "Visible", m.sub ~= "")
					put(w.at, "Text", m.at)
				end
			end
			put(noNews, "Visible", #list == 0)
		end
		return {
			paint = function() -- a piece that fails must not take the others with it
				H.guard("home goal", paintGoal)
				H.guard("home needs", paintNeeds)
				H.guard("home money", paintMoney)
				H.guard("home numbers", paintTiles)
				H.guard("home milestones", paintNews)
			end,
		}
	end

	-- Progress --------------------------------------------------------------------------------------
	local function buildProgress(p)
		local top = H.card(p.wide, "Money", 1)
		frameOf(top).Name = "History"
		local pace = side(top)
		local paintColumns = chartOf(top, 1, LONG, 84)
		local from = axisOf(top, 2, "")
		local none = H.card(p.wide, "Goals", 2)
		frameOf(none).Name = "Empty"
		H.pad(INNER, 0, INNER, 12).Parent = text(none, "small", { Name = "None", Text = "No goals are set up for this game yet." })
		local cards: any = {} -- one per group, in the order the game part names them
		local function paintHistory()
			local live = moneyLg()
			put(frameOf(top), "Visible", live ~= nil)
			if not live then
				return
			end
			put(frameOf(top).Title, "Text", moneyName() .. " since the start")
			put(pace, "Text", paceWords())
			local values: any = {}
			for i = 1, LONG - 1 do -- from the right: the left side is empty until there is enough
				values[i] = session[#session - (LONG - 1) + i] or false
			end
			values[LONG] = live
			paintColumns(values)
			local minutes = (LONG - 1) * session.step / 60
			put(from, "Text", minutes < 90 and ("%d min ago"):format(math.round(minutes)) or ("%.1f h ago"):format(minutes / 60))
		end
		local function fit() -- like the window does it: without a card on the right the left column gets the whole width
			local lone = #p.right:GetChildren() <= 1
			put(p.right, "Visible", not lone)
			put(p.left, "Size", not p.narrow() and not lone and UDim2.new(0.5, -6, 0, 0) or UDim2.new(1, 0, 0, 0))
		end
		local function paintGoals()
			local groups, order, fresh = {}, {}, false
			for _, x in listOf("goals") do
				local name = tostring(x.group or "Goals")
				if not groups[name] then
					groups[name] = {}
					table.insert(order, name)
				end
				table.insert(groups[name], x)
			end
			local high = { 0, 0 } -- rows in the left and the right column
			for i, name in order do
				local c, list = cards[name], groups[name]
				if not c then
					local rows = H.card(p.left, name, i)
					c = { rows = rows, count = side(rows), paint = checks(rows) }
					cards[name] = c
					fresh = true
				end
				local at = high[1] <= high[2] and 1 or 2
				high[at] += #list + 1
				put(frameOf(c.rows), "Parent", at == 1 and p.left or p.right)
				put(frameOf(c.rows), "LayoutOrder", i)
				put(frameOf(c.rows), "Visible", true)
				local done = c.paint(list)
				put(c.count, "Text", #list > 1 and ("%d of %d done"):format(done, #list) or "")
			end
			for name, c in cards do
				if not groups[name] then
					put(frameOf(c.rows), "Visible", false)
				end
			end
			put(frameOf(none), "Visible", #order == 0)
			if fresh then
				fit()
			end
		end
		H.guard("progress goals", paintGoals) -- the window asks right after this which columns hold something
		return {
			paint = function()
				H.guard("progress history", paintHistory)
				H.guard("progress goals", paintGoals)
			end,
		}
	end

	-- Log ---------------------------------------------------------------------------------------------
	local LOG_LINES = 60
	-- name, kind, count, and where the button stands: left edge and width as shares of the line
	local FILTERS: any = { { "All", nil, "all", 0, 0.16 }, { "Milestones", "milestone", "milestone", 0.16, 0.34 }, { "Problems", "problem", "problem", 0.5, 0.29 } }
	local TONES: any = { problem = "warn", milestone = "accent", quiet = "soft", info = "text" }
	local function buildLog(p)
		local want: any, chosen = nil, 1
		local dirty = true
		local tools = box({ Name = "Tools", LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 36), Parent = p.wide })
		local chips: any = {}
		local paint: any = nil
		for i, f in FILTERS do
			local b, state = H.button(tools, {
				Name = f[1],
				text = f[1],
				Position = UDim2.fromScale(f[4], 0),
				Size = UDim2.new(f[5], -8, 1, 0),
				TextSize = 16,
				fn = function()
					chosen, want, dirty = i, f[2], true
					paint()
				end,
			})
			chips[i] = { button = b, state = state }
		end
		local setClip: any = setclipboard or toclipboard
		if setClip then
			local state: any = nil
			state = select(2, H.button(tools, {
				Name = "Copy",
				text = "Copy",
				Position = UDim2.fromScale(0.79, 0),
				Size = UDim2.fromScale(0.21, 1),
				TextSize = 16,
				fn = function()
					local out = {}
					for _, line in Ctx.LOG do
						if want == nil or select(3, Logic.pageLogLine(line)) == want then
							table.insert(out, line)
						end
					end
					local ok = pcall(setClip, table.concat(out, "\n"))
					state.label(ok and "Copied" or "Failed")
					task.delay(1.5, function()
						if H.alive then
							H.guard("copy button", state.label, "Copy")
						end
					end)
				end,
			}))
		end
		local card = H.card(p.wide, nil, 2)
		frameOf(card).Name = "Lines"
		local note = text(card, "small", { Name = "Note", LayoutOrder = 0 })
		H.pad(INNER, 12, INNER, 10).Parent = note
		local rows: any = {}
		local function rowAt(i): any
			if not rows[i] then
				local f = block(card, i, "Line" .. i)
				hairline(f)
				local texts = box({ Name = "Texts", Position = UDim2.fromOffset(INNER + 68, 0), Size = UDim2.new(1, -2 * INNER - 68, 0, 0), AutomaticSize = AUTO, Parent = f }, { H.list(2), H.pad(0, 9, 0, 9) })
				rows[i] = {
					frame = f,
					at = text(f, "small", { Name = "At", Position = UDim2.fromOffset(INNER, 10), Size = UDim2.fromOffset(64, 16) }),
					text = text(texts, "body", { Name = "Text", LayoutOrder = 1 }),
					sub = text(texts, "small", { Name = "Sub", LayoutOrder = 2, Visible = false }),
				}
			end
			return rows[i]
		end
		local seen: any, seenCount, seenErrors = nil, -1, -1
		local lookAt = 0
		function paint()
			local LOG = Ctx.LOG
			if want == "milestone" and os.clock() >= lookAt then -- the file grows without a new line in the log
				lookAt, dirty = os.clock() + 10, true
			end
			if not dirty and #LOG == seenCount and LOG[#LOG] == seen and Ctx.stats.errors == seenErrors then
				return
			end
			dirty, seen, seenCount, seenErrors = false, LOG[#LOG], #LOG, Ctx.stats.errors
			local list, count = Logic.pageLog(LOG, want, LOG_LINES)
			local file = history(LOG_LINES)
			local old = want == "milestone" and file or nil
			for i, f in FILTERS do
				local many = i == 2 and file and #file or count[f[3]]
				chips[i].state.label(f[1] .. (i > 1 and many > 0 and " " .. many or ""))
				chips[i].state.style(i == chosen and "accent" or "plain")
			end
			local shown = old or list
			local errors = Ctx.stats.errors
			put(note, "Text", old and "Newest first, from all sessions. The full list is in " .. HISTORY
				or #shown == 0 and (want == "problem" and "No problems. Good." or want and "No milestones yet" or "Nothing happened yet")
				or "Newest first" .. (errors == 0 and "" or errors == 1 and ", 1 error since the start" or ", " .. errors .. " errors since the start"))
			for i, l in shown do
				local w = rowAt(i)
				local kind = l.kind or "milestone"
				put(w.frame, "Visible", true)
				put(w.at, "Text", l.at)
				put(w.text, "Text", l.title or capital(l.text) .. (l.same > 1 and (" (%d times)"):format(l.same) or ""))
				put(w.text, "Font", kind == "milestone" and H.BOLD or H.FONT)
				color(w.text, "TextColor3", TONES[kind] or "text")
				put(w.sub, "Text", l.sub or "")
				put(w.sub, "Visible", l.sub ~= nil)
			end
			for i = #shown + 1, #rows do
				put(rows[i].frame, "Visible", false)
			end
		end
		return { paint = paint }
	end

	H.nextGoal = goalNow -- the small bar of 97_ui names the same goal as Home
	H.page({ id = "Home", build = buildHome })
	H.page({ id = "Progress", build = buildProgress })
	H.page({ id = "Log", build = buildLog })
end
