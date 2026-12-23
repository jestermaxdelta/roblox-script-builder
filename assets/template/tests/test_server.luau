-- 93_server: teleport buttons, rejoin after a lost connection, Discord messages, status text, unload
local T = require("../testlib").toy()
local serde = require("@lune/serde")
local G, check = T.G, T.check
local URL = "https://discord.com/api/webhooks/123456789012345678/AbC_def-GhIjKlMnOpQrStUvWxYz0123456789" -- made up
local SECRET, MASK = "AbC_def%-GhIjKl", "discord.com/********"
local BOOT = 'pcall(function() assert(loadstring(readfile("' .. T.GAME.slug .. '_autostart.luau")))("teleport queue") end)'
local HOOK, REJOINS, SETTINGS = T.GAME.slug .. "_webhook.json", T.GAME.slug .. "_rejoins.json", T.GAME.slug .. "_settings.json"
local BASE = 1797941806 -- os.time at the start of a world

-- stand-ins for Roblox's teleports, error window and web, in front of the script. F = what they saw and how they answer
local PRE = [==[
local F = { joins = {}, posts = {}, gets = {}, queued = {}, clip = nil, said = {}, code = 0, linked = true, mode = "go", cleared = 0 }
getgenv().FAKE = F
do
	local function signal()
		local s = { fns = {} }
		function s.Connect(_, fn) local c = {} function c.Disconnect() s.fns[c] = nil end s.fns[c] = fn return c end
		function s.Fire(_, ...) for _, fn in table.clone(s.fns) do fn(...) end end
		return s
	end
	local real = game
	local me = real:GetService("Players").LocalPlayer
	me._p.OnTeleport, me._p.DisplayName, me._p.UserId = signal(), "Test Name", 987654321
	real:GetService("Players")._p.MaxPlayers = 12
	F.players = { me, me, me, me, me }
	real:GetService("Players")._p.GetPlayers = function() return F.players end
	F.failed, F.message, F.prompt = signal(), signal(), signal()
	F.me = me
	local function join(place, id)
		table.insert(F.joins, { place = place, id = id, at = os.clock() })
		if F.mode == "throw" then error("no") end
		if F.mode == "refuse" or (type(F.mode) == "number" and #F.joins <= F.mode) then
			task.delay(1, function() F.code = 772 F.failed:Fire(me) end)
		else
			me.OnTeleport:Fire(Enum.TeleportState.Started)
		end
	end
	local S = {
		TeleportService = { TeleportInitFailed = F.failed, Teleport = function(_, p, who) assert(who == me) join(p, nil) end,
			TeleportToPlaceInstance = function(_, p, id, who) assert(who == me) join(p, id) end },
		GuiService = { ErrorMessageChanged = F.message, GetErrorCode = function() return { Value = F.code } end, ClearError = function() F.cleared += 1 F.code = 0 end },
		NetworkClient = { FindFirstChild = function(_, n) return n == "ClientReplicator" and F.linked and {} or nil end },
		CoreGui = { FindFirstChild = function() return { FindFirstChild = function() return { ChildAdded = F.prompt } end } end },
		Stats = { Network = { ServerStatsItem = { ["Data Ping"] = { GetValue = function() return 48.6 end } } } },
	}
	F.stub = setmetatable({ JobId = "job-here-1", PrivateServerId = "", GetService = function(_, n) return S[n] or real:GetService(n) end,
		HttpGet = function(_, url) table.insert(F.gets, url) return F.servers end }, { __index = real })
	getgenv().setclipboard = function(t) F.clip = t end
	getgenv().queue_on_teleport = function(t) table.insert(F.queued, t) end
	getgenv().request = function(o)
		if o.Method == "GET" then table.insert(F.gets, o.Url) return { StatusCode = F.servers and 200 or 429, Body = F.servers or "" } end
		table.insert(F.posts, { url = o.Url, body = o.Body, at = os.clock() })
		if F.hang then task.wait(1e6) end
		local a = F.answer and F.answer(#F.posts) or { StatusCode = 204, Body = "" }
		if a == "throw" then error("cannot reach " .. o.Url) end
		return a
	end
end
local game = F.stub
]==]
local extra = {} -- what the marks "zone" and "room" see
local function world(files, set, parts)
	extra = { zone = {}, room = {} }
	local w = T.world({ name = "server", parts = parts or { "93_server.luau" }, files = files, set = set, prefix = PRE, env = { setclipboard = false } })
	w.F = w.genv.FAKE
	w.Ctx.Hub = { notify = function(text, kind) table.insert(w.F.said, { text = text, kind = kind }) end }
	w.Ctx.REPORT = {
		money = { { name = "Cash", path = { "stats", "cash" } } },
		marks = {
			{ name = "rebirth", path = { "stats", "rebirths" }, run = true },
			{ name = "level", path = { "upgrades", "Speed" }, best = { "upgrades", "Value" } }, -- the bench has no "highest ever", another value plays it
			{ name = "zone", get = function() return extra.zone end },
			{ name = "room", get = function() return extra.room end, record = true },
		},
	}
	return w
end
local function find(w, title)
	for _, o in w.Ctx.options do if o.title == title and o.tab == "Server" then return o end end
	error("no option " .. title)
end
-- presses a button as the panel does: in its own thread, the answer is shown in the colour it comes with
local function press(w, title, seconds)
	local got = { done = false, text = nil :: any, kind = nil :: any }
	w.run(function() got.text, got.kind = find(w, title).fn() got.done = true end)
	w.step(seconds or 0.1)
	return got
end
local function is(p, part, kind) return p.done and p.text ~= nil and string.find(p.text, part, 1, true) ~= nil and p.kind == kind end
local function info(w, title) return find(w, title).fn() end
local function heard(w, part, kind)
	for _, s in w.F.said do if string.find(s.text, part, 1, true) and (not kind or s.kind == kind) then return true end end
	return false
end
local function said(w) local o = {} for _, s in w.F.said do table.insert(o, tostring(s.kind) .. ":" .. s.text) end return table.concat(o, " | ") end
local function text(post) return post and serde.decode("json", post.body).embeds[1].description or "no message" end
local function kick(w, code) w.F.code, w.F.linked = code or 277, false w.F.message:Fire("Disconnected") end
local function setting(t) return { [SETTINGS] = serde.encode("json", t) } end
local function hookFile() return { [HOOK] = serde.encode("json", { address = URL }) } end
local function log(w) return table.concat(w.Ctx.LOG, "\n") end

do -- pure code
	local w = world()
	local L = w.Logic
	check("lost: join again", L.dropKind(277, true) == "kick" and L.dropKind(288, false) == "kick" and L.dropKind(1025, false) == "kick")
	check("lost: thrown out by the game once, then stay out", L.dropKind(267, false, 0) == "kick" and L.dropKind(267, false, 1) == "stay" and L.dropKind(277, false, 1) == "kick")
	check("lost: other device, own leave, odd client, screen time", L.dropKind(273, false) == "stay" and L.dropKind(268, false) == "stay" and L.dropKind(264, false) == "stay" and L.dropKind(285, false) == "stay" and L.dropKind(307, false) == "stay")
	check("a failed teleport is no lost connection", L.dropKind(772, true) == nil and L.dropKind(0, true) == nil and L.dropKind(nil, true) == nil)
	check("gone without a code", L.dropKind(0, false) == "kick" and L.dropKind(nil, false) == "kick" and L.dropKind(772, false) == "kick")
	local t = L.lastHour({ 5000, 100, "4000", 9999, "x" }, 5400)
	check("times of the last hour", #t == 2 and t[1] == 4000 and t[2] == 5000, table.concat(t, ","))
	check("times: no file yet", #L.lastHour(nil, 5400) == 0)
	-- servers
	local list = { { id = "a", playing = 5, maxPlayers = 12 }, { id = "b", playing = 1, maxPlayers = 12 }, { id = "me", playing = 1, maxPlayers = 12 }, { id = "full", playing = 12, maxPlayers = 12 },
		{ id = "dead", maxPlayers = 12 }, { id = "c", playing = 3, maxPlayers = 12 }, "junk", { playing = 2, maxPlayers = 12 } } :: { any }
	local s = L.pickServers(list, "me", 5, "small", math.random)
	check("smallest first", #s == 2 and s[1].id == "b" and s[2].id == "c", #s)
	check("no gain, no move", #L.pickServers(list, "me", 2, "small", math.random) == 0)
	check("other servers with room", #L.pickServers(list, "me", 5, "other", function(k) return k end) == 3)
	check("junk list", #L.pickServers(nil, "me", 5, "other", math.random) == 0)
	-- the address
	local function input(x, want, address) local a, b = L.hookInput(x) return a == want and (address == nil or b == address) end
	check("address ok", input(URL, "set", URL) and input("  " .. URL .. "\n", "set", URL) and input("https://discordapp.com/api/webhooks/1/a", "set"))
	check("typed behind the mask", input(MASK .. URL, "set", URL) and input(URL .. MASK, "set", URL) and L.HOOK_MASK == MASK)
	check("mask and empty", input(MASK, "keep") and input("", "clear") and input("   ", "clear"))
	for _, x in { "http://discord.com/api/webhooks/1/a", "https://discord.com.evil.net/api/webhooks/1/a", "https://evil.net/https://discord.com/api/webhooks/1/a", "https://discord.com/api/webhooks/",
		"https://discord.com/api/webhooks/1/a?x=1", "https://discord.com/api/webhooks/1/../../x", "https://canary.discord.com/api/webhooks/1/a", "hello", MASK .. "x", "https://discord.com/api/webhooks/1/a b" } do
		check("refused " .. x, input(x, "bad"))
	end
	check("target", L.hookTarget(URL) == (string.gsub(URL, "/api/", "/api/v10/", 1)))
	check("retry after", L.retryAfter({ retry_after = 2.5 }) == 2.5 and L.retryAfter(nil, { ["Retry-After"] = "7" }) == 7 and L.retryAfter(nil, nil) == 30 and L.retryAfter({ retry_after = 1e9 }) == 3600)
	-- news
	local M = { { name = "rebirth", run = true }, { name = "tier" }, { name = "zone" }, { name = "room", record = true }, { name = "wave", record = true, say = function(v) return "Wave " .. v .. "!" end } }
	local best = { rebirth = 2, tier = 7, zone = { Ice = 1 }, room = { Crypt = 4 } }
	local function news(x) local r = {} for _, e in L.serverNews(best, x, M) do table.insert(r, e.kind .. ":" .. e.text) end return table.concat(r, ", ") end
	local got = news({ rebirth = 3, tier = 0, zone = { Ice = 0, Fire = 0 } })
	check("news: the big reset", got == "run:Rebirth 3 reached", got)
	got = news({ rebirth = 3, tier = 7, zone = { Ice = 1, Fire = 1 }, room = { Crypt = 4 }, wave = 10 })
	check("news: getting levels back is none, a first value is none", got == "step:Zone: Fire", got)
	got = news({ rebirth = 3, tier = 8, zone = {}, room = { Crypt = 6, New = 1 }, wave = 12 })
	check("news: best level and records", got == "step:Tier 8 reached, record:New record: Crypt 6, record:Wave 12!", got)
	check("news: said once", news({ rebirth = 3, tier = 8, zone = { Fire = 1 }, room = { Crypt = 6, New = 1 }, wave = 12 }) == "")
	-- the message
	local body = L.hookBody({ { kind = "step", text = "Tier 8 reached" }, { kind = "run", text = "Rebirth 4 reached", more = "after 2h" } }, { name = "Toy farm", facts = "Rebirth 4, Cash 5", goal = "Rebirth 5", running = "2h00m" })
	check("message", body.username == "Toy farm" and body.embeds[1].description == "**Tier 8 reached**\n**Rebirth 4 reached**\nafter 2h\n\nRebirth 4, Cash 5\nGoal: Rebirth 5\nRunning for 2h00m", body.embeds[1].description)
	check("message: colour of the most important one", body.embeds[1].color == 0xE8B84A)
	local c = L.cleanText("Tester Testers x " .. URL .. " id 987654321 job-here-1.", { "Tester", 987654321, "job-here-1", "", "ab" })
	check("clean text", c == "(hidden) Testers x (address) id (hidden) (hidden).", c)
	w.Farm.stop()
end
do -- every option is described properly and nothing happens by itself
	local w = world()
	local C = w.Ctx
	local cards, seen, last = {}, {}, nil
	for _, o in C.options do
		if o.tab ~= "Server" then continue end
		local name = tostring(o.title)
		local words = 0 for _ in string.gmatch(name, "%S+") do words += 1 end
		check("title " .. name, words >= 1 and words <= 4, words)
		check("hint of " .. name, o.hint == nil or #o.hint <= 60, o.hint and #o.hint)
		check("plain text " .. name, not string.find(name .. (o.hint or ""), "[\128-\255]"))
		check("kind of " .. name, ((o.kind == "button" or o.kind == "info") and type(o.fn) == "function" and o.key == nil) or (o.key ~= nil and o.default ~= nil))
		check("once " .. name, not seen[name]) seen[name] = true
		if o.section ~= last then check("one block " .. o.section, not cards[o.section]) cards[o.section] = true last = o.section end
	end
	check("four cards", cards.Server and cards["Stay online"] and cards.Discord and cards.More)
	check("rejoin is off", C.CFG.RejoinKick == false and find(w, "Rejoin when disconnected").default == false)
	check("no address, no reports", C.CFG.WebhookUrl == "" and C.CFG.DiscordReport == "Off")
	check("unload asks", find(w, "Unload the script").confirm == true)
	check("players", info(w, "Players") == "5 of 12", info(w, "Players"))
	check("ping", info(w, "Ping") == "49 ms", info(w, "Ping"))
	w.start() w.step(125)
	check("time here", info(w, "Time here") == "2m05s", info(w, "Time here"))
	w.workspace._p.DistributedGameTime = 3700
	check("time of the client", info(w, "Time here") == "1h01m", info(w, "Time here"))
	kick(w) w.step(120)
	check("nothing happens by itself", #w.F.joins == 0 and #w.F.posts == 0 and #w.F.gets == 0 and #w.F.queued == 0, #w.F.joins)
	check("no file without a reason", w.files[HOOK] == nil and w.files[REJOINS] == nil)
	w.Farm.stop()
end
do -- the buttons
	local w = world({ [T.GAME.slug .. "_autostart.luau"] = "x" })
	local F = w.F
	press(w, "Rejoin", 1)
	check("rejoin: same server", #F.joins == 1 and F.joins[1].id == "job-here-1" and F.joins[1].place == T.PLACE)
	check("the script comes along", #F.queued == 1 and F.queued[1] == BOOT, F.queued[1])
	check("rejoin says so", heard(w, "Joining this server again", "info"), said(w))
	local p = press(w, "Change server")
	check("one teleport at a time", is(p, "Already on the way", "info") and #F.joins == 1)
	w.step(60)
	table.clear(F.joins) F.players = { F.me }
	press(w, "Rejoin", 60)
	check("alone: any server", #F.joins == 1 and F.joins[1].id == nil)
	check("queued once", #F.queued == 1)
	table.clear(F.joins) F.players = { F.me, F.me, F.me } F.mode = 1
	press(w, "Rejoin", 60)
	check("server gone: any server", #F.joins == 2 and F.joins[1].id == "job-here-1" and F.joins[2].id == nil and F.cleared == 1)
	table.clear(F.joins) F.mode = "refuse"
	p = press(w, "Rejoin", 60)
	check("refused", is(p, "Roblox refused", "bad") and #F.joins == 2, p.text)
	-- smallest
	F.players = { F.me, F.me, F.me, F.me, F.me }
	table.clear(F.joins) table.clear(F.gets) F.mode = "go"
	p = press(w, "Smallest server", 60)
	check("no list", is(p, "server list did not load", "bad") and #F.joins == 0, p.text)
	F.servers = serde.encode("json", { data = { { id = "s3", playing = 3, maxPlayers = 12 }, { id = "s1", playing = 1, maxPlayers = 12 }, { id = "job-here-1", playing = 1, maxPlayers = 12 }, { id = "s9", playing = 9, maxPlayers = 12 } } })
	F.mode = 1 table.clear(F.gets)
	press(w, "Smallest server", 60)
	check("smallest, then the next", #F.joins == 2 and F.joins[1].id == "s1" and F.joins[2].id == "s3", #F.joins)
	check("asked the right list", F.gets[1] == "https://games.roblox.com/v1/games/" .. string.format("%d", T.PLACE) .. "/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100", F.gets[1])
	check("says how many", heard(w, "Joining a server with 1 player", "info"), said(w))
	table.clear(F.joins) F.mode = "go" F.players = { F.me, F.me }
	p = press(w, "Smallest server", 60)
	check("already small", #F.joins == 0 and is(p, "No emptier server found", "bad"), p.text)
	-- change
	press(w, "Change server", 60)
	check("change: a different server", #F.joins == 1 and F.joins[1].id ~= "job-here-1" and F.joins[1].id ~= nil)
	table.clear(F.joins) F.servers = nil
	press(w, "Change server", 60)
	check("change without a list", #F.joins == 1 and F.joins[1].id == nil)
	table.clear(F.joins) F.mode = "throw"
	p = press(w, "Change server", 60)
	check("teleport throws", p.done and #F.joins == 1)
	w.genv.request = nil F.mode = "go"
	F.servers = serde.encode("json", { data = { { id = "s1", playing = 1, maxPlayers = 12 } } })
	table.clear(F.joins) table.clear(F.gets)
	press(w, "Change server", 60)
	check("without request: HttpGet", #F.gets == 1 and #F.joins == 1 and F.joins[1].id == "s1")
	-- link
	p = press(w, "Copy server link")
	check("link", F.clip == "https://www.roblox.com/games/start?placeId=" .. string.format("%d", T.PLACE) .. "&gameInstanceId=job-here-1" and is(p, "Server link copied", "good"), F.clip)
	F.stub.PrivateServerId = "p1" F.clip = nil
	p = press(w, "Copy server link")
	check("private server: no link", F.clip == nil and is(p, "private server", "bad"))
	table.clear(F.joins)
	press(w, "Rejoin", 30)
	check("private server: no rejoin", #F.joins == 0)
	F.stub.PrivateServerId = ""
	w.genv.setclipboard = nil
	check("no clipboard", is(press(w, "Copy server link"), "cannot copy", "bad"))
	w.Farm.stop()
end
do -- without the autostart file, and with the autostart that already queued itself
	local w = world()
	press(w, "Rejoin", 1)
	check("started by hand: says so", #w.F.queued == 0 and heard(w, "Start the script again there", "warn"), said(w))
	w.Farm.stop()
	for _, other in { false, true } do
		w = world({ [T.GAME.slug .. "_autostart.luau"] = "x" })
		w.genv.ScriptFarmBoot = { slug = other and "othergame" or T.GAME.slug, game = nil, job = "job-here-1" }
		press(w, "Rejoin", 1)
		check(other and "the autostart of another game does not count" or "the autostart queued itself", #w.F.queued == (other and 1 or 0) and heard(w, "Joining this server again", "info"), #w.F.queued)
		w.Farm.stop()
	end
end
do -- rejoin after a lost connection
	local w = world({ [T.GAME.slug .. "_autostart.luau"] = "x" })
	local F, C = w.F, w.Ctx
	C.set("RejoinKick", true)
	check("tells about the autostart", heard(w, 'only starts there with "Start by itself" on', "warn"), said(w))
	F.code = 772 F.message:Fire("Teleport failed") w.step(30)
	check("a failed teleport is no lost connection", #F.joins == 0)
	F.mode = "refuse"
	local t0 = w.now()
	kick(w) w.step(9.9)
	check("waits 10 s", #F.joins == 0 and heard(w, "Joining again in 10 seconds", "warn"))
	w.step(1)
	check("joins the same place", #F.joins == 1 and F.joins[1].place == T.PLACE and F.joins[1].id == nil and F.joins[1].at - t0 >= 10, F.joins[1] and F.joins[1].at - t0)
	check("the script comes along", #F.queued == 1)
	F.message:Fire("again") F.prompt:Fire({ Name = "ErrorPrompt" })
	w.step(600)
	check("at most 5 in an hour", #F.joins == 5, #F.joins)
	local waits = {}
	for i = 2, #F.joins do table.insert(waits, F.joins[i].at - F.joins[i - 1].at) end
	check("each wait is longer", waits[1] >= 20 and waits[1] < 23 and waits[2] >= 40 and waits[2] < 43 and waits[3] >= 80 and waits[4] >= 160, table.concat(waits, " "))
	check("shown", info(w, "Last hour") == "5 of 5 rejoins", info(w, "Last hour"))
	check("kept in a file", #serde.decode("json", w.files[REJOINS]).times == 5)
	w.step(3600)
	check("goes on after the hour", #F.joins > 5 and #F.joins <= 10, #F.joins)
	for i = 6, #F.joins do check("never 6 within an hour", F.joins[i].at - F.joins[i - 5].at >= 3600, F.joins[i].at - F.joins[i - 5].at) end
	C.set("RejoinKick", false)
	local k = #F.joins
	w.step(400)
	check("switched off: stops", #F.joins == k)
	w.Farm.stop()
	-- the next server remembers what was used
	local stamps = {}
	for i = 1, 4 do table.insert(stamps, BASE - 100 * i) end
	w = world({ [REJOINS] = serde.encode("json", { times = stamps, kicks = {} }), [SETTINGS] = serde.encode("json", { RejoinKick = true, AutoStart = true }) })
	check("the choice is saved, the farm runs", w.Ctx.CFG.RejoinKick == true and w.Farm.running)
	check("the count survives the server", info(w, "Last hour") == "4 of 5 rejoins", info(w, "Last hour"))
	check("says why it is here", string.find(log(w), "joined again after a lost connection") ~= nil)
	w.F.mode = "refuse"
	kick(w) w.step(400)
	check("four used: one left, with the longest wait", #w.F.joins == 1 and heard(w, "Joining again in 160 seconds"), #w.F.joins)
	w.Farm.stop()
end
do -- thrown out by the game itself: once can be an idle rule, the second time it means it
	local w = world(setting({ RejoinKick = true }))
	kick(w, 267) w.step(15)
	check("thrown out once: joins again", #w.F.joins == 1, #w.F.joins)
	local files = w.files
	w.Farm.stop()
	w = world(files)
	kick(w, 267) w.step(300)
	check("thrown out again: stays out", #w.F.joins == 0 and string.find(log(w), "not joining again for this reason", 1, true) ~= nil, log(w))
	w.Farm.stop()
end
do -- other ways a connection ends
	local w = world(setting({ RejoinKick = true }))
	kick(w, 273) w.step(120)
	check("other device: stays away", #w.F.joins == 0)
	w.Farm.stop()
	w = world(setting({ RejoinKick = true }))
	w.F.linked = false w.step(15)
	check("noticed without the error window", #w.F.joins == 1, #w.F.joins)
	w.Farm.stop()
	w = world(setting({ RejoinKick = true }))
	kick(w) w.step(5)
	w.F.me.OnTeleport:Fire("Started") -- the game's own reconnect
	w.step(20)
	check("does not break the game's own reconnect", #w.F.joins == 0)
	w.step(60)
	check("steps in when that one hangs", #w.F.joins >= 1)
	w.Farm.stop()
	w = world()
	w.Ctx.set("RejoinKick", true) w.Ctx.set("RejoinKick", false)
	kick(w) w.step(60)
	check("off means off", #w.F.joins == 0)
	w.Ctx.set("RejoinKick", true) w.step(15)
	check("switched on after it happened", #w.F.joins == 1, #w.F.joins)
	w.Farm.stop()
end
do -- Discord: address, mask, messages
	local w = world(nil, { ["stats/rebirths"] = 2, ["upgrades/Speed"] = 3, ["upgrades/Value"] = 5, ["stats/cash"] = 1.5e30 })
	local F, C = w.F, w.Ctx
	C.goal = function() return "Rebirth 3, 1.5No of 2Dc for Tester" end
	local p = press(w, "Send a test", 5)
	check("test without an address", #F.posts == 0 and is(p, "Type your webhook address first", "bad"))
	check("state empty", info(w, "Status") == "No address yet")
	C.set("WebhookUrl", "https://example.com/hook")
	check("wrong address", C.CFG.WebhookUrl == "" and heard(w, "not a Discord webhook", "bad"))
	w.start() w.step(130)
	w.set("stats/rebirths", 3) w.step(20)
	check("nothing without an address", #F.posts == 0)
	C.set("WebhookUrl", " " .. URL)
	check("masked", C.CFG.WebhookUrl == MASK, C.CFG.WebhookUrl)
	check("state ready", info(w, "Status") == "Ready", info(w, "Status"))
	w.step(20)
	check("old news is not sent", #F.posts == 0, text(F.posts[1]))
	p = press(w, "Send a test", 3)
	check("test sent", is(p, "Sent, look into your Discord channel", "good") and #F.posts == 1, p.text)
	check("to the versioned address", F.posts[1].url == (string.gsub(URL, "/api/", "/api/v10/", 1)))
	local want = "**Test message: the connection works**\n\nRebirth 3, Level 3, Cash 1.5No\nGoal: Rebirth 3, 1.5No of 2Dc for (hidden)\nRunning for 2m"
	check("text", string.sub(text(F.posts[1]), 1, #want) == want, text(F.posts[1]))
	check("sender", serde.decode("json", F.posts[1].body).username == T.GAME.name .. " farm")
	-- several things at once: 5 s apart, what waits goes out together
	w.set("stats/rebirths", 4) w.step(2.6)
	w.set("upgrades/Speed", 5) w.step(2.1) -- not above the highest ever
	w.set("upgrades/Speed", 6) extra.zone = { Ice = true } w.step(2.1)
	w.set("upgrades/Speed", 7) w.step(20)
	local all = ""
	for i, x in F.posts do all ..= text(x) .. "\n" if i > 1 then check("gap " .. i, x.at - F.posts[i - 1].at >= 5, x.at - F.posts[i - 1].at) end end
	check("all told", string.find(all, "Rebirth 4 reached") and string.find(all, "Level 6 reached") and string.find(all, "Level 7 reached") and string.find(all, "Zone: Ice"), all)
	check("not what was reached before", not string.find(all, "Level 5 reached"), all)
	check("counted", string.match(info(w, "Status"), "^%d sent, last %d+s ago$"), info(w, "Status"))
	-- switches
	local k = #F.posts
	C.set("DiscordRuns", false) C.set("DiscordSteps", false)
	w.set("stats/rebirths", 5) w.set("upgrades/Speed", 9) w.step(20)
	check("switched off kinds stay quiet", #F.posts == k)
	-- a record is told after the run
	extra.room = { Crypt = 4 } w.step(4)
	C.inRun = function() return true end
	extra.room = { Crypt = 11 } w.step(10)
	check("quiet during the run", #F.posts == k)
	C.inRun = function() return false end
	w.step(10)
	check("record after the run", #F.posts == k + 1 and string.find(text(F.posts[k + 1]), "New record: Crypt 11", 1, true) ~= nil, text(F.posts[k + 1]))
	-- problems: the script stopped itself, while a job goes on and writes its own phase
	C.Farm.running = false
	C.Farm.phase = "stopped: the game can no longer send, please rejoin"
	C.Farm.halt = C.Farm.phase
	w.step(10)
	local t = text(F.posts[k + 2])
	check("problem", #F.posts == k + 2 and string.find(t, "The farm stopped**\nThe game can no longer send, please rejoin\n", 1, true) ~= nil and string.find(t, "The farm is stopped", 1, true) ~= nil, t)
	w.step(300)
	check("a problem is told once", #F.posts == k + 2)
	C.Farm.phase, C.Farm.halt = "stopped", nil
	kick(w) w.step(10)
	check("a lost connection is told", #F.posts == k + 3 and string.find(text(F.posts[k + 3]), "connection to the server was lost") ~= nil, text(F.posts[k + 3]))
	-- privacy
	C.saveSettings()
	local bodies = ""
	for _, x in F.posts do bodies ..= x.body end
	local everything = log(w) .. w.files[SETTINGS] .. w.files[T.GAME.slug .. "_status.txt"] .. said(w) .. bodies
	check("the address shows up nowhere", not string.find(everything, SECRET) and not string.find(everything, "123456789012345678", 1, true))
	for file, x in w.files do check("the address is not in " .. file, file == HOOK or not string.find(tostring(x), SECRET)) end
	check("no name, id or server in the messages", not string.find(bodies, "Tester") and not string.find(bodies, "Test Name") and not string.find(bodies, "987654321") and not string.find(bodies, "job-here-1", 1, true))
	C.log("Tester at " .. URL)
	check("status text copied", is(press(w, "Copy status text"), "Status text copied", "good"))
	check("status text without address and name", type(F.clip) == "string" and #F.clip > 50 and not string.find(F.clip, SECRET) and not string.find(F.clip, "Tester"), F.clip)
	-- typing again
	C.set("WebhookUrl", MASK)
	check("mask typed again keeps it", C.CFG.WebhookUrl == MASK and serde.decode("json", w.files[HOOK]).address == URL)
	C.set("WebhookUrl", "nonsense")
	check("nonsense keeps the old one", serde.decode("json", w.files[HOOK]).address == URL and C.CFG.WebhookUrl == MASK)
	C.CFG.WebhookUrl = URL -- past Ctx.set
	w.step(3)
	check("masked again by itself", C.CFG.WebhookUrl == MASK)
	local files = w.files
	w.Farm.stop()
	-- next start: the address is still there, the settings only know the mask
	w = world(files)
	check("the address survives", w.Ctx.CFG.WebhookUrl == MASK and info(w, "Status") == "Ready")
	w.Ctx.set("WebhookUrl", "")
	check("removed", w.Ctx.CFG.WebhookUrl == "" and serde.decode("json", w.files[HOOK]).address == "" and heard(w, "nothing is sent"))
	press(w, "Send a test", 5)
	check("nothing goes out after that", #w.F.posts == 0)
	w.Farm.stop()
	w = world(setting({ WebhookUrl = MASK }))
	check("a mask without an address is empty", w.Ctx.CFG.WebhookUrl == "")
	w.Farm.stop()
end
do -- Discord: refusals
	local w = world(hookFile())
	local F = w.F
	F.answer = function(i) return i == 1 and { StatusCode = 429, Body = '{"retry_after": 42.5}' } or { StatusCode = 204, Body = "" } end
	local p = press(w, "Send a test", 3)
	check("429 is told", is(p, "Discord wants a pause of 43s", "bad"), p.text)
	check("429 in the state", string.find(info(w, "Status"), "Next message in") ~= nil, info(w, "Status"))
	w.step(39)
	check("waits as told", #F.posts == 1, #F.posts)
	w.step(6)
	check("then sends it", #F.posts == 2 and F.posts[2].at - F.posts[1].at >= 42.5 and string.find(text(F.posts[2]), "Test message") ~= nil)
	w.Farm.stop()

	w = world(hookFile())
	F = w.F
	F.answer = function() return { StatusCode = 404, Body = "" } end
	press(w, "Send a test", 3)
	check("unknown address", heard(w, "does not know this webhook address", "bad") and info(w, "Status") == "Discord does not know this address")
	w.step(5) w.set("stats/rebirths", 50) w.step(60)
	check("no more messages to it", #F.posts == 1, #F.posts)
	F.answer = nil
	p = press(w, "Send a test", 10)
	check("a test tries again", is(p, "Sent, look into your Discord channel", "good") and #F.posts == 2, p.text)
	check("no address in the log", not string.find(log(w), SECRET))
	w.Farm.stop()

	w = world(hookFile())
	F = w.F
	F.answer = function() return "throw" end
	p = press(w, "Send a test", 5)
	check("no net", is(p, "No answer from Discord", "bad"), p.text)
	w.step(1000)
	check("three more tries, then dropped", #F.posts == 4, #F.posts)
	check("the error text with the address is not logged", not string.find(log(w) .. said(w), SECRET))
	w.Farm.stop()

	-- a web call that never comes back holds nothing up, a flood stays small
	w = world(hookFile())
	F = w.F
	F.hang = true
	local steps = 0
	w.Ctx.job("work", 1, function() steps += 1 return true end)
	w.start() press(w, "Send a test", 60)
	check("the farm goes on", steps > 300, steps)
	F.hang = false w.step(700) table.clear(F.posts)
	for i = 1, 120 do w.set("stats/rebirths", 10 + i) w.step(2) end
	w.step(30)
	check("120 resets in 4 minutes: few messages", #F.posts <= 49 and #F.posts > 5, #F.posts)
	local gap = math.huge
	for i = 2, #F.posts do gap = math.min(gap, F.posts[i].at - F.posts[i - 1].at) end
	check("a flood keeps the distance", gap >= 5, gap)
	check("the last one arrives", string.find(text(F.posts[#F.posts]), "Rebirth 130 reached") ~= nil, text(F.posts[#F.posts]))
	w.Farm.stop()

	-- a job that never comes back
	w = world(hookFile())
	w.Ctx.job("hang", 1, function() w.Ctx.waitFor(function() return false end, 1e6, 5) end)
	w.start() w.step(950)
	check("a stuck farm is told", #w.F.posts == 1 and string.find(text(w.F.posts[1]), "stuck for 15 minutes") ~= nil, #w.F.posts)
	w.Farm.stop()
end
do -- together with 90_report: its problems go to Discord once they last, its status text is the one that is copied
	local w = world(hookFile(), { ["stats/cash"] = 5 }, { "90_report.luau", "93_server.luau" })
	local F, C = w.F, w.Ctx
	C.REPORT.quiet = 120
	C.goal = function() return "Rebirth 1", 1000 end
	w.start() w.step(150)
	check("a short problem is not worth a message", #F.posts == 0, text(F.posts[1]))
	w.step(60)
	check("nothing grew: told", #F.posts == 1 and string.find(text(F.posts[1]), "**Nothing grew for ", 1, true) ~= nil, text(F.posts[1]))
	w.step(900)
	check("the same with a bigger number is the same", #F.posts == 1, text(F.posts[2]))
	check("goal with the time left", string.find(text(F.posts[1]), "\nGoal: Rebirth 1, time unknown\n", 1, true) ~= nil, text(F.posts[1]))
	press(w, "Copy status text")
	check("the full status is copied, without its end mark", string.find(F.clip, "\nProblems: nothing grew", 1, true) ~= nil and not string.find(F.clip, "== end", 1, true), F.clip)
	w.Farm.stop()
	check("the address is in no report", not string.find(w.files[T.GAME.slug .. "_report.txt"] .. w.files[T.GAME.slug .. "_status.txt"], SECRET))
end
do -- report every
	local w = world(hookFile(), { ["stats/rebirths"] = 1 })
	local F, C = w.F, w.Ctx
	C.set("DiscordRuns", false)
	w.start() C.set("DiscordReport", "30 min")
	w.step(1790)
	check("not before", #F.posts == 0)
	w.set("stats/rebirths", 3) w.step(30)
	check("report", #F.posts == 1 and string.find(text(F.posts[1]), "^%*%*Report%*%*\nRebirth %+2 since the last report\n\nRebirth 3") ~= nil, text(F.posts[1]))
	w.step(1800)
	check("again", #F.posts == 2 and string.find(text(F.posts[2]), "since the last") == nil, #F.posts)
	local files = w.files
	local kept = serde.decode("json", files[HOOK])
	check("the time is kept", type(kept.reported) == "number")
	C.setRunning(false) w.step(1900)
	check("no reports while stopped", #F.posts == 2)
	w.Farm.stop()
	kept.reported = BASE - 1500 -- 25 minutes before the change of the server
	files[HOOK] = serde.encode("json", kept)
	w = world(files, { ["stats/rebirths"] = 3 })
	w.start() w.step(280)
	check("not yet", #w.F.posts == 0)
	w.step(40)
	check("goes on after a change of the server", #w.F.posts == 1, #w.F.posts)
	w.Ctx.set("DiscordReport", "Off") w.Ctx.setRunning(false) w.step(1700) w.Ctx.setRunning(true) w.step(200)
	check("off", #w.F.posts == 1)
	w.Farm.stop()
end
do -- without Ctx.REPORT, and unload
	local w = world(hookFile(), { ["stats/cash"] = 1500 })
	w.Ctx.REPORT = nil
	press(w, "Send a test", 5)
	check("bare: money from Ctx.MONEY", string.find(text(w.F.posts[1]), "\n\nCash 1.5K\nThe farm is stopped", 1, true) ~= nil, text(w.F.posts[1]))
	w.start() w.step(5)
	table.clear(w.F.posts)
	press(w, "Unload the script")
	check("unloaded", w.Farm.alive == false and w.Farm.running == false)
	check("counts as STOP for the next server", (serde.decode("json", w.files[SETTINGS]).StoppedAt or 0) > 0)
	w.set("stats/rebirths", 9) kick(w) w.step(100)
	check("nothing goes on after it", #w.F.posts == 0 and #w.F.joins == 0)
end
T.done("server")
