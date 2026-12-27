--<<PURE
Logic.SUBTABS = Logic.SUBTABS or {} -- the parts of long tabs, see 01_logic
-- section of the script -> its name for the player, for the line about sections that could not start. A game adds its own in 01_logic:
-- Logic.UI_PARTS = { pets = "pets" }
Logic.UI_PARTS = Logic.UI_PARTS or {}
for part, name in {
	core = "the pace", farm = "farming", brain = "planning", report = "the report", player = "player extras", visuals = "visuals", server = "server tools",
	pages = "Home and Log", profiles = "profiles", style_refined = "the UI style Refined", ui = "the panel", main = "the main loop",
} do
	Logic.UI_PARTS[part] = Logic.UI_PARTS[part] or name
end
-- panel geometry. In: screen size, wished size (nil = default), size chosen by the player (1 = normal).
-- Out: UIScale, width, height, sidebar beside the page or not, phone or not
function Logic.uiFit(vw, vh, wantW, wantH, zoom, minW, minH)
	-- text never gets smaller than designed unless the player wants that; it grows on 1440p and 4K screens
	local scale = (vh >= 1300 and math.min(math.floor(vh / 1080 * 20) / 20, 2) or 1) * (zoom or 1)
	scale = math.max(0.5, math.min(scale, (vw - 16) / 320, (vh - 16) / 280))
	local maxW, maxH = math.floor((vw - 16) / scale), math.floor((vh - 16) / scale)
	local phone = maxW < 620 or maxH < 380 -- nearly the whole screen
	local w = phone and maxW or math.clamp(wantW or 780, math.min(minW or 520, maxW), maxW)
	local h = phone and maxH or math.clamp(wantH or 520, math.min(minH or 360, maxH), maxH)
	return scale, math.floor(w), math.floor(h), w >= 520, phone
end
-- the left part of the title bar for a window of width w. buttons, search = room taken on the right, name, version = widths of the texts.
-- The status pill keeps 150 px, so the version goes first and then the end of a long name. Out: width of the name, version shown or not, x and widest size of the pill
function Logic.uiHead(w, buttons, search, name, version)
	local room = w - buttons - search - 178 - 54
	local title = math.min(name, math.max(60, room))
	local both = w >= 640 and title + version <= room
	local x = 54 + title + (both and version or 0)
	return title, both, x, w - x - buttons - search - 28
end
-- a running time in words: 45s, 12m, 1h 12m, 2d 3h
function Logic.uiSpan(s)
	s = math.max(0, math.floor(tonumber(s) or 0))
	if s < 60 then
		return s .. "s"
	elseif s < 3600 then
		return s // 60 .. "m"
	elseif s < 86400 then
		return ("%dh %dm"):format(s // 3600, s % 3600 // 60)
	end
	return ("%dd %dh"):format(s // 86400, s % 86400 // 3600)
end
-- about how high a card of options gets (px), to share the cards between two columns
function Logic.hubCardHeight(options, width)
	local h = 46
	for _, o in options do
		local tall = o.kind ~= "toggle" and o.kind ~= "info" and o.kind ~= "text"
		local inner = width - 28 - (o.needs and 14 or 0)
		local lines = o.hint and math.ceil(Logic.hubTextWidth(o.hint) * 0.92 / math.max(inner - (o.kind == "toggle" and 52 or 0), 60)) or 0
		h += (tall and 44 or 42) + (lines > 0 and 16 * lines + (tall and 9 or 0) or 0) + ((o.kind == "slider" or o.kind == "text" or o.swatches ~= nil) and 30 or 0)
	end
	return h
end
-- one look at a milestone. record = what was seen before: a number, { [name] = true } or nil, v = now. -> the new record and what is news.
-- The first look is no news, and neither is getting back what a reset took away
function Logic.uiRecord(record, v, step): (any, any)
	if type(v) == "table" then
		local out: any, new = type(record) == "table" and table.clone(record) or {}, nil
		for name, x in v do
			local key = tostring(name)
			if (x == true or type(x) == "number" and x > 0) and not out[key] then
				out[key] = true
				new = (new == nil or key < new) and key or new
			end
		end
		return out, type(record) == "table" and new or nil
	end
	local n = v == true and 1 or v == false and 0 or tonumber(v)
	if not n or n ~= n then
		return record, nil
	end
	step = step or 1
	n = math.floor(n / step + 1e-9) * step
	if type(record) ~= "number" then
		return n, nil
	elseif n > record then
		return n, n
	end
	return record, nil
end
function Logic.uiMilestone(name, new) -- "rebirth", 4 -> "Rebirth 4 reached"; "zone", "Desert" -> "New zone: Desert"
	name = tostring(name)
	if type(new) == "string" then
		return "New " .. name .. ": " .. new
	end
	return string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2) .. " " .. (new < 1e6 and tostring(new) or Logic.shortLg(math.log10(new))) .. " reached"
end
-- the place with the least cover over rects = { { x0, y0, x1, y1, weight } }; the first (top left) one wins a tie
function Logic.uiPlace(vw, vh, w, h, rects)
	local bx, by, best = 8, 8, math.huge
	local function steps(max)
		local o = {}
		for v = 8, max, 16 do
			table.insert(o, v)
		end
		if o[#o] ~= max then
			table.insert(o, max)
		end
		return o
	end
	local xs = steps(math.max(8, vw - w - 8))
	for _, y in steps(math.max(8, vh - h - 8)) do
		for _, x in xs do
			local cost = 0
			for _, r in rects do
				cost += math.max(0, math.min(x + w, r[3]) - math.max(x, r[1])) * math.max(0, math.min(y + h, r[4]) - math.max(y, r[2])) * r[5]
			end
			if cost < best then
				bx, by, best = x, y, cost
			end
		end
	end
	return bx, by, best
end
-- the nearest screen edge for a box
function Logic.uiSnap(vw, vh, x, y, w, h)
	local right, bottom = vw - w - 8, vh - h - 8
	local d = { x - 8, right - x, y - 8, bottom - y }
	local near = math.min(d[1], d[2], d[3], d[4])
	if near == d[3] then
		return x, 8
	elseif near == d[4] then
		return x, bottom
	elseif near == d[1] then
		return 8, y
	end
	return right, y
end

-- texts ---------------------------------------------------------------------------------
-- progress 0..1 of a requirement from two log10 amounts. Steps of 1/256 and never 1 before it is met.
function Logic.goalShare(haveLg, reqLg)
	if type(haveLg) ~= "number" or type(reqLg) ~= "number" or haveLg ~= haveLg or reqLg ~= reqLg or math.abs(reqLg) == math.huge then
		return 0
	elseif haveLg >= reqLg then
		return 1
	elseif reqLg <= 0 then
		return 0
	end
	return math.floor(math.clamp(haveLg / reqLg, 0, 1) * 255) / 256
end
-- progress to show. An amount that grows by powers of ten gets the share of its exponent (powers = true, or anything above 1e30);
-- everything else grows steadily: 1.4T of 10T is 14%
function Logic.uiShare(haveLg, reqLg, powers)
	if type(haveLg) ~= "number" or type(reqLg) ~= "number" or powers == true or reqLg > 30 or haveLg >= reqLg then
		return Logic.goalShare(haveLg, reqLg)
	end
	local share = 10 ^ (haveLg - reqLg)
	return share == share and math.floor(share * 255) / 256 or 0
end
function Logic.shortLg(lg) -- fmtLg without empty decimals: 1e207, not 1.00e207
	return (string.gsub(Logic.fmtLg(lg), "%.?0+e", "e"))
end
-- Is a time worth showing? points = { { t, eta } } of one goal, shown = it is on the panel now. A short one is; a long one has to run down like a clock.
-- Right after a reset the estimate starts at a day and falls to minutes, because the income still doubles again and again.
function Logic.uiCalm(points, shown)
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
-- the goal as hero texts: big line, line below, detail, share 0..1.
-- g = { label, key, have, req (log10), eta (s), note, wall, powers } from 80_brain or nil, text = Ctx.goal() or nil, calm = false while the time is not worth showing
function Logic.goalTexts(g, text, running, calm)
	if type(g) ~= "table" or type(g.label) ~= "string" then
		return running and "Running" or "Stopped", text or "No goal yet", "", 0
	elseif g.note == "ready" then
		return "Ready", "for " .. g.label, "", 1
	elseif g.note then -- everything is met, only this is missing
		return "Waiting", "for " .. g.label, string.upper(string.sub(g.note, 1, 1)) .. string.sub(g.note, 2), 0.9
	end
	local function named(key)
		local what = tostring(((Logic :: any).BRAIN_NAMES and (Logic :: any).BRAIN_NAMES[key]) or key or "")
		return string.upper(string.sub(what, 1, 1)) .. string.sub(what, 2)
	end
	local share = Logic.uiShare(g.have, g.req, g.powers)
	local percent = math.floor(share * 100) .. "%"
	local detail = ("%s %s of %s"):format(named(g.key), Logic.shortLg(g.have), Logic.shortLg(g.req))
	local w = g.wall
	if running and type(w) == "table" then -- waiting for this amount alone would take too long
		if not w.key then
			return percent, "to " .. g.label, detail .. ", other boosts come first", share
		end
		return percent, "to " .. g.label, ("%s. %s first, %s of %s"):format(detail, w.label or named(w.key), Logic.shortLg(w.have), Logic.shortLg(w.req)), share
	end
	local known = running and type(g.eta) == "number"
	if known and g.eta < 86400 * 30 and calm ~= false then
		return Logic.clock(g.eta), "to " .. g.label, detail .. ", " .. percent, share
	end
	return percent, "to " .. g.label, detail .. (not running and "" or known and (g.eta < 86400 * 30 and ", getting faster" or ", not growing right now") or ", time not known yet"), share
end
-- what stays of a log line when only its numbers differ: such lines in a row are shown once, with a count
function Logic.logKey(text)
	return (string.gsub(string.gsub(text, "%d[%w%.]*", "#"), "[+-]#", "#"))
end
--PURE>>
do
	-- the window: title bar, sidebar, pages, small bar, search, problem line. The building blocks are in 95_hub.luau
	local GAME = Ctx.GAME
	local PANEL_NAME = "ScriptFarmPanel"
	-- A style (H.look, see 95_hub) may change the sizes with metrics = { HEAD =, SIDE =, ... } and then the whole window with these functions, E = everything below:
	--   window(E)                     once, when all parts stand: paint, move, hide, add
	--   arrange(E, w, h, wide, phone) after every change of the size: places the parts. E.state.width = width of the page without its margins
	--   placeTabs(E, shown)           instead of the list in the sidebar. shown = the tabs to place, in order
	--   paintTab(E, tab, open)        when a tab opens or closes     aim(E, tab, seconds)  instead of the cursor of the sidebar
	--   enter(E, page, id)            instead of the short move when a tab opens     page(E, page, id)  when a page was built
	local HEAD, SIDE, DRAWER, FOOT = 44, 172, 224, 80 -- unscaled px
	local LOW = 420 -- a wide window lower than this (a phone held sideways) has START/STOP in the title bar, so more tabs fit
	local TAB, GROUP = UserInputService.TouchEnabled == true and 40 or 31, 27 -- height of a tab and of a group heading in the sidebar
	local GAP = 6 -- the page stands this far inside the window, right and bottom
	local MINI_W, MINI_H = 420, 56
	local TWO_COLUMNS = 560 -- a page this wide gets two columns
	local CHAR = 7.2 -- px of a letter on average, for the status in the title bar

	-- what a game shows on the screen all the time, so the panel starts beside it. GAME.hud lists it from the dump as
	-- { "path below PlayerGui", centre x, centre y, width, height as shares of the screen, weight }: 50 = always there, 1 = only now and then.
	-- Without a list the frames on the screen are measured, a few times, because a script of autoexec is there before them
	local LOOKS_AT = { 3, 10, 30 } -- s after the start
	local SEEN: any = { Frame = true, ImageLabel = true, ImageButton = true, TextLabel = true, TextButton = true, ScrollingFrame = true, CanvasGroup = true }

	-- settings of the section 96_profiles.luau, with the same defaults: the panel also works without that section
	Ctx.setting("HubScale", 100)
	Ctx.setting("HubAlpha", 0)
	Ctx.setting("HubKey", "RightControl")
	Ctx.setting("HubStartMini", false)
	Ctx.setting("HubNotifyOff", {})
	local TOUCH_SCREEN = UserInputService.TouchEnabled == true
	local LAYOUT = 2 -- count this up when the size of the window changes for good
	local ui: any = Ctx.setting("Ui", {}) -- x, y, w, h of the panel, mx, my of the small bar, page, mini, v = LAYOUT
	if ui.v ~= LAYOUT then -- saved by an older panel: its place and size do not fit this one
		ui.x, ui.y, ui.w, ui.h, ui.mx, ui.my = nil, nil, nil, nil, nil, nil
		ui.v = LAYOUT
	end
	for _, k in { "x", "y", "w", "h", "mx", "my" } do
		if type(ui[k]) ~= "number" or ui[k] ~= ui[k] or math.abs(ui[k]) > 1e5 then
			ui[k] = nil
		end
	end
	ui.mini = (ui.mini == true and ui.forced ~= true) or CFG.HubStartMini == true -- forced: it only made room for a game window (H.small)
	ui.forced = nil

	local api = Ctx :: any -- goal, brain, resting and afkTaps come from other sections and may be missing
	local H: any = Ctx.Hub
	local uiAlive = true
	local screen: any = nil
	local refresh = function() end -- replaced once the panel is built
	function Ctx.news(_kind, _what, _tone, _seconds) end -- the same: a message a part may send at any time

	function Ctx.setRunning(on)
		on = on == true
		if Farm.running ~= on then
			Farm.running = on
			if on then
				Farm.started = os.clock()
				Farm.phase = "starting"
				Ctx.log("started")
			else
				Farm.phase = "stopped"
				Farm.job = "-"
				Ctx.log("stopped")
				-- a Walk mode MoveTo keeps going for up to 8 s after the job gave up
				task.delay(0.4, function()
					local c, root, hum = Ctx.character()
					if c and not Farm.running and Ctx.moveMode() == "Walk" then
						hum:MoveTo(root.Position)
					end
				end)
			end
		end
		refresh()
	end
	function Ctx.uiDestroy()
		uiAlive = false
		if H then
			pcall(H.stop)
			if screen then
				H.guard("removing the panel", function() -- takes the rights back: the game's own functions ran just before this
					screen:Destroy()
				end)
			end
		end
	end
	if not H then
		Ctx.log("panel error: its library could not start, the farm works without a panel")
		return
	end
	local guard, on, put, color, new, box, corner, text = H.guard, H.on, H.put, H.color, H.new, H.box, H.corner, H.text
	local RIGHT = Enum.TextXAlignment.Right

	-- what the farm does ------------------------------------------------------------------
	local function capital(s)
		return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
	end
	local function nowText() -- what the character does, or why it does nothing
		local phase = tostring(Farm.phase or "")
		if Farm.running then
			return capital(phase == "" and "running" or phase)
		elseif string.find(phase, "^stopped: ") then -- the reason is in the yellow line
			return "Stopped by itself"
		elseif string.find(phase, "^paused") or string.find(phase, "^on a break") then
			return capital(phase)
		end
		return phase == "idle" and "Ready to start" or (tonumber(CFG.StoppedAt) or 0) > 0 and "Stopped by you" or "Stopped"
	end
	local function ask(name): any -- optional function of another section
		return type(api[name]) == "function" and guard(name, api[name]) or nil
	end
	local function goalNow(): (any, any) -- the brain's goal table (nil without one) and the plain goal text
		if H.nextGoal then -- 96_pages: it also names a milestone the brain has no step for
			return H.nextGoal()
		end
		local g = nil
		pcall(function()
			g = api.brain.refresh().goal
		end)
		local said = ask("goal")
		return type(g) == "table" and g or nil, (said ~= nil and said ~= "") and tostring(said) or nil
	end
	-- the time of the goal, kept per goal: the brain may switch between two of them
	local etas: any = {}
	local function calm(g): any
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
			e.shown = Logic.uiCalm(p, e.shown)
		end
		return e.shown
	end

	-- health: what is wrong, worst first, as { text, tab that says more }. Every entry goes away once it is over -------
	local WATCH = 600 -- an error counts as news for 10 minutes; a part that keeps failing is tried at least every 5
	local gaveUp: any = nil -- { text, sent }: the script stopped itself. START does not cure that
	local errorsAt = {} -- { t, n }
	local errorsSeen, offSeen = 0, 0
	local freeAt = os.clock() -- last time no job was at work
	local function sentCount()
		local n = 0
		for _, k in type(Ctx.stats.sent) == "table" and Ctx.stats.sent or {} do
			n += k
		end
		return n
	end
	local afkRow: any = nil
	local function afk(): (string, string) -- the Anti AFK line and its colour, "bad" = broken
		if not CFG.AntiAfk then
			return "Anti AFK off", "faint"
		elseif not (Farm.running or ask("afkTaps")) then
			return "Anti AFK paused", "faint"
		end
		if not afkRow then
			for _, r in Ctx.rows do
				afkRow = r.label == "Anti AFK" and r or afkRow
			end
		end
		local seen, tries = string.match(tostring(afkRow and guard("row Anti AFK", afkRow.fn) or ""), "^(%d+) of (%d+) ")
		if tonumber(seen) and tonumber(seen) > 0 then
			return "Anti AFK works", "good"
		elseif (tonumber(tries) or 0) >= 5 then
			return "Anti AFK fails", "bad"
		end
		return "Anti AFK on", "good"
	end
	local function offNames()
		local names = {}
		for i, name in type(Ctx.off) == "table" and Ctx.off or {} do
			names[i] = Logic.UI_PARTS[name] or tostring(name)
		end
		return names
	end
	local function troubles()
		local now, out = os.clock(), {}
		local why = string.match(tostring(Farm.phase or ""), "^stopped: (.+)$")
		if why and not Farm.running then
			gaveUp = { text = capital(why), sent = sentCount() }
		elseif gaveUp and sentCount() > gaveUp.sent then
			gaveUp = nil -- packets go out again
		end
		if gaveUp then
			table.insert(out, { gaveUp.text, "Log" })
		end
		local off = type(Ctx.off) == "table" and Ctx.off or {}
		if #off > 0 then
			local names = offNames()
			local which = #off == 1 and names[1] or #off == 2 and names[1] .. " and " .. names[2] or #off .. " parts of the farm"
			table.insert(out, { capital(which) .. " could not start", "Log" })
		end
		if not Farm.running or not Ctx.busy then
			freeAt = now
		elseif now - freeAt > 900 then
			table.insert(out, { "Stuck for " .. Logic.uiSpan(now - freeAt) .. ", rejoin if this stays", "Log" })
		end
		if select(2, afk()) == "bad" then
			table.insert(out, { "Anti AFK fails, the game does not see the key taps", "Log" })
		end
		errorsSeen += math.max(0, #off - offSeen) -- a part that is switched off counted one error, and it has its own line
		offSeen = #off
		if Ctx.stats.errors < errorsSeen then
			table.clear(errorsAt)
		elseif Ctx.stats.errors > errorsSeen then
			table.insert(errorsAt, { t = now, n = Ctx.stats.errors - errorsSeen })
		end
		errorsSeen = Ctx.stats.errors
		while errorsAt[1] and now - errorsAt[1].t > WATCH do
			table.remove(errorsAt, 1)
		end
		local n = 0
		for _, e in errorsAt do
			n += e.n
		end
		if n > 0 then
			table.insert(out, { n == 1 and "1 error in the last 10 minutes" or n .. " errors in the last 10 minutes", "Log" })
		end
		return out
	end
	local trouble: any = {} -- the result, renewed with every beat
	-- for the pages
	function H.troubles(): any
		return trouble
	end
	H.now, H.afk, H.offNames, H.goalNow, H.goalCalm = nowText, afk, offNames, goalNow, calm

	-- tabs ----------------------------------------------------------------------------------
	local TABS, TAB_OF = {}, {} -- { id, label, line, icon, group, sign = icon of the group }
	for _, group in Logic.TABS do
		for i = 2, #group do
			local t = { id = group[i][1], label = group[i][2], line = group[i][3] or "", icon = group[i][4], group = group[1], sign = group.icon }
			table.insert(TABS, t)
			TAB_OF[t.id] = t
		end
	end
	local REST = TAB_OF.Farming and "Farming" or (TABS[2] or TABS[1] or { id = "Farming" }).id -- takes options that name no tab or one that is not in the list
	-- the options of one tab as cards { title, options }. Switches without a description (Ctx.toggle) go there too
	local function cardsOf(id)
		local cards, byTitle, known = {}, {}, {}
		local function add(o, title)
			local c = byTitle[title]
			if not c then
				c = { title = title, options = {} }
				byTitle[title] = c
				table.insert(cards, c)
			end
			table.insert(c.options, o)
		end
		for i, o in Ctx.options do
			if o.key then
				known[o.key] = true
			end
			if (TAB_OF[o.tab] and o.tab or REST) == id then
				add({ o = o, i = i }, tostring(o.section or "Settings"))
			end
		end
		if id == REST then
			for i, t in Ctx.toggles do
				if type(t.key) == "string" and not known[t.key] then
					known[t.key] = true
					add({ o = { kind = "toggle", key = t.key, title = tostring(t.label or t.key) }, i = 1000 + i }, "More switches")
				end
			end
		end
		for _, c in cards do
			table.sort(c.options, function(a, b)
				local x, y = a.o.order or a.i + 1000, b.o.order or b.i + 1000
				return x == y and a.i < b.i or x < y
			end)
		end
		return cards
	end

	local round = 0 -- counts the windows: the loop of an old one ends
	local plain = {} -- pages a style could not dress: said once each
	local function build()
		round += 1
		local mine = round
		local S: any = setmetatable({}, { __index = H.look })
		for _, k in { "arrange", "placeTabs", "paintTab", "aim", "enter" } do
			local fn = H.look[k]
			S[k] = fn and function(...)
				local ok, why = pcall(fn, ...)
				if not ok then
					H.fault(why)
					error(why, 0)
				end
			end
		end
		local M: any = S.metrics or {}
		HEAD, SIDE, DRAWER, FOOT = M.HEAD or 44, M.SIDE or 172, M.DRAWER or 224, M.FOOT or 80
		TAB, GROUP, GAP = M.TAB or TOUCH_SCREEN and 40 or 31, M.GROUP or 27, M.GAP or 6
		MINI_W, MINI_H, TWO_COLUMNS = M.MINI_W or 420, M.MINI_H or 56, M.TWO_COLUMNS or 560
		CHAR = M.CHAR or 7.2
		local E: any = { H = H, ui = ui }
		-- where the panel lives: gethui, else CoreGui, else PlayerGui ----------------------
		local roots = {}
		pcall(function()
			table.insert(roots, (gethui and gethui()) or nil)
		end)
		pcall(function()
			table.insert(roots, game:GetService("CoreGui"))
		end)
		local playerGui: any = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 30)
		if playerGui then
			table.insert(roots, playerGui)
		end
		for _, root in roots do -- a run that died before Farm.stop leaves its panel behind
			pcall(function()
				local old = root:FindFirstChild(PANEL_NAME)
				if old then
					old:Destroy()
				end
			end)
		end
		screen = new("ScreenGui", { Name = PANEL_NAME, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 60, Enabled = true })
		for _, root in roots do
			local ok = pcall(function()
				screen.Parent = root
			end)
			if ok and screen.Parent then
				break
			end
		end
		local touch = UserInputService.TouchEnabled == true
		local KNOB = touch and 38 or 32 -- size of the small buttons in the title bar
		local state: any = { hidden = false, drawer = false, wide = true }

		-- frame ----------------------------------------------------------------------------
		local scaler = new("UIScale", { Scale = 1 })
		local panel = new("Frame", {
			Name = "Panel",
			BackgroundColor3 = "side",
			Active = true, -- clicks on the panel do not reach the game
			ClipsDescendants = true,
			Visible = true,
			Parent = screen,
		}, { corner(16), scaler })
		H.halo(panel, scaler, 16)
		-- the border tells the state from the corner of the eye: a light runs around it while the farm works, it stands still after STOP and is yellow for a problem
		local rim = H.stroke("off")
		rim.Thickness, rim.Parent = 1.5, panel
		H.loop(H.shade(rim, "ray"), 6, { Rotation = 35 }, { Rotation = 395 })
		local full = box({ Name = "Full", Size = UDim2.fromScale(1, 1), Visible = true, Parent = panel })
		local function startButton(parent, props)
			props.fn = nil
			local b, look = H.button(parent, props)
			on(b, "Activated", function()
				if type(api.pressStart) == "function" then
					api.pressStart() -- remembers a STOP for the next server
				else
					Ctx.setRunning(not Farm.running)
				end
				refresh()
			end)
			return function()
				put(b, "Text", Farm.running and "STOP" or "START")
				look.style(Farm.running and "plain" or "accent")
			end, b
		end
		local function symbol(parent, name, icon, props): any
			props.Name, props.Text, props.AutoButtonColor, props.Parent = name, "", false, parent
			local b = new("TextButton", props, { corner(8) })
			H.react(b, nil, "raised", "raisedPress")
			H.icon(b, icon, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
			return b
		end

		-- title bar: brand, status, search, buttons. It is also the handle to drag the panel ----------------
		local header = box({ Name = "Header", Size = UDim2.new(1, 0, 0, HEAD), Active = true, ZIndex = 10, Parent = full })
		local menu = symbol(header, "Menu", "menu", { Position = UDim2.fromOffset(5, (HEAD - KNOB) / 2), Size = UDim2.fromOffset(KNOB, KNOB) })
		local brand = box({ Name = "Brand", Position = UDim2.fromOffset(14, 0), Size = UDim2.fromScale(0, 1), Visible = true, Parent = header })
		E.logo = H.logo(brand, 20)
		E.logo.Position = UDim2.fromOffset(0, 12)
		local name, number = Logic.hubName(GAME.name), "v" .. tostring(GAME.version)
		local nameW, numberW = math.ceil(Logic.hubTextWidth(name) * 1.17) + 10, math.ceil(Logic.hubTextWidth(number) * 0.92) + 8 -- both a little wider than the text
		E.title, E.titleW, E.versionW = text(brand, "title", { Name = "Title", Text = name, TextSize = 17, Position = UDim2.fromOffset(28, 0), Size = UDim2.new(0, nameW, 1, 0) }), nameW, numberW
		local version = text(brand, "small", { Name = "Version", Text = number, Size = UDim2.new(0, numberW, 1, 0) })
		local pill = new("TextButton", { Name = "Status", Text = "", AutoButtonColor = false, BackgroundColor3 = "card", Position = UDim2.fromOffset(180, 9), Size = UDim2.fromOffset(120, 26), Parent = header }, { corner(13), H.rim() })
		local dot = new("Frame", { Name = "Dot", Position = UDim2.fromOffset(10, 9), Size = UDim2.fromOffset(8, 8), BackgroundColor3 = "soft", Parent = pill }, { corner(4) })
		local dotRing = H.glowDot(dot)
		local pillText = text(pill, "small", { Name = "Text", TextColor3 = "text", Position = UDim2.fromOffset(24, 0), Size = UDim2.new(1, -34, 1, 0) })
		local hide = symbol(header, "Hide", "close", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, (HEAD - KNOB) / 2), Size = UDim2.fromOffset(KNOB, KNOB) })
		local collapse = symbol(header, "Collapse", "minus", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8 - KNOB, 0, (HEAD - KNOB) / 2), Size = UDim2.fromOffset(KNOB, KNOB) })
		local paintHeadStart, headStart = startButton(header, { Name = "Start", text = "START", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14 - 2 * KNOB, 0, 4), Size = UDim2.fromOffset(74, 36) })
		-- search over all tabs. On a phone it stands in the menu
		local search = new("Frame", { Name = "Search", BackgroundColor3 = "card", Parent = header }, { corner(15), H.rim() })
		local lens = H.icon(search, "search", { Position = UDim2.fromOffset(11, 8), px = 14 })
		local query = new("TextBox", {
			Name = "Field",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(30, 0),
			Size = UDim2.new(1, -36, 1, 0),
			Font = H.FONT,
			TextSize = 17,
			TextColor3 = "text",
			PlaceholderText = "Search settings",
			PlaceholderColor3 = "soft",
			Text = "",
			ClearTextOnFocus = false,
			ClipsDescendants = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = search,
		})

		-- sidebar: beside the page, or a menu that slides in on narrow windows ------------------------------
		local shade = new("TextButton", { Name = "Shade", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Position = UDim2.fromOffset(0, HEAD), Size = UDim2.new(1, 0, 1, -HEAD), Visible = false, ZIndex = 8, Parent = full })
		local side = new("Frame", { Name = "Side", BackgroundColor3 = "side", BackgroundTransparency = 1, Active = true, ZIndex = 9, Parent = full }, { corner(12) })
		local nav = new("ScrollingFrame", {
			Name = "Nav",
			BackgroundTransparency = 1,
			CanvasSize = UDim2.fromOffset(0, 0),
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = "off",
			Parent = side,
		})
		local cursor = new("Frame", { Name = "Cursor", Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 0, TAB - 1), BackgroundColor3 = "accent", BackgroundTransparency = 0, Visible = false, ZIndex = 0, Parent = nav }, { corner(10) })
		H.shade(cursor, "cursor")
		local function aim(id, seconds) -- to the open tab
			local y: any = nil
			for _, t in state.tabs or {} do
				y = t.id == id and t.button.Visible and t.y or y
				if S.aim and t.id == id then
					S.aim(E, t, seconds)
					return
				end
			end
			put(cursor, "Visible", y ~= nil)
			if y then
				H.move(cursor, "Position", UDim2.fromOffset(8, y), seconds)
			end
		end
		local foot = box({ Name = "Foot", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, FOOT), Parent = side })
		E.footRule = new("Frame", { Name = "Rule", BackgroundColor3 = "line", Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -20, 0, 1), Parent = foot })
		local afkDot = new("Frame", { Name = "AfkDot", Position = UDim2.fromOffset(16, 14), Size = UDim2.fromOffset(8, 8), Parent = foot }, { corner(4) })
		local afkText = text(foot, "small", { Name = "Afk", Position = UDim2.fromOffset(32, 9), Size = UDim2.new(1, -40, 0, 18) })
		local paintSideStart, sideStart = startButton(foot, { Name = "Start", text = "START", Position = UDim2.fromOffset(10, 35), Size = UDim2.new(1, -18, 0, 38) })

		-- the page area, with the yellow problem line above every page -----------------------------------------
		local stage = new("Frame", { Name = "Stage", BackgroundColor3 = "bg", ClipsDescendants = true, Parent = full }, { corner(13) })
		local sky = new("Frame", { Name = "Sky", Size = UDim2.new(1, 0, 0, 210), BackgroundColor3 = "off", ZIndex = 0, Parent = stage }, { corner(13) })
		H.shade(sky, "cloud")
		local alert = new("TextButton", { Name = "Alert", Text = "", AutoButtonColor = false, Position = UDim2.fromOffset(14, 12), Visible = false, Parent = stage }, { corner(8) })
		H.react(alert, "warnBack", "warnBack", "warnBack")
		local sign = new("Frame", { Name = "Mark", BackgroundColor3 = "warn", Position = UDim2.fromOffset(10, 9), Size = UDim2.fromOffset(18, 18), Parent = alert }, { corner(9) })
		H.icon(sign, "warn", { tone = "side", Position = UDim2.fromOffset(1, 1) })
		local alertText = text(alert, "body", { Name = "Text", TextColor3 = "warn", TextWrapped = true, Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -96, 1, 0) })
		local alertPage = text(alert, "heading", { Name = "Page", TextColor3 = "warn", TextXAlignment = RIGHT, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.new(0, 44, 1, 0) })
		local holder = box({ Name = "Pages", Parent = stage })

		-- the small bar ---------------------------------------------------------------------------------------------
		local mini = box({ Name = "Mini", Size = UDim2.fromScale(1, 1), Active = true, Visible = false, Parent = panel })
		H.logo(mini, 24).Position = UDim2.fromOffset(14, 16)
		local miniDot = new("Frame", { Name = "Dot", Position = UDim2.fromOffset(50, 13), Size = UDim2.fromOffset(8, 8), Parent = mini }, { corner(4) })
		local miniState = text(mini, "small", { Name = "State", Position = UDim2.fromOffset(64, 8), Size = UDim2.new(1, -64 - 132, 0, 18) })
		local miniGoal = text(mini, "heading", { Name = "Goal", Position = UDim2.fromOffset(50, 27), Size = UDim2.new(1, -50 - 132, 0, 20) })
		local paintMiniStart = startButton(mini, { Name = "Start", text = "START", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -46, 0, 10), Size = UDim2.fromOffset(76, 36) })
		local expand = symbol(mini, "Expand", "plus", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 10), Size = UDim2.fromOffset(36, 36) })

		-- the round button that brings a hidden panel back where there is no keyboard
		local roundButton = new("TextButton", { Name = "Round", Text = "", AutoButtonColor = false, BackgroundColor3 = "side", Position = UDim2.new(0, 12, 0.36, 0), Size = UDim2.fromOffset(48, 48), Visible = false, Parent = screen }, { corner(24), H.stroke("accent") })
		H.logo(roundButton, 24).Position = UDim2.fromOffset(12, 12)

		H.screen = screen -- from here on lists and notifications can be drawn

		-- pages -------------------------------------------------------------------------------------------------------------
		local pages: any = {}
		function H.away(): any
			local out = {}
			for id, p in pages do
				if id ~= ui.page then
					table.insert(out, p.frame)
				end
			end
			return out
		end
		local function follow(p) -- the canvas is as high as the content. AbsoluteContentSize is in scaled px, CanvasSize is not
			local size = p.layout.AbsoluteContentSize
			if size then
				put(p.scroll, "CanvasSize", UDim2.fromOffset(0, math.ceil(size.Y / scaler.Scale) + 32))
			end
		end
		local function columns(p) -- two columns, or one below the other
			local two = state.columns == true
			local lone = #p.right:GetChildren() <= 1 -- only its layout: the left column gets the whole width
			if not lone and p.subs then
				lone = true
				for _, c in p.cards do
					lone = lone and not (c.sub == p.sub and c.at == 2)
				end
			end
			put(p.flow, "FillDirection", two and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical)
			put(p.left, "Size", two and not lone and UDim2.new(0.5, -6, 0, 0) or UDim2.new(1, 0, 0, 0))
			put(p.right, "Size", two and UDim2.new(0.5, -6, 0, 0) or UDim2.new(1, 0, 0, 0))
			put(p.left, "Visible", two or #p.left:GetChildren() > 1)
			put(p.right, "Visible", not lone)
			put(p.below, "Visible", #p.below:GetChildren() > 1)
		end
		-- cards of the options go where there is more room; in one column they keep their order
		local function spread(p)
			if p.subs then -- only the cards of the open part
				for _, c in p.cards do
					if c.sub ~= p.sub then
						put(c.frame, "Visible", false)
						put(c.frame, "Parent", p.left)
					end
				end
				for _, s in p.strips do
					put(s.frame, "Visible", s.sub == p.sub)
				end
			end
			local two, tall = state.columns == true, { 0, 0 }
			local width = two and (state.width - 12) / 2 or state.width
			for _, s in p.strips do
				s.arrange(not two and 2 or s.n <= 3 and s.n or s.n % 3 == 0 and 3 or s.n == 4 and (state.width >= 720 and 4 or 2) or state.width >= 900 and s.n or 3)
			end
			if p.made then -- below what the page drew itself
				for i, inner in p.lists do
					local size = inner.AbsoluteContentSize
					tall[i] = size and size.Y / scaler.Scale or 0
				end
				for _, c in p.cards do
					if c.at then
						tall[c.at] = math.max(0, tall[c.at] - Logic.hubCardHeight(c.options, c.width or width) - 12)
					end
				end
			end
			local heights, cards = {}, {}
			for _, c in p.cards do
				if not p.subs or c.sub == p.sub then
					local open = {}
					for _, o in c.options do
						if H.allowed(o) then
							table.insert(open, o)
						end
					end
					table.insert(cards, c)
					table.insert(heights, Logic.hubCardHeight(open, width))
				end
			end
			local places = two and Logic.hubSplit(heights, tall, 12) or {}
			for i, c in cards do
				put(c.frame, "Visible", true)
				local at = places[i] or (p.made and 2 or 1)
				c.at, c.width = at, width
				put(c.frame, "LayoutOrder", 1000 + i)
				put(c.frame, "Parent", at == 1 and p.left or p.right)
			end
			columns(p)
			if p.arrange then
				guard("page " .. p.id, p.arrange)
			end
		end
		local function settle(p)
			spread(p)
			if p.made and #p.cards > 0 then -- the heights of a page that drew itself are known one step later
				task.delay(0.05, function()
					if uiAlive and pages[p.id] == p then
						guard("panel page", spread, p)
					end
				end)
			end
		end
		local function buildPage(id): any
			local t = TAB_OF[id]
			local frame = box({ Name = id, Size = UDim2.fromScale(1, 1), Visible = false, Parent = holder })
			local scroll = new("ScrollingFrame", {
				Name = "Scroll",
				Size = UDim2.new(1, -3, 1, 0),
				CanvasSize = UDim2.fromOffset(0, 0),
				ScrollingDirection = Enum.ScrollingDirection.Y,
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = "off",
				BackgroundTransparency = 1,
				Parent = frame,
			})
			local content = box({ Name = "Content", Position = UDim2.fromOffset(16, 14), Size = UDim2.new(1, -29, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = scroll })
			local layout = H.list(12)
			layout.Parent = content
			local head = box({ Name = "Head", LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 48), Parent = content })
			text(head, "title", { Name = "Title", Text = t.label, Size = UDim2.new(1, 0, 0, 28) })
			text(head, "small", { Name = "Line", Text = t.line, Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 18) })
			local wide = box({ Name = "Wide", LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false, Parent = content }, { H.list(12) })
			local cols = box({ Name = "Columns", LayoutOrder = 4, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = content })
			local flow = H.list(12, true)
			flow.Parent = cols
			local lists = { H.list(12), H.list(12) }
			local left = box({ Name = "Left", LayoutOrder = 1, Size = UDim2.new(0.5, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = cols }, { lists[1] })
			local right = box({ Name = "Right", LayoutOrder = 2, Size = UDim2.new(0.5, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = cols }, { lists[2] })
			local below = box({ Name = "Below", LayoutOrder = 5, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false, Parent = content }, { H.list(12) })
			local p: any = { id = id, frame = frame, scroll = scroll, content = content, layout = layout, head = head, wide = wide, below = below, flow = flow, left = left, right = right, lists = lists, paints = {}, cards = {}, strips = {}, made = false }
			function p.narrow(): boolean -- one column now
				return state.columns ~= true
			end
			function p.width(): number -- of one column, unscaled px
				return state.columns and (state.width - 12) / 2 or state.width
			end
			H.collect(p.paints, function()
				local def = H.pages[id]
				if def then
					p.made = true
					local r = def.build(p)
					if type(r) == "table" then
						p.arrange = r.arrange -- called when the columns change
						if type(r.paint) == "function" then
							table.insert(p.paints, r.paint)
						end
					end
				end
			end)
			local cards = cardsOf(id)
			local subOf: any = {} -- title of a card -> the part of the page it stands in
			if Logic.SUBTABS[id] and not p.made then
				local names, last = {}, nil
				for _, part in Logic.SUBTABS[id] do
					for _, c in cards do
						if table.find(part[2], c.title) then
							subOf[c.title] = part[1]
							if last ~= part[1] then
								last = part[1]
								table.insert(names, last)
							end
						end
					end
				end
				for _, c in cards do
					subOf[c.title] = subOf[c.title] or names[#names]
				end
				if #names > 1 then
					p.subs = names
					local paint: any = nil
					function p.pick(name) -- opens a part of the page
						if table.find(names, name) then
							p.sub = name
							ui.sub[id] = name
							paint(name)
							spread(p)
							follow(p)
						end
					end
					local bar, show, inner = H.segments(content, names, function(name)
						if p.sub ~= name then
							p.pick(name)
							p.scroll.CanvasPosition = Vector2.new(0, 0)
							Ctx.saveSettings()
						end
					end)
					bar.LayoutOrder = 2
					p.segments, p.segmentParts, paint = bar, inner, show
					if type(ui.sub) ~= "table" then
						ui.sub = {}
					end
					p.sub = table.find(names, ui.sub[id]) and ui.sub[id] or names[1]
					paint(p.sub)
				end
			end
			p.subOf = subOf
			for _, c in cards do
				local options, live = {}, #c.options > 1
				for i, x in c.options do
					options[i] = x.o
					live = live and x.o.kind == "info"
				end
				if live then -- nothing but live values: one strip above the columns
					H.collect(p.paints, function()
						local strip, fill = H.strip(wide, c.title, options)
						strip.LayoutOrder = 1000 + #p.strips
						table.insert(p.strips, { n = #options, arrange = fill, frame = strip, sub = subOf[c.title] })
					end)
					continue
				end
				local rows = H.card(left, c.title)
				local card: any = { frame = rows.Parent, options = {}, sub = subOf[c.title] }
				for i, x in c.options do
					local ok, w = pcall(H.control, rows, setmetatable({ order = i }, { __index = x.o }))
					if ok then
						table.insert(card.options, x.o)
						table.insert(p.paints, w.paint)
					elseif string.find(tostring(w), "lacking capability", 1, true) then
						error(w, 0) -- the whole page is built again
					else
						Ctx.log(("setting %s error: %s"):format(tostring(x.o.title), tostring(w)))
					end
				end
				table.insert(p.cards, card)
			end
			put(wide, "Visible", #wide:GetChildren() > 1)
			H.bind(layout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
				follow(p)
			end)
			settle(p)
			if S.page then -- a page the style cannot dress stays as it is
				local ok, why = pcall(S.page, E, p, id)
				if not ok and string.find(tostring(why), "lacking capability", 1, true) then
					error(why, 0) -- the whole page is built again
				elseif not ok and not plain[S.title .. "/" .. id] then
					plain[S.title .. "/" .. id] = true
					Ctx.log(("UI style %s, page %s error: %s"):format(S.title, id, tostring(why)))
				end
			end
			return p
		end
		local lost = text(stage, "body", { Name = "Lost", Text = "This page could not be drawn. The farm is not affected. The panel tries again later, or when you click the tab.", TextColor3 = "soft", TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -64, 0, 80), Visible = false })
		local broken: any = {} -- tab -> { n = tries that failed, at = no new try before }
		local function openPage(id): any -- the page, built when it is needed the first time. nil = it cannot be built, wait
			local count = #Ctx.options + #Ctx.toggles
			local p = pages[id]
			if p and p.count ~= count then -- a section added settings later
				if #cardsOf(id) ~= #p.cards + #p.strips or p.count < count then
					pages[id] = nil
					H.forget(p.frame)
					p = nil
				end
			end
			if not p then
				local b = broken[id] or { n = 0, at = 0 }
				if os.clock() < b.at then
					return nil
				end
				local before = {}
				for _, c in holder:GetChildren() do
					before[c] = true
				end
				local built, made = pcall(buildPage, id)
				if not built then -- no half page may stay behind the next try
					for _, c in holder:GetChildren() do
						if not before[c] then
							pcall(H.forget, c)
						end
					end
					b.n += 1 -- twice at once (H.guard repeats a try that lost its rights), then after 5 s, 10 s, ... 5 minutes
					b.at = b.n < 3 and 0 or os.clock() + math.min(300, 5 * 2 ^ (b.n - 3))
					broken[id] = b
					put(lost, "Visible", true)
					error(made, 0)
				end
				broken[id] = nil
				p = made
				p.count = count
				pages[id] = p
			end
			return p
		end

		-- the tabs of the sidebar ---------------------------------------------------------------------------------------------
		local tabs: any = {}
		local groups: any = {}
		state.tabs = tabs
		local function filled(id) -- a tab nobody has put anything into is not shown
			return H.pages[id] ~= nil or state.has[id] == true
		end
		H.filled = filled
		local function showTab(id) -- scrolls the sidebar so far that the open tab is in sight
			if S.placeTabs then
				return
			end
			for _, t in tabs do
				local at, high, scale = nav.CanvasPosition, state.navH, scaler.Scale -- CanvasPosition is in screen px
				if t.id == id and t.y and at and high and (t.y < at.Y / scale + GROUP or t.y + TAB > at.Y / scale + high) then
					nav.CanvasPosition = Vector2.new(0, math.max(0, math.floor((t.y - high / 2) * scale)))
				end
			end
		end
		local function countTabs()
			local n = #Ctx.options + #Ctx.toggles
			for _ in H.pages do
				n += 1000
			end
			if n == state.counted then
				return
			end
			state.counted = n
			state.has = {}
			local known = {}
			for _, o in Ctx.options do
				state.has[TAB_OF[o.tab] and o.tab or REST] = true
				known[o.key or ""] = true
			end
			for _, t in Ctx.toggles do
				state.has[REST] = state.has[REST] or not known[t.key]
			end
			local y, group = 4, nil
			if S.placeTabs then
				local shown = {}
				for _, t in tabs do
					put(t.button, "Visible", filled(t.id))
					if filled(t.id) then
						table.insert(shown, t)
					end
				end
				S.placeTabs(E, shown)
			end
			for _, t in S.placeTabs and {} or tabs do
				local yes = filled(t.id)
				put(t.button, "Visible", yes)
				if yes then
					if t.group ~= group then
						group = t.group
						put(groups[group], "Position", UDim2.fromOffset(18, y))
						put(groups[group], "Visible", true)
						y += GROUP
					end
					put(t.button, "Position", UDim2.fromOffset(8, y))
					t.y = y
					y += TAB
				end
			end
			if not S.placeTabs then
				put(nav, "CanvasSize", UDim2.fromOffset(0, y + 6))
			end
			if not (TAB_OF[ui.page] and filled(ui.page)) then
				ui.page = nil
				for _, t in tabs do
					ui.page = ui.page or filled(t.id) and t.id or nil
				end
			end
			showTab(ui.page) -- the tab of last time may be far down
			aim(ui.page)
		end
		local function setDrawer(yes)
			if state.drawer ~= yes then
				state.drawer = yes
				put(shade, "Visible", yes and not state.wide)
				H.move(shade, "BackgroundTransparency", yes and 0.45 or 1, 0.18)
				H.move(side, "Position", UDim2.fromOffset((yes or state.wide) and 0 or -DRAWER - 4, HEAD), 0.18)
			end
		end
		local function open(id)
			setDrawer(false)
			H.closeList()
			countTabs()
			if broken[id] then
				broken[id].at = 0
			end
			if ui.page == id or not TAB_OF[id] or not filled(id) then
				return
			end
			ui.page = id
			aim(id, 0.32)
			refresh()
			showTab(id)
			local p = pages[id]
			if p and S.enter then
				S.enter(E, p, id)
			elseif p then
				H.place(p.frame, "Position", UDim2.fromOffset(0, 14))
				H.move(p.frame, "Position", UDim2.fromOffset(0, 0), 0.3)
			end
			Ctx.saveSettings()
		end
		for _, t in TABS do
			if not groups[t.group] then
				groups[t.group] = text(nav, "label", { Name = "Group" .. t.group, Text = string.upper(t.group), Size = UDim2.new(1, -24, 0, GROUP - 2), Visible = false })
				groups[t.group].TextYAlignment = Enum.TextYAlignment.Center
			end
			local b = new("TextButton", { Name = t.id, Text = "", AutoButtonColor = false, Size = UDim2.new(1, -16, 0, TAB - 1), Visible = false, Parent = nav }, { corner(10) })
			local react = H.react(b, nil, "card", "raised")
			local mark = new("Frame", { Name = "Mark", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 1, 0.5, 0), Size = UDim2.fromOffset(3, 0), BackgroundColor3 = "accent", Visible = false, Parent = b }, { corner(1.5) })
			local icon, tint = H.icon(b, H.tabIcon(t.id, t.icon), { Position = UDim2.fromOffset(12, TAB / 2 - 9) })
			local label = text(b, "body", { Name = "Label", Text = t.label, TextColor3 = "soft", Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -42, 1, 0) })
			local tab: any
			tab = { id = t.id, name = t.label, group = t.group, button = b, icon = icon, tint = tint, label = label, mark = mark, react = react, paint = function(yes)
				if react.chosen ~= yes then
					react.chosen = yes
					react.rest, react.hover, react.press = nil, not yes and "card" or nil, not yes and "raised" or nil -- the cursor lies below the open one
					react.paint()
					put(mark, "Visible", yes)
					H.move(mark, "Size", UDim2.fromOffset(3, yes and 18 or 0), 0.3, true)
					tint(yes and "accent" or "soft")
					color(label, "TextColor3", yes and "text" or "soft")
					if S.paintTab then
						S.paintTab(E, tab, yes)
					end
				end
			end }
			table.insert(tabs, tab)
			on(b, "Activated", function()
				open(t.id)
			end)
		end

		-- layout ----------------------------------------------------------------------------------------------------------------
		local grip = box({ Name = "Grip", AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.fromOffset(24, 24), Active = true, ZIndex = 12, Parent = full })
		H.icon(grip, "grip", { Position = UDim2.fromOffset(7, 7) })
		local function arrange(w, h, wide, phone)
			state.wide = wide
			local lines = state.alert or 0
			local strip = lines == 0 and 0 or 18 + 18 * lines
			local left = wide and SIDE or GAP
			local top = lines > 0 and strip + 12 or 0
			state.width = w - left - GAP - 32
			local low = w >= 640 and h < LOW
			local buttons = 2 * KNOB + (low and 82 or 0) -- room for the buttons on the right of the title bar
			local searchW = math.clamp(w - (low and 622 or 540), 130, 200)
			local foothold = low and 36 or FOOT
			put(menu, "Visible", not wide)
			put(brand, "Visible", wide)
			put(headStart, "Visible", not wide or low)
			put(sideStart, "Visible", not low)
			put(foot, "Size", UDim2.new(1, 0, 0, foothold))
			local titleW, both, headX, headMax = Logic.uiHead(w, buttons, searchW, nameW, numberW)
			put(E.title, "Size", UDim2.new(0, titleW, 1, 0))
			put(version, "Position", UDim2.fromOffset(28 + titleW, 1))
			put(version, "Visible", both)
			put(search, "Parent", wide and header or side)
			put(search, "Position", wide and UDim2.new(1, -16 - buttons - searchW, 0, 7) or UDim2.fromOffset(10, 6))
			put(search, "Size", wide and UDim2.fromOffset(searchW, 30) or UDim2.new(1, -20, 0, 36))
			put(query, "PlaceholderText", wide and searchW < 150 and "Search" or "Search settings")
			put(lens, "Position", UDim2.fromOffset(11, wide and 9 or 12))
			local navH = h - HEAD - foothold - (wide and 0 or 48)
			local other = state.navH ~= navH
			state.navH = navH
			if other then -- a lower window must not hide the open tab
				showTab(ui.page)
			end
			state.pillX = wide and headX or 10 + KNOB
			state.pillMax = wide and headMax or w - state.pillX - 2 * KNOB - 74 - 24
			put(pill, "Position", UDim2.fromOffset(state.pillX, 9))
			put(shade, "Visible", state.drawer and not wide)
			put(side, "Size", UDim2.new(0, wide and SIDE or DRAWER, 1, -HEAD))
			put(side, "BackgroundTransparency", wide and 1 or 0)
			H.place(side, "Position", UDim2.fromOffset((wide or state.drawer) and 0 or -DRAWER - 4, HEAD))
			put(nav, "Position", UDim2.fromOffset(0, wide and 0 or 48))
			put(nav, "Size", UDim2.new(1, 0, 1, -foothold - (wide and 0 or 48)))
			put(stage, "Position", UDim2.fromOffset(left, HEAD))
			put(stage, "Size", UDim2.new(1, -left - GAP, 1, -HEAD - GAP))
			put(alert, "Size", UDim2.new(1, -28, 0, math.max(strip, 36)))
			put(sign, "Position", UDim2.fromOffset(10, (math.max(strip, 36) - 18) / 2))
			put(holder, "Position", UDim2.fromOffset(0, top))
			put(holder, "Size", UDim2.new(1, 0, 1, -top))
			put(grip, "Visible", not phone)
			if S.arrange then
				S.arrange(E, w, h, wide, phone)
			end
			local two = state.width >= TWO_COLUMNS
			local changed = state.columns ~= two or state.lastWidth ~= state.width
			state.columns, state.lastWidth = two, state.width
			if changed then
				for id, p in pages do -- while the player drags the corner this runs with every move of the mouse
					if id == ui.page then
						spread(p)
					else
						p.stale = true -- when it is opened
					end
				end
			end
		end
		local function viewport()
			local size = screen.AbsoluteSize
			if not size or size.X <= 0 or size.Y <= 0 then
				local cam = Workspace.CurrentCamera
				size = cam and cam.ViewportSize or Vector2.new(1280, 720)
			end
			return size.X, size.Y
		end
		local function hudRects(vw, vh)
			local out = { { vw - 236, 0, vw, 220, 0.3 }, { vw * 0.4, vh * 0.3, vw * 0.6, vh * 0.7, 1 } } -- the player list, the character
			local listed = type(GAME.hud) == "table" and GAME.hud or {}
			for _, r in listed do
				local inst = playerGui
				for part in string.gmatch(r[1], "[^/]+") do
					inst = inst and inst:FindFirstChild(part)
				end
				local at, size = inst and inst.AbsolutePosition, inst and inst.AbsoluteSize
				if at and size and size.X > 0 then
					table.insert(out, { at.X, at.Y, at.X + size.X, at.Y + size.Y, r[6] or 50 })
				else -- shares of the screen, with and without the 58 px top bar
					local y0, y1 = r[3] - r[5] / 2, r[3] + r[5] / 2
					table.insert(out, { (r[2] - r[4] / 2) * vw, math.min(y0 * vh, y0 * (vh + 58) - 58), (r[2] + r[4] / 2) * vw, math.max(y1 * vh, y1 * (vh + 58) - 58), r[6] or 50 })
				end
			end
			local function measure(parent, depth) -- a frame bigger than a fifth of the screen is only a container: what is inside counts
				for _, x in parent:GetChildren() do
					if #out < 40 and SEEN[x.ClassName] and x.Visible ~= false then
						local at, size = x.AbsolutePosition, x.AbsoluteSize
						if at and size and size.X >= 8 and size.Y >= 8 and at.X < vw and at.Y < vh and at.X + size.X > 0 and at.Y + size.Y > 0 then
							if size.X * size.Y <= vw * vh * 0.2 then
								table.insert(out, { at.X, at.Y, at.X + size.X, at.Y + size.Y, 50 })
							elseif depth < 4 then
								measure(x, depth + 1)
							end
						end
					end
				end
			end
			if #listed == 0 and playerGui then
				for _, gui in playerGui:GetChildren() do
					if gui.ClassName == "ScreenGui" and gui ~= screen and gui.Enabled ~= false then
						measure(gui, 1)
					end
				end
			end
			return out
		end
		local last = ""
		local home: any = {} -- default place for a screen size
		local born = os.clock()
		local function fit(animate)
			local vw, vh = viewport()
			local scale, w, h, wide, phone = Logic.uiFit(vw, vh, ui.w or M.W, ui.h or M.H, (tonumber(CFG.HubScale) or 100) / 100, M.MIN_W, M.MIN_H)
			local pw, ph = w, h
			if ui.mini then
				pw, ph = math.min(MINI_W, math.floor((vw - 16) / scale)), MINI_H
			end
			local x, y = ui.x, ui.y
			if ui.mini and ui.mx and ui.my then
				x, y = ui.mx, ui.my
			elseif phone then
				x, y = (vw - pw * scale) / 2, ui.mini and 8 or (vh - ph * scale) / 2
			end
			if not x or not y then
				local looked, times = 0, (type(GAME.hud) == "table" and {} or LOOKS_AT) :: any
				for _, s in times do
					looked += os.clock() - born >= s and 1 or 0
				end
				local key = vw .. "x" .. vh .. " " .. scale .. " " .. looked
				if home.key ~= key then
					local hx, hy = Logic.uiPlace(vw, vh, w * scale, h * scale, hudRects(vw, vh))
					home = { key = key, x = hx, y = hy }
				end
				x, y = home.x, home.y
			end
			x = math.floor(math.clamp(x, 0, math.max(0, vw - pw * scale)))
			y = math.floor(math.clamp(y, 0, math.max(0, vh - ph * scale)))
			local key = table.concat({ vw, vh, scale, w, h, x, y, tostring(ui.mini), tostring(state.alert) }, " ")
			if key == last then
				return
			end
			last = key
			H.scale = scale
			put(scaler, "Scale", scale)
			put(full, "Visible", not ui.mini)
			put(mini, "Visible", ui.mini)
			local set = animate and H.move or H.place
			set(panel, "Position", UDim2.fromOffset(x, y), 0.2)
			set = (state.mini ~= nil and state.mini ~= ui.mini) and H.move or H.place
			set(panel, "Size", UDim2.fromOffset(pw, ph), 0.18)
			state.mini = ui.mini
			local shape = w .. "x" .. h .. tostring(wide) .. tostring(state.alert)
			if state.shape ~= shape then
				state.shape = shape
				arrange(w, h, wide, phone)
			end
		end

		-- news ----------------------------------------------------------------------------------------------------------------------
		local function tell(kind, what, tone, seconds) -- the player chooses under Interface what is worth a message
			if Ctx.allowed("HubNotifyOff", kind) then
				H.notify(what, tone, seconds)
			end
		end
		function Ctx.news(kind, what, tone, seconds) -- Ctx.news("Milestones", "Research finished: Oak II", "good", 8)
			tell(kind, what, tone or "good", seconds)
		end
		-- A record is news. The panel reads the list the report uses, Ctx.REPORT.marks of 05_game: { name, path = { ... } or get = fn, step, run }.
		-- Three more fields are for the player: kind (what can be switched off under Interface), say = fn(number or name) -> text, best = fn -> the
		-- highest number ever. path and get have to give nil while the data of the game is not there yet, or the first real number would be news
		local records: any = {} -- mark -> what was seen so far. A reset takes levels away, getting them back is no news
		local source: any, count = nil, 0
		local function marks(): any
			local list: any = type(api.REPORT) == "table" and api.REPORT.marks or {}
			if list ~= source or #list ~= count then
				source, count = list, #list
				local kinds = {}
				for _, m in list do
					table.insert(kinds, { mark = m, kind = m.kind or (m.run and "Resets" or "Milestones") })
				end
				api.milestones = kinds -- 96_profiles offers these kinds under "Notify about"
			end
			return list
		end
		local function milestones()
			local found: any = nil -- one message for one moment, a reset before everything else
			for _, m in marks() do
				local label = "milestone " .. tostring(m.name)
				local v = guard(label, function()
					local now = nil
					if m.get then
						now = m.get()
					elseif m.path then
						now = Ctx.val(m.path)
						now = now ~= nil and Ctx.num(now) or nil
					end
					if now ~= nil and records[m] == nil and m.best then
						records[m] = tonumber(m.best())
					end
					return now
				end)
				if v ~= nil then
					local new: any
					records[m], new = Logic.uiRecord(records[m], v, m.step)
					if new ~= nil and (not found or m.run and not found.run) then
						found = { run = m.run, kind = m.kind or (m.run and "Resets" or "Milestones"), text = m.say and guard(label, m.say, new) or Logic.uiMilestone(m.name, new) }
					end
				end
			end
			if found then
				tell(found.kind, found.text, "good", found.run and 8 or 4)
			end
		end
		local told: any = {} -- problems that were on screen already
		local function problemNews()
			local now = {}
			for _, t in trouble do
				local key = Logic.logKey(t[1])
				now[key] = true
				if not told[key] and told.ready and (state.hidden or ui.mini) then -- the open panel shows its yellow line
					tell("Problems", t[1], "warn", 6)
				end
			end
			told = now
			told.ready = true
		end

		-- painting --------------------------------------------------------------------------------------------------------------------
		local function status(): (string, string, boolean) -- text, colour of the dot, problem or not
			local rest = ask("resting")
			if trouble[1] then
				return trouble[1][1], "warn", true
			elseif rest then
				return rest, "accent", false
			elseif Farm.running then
				return "Running " .. Logic.uiSpan(os.clock() - Farm.started), "good", false
			end
			return nowText(), "faint", false
		end
		local function paintMini()
			local g, said = goalNow()
			local line, below = Logic.goalTexts(g, said, Farm.running, calm(g))
			local what, tone, bad = status()
			color(miniDot, "BackgroundColor3", tone)
			put(miniState, "Text", what)
			color(miniState, "TextColor3", bad and "warn" or "soft")
			put(miniGoal, "Text", type(g) == "table" and (g.stops and g.label .. ", " .. g.stops or g.note == "ready" and g.label .. " ready" or g.label .. (string.find(line, "^%d+[dhms]") and " in " or ", ") .. string.lower(string.sub(line, 1, 1)) .. string.sub(line, 2)) or below)
			paintMiniStart()
		end
		local function paintHead()
			local what, tone, bad = status()
			if bad and #what * CHAR + 40 > state.pillMax then -- the yellow line below says which
				what = #trouble == 1 and "1 problem" or #trouble .. " problems"
			end
			color(dot, "BackgroundColor3", tone)
			color(dotRing, "BackgroundColor3", tone)
			put(pillText, "Text", what)
			color(pillText, "TextColor3", bad and "warn" or "text")
			color(pill, "BackgroundColor3", bad and "warnBack" or "card")
			put(pill, "Size", UDim2.fromOffset(math.clamp(math.ceil(#what * CHAR) + 40, 60, math.max(60, state.pillMax)), 26))
			local first, second = trouble[1], trouble[2]
			put(alert, "Visible", first ~= nil)
			if first then
				put(alertText, "Text", first[1] .. (second and "\n" .. second[1] .. (#trouble > 2 and (", and %d more"):format(#trouble - 2) or "") or ""))
				put(alertPage, "Text", first[2] ~= ui.page and first[2] or "")
			end
			local line, afkTone = afk()
			put(afkText, "Text", line)
			color(afkText, "TextColor3", afkTone == "bad" and "bad" or "soft")
			color(afkDot, "BackgroundColor3", afkTone)
			paintSideStart()
			paintHeadStart()
			for _, t in tabs do
				t.paint(t.id == ui.page)
			end
		end
		local function paintPage()
			local id = ui.page
			if not id then
				return
			end
			for key, x in pages do -- first: the last page must not stay under the name of one that cannot be built
				put(x.frame, "Visible", key == id)
			end
			local p = openPage(id)
			put(lost, "Visible", p == nil)
			if not p then
				return
			end
			put(p.frame, "Visible", true)
			if p.stale then
				p.stale = nil
				settle(p)
			end
			for _, paint in p.paints do
				guard("page " .. id, paint)
			end
			follow(p)
		end
		local look = ""
		local function paintLook() -- theme, accent and see-through, live
			local now = table.concat({ tostring(CFG.HubTheme), tostring(CFG.HubAccent) }, " ")
			if look ~= now then
				if look ~= "" then
					H.retheme()
				end
				look = now
			end
			local alpha = math.clamp((tonumber(CFG.HubAlpha) or 0) / 100, 0, 0.6)
			put(panel, "BackgroundTransparency", alpha)
			put(stage, "BackgroundTransparency", math.min(1, alpha * 1.6))
		end
		refresh = function()
			if not uiAlive then
				return
			end
			trouble = guard("panel health", troubles) or {}
			state.alert = 0 -- lines in the yellow strip: a long one takes two on a phone
			for i = 1, math.min(#trouble, 2) do
				state.alert += math.clamp(math.ceil(#trouble[i][1] * CHAR / math.max(120, (state.width or 560) - 90)), 1, 3)
			end
			guard("panel look", paintLook)
			if state.hidden then
				H.alight(false)
				return
			end
			guard("panel light", function()
				local tone = trouble[1] and "warn" or Farm.running and "accent" or "off"
				color(rim, "Color", tone == "off" and "edge" or tone, 0.4)
				color(sky, "BackgroundColor3", tone, 0.6)
				H.follow()
				H.alight(Farm.running)
			end)
			guard("panel tabs", countTabs)
			guard("panel size", fit)
			if ui.mini then
				guard("panel bar", paintMini)
			else
				guard("panel head", paintHead)
				guard("panel page", paintPage)
			end
		end
		H.refresh = refresh

		-- jump to a setting -----------------------------------------------------------------------------------------------------------
		function H.open(id, key)
			if not TAB_OF[id] then
				return
			end
			if state.hidden then
				state.setHidden(false)
			end
			if ui.mini then
				state.setMini(false)
			end
			open(id)
			local there = pages[id]
			if key and there and there.pick then -- the part of the page the setting stands in
				for _, c in there.cards do
					for _, o in c.options do
						if (o.key == key or o.title == key) and c.sub ~= there.sub then
							there.pick(c.sub)
						end
					end
				end
			end
			if key and H.flash(key) then
				task.delay(0.05, function() -- the layout of a new page is known one step later
					guard("panel jump", function()
						local row, p = H.rowOf(key), pages[id]
						local at, from = row and row.AbsolutePosition, p and p.scroll.AbsolutePosition
						if uiAlive and at and from and p.scroll.CanvasPosition then
							p.scroll.CanvasPosition = Vector2.new(0, math.max(0, p.scroll.CanvasPosition.Y + at.Y - from.Y - 70))
						end
					end)
				end)
			end
		end
		function H.scrolling(yes) -- a finger on a slider must not scroll the page
			local p = pages[ui.page]
			if p then
				p.scroll.ScrollingEnabled = yes
			end
		end

		-- search: tabs and settings of every page ----------------------------------------------------------------------------------------
		local function find(words)
			local hits = {}
			for _, t in TABS do
				if filled(t.id) and Logic.uiMatch(words, t.label) then
					table.insert(hits, { { t.id }, t.label, "Tab" })
				end
			end
			for pass = 1, 2 do -- titles first, then what only the hint or the card mentions
				for _, t in TABS do
					for _, c in filled(t.id) and cardsOf(t.id) or {} do
						for _, x in c.options do
							local o = x.o
							local title = tostring(o.title or "")
							local direct = Logic.uiMatch(words, title)
							if title ~= "" and #hits < 30 and (pass == 1 and direct or pass == 2 and not direct and Logic.uiMatch(words, table.concat({ title, o.hint or "", c.title, t.label }, " "))) then
								table.insert(hits, { { t.id, o.key or o.title }, title, t.label })
							end
						end
					end
				end
			end
			return hits
		end
		local hits: any = {}
		local function jump(v: any)
			query.Text = ""
			H.open(v[1], v[2])
		end
		local searching: any = nil
		H.bind(query:GetPropertyChangedSignal("Text"), function()
			guard("panel search", function()
				local words = tostring(query.Text or "")
				if string.find(words, "%S") then
					hits = find(words)
					searching = { values = hits, pick = jump, search = false, width = 320 }
					H.openList(search, searching)
				elseif H.popup and H.popup.open ~= nil and H.popup.open == searching then
					H.closeList()
				end
			end)
		end)
		on(query, "FocusLost", function(enter)
			if enter and hits[1] and string.find(tostring(query.Text or ""), "%S") then
				H.closeList()
				jump(hits[1][1])
			end
		end)

		-- input ------------------------------------------------------------------------------------------------------------------------------
		function H.small(yes) -- a part makes room for a window of the game. Not the player's choice: the next start does not take it over
			if yes and not ui.mini or not yes and ui.forced then
				ui.mini, ui.forced = yes == true, yes == true or nil
				H.closeList()
				refresh()
			end
		end
		function state.setMini(yes)
			H.closeList()
			setDrawer(false)
			ui.mini, ui.forced = yes, nil
			refresh()
			Ctx.saveSettings()
		end
		function state.setHidden(yes)
			H.closeList()
			state.hidden = yes
			put(panel, "Visible", not yes)
			put(roundButton, "Visible", yes and touch)
			refresh()
		end
		on(alert, "Activated", function()
			if trouble[1] then
				open(trouble[1][2])
			end
		end)
		on(pill, "Activated", function()
			open(trouble[1] and trouble[1][2] or "Home")
		end)
		on(menu, "Activated", function()
			setDrawer(not state.drawer)
		end)
		on(shade, "Activated", function()
			setDrawer(false)
		end)
		on(collapse, "Activated", function()
			state.setMini(true)
		end)
		on(expand, "Activated", function()
			state.setMini(false)
		end)
		on(hide, "Activated", function()
			state.setHidden(true)
			if not touch then -- no button on the screen then: say how to get back
				H.answer("Press " .. Logic.keyName(CFG.HubKey) .. " to open the panel again", "info", 6)
			end
		end)
		on(roundButton, "Activated", function()
			state.setHidden(false)
		end)
		on(UserInputService, "InputBegan", function(input, processed)
			if not processed and input.UserInputType == Enum.UserInputType.Keyboard and not H.picking() then
				local name = CFG.HubKey
				if input.KeyCode.Name == ((name == nil or name == "") and "RightControl" or name) then
					state.setHidden(not state.hidden)
				end
			end
		end)
		local MOUSE, TOUCH, MOVE = Enum.UserInputType.MouseButton1, Enum.UserInputType.Touch, Enum.UserInputType.MouseMovement
		local drag: any = nil
		for kind, inst in { move = header, mini = mini, size = grip } do
			on(inst, "InputBegan", function(input)
				if input.UserInputType == MOUSE or input.UserInputType == TOUCH then
					local at, size = panel.Position, panel.Size
					drag = { input = input, mouse = input.UserInputType == MOUSE, at = input.Position, kind = kind, moved = false }
					drag.x, drag.y, drag.w, drag.h = at.X.Offset, at.Y.Offset, size.X.Offset, size.Y.Offset
				end
			end)
		end
		on(UserInputService, "InputChanged", function(input)
			-- a second finger (thumbstick) must not move the panel
			if not drag or not (input == drag.input or (drag.mouse and input.UserInputType == MOVE)) then
				return
			end
			local dx, dy = input.Position.X - drag.at.X, input.Position.Y - drag.at.Y
			if not drag.moved and math.abs(dx) + math.abs(dy) < 4 then
				return -- a click, not a drag
			end
			if not drag.moved then
				H.closeList()
			end
			drag.moved = true
			if drag.kind == "size" then
				local vw, vh = viewport()
				local scale = scaler.Scale
				ui.x, ui.y = drag.x, drag.y -- the top left corner stays where it is
				local lowW, lowH = M.MIN_W or 520, M.MIN_H or 360
				ui.w = math.clamp(drag.w + dx / scale, lowW, math.max(lowW, (vw - drag.x) / scale))
				ui.h = math.clamp(drag.h + dy / scale, lowH, math.max(lowH, (vh - drag.y) / scale))
			elseif drag.kind == "mini" then
				ui.mx, ui.my = drag.x + dx, drag.y + dy
			else
				ui.x, ui.y = drag.x + dx, drag.y + dy
			end
			guard("panel size", fit)
		end)
		on(UserInputService, "InputEnded", function(input)
			if not drag or not (input == drag.input or (drag.mouse and input.UserInputType == MOUSE)) then
				return
			end
			local d = drag
			drag = nil
			if not d.moved then
				return
			end
			local at, size = panel.Position, panel.Size
			if d.kind == "mini" then
				local vw, vh = viewport()
				ui.mx, ui.my = Logic.uiSnap(vw, vh, at.X.Offset, at.Y.Offset, size.X.Offset * scaler.Scale, size.Y.Offset * scaler.Scale)
				guard("panel size", fit, true)
			elseif d.kind == "move" then
				ui.x, ui.y = at.X.Offset, at.Y.Offset
			else
				ui.w, ui.h = size.X.Offset, size.Y.Offset
			end
			Ctx.saveSettings()
		end)

		for k, v in {
			state = state, tabs = tabs, groups = groups, screen = screen, panel = panel, scaler = scaler, rim = rim, full = full, header = header, menu = menu, brand = brand, version = version, pill = pill, dot = dot, pillText = pillText,
			hide = hide, collapse = collapse, headStart = headStart, search = search, lens = lens, query = query, shade = shade, side = side, nav = nav, cursor = cursor, foot = foot, afkDot = afkDot, afkText = afkText, sideStart = sideStart,
			stage = stage, sky = sky, alert = alert, holder = holder, mini = mini, miniDot = miniDot, miniState = miniState, miniGoal = miniGoal, expand = expand, round = roundButton, grip = grip, pages = pages, tabOf = TAB_OF, open = open,
			start = startButton, symbol = symbol, goal = goalNow, status = status, calm = calm, drawer = setDrawer,
		} do
			E[k] = v
		end
		if S.window then
			S.window(E)
		end
		local function beat()
			guard("panel milestones", milestones)
			refresh()
			guard("panel problems", problemNews)
		end
		beat()
		if H.wanted then -- a section asked for a tab while loading
			H.open(H.wanted[1], H.wanted[2])
		end
		task.spawn(function()
			while Farm.alive and uiAlive and mine == round do
				task.wait(0.5)
				if uiAlive and mine == round then
					beat()
				end
			end
		end)
		return true
	end

	-- a panel that cannot be built must not keep the farm from loading, and no half window may stay on the screen
	local function clear()
		H.reset()
		refresh = function() end
		pcall(function()
			screen:Destroy()
		end)
	end
	local function classic() -- a broken style: the first look always works. CFG.HubStyle stays, so a repaired style comes back by itself
		Ctx.log("the UI style " .. tostring(H.look.title) .. " could not be drawn, the panel uses " .. H.styles[1].title)
		clear()
		H.useStyle(nil)
		if not guard("panel again", build) then
			clear()
		end
	end
	local function start()
		H.useStyle(CFG.HubStyle)
		if not guard("panel", build) then
			if H.look == H.styles[1] then
				clear()
			else
				classic()
			end
		end
	end
	function H.fault(why) -- the open style threw in a window that stands
		local bad = H.look
		if bad == H.styles[1] or bad.failed == round or string.find(tostring(why), "lacking capability", 1, true) then -- lost rights are not its fault
			return
		end
		bad.failed = round
		Ctx.log("UI style " .. tostring(bad.title) .. " error: " .. tostring(why))
		task.delay(0, function()
			if uiAlive and H.look == bad and bad.failed == round then
				classic()
			end
		end)
	end
	function H.restyle(id) -- another style, live: the window is built again on the same page
		if not uiAlive then
			return
		end
		local before = H.look
		if id ~= nil then
			CFG.HubStyle = id
		end
		clear()
		H.useStyle(CFG.HubStyle)
		if before.palette == nil and H.look.palette then -- a style brings its own colours; the first look gets back what it had
			ui.theme = CFG.HubTheme ~= "Style" and CFG.HubTheme or ui.theme
			CFG.HubTheme = "Style"
		elseif not H.look.palette and CFG.HubTheme == "Style" then
			CFG.HubTheme = ui.theme or Logic.HUB_THEMES[1][1]
		end
		if H.look ~= before then
			local places = type(ui.places) == "table" and ui.places or {} -- every style keeps its own place and size
			places[before.id] = { w = ui.w, h = ui.h, x = ui.x, y = ui.y } -- the small bar stays where it is in all of them
			local at = type(places[H.look.id]) == "table" and places[H.look.id] or {}
			local function whole(v): number?
				return type(v) == "number" and v == v and math.abs(v) < 1e5 and v or nil
			end
			ui.w, ui.h, ui.x, ui.y = whole(at.w), whole(at.h), whole(at.x), whole(at.y)
			ui.places = places
		end
		start()
		Ctx.saveSettings()
	end
	start()
end
