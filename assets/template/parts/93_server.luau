--[[ Tab Server: rejoin, change server, join again after a lost connection, messages to the player's own Discord webhook, status text, unload.
	Nothing here runs by itself: rejoin is off, reports are off, and without an address nothing is sent.
	Tested on the bench only, not verified live: teleports by button, rejoin after a kick, Discord. Tell the player that until it was seen once.

	What the messages say comes from Ctx.REPORT (see 90_report): marks = milestones, money = the first one is in every message. Fields of a mark for this part:
	run = true      the big reset. Switch "Resets"
	record = true   only a better number is news, and nothing is said during a run (Ctx.inRun): a dungeon room, a wave. Switch "Records"
	best = path or function   the highest ever, when the game keeps it: getting levels back after a reset is no news, also right after a start
	say = function(what, value) return "Rebirth 3 reached" end   what = the number, or the name in a list. Without it "<Name> <number> reached"
	Files: <slug>_webhook.json (the address, nowhere else), <slug>_rejoins.json (so that "5 an hour" holds over a change of the server) ]]
--<<PURE
-- waits: seconds before the 1st, 2nd ... rejoin of an hour. A server that is down or keeps throwing the player out is asked less and less often
Logic.SERVER = { waits = { 10, 20, 40, 80, 160 }, span = 3600, gap = 5, queue = 20 }
do
	-- lost connections that must not be answered with a rejoin: the player left or plays on another device, screen time is over, moderation, a client that Roblox
	-- found odd (268), an outdated client, a private server without access (numbers of Enum.ConnectionError)
	local STAY = { [264] = true, [265] = true, [268] = true, [270] = true, [273] = true, [280] = true, [281] = true, [282] = true, [285] = true, [286] = true, [287] = true,
		[291] = true, [292] = true, [294] = true, [295] = true }
	-- what Roblox's error window means. "kick" = the connection is gone, joining again makes sense; "stay" = gone, but leave it alone;
	-- nil = still connected (a teleport that failed opens the same window). linked = the client still has its connection object,
	-- kicks = how often the game itself threw the player out within the last hour, before this: the second time it means it
	function Logic.dropKind(code, linked, kicks)
		if type(code) == "number" then
			if STAY[code] or (code >= 304 and code <= 321) or (code == 267 and (kicks or 0) > 0) then
				return "stay"
			elseif (code >= 256 and code < 512) or (code >= 1024 and code < 1280) then
				return "kick"
			end
		end
		return linked == false and "kick" or nil
	end
	-- the times of the last hour, oldest first
	function Logic.lastHour(list, now)
		local out = {}
		for _, t in type(list) == "table" and list or {} do
			t = tonumber(t)
			if t and t <= now and now - t < Logic.SERVER.span then
				table.insert(out, t)
			end
		end
		table.sort(out)
		return out
	end
	-- list = "data" of Roblox's public server list. how = "small": fewest players first, only servers that end up emptier than this one;
	-- "other": any server with room, in random order. random(n) -> 1..n
	function Logic.pickServers(list, jobId, here, how, random)
		local out = {}
		for _, s in type(list) == "table" and list or {} do
			if type(s) == "table" and type(s.id) == "string" and s.id ~= jobId then
				local playing, most = tonumber(s.playing), tonumber(s.maxPlayers)
				if playing and most and playing >= 1 and playing < most and (how ~= "small" or playing + 1 < here) then
					table.insert(out, { id = s.id, playing = playing })
				end
			end
		end
		if how == "small" then
			table.sort(out, function(a, b)
				if a.playing ~= b.playing then
					return a.playing < b.playing
				end
				return a.id < b.id
			end)
		else
			for i = #out, 2, -1 do
				local j = random(i)
				out[i], out[j] = out[j], out[i]
			end
		end
		return out
	end

	-- Discord ------------------------------------------------------------------------------
	Logic.HOOK_MASK = "discord.com/********"
	-- text typed into the address field -> "keep" (the mask, nothing new), "clear", "bad", or "set" and the clean address
	function Logic.hookInput(text)
		text = string.match(tostring(text), "^%s*(.-)%s*$") or ""
		if text == Logic.HOOK_MASK then
			return "keep"
		end
		local at = string.find(text, Logic.HOOK_MASK, 1, true) -- typed behind or in front of the mask
		if at then
			text = string.sub(text, 1, at - 1) .. string.sub(text, at + #Logic.HOOK_MASK)
		end
		if text == "" then
			return "clear"
		end
		for _, start in { "https://discord.com/api/webhooks/", "https://discordapp.com/api/webhooks/" } do
			if string.sub(text, 1, #start) == start and string.match(string.sub(text, #start + 1), "^%d+/[%w_%-]+$") then
				return "set", text
			end
		end
		return "bad"
	end
	-- with the version in the address the waiting time of a 429 is always in seconds
	function Logic.hookTarget(address)
		return (string.gsub(address, "/api/webhooks/", "/api/v10/webhooks/", 1))
	end
	-- seconds Discord asks to wait after a 429. body = its decoded answer or nil
	function Logic.retryAfter(body, headers)
		local s = type(body) == "table" and tonumber(body.retry_after) or nil
		if not s then
			for k, v in type(headers) == "table" and headers or {} do
				if string.lower(tostring(k)) == "retry-after" then
					s = tonumber(v)
				end
			end
		end
		if not s or s ~= s then
			return 30
		end
		return math.clamp(s, 1, 3600)
	end
	function Logic.capital(text)
		text = tostring(text)
		return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
	end
	-- What is new since the best values so far. best and now = { [mark] = number or { [name] = number } }, marks = Ctx.REPORT.marks.
	-- A reset takes levels and zones away: getting them back is no news. A value seen for the first time is no news either
	function Logic.serverNews(best, now, marks)
		local out = {}
		local function add(m, value, name)
			local kind = m.record and "record" or m.run and "run" or "step"
			local text = nil
			if m.say then
				text = m.say(name or value, value)
			elseif name then
				text = m.record and ("New record: %s %s"):format(name, tostring(value)) or ("%s: %s"):format(Logic.capital(m.name), name)
			else
				text = m.record and ("New record: %s %s"):format(m.name, tostring(value)) or ("%s %s reached"):format(Logic.capital(m.name), tostring(value))
			end
			table.insert(out, { kind = kind, text = text })
		end
		for _, m in marks do
			local v, old = now[m.name], best[m.name]
			if type(v) == "number" then
				if type(old) == "number" and v > old then
					add(m, v, nil)
				end
				best[m.name] = math.max(type(old) == "number" and old or v, v)
			elseif type(v) == "table" then
				local names, first = {}, type(old) ~= "table"
				old = first and {} or old
				best[m.name] = old
				for name, x in v do
					if not first and x > (old[name] or 0) and (old[name] or not m.record) then
						table.insert(names, name)
					end
					old[name] = math.max(old[name] or x, x)
				end
				table.sort(names)
				for _, name in names do
					add(m, v[name], name)
				end
			end
		end
		return out
	end
	local COLORS = { run = 0xE8B84A, step = 0x5B8DEF, record = 0x4CB782, problem = 0xE5604D, report = 0x8A93A6, test = 0x8A93A6 }
	-- the message for one or more events. s = { name = who sends, facts = "Rebirth 3, Cash 1.5M", goal (text or nil), running (text or nil) }
	function Logic.hookBody(events, s)
		local lines, kind = {}, events[1].kind
		for _, e in events do
			table.insert(lines, "**" .. e.text .. "**")
			if e.more then
				table.insert(lines, e.more)
			end
			if e.kind == "problem" or (e.kind == "run" and kind ~= "problem") then
				kind = e.kind
			end
		end
		table.insert(lines, "")
		if s.facts ~= "" then
			table.insert(lines, s.facts)
		end
		if s.goal and s.goal ~= "" then
			table.insert(lines, "Goal: " .. string.sub(s.goal, 1, 200))
		end
		table.insert(lines, s.running and "Running for " .. s.running or "The farm is stopped")
		return { username = s.name, embeds = { { description = table.concat(lines, "\n"), color = COLORS[kind] or COLORS.report } } }
	end
	-- takes names, ids and webhook addresses out of a text that is meant for other people
	function Logic.cleanText(text, private)
		text = string.gsub(text, "https?://[%w%.]*discord[%w%.]*/api/%S+", "(address)")
		for _, word in private do
			word = tostring(word)
			if #word >= 3 then
				local plain = string.gsub(word, "%p", "%%%0")
				text = string.gsub(text, "%f[%w_]" .. plain .. "%f[^%w_]", "(hidden)")
			end
		end
		return text
	end
end
--PURE>>
do
	local TeleportService = game:GetService("TeleportService") :: any
	local GuiService = game:GetService("GuiService") :: any
	local GAME: any = Ctx.GAME
	local SLUG = tostring(GAME.slug)
	local api: any = Ctx -- fields that other parts may or may not set
	local rules = Logic.SERVER
	local most = #rules.waits -- rejoins an hour
	local genv: any = (getgenv and getgenv()) or _G
	local loadedAt = os.clock()

	-- an executor function by any of its names, looked up when it is needed
	local function tool(...): any
		for _, name in { ... } do
			local ok, f = pcall(function()
				return genv[name]
			end)
			if ok and type(f) == "function" then
				return f
			end
		end
		return nil
	end
	-- the game's own functions can leave this thread without the right to touch Roblox's windows (seen live)
	local function rights()
		local set = setthreadidentity or tool("setthreadidentity", "setidentity")
		if set then
			pcall(set, 8)
		end
	end
	local function say(text, kind: string?)
		local hub = api.Hub
		if hub and hub.notify then
			pcall(hub.notify, text, kind or "info")
		end
	end
	local function readTable(file): any
		local ok, t = pcall(function()
			return isfile and isfile(file) and HttpService:JSONDecode(readfile(file)) or nil
		end)
		return ok and type(t) == "table" and t or {}
	end
	local function writeTable(file, t)
		pcall(function()
			if writefile then
				writefile(file, HttpService:JSONEncode(t))
			end
		end)
	end
	-- One web request in its own thread, given up after `seconds`: nothing here may hold up the farm. nil = no answer.
	-- The error text is dropped on purpose, it can contain the address
	local function fetch(o, seconds): any
		local done, res = false, nil :: any
		task.spawn(function()
			local ok, r = pcall(function(): any
				local send = request or http_request or tool("request", "http_request") or (syn and syn.request)
				if send then
					return send(o)
				elseif o.Method == "GET" then
					return { StatusCode = 200, Body = (game :: any):HttpGet(o.Url) }
				end
				return nil
			end)
			res = ok and type(r) == "table" and r or nil
			done = true
		end)
		Ctx.waitFor(function()
			return done or not Farm.alive
		end, seconds, 0.1)
		return res
	end
	local function decode(body): any
		local ok, t = pcall(function()
			return HttpService:JSONDecode(body)
		end)
		return ok and type(t) == "table" and t or nil
	end
	local function private()
		return { LocalPlayer.Name, LocalPlayer.DisplayName or "", LocalPlayer.UserId, game.JobId } :: { any }
	end
	local function privateServer()
		local ok, id = pcall(function()
			return (game :: any).PrivateServerId
		end)
		return ok and type(id) == "string" and id ~= ""
	end
	local function playersHere()
		return #Players:GetPlayers()
	end

	-- teleports ------------------------------------------------------------------------------
	local move: any = { busy = false, startedAt = nil, failed = false }
	pcall(function()
		Ctx.bind(TeleportService.TeleportInitFailed, function(player)
			if player == nil or player == LocalPlayer then
				move.failed, move.startedAt = true, nil
			end
		end)
	end)
	pcall(function()
		Ctx.bind((LocalPlayer :: any).OnTeleport, function(state)
			if state == Enum.TeleportState.Failed then
				move.failed, move.startedAt = true, nil
			else -- ours or one of the game's own
				move.startedAt = os.clock()
			end
		end)
	end)
	local function onTheWay()
		return move.startedAt ~= nil and os.clock() - move.startedAt < 40
	end
	-- The script comes along to the next server the same way as after the game's own reconnects: the autostart file (live/boot_head.luau) queues itself
	-- once per server. When this copy was started by hand, the same line is queued here. Two of them do no harm, that file runs once per server.
	local AUTOSTART = SLUG .. "_autostart.luau"
	local queued = false
	local function comeAlong() -- true when the script will be there on the next server
		local boot = genv.ScriptFarmBoot
		if queued or (type(boot) == "table" and boot.slug == SLUG and (boot.game == game or (game.JobId ~= "" and boot.job == game.JobId))) then
			return true
		end
		queued = pcall(function()
			local queueNext = queue_on_teleport or queueonteleport or tool("queue_on_teleport", "queueonteleport") or (syn and syn.queue_on_teleport)
			assert(queueNext and isfile(AUTOSTART))
			queueNext(('pcall(function() assert(loadstring(readfile("%s")))("teleport queue") end)'):format(AUTOSTART))
		end)
		return queued
	end
	-- one try; false when Roblox refused it. Success ends this script together with the server
	local function travel(fn)
		move.failed, move.startedAt = false, nil
		if not pcall(fn) then
			return false
		end
		Ctx.waitFor(function()
			return move.failed or not Farm.alive
		end, 25, 0.1)
		return not move.failed
	end
	local function anyServer()
		return travel(function()
			TeleportService:Teleport(game.PlaceId, LocalPlayer)
		end)
	end
	local function oneServer(id)
		return travel(function()
			TeleportService:TeleportToPlaceInstance(game.PlaceId, id, LocalPlayer)
		end)
	end
	local function closeError() -- the "teleport failed" window of a try that is followed by another one
		rights()
		pcall(function()
			GuiService:ClearError()
		end)
	end
	-- runs one of the buttons: a single teleport at a time. fn returns a text when the player stays here
	local function leave(fn): (string?, string?)
		if move.busy or onTheWay() then
			return "Already on the way", "info"
		end
		move.busy = true
		Ctx.saveSettings()
		local ok, text = pcall(fn)
		move.busy = false
		if not ok then
			return "That did not work, try again", "bad"
		end
		return text, "bad"
	end
	local function announce(text)
		local again = comeAlong()
		say(text .. (again and "" or ". Start the script again there"), again and "info" or "warn")
	end
	local FULL = "Roblox refused the teleport. Try again in a minute"

	local function serverList(): any -- the public servers of this place, the emptiest first, or nil
		local r = fetch({
			Url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100"):format(game.PlaceId),
			Method = "GET",
		}, 15)
		local t = r and type(r.Body) == "string" and decode(r.Body)
		return t and type(t.data) == "table" and t.data or nil
	end
	local function tryServers(list)
		for i = 1, math.min(#list, 3) do -- a server can fill up or close between the list and the teleport
			if i > 1 then
				closeError()
			end
			if oneServer(list[i].id) then
				return true
			end
		end
		return false
	end

	local function rejoin(): string?
		if privateServer() then
			return "Private server: join it again from the game's page"
		end
		announce("Joining this server again")
		if playersHere() > 1 then -- alone, the server closes as soon as we leave
			if oneServer(game.JobId) then
				return nil
			end
			closeError()
		end
		return not anyServer() and FULL or nil
	end
	local function change(): string?
		announce("Looking for another server")
		local list = Logic.pickServers(serverList(), game.JobId, playersHere(), "other", math.random)
		if #list > 0 then
			if tryServers(list) then
				return nil
			end
			closeError()
		end
		return not anyServer() and FULL or nil
	end
	local function smallest(): string?
		say("Looking for the smallest server")
		local all = serverList()
		if not all then
			return "The server list did not load. Try again in a minute"
		end
		local list = Logic.pickServers(all, game.JobId, playersHere(), "small", math.random)
		if #list == 0 then
			return "No emptier server found, you stay here"
		end
		announce(("Joining a server with %d player%s"):format(list[1].playing, list[1].playing == 1 and "" or "s"))
		return not tryServers(list) and FULL or nil
	end
	local function copy(text, done): (string, string)
		local put = setclipboard or toclipboard or tool("setclipboard", "toclipboard")
		if put and pcall(put, text) then
			return done, "good"
		end
		return "This executor cannot copy text", "bad"
	end

	-- join again after a lost connection ---------------------------------------------------------
	local REJOINS = SLUG .. "_rejoins.json" -- survives the change of the server
	local saved = readTable(REJOINS)
	local times, kicks = Logic.lastHour(saved.times, os.time()), Logic.lastHour(saved.kicks, os.time())
	local function keepTimes()
		writeTable(REJOINS, { times = times, kicks = kicks })
	end
	if #times > 0 and os.time() - times[#times] < 180 then
		Ctx.log("joined again after a lost connection")
	end
	local drop: any = { kind = nil, running = false, watching = false }
	local hookProblem: any = nil -- the Discord part below fills it
	local function errorCode(): number?
		rights()
		local ok, code = pcall(function()
			local c = GuiService:GetErrorCode()
			return type(c) == "number" and c or c.Value
		end)
		return ok and type(code) == "number" and code or nil
	end
	local function linked()
		local ok, there = pcall(function()
			return (game:GetService("NetworkClient") :: any):FindFirstChild("ClientReplicator") ~= nil
		end)
		return not ok or there == true
	end
	local function nextWait()
		times = Logic.lastHour(times, os.time())
		return rules.waits[#times + 1]
	end
	local function comeBack()
		if drop.running then
			return
		end
		drop.running = true
		local told = false
		while Farm.alive and CFG.RejoinKick do
			local wait = nextWait()
			if not wait and not told then
				told = true
				Ctx.log(("joined again %d times within an hour: waiting"):format(most))
			end
			local t0 = os.clock()
			repeat
				task.wait(0.25)
			until os.clock() - t0 >= (wait or 10) or not Farm.alive or not CFG.RejoinKick
			if not Farm.alive or not CFG.RejoinKick then
				break
			end
			if not wait or onTheWay() or move.busy then
				continue -- on the way: the game reconnects by itself after some losses, a second teleport would only break that one
			end
			told = false
			table.insert(times, os.time())
			keepTimes()
			comeAlong()
			Ctx.log(("joining again, %d of %d this hour"):format(#times, most))
			move.busy = true
			anyServer()
			move.busy = false
		end
		drop.running = false
	end
	local function look()
		if drop.kind or onTheWay() or not Farm.alive then
			return
		end
		local code = errorCode()
		kicks = Logic.lastHour(kicks, os.time())
		local kind = Logic.dropKind(code, linked(), #kicks)
		if not kind then
			return
		end
		drop.kind = kind
		if code == 267 then
			table.insert(kicks, os.time())
			keepTimes()
		end
		local wait = kind == "kick" and CFG.RejoinKick and nextWait()
		Ctx.log("lost the connection to the server" .. (code and (" (code %d)"):format(code) or "") .. (kind == "stay" and ", not joining again for this reason" or ""))
		local soon = wait and ("Joining again in %d seconds"):format(wait) or nil
		if hookProblem then
			hookProblem("The connection to the server was lost", soon)
		end
		if soon then
			say("Disconnected. " .. soon, "warn")
		end
		if kind == "kick" and CFG.RejoinKick then
			task.spawn(comeBack)
		end
	end
	local function watch() -- only once something needs it
		if drop.watching then
			return
		end
		drop.watching = true
		rights()
		pcall(function()
			Ctx.bind(GuiService.ErrorMessageChanged, function()
				task.delay(0.2, look)
			end)
		end)
		pcall(function()
			local gui = (game:GetService("CoreGui") :: any):FindFirstChild("RobloxPromptGui")
			local overlay = gui and gui:FindFirstChild("promptOverlay")
			if overlay then
				Ctx.bind(overlay.ChildAdded, function(child)
					if child.Name == "ErrorPrompt" then
						task.delay(0.2, look)
					end
				end)
			end
		end)
		task.spawn(function() -- in case neither of them can be heard here
			while Farm.alive do
				task.wait(2)
				if not linked() then
					look()
				end
				if drop.kind == "kick" and CFG.RejoinKick and not drop.running then -- switched on after the connection was lost
					task.spawn(comeBack)
				end
			end
		end)
	end

	-- Discord ----------------------------------------------------------------------------------
	-- The address lives in its own file. CFG.WebhookUrl only ever holds the mask, so settings, profiles, status and report cannot show it
	local HOOK = SLUG .. "_webhook.json"
	local hook: any = { address = "", queue = {}, freeAt = 0, sent = 0, sentAt = 0, tries = 0, dead = false, reported = nil }
	do
		local t = readTable(HOOK)
		local what, address = Logic.hookInput(t.address or "")
		if what == "set" then
			hook.address = address
		end
		hook.reported = tonumber(t.reported)
	end
	local function keepHook()
		writeTable(HOOK, { address = hook.address, reported = hook.reported })
	end
	local function shown()
		return hook.address ~= "" and Logic.HOOK_MASK or ""
	end
	-- the game's numbers
	local function marks(): { any }
		return type(api.REPORT) == "table" and api.REPORT.marks or {}
	end
	local function runMark(): any
		for _, m in marks() do
			if m.run then
				return m
			end
		end
		return nil
	end
	local function value(m): any -- a number (cut to the step of the mark) or { [name] = number }
		local ok, v = pcall(function()
			if m.get then
				return m.get()
			end
			return Ctx.val(m.path)
		end)
		if not ok then
			return nil
		elseif type(v) == "table" then
			local out = {}
			for name, x in v do
				out[tostring(name)] = x == true and 1 or tonumber(x) or 0
			end
			return out
		end
		v = type(v) == "boolean" and (v and 1 or 0) or tonumber(v)
		local step = m.step or 1
		return v and v == v and math.floor(v / step + 1e-9) * step or nil
	end
	local function snapshot()
		local facts, more = {}, 0
		local first = runMark()
		if first then
			table.insert(facts, Logic.capital(first.name) .. " " .. tostring(value(first) or 0))
		end
		for _, m in marks() do
			local v = not m.run and not m.record and more < 3 and value(m)
			if type(v) == "number" then
				more += 1
				table.insert(facts, Logic.capital(m.name) .. " " .. tostring(v))
			end
		end
		local money = type(api.REPORT) == "table" and api.REPORT.money and api.REPORT.money[1] or api.MONEY
		if money then
			table.insert(facts, ("%s %s"):format(tostring(money.name or money.label or "Money"), Logic.fmtLg(Ctx.lg(money.path))))
		end
		local ok, goal = pcall(function()
			return (api.goalText or api.goal)()
		end)
		return {
			name = tostring(GAME.name) .. " farm",
			facts = table.concat(facts, ", "),
			goal = ok and type(goal) == "string" and goal or nil,
			running = Farm.running and Logic.clock(os.clock() - Farm.started) or nil,
		}
	end
	local function push(kind, text, more: string?): any
		if hook.address == "" or hook.dead then
			return nil
		end
		local event = { kind = kind, text = text, more = more }
		table.insert(hook.queue, event)
		if #hook.queue > rules.queue then
			table.remove(hook.queue, 1)
		end
		return event
	end
	local REST = { 10, 60, 300 }
	local SENT = "Sent, look into your Discord channel"
	local function sendNext()
		local address, events = hook.address, {} :: { any }
		while hook.queue[1] and #events < 8 do -- what came up while waiting goes out as one message
			table.insert(events, table.remove(hook.queue, 1))
		end
		local function result(text)
			for _, e in events do
				e.result = text
			end
		end
		local function again(seconds)
			for i = #events, 1, -1 do
				table.insert(hook.queue, 1, events[i])
			end
			hook.freeAt = os.clock() + seconds
		end
		local body = Logic.hookBody(events, snapshot())
		body.embeds[1].description = Logic.cleanText(body.embeds[1].description, private())
		local r = fetch({
			Url = Logic.hookTarget(address),
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = HttpService:JSONEncode(body),
		}, 20)
		hook.freeAt = os.clock() + rules.gap
		if address ~= hook.address then -- changed while this one was under way
			result("The address was changed")
			return
		end
		local code = r and tonumber(r.StatusCode) or 0
		if code >= 200 and code < 300 then
			hook.sent += 1
			hook.sentAt, hook.tries = os.clock(), 0
			result(SENT)
		elseif code == 429 then
			local wait = Logic.retryAfter(decode(r.Body), r.Headers)
			result(("Discord wants a pause of %s, then it is sent"):format(Logic.clock(math.ceil(wait))))
			again(math.max(wait + 0.5, rules.gap))
		elseif code == 401 or code == 403 or code == 404 then
			hook.dead = true
			table.clear(hook.queue)
			Ctx.log("Discord does not know the webhook address: no more messages")
			say("Discord does not know this webhook address", "bad")
			result("Discord does not know this webhook address")
		elseif code >= 400 and code < 500 then
			result("Discord did not accept the message")
		else
			hook.tries += 1
			local rest = REST[hook.tries]
			if rest then
				result("No answer from Discord, trying again")
				again(rest)
			else -- old news is worth little: drop it and start fresh with the next one
				hook.tries = 0
				result("No answer from Discord")
			end
		end
	end
	task.spawn(function()
		while Farm.alive do
			task.wait(0.5)
			if #hook.queue > 0 and hook.address ~= "" and os.clock() >= hook.freeAt then
				if not pcall(sendNext) then -- never the error text: it could carry the address
					hook.freeAt = os.clock() + 60
				end
			end
		end
	end)

	-- the field: whatever is typed is checked, stored in the own file and replaced by the mask at once
	local function typed(text)
		local what, address = Logic.hookInput(text)
		if what == "set" then
			if address ~= hook.address then
				hook.address, hook.dead, hook.tries, hook.freeAt = address, false, 0, math.min(hook.freeAt, os.clock() + rules.gap)
				table.clear(hook.queue)
				keepHook()
			end
			watch()
			say("Webhook saved. Press Send a test to check it", "good")
		elseif what == "clear" then
			if hook.address ~= "" then
				hook.address, hook.dead = "", false
				table.clear(hook.queue)
				keepHook()
				say("Webhook removed, nothing is sent any more")
			end
		elseif what == "bad" then
			say("That is not a Discord webhook address", "bad")
		end
		CFG.WebhookUrl = shown()
	end

	local lastProblem = {}
	local function kindOf(text) -- the same problem with another number is the same problem
		return (string.gsub(text, "[%d%.]+", "#"))
	end
	local function problem(text, more: string?)
		local key = kindOf(text)
		if CFG.DiscordProblems and os.clock() - (lastProblem[key] or -math.huge) >= 1800 and push("problem", text, more) then
			lastProblem[key] = os.clock()
		end
	end
	hookProblem = problem
	local EVERY = { ["30 min"] = 1800, ["1 h"] = 3600, ["3 h"] = 10800 }
	local best: any = {}
	local since: any = nil -- the big reset's number at the last report
	local freeAt = os.clock() -- when the farm was last seen between two jobs
	local WISH = { run = "DiscordRuns", step = "DiscordSteps", record = "DiscordRecords" }
	local function news()
		local now, busy = {}, Ctx.inRun()
		for _, m in marks() do
			if not (m.record and busy) then -- during a run every further room would be a new record
				now[m.name] = value(m)
			end
		end
		for _, m in marks() do
			if m.best and best[m.name] == nil then
				best[m.name] = value({ path = m.best, get = type(m.best) == "function" and m.best or nil, step = m.step })
			end
		end
		for _, e in Logic.serverNews(best, now, marks()) do
			if CFG[WISH[e.kind]] then
				push(e.kind, e.text)
			end
		end
	end
	local firstSeen = {}
	local function problems()
		local why = not Farm.running and string.match(tostring(Farm.phase), "^stopped: (.+)$")
		if why then
			problem("The farm stopped", Logic.capital(why))
		end
		if #Ctx.off > 0 then
			problem(#Ctx.off == 1 and "One part of the farm could not start" or #Ctx.off .. " parts of the farm could not start", "Maybe the game was updated")
		end
		if not Farm.running or not Ctx.busy then
			freeAt = os.clock()
		elseif os.clock() - freeAt > 900 then -- 99_main stops the key taps then, and a game that moves idle players brings a fresh start
			problem("The farm has been stuck for 15 minutes", "It starts fresh when the game reconnects")
		end
		-- what 90_report found, once it lasted a minute: a single refusal is not worth a message
		local seen = {}
		for _, text in api.problems and Farm.running and api.problems() or {} do
			local key = kindOf(text)
			seen[key] = firstSeen[key] or os.clock()
			if os.clock() - seen[key] >= 60 and not string.find(text, "has been busy for", 1, true) then
				problem(string.sub(Logic.capital(text), 1, 200))
			end
		end
		firstSeen = seen
	end
	local function report()
		local every = EVERY[CFG.DiscordReport]
		if not every or not Farm.running then
			return
		end
		local now, m = os.time(), runMark()
		local run = m and value(m) or 0
		if not hook.reported or hook.reported > now then
			hook.reported, since = now, run
			keepHook()
		elseif now - hook.reported >= every and os.clock() - loadedAt > 60 then
			local n = since and run - since or 0
			push("report", "Report", m and n > 0 and ("%s +%d since the last report"):format(Logic.capital(m.name), n) or nil)
			hook.reported, since = now, run
			keepHook()
		end
	end
	task.spawn(function()
		while Farm.alive do
			if CFG.WebhookUrl ~= nil and CFG.WebhookUrl ~= shown() then -- changed past Ctx.set
				typed(CFG.WebhookUrl)
			end
			Ctx.try("server news", news) -- also without an address: news from before it was typed is not sent later
			if hook.address ~= "" and not hook.dead then
				Ctx.try("server problems", problems)
				Ctx.try("server report", report)
			end
			task.wait(2)
		end
	end)
	local function test(): (string, string)
		if hook.address == "" then
			return "Type your webhook address first", "bad"
		end
		hook.dead = false
		local event = push("test", "Test message: the connection works")
		Ctx.waitFor(function()
			return event.result ~= nil or not Farm.alive
		end, 30, 0.1)
		local text = event.result or "It waits for its turn and is sent soon"
		return text, text == SENT and "good" or "bad"
	end
	local function hookState()
		if hook.address == "" then
			return "No address yet"
		elseif hook.dead then
			return "Discord does not know this address"
		elseif #hook.queue > 0 and hook.freeAt - os.clock() > rules.gap then
			return "Next message in " .. Logic.clock(math.ceil(hook.freeAt - os.clock()))
		elseif hook.sent == 0 then
			return "Ready"
		end
		return ("%d sent, last %s ago"):format(hook.sent, Logic.clock(os.clock() - hook.sentAt))
	end

	-- status text for asking somebody for help: without names, ids and addresses -------------------
	local function statusText()
		local text = nil
		if api.statusText then
			text = string.gsub(api.statusText(), "\n== end$", "")
		else
			local out = {
				("%s autofarm v%s, %s"):format(tostring(GAME.name), tostring(Ctx.VERSION), tostring(os.date("%Y-%m-%d %H:%M"))),
				(Farm.running and "Running for " .. Logic.clock(os.clock() - Farm.started) or "Not running") .. ": " .. tostring(Farm.phase),
			}
			for _, r in Ctx.rows do
				local ok, v = pcall(r.fn)
				table.insert(out, r.label .. ": " .. (ok and tostring(v) or "error"))
			end
			table.insert(out, "Errors: " .. Ctx.stats.errors)
			table.insert(out, "")
			for i = math.max(1, #Ctx.LOG - 14), #Ctx.LOG do
				table.insert(out, Ctx.LOG[i])
			end
			text = table.concat(out, "\n")
		end
		return Logic.cleanText(text, private())
	end

	-- the tab ----------------------------------------------------------------------------------
	local function option(section, o)
		o.tab, o.section = "Server", section
		return Ctx.option(o)
	end
	option("Server", { kind = "info", title = "Players", fn = function()
		local room = tonumber((Players :: any).MaxPlayers)
		return playersHere() .. (room and " of " .. room or "")
	end })
	option("Server", { kind = "info", title = "Time here", fn = function()
		local t = tonumber((Workspace :: any).DistributedGameTime) -- on a client: seconds since it joined
		return Logic.clock(t and t > 0 and t or os.clock() - loadedAt)
	end })
	option("Server", { kind = "info", title = "Ping", fn = function()
		local ok, ms = pcall(function(): any
			return (game:GetService("Stats") :: any).Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		if not ok or type(ms) ~= "number" then
			ok, ms = pcall(function(): any
				return (LocalPlayer :: any):GetNetworkPing() * 1000
			end)
		end
		return ok and type(ms) == "number" and ("%d ms"):format(math.floor(ms + 0.5)) or "-"
	end })
	option("Server", { kind = "button", title = "Rejoin", hint = "Leaves and joins this server again", fn = function()
		return leave(rejoin)
	end })
	option("Server", { kind = "button", title = "Change server", verb = "Change", hint = "Joins another public server", fn = function()
		return leave(change)
	end })
	option("Server", { kind = "button", title = "Smallest server", verb = "Join", hint = "Joins the emptiest public server", fn = function()
		return leave(smallest)
	end })
	option("Server", { kind = "button", title = "Copy server link", hint = "A friend who opens it joins you here", fn = function()
		if privateServer() then
			return "This is a private server, a link would not work", "bad"
		end
		return copy(("https://www.roblox.com/games/start?placeId=%d&gameInstanceId=%s"):format(game.PlaceId, game.JobId), "Server link copied")
	end })

	option("Stay online", {
		kind = "toggle", key = "RejoinKick", default = false, title = "Rejoin when disconnected",
		hint = ("After %d s, then slower, at most %d times an hour"):format(rules.waits[1], most),
		changed = function(on)
			if not on then
				return
			end
			watch()
			if not comeAlong() then
				say("After a rejoin you have to start the script yourself", "warn")
			elseif not CFG.AutoStart then
				local name = "Start by itself"
				for _, o in Ctx.options do
					name = o.key == "AutoStart" and o.title or name
				end
				say(("The farm only starts there with \"%s\" on"):format(name), "warn")
			end
		end,
	})
	option("Stay online", { kind = "info", title = "Last hour", fn = function()
		return ("%d of %d rejoins"):format(#Logic.lastHour(times, os.time()), most)
	end })

	option("Discord", { kind = "info", title = "Status", fn = hookState })
	CFG.WebhookUrl = shown() -- the own file decides, not what a settings file says
	option("Discord", {
		kind = "text", key = "WebhookUrl", default = "", title = "Webhook address", private = true, placeholder = "Discord webhook address",
		hint = "Paste your own. Empty: nothing is sent", changed = typed,
	})
	option("Discord", { kind = "toggle", key = "DiscordRuns", default = true, title = "Resets", hint = "Message for every new one" })
	option("Discord", { kind = "toggle", key = "DiscordSteps", default = true, title = "Milestones", hint = "Message for each new best one" })
	option("Discord", { kind = "toggle", key = "DiscordRecords", default = true, title = "Records", hint = "Message for a new record, after the run" })
	option("Discord", { kind = "toggle", key = "DiscordProblems", default = true, title = "Problems", hint = "Message on a stop or a lost connection" })
	option("Discord", {
		kind = "choice", key = "DiscordReport", default = "Off", title = "Report every", values = { "Off", "30 min", "1 h", "3 h" },
		hint = "Progress, money and goal",
		changed = function()
			hook.reported = nil -- the time counts from now
		end,
	})
	option("Discord", { kind = "button", title = "Send a test", hint = "Sends one message to your channel now", fn = test })

	option("More", { kind = "button", title = "Copy status text", hint = "For asking for help. Your name is not in it", fn = function()
		return copy(statusText(), "Status text copied")
	end })
	option("More", {
		kind = "button", title = "Unload the script", hint = "Stops the farm and removes this panel", confirm = true, style = "danger",
		fn = function()
			CFG.StoppedAt = os.time() -- like STOP: after a change of the server it must not start again right away
			Ctx.saveSettings()
			Farm.stop()
		end,
	})

	if CFG.RejoinKick or hook.address ~= "" then
		watch()
	end
end
