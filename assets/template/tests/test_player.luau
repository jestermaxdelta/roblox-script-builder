-- 91_player: places, the break of the farm, walking, flying, walls. Everything off = nothing touched, and off again = the game's own values
local T = require("../testlib").toy()
local roblox = require("@lune/roblox")
local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum
local check, near, count = T.check, T.near, T.F.listeners
local HOME = CFrame.new(20, 3, 20)
local REST = { "WalkFast", "JumpHigh", "Fly", "NoClip", "LowGravity", "ZoomOut", "WideView", "JumpAir", "ClickTp" }

local function dress(w)
	w.input_ = w.service("UserInputService")
	w.run_ = w.service("RunService")
	w.cam = w.workspace.CurrentCamera
	w.cam.CameraType = Enum.CameraType.Custom
	w.hum.JumpHeight, w.hum.JumpPower, w.hum.UseJumpPower, w.hum.PlatformStand, w.hum.MoveDirection = 7.2, 50, true, false, Vector3.zero
	w.player.CameraMaxZoomDistance = 128
	w.root.CFrame = HOME
	w.jumps = 0
	w.hum.StateChanged:Connect(function(_, state)
		w.jumps += state == Enum.HumanoidStateType.Jumping and 1 or 0
	end)
	return w
end
local function world(opts)
	opts = opts or {}
	opts.parts = opts.parts or { "91_player.luau" }
	opts.frames = opts.frames or 60
	return dress(T.world(opts))
end
local function option(C, title)
	for _, o in C.options do
		if o.title == title then return o end
	end
	error("no option " .. title)
end
local function flat(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end
local function call(w, fn, most) -- runs fn as a click and steps until it is back
	local out = { done = false }
	w.run(function()
		out.value = fn()
		out.done = true
	end)
	local t = 0
	while not out.done and t < (most or 20) do
		w.step(0.05)
		t += 0.05
	end
	check("the click came back", out.done)
	return out.value, t
end
local function go(w, id) return call(w, function() return w.Ctx.goPlace(id) end) end
local function stand(w, at) -- a job that wants to stand somewhere all the time, like a farm on its pad
	w.Ctx.job("stand", 900, function()
		w.tries = (w.tries or 0) + 1
		if w.Ctx.goTo(at, { exact = true }) then w.held = (w.held or 0) + 1 end
		return true
	end)
end
local function rig(w) return w.root:FindFirstChildOfClass("LinearVelocity") end

-- pure ----------------------------------------------------------------------------------------------------------------------
do
	local w = world()
	local L = w.Logic
	local p = L.placeRead({ "Spawn", Vector3.new(1, 2, 3) })
	check("short form", p.title == "Spawn" and p.at.X == 1 and p.id == "Places/Spawn" and p.exact == false)
	p = L.placeRead({ title = "Shop", pad = "Shop", card = "Shops", exact = true })
	check("named form", p.id == "Shops/Shop" and p.pad == "Shop" and p.exact == true)
	for _, bad in { "x", {}, { title = "A" }, { "", Vector3.zero } } do
		local none, why = L.placeRead(bad)
		check("junk is refused with a reason", none == nil and type(why) == "string")
	end
	check("time in words", L.placeWait(59.2) == "60 s" and L.placeWait(150) == "2m30s" and L.placeWait(-1) == "0 s")
	check("spot text", L.spotText(1.26, -3, 1000) == "1.3 -3.0 1000.0")
	local x, y, z = L.spotRead("1.3 -3.0 1000.0")
	check("spot read", x == 1.3 and y == -3 and z == 1000)
	for _, bad in { "", "1 2", "a b c", "1 2 3 4", "nan 1 2", "999999 1 2" } do check("spot junk " .. bad, L.spotRead(bad) == nil) end
	local list = { { kind = "key", key = "FlyKey" }, { kind = "key", key = "HubKey", title = "Panel" }, { kind = "key", key = "Else", needs = "Off" } }
	check("two keys the same", L.keyTwin("FlyKey", list, { FlyKey = "F", HubKey = "F" }) == list[2])
	check("a key of a switch that is off does not count", L.keyTwin("FlyKey", list, { FlyKey = "F", HubKey = "G", Else = "F", Off = false }) == nil)
	check("no key", L.keyTwin("FlyKey", list, { FlyKey = "", HubKey = "" }) == nil)
end

-- options: the rules of the panel, and nothing happens while all of it is off --------------------------------------------------
do
	local w = world()
	local C, seen, mine = w.Ctx, {}, 0
	for _, o in C.options do
		if o.tab ~= "Teleports" and o.tab ~= "Player" then continue end
		mine += 1
		check("short title " .. o.title, #string.split(o.title, " ") <= 4)
		check("short hint " .. o.title, not o.hint or #o.hint <= 60)
		if o.key then
			check("key once " .. o.key, not seen[o.key])
			seen[o.key] = true
			if o.kind == "toggle" then check("off by default " .. o.key, C.CFG[o.key] == false) end
		end
		if o.kind == "slider" then check("slider grid " .. o.key, o.default >= o.min and o.default <= o.max and (o.default - o.min) % o.step == 0 and (o.max - o.min) % o.step == 0) end
		if o.needs then check("needs a toggle " .. o.key, C.CFG[o.needs] == false) end
	end
	check("all options there", mine == 7 + #C.PLACES + 17, mine)
	w.start()
	w.step(1)
	check("nothing moves", (w.root.Position - HOME.Position).Magnitude < 0.01)
	check("nobody listens", count(w.run_.Stepped) == 0 and count(w.input_.JumpRequest) == 0 and count(w.hum:GetPropertyChangedSignal("WalkSpeed")) == 0 and count(w.player.CharacterAdded) == 0)
	check("nothing touched", w.hum.WalkSpeed == 16 and near("gravity", w.workspace.Gravity, 196.2, 0.01) and w.hum.UseJumpPower == true)
	check("nothing sent", #w.log == 0, #w.log)
end

-- values the game writes too -----------------------------------------------------------------------------------------------------
do
	local w = world()
	local C, hum, ws, cam = w.Ctx, w.hum, w.workspace, w.cam
	C.set("WalkFast", true)
	check("faster", hum.WalkSpeed == 50)
	hum.WalkSpeed = 24 -- a boost of the game arrives, or it sets the speed back
	check("a reset by the game does not slow us down", hum.WalkSpeed == 50)
	hum.WalkSpeed = 150
	check("a higher speed of the game wins", hum.WalkSpeed == 150)
	hum.WalkSpeed = 24
	C.set("WalkFastTo", 100)
	check("the slider works at once", hum.WalkSpeed == 100)
	C.set("WalkFast", false)
	check("the game's latest speed is back, not the old one", hum.WalkSpeed == 24, hum.WalkSpeed)
	hum.WalkSpeed = 16
	check("no hands on it any more", hum.WalkSpeed == 16 and count(hum:GetPropertyChangedSignal("WalkSpeed")) == 0)
	C.set("JumpHigh", true)
	check("jumps higher", hum.JumpHeight == 25 and hum.UseJumpPower == false)
	C.set("JumpHigh", false)
	check("jump as before", near("height", hum.JumpHeight, 7.2, 0.01) and hum.UseJumpPower == true and hum.JumpPower == 50)
	local g = ws.Gravity
	C.set("LowGravity", true)
	near("low gravity", ws.Gravity, g * 0.4, 0.01)
	C.set("LowGravityTo", 10)
	near("lower, from the game's value", ws.Gravity, g * 0.1, 0.01)
	C.set("LowGravity", false)
	check("gravity exact", ws.Gravity == g)
	C.set("ZoomOut", true)
	check("zoom", w.player.CameraMaxZoomDistance == 500)
	C.set("ZoomOutTo", 100)
	check("never closer than the game", w.player.CameraMaxZoomDistance == 128)
	C.set("ZoomOut", false)
	C.set("WideView", true)
	for _, v in { 69, 67, 65 } do cam.FieldOfView = v end -- a window of the game opens and moves the view
	check("own view stays", cam.FieldOfView == 90)
	cam.CameraType = Enum.CameraType.Scriptable -- a scene saves, animates and restores it itself
	cam.FieldOfView = 40
	check("a scene is left alone", cam.FieldOfView == 40)
	cam.FieldOfView = 90
	cam.CameraType = Enum.CameraType.Custom
	cam.FieldOfView = 70
	C.set("WideView", false)
	check("view back", cam.FieldOfView == 70 and w.player.CameraMaxZoomDistance == 128 and count(cam:GetPropertyChangedSignal("FieldOfView")) == 0)
	C.set("JumpAir", true)
	w.input_.JumpRequest:Fire()
	w.input_.JumpRequest:Fire()
	check("one jump per press", w.jumps == 1, w.jumps)
	w.step(0.3)
	w.input_.JumpRequest:Fire()
	check("and again in the air", w.jumps == 2)
	C.set("JumpAir", false)
	check("jump listener gone", count(w.input_.JumpRequest) == 0)
	w.start()
	C.set("WalkFast", true)
	w.step(1)
	check("speed also while the farm runs", hum.WalkSpeed == 100)
end

-- fly, walls, freeze: the farm wins -------------------------------------------------------------------------------------------------
do
	local w = world()
	local C, hum, root = w.Ctx, w.hum, w.root
	local head = w.char.Head
	local hat = w.inst("Part", "Hat", w.char, { CFrame = HOME, Size = Vector3.one, CanCollide = false })
	C.set("Fly", true)
	w.step(0.1)
	check("flies, hovers without keys", rig(w) ~= nil and hum.PlatformStand == true and rig(w).VectorVelocity.Magnitude == 0)
	w.cam.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(0, -1, -1)) -- looking ahead and down
	hum.MoveDirection = Vector3.new(0, 0, -1) -- keys, thumbstick or gamepad, all the same here
	w.step(0.05)
	local v = rig(w).VectorVelocity
	check("flies where the camera looks", math.abs(v.Magnitude - 80) < 0.1 and v.Y < -50 and v.Z < -50, tostring(v))
	hum.MoveDirection = Vector3.zero
	w.key("D", "down") -- a game with controls of its own leaves MoveDirection at zero
	w.step(0.05)
	near("sideways with the keys alone", rig(w).VectorVelocity.X, 80, 0.1)
	w.key("D", "up")
	w.key("Space", "down")
	w.step(0.05)
	near("up", rig(w).VectorVelocity.Y, 80, 0.1)
	w.typing = w.inst("TextBox", "Chat")
	w.step(0.05)
	check("not while typing", rig(w).VectorVelocity.Magnitude == 0)
	w.key("F")
	check("a letter in the chat does not land", rig(w) ~= nil)
	w.typing = nil
	w.key("Space", "up")
	w.key("F")
	check("the key lands", rig(w) == nil and hum.PlatformStand == false)
	w.key("F")
	check("and takes off", rig(w) ~= nil)
	C.set("FlyKey", "G")
	w.key("F")
	check("the old key is free", rig(w) ~= nil)
	C.set("NoClip", true)
	w.step(0.05)
	check("through walls", root.CanCollide == false and head.CanCollide == false)
	head.CanCollide = true -- the Humanoid does this every frame
	w.step(0.05)
	check("still through walls", head.CanCollide == false)
	C.set("Freeze", true)
	w.step(0.05)
	check("frozen in the air", root.Anchored == true and rig(w) == nil)
	stand(w, Vector3.new(60, 0, 60))
	w.start()
	w.step(1)
	check("START: everything lets go", root.Anchored == false and rig(w) == nil and hum.PlatformStand == false and head.CanCollide == true and root.CanCollide == true)
	check("a part that never collided stays so", hat.CanCollide == false)
	check("the farm travels undisturbed", w.held > 3 and w.tries - w.held <= 1 and flat(root.Position, Vector3.new(60, 0, 60)) < 1, w.held .. "/" .. w.tries)
	C.setRunning(false)
	w.step(0.5)
	check("back when the farm stops", root.Anchored == true and head.CanCollide == false)
	C.set("Freeze", false)
	w.step(0.05)
	check("flies again", root.Anchored == false and rig(w) ~= nil)
	C.set("Fly", false)
	C.set("NoClip", false)
	check("all given back", rig(w) == nil and #root:GetChildren() == 0 and hum.PlatformStand == false and head.CanCollide == true and count(w.run_.Stepped) == 0)
	root.Anchored = true -- a scene of the game holds the character: not ours to let go
	C.set("Freeze", true)
	C.set("Freeze", false)
	check("the game's anchor stays", root.Anchored == true)
end
do -- a phone: no Space and no Q
	local w = world()
	local C = w.Ctx
	w.input_.TouchEnabled = true
	C.set("Fly", true)
	w.step(0.05)
	local up, down = w.at("up"), w.at("down")
	check("two buttons", up ~= nil and down ~= nil and up.AbsoluteSize.Y >= 44)
	local finger = w.input("Touch")
	up.InputBegan:Fire(finger)
	w.step(0.05)
	near("button up", rig(w).VectorVelocity.Y, 80, 0.1)
	up.InputEnded:Fire(finger)
	down.InputBegan:Fire(finger)
	w.step(0.05)
	near("button down", rig(w).VectorVelocity.Y, -80, 0.1)
	w.start()
	w.step(0.05)
	check("gone with the flight", w.at("up") == nil and rig(w) == nil)
end
do -- one key for two things: landing must not also hide the panel
	local w = world()
	local C = w.Ctx
	local told = 0
	C.Hub = { notify = function(text) told += string.find(text, "Choose another fly key", 1, true) and 1 or 0 end }
	C.option({ tab = "Interface", section = "Keys", kind = "key", key = "HubKey", default = "F", title = "Panel key" })
	C.set("Fly", true)
	w.step(0.05)
	w.key("F")
	w.key("F")
	check("the fly key gives way and says so once", rig(w) ~= nil and told == 1, told)
	C.set("FlyKey", "G")
	w.key("G")
	check("another key works", rig(w) == nil)
end

-- respawn, the end, saved settings ----------------------------------------------------------------------------------------------------
do
	local w = world()
	local C = w.Ctx
	local input = count(w.input_.InputBegan)
	for _, k in REST do C.set(k, true) end
	w.step(0.1)
	local reset = option(C, "Reset character")
	check("reset asks first", reset.confirm == true)
	reset.fn()
	check("reset", w.hum.Health == 0)
	w.step(0.1)
	w.player.Character:Destroy() -- the new one comes in pieces, as in a real game
	local char = w.inst("Model", "Tester", w.workspace)
	w.player.Character = char
	w.player.CharacterAdded:Fire(char)
	w.step(0.5)
	local root = w.inst("Part", "HumanoidRootPart", char, { CFrame = HOME, Size = Vector3.new(2, 2, 1), Anchored = false })
	local hum = w.inst("Humanoid", "Humanoid", char, { Health = 100, WalkSpeed = 18, JumpHeight = 7.2, HipHeight = 2, PlatformStand = false, MoveDirection = Vector3.zero, RigType = Enum.HumanoidRigType.R15 })
	w.step(0.5)
	check("the new character gets everything", hum.WalkSpeed == 50 and hum.JumpHeight == 25 and hum.PlatformStand == true and root.CanCollide == false)
	w.Farm.stop()
	check("unload gives the character back", hum.WalkSpeed == 18 and near("jump", hum.JumpHeight, 7.2, 0.01) and hum.UseJumpPower == true and hum.PlatformStand == false and root.CanCollide == true and #root:GetChildren() == 0)
	check("and the world", near("gravity", w.workspace.Gravity, 196.2, 0.01) and w.player.CameraMaxZoomDistance == 128 and w.cam.FieldOfView == 70)
	check("nobody listens", count(w.run_.Stepped) == 0 and count(w.input_.JumpRequest) == 0 and count(w.player.CharacterAdded) == 0 and count(w.input_.InputBegan) < input + 1 and count(w.workspace:GetPropertyChangedSignal("CurrentCamera")) == 0)
	C.set("WalkFast", false)
	C.set("WalkFast", true)
	check("nothing comes back after the end", hum.WalkSpeed == 18)
	local w2 = world({ files = { [T.GAME.slug .. "_settings.json"] = '{"WalkFast":true,"WalkFastTo":80}' } })
	w2.step(1)
	check("saved settings work from the start", w2.hum.WalkSpeed == 80, w2.hum.WalkSpeed)
	w2.Farm.stop()
	check("and end", w2.hum.WalkSpeed == 16)
end

-- places ----------------------------------------------------------------------------------------------------------------------------------
do
	local w = world()
	local C, root = w.Ctx, w.root
	for _, p in C.PLACES do
		root.CFrame = HOME
		local said = go(w, "Places/" .. p.title)
		check("arrives at " .. p.title, said == "You are at " .. p.title, said)
		check("the farm stays stopped", w.Farm.running == false and C.stayLeft() == nil)
		if p.pad then
			local pad = C.pad(p.pad)
			check("beside the pad, not on it: " .. p.title, flat(root.Position, pad.Position) < 10 and math.abs(root.Position.Z - pad.Position.Z) > pad.Size.Z / 2 + 1)
		end
		near("on the floor", root.Position.Y, 3, 0.1)
	end
	local where, open, sent = nil, false, 0
	C.place({ title = "Cave", card = "Zones", at = function() return where end, lock = function() return not open and "It needs 3 rebirths" or nil end })
	C.place({ title = "Island", at = function() return where end, far = function(fire) sent += 1 fire("Click") where = Vector3.new(900, 0, 900) return true end })
	C.place({ "Tower", Vector3.new(1500, 40, 0), exact = true })
	C.place({ "Spawn", Vector3.new(99, 0, 99) }) -- the name is taken
	C.place({ title = "Nowhere" })
	check("every place is a button", option(C, "Cave").kind == "button" and option(C, "Cave").section == "Zones" and option(C, "Spawn").section == "Places")
	check("a wrong entry is only noted", string.find(C.LOG[#C.LOG], "Nowhere has no position", 1, true) ~= nil, C.LOG[#C.LOG])
	check("locked says why", call(w, option(C, "Cave").fn) == "Cave is locked. It needs 3 rebirths")
	open = true
	root.CFrame = HOME
	check("not there right now", go(w, "Zones/Cave") == "Could not get to Cave. Try again in a moment" and (root.Position - HOME.Position).Magnitude < 0.1)
	where = Vector3.new(30, 0, -30)
	check("a function as the position", go(w, "Zones/Cave") == "You are at Cave" and flat(root.Position, where) < 0.1)
	where = nil
	check("the game's own teleport first", go(w, "Places/Island") == "You are at Island" and sent == 1 and #w.sent("Click") == 1 and flat(root.Position, Vector3.new(900, 0, 900)) < 0.1)
	root.CFrame = HOME
	local most, last = 0, root.Position
	root:GetPropertyChangedSignal("CFrame"):Connect(function()
		most = math.max(most, (root.Position - last).Magnitude)
		last = root.Position
	end)
	go(w, "Places/Tower")
	check("a long way in steps", flat(root.Position, Vector3.new(1500, 0, 0)) < 0.1 and most <= 401, most)
	near("exact height", root.Position.Y, 43, 0.1)
	-- the player's own place
	root.CFrame = CFrame.new(150, 23, -100) -- on a roof the look for the floor would miss
	option(C, "Save this place").fn()
	check("saved in the file", string.find(w.files[T.GAME.slug .. "_settings.json"], "150.0 20.0 -100.0", 1, true) ~= nil)
	root.CFrame = HOME
	call(w, option(C, "Go back to it").fn)
	check("back at the exact spot", (root.Position - Vector3.new(150, 23, -100)).Magnitude < 0.1, tostring(root.Position))
	-- a run must not be left by a click
	C.inRun = function() return true end
	check("not during a run", string.find(go(w, "Places/Spawn"), "You are in a run", 1, true) == 1 and root.Position.X == 150)
	check("nothing but the one call", #w.log == 1)
	C.inRun = function() return false end
	root.Anchored = true -- a scene of the game
	w.start()
	check("a trip that fails lets the farm go on at once", string.find(go(w, "Places/Spawn"), "Could not get to", 1, true) == 1 and w.Farm.running == true and C.stayLeft() == nil)
end

-- stay here and pause the farm --------------------------------------------------------------------------------------------------------------
do
	local w = world()
	local C, root, Farm = w.Ctx, w.root, w.Farm
	local WORK, PAD = Vector3.new(60, 0, 20), Vector3.new(0, 0, 60)
	stand(w, WORK)
	w.start()
	w.step(3)
	local since = Farm.started
	local said, took = go(w, "Places/Daily pad")
	check("message with the time", said == "You are at Daily pad. The farm goes on in 60 s", said)
	check("quick", took < 1.5, took)
	check("on a break", Farm.running == false and math.abs(C.stayLeft() - 60) < 2 and string.find(Farm.phase, "on a break", 1, true) == 1, Farm.phase)
	w.step(30)
	check("the farm leaves the player alone", flat(root.Position, PAD) < 10 and string.find(Farm.phase, "on a break", 1, true) == 1, Farm.phase)
	go(w, "Places/Spawn")
	check("another click starts the time again", C.stayLeft() > 55)
	C.set("TpStay", 100)
	w.step(80)
	check("the slider counts at once", Farm.running == false)
	w.step(25)
	check("goes on by itself, back at work", Farm.running == true and C.stayLeft() == nil and flat(root.Position, WORK) < 1)
	check("the clock of the run goes on, nothing kept as a STOP", Farm.started == since and C.CFG.StoppedAt == 0)
	go(w, "Places/Spawn")
	C.pressStart()
	w.step(1)
	check("START ends the break", Farm.running == true and C.stayLeft() == nil and Farm.started == since)
	go(w, "Places/Spawn")
	C.pressStart()
	C.pressStart()
	w.step(200)
	check("START and STOP: stays stopped", Farm.running == false and C.stayLeft() == nil and C.CFG.StoppedAt > 0)
	C.pressStart()
	w.step(1)
	go(w, "Places/Spawn")
	option(C, "Stay stopped").fn()
	w.step(150)
	check("stay stopped", Farm.running == false and C.CFG.StoppedAt > 0)
	C.pressStart()
	w.step(1)
	go(w, "Places/Spawn")
	option(C, "Continue now").fn()
	w.step(1)
	check("continue now", Farm.running == true)
	go(w, "Places/Spawn")
	option(C, "Pause the farm").fn() -- 99_main: a pause takes the place of the break
	w.step(150)
	check("a pause is stronger than the break", Farm.running == false and C.stayLeft() == nil and string.find(Farm.phase, "paused", 1, true) == 1, Farm.phase)
	C.pressStart()
	C.set("TpStay", 0)
	w.step(1)
	local text = go(w, "Places/Spawn")
	check("no break wanted", text == "You are at Spawn" and Farm.running == true and C.stayLeft() == nil, text)
	C.set("TpStay", 60)
	local late = false
	C.job("slow", 1, function() -- a job on its way when the click comes
		if late then return false end
		late = true
		C.waitFor(function() return not Farm.running end, 60)
		C.waitFor(function() return false end, 0.5)
		root.CFrame = CFrame.new(-100, 3, -100)
		return true
	end)
	w.step(1)
	go(w, "Places/Daily pad")
	w.step(5)
	check("the trip waits for the job to give up", flat(root.Position, PAD) < 10, tostring(root.Position))
	C.set("Freeze", true)
	w.step(0.1)
	check("frozen on the break", root.Anchored == true)
	go(w, "Places/Spawn")
	w.step(0.1)
	check("a frozen player can travel", flat(root.Position, Vector3.zero) < 1 and root.Anchored == true)
	Farm.stop()
	w.step(120)
	check("unload lets go and nothing starts again", root.Anchored == false and C.stayLeft() == nil and Farm.running == false)
end

-- click teleport ---------------------------------------------------------------------------------------------------------------------------------
do
	local w = world()
	local C, root = w.Ctx, w.root
	local SPOT = Vector3.new(150, 0, -60)
	local over = SPOT
	w.cam._p.ViewportPointToRay = function() return { Origin = over + Vector3.new(0, 60, 0), Direction = Vector3.new(0, -1, 0) } end
	local function click(processed)
		w.input_.InputBegan:Fire(w.input("MouseButton1"), processed == true)
		w.step(1)
		return flat(root.Position, SPOT) < 1
	end
	w.key("LeftControl", "down")
	check("off by default", not click())
	local before = count(w.input_.InputBegan)
	C.set("ClickTp", true)
	w.key("LeftControl", "up")
	check("a plain click does nothing", not click())
	w.key("LeftControl", "down")
	check("a click on a button does nothing", not click(true))
	check("Ctrl + click goes there", click() and math.abs(root.Position.Y - 3) < 0.1, tostring(root.Position))
	root.CFrame = HOME
	w.start()
	w.step(1)
	check("the farm takes a break for it", click() and w.Farm.running == false and C.stayLeft() ~= nil)
	over = Vector3.new(5000, 0, 5000)
	root.CFrame = HOME
	check("the sky is no place", not click())
	C.set("ClickTp", false)
	check("no listener left", count(w.input_.InputBegan) == before)
end

-- through the real panel ------------------------------------------------------------------------------------------------------------------------
do
	local w = world({ parts = { "91_player.luau", "95_hub.luau", "97_ui.luau" } })
	w.step(1)
	w.start()
	w.Ctx.Hub.open("Teleports")
	w.step(0.5)
	local row
	for _, d in w.player.PlayerGui:GetDescendants() do
		if d.Name == "Rebirth pad" then row = d end
	end
	for _, d in row and row:GetDescendants() or {} do
		if d:IsA("GuiButton") then d.Activated:Fire() end
	end
	w.step(2)
	check("a click in the panel", flat(w.root.Position, w.Ctx.pad("Rebirth").Position) < 10 and w.Farm.running == false and w.Ctx.stayLeft() ~= nil, w.Farm.phase)
	w.Farm.stop()
end
T.done("player")
