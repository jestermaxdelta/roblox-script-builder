--[[ Report: what script and game really do, in files, so that somebody outside the game can judge a run. <slug>_ is GAME.slug
	_status.txt    every 10 s, also while stopped. _status_last.txt = the last one of the session before
	_report.txt    every 60 s of running and at the end: what worked, what was ignored. _report_last.txt = the session before
	_history.txt   one line per milestone with date and time, all sessions
	_state.json    the player's data as flat paths, first after 40 s, then every 5 min: a start state for the simulator. _state_prev.json = the one before
	_ask.txt       write "status", "report" or "state" into it from outside: done within 10 s, then the file is empty again
	Watches only: sends nothing, moves nothing. Every entry point runs in guard(), a mistake here never reaches the farm.

	Everything it knows about the game comes from one table, set in 05_game.luau. Every field may be missing, it is read when it is needed:
	Ctx.REPORT = {
		money = { { name = "Cash", path = { "stats", "cash" } } },          -- the first one is the main currency
		marks = {                                                           -- milestones: time line, history, news, Discord
			{ name = "rebirth", path = { "stats", "rebirths" }, run = true }, -- run: the reset that takes most away, starts a new block. At most one
			{ name = "Speed", path = { "upgrades", "Speed" }, step = 10 },    -- every 10th level is one
			{ name = "zone", get = function() return { Desert = true } end }, -- a list: every name that becomes true (or more than 0) is one
			-- the panel and Discord read this list too, with more fields: best, say, kind (97_ui), record (93_server; not in the files here)
		},
		requests = {                                                        -- what a request changes when it worked, see Logic.repWatch
			Click = "change stats/cash",                                      -- "-" = count only
			BuyUpgrade = { change = "up upgrades/{1}", by = 1,                -- by: count separately for each value of this argument
				price = function(name) return 100, { "stats", "cash" } end,     -- price and where the money is
				at = function(name) return Vector3.zero, "board" end,           -- where the game's own button is
				secret = false, moves = false },                                -- secret: never write the arguments. moves: it moves the character
		},
		spots = { { name = "Daily pad", at = function() return Vector3.zero end, radius = 10, gives = "daily/at", patience = 20 } },
		words = { Rebirth = "Rebirth" },                                    -- a server text with this word belongs to this request
		record = { { "stats", "cash" } },                                   -- paths, or a function that returns a (nested) table
		plain = function(t) return "1.5e404" end,                           -- a big-number object as text, nil = an ordinary table
		quiet = 600,                                                        -- seconds without any growth that count as a problem
	}
	Ctx.statusLines: the game's own lines for the status file, { label, fn } or fn() -> text. Ctx.row() lines are in it as well.
	Ctx.heard(text): hand every message the server shows the player to this, it goes to the request it answers. ]]
--<<PURE
do
	-- "how path [wanted value]", alternatives split by "|". In the path {1} is the first argument, {name} is a field of the first argument.
	-- how: up / down = the amount grows / shrinks, is = becomes the wanted value, count = more entries, change = anything else.
	-- -> list of { how, path = { parts }, want }, nil when there is nothing to watch
	function Logic.repWatch(text, args)
		if type(text) ~= "string" or text == "-" or text == "" then
			return nil
		end
		local function fill(s)
			return (string.gsub(s, "{(%w*)}", function(name)
				local i, first = tonumber(name), args[1]
				if name == "" or i then
					return tostring(args[i or 1])
				end
				return tostring(type(first) == "table" and first[name] or nil)
			end))
		end
		local out = {}
		for _, one in string.split(text, "|") do
			local words = string.split(one, " ")
			local path = {}
			for _, part in string.split(words[2] or "", "/") do
				table.insert(path, fill(part))
			end
			table.insert(out, { how = words[1], path = path, want = words[3] and fill(words[3]) or nil })
		end
		return out
	end
	function Logic.repChanged(w, before, after)
		if w.how == "up" or w.how == "count" then
			return after > before
		elseif w.how == "down" then
			return after < before
		elseif w.how == "is" then
			return tostring(after) == w.want
		end
		return after ~= before
	end
	function Logic.repCount(v) -- entries that are true, a text or not zero, also in nested tables
		if type(v) ~= "table" then
			return (v and v ~= 0) and 1 or 0
		end
		local n = 0
		for _, x in v do
			n += Logic.repCount(x)
		end
		return n
	end
	function Logic.repPayload(args) -- { "Speed", { max = true } } -> "Speed max=true"
		local out = {}
		for i = 1, args.n or #args do
			local a = args[i]
			if type(a) == "table" then
				local fields = {}
				for k, v in a do
					if v ~= false then
						table.insert(fields, tostring(k) .. "=" .. tostring(v))
					end
				end
				table.sort(fields)
				table.insert(out, table.concat(fields, " "))
			elseif a ~= nil then
				table.insert(out, tostring(a))
			end
		end
		return string.sub(table.concat(out, " "), 1, 120)
	end
	-- did it take its price? log10 of: money before, money right after, the price
	function Logic.repCharged(before, low, price)
		if before == -math.huge or price == -math.huge or before == math.huge or price == math.huge then
			return "unknown"
		end
		local share, left = math.min(1, 10 ^ (price - before)), 10 ^ (low - before)
		if share < 0.02 then
			return "unknown" -- too small to see
		elseif left <= 1 - share * 0.5 then
			return "yes"
		end
		return left >= 1 - share * 0.1 and "no" or "unknown"
	end
	-- yes = stays with a second gain, no = stays where the price was in hand for 5 s after the first gain and nothing came
	function Logic.repRepeats(yes, no)
		if yes > 0 then
			return no > 0 and ("yes in %d stays, no in %d"):format(yes, no) or ("yes (%d stays)"):format(yes)
		end
		return no > 0 and ("no (%d stays)"):format(no) or "unknown"
	end
	function Logic.repWrap(head, items, width) -- texts joined to lines of about `width` characters, the first one starts with `head`
		local out, line = {}, head
		for i, s in items do
			local piece = s .. (i < #items and "," or "")
			if #line + #piece + 1 > width and line ~= head then
				table.insert(out, line)
				line = "     " .. piece
			else
				line ..= " " .. piece
			end
		end
		table.insert(out, line)
		return out
	end
	function Logic.repTake(lines, max) -- the first `max` lines, the last of them says how many are missing
		if #lines <= max then
			return lines
		end
		local out = table.move(lines, 1, max - 1, 1, {})
		table.insert(out, ("  ... %d more lines"):format(#lines - max + 1))
		return out
	end
	function Logic.repClean(text, names) -- server message without markup, player names and long numbers
		text = string.gsub(text, "<[^>]*>", "")
		for _, name in names do
			if #name > 0 then
				text = string.gsub(text, (string.gsub(name, "%p", "%%%0")), "(player)")
			end
		end
		text = string.gsub(text, "@[%w_]+", "(player)")
		text = string.gsub(text, "%d%d%d%d%d%d%d+", "(number)")
		return string.sub((string.gsub(text, "%s+", " ")), 1, 90)
	end
	-- growth ---------------------------------------------------------------------------------
	-- samples = { { t, lg } }, oldest first, about `window` seconds. Starts over when more than 90% is gone: a reset must not count as a loss
	function Logic.repSample(samples, t, lg, window)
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
	-- log10 of the gain per minute, decades (x10) per minute; nil = too short to tell
	function Logic.repPace(samples, least): (number?, number?)
		local a, b = samples[1], samples[#samples]
		if not a or b.t - a.t < least then
			return nil, nil
		end
		return Logic.lgSub(b.lg, a.lg) + math.log10(60 / (b.t - a.t)), (b.lg - a.lg) / (b.t - a.t) * 60
	end
	function Logic.repPaceText(gain, decades)
		if not gain then
			return "measuring"
		elseif gain == -math.huge then
			return decades < -0.0005 and "falling" or "not growing"
		end
		local text = "+" .. Logic.fmtLg(gain) .. " a minute"
		return decades >= 0.01 and text .. ", x10 every " .. Logic.clock(60 / decades) or text
	end
	-- seconds until `have` (log10) is `need`: the smaller one of steady and of growing income. nil = unknown
	function Logic.repLeft(have, need, gain, decades): number?
		if have >= need then
			return 0
		elseif not gain or gain == -math.huge then
			return nil
		end
		local steady = 60 * 10 ^ math.min(12, Logic.lgSub(need, have) - gain)
		local growing = decades > 0.01 and (need - have) / decades * 60 or math.huge
		return math.min(steady, growing)
	end

	-- time line ------------------------------------------------------------------------------
	-- a mark as the time line wants it: a number (cut to its step) or { [name] = 0 or 1 }
	function Logic.repMark(v, step)
		if type(v) == "table" then
			local out = {}
			for name, x in v do
				out[tostring(name)] = (x == true or (type(x) == "number" and x > 0)) and 1 or 0
			end
			return out
		elseif type(v) == "boolean" then
			return v and 1 or 0
		end
		v = tonumber(v) or 0
		step = step or 1
		return v == v and v < 1e15 and math.floor(v / step + 1e-9) * step or 0
	end
	-- snap = { run = n, clock = "04:30:32", marks = { [name] = Logic.repMark } }, order = { { name, step } }.
	-- line = { last, start, runs = { { run, at, seen, items = { [mark] = { text } } } } }: one block per run, each milestone once per block
	function Logic.repTimeline(line, t, snap, order)
		local last = line.last
		line.last = snap
		if not last then
			line.start = snap
			line.runs = { { run = snap.run, at = t, clock = snap.clock, seen = {}, items = {} } }
			return
		end
		if snap.run > last.run then
			table.insert(line.runs, { run = snap.run, at = t, clock = snap.clock, seen = {}, items = {} })
			if #line.runs > 30 then -- a night of quick resets
				table.remove(line.runs, 1)
			end
		end
		local run = line.runs[#line.runs]
		local function add(cat, name)
			local list = run.items[cat] or {}
			run.items[cat] = list
			if not run.seen[cat .. " " .. name] and #list < 40 then
				run.seen[cat .. " " .. name] = true
				table.insert(list, name .. " " .. Logic.clock(t))
			end
		end
		for _, m in order do
			local new, old = snap.marks[m.name], last.marks[m.name]
			if type(new) == "number" then
				local step = m.step or 1
				for n = math.max((type(old) == "number" and old or 0) + step, new - 40 * step), new, step do
					add(m.name, tostring(n))
				end
			elseif type(new) == "table" then
				local names = {}
				for name, v in new do
					if v > (type(old) == "table" and old[name] or 0) then
						table.insert(names, name)
					end
				end
				table.sort(names)
				for _, name in names do
					add(m.name, name)
				end
			end
		end
	end
	function Logic.repTimelineText(line, order, runName, width)
		local out = {}
		if not line.start then
			return out
		end
		local first = { ("%s %d"):format(runName, line.start.run) }
		for _, m in order do
			local v = line.start.marks[m.name]
			if type(v) == "table" then
				local names = {}
				for name, n in v do
					if n > 0 then
						table.insert(names, name)
					end
				end
				table.sort(names)
				v = #names > 0 and table.concat(names, " ") or "none"
			end
			table.insert(first, m.name .. " " .. tostring(v))
		end
		for _, l in Logic.repWrap("  at the start:", first, width) do
			table.insert(out, l)
		end
		for _, run in line.runs do
			table.insert(out, ("  %s %d from %s"):format(runName, run.run, Logic.clock(run.at)) .. (run.clock and " (" .. run.clock .. ")" or ""))
			for _, m in order do
				if run.items[m.name] then
					for _, l in Logic.repWrap("    " .. m.name .. ":", run.items[m.name], width) do
						table.insert(out, l)
					end
				end
			end
		end
		return out
	end

	-- history --------------------------------------------------------------------------------
	-- one line per milestone, kept over restarts: "2026-12-23 04:30:32 | rebirth 4 | Speed 20 + zone Desert | Cash 1.04e340"
	function Logic.repHistoryLine(date, runName, run, what, money)
		return ("%s | %s %d | %s | %s"):format(date, runName, run, what, money)
	end
	-- what the lines at the end of the file already say about this run: { run, seen = { ["Speed 20"] = true }, best = { Speed = 20 } }
	function Logic.repKnown(text, run)
		local known = { run = run, seen = {}, best = {} }
		local lines = string.split(text, "\n")
		for i = #lines, 1, -1 do
			local cells = string.split(lines[i], " | ")
			local n = cells[4] and tonumber(string.match(cells[2], " (%d+)$"))
			if n and n ~= run then
				break
			elseif n then
				for _, one in string.split(cells[3], " + ") do
					known.seen[one] = true
					local name, best = string.match(one, "^(.+) (%d+)$")
					if name then
						known.best[name] = math.max(known.best[name] or 0, tonumber(best) or 0)
					end
				end
			end
		end
		return known
	end
	-- what is new between two looks. A milestone counts once per run: many games give levels and zones back after each reset
	function Logic.repNews(last, snap, known, order, runName)
		local news = {}
		if snap.run ~= known.run then
			known.run, known.seen, known.best = snap.run, {}, {}
			if snap.run > last.run then
				table.insert(news, ("%s %d"):format(runName, snap.run))
			end
		end
		for _, m in order do
			local new, old = snap.marks[m.name], last.marks[m.name]
			if type(new) == "number" then
				local best = known.best[m.name] or 0
				if new > best then
					if new > (type(old) == "number" and old or 0) or snap.run > last.run then
						table.insert(news, ("%s %d"):format(m.name, new))
					end
					known.best[m.name] = new
				end
			elseif type(new) == "table" then
				local names = {}
				for name, v in new do
					if v > (type(old) == "table" and old[name] or 0) then
						table.insert(names, m.name .. " " .. name)
					end
				end
				table.sort(names)
				for _, what in names do
					if not known.seen[what] then
						known.seen[what] = true
						table.insert(news, what)
					end
				end
			end
		end
		return news
	end
	function Logic.repAppend(text, line, max) -- the file text with one more line, only the last `max` lines
		local lines = {}
		for _, l in string.split(text, "\n") do
			l = string.gsub(l, "\r$", "")
			if l ~= "" then
				table.insert(lines, l)
			end
		end
		table.insert(lines, line)
		return table.concat(lines, "\n", math.max(1, #lines - max + 1)) .. "\n"
	end

	-- which waiting request does a server message belong to? waiting = { { key, label, said } }, oldest first.
	-- A text with one of the words goes to that request only, any other text only when a single kind is waiting. nil = nobody knows
	function Logic.repAddressee(text, waiting, words)
		local keys, named = {}, false
		for word, key in words do
			if string.find(text, "%f[%a]" .. word .. "%f[%A]") then
				keys[key], named = true, true
			end
		end
		local first, label = nil, nil
		for _, note in waiting do
			if not named or keys[note.key] then
				if label and label ~= note.label then
					return nil
				end
				label = note.label
				first = first or (not note.said and note or nil)
			end
		end
		return first
	end

	-- { stats = { cash = 5 } } -> { ["stats/cash"] = 5 }. Only what JSON can carry: no functions, instances, nan or inf.
	-- plain(t) -> text for a big-number object, nil for an ordinary table
	function Logic.repFlat(source, plain)
		local out, n, seen = {}, 0, {}
		local function walk(v, path, deep)
			local kind = type(v)
			if kind == "table" then
				local big = plain and path ~= "" and plain(v)
				if big ~= nil and big ~= false then
					out[path] = big
					n += 1
				elseif deep <= 8 and not seen[v] then
					seen[v] = true -- on the way down only: the same table may stand in two places
					for k, x in v do
						walk(x, path == "" and tostring(k) or path .. "/" .. tostring(k), deep + 1)
					end
					seen[v] = nil
				end
			elseif kind == "string" or kind == "boolean" or (kind == "number" and v == v and math.abs(v) ~= math.huge) then
				out[path] = v
				n += 1
			end
		end
		walk(source, "", 0)
		return out, n
	end
end
--PURE>>
do
	local GAME: any = Ctx.GAME or { name = "Farm", slug = "farm", version = "?" }
	local SLUG = tostring(GAME.slug)
	local VERSION = tostring(GAME.version or Ctx.VERSION)
	local api: any = Ctx -- fields that other parts may or may not set
	local genv: any = (getgenv and getgenv()) or _G
	local FILE = {
		status = Ctx.STATUS_FILE or SLUG .. "_status.txt", statusOld = SLUG .. "_status_last.txt",
		report = SLUG .. "_report.txt", reportOld = SLUG .. "_report_last.txt",
		history = SLUG .. "_history.txt", state = SLUG .. "_state.json", stateOld = SLUG .. "_state_prev.json", ask = SLUG .. "_ask.txt",
	}
	local END = "== end" -- last line of a text file: writing is not atomic, a reader that does not see it reads again
	local KEEP = 300 -- lines of the history
	local JUDGE, FORGET = 3, 10 -- s until a request counts as ignored, s until a late change no longer counts
	local WAITING = 3 -- requests of one kind that wait for their change at the same time; the rest is only counted (a clicker sends 20 a second)
	local ROW = 3 -- ignored this often in a row = a problem
	local OFF = 8 -- studs from the target that count as pulled back
	local IDLE = 5 -- s on a spot, ready, and no second gain = it does not repeat
	local RECENT = 600 -- s that a problem stays in the list after it was last seen
	local WIDTH = 170

	-- the switch CFG.StatusFile is made in 99_main, which writes a short status itself when there is no Ctx.statusText
	Ctx.option({ tab = "Farming", section = "Files", kind = "toggle", key = "Report", default = true, title = "Run report", hint = "Saves to a file what worked and what did not", order = 2 })
	Ctx.option({ tab = "Farming", section = "Files", kind = "toggle", key = "ReportHistory", default = true, title = "Milestone history",
		hint = "Keeps the time of every milestone", needs = "Report", order = 3 })
	Ctx.option({ tab = "Farming", section = "Files", kind = "toggle", key = "StateFile", default = true, title = "State file", hint = "Saves your game values every 5 minutes", order = 4 })

	local own = { errors = 0, last = "" }
	local function guard(fn, ...): any
		local ok, r = pcall(fn, ...)
		if ok then
			return r
		end
		own.errors += 1
		own.last = string.sub(tostring(r), 1, 150)
		return nil
	end
	local function spec(): any
		return type(api.REPORT) == "table" and api.REPORT or {}
	end
	local loaded, loadedAt = os.clock(), os.date("%Y-%m-%d %H:%M:%S")
	local ran = 0 -- s with the farm running

	-- files ----------------------------------------------------------------------------------
	local cannot = {} -- file -> true: said once. A full disk must not fill the log as well
	local function put(file, text)
		if not writefile then
			return false
		end
		local ok, err = pcall(writefile, file, text)
		if not ok and not cannot[file] then
			cannot[file] = true
			Ctx.log("cannot write " .. file .. ": " .. string.sub(tostring(err), 1, 100))
		end
		return ok
	end
	local function take(file): string?
		local ok, text = pcall(function()
			return isfile and readfile and isfile(file) and readfile(file) or nil
		end)
		return ok and type(text) == "string" and text or nil
	end
	local moved = {}
	local function keepOld(file, old) -- the first save of a session puts the file of the session before aside: after a crash it is the only witness
		if not moved[file] then
			moved[file] = true
			local text = take(file)
			if text and text ~= "" then
				put(old, text)
			end
		end
	end

	-- values ---------------------------------------------------------------------------------
	local function val(path)
		return Ctx.val(type(path) == "table" and path or string.split(tostring(path), "/"))
	end
	local function lgOf(path): number
		local v = val(path)
		if type(v) == "number" then
			return v > 0 and math.log10(v) or -math.huge
		end
		return v ~= nil and Ctx.lg(v) or -math.huge
	end
	local function fmt(lg)
		return Logic.fmtLg(lg)
	end
	local function read(w)
		local v = nil
		if type(w.path) == "function" then
			v = w.path()
		else
			v = val(w.path)
		end
		if w.how == "up" or w.how == "down" then
			return type(v) == "number" and v or lgOf(w.path)
		elseif w.how == "count" or type(v) == "table" then
			return Logic.repCount(v)
		end
		return v == nil and "nil" or v
	end
	local function marks(): { any }
		return spec().marks or {}
	end
	local function runMark(): any
		for _, m in marks() do
			if m.run then
				return m
			end
		end
		return nil
	end
	local function runName()
		local m = runMark()
		return m and m.name or "run"
	end
	local function order() -- the marks of the time line: the run itself is its heading
		local out = {}
		for _, m in marks() do
			if not m.run and not m.record then
				table.insert(out, m)
			end
		end
		return out
	end
	local function mark(m): any
		return Logic.repMark(guard(function()
			if m.get then
				return m.get()
			end
			return val(m.path)
		end), m.step)
	end
	local function snapshot()
		local snap: any = { clock = os.date("%H:%M:%S"), run = 0, marks = {} }
		for _, m in marks() do
			local v = mark(m)
			if m.run then
				snap.run = type(v) == "number" and v or 0
			else
				snap.marks[m.name] = v
			end
		end
		return snap
	end

	-- money ----------------------------------------------------------------------------------
	local flow: any = {} -- name -> { short, long } samples
	local peak, peakAt = -math.huge, 0 -- most money within the last 3 s: a reset has taken it by the time its milestone is seen
	local grown: any = { lg = nil, at = os.clock() } -- when anything last moved: the main money by 1% or a mark
	local function money(): { any }
		return spec().money or api.MONEY and { { name = api.MONEY.label or "Money", path = api.MONEY.path } } or {}
	end
	local function sampleMoney()
		local now = os.clock()
		for i, m in money() do
			local f = flow[m.name] or { short = {}, long = {} }
			flow[m.name] = f
			local lg = lgOf(m.path)
			Logic.repSample(f.short, now, lg, 60)
			Logic.repSample(f.long, now, lg, 600)
			if i == 1 and lg ~= grown.lg and (grown.lg == nil or not (math.abs(lg - grown.lg) < 0.0043)) then
				grown.lg, grown.at = lg, now
			end
		end
	end
	local function pace(name): (number?, number?)
		local f = flow[name]
		if not f then
			return nil, nil
		end
		local gain, decades = Logic.repPace(f.short, 20)
		if gain == -math.huge then -- a purchase in the last minute: the longer look still shows the income
			local g2, d2 = Logic.repPace(f.long, 60)
			if g2 and g2 ~= -math.huge then
				return g2, d2
			end
		end
		return gain, decades
	end

	-- problems -------------------------------------------------------------------------------
	local found: any = {} -- key -> { text, at, since, said }
	local function problem(key, text, known) -- known = somebody else has logged it
		local p = found[key]
		if not p then
			p = { since = os.clock(), said = -math.huge }
			found[key] = p
		end
		p.text, p.at = text, os.clock()
		if not known and os.clock() - p.said >= RECENT then
			p.said = os.clock()
			Ctx.log("noticed: " .. text)
		end
	end
	function api.problems(): { string } -- for the status file, the panel and Discord, the oldest first
		local list, out, now = {}, {}, os.clock()
		for key, p in table.clone(found) do
			if now - p.at < RECENT then
				table.insert(list, p)
			else
				found[key] = nil
			end
		end
		table.sort(list, function(a, b)
			return a.since < b.since
		end)
		for _, p in list do
			table.insert(out, p.text)
		end
		return out
	end

	-- news: history file, events for other parts -------------------------------------------------
	api.newsLog = {} -- the last 20: { at = os.time(), text }
	local known: any = nil -- what the file already says about this run
	local function history(run, what, lg)
		if not CFG.ReportHistory or not writefile then
			return
		end
		-- a file that is there but cannot be read is left alone, never replaced by a short one
		local text = isfile and isfile(FILE.history) and readfile(FILE.history) or ""
		if type(text) == "string" then
			local m = money()[1]
			put(FILE.history, Logic.repAppend(text, Logic.repHistoryLine(os.date("%Y-%m-%d %H:%M:%S"), runName(), run, what, m and m.name .. " " .. fmt(lg) or "-"), KEEP))
		end
	end
	local function milestones(last, snap)
		if not known then
			known = Logic.repKnown(take(FILE.history) or "", last.run)
			for name, v in last.marks do -- what is there at the start is no news
				if type(v) == "number" then
					known.best[name] = math.max(known.best[name] or 0, v)
				end
			end
		end
		local news = Logic.repNews(last, snap, known, order(), runName())
		if #news > 0 then
			grown.at = os.clock()
			local text = table.concat(news, " + ")
			table.insert(api.newsLog, { at = os.time(), text = text })
			if #api.newsLog > 20 then
				table.remove(api.newsLog, 1)
			end
			history(snap.run, text, peak)
		end
	end
	local noted = false -- the file says that the farm is running
	local function noteRun()
		local on = Farm.running == true
		if not CFG.Report then
			noted = false
			return
		elseif on == noted then
			return
		end
		noted = on
		local m, first = runMark(), money()[1]
		local v = m and mark(m) or 0
		history(type(v) == "number" and v or 0, on and "farm started" or "farm stopped", first and lgOf(first.path) or -math.huge)
	end
	local line: any = {}
	local function scan()
		local snap = snapshot()
		local last = line.last
		Logic.repTimeline(line, ran, snap, order())
		if last then
			guard(milestones, last, snap)
		end
	end

	-- requests -------------------------------------------------------------------------------
	local function playerNames()
		local names = {}
		for _, p in Players:GetPlayers() do
			table.insert(names, tostring(p.Name))
			table.insert(names, tostring(p.DisplayName or ""))
		end
		return names
	end
	local kinds: any = {} -- label -> counts
	local pending: any = {} -- requests waiting for their change
	local messages: any = { raw = {}, list = {}, n = 0 }
	local moveId = 0 -- counts everything that moves the character on purpose
	local function rule(name): any
		local r, allowed = (spec().requests or {})[name], Ctx.ALLOW[name] or {}
		r = type(r) == "string" and { change = r } or r or {}
		return r, allowed
	end
	local function watched(r, allowed, args): any -- what must change: from the table, else the proof of the ALLOW list
		if r.change ~= nil or allowed.proof == nil then
			return Logic.repWatch(r.change, args)
		end
		return { { how = "change", path = type(allowed.proof) == "string" and string.split(allowed.proof, "/") or allowed.proof } }
	end
	local function noteSend(name, ...)
		local args = table.pack(...)
		local r, allowed = rule(name)
		if r.moves then
			moveId += 1
		end
		local label = r.by and args[r.by] ~= nil and name .. " " .. tostring(args[r.by]) or tostring(name)
		local note: any = { key = name, label = label, args = args, at = os.clock(), run = ran, rule = r, judge = allowed.within or JUDGE }
		local k = kinds[label]
		if k and k.waiting >= WAITING then
			note.skip = true -- counted, not followed: nothing is read for it
			return note
		end
		note.watch = watched(r, allowed, args)
		for _, w in note.watch or {} do
			w.before = read(w)
		end
		local m = money()[1]
		note.cash = m and lgOf(m.path) or -math.huge
		if r.price then
			local ok, cost, path = pcall(r.price, ...)
			if ok and cost ~= nil then
				path = path or (m and m.path)
				note.cost, note.path = type(cost) == "number" and (cost > 0 and math.log10(cost) or -math.huge) or Ctx.lg(cost), path
				note.have = path and lgOf(path) or -math.huge
				note.money = type(path) == "table" and tostring(path[#path]) or tostring(path)
			end
		end
		local c, root = Ctx.character()
		note.pos = c and root.Position or nil
		return note
	end
	local function distance(note): (any, any)
		if not note.rule.at or not note.pos then
			return nil, nil
		end
		local ok, pos, name = pcall(note.rule.at, table.unpack(note.args, 1, note.args.n))
		if ok and pos then
			return (note.pos - pos).Magnitude, name or "place"
		end
		return nil, nil
	end
	local function drop(i) -- no answer within FORGET, or the same request was sent again
		local note = table.remove(pending, i)
		local k = kinds[note.label]
		k.waiting -= note.late and 0 or 1
		if note.late and note.dist then
			k.nearIgnored = math.min(k.nearIgnored or math.huge, note.dist)
		end
	end
	local function works(k, note, age)
		k.worked += 1
		k.sum += age
		k.max = math.max(k.max, age)
		k.row = 0
		found["ignored " .. note.label] = nil
	end
	local function fails(k, note)
		k.ignored += 1
		k.row += 1
		note.dist, note.name = distance(note)
		if k.row >= ROW then
			problem("ignored " .. note.label, ("%s was ignored %d times in a row%s"):format(note.label, k.row, note.said and ' ("' .. note.said .. '")' or ""))
		end
		table.insert(k.examples, note)
		if #k.examples > 3 then
			table.remove(k.examples, 1)
		end
	end
	local NOT_SENT = { refused = true, stopped = true, early = true, broken = true } -- the script itself kept it back, Ctx.stats counts those
	local function sent(note, answer, why)
		if not answer and NOT_SENT[why] then
			return
		end
		local judged = note.asked and not note.watch -- a RemoteFunction without a value to watch: its answer decides
		local k = kinds[note.label]
		if not k then
			k = { sent = 0, worked = 0, ignored = 0, late = 0, unseen = 0, row = 0, waiting = 0, sum = 0, max = 0, took = 0, free = 0, examples = {}, known = judged or note.watch ~= nil }
			kinds[note.label] = k
		end
		k.sent += 1
		if note.skip then
			k.unseen += 1
			return
		end
		if note.asked and (answer == nil or answer == false) then
			note.said = why ~= nil and Logic.repClean(why == "timeout" and "no answer" or tostring(why), playerNames()) or nil
		end
		if judged then
			if answer == false or (answer == nil and (why == "timeout" or why == "error")) then
				fails(k, note)
			else
				works(k, note, os.clock() - note.at)
			end
			return
		elseif not note.watch then
			return
		end
		note.id = note.label .. " " .. Logic.repPayload(note.args)
		for i = #pending, 1, -1 do
			if pending[i].late and pending[i].id == note.id then
				drop(i) -- a change from here on belongs to the new request
			end
		end
		k.waiting += 1
		table.insert(pending, note)
	end
	local function example(note)
		local out = { "at " .. Logic.clock(note.run) }
		local args = Logic.repPayload(note.args)
		if args ~= "" then
			table.insert(out, note.rule.secret and "(not shown)" or args)
		end
		if note.cash ~= -math.huge then
			table.insert(out, money()[1].name .. " " .. fmt(note.cash))
		end
		if note.cost then
			table.insert(out, ("cost %s of %s %s"):format(fmt(note.cost), fmt(note.have), note.money))
		end
		if note.dist then
			table.insert(out, ("%.0f studs from the %s"):format(note.dist, note.name))
		elseif note.pos then
			table.insert(out, ("standing at %.0f, %.0f, %.0f"):format(note.pos.X, note.pos.Y, note.pos.Z))
		end
		if note.said then
			table.insert(out, 'server: "' .. note.said .. '"')
		end
		if note.lateBy then
			table.insert(out, ("changed after %.1f s"):format(note.lateBy))
		end
		return table.concat(out, " | ")
	end
	local function judge()
		local now = os.clock()
		for i = #pending, 1, -1 do
			local note = pending[i]
			local k, age, changed = kinds[note.label], now - note.at, false
			for _, w in note.watch do
				changed = changed or guard(function()
					local v = read(w)
					if (w.how == "up" and v < w.before) or (w.how == "down" and v > w.before) then
						w.before = v -- something else moved it the other way, a purchase while clicking: count from there
					end
					return Logic.repChanged(w, w.before, v)
				end) == true
			end
			if changed then
				if note.late then
					k.late += 1
					k.ignored -= 1
					k.row = 0
					note.lateBy = age
					found["ignored " .. note.label] = nil
				else
					works(k, note, age)
				end
				if note.cost and note.path then
					local took = Logic.repCharged(note.have, lgOf(note.path), note.cost)
					k.took += took == "yes" and 1 or 0
					k.free += took == "no" and 1 or 0
				end
				local d = distance(note)
				k.farWorked = d and math.max(k.farWorked or 0, d) or k.farWorked
				k.waiting -= note.late and 0 or 1
				table.remove(pending, i)
			elseif age >= math.max(FORGET, note.judge * 2) then
				drop(i)
			elseif age >= note.judge and not note.late then
				note.late = true
				k.waiting -= 1
				fails(k, note)
			end
		end
	end
	-- the game's popups say why something was refused. Only stored here (this can run in the game's own thread), names are removed in the loop
	function api.heard(text)
		if CFG.Report and Farm.running and text ~= nil and #messages.raw < 20 then
			table.insert(messages.raw, { text = tostring(text), at = os.clock() })
		end
	end
	local function readMessages()
		if #messages.raw == 0 then
			return
		end
		local names = playerNames()
		local raw = messages.raw
		messages.raw = {}
		for _, m in raw do
			local text = Logic.repClean(m.text, names)
			if messages.list[text] then
				messages.list[text] += 1
			elseif messages.n < 30 then
				messages.n += 1
				messages.list[text] = 1
			end
			local waiting = {}
			for _, note in pending do
				if m.at >= note.at and m.at - note.at < note.judge then
					table.insert(waiting, note)
				end
			end
			local note = Logic.repAddressee(text, waiting, spec().words or {})
			if note then
				note.said = text
			end
		end
	end

	-- spots: places where standing gives something ---------------------------------------------
	-- { name, at = () -> Vector3, radius = 10, gives = path, count = the value is a plain counter, ready = () -> could it work now,
	--   patience = s without a gain until it is a problem (20) }
	local spots: any = {} -- name -> counts
	local function leave(p, now)
		local s = p.open
		p.time += now - s.t0
		if s.gains == 0 and s.readyAt and now - s.readyAt >= 3 then
			p.silent += 1
		end
		p.open, p.last = nil, s.value
	end
	local function leaveAll()
		for _, p in spots do
			if p.open then
				leave(p, os.clock())
			end
		end
	end
	local setOut: any = {} -- spot -> its value when the running goTo began: a pad can give before goTo is back
	local function worth(spot): number
		local v = val(spot.gives)
		return type(v) == "number" and v or type(v) == "boolean" and (v and 1 or 0) or lgOf(spot.gives)
	end
	local function stand(p, spot, now)
		local s, value = p.open, worth(spot)
		if not s then
			local first = setOut[spot.name] or value
			s = { t0 = now, value = first, gains = 0, gainAt = now, readyAt = nil, idle = 0, seen = now }
			p.open = s
			p.stays += 1
			p.alone += p.last ~= nil and first > p.last and 1 or 0 -- it also rises while nobody stands here
		end
		local ready = spot.ready == nil or guard(spot.ready) == true
		s.readyAt = ready and (s.readyAt or now) or nil
		if value > s.value then
			local step = spot.count and value - s.value or 1
			p.gains += 1
			p.sum += step
			s.gains += 1
			if s.gains == 1 then
				p.waits += 1
				p.waitSum += now - s.t0
				p.waitMax = math.max(p.waitMax, now - s.t0)
			else
				p.activeTime += now - s.gainAt
				p.activeN += step
				if s.gains == 2 then
					p.yes += 1
					p.no -= s.saidNo and 1 or 0
				end
			end
			s.gainAt, s.idle = now, 0
			found["spot " .. spot.name] = nil
		elseif ready and s.gains == 1 then
			s.idle += now - s.seen
			if s.idle >= IDLE and not s.saidNo then
				s.saidNo = true
				p.no += 1
			end
		end
		if now - s.gainAt >= (spot.patience or 20) then
			problem("spot " .. spot.name, ("standing at %s for %s without getting anything"):format(spot.name, Logic.clock(now - s.gainAt)))
		end
		s.value, s.seen = value, now -- also downwards: a reset takes it away
	end
	local function look()
		local now = os.clock()
		local c, root = Ctx.character()
		local pos = c and root.Position
		for _, spot in spec().spots or {} do
			local at = pos and guard(spot.at)
			local p = spots[spot.name]
			if at and (pos - at).Magnitude <= (spot.radius or 10) then
				if not p then
					p = { count = spot.count, stays = 0, time = 0, gains = 0, sum = 0, activeTime = 0, activeN = 0, waits = 0, waitSum = 0, waitMax = 0, silent = 0, yes = 0, no = 0, alone = 0 }
					spots[spot.name] = p
				end
				guard(stand, p, spot, now)
			elseif p and p.open then
				leave(p, now)
			end
		end
	end

	-- movement -------------------------------------------------------------------------------
	local trips: any = {} -- mode -> counts
	local tripNotes = {}
	local check: any = nil -- the last goTo, looked at again after 1 s
	local function flat(a, b)
		return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
	end
	local function pulled(t, when, dist)
		table.insert(tripNotes, ("  %s at %s: trip of %.0f studs to %.0f, %.0f, %.0f, %s %.0f studs off"):format(t.mode, Logic.clock(t.run), t.trip, t.feet.X, t.feet.Y, t.feet.Z, when, dist))
		if #tripNotes > 3 then
			table.remove(tripNotes, 1)
		end
	end
	local function goStart(feet)
		moveId += 1
		local c, root = Ctx.character()
		if not c or root.Anchored then
			return nil
		end
		leaveAll()
		setOut = {}
		for _, spot in spec().spots or {} do
			setOut[spot.name] = worth(spot)
		end
		return { feet = feet, trip = flat(root.Position, feet), mode = api.moveMode and tostring(api.moveMode()) or "Teleport", run = ran, char = c, id = moveId }
	end
	local function goEnd(t)
		local c, root = Ctx.character()
		if c ~= t.char or t.id ~= moveId then
			return
		end
		local s = trips[t.mode] or { n = 0, atOnce = 0, later = 0, held = 0, longest = 0 }
		trips[t.mode] = s
		s.n += 1
		local off = flat(root.Position, t.feet)
		if off > OFF then
			s.atOnce += 1
			pulled(t, "ended", off)
		else
			t.at = os.clock()
			check = t
		end
		look()
		setOut = {}
	end
	local function checkTrip()
		local t = check
		if not t or os.clock() - t.at < 1 then
			return
		end
		check = nil
		local c, root = Ctx.character()
		if c ~= t.char or t.id ~= moveId then
			return -- moved on or died
		end
		local s, off = trips[t.mode], flat(root.Position, t.feet)
		if off > OFF then
			s.later += 1
			pulled(t, "1 s later", off)
		else
			s.held += 1
			s.longest = math.max(s.longest, t.trip)
		end
	end

	-- wrappers: same arguments, same results. Other parts must call Ctx.fire(...) through the table, a copy in a local is not seen here
	local function pass(after, note, ...)
		if note ~= nil then
			guard(after, note, ...)
		end
		return ...
	end
	local function wrap(name, before, after)
		local old = api[name]
		if type(old) ~= "function" then
			return
		end
		api[name] = function(...)
			local note = nil
			if CFG.Report then
				note = guard(before, ...)
			end
			return pass(after, note, old(...))
		end
	end
	wrap("fire", noteSend, sent)
	wrap("ask", function(...)
		local note = noteSend(...)
		note.asked = true
		return note
	end, sent)
	wrap("goTo", goStart, goEnd)
	wrap("nudge", function()
		return true
	end, function() -- it ends with a jump back that is not a goTo
		moveId += 1
		leaveAll()
		look()
	end)
	do -- jobs and tickers that throw: Ctx.try rests them longer and longer and logs once in 10 minutes, so the count is only known here
		local try = api.try
		local faults: any = {}
		if type(try) == "function" then
			api.try = function(name, fn, ...)
				return try(name, function(...)
					local r = table.pack(pcall(fn, ...))
					if not r[1] then
						faults[name] = (faults[name] or 0) + 1
						guard(problem, "job " .. tostring(name), ("%s failed %d times: %s"):format(tostring(name), faults[name], string.sub(tostring(r[2]), 1, 140)), true)
						error(r[2], 0)
					end
					return table.unpack(r, 2, r.n)
				end, ...)
			end
		end
	end

	-- self-diagnosis ---------------------------------------------------------------------------
	local freeAt, bodyAt = os.clock(), os.clock() -- when the farm was last between two jobs, when there was last a character
	local function diagnose()
		local now = os.clock()
		if Ctx.character() then
			bodyAt = now
		elseif now - bodyAt > 30 then
			problem("body", "no character for " .. Logic.clock(now - bodyAt))
		end
		if now - freeAt > 120 then
			problem("stuck", ("the job %s has been busy for %s"):format(tostring(Farm.job), Logic.clock(now - freeAt)))
		else
			found.stuck = nil
		end
		if money()[1] == nil then
			grown.at = now
		elseif now - grown.at >= (spec().quiet or 600) then
			problem("quiet", "nothing grew for " .. Logic.clock(now - grown.at))
		else
			found.quiet = nil
		end
	end

	-- status file --------------------------------------------------------------------------------
	local function requestText()
		if not CFG.Report then
			return "off"
		end
		local all, worked, ignored, late, unseen = 0, 0, 0, 0, 0
		for _, k in kinds do
			all += k.sent
			worked += k.worked
			ignored += k.ignored
			late += k.late
			unseen += k.known and k.unseen or k.sent
		end
		return ("%d sent, %d worked, %d ignored"):format(all, worked, ignored) .. (late > 0 and (", %d answered late"):format(late) or "") .. (unseen > 0 and (", %d only counted"):format(unseen) or "")
	end
	Ctx.row("Requests", requestText)
	-- Ctx.goal() -> text, or text, the amount it needs, the path of the money: then the time left is worked out here.
	-- A table { text or label, need or req, path, eta } is fine too
	function api.goalText(): string?
		local fn = api.goal
		if type(fn) ~= "function" then
			return nil
		end
		local ok, text, need, path = pcall(fn)
		if ok and type(text) == "table" then
			local g = text
			text, need, path = g.text or g.label, g.need or g.req, g.path
			if type(g.eta) == "number" and text then
				return tostring(text) .. ", about " .. Logic.clock(g.eta)
			end
		end
		if not ok or type(text) ~= "string" or text == "" then
			return nil
		end
		local m = money()[1]
		if type(need) == "number" or type(need) == "string" then
			local want = type(path) == "table" and table.concat(path, "/") or path
			for _, x in money() do
				m = want == (type(x.path) == "table" and table.concat(x.path, "/") or x.path) and x or m
			end
			if m then
				local lg = if type(need) == "string" then Ctx.lg(need) elseif need > 0 then math.log10(need) else -math.huge
				local left = Logic.repLeft(lgOf(m.path), lg, pace(m.name))
				text ..= left == 0 and ", ready" or left and ", about " .. Logic.clock(left) or ", time unknown"
			end
		end
		return text
	end
	function api.statusText(): string -- also for the clipboard
		local since = Farm.running and ", running for " .. Logic.clock(os.clock() - (tonumber(Farm.started) or loaded)) or ", NOT running"
		local out = {
			("%s autofarm v%s, written %s%s"):format(tostring(GAME.name), VERSION, os.date("%Y-%m-%d %H:%M:%S"), since),
			"phase: " .. tostring(Farm.phase),
			"job: " .. tostring(Farm.job),
		}
		local have = {} -- a part that shows such a line itself knows it better
		for _, r in Ctx.rows do
			have[r.label] = true
		end
		for _, m in money() do
			if not have[m.name] then
				table.insert(out, ("%s: %s, %s"):format(m.name, fmt(lgOf(m.path)), Logic.repPaceText(pace(m.name))))
			end
		end
		local goal = not have.Goal and guard(api.goalText)
		if goal then
			table.insert(out, "Goal: " .. goal)
		end
		local function add(label, fn)
			local ok, v = pcall(fn)
			if not ok or v ~= nil then
				table.insert(out, string.sub((label and label .. ": " or "") .. (ok and tostring(v) or "error"), 1, 400))
			end
		end
		for _, r in Ctx.rows do
			add(r.label, r.fn)
		end
		for _, l in api.statusLines or {} do
			if type(l) == "function" then
				add(nil, l)
			elseif type(l) == "table" then
				add(l[1] or l.label, l[2] or l.fn)
			end
		end
		local last = api.newsLog[#api.newsLog]
		if last then
			table.insert(out, "Last news: " .. os.date("%H:%M:%S ", last.at) .. last.text)
		end
		local wrong, refused = {}, {}
		if Ctx.stats.errors > 0 then
			table.insert(wrong, "errors: " .. Ctx.stats.errors)
		end
		for _, text in api.problems() do
			table.insert(wrong, text)
		end
		for name, n in Ctx.stats.refused do
			table.insert(refused, name .. " refused " .. tostring(n) .. "x")
		end
		table.sort(refused)
		table.move(refused, 1, #refused, #wrong + 1, wrong)
		if api.off and #api.off > 0 then
			table.insert(wrong, "switched off: " .. table.concat(api.off, ", "))
		end
		if own.errors > 0 then
			table.insert(wrong, ("errors in the report itself: %d (%s)"):format(own.errors, own.last))
		end
		local calls = {}
		for name, n in Ctx.stats.sent do
			local no = Ctx.stats.ignored[name]
			table.insert(calls, name .. " " .. n .. (no and (" (%d ignored)"):format(no) or ""))
		end
		table.sort(calls)
		table.insert(out, "Calls: " .. (#calls > 0 and table.concat(calls, ", ") or "none"))
		table.insert(out, "Problems: " .. (#wrong > 0 and table.concat(wrong, ", ") or "none"))
		table.insert(out, "")
		for i = math.max(1, #Ctx.LOG - 39), #Ctx.LOG do
			table.insert(out, string.sub(Ctx.LOG[i], 1, 400))
		end
		table.insert(out, END)
		return table.concat(out, "\n")
	end
	local function saveStatus()
		if CFG.StatusFile and writefile then
			keepOld(FILE.status, FILE.statusOld)
			put(FILE.status, api.statusText())
		end
	end

	-- report file --------------------------------------------------------------------------------
	local function kindLines()
		local names, out, ex = {}, {}, {}
		for name in kinds do
			table.insert(names, name)
		end
		table.sort(names, function(a, b)
			if kinds[a].ignored ~= kinds[b].ignored then
				return kinds[a].ignored > kinds[b].ignored
			end
			return a < b
		end)
		for _, name in names do
			local k = kinds[name]
			local text = k.known and ("  %s: sent %d, worked %d, ignored %d"):format(name, k.sent, k.worked, k.ignored) or ("  %s: sent %d, no value to watch"):format(name, k.sent)
			if k.unseen > 0 and k.known then
				text ..= (", only counted %d"):format(k.unseen)
			end
			if k.late > 0 then
				text ..= (", answered late %d"):format(k.late)
			end
			if k.worked > 0 then
				text ..= (", answer after %.1f s, slowest %.1f s"):format(k.sum / k.worked, k.max)
			end
			if k.took + k.free > 0 then
				text ..= (", took its price %d of %d times"):format(k.took, k.took + k.free)
			end
			if k.farWorked then
				text ..= (", worked up to %.0f studs away"):format(k.farWorked)
			end
			if k.nearIgnored then
				text ..= (", ignored from %.0f studs"):format(k.nearIgnored)
			end
			table.insert(out, text)
			for _, note in k.examples do
				table.insert(ex, "  " .. name .. " " .. example(note))
			end
		end
		return out, ex
	end
	local function spotLines()
		local names, out = {}, {}
		for name in spots do
			table.insert(names, name)
		end
		table.sort(names)
		for _, name in names do
			local p = spots[name]
			local text = ("  %s: %d stays, %s, %d gains"):format(name, p.stays, Logic.clock(p.time + (p.open and os.clock() - p.open.t0 or 0)), p.gains)
			if p.count then
				text ..= (", %d in all"):format(p.sum)
			end
			if p.activeTime > 0 then
				text ..= (", %.2f per s while it worked"):format(p.activeN / p.activeTime)
			end
			if p.waits > 0 then
				text ..= (", first after %.1f s (slowest %.1f s)"):format(p.waitSum / p.waits, p.waitMax)
			end
			text ..= ", repeats while standing: " .. Logic.repRepeats(p.yes, p.no)
			if p.silent > 0 then
				text ..= (", nothing in %d stays of 3 s or more"):format(p.silent)
			end
			if p.alone > 0 then
				text ..= (", rose %d times while nobody stood there"):format(p.alone)
			end
			table.insert(out, text)
		end
		return out
	end
	function api.reportText(): string
		local out = {}
		local function part(title, lines, max)
			table.insert(out, "")
			table.insert(out, "== " .. title)
			for _, l in #lines > 0 and Logic.repTake(lines, max) or { "  nothing yet" } do
				table.insert(out, string.sub(l, 1, 400))
			end
		end
		table.insert(out, ("%s run report, script v%s"):format(tostring(GAME.name), VERSION))
		table.insert(out, ("written %s, place %s, game version %s"):format(os.date("%Y-%m-%d %H:%M:%S"), tostring(game.PlaceId), tostring(guard(function()
			return game.PlaceVersion
		end))))
		table.insert(out, ("ran %s of %s since it was loaded at %s, older milestones: %s"):format(Logic.clock(ran), Logic.clock(os.clock() - loaded), loadedAt, FILE.history))
		local now = {}
		for _, m in marks() do
			local v = mark(m)
			if type(v) == "number" then
				table.insert(now, m.name .. " " .. v)
			end
		end
		for _, m in money() do
			table.insert(now, m.name .. " " .. fmt(lgOf(m.path)))
		end
		table.insert(out, "now: " .. (#now > 0 and table.concat(now, ", ") or "nothing to show, Ctx.REPORT is not filled in"))
		if own.errors > 0 then
			table.insert(out, ("errors in this report %d, last: %s"):format(own.errors, own.last))
		end

		-- the limits below add up to less than 200 lines with the headings
		local faults = {}
		for _, text in api.problems() do
			table.insert(faults, "  " .. text)
		end
		part("Problems", faults, 12)
		part("Milestones (time the farm was running)", #marks() > 0 and Logic.repTimelineText(line, order(), runName(), WIDTH) or { "  Ctx.REPORT.marks is not filled in" }, 50)
		local list, examples = kindLines()
		part(("Requests: %s (worked = a change within %d s)"):format(requestText(), JUDGE), list, 42)
		part("Ignored or late requests, last examples", examples, 36)
		part("Spots", spotLines(), 16)
		local go = {}
		for name, s in trips do
			table.insert(go, ("  %s: %d trips, %d ended more than %d studs off, %d were pulled back within 1 s, %d held (longest %.0f studs), %d not checked, moved on first"):format(name, s.n, s.atOnce, OFF, s.later, s.held, s.longest, s.n - s.atOnce - s.later - s.held))
		end
		table.sort(go)
		for _, l in tripNotes do
			table.insert(go, l)
		end
		part("Movement", go, 9)
		local said = {}
		for text, n in messages.list do
			table.insert(said, ("  %dx %s"):format(n, text))
		end
		table.sort(said)
		part("Messages the server showed", said, 10)
		table.insert(out, END)
		return table.concat(out, "\n")
	end
	local function saveReport()
		if writefile and CFG.Report and ran > 0 then
			keepOld(FILE.report, FILE.reportOld)
			return put(FILE.report, api.reportText())
		end
		return false
	end

	-- state recording for the simulator ------------------------------------------------------------
	-- Keys are the paths of Ctx.val, so the simulator can set them one by one. _written = server time: every timer in the recording counts against it
	local function source()
		local record = spec().record
		if type(record) == "function" then
			return record()
		end
		local out, paths = {}, record or {}
		if not record then -- nothing said: what this file watches anyway
			paths = {}
			for _, list in { money(), marks() } do
				for _, m in list do
					table.insert(paths, m.path)
				end
			end
			for _, r in spec().requests or {} do
				for _, w in Logic.repWatch(type(r) == "table" and r.change or r, {}) or {} do
					if not table.find(w.path, "nil") then -- a path with an argument in it
						table.insert(paths, w.path)
					end
				end
			end
		end
		for _, path in paths do
			out[type(path) == "table" and table.concat(path, "/") or path] = val(path)
		end
		return out
	end
	local lastState: string? = nil
	function api.recordState(): number? -- how many values were written, nil = it did not work
		if not writefile then
			return nil
		end
		local values, n = Logic.repFlat(source(), spec().plain)
		values._written = math.floor(api.srvNow and api.srvNow() or os.time())
		local text = HttpService:JSONEncode(values)
		if lastState then
			put(FILE.stateOld, lastState)
		end
		lastState = text
		return put(FILE.state, text) and n or nil
	end
	if CFG.StateFile then -- the recorder of the autostart file (live/state_tail.luau) writes the same file with raw names: it stops when this is not its own token
		genv.ScriptFarmRecorder = own
	end

	-- buttons ----------------------------------------------------------------------------------------
	local function button(order, title, hint, fn)
		Ctx.option({ tab = "Farming", section = "Files", kind = "button", title = title, hint = hint, order = order, fn = function()
			local tone: any = nil
			local said = guard(function()
				local answer, kind = fn()
				tone = kind
				return answer
			end)
			return said or "That did not work", said and tone or "warn"
		end })
	end
	button(5, "Save report now", "Otherwise it is saved once a minute", function()
		if not CFG.Report then
			return "The run report is switched off"
		elseif ran <= 0 then
			return "Nothing to report yet, press START first"
		elseif not saveReport() then
			return "Files cannot be written here"
		end
		return "Saved as " .. FILE.report, "good"
	end)
	button(6, "Copy report", "To paste it into a chat or a text file", function()
		local copy = setclipboard or toclipboard
		if not CFG.Report then
			return "The run report is switched off"
		elseif not copy then
			return "Copying does not work here"
		end
		copy(api.reportText())
		return "Copied", "good"
	end)
	button(7, "Save state now", "Your game values, a start for the simulator", function()
		local n = api.recordState()
		if not n then
			return "Files cannot be written here"
		end
		return ("%d values saved as %s"):format(n, FILE.state), "good"
	end)

	-- loop ---------------------------------------------------------------------------------------------
	local lastTick = os.clock()
	local due: any = { scan = 0, look = 0, money = 0, diagnose = 0, report = 60, ask = lastTick + 10, status = lastTick + 10, state = lastTick + 40 }
	local function every(name, seconds, fn)
		if os.clock() >= due[name] then
			due[name] = os.clock() + seconds
			guard(fn)
		end
	end
	local function askedFor() -- a wish from outside
		local text = take(FILE.ask)
		if not text or not string.find(text, "%a") then
			return
		end
		put(FILE.ask, "")
		if string.find(text, "state", 1, true) then
			api.recordState()
		end
		if string.find(text, "report", 1, true) then
			saveReport()
		end
		if string.find(text, "status", 1, true) then
			saveStatus()
		end
	end
	local function tick()
		local now = os.clock()
		local dt = math.min(now - lastTick, 1)
		lastTick = now
		if not api.busy then
			freeAt = now
		end
		if CFG.Report then
			guard(judge) -- first: a request that worked is no longer waiting when the messages look for theirs
			guard(readMessages)
		end
		guard(noteRun)
		every("money", 5, sampleMoney)
		every("ask", 10, askedFor)
		every("status", 10, saveStatus)
		if CFG.StateFile then
			every("state", 300, api.recordState)
		end
		if not Farm.running then
			check, bodyAt, grown.at = nil, now, now
		end
		if not Farm.running or not CFG.Report then
			leaveAll()
			return
		end
		ran += dt
		local first = money()[1]
		local cash = first and lgOf(first.path) or -math.huge
		if cash >= peak or now - peakAt > 3 then
			peak, peakAt = cash, now
		end
		every("scan", 1, scan)
		guard(checkTrip)
		every("look", 0.5, look)
		every("diagnose", 2, diagnose)
		if ran >= due.report then
			due.report = ran + 60
			guard(saveReport)
		end
	end
	task.spawn(function()
		while Farm.alive do
			task.wait(0.25)
			guard(tick)
		end
	end)

	local farm: any = Farm
	local stop, over = farm.stop, false
	farm.stop = function(...)
		if not over then
			over = true
			guard(leaveAll)
			guard(saveReport)
			farm.running = false
			farm.phase = "the script was unloaded"
			guard(noteRun)
			guard(saveStatus) -- or the last text says "running" for ever
		end
		return stop(...)
	end
end
