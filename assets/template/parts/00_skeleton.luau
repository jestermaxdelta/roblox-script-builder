local GAME = { name = "Toy Tycoon", slug = "toy", version = "1.0.0", places = { [1] = true }, prefix = "[Toy]" }

--[[ Autofarm built from a client dump. Everything about the game itself is in 05_game.
	Every server call goes through Ctx.fire / Ctx.ask, and what is not on the ALLOW list there is refused:
	no Robux, pass or premium currency purchases, no group / like / favourite checks, no telemetry or admin remotes. ]]

local genv = (getgenv and getgenv()) or _G
if type(genv.ScriptFarm) == "table" then -- a second start replaces the first, also one that is still loading
	genv.ScriptFarm.alive, genv.ScriptFarm.running = false, false
	pcall(genv.ScriptFarm.stop)
end

--@@LOGIC

--[[ How a section (parts/NN_name.luau) looks: an optional --<<PURE ... --PURE>> block (functions on Logic, no Roblox, no Ctx),
	then one do ... end block that uses Ctx. The assembler moves PURE blocks into LOGIC in part order. See references/architecture.md ]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

if not GAME.places[game.PlaceId] then
	warn(GAME.prefix .. " wrong game: place " .. tostring(game.PlaceId))
	return
end

local Farm: any = { alive = true, running = false, phase = "idle", job = "-", started = os.clock() }
genv.ScriptFarm = Farm

local Ctx: any = {
	GAME = GAME,
	VERSION = GAME.version,
	Farm = Farm,
	Logic = Logic,
	Players = Players,
	ReplicatedStorage = ReplicatedStorage,
	CollectionService = CollectionService,
	HttpService = HttpService,
	UserInputService = UserInputService,
	TweenService = TweenService,
	RunService = RunService,
	Workspace = Workspace,
	LocalPlayer = LocalPlayer,
	Game = {}, -- the game's own modules by name, filled by 05_game: Ctx.Game.Config
	busy = false, -- true while a round of jobs runs
}
Farm.ctx = Ctx
Ctx.conns = {}
function Farm.stop() -- unload: ends every loop, disconnects everything, removes the panel
	Farm.alive, Farm.running = false, false
	for i = #Ctx.conns, 1, -1 do -- newest first, so a section can still use what an older one set up
		pcall(function()
			Ctx.conns[i]:Disconnect()
		end)
	end
	table.clear(Ctx.conns)
	pcall(Ctx.uiDestroy)
end
function Ctx.bind(signal, fn)
	local c = signal:Connect(fn)
	table.insert(Ctx.conns, c)
	return c
end
function Ctx.cleanup(fn) -- fn runs at unload: put back what a section changed (walk speed, camera, hidden parts)
	local c = { Disconnect = fn }
	table.insert(Ctx.conns, c)
	return c
end

-- settings -------------------------------------------------------------------------------
Ctx.SETTINGS_FILE = GAME.slug .. "_settings.json"
Ctx.STATUS_FILE = GAME.slug .. "_status.txt"
local saved: { [string]: any } = {}
pcall(function()
	if isfile and isfile(Ctx.SETTINGS_FILE) then
		local t = HttpService:JSONDecode(readfile(Ctx.SETTINGS_FILE))
		if type(t) == "table" then
			saved = t
		end
	end
end)
-- The file holds only what differs from its default, so a better default in a new version reaches everybody.
-- When a key gets another meaning: raise the version and drop or convert the old value here, once.
local SETTINGS_VERSION = 1
local MIGRATE: { [number]: (any) -> () } = {
	-- [2] = function(t) if t.Share == 20 then t.Share = nil end end,
}
Logic.migrate(saved, SETTINGS_VERSION, MIGRATE)
local CFG: { [string]: any } = {}
Ctx.CFG = CFG
local defaults = {} -- copies: the panel changes a list in place
function Ctx.setting(key, default)
	local v = saved[key]
	if defaults[key] == nil then
		defaults[key] = type(default) == "table" and table.clone(default) or default
	end
	if CFG[key] == nil then
		if v ~= nil and type(v) == type(default) then -- a saved "false" must win over a default of true
			CFG[key] = v
		else
			CFG[key] = default
		end
	end
	return CFG[key]
end
function Ctx.saveSettings()
	pcall(function()
		if writefile then
			local out = table.clone(saved) -- a section that could not start has no keys in CFG: keep what the player chose for it
			for k, v in CFG do
				out[k] = if defaults[k] ~= nil and Logic.same(v, defaults[k]) then nil else v
			end
			out.SettingsVersion = SETTINGS_VERSION
			writefile(Ctx.SETTINGS_FILE, HttpService:JSONEncode(out))
		end
	end)
end
Ctx.setting("StoppedAt", 0) -- when the player pressed STOP (os.time), 0 = not stopped by hand

-- log ------------------------------------------------------------------------------------
Ctx.LOG = {}
Ctx.stats = { sent = {}, refused = {}, early = {}, ignored = {}, errors = 0, missing = {} }
local lastText, lastTimes = nil, 0
function Ctx.log(...) -- the same text again only raises the number behind the last line
	local parts = {}
	for i = 1, select("#", ...) do
		parts[i] = tostring((select(i, ...)))
	end
	local text = table.concat(parts, " ")
	local line = os.date("%H:%M:%S ") .. text
	if text == lastText and #Ctx.LOG > 0 then
		lastTimes += 1
		Ctx.LOG[#Ctx.LOG] = ("%s (%d times)"):format(line, lastTimes)
		return
	end
	lastText, lastTimes = text, 1
	table.insert(Ctx.LOG, line)
	if #Ctx.LOG > 100 then
		table.remove(Ctx.LOG, 1)
	end
	print(GAME.prefix .. " " .. line)
end
-- The farm cannot work at all (the game was updated, a module is gone): say why where a run is checked from outside, and unload.
function Ctx.giveUp(why)
	Farm.phase = "not started: " .. tostring(why)
	Ctx.log(Farm.phase)
	warn(GAME.prefix .. " " .. Farm.phase)
	pcall(function()
		writefile(Ctx.STATUS_FILE, ("%s autofarm v%s, written %s, NOT running\nphase: %s"):format(GAME.name, GAME.version, os.date("%Y-%m-%d %H:%M:%S"), Farm.phase))
	end)
	Farm.stop()
end
function Ctx.need(parent, name, seconds) -- WaitForChild that ends, with an error that names the path
	local x = parent:WaitForChild(name, seconds or 30)
	if not x then
		error("missing " .. parent:GetFullName() .. "." .. name)
	end
	return x
end

-- amounts --------------------------------------------------------------------------------
-- v = number, text like "1.5e404" or "1.5M", or what the game's big-number module uses (05_game fills Ctx.Big then).
-- A path works too: { "stats", "cash" } or "stats/cash".
Ctx.Big = {} -- { lg = fn(v) -> log10, num = fn(v) -> number, gte = fn(a, b) -> boolean }, all optional
function Ctx.val(_path, default) -- 05_game replaces this
	return default
end
function Ctx.key(path) -- { "stats", "cash" } -> "stats/cash"
	return type(path) == "table" and table.concat(path, "/") or tostring(path)
end
local function amount(v)
	if type(v) == "table" and type(rawget(v, 1)) == "string" or type(v) == "string" and string.find(v, "/", 1, true) then
		return Ctx.val(v)
	end
	return v
end
function Ctx.num(v, default) -- as a plain number, never NaN; too big for one becomes math.huge
	v = amount(v)
	if type(v) == "number" then
		return v == v and v or (default or 0)
	elseif v == nil then
		return default or 0
	end
	if Ctx.Big.num then
		local ok, n = pcall(Ctx.Big.num, v)
		if ok and type(n) == "number" and n == n then
			return n
		end
	end
	return type(v) == "string" and Logic.parseNum(v) or default or 0
end
function Ctx.lg(v) -- log10 of any amount; -math.huge for 0, negatives and junk. The safe way to compare growth
	v = amount(v)
	if type(v) == "number" then
		return v > 0 and math.log10(v) or -math.huge
	elseif v == nil then
		return -math.huge
	end
	if Ctx.Big.lg then
		local ok, r = pcall(Ctx.Big.lg, v)
		if ok and type(r) == "number" and r == r then
			return r
		end
	end
	return type(v) == "string" and Logic.parseLg(v) or -math.huge
end
function Ctx.gte(a, b)
	a, b = amount(a), amount(b)
	if a == nil or b == nil then
		return false
	elseif type(a) == "number" and type(b) == "number" then
		return a >= b
	end
	if Ctx.Big.gte then
		local ok, r = pcall(Ctx.Big.gte, a, b)
		if ok and type(r) == "boolean" then
			return r
		end
	end
	return a == b or Ctx.lg(a) >= Ctx.lg(b)
end
-- money kept back for the next big goal. fn() -> amount or nil
Ctx.reserves = {}
Ctx.premium = {} -- 05_game: { ["stats/gems"] = true }. A currency that is bought with Robux is never spent
function Ctx.reserve(name, path, fn)
	Ctx.reserves[name] = { path = Ctx.key(path), fn = fn }
end
function Ctx.reserved(path)
	local best, who = nil, nil
	for name, r in table.clone(Ctx.reserves) do -- a copy: a planner that is asked here may add one for a money it has just met
		if r.path == Ctx.key(path) then
			local ok, v = pcall(r.fn)
			if ok and v ~= nil and (best == nil or Ctx.gte(v, best)) then
				best, who = v, name
			end
		end
	end
	return best, who
end
-- Every buyer asks this right before it pays, also when the planner chose: it is the only place that knows premium money, all reserves and a running reset.
-- Yes when affordable, and either tiny (<= 1% of the balance) or above the reserve
function Ctx.canSpend(path, cost)
	if Ctx.premium[Ctx.key(path)] or Ctx.resetting() then
		return false
	end
	local have = Ctx.val(path)
	if have == nil or cost == nil or not Ctx.gte(have, cost) then
		return false
	end
	if Ctx.lg(cost) <= Ctx.lg(have) - 2 then
		return true
	end
	local keep = Ctx.reserved(path)
	if keep == nil then
		return true
	end
	if type(have) == "number" and type(cost) == "number" and type(keep) == "number" then
		return have - cost >= keep
	end
	return Logic.lgSub(Ctx.lg(have), Ctx.lg(cost)) >= Ctx.lg(keep)
end

-- A boost that ends (potion, event hour), told by the section that starts or sees it: Ctx.boost("potion", 5, endsAt). endsAt = server time, nil = until it
-- is told again, factor nil or 1 = over. Everything that is planned with is divided by it: a planner that takes ten minutes of x5 for the normal income
-- saves for things that never get paid. Leave it out when the formula of the income holds the boost already
local boosts = {}
function Ctx.boost(name, factor, endsAt)
	boosts[name] = factor and factor > 0 and factor ~= 1 and { factor = factor, endsAt = endsAt or math.huge } or nil
end
function Ctx.boosted() -- the product of the boosts that run now, 1 = none
	local all = 1
	for _, b in boosts do
		if Ctx.srvNow() < b.endsAt then
			all *= b.factor
		end
	end
	return all
end

-- server calls ---------------------------------------------------------------------------
-- 05_game hands over the list and how a call leaves this client. Fields of an entry:
--   ask = true       a function with an answer (Ctx.ask), else an event (Ctx.fire)
--   gap = 0.2        seconds between two calls, or a function that returns them
--   check = fn(...)  returns a text when these arguments would cost Robux or premium currency: the call is refused
--   proof = path     what changes when the server accepts it; still the same after `within` (3) seconds = counted as ignored
--   timeout = 5      seconds to wait for an answer
Ctx.ALLOW = {}
local how: any = {} -- { fire = fn(name, ...), ask = fn(name, ...) }
function Ctx.allow(list, transport)
	Ctx.ALLOW, how = list, transport
end
local function add(kind, name)
	local t = Ctx.stats[kind]
	t[name] = (t[name] or 0) + 1
	return t[name]
end
local broken, failsInRow, lastAt, ignoredRow, watching, refusalSaid = {}, 0, {}, {}, {}, {}
local function answered(name, good) -- good = the server did something
	if good then
		ignoredRow[name] = 0
		return
	end
	add("ignored", name)
	ignoredRow[name] = (ignoredRow[name] or 0) + 1
	if ignoredRow[name] == 5 then
		Ctx.log("the server ignores " .. name .. ": 5 times in a row")
	end
end
local function look(proof)
	local ok, v = pcall(function()
		return if type(proof) == "function" then proof() else Ctx.val(proof)
	end)
	return ok and v or nil
end
local function gate(name, ask, ...)
	local spec = Ctx.ALLOW[name]
	local why = not spec and "not on the ALLOW list" or (spec.ask == true) ~= ask and "wrong kind of call" or nil
	if not why and spec.check then
		local ok, r = pcall(spec.check, ...)
		why = not ok and "its check failed" or type(r) == "string" and r or nil
	end
	if why then
		add("refused", tostring(name))
		local text = "refused " .. tostring(name) .. ": " .. why
		if not refusalSaid[text] then
			refusalSaid[text] = true
			Ctx.log(text)
		end
		return nil, "refused"
	elseif not Farm.running then -- stopped or paused while a job was still on its way
		return nil, "stopped"
	elseif broken[name] then
		return nil, "broken"
	end
	local now = os.clock()
	local gap = type(spec.gap) == "function" and spec.gap() or spec.gap or 0
	if lastAt[name] and now - lastAt[name] < gap - 1e-3 then
		add("early", name)
		return nil, "early"
	end
	lastAt[name] = now
	return spec
end
function Ctx.fire(name, ...) -- true when it went out, else false and why: "refused", "stopped", "early", "broken"
	local spec, why = gate(name, false, ...)
	if not spec then
		return false, why
	end
	local watch = spec.proof ~= nil and not watching[name] -- one look at a time: ten clicks a second must not start ten timers
	local before = watch and look(spec.proof) or nil
	local ok, err = pcall(how.fire, name, ...)
	if not ok then
		-- A packet library that fails while writing can be left unable to send anything, the player's own clicks included (Rarity RNG).
		-- So never send this kind again, and after two different kinds failed in a row stop and say what helps.
		broken[name] = true
		failsInRow += 1
		Ctx.stats.errors += 1
		Ctx.log("send " .. name .. " failed, not sending it again: " .. tostring(err))
		if failsInRow >= 2 and Farm.running then
			Farm.running = false
			Farm.phase = "stopped: the game can no longer send, please rejoin"
			Farm.halt = Farm.phase -- a job on its way may still write over the phase: 99_main puts this back until the next START
			Ctx.log(Farm.phase)
		end
		return false, "broken"
	end
	failsInRow = 0
	add("sent", name)
	if watch then
		watching[name] = true
		task.delay(spec.within or 3, function()
			watching[name] = nil
			if Farm.running then
				answered(name, look(spec.proof) ~= before)
			end
		end)
	end
	return true
end
function Ctx.ask(name, ...) -- what the server answered; nil and why when nothing came: also "timeout", "error"
	local spec, why = gate(name, true, ...)
	if not spec then
		return nil, why
	end
	add("sent", name)
	local args, res = table.pack(...), nil :: any
	task.spawn(function() -- a server that never answers would hold the caller for good
		res = table.pack(pcall(how.ask, name, table.unpack(args, 1, args.n)))
	end)
	if not Ctx.waitFor(function()
		return res ~= nil
	end, spec.timeout or 5) then
		answered(name, false)
		return nil, "timeout"
	elseif not res[1] then
		Ctx.stats.errors += 1
		answered(name, false)
		Ctx.log("ask " .. name .. " failed: " .. tostring(res[2]))
		return nil, "error"
	end
	answered(name, res[2] ~= false)
	return table.unpack(res, 2, res.n)
end

-- helpers --------------------------------------------------------------------------------
function Ctx.srvNow()
	return Workspace:GetServerTimeNow()
end
function Ctx.character() -- character, root, humanoid; nil while dead or loading. Ask again after every wait: a respawn makes new ones
	local c = LocalPlayer.Character
	local root = c and c:FindFirstChild("HumanoidRootPart")
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if root and hum and hum.Health > 0 then
		return c, root, hum
	end
	return nil
end
function Ctx.waitFor(fn, timeout, step)
	local t0 = os.clock()
	while os.clock() - t0 < timeout do
		if fn() then
			return true
		end
		task.wait(step or 0.05)
	end
	return fn() and true or false
end
function Ctx.rnd(a, b)
	return a + math.random() * (b - a)
end

-- movement -------------------------------------------------------------------------------
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
function Ctx.ground(pos)
	local ignore = {}
	local c = LocalPlayer.Character
	if c then
		table.insert(ignore, c)
	end
	for _, p in Players:GetPlayers() do
		if p.Character and p.Character ~= c then
			table.insert(ignore, p.Character)
		end
	end
	for _ = 1, 4 do
		rayParams.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(pos + Vector3.new(0, 8, 0), Vector3.new(0, -40, 0), rayParams)
		if not hit then
			return pos
		end
		local inst = hit.Instance
		if not inst.CanCollide then
			table.insert(ignore, inst)
		else
			return hit.Position
		end
	end
	return pos
end

local function hipOffset(root, hum)
	if hum.RigType == Enum.HumanoidRigType.R15 then
		return hum.HipHeight + root.Size.Y / 2
	end
	return 3
end
local function flat(a, b)
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- Teleports that do not stick: three misses spread over 20 s or more, with no good one in between, mean walking for 5 minutes.
-- A character held for a few seconds is not enough, and the saved setting is left alone.
local misses, firstMiss, walkUntil, trip = 0, 0, 0, 0
function Ctx.moveMode()
	return (CFG.Move == "Walk" or os.clock() < walkUntil) and "Walk" or "Teleport"
end
local function missed()
	local now = os.clock()
	if misses == 0 or now - firstMiss > 300 then
		misses, firstMiss = 0, now
	end
	misses += 1
	if misses >= 3 and now - firstMiss >= 20 then
		misses, walkUntil = 0, now + 300
		Ctx.log("teleports do not stick: walking for 5 minutes")
	end
end
function Ctx.goTo(feet, opts) -- opts.exact: no search for the ground below
	local c, root, hum = Ctx.character()
	if not c or root.Anchored or not Farm.running then -- not running: STOP came while a job was on its way
		return false
	end
	local target = (opts and opts.exact) and feet or Ctx.ground(feet)
	trip += 1
	local mine, from = trip, root.Position
	if Ctx.moveMode() == "Walk" then
		local deadline = os.clock() + flat(root.Position, target) / math.max(hum.WalkSpeed, 8) + 3
		repeat
			hum:MoveTo(target)
			Ctx.waitFor(function()
				return not Farm.running
			end, 0.25)
		until flat(root.Position, target) < 2.5 or os.clock() > deadline or not Farm.running
		if not Farm.running then
			hum:MoveTo(root.Position) -- or the character walks on for up to 8 s
		end
		return flat(root.Position, target) < 4
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = CFrame.new(target + Vector3.new(0, hipOffset(root, hum), 0)) * root.CFrame.Rotation
	task.wait(0.12)
	if flat(root.Position, target) > 8 then
		missed()
		return false
	end
	if flat(from, target) > 12 then
		task.delay(1, function() -- the way back can also come late
			local c2, root2 = Ctx.character()
			if mine ~= trip or c2 ~= c or not Farm.running then
				return
			elseif flat(root2.Position, target) > 8 and flat(root2.Position, from) < 6 then
				missed()
			elseif flat(root2.Position, target) <= 8 then
				misses = 0
			end
		end)
	end
	return true
end
function Ctx.touch(part) -- stand on / inside a part
	if not part or not part.Parent then
		return false
	end
	return Ctx.goTo(Vector3.new(part.Position.X, part.Position.Y + part.Size.Y / 2, part.Position.Z), { exact = part.Size.Y < 2 })
end
function Ctx.nudge() -- step off and back so Touched/region checks fire again
	local c, root = Ctx.character()
	if not c then
		return
	end
	local home = root.CFrame
	local a = math.random() * math.pi * 2
	Ctx.goTo(root.Position + Vector3.new(math.cos(a) * 14, -3, math.sin(a) * 14))
	task.wait(0.2)
	if not root.Parent or not Farm.running then
		return
	elseif Ctx.moveMode() == "Walk" then
		Ctx.goTo(home.Position - Vector3.new(0, 3, 0))
	else
		trip += 1 -- we go back on purpose: the 1 s later check of goTo must not take this for an undone teleport
		root.CFrame = home
	end
end

-- Far targets. Measured in Rarity RNG: one hop of up to 438 studs holds. A game with its own zone teleport gets it in 05_game as
-- Ctx.zoneTeleport(zone, location) -> true once the server moved the character; it is used first when a zone is named.
Ctx.FAR, Ctx.HOP = 700, 400
Ctx.zoneTeleport = nil
local nextTeleport = 0
function Ctx.goZone(zone, location)
	if not Ctx.zoneTeleport or not Ctx.character() then
		return false
	end
	if os.clock() < nextTeleport then -- another job just used it: wait for the next slot instead of failing the trip
		Ctx.waitFor(function()
			return not Farm.running or os.clock() >= nextTeleport
		end, 2)
	end
	if not Farm.running or os.clock() < nextTeleport or not Ctx.character() then
		return false
	end
	nextTeleport = os.clock() + 1.5
	trip += 1 -- the server moves the character: not an undone teleport of ours
	return Ctx.zoneTeleport(zone, location) == true
end
function Ctx.travel(feet, zone, location, opts)
	local c, root = Ctx.character()
	if not c then
		return false
	end
	if (root.Position - feet).Magnitude > Ctx.FAR then
		if zone and Ctx.zoneTeleport then
			if not Ctx.goZone(zone, location) then
				return false
			end
		elseif Ctx.moveMode() == "Teleport" then -- hops: longer jumps in one piece are not verified live
			for _ = 1, 50 do
				local way = feet - root.Position
				if way.Magnitude <= Ctx.HOP then
					break
				elseif not Ctx.goTo(root.Position + way.Unit * Ctx.HOP, { exact = true }) or not root.Parent then
					return false
				end
			end
		end
	end
	return Ctx.goTo(feet, opts)
end

-- pads: parts the character stands on, by the game's own id. 05_game says how to find one (Ctx.findPad) and, when the server asks for
-- a distance instead of a touch, how far away still counts (Ctx.padReach, studs).
function Ctx.findPad(_id): any
	return nil
end
Ctx.padReach = nil
local padCache = {}
function Ctx.pad(id) -- nil while it is locked: many games keep a locked pad outside of Workspace
	local p = padCache[id]
	if p and p.Parent and p:IsDescendantOf(Workspace) then
		return p
	end
	p = Ctx.findPad(id)
	padCache[id] = p and p:IsDescendantOf(Workspace) and p or nil
	return padCache[id]
end
function Ctx.onPad(id)
	local p = Ctx.pad(id)
	local c, root = Ctx.character()
	if not p or not c then
		return false
	end
	local at, q = root.Position, p.Position
	if Ctx.padReach then
		return (at - q).Magnitude < Ctx.padReach - 1 -- one stud kept back for the lag between client and server
	end
	-- a turned box, not a circle: on a 15 x 10 pad the circle was wrong at the corners
	local dx, dz = at.X - q.X, at.Z - q.Z
	local right, front = p.CFrame.RightVector, p.CFrame.LookVector
	return math.abs(at.Y - q.Y) < 8 and math.abs(dx * right.X + dz * right.Z) < p.Size.X / 2 and math.abs(dx * front.X + dz * front.Z) < p.Size.Z / 2
end
function Ctx.stand(id, zone) -- be on the pad; cheap when already there
	if Ctx.onPad(id) then
		return true
	end
	local p = Ctx.pad(id)
	if not p then
		return false
	end
	return Ctx.travel(Vector3.new(p.Position.X, p.Position.Y + p.Size.Y / 2, p.Position.Z), zone, nil, { exact = true })
end
function Ctx.press(id, done, timeout, zone) -- one-shot pads: stand until done() is true, stepping off and on once halfway
	if not Ctx.stand(id, zone) then
		return false
	end
	local half, ok = (timeout or 3) / 2, false
	local function over()
		ok = done() and true or false
		return ok or not Farm.running
	end
	if Ctx.waitFor(over, half) then
		return ok
	end
	Ctx.nudge()
	Ctx.stand(id, zone)
	Ctx.waitFor(over, half)
	return ok
end

-- jobs, tickers, panel registry ----------------------------------------------------------
Ctx.jobs = {}
function Ctx.job(name, prio, fn) -- small prio first. fn() -> true when it did something: the round starts again at the top
	table.insert(Ctx.jobs, { name = name, prio = prio, fn = fn, nr = #Ctx.jobs })
	table.sort(Ctx.jobs, function(a, b)
		if a.prio == b.prio then
			return a.nr < b.nr -- table.sort alone does not keep the order of equals
		end
		return a.prio < b.prio
	end)
end
-- Runs a job or ticker. One that keeps failing rests 5 s, 30 s, then 5 min, and its error is logged once in 10 minutes.
local faults = {}
function Ctx.try(name, fn)
	local f, now = faults[name], os.clock()
	if f and now < f.untilT then
		return false
	end
	local ok, res = pcall(fn)
	if ok then
		return true, res
	end
	now = os.clock()
	Ctx.stats.errors += 1
	if not f or now - f.last > 600 then
		f = { row = 0, last = now, said = {} }
		faults[name] = f
	end
	f.row = now - f.last > 60 + (f.rest or 0) and 1 or f.row + 1
	f.last, f.rest = now, f.row == 1 and 5 or f.row == 2 and 30 or 300
	f.untilT = now + f.rest
	local text = tostring(res)
	local s = f.said[text] or { at = -600, n = 0 }
	f.said[text] = s
	s.n += 1
	if now - s.at >= 600 then
		s.at = now
		Ctx.log(name .. " error: " .. text .. (s.n > 1 and (" (%d times)"):format(s.n) or ""))
	end
	return false
end
-- one section of the script (the assembler wraps every parts/ file in this): a section that cannot start is left out, the rest goes on.
-- Without the adapter nothing works, so there the whole script stops and says so.
Ctx.off = {}
function Ctx.part(name, fn)
	if not Farm.alive then
		return
	end
	local ok, err = xpcall(fn, function(e)
		return tostring(e)
	end)
	if ok then
		return
	end
	Ctx.stats.errors += 1
	if name == "05_game" then
		Ctx.giveUp("the game changed: " .. tostring(err))
		return
	end
	if #Ctx.off == 0 then
		Ctx.row("Switched off", function()
			return table.concat(Ctx.off, ", ")
		end)
	end
	table.insert(Ctx.off, (string.gsub(name, "^%d+_", "")))
	Ctx.log("section " .. name .. " is switched off: " .. tostring(err))
	warn(GAME.prefix .. " section " .. name .. " is switched off: " .. tostring(err))
end
-- the game's own "a reset is running" flag (05_game may set Ctx.resetFlag = fn() -> boolean), not trusted when it stays on for over a minute.
-- While it is on half of the state is wiped already: Ctx.canSpend says no and 80_brain plans no purchase and no reset
Ctx.resetFlag = nil
local resetSince, resetSaid = nil, false
function Ctx.resetting()
	if not Ctx.resetFlag or Ctx.resetFlag() ~= true then
		resetSince = nil
		return false
	end
	resetSince = resetSince or os.clock()
	if os.clock() - resetSince < 60 then
		return true
	end
	if not resetSaid then
		resetSaid = true
		Ctx.log("the game's reset flag is stuck on: ignoring it")
	end
	return false
end
function Ctx.ticker(name, every, fn) -- runs beside the jobs, only while the farm runs. It must never move the character
	task.spawn(function()
		while Farm.alive do
			task.wait(every)
			if Farm.running then
				Ctx.try(name .. " ticker", fn) -- own name: a job and a ticker called the same must not share one error pause
			end
		end
	end)
end
Ctx.rows = {} -- live lines of the panel and the status file
function Ctx.row(label, fn)
	table.insert(Ctx.rows, { label = label, fn = fn })
end
Ctx.toggles = {}
function Ctx.toggle(key, label)
	table.insert(Ctx.toggles, { key = key, label = label })
end
-- One thing the player can change or press. Sections only describe it, the panel draws it. Fields: tab (id from Logic.TABS), section,
-- kind (toggle choice multi slider text button key info), key, default, title, hint, values, min, max, step, unit, fn, changed, needs, confirm, order
Ctx.options = {}
-- a saved value nobody can pick any more would act unseen: a number goes back onto its slider, a choice that is gone becomes the default.
-- A list made while playing (values = function) can be short of a name right now, so there the saved one stays
local function fitting(o, v)
	if o.kind == "slider" and type(v) == "number" then
		return v == v and math.clamp(v, o.min or -math.huge, o.max or math.huge) or o.default
	elseif o.kind == "choice" and type(o.values) == "table" then
		for _, x in o.values do
			if (type(x) == "table" and x[1] or x) == v then
				return v
			end
		end
		return o.default
	end
	return v
end
function Ctx.option(o)
	if o.key and o.default ~= nil then
		CFG[o.key] = fitting(o, Ctx.setting(o.key, o.default))
	end
	if o.kind == "toggle" and o.key then
		Ctx.toggle(o.key, o.title)
	end
	table.insert(Ctx.options, o)
	return o
end
-- kind "multi" stores what is switched OFF, so a name the game adds later is on by itself
function Ctx.allowed(key, name)
	local off = CFG[key]
	return not (type(off) == "table" and off[name] == true)
end
-- the panel, the profiles and the search change a value through this, so that it is saved and the section hears about it
function Ctx.set(key, value)
	if CFG[key] == nil or type(value) ~= type(CFG[key]) or value ~= value then -- no NaN: the settings file could not be read again
		return false
	end
	CFG[key] = value
	for _, o in Ctx.options do
		if o.key == key and o.changed then
			Ctx.try("option " .. key, function()
				o.changed(value)
			end)
		end
	end
	Ctx.saveSettings()
	return true
end
Ctx.option({ tab = "Farming", section = "General", kind = "toggle", key = "AutoStart", default = false, title = "Start by itself",
	hint = "The farm starts with the script, unless you pressed STOP", order = 1 })
Ctx.option({ tab = "Farming", section = "General", kind = "toggle", key = "AntiAfk", default = true, title = "Anti AFK",
	hint = "Once started, you are not kicked for idling, even after STOP", order = 2 })
Ctx.option({ tab = "Farming", section = "General", kind = "choice", key = "Move", default = "Teleport", values = { "Teleport", "Walk" }, title = "Movement",
	hint = "Teleport is much faster, Walk goes on foot", order = 3 })
-- places worth standing at when no job needs the character. 80_brain picks one, its comment lists the fields: { name, id = pad, zone, ready = fn, gain, count = fn, need = fn }
Ctx.spots = {}
function Ctx.spot(spec)
	table.insert(Ctx.spots, spec)
	return spec
end
-- what a section can buy or reset. fn() -> { list, path, have, rate, goal, reset }, the fields stand in 80_brain, which chooses from all of them
Ctx.sources = {}
function Ctx.offer(name, fn)
	for _, s in Ctx.sources do
		if s.name == name then
			s.fn = fn
			return
		end
	end
	table.insert(Ctx.sources, { name = name, fn = fn })
end
function Ctx.inRun() -- true while the character is in a run that must not be left (dungeon, raid, round). The section that starts runs replaces this
	return false
end
function Ctx.holdStill() -- true while a long stay must not be broken by trips that can wait; 80_brain replaces this
	return false
end
function Ctx.setRunning(on)
	if on and not Farm.running then
		Farm.started = os.clock()
	end
	Farm.running = on and true or false
end
-- the START / STOP button. STOP has to last: a game may move an idle player to a new server, and there AutoStart would start again
function Ctx.pressStart()
	Ctx.setRunning(not Farm.running)
	CFG.StoppedAt = Farm.running and 0 or os.time()
	Ctx.saveSettings()
end
function Ctx.stoppedByHand() -- asked once while loading. 99_main keeps the time fresh while the player stays, 30 min are for the way to the next server
	local at = tonumber(CFG.StoppedAt) or 0
	if at <= 0 or os.time() - at >= 1800 then
		return false
	end
	CFG.StoppedAt = os.time()
	Ctx.saveSettings()
	return true
end
function Ctx.uiDestroy() end -- the panel replaces this
