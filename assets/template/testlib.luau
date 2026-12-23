--[[ Runs the assembled script against the REAL game modules (game/), a virtual clock, a fake character and fake remotes.
	local T = require("../testlib")
	local w = T.world({ parts = { "20_farm.luau" }, set = { ["stats/cash"] = 1e6 } })
	   parts    section files to load on top of T.BASE (default: every file in parts/). exact = true: only the named files
	   set      start values by the paths of Ctx.val; files = { ["toy_settings.json"] = "{}" } the executor's workspace; name = label
	   server   true: the server of gamelib.luau answers by its rules, and G.live(w) runs if there is one. Default: nobody answers unless the test does
	   late     true: the script may wait for things that are not there. Default: the world ends with a message that names them
	   env      extra globals or replacements, false removes one: { setclipboard = false }; prefix = code in front of the script
	   lag      seconds a server call takes (default 0.1); frames = 60: step() also fires Heartbeat and RenderStepped; seed; place; native
	w.step(seconds) moves the clock and runs what is due; w.start() presses START; w.run(fn) starts fn as a thread of the world,
	   w.wait(seconds) waits inside it; called from the test itself it moves the clock like w.step
	w.Ctx, w.Logic, w.Farm, w.genv (getgenv()), w.files, w.root, w.hum, w.char, w.player, w.workspace, w.replicated, w.state (server state)
	w.sent("BuyUpgrade") -> list of what was sent, each { "Speed", at = clock }; w.log = all of it in order, { name, args, at }; w.clear() forgets it
	w.logged("started") -> how many lines of the script's own log hold these words; w.warnings = what it warned
	w.onSend = function(name, ...) end    the test's own server for RemoteEvents;  w.onAsk = function(name, ...) return ... end    for RemoteFunctions
	w.answer("Remote", ...) the server fires a RemoteEvent to the client; w.set(path, v), w.get(path) the server state
	w.inst(class, name, parent, props), w.part(name, parent, x, y, z, sx, sy, sz), w.remote(class, name, parent), w.service(name), w.tag(inst, tag)
	w.die(), w.respawn(), w.frame(dt), w.key("RightShift"), w.idle(), w.now() virtual clock, w.time() server time
	the panel: w.at("Panel/Full/Header"), w.text(path), w.click(path), w.type(path, words), w.hover(path), w.view(1280, 720);
	   w.genv.clip = last text copied, w.genv.tweens = tweens started, w.genv.made = instances the script created
	T.toy() in the first line: this test plays the toy game of tests/toy/ (all tests of the engine do), without it the real one
	T.GAME, T.PLACE = the GAME table the script sees and its first place; T.script(parts) = the assembled script as text; T.parts(90) = files below 90
	T.check(name, ok, detail);  T.done(label) prints "label: N passed, M failed" and fails the run. It also fails when a section did not
	   load, a job threw an error (w.errorsOk = true allows it) or a remote of G.NEVER was sent ]]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local F = require("./fakelib")
local T = { pass = 0, fail = 0, F = F, ROOT = F.ROOT }
do -- T.G = gamelib.luau. One that is broken or half written stops the tests of the real game, not those of the engine
	local ok, G = pcall(function() return require("./gamelib") end)
	if ok then T.G = G else setmetatable(T, { __index = function(_, key) return key == "G" and error("gamelib.luau does not load: " .. tostring(G), 2) or nil end }) end
end
T.BASE = { "00_skeleton.luau", "01_logic.luau", "05_game.luau", "99_main.luau" }
local Vector2, Vector3, CFrame, Enum = roblox.Vector2, roblox.Vector3, roblox.CFrame, roblox.Enum
local MAIN -- the test's own thread: it is not part of any world's clock

function T.check(name, ok, detail)
	if ok then T.pass += 1 else T.fail += 1 print("FAIL " .. name .. (detail ~= nil and (": " .. tostring(detail)) or "")) end
	return ok
end
function T.near(name, a, b, tolerance) return T.check(name, type(a) == "number" and math.abs(a - b) <= (tolerance or 1e-6), tostring(a) .. ", expected " .. tostring(b)) end
function T.plain(text) return (string.gsub(text, "%p", "%%%0")) end -- a text for string.find patterns: "v1.0" -> "v1%.0"
local worlds = {}
function T.problems() -- what went wrong in any world without a check: a section that did not load, a job that throws, a forbidden call
	local out = {}
	local function say(...) table.insert(out, table.concat({ ... })) end
	for _, w in worlds do
		local C = w.Ctx
		if C and C.off and #C.off > 0 and not w.errorsOk then say("section switched off: ", table.concat(C.off, ", ")) end
		if C and not w.errorsOk and C.stats and (C.stats.errors or 0) > 0 then
			say(C.stats.errors, " errors inside jobs or tickers (w.errorsOk = true when the test wants them)")
			for _, l in C.LOG or {} do if string.find(l, " error: ", 1, true) or string.find(l, " failed", 1, true) or string.find(l, "switched off:", 1, true) then out[#out] ..= "\n   " .. string.sub(l, 1, 250) end end
		end
		if not C and w.script and not w.errorsOk then say("the script did not start: ", tostring(w.lastError or w.warnings[1])) end
		for _, name in T.G.NEVER do if (w.never[name] or #w.sent(name) > 0) and not w.neverOk then say("the script sent ", name, ", which it must never do") end end
		if #w.prompts > 0 then say("the script opened a purchase window: ", w.prompts[1]) end
	end
	return out
end
function T.done(label)
	for _, text in T.problems() do T.fail += 1 print("FAIL " .. text) end
	print(("%s: %d passed, %d failed"):format(label or "tests", T.pass, T.fail))
	if T.fail > 0 then error("tests failed", 0) end
end

-- Which game: the real one (parts/, gamelib.luau, game/) or the toy game of tests/toy/. The tests of the engine play the toy game, so that
-- they stay green whatever the real game looks like: they check 10_core, the panel and the rest, never parts/05_game or your sections.
local TOY = 'local GAME = { name = "Toy Tycoon", slug = "toy", version = "1.0.0", places = { [1] = true }, prefix = "[Toy]" }'
local toy: any = false -- the files of tests/toy/parts: { ["05_game.luau"] = true, ... }
local function ofGame(file) -- the parts that are the game: the adapter and 20 to 79. Everything else is the engine
	local n = tonumber(string.match(file, "^(%d+)_"))
	return n == 5 or n ~= nil and n >= 20 and n < 80
end
local function toyLine(src) -- the GAME line of the project gives way to the one of the toy game, no line number moves
	local a = toy and string.find("\n" .. src, "\nlocal GAME = {", 1, true)
	return a and string.sub(src, 1, a - 1) .. TOY .. string.sub(src, string.find(src, "\n", a, true) or #src + 1) or src
end
local function readGame() -- T.GAME = the table the script will see, T.PLACE = the place it starts in: the first one in that line
	local line = string.match("\n" .. toyLine(fs.readFile(T.ROOT .. "parts/00_skeleton.luau")), "\nlocal GAME = ({[^\n]*})")
	T.GAME = luau.load("return " .. assert(line, "parts/00_skeleton.luau: the GAME table has to stand on one line"))()
	T.PLACE = tonumber(string.match(line, "places = {%s*%[(%d+)%]")) or error("parts/00_skeleton.luau: no place id in the GAME table")
end
readGame()
-- T.toy(): this test plays the toy game. Once, in the first line: local T = require("../testlib").toy()
function T.toy()
	toy = {}
	for _, f in fs.readDir(T.ROOT .. "tests/toy/parts") do toy[f] = true end
	table.insert(T.BASE, "02_tabs.luau")
	T.G = require("./tests/toy/gamelib")
	readGame()
	return T
end
-- T.parts(below): the files of the script in load order; with a number only those below it
function T.parts(below)
	local out = {}
	for _, dir in { "parts", toy and "tests/toy/parts" or nil } do
		for _, f in fs.readDir(T.ROOT .. dir) do
			local n = tonumber(string.match(f, "^(%d+)_.*%.luau$"))
			if n and n < (below or 1000) and (dir ~= "parts" or not toy or not ofGame(f)) then table.insert(out, f) end
		end
	end
	table.sort(out)
	return out
end

-- T.script(names, exact): the assembled script as text, what T.world runs. Assembling costs a python start: once per set of parts and test file
local built = {}
function T.script(names, exact)
	local list, seen = {}, {}
	for _, group in { (exact or not names) and {} or T.BASE, names or T.parts() } do
		for _, p in group do
			if not seen[p] then seen[p] = true table.insert(list, p) end
		end
	end
	table.sort(list)
	local key = table.concat(list, " ")
	if not built[key] then
		local out = ("%stests/_asm_%d_%d.luau"):format(T.ROOT, math.floor(os.clock() * 1e6) % 1e9, math.random(1, 1e9))
		local args = { T.ROOT .. "assemble.py", out }
		for _, p in list do table.insert(args, toy and toy[p] and "tests/toy/parts/" .. p or p) end
		local r = process.exec("python", args)
		assert(r.ok, r.stderr)
		built[key] = toyLine(fs.readFile(out))
		fs.removeFile(out)
	end
	return built[key]
end

function T.world(opts)
	opts = opts or {}
	local G = T.G
	MAIN = coroutine.running()
	local w = { clock = 1000, base = 1797941806, log = {}, never = {}, prompts = {}, files = opts.files or {}, warnings = {}, genv = {}, name = opts.name }
	math.randomseed(opts.seed or 1)
	function w.now() return w.clock end
	function w.time() return w.base + (w.clock - 1000) end

	-- the virtual clock: a heap of threads by due time, equal times in the order they came
	local heap, count, order = {}, 0, 0
	local function before(a, b) return a.at < b.at or (a.at == b.at and a.n < b.n) end
	local function push(at, co, ...)
		order += 1
		local q = { at = at, n = order, co = co, args = table.pack(...) }
		count += 1
		local i = count
		while i > 1 do
			local up = i // 2
			if not before(q, heap[up]) then break end
			heap[i] = heap[up]
			i = up
		end
		heap[i] = q
	end
	local function pop()
		local top, last = heap[1], heap[count]
		heap[count] = nil
		count -= 1
		if count > 0 then
			local i = 1
			while true do
				local c = i * 2
				if c > count then break end
				if c < count and before(heap[c + 1], heap[c]) then c += 1 end
				if not before(heap[c], last) then break end
				heap[i] = heap[c]
				i = c
			end
			heap[i] = last
		end
		return top
	end
	local dead = setmetatable({}, { __mode = "k" })
	local function resume(co, ...)
		if dead[co] or coroutine.status(co) ~= "suspended" then return end
		local ok, err = coroutine.resume(co, ...)
		if not ok then
			w.lastError = tostring(err)
			T.fail += 1
			print("FAIL thread error: " .. tostring(err) .. "\n" .. debug.traceback(co))
		end
	end
	local function thread(f) return type(f) == "thread" and f or coroutine.create(f) end
	local taskx = {}
	function taskx.spawn(f, ...) local co = thread(f) resume(co, ...) return co end
	function taskx.defer(f, ...) local co = thread(f) push(w.clock, co, ...) return co end
	function taskx.delay(t, f, ...) local co = thread(f) push(w.clock + math.max(t or 0, 0), co, ...) return co end
	function taskx.wait(t)
		t = math.max(t or 0, 1 / 60)
		if coroutine.running() == MAIN then w.step(t) return t end -- called straight from the test: the clock moves on by itself
		push(w.clock + t, coroutine.running(), t)
		return coroutine.yield()
	end
	function taskx.cancel(co) dead[co] = true end
	function taskx.synchronize() end
	function taskx.desynchronize() end
	function w.run(f, ...) return taskx.spawn(f, ...) end
	w.wait = taskx.wait -- inside w.run, w.onAsk or a signal: task.wait of this world
	local frameAt = opts.frames and w.clock
	function w.step(seconds)
		local stop = w.clock + (seconds or 1 / 60)
		while true do
			local at = count > 0 and heap[1].at or math.huge
			if frameAt and frameAt <= stop and frameAt <= at then
				w.clock = math.max(w.clock, frameAt)
				frameAt += 1 / opts.frames
				w.frame(1 / opts.frames)
				continue
			end
			if at > stop then break end
			local q = pop()
			w.clock = math.max(w.clock, q.at)
			resume(q.co, table.unpack(q.args, 1, q.args.n))
		end
		w.clock = stop
	end

	-- the place
	local S = F.space({ run = taskx.spawn, wait = taskx.wait })
	S.loose = opts.loose
	w.space = S
	w.inst = S.new
	function w.signal() return F.signal(taskx.spawn) end
	function w.part(name, parent, x, y, z, sx, sy, sz)
		return S.new("Part", name, parent, { CFrame = CFrame.new(x, y, z), Size = Vector3.new(sx or 4, sy or 1, sz or sx or 4), Anchored = true })
	end
	local dm = S.new("DataModel", "Game")
	local services = {}
	function w.service(name) -- a service as an Instance; methods the bench does not know answer with a stand-in
		if services[name] then return services[name] end
		if not F.classInfo(name) then error(name .. " is not a valid Service name", 2) end
		services[name] = S.new(name, name, dm)
		return services[name]
	end
	local function service(name, methods)
		local s = w.service(name)
		for k, v in methods or {} do s._p[k] = v end
		return s
	end
	local ws = service("Workspace", { GetServerTimeNow = function() return w.time() end, DistributedGameTime = 0 })
	w.workspace = ws
	S.camera = S.new("Camera", "Camera", ws, { CFrame = CFrame.new(), ViewportSize = Vector2.new(1280, 720) })
	ws._p.CurrentCamera = S.camera
	function ws._p.Raycast(_, from, dir, params) -- turned boxes, top of the list: nearest hit
		local best
		local skip = params and params.FilterDescendantsInstances or {}
		local only = params ~= nil and params.FilterType == Enum.RaycastFilterType.Include
		for _, d in ws:GetDescendants() do
			local cf, size = d._p.CFrame, d._p.Size
			if not cf or not size or d._p.CanQuery == false then continue end
			local listed = false
			for _, x in skip do if x == d or d:IsDescendantOf(x) then listed = true break end end
			if listed ~= only then continue end
			local a, b = cf:PointToObjectSpace(from), cf:VectorToObjectSpace(dir)
			local t0, t1, face = 0, 1, Vector3.new(0, 1, 0)
			for _, axis in { "X", "Y", "Z" } do
				local o, v, h = a[axis], b[axis], size[axis] / 2
				if math.abs(v) < 1e-9 then
					if math.abs(o) > h then t0 = 2 end
				else
					local n, f = (-h - o) / v, (h - o) / v
					if n > f then n, f = f, n end
					if n > t0 then t0 = n face = Vector3.new(axis == "X" and -math.sign(v) or 0, axis == "Y" and -math.sign(v) or 0, axis == "Z" and -math.sign(v) or 0) end
					t1 = math.min(t1, f)
				end
			end
			if t0 > 0 and t0 <= t1 and (not best or t0 < best.t) then
				best = { t = t0, Instance = d, Position = from + dir * t0, Normal = cf:VectorToWorldSpace(face), Distance = dir.Magnitude * t0, Material = d.Material }
			end
		end
		return best
	end
	w.replicated = service("ReplicatedStorage")

	-- the player and the character
	local Players = service("Players")
	local lp = S.new("Player", "Tester", Players, { UserId = 1, DisplayName = "Tester", MembershipType = Enum.MembershipType.None })
	w.player = lp
	Players._p.LocalPlayer = lp
	function Players._p.GetPlayers() local o = {} for _, c in Players._kids do if c:IsA("Player") then table.insert(o, c) end end return o end
	function Players._p.GetPlayerFromCharacter(_, c) for _, p in Players:GetPlayers() do if p._p.Character == c then return p end end return nil end
	S.new("PlayerGui", "PlayerGui", lp)
	S.new("PlayerScripts", "PlayerScripts", lp)
	S.new("Backpack", "Backpack", lp)
	function lp._p.Kick(_, why) w.kicked = why or "" end
	function lp._p.GetNetworkPing() return (opts.lag or 0.1) / 2 end
	function lp._p.DistanceFromCharacter(_, p) return w.root and (w.root.Position - p).Magnitude or 0 end
	local function body()
		local char = S.new("Model", lp.Name)
		w.char = char
		w.root = S.new("Part", "HumanoidRootPart", char, { CFrame = CFrame.new(G.SPAWN), Size = Vector3.new(2, 2, 1), Anchored = false })
		S.new("Part", "Head", char, { CFrame = CFrame.new(G.SPAWN + Vector3.new(0, 1.5, 0)), Size = Vector3.new(1, 1, 1), Anchored = false })
		local hum = S.new("Humanoid", "Humanoid", char, { Health = 100, MaxHealth = 100, WalkSpeed = 16, HipHeight = 2, RigType = Enum.HumanoidRigType.R15, RootPart = w.root })
		w.hum = hum
		char._p.PrimaryPart = w.root
		local root, walk = w.root, 0
		function hum._p.MoveTo(_, target) -- walks at WalkSpeed in a straight line, gives up after 8 s like the engine
			walk += 1
			local mine, stop = walk, w.clock + 8
			taskx.spawn(function()
				while walk == mine and hum._p.Health > 0 and root._p.Parent do
					local at = root.Position
					local left = Vector3.new(target.X - at.X, 0, target.Z - at.Z)
					if left.Magnitude <= 1 or w.clock > stop then hum.MoveToFinished:Fire(left.Magnitude <= 1) return end
					local dt = taskx.wait(0.05)
					if walk ~= mine then return end
					local go = math.min(left.Magnitude, hum.WalkSpeed * dt)
					root.CFrame = root._p.CFrame + left.Unit * go
				end
			end)
		end
		function hum._p.Move(_, dir) hum._p.MoveDirection = dir end
		function hum._p.ChangeState(_, state) hum.StateChanged:Fire(hum._p.State or Enum.HumanoidStateType.Running, state) hum._p.State = state end
		function hum._p.GetState() return hum._p.State or Enum.HumanoidStateType.Running end
		function hum._p.SetStateEnabled() end
		function hum._p.UnequipTools() end
		function hum._p.EquipTool(_, tool) tool.Parent = char end
		char.Parent = ws
		lp.Character = char
		lp.CharacterAdded:Fire(char)
	end
	function w.respawn()
		local old = lp._p.Character
		if old then
			lp.CharacterRemoving:Fire(old)
			lp.Character = nil
			old:Destroy()
		end
		body()
	end
	function w.die(seconds) -- the character dies and is back at the spawn after some seconds
		w.hum.Health = 0
		w.hum.Died:Fire()
		taskx.delay(seconds or 5, w.respawn)
	end

	-- remotes: everything the script sends is written down, then handed to the test's own server or the one in gamelib
	local lag = (opts.lag or 0.1) / 2
	local function deliver(name, args, asked)
		local own = asked and w.onAsk or not asked and w.onSend
		if own then return own(name, table.unpack(args, 1, args.n)) end
		if opts.server and G.server then return G.server(w, name, args) end
		return nil
	end
	local remotes = {}
	function w.remote(class, name, parent)
		local r = S.new(class, name, parent)
		remotes[name] = r
		local function note(...)
			local args = table.pack(...)
			args.at = w.clock
			table.insert(w.log, { name = name, args = args, at = w.clock })
			return args
		end
		if r:IsA("RemoteFunction") then
			function r._p.InvokeServer(_, ...)
				local args = note(...)
				taskx.wait(lag)
				local answer = table.pack(deliver(name, args, true))
				taskx.wait(lag)
				return table.unpack(answer, 1, answer.n)
			end
		else
			function r._p.FireServer(_, ...) taskx.delay(lag, deliver, name, note(...), false) end
		end
		return r
	end
	function w.answer(name, ...) assert(remotes[name], "no remote " .. name).OnClientEvent:Fire(...) end
	function w.sent(name)
		local o = {}
		for _, s in w.log do if s.name == name then table.insert(o, s.args) end end
		return o
	end
	function w.clear()
		for _, name in G.NEVER do if #w.sent(name) > 0 then w.never[name] = true end end -- T.done still wants to know
		table.clear(w.log)
	end

	-- services the scripts use
	local tags = {}
	function w.tag(inst, t) tags[t] = tags[t] or {} table.insert(tags[t], inst) end
	service("CollectionService", {
		GetTagged = function(_, t) local o = {} for _, i in tags[t] or {} do if i._p.Parent then table.insert(o, i) end end return o end,
		HasTag = function(_, i, t) return tags[t] ~= nil and table.find(tags[t], i) ~= nil end,
		GetInstanceAddedSignal = function() return w.signal() end, GetInstanceRemovedSignal = function() return w.signal() end,
	})
	service("HttpService", {
		JSONEncode = function(_, t) return serde.encode("json", t) end, JSONDecode = function(_, s) return serde.decode("json", s) end,
		GenerateGUID = function() return ("{%08X-0000-4000-8000-%012X}"):format(math.random(0, 2 ^ 31), math.random(0, 2 ^ 31)) end,
		UrlEncode = function(_, s) return (string.gsub(s, "[^%w%-_%.~]", function(c) return ("%%%02X"):format(string.byte(c)) end)) end,
	})
	local run = service("RunService", { IsStudio = function() return false end, IsClient = function() return true end, IsServer = function() return false end, IsRunning = function() return true end })
	local bound = {}
	function run._p.BindToRenderStep(_, name, _, fn) bound[name] = fn end
	function run._p.UnbindFromRenderStep(_, name) bound[name] = nil end
	function w.frame(dt) -- one picture on the screen
		dt = dt or 1 / 60
		for _, fn in table.clone(bound) do taskx.spawn(fn, dt) end
		for _, name in { "PreRender", "RenderStepped" } do if run._p[name] then run._p[name]:Fire(dt) end end
		if run._p.Stepped then run._p.Stepped:Fire(w.clock, dt) end
		for _, name in { "PreSimulation", "PostSimulation", "Heartbeat" } do if run._p[name] then run._p[name]:Fire(dt) end end
	end
	local keys = {}
	local uis = service("UserInputService", { TouchEnabled = false, KeyboardEnabled = true, MouseEnabled = true, GamepadEnabled = false,
		IsKeyDown = function(_, k) return keys[k.Name] == true end, GetFocusedTextBox = function() return w.typing end,
		GetMouseLocation = function() return w.mouse or Vector2.new(400, 300) end, GetLastInputType = function() return Enum.UserInputType.MouseMovement end })
	local NO_KEY = { Name = "Unknown", Value = 0 } -- Lune has no Enum.KeyCode.Unknown
	local function input(kind, key, x, y)
		return { UserInputType = Enum.UserInputType[kind], KeyCode = key and Enum.KeyCode[key] or NO_KEY, Position = Vector3.new(x or 0, y or 0, 0), Delta = Vector3.new(), UserInputState = Enum.UserInputState.Begin }
	end
	w.input = input
	function w.key(name, how) -- "down", "up" or both
		if how ~= "up" then keys[name] = true uis.InputBegan:Fire(input("Keyboard", name), w.typing ~= nil) end
		if how ~= "down" then keys[name] = nil uis.InputEnded:Fire(input("Keyboard", name), w.typing ~= nil) end
	end
	service("VirtualInputManager", { SendKeyEvent = function(_, down, key) w.key(type(key) == "string" and key or key.Name, down and "down" or "up") end,
		SendMouseButtonEvent = function() end, SendMouseMoveEvent = function() end })
	service("VirtualUser", { CaptureController = function() end, ClickButton1 = function() w.genv.virtualClicks = (w.genv.virtualClicks or 0) + 1 end,
		ClickButton2 = function() w.genv.virtualClicks = (w.genv.virtualClicks or 0) + 1 end, Button2Down = function() end, Button2Up = function() end })
	function w.idle(seconds) lp.Idled:Fire(seconds or 1200) end -- the engine says so after 20 minutes without input and kicks soon after
	service("TweenService", { Create = function(_, inst, how, goal)
		local t = { Completed = w.signal(), PlaybackState = Enum.PlaybackState.Begin, Instance = inst, TweenInfo = how }
		function t.Play()
			w.genv.tweens = (w.genv.tweens or 0) + 1
			w.genv.lastTween = how
			t.off = false
			local time = how and how.Time or 1
			if inst:IsA("BasePart") and goal.CFrame then -- a part really travels: the server sees where it is on the way
				local from, began = inst.CFrame, w.clock
				taskx.spawn(function()
					while not t.off do
						local share = time <= 0 and 1 or math.min(1, (w.clock - began) / time)
						inst.CFrame = from:Lerp(goal.CFrame, share)
						if share >= 1 then t.Completed:Fire(Enum.PlaybackState.Completed) return end
						taskx.wait(0.05)
					end
				end)
				return
			end
			for k, v in goal do inst[k] = v end -- on the screen: at once
			taskx.delay(time, function() if not t.off then t.Completed:Fire(Enum.PlaybackState.Completed) end end)
		end
		function t.Cancel() if not t.off then t.off = true t.Completed:Fire(Enum.PlaybackState.Cancelled) end end
		t.Pause = t.Cancel
		function t.Destroy() end
		return t
	end })
	service("GuiService", { GetGuiInset = function() return Vector2.new(0, 58), Vector2.new(0, 0) end, IsTenFootInterface = function() return false end })
	service("StarterGui", { SetCore = function(_, what, o) w.genv.lastCore = { what, o } end, GetCore = function() return void end, SetCoreGuiEnabled = function() end })
	service("TextService", { GetTextSize = function(_, text, size) return Vector2.new(#text * size * 0.5, size) end })
	service("MarketplaceService", { PlayerOwnsAsset = function() return false end, UserOwnsGamePassAsync = function() return false end, GetProductInfo = function() return { Name = "?", PriceInRobux = 1 } end })
	for _, m in { "PromptPurchase", "PromptProductPurchase", "PromptGamePassPurchase", "PromptPremiumPurchase", "PromptBundlePurchase", "PromptSubscriptionPurchase" } do
		services.MarketplaceService._p[m] = function(_, _, id) table.insert(w.prompts, m .. " " .. tostring(id)) end
	end
	service("Debris", { AddItem = function(_, i, t) taskx.delay(t or 10, function() i:Destroy() end) end })
	service("TeleportService", { Teleport = function(_, place) w.teleported = { place = place } end, TeleportToPlaceInstance = function(_, place, id) w.teleported = { place = place, job = id } end })
	service("Lighting")
	service("CoreGui")
	service("SoundService", { PlayLocalSound = function(_, s) w.genv.lastSound = s end })
	service("ContextActionService", { BindAction = function() end, UnbindAction = function() end, BindActionAtPriority = function() end })
	service("Stats")
	service("NetworkClient")
	service("ReplicatedFirst")
	service("LogService")
	service("Teams")
	dm._p.GetService = function(_, n) return w.service(n) end
	dm._p.FindService = function(_, n) return services[n] end
	dm._p.IsLoaded = function() return true end
	dm._p.BindToClose = function() end
	dm._p.HttpGet = function(_, url) table.insert(w.log, { name = "HttpGet", args = { url, n = 1 }, at = w.clock }) return w.onHttp and w.onHttp(url) or error("HTTP 404 (the bench has no internet: w.onHttp)") end
	dm._p.PlaceId, dm._p.JobId, dm._p.GameId, dm._p.PlaceVersion, dm._p.CreatorId = opts.place or T.PLACE, "test", 1, 1, 1
	dm._p.workspace, dm._p.Workspace = ws, ws

	-- globals of the script
	local genv = w.genv
	local env = {
		game = dm, workspace = ws, task = taskx,
		os = setmetatable({ clock = function() return w.clock end, time = function(t) return t and os.time(t) or math.floor(w.time()) end }, { __index = os }),
		print = opts.verbose and print or function() end,
		warn = function(...)
			local o = {}
			for _, v in table.pack(...) do table.insert(o, tostring(v)) end
			table.insert(w.warnings, table.concat(o, " "))
			if opts.verbose then print("WARN", ...) end
		end,
		tick = function() return w.time() end, time = function() return w.clock end,
		wait = taskx.wait, spawn = function(f) taskx.defer(f) end, delay = taskx.delay,
		typeof = function(x)
			if type(x) == "table" then
				if S.is(x) then return "Instance" elseif F.isSignal(x) then return "RBXScriptSignal" elseif F.isConnection(x) then return "RBXScriptConnection" end
			end
			return typeof(x)
		end,
		Instance = { new = function(c, parent) genv.made = (genv.made or 0) + 1 return S.new(c, c, parent) end },
		TweenInfo = { new = function(t, style, direction, times, back, wait) return { Time = t or 1, EasingStyle = style or Enum.EasingStyle.Quad, EasingDirection = direction or Enum.EasingDirection.Out, RepeatCount = times or 0, Reverses = back or false, DelayTime = wait or 0 } end },
		RaycastParams = { new = function() return { FilterDescendantsInstances = {}, FilterType = Enum.RaycastFilterType.Exclude, IgnoreWater = false } end },
		OverlapParams = { new = function() return { FilterDescendantsInstances = {}, FilterType = Enum.RaycastFilterType.Exclude, MaxParts = 0 } end },
		Random = { new = function() return {
			NextNumber = function(_, a, b) return (a or 0) + math.random() * ((b or 1) - (a or 0)) end, NextInteger = function(_, a, b) return math.random(a, b) end } end },
		-- the executor. readfile throws on a missing file, like the real one
		getgenv = function() return genv end, gethui = function() return lp.PlayerGui end,
		writefile = function(p, s) assert(type(s) == "string", "writefile needs a text") w.files[p] = s end,
		readfile = function(p) return w.files[p] or error("file not found: " .. tostring(p)) end,
		isfile = function(p) return w.files[p] ~= nil end,
		setclipboard = function(s) genv.clip = s end,
	}
	for k, v in F.types() do env[k] = v end
	for k, v in opts.env or {} do env[k] = v end

	-- the game: its real modules first, then what gamelib builds around them. Threads a module starts while it loads are left out
	local quiet = table.clone(env)
	quiet.task = { spawn = function() end, defer = function() end, delay = function() end, wait = function() return 0 end, cancel = function() end }
	quiet.wait, quiet.spawn, quiet.delay = quiet.task.wait, quiet.task.spawn, quiet.task.delay
	for _, k in { "getgenv", "gethui", "writefile", "readfile", "isfile", "setclipboard" } do quiet[k] = nil end
	w.g = F.modules({ dump = F.dump(G.DUMP), space = S, env = quiet, stubs = G.STUBS,
		roots = setmetatable({}, { __index = function(_, n) return w.service(n) end }) })
	env.require = opts.env and opts.env.require or w.g.require
	body()
	if G.build then G.build(w) end
	function w.set(path, v) G.set(w, path, v) end
	function w.get(path) return G.get(w, path) end
	for k, v in opts.set or {} do w.set(k, v) end

	-- the script
	local src = toyLine(opts.source or opts.script and fs.readFile(opts.script) or T.script(opts.parts, opts.exact))
	local names, vals = {}, {}
	for k, v in env do if v ~= false then table.insert(names, k) table.insert(vals, v) end end
	for k, v in opts.env or {} do if v == false then table.insert(names, k) end end -- a local without a value hides Lune's own
	w.onSend, w.onAsk = opts.onSend, opts.onAsk
	local fn = F.compile((opts.prefix or "") .. src, names, "script", opts.native)
	table.insert(worlds, w)
	local missing = {}
	if not opts.source and not opts.late then S.onWait = function(what) if not table.find(missing, what) then table.insert(missing, what) end end end
	taskx.spawn(function() fn(table.unpack(vals, 1, #names)) end)
	if #missing > 0 then -- without this every world loses 10 s and the test ends with "attempt to index nil" somewhere else
		w.step(30) -- on to the end of loading, to name all of them at once
		error(("the script waits for things this bench does not have: %s. Build them in G.build of gamelib.luau with the names from the dump, or correct the part that asks for them. "
			.. "A test that wants to see the waiting: T.world{ late = true }"):format(table.concat(missing, ", ")), 2)
	end
	S.onWait = nil
	w.Farm = genv.ScriptFarm
	w.Ctx = w.Farm and w.Farm.ctx
	w.Logic = w.Ctx and w.Ctx.Logic
	w.script = not opts.source and (opts.place == nil or opts.place == T.PLACE) -- T.done expects it to have started
	if opts.server and G.live then G.live(w) end -- what the server does without being asked: machines, pads one stands on, income
	function w.start() w.Ctx.setRunning(true) end
	function w.logged(words) -- how many lines of the script's log hold these words
		local n = 0
		for _, l in w.Ctx.LOG do if string.find(l, words, 1, true) then n += 1 end end
		return n
	end

	-- the panel
	function w.at(path)
		for _, home in { lp.PlayerGui, w.service("CoreGui") } do
			for _, gui in home:GetChildren() do
				local x = gui
				for part in string.gmatch(path, "[^/]+") do x = x and x:FindFirstChild(part) end
				if x then return x end
			end
		end
		return nil
	end
	local function found(path) return w.at(path) or error("the panel has no " .. path, 3) end
	function w.text(path) local x = w.at(path) return x and x.Text end
	function w.seen(path) -- is it really on the screen: itself and everything above it
		local x = w.at(path)
		if not x then return false end
		while x and not x:IsA("LayerCollector") do
			if x:IsA("GuiObject") and not x.Visible then return false end
			x = x.Parent
		end
		return x ~= nil and x.Enabled ~= false
	end
	function w.click(path)
		local x = found(path)
		if not w.seen(path) then print("NOTE clicked something a player cannot see: " .. path) end
		local at = input("MouseButton1", nil, x.AbsolutePosition.X + 1, x.AbsolutePosition.Y + 1)
		x.InputBegan:Fire(at)
		if x:IsA("GuiButton") then x.MouseButton1Down:Fire(at.Position.X, at.Position.Y) end
		x.InputEnded:Fire(at)
		uis.InputEnded:Fire(at, true)
		if x:IsA("GuiButton") then
			x.MouseButton1Up:Fire(at.Position.X, at.Position.Y)
			x.MouseButton1Click:Fire()
			x.Activated:Fire(at, 1)
		end
	end
	function w.hover(path, leave) local x = found(path) if leave then x.MouseLeave:Fire(0, 0) else x.MouseEnter:Fire(0, 0) end end
	function w.type(path, words, enter) -- into a text field: the whole text at once
		local x = found(path)
		x.Focused:Fire()
		x.Text = words
		if enter ~= nil then x.FocusLost:Fire(enter) end
	end
	function w.view(x, y) S.camera.ViewportSize = Vector2.new(x, y) end -- screen size below the top bar
	return w
end
return T
