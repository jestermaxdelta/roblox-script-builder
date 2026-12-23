-- Tabs Teleports (go to the places of the game) and Player (speed, jump, flying, camera). Client side only, everything is off by default.
-- The game fills the list in 05_game, Ctx.PLACES = { { title = "Spawn", at = position }, { title = "Shop pad", pad = "Shop" } }, or later with
-- Ctx.place({ ... }). Fields: title, and at = Vector3 on or above the floor or function() -> Vector3, nil while that part of the map is not there,
-- or pad = id for Ctx.pad: you land beside it, because standing on a pad can already use it (a reset). { "Spawn", position } works too.
-- Optional: card = title of its card, lock = function() -> what is missing or nil, exact = true: at is where the feet go, no search for the floor,
-- far = function(fire) -> boolean: the game's own teleport for a place whose part of the map is not loaded; fire is Ctx.fire while the farm rests
--<<PURE
do
	-- one entry of Ctx.PLACES in any of its spellings -> { id, title, card, at, pad, lock, exact, far }, or nil and what is wrong with it
	function Logic.placeRead(p): (any, string?)
		if type(p) ~= "table" then
			return nil, "not a table"
		end
		local title, at = p.title or p[1], p.at or p.position or p[2]
		if type(title) ~= "string" or title == "" then
			return nil, "no title"
		elseif at == nil and p.pad == nil then
			return nil, title .. " has no position"
		end
		local card = p.card or "Places"
		return { id = card .. "/" .. title, title = title, card = card, at = at, pad = p.pad, lock = p.lock, exact = p.exact == true, far = p.far }, nil
	end
	function Logic.placeWait(s) -- "60 s", "2m30s"
		s = math.max(0, math.ceil(s))
		return s < 120 and s .. " s" or ("%dm%02ds"):format(s // 60, s % 60)
	end
	-- the player's own place as text for the settings file: "x y z"
	function Logic.spotText(x, y, z)
		return ("%.1f %.1f %.1f"):format(x, y, z)
	end
	function Logic.spotRead(text): (number?, number?, number?)
		local a, b, c = string.match(tostring(text or ""), "^(%-?%d+%.?%d*) (%-?%d+%.?%d*) (%-?%d+%.?%d*)$")
		local x, y, z = tonumber(a), tonumber(b), tonumber(c)
		if x and y and z and math.max(math.abs(x), math.abs(y), math.abs(z)) < 1e5 then
			return x, y, z
		end
		return nil, nil, nil
	end
	-- the other key setting that uses the same key right now, or nil. options = Ctx.options, cfg = Ctx.CFG
	function Logic.keyTwin(key, options, cfg): any
		local name = cfg[key]
		for _, o in options do
			if o.kind == "key" and o.key ~= key and name ~= nil and name ~= "" and cfg[o.key] == name and not (o.needs and cfg[o.needs] ~= true) then
				return o
			end
		end
		return nil
	end
end
--PURE>>
do
	local FAR = 400 -- studs. Direct moves held up to 438 live. Further away the floor may not be loaded: place.far first
	local api = Ctx :: any
	local over = false -- the script was stopped: nothing may be switched on again
	local function say(what, kind): any -- a notification, or the text itself for a panel without them
		local H = api.Hub
		if H and H.notify then
			(H.answer or H.notify)(what, kind or "info")
			return nil
		end
		return what
	end
	local function flat(a, b)
		return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
	end
	local function standing(root, hum): number -- from the feet to the middle of the root part
		return hum.RigType == Enum.HumanoidRigType.R15 and hum.HipHeight + root.Size.Y / 2 or 3
	end
	local function notNow(): string? -- Ctx.inRun is set by the section that starts runs, rounds or raids
		local ok, busy = pcall(Ctx.inRun)
		return ok and busy and "You are in a run. Leaving now would end it" or nil
	end

	-- moving ---------------------------------------------------------------------------------------------------
	local moving = false -- a trip is on its way: a frozen character has to let go for it
	local frozen: any = nil -- the root part we anchored
	local frame: any = function() end -- below: brings fly, walls and freeze in line with the switches
	local function hop(feet): boolean
		local c, root, hum = Ctx.character()
		if not c or root.Anchored then -- anchored by the game, a scene of its own
			return false
		end
		local from, target = root.Position, feet + Vector3.new(0, standing(root, hum), 0)
		for _ = 1, 50 do -- longer jumps in one piece are not verified live
			local way = target - root.Position
			local last = way.Magnitude <= FAR
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = CFrame.new(last and target or root.Position + way.Unit * FAR) * root.CFrame.Rotation
			task.wait(last and 0.3 or 0.12)
			if last or over or not root.Parent then
				break
			end
		end
		local c2, now = Ctx.character()
		return c2 ~= nil and (flat(now.Position, feet) < 12 or flat(now.Position, feet) < flat(now.Position, from))
	end
	-- Ctx.fire is closed while the farm stands still, and this click comes from the player. No wait in between, so no job sees it
	local function fireNow(...): any
		local was = Farm.running
		Farm.running = true
		local ok, sent = pcall(Ctx.fire, ...)
		Farm.running = was
		return ok and sent
	end
	local function near(feet): boolean
		local c, root = Ctx.character()
		return c ~= nil and (root.Position - feet).Magnitude <= FAR
	end
	local function feetOf(p): any -- where to stand, or nil while that part of the map is not there
		if p.pad ~= nil then
			local pad = Ctx.pad(p.pad)
			return pad and Ctx.ground((pad.CFrame * CFrame.new(0, 0, pad.Size.Z / 2 + 4)).Position) or nil
		end
		local at = p.at
		if type(at) == "function" then
			local ok, v = pcall(at)
			at = ok and v or nil
		end
		return at and (p.exact and at or Ctx.ground(at)) or nil
	end
	local function goPlace(p): boolean
		local feet = feetOf(p)
		if feet and near(feet) then
			return hop(feet)
		elseif p.far then
			if p.far(fireNow) == false then
				return false
			end
		elseif not feet then
			return false
		end
		Ctx.waitFor(function() -- that part of the map loads now
			feet = feetOf(p)
			return feet ~= nil and (near(feet) or not p.far)
		end, 4, 0.2)
		return feet ~= nil and hop(feet)
	end

	-- a click sends the farm on a break, so that it does not take the character back at once ------------------------
	local stay: any = nil -- { title, at, since = Farm.started, stopped = CFG.StoppedAt }
	local function goOn(since)
		stay = nil
		if Farm.alive and not over then
			Ctx.setRunning(true)
			Farm.started = since -- the break does not restart the clock of the run
		end
	end
	local function left(s): number
		return math.max(0, s.at + CFG.TpStay - os.clock())
	end
	local function watch(mine)
		task.spawn(function()
			while Farm.alive and stay == mine do
				if Farm.running then -- START was pressed
					stay = nil
					Farm.started = mine.since
				elseif CFG.StoppedAt ~= mine.stopped then -- START and then STOP: it stays stopped
					stay = nil
				elseif left(mine) <= 0 then
					goOn(mine.since)
				else
					task.wait(0.2)
				end
			end
		end)
	end
	function api.stayLeft(): (number?, string?) -- seconds until the farm goes on and where the player is, or nil
		if stay then
			return left(stay), stay.title
		end
		return nil, nil
	end
	function api.stayEnd(on) -- true = the farm goes on now, false = it stays stopped
		local s = stay
		if not s then
			return
		elseif on then
			goOn(s.since)
		else
			stay = nil
			CFG.StoppedAt = os.time()
			Farm.phase = "stopped"
			Ctx.saveSettings()
		end
	end
	local function trip(title, go): (boolean, string) -- arrived, message
		local why = notNow()
		if moving then
			return false, "Still on the way"
		elseif over or not Farm.alive then
			return false, "The script was stopped"
		elseif why then
			return false, why
		elseif not Ctx.character() then
			return false, "Wait until your character is back"
		end
		moving = true
		local before = stay
		local was, since, stopped = Farm.running or before ~= nil, before and before.since or Farm.started, CFG.StoppedAt
		stay = nil
		if Farm.running then
			Ctx.setRunning(false)
			Farm.phase = "on a break for a teleport"
			Ctx.waitFor(function() -- the job that is on its way gives up as soon as it sees the break
				return not Ctx.busy
			end, 5)
		end
		frame()
		local ok, there = pcall(go)
		moving = false
		if not ok then
			Ctx.log("teleport to " .. title .. " error: " .. tostring(there))
			there = false
		end
		if over then
			return false, "The script was stopped"
		end
		local rest = ""
		if was and not Farm.running and CFG.StoppedAt == stopped then
			if there and CFG.TpStay > 0 then
				stay = { title = title, at = os.clock(), since = since, stopped = stopped }
				Farm.phase = "on a break: you are at " .. title -- 99_main leaves a phase that begins like this alone
				watch(stay)
				rest = ". The farm goes on in " .. Logic.placeWait(CFG.TpStay)
			else
				goOn(since)
			end
		end
		frame()
		if not there then
			return false, "Could not get to " .. title .. ". Try again in a moment"
		end
		return true, "You are at " .. title .. rest
	end
	local function visit(title, go): any
		local ok, text = trip(title, go)
		return say(text, ok and "good" or "warn")
	end
	function api.visitPoint(title, feet): any -- for other sections: any point of the map, for example next to a player
		return visit(title, function()
			return hop(feet)
		end)
	end

	local T = "Teleports"
	Ctx.option({ tab = T, section = "Right now", kind = "info", title = "Farm", order = 1, fn = function()
		local rest, where = api.stayLeft()
		return moving and "on the way" or rest and ("at %s, goes on in %s"):format(tostring(where), Logic.placeWait(rest)) or Farm.running and "running" or "stopped"
	end })
	Ctx.option({ tab = T, section = "Right now", kind = "button", title = "Continue now", hint = "Ends the break after a teleport", order = 2, fn = function()
		if not stay then
			return say("There is no break right now", "info")
		end
		api.stayEnd(true)
		return say("The farm goes on", "good")
	end })
	Ctx.option({ tab = T, section = "Right now", kind = "button", title = "Stay stopped", hint = "The farm waits until you press START", order = 3, fn = function()
		if not stay then
			return say("There is no break right now", "info")
		end
		api.stayEnd(false)
		return say("The farm stays stopped", "good")
	end })
	Ctx.option({ tab = T, section = "Right now", kind = "slider", key = "TpStay", default = 60, min = 0, max = 300, step = 5, unit = "s", order = 4,
		title = "Stay there for", hint = "The farm waits this long, then it goes on by itself" })
	Ctx.option({ tab = T, section = "Right now", kind = "toggle", key = "ClickTp", default = false, order = 5,
		title = "Click teleport", hint = "Left Ctrl + click on the ground brings you there", changed = function()
			api.playerApply()
		end })

	-- every place is one button, so the panel and its search know it. Ctx.goPlace(id) goes there
	local byId: any = {}
	function api.goPlace(id): any
		local p = byId[id]
		if not p then
			return nil
		end
		local ok, why = pcall(p.lock or function() end)
		if ok and type(why) == "string" then
			return say(p.title .. " is locked. " .. why, "warn")
		end
		return visit(p.title, function()
			return goPlace(p)
		end)
	end
	local function add(raw)
		local p, wrong = Logic.placeRead(raw)
		if not p then
			Ctx.log("a place is left out: " .. tostring(wrong))
		elseif not byId[p.id] then
			byId[p.id] = p
			Ctx.option({ tab = T, section = p.card, kind = "button", title = p.title, fn = function()
				return api.goPlace(p.id)
			end })
		end
	end
	for _, p in api.PLACES or {} do
		add(p)
	end
	api.place = add -- for a part that loads later or finds its places while playing

	Ctx.setting("MyPlace", "")
	Ctx.option({ tab = T, section = "My place", kind = "button", title = "Save this place", hint = "Remembers where you stand now", fn = function()
		local c, root, hum = Ctx.character()
		if not c then
			return say("Wait until your character is back", "warn")
		end
		Ctx.set("MyPlace", Logic.spotText(root.Position.X, root.Position.Y - standing(root, hum), root.Position.Z))
		return say("Saved. Go back to it whenever you like", "good")
	end })
	Ctx.option({ tab = T, section = "My place", kind = "button", title = "Go back to it", hint = "Brings you to the place you saved", fn = function()
		local x, y, z = Logic.spotRead(CFG.MyPlace)
		if not x then
			return say("Save a place first", "warn")
		end
		return visit("your place", function()
			return hop(Vector3.new(x, y, z)) -- the exact height: a look for the floor from above would find a roof
		end)
	end })

	-- Player: values the game owns ------------------------------------------------------------------------------------
	-- The game writes these too: speed boosts, sprinting, windows that move the field of view. So a value is only held: whatever the game
	-- writes in the meantime is remembered, and that is what comes back at the end, not the number from before the switch
	local held: any = {}
	local function same(a, b): boolean
		if type(a) == "number" and type(b) == "number" then
			return math.abs(a - b) < 0.01 -- Roblox keeps 32 bit numbers
		end
		return a == b
	end
	local function letGo(name)
		local h = held[name]
		if h then
			held[name] = nil
			pcall(function()
				h.conn:Disconnect()
			end)
			pcall(function()
				if same(h.inst[h.prop], h.ours) then
					h.inst[h.prop] = h.base
				end
			end)
		end
	end
	local function hold(name, inst: any, prop, want: any, skip: any?) -- want(value of the game) -> value to hold; nil or false = give it back
		if not inst or not want then
			letGo(name)
			return
		end
		local h = held[name]
		if h and h.inst ~= inst then
			letGo(name)
			h = nil
		end
		if not h then
			h = { inst = inst, prop = prop, base = inst[prop] }
			held[name] = h
			h.ours = h.base
			h.conn = inst:GetPropertyChangedSignal(prop):Connect(function()
				if held[name] == h then
					h.check()
				end
			end)
		end
		h.check = function()
			if skip and skip() then
				return
			end
			local now = inst[prop]
			if not same(now, h.ours) then
				h.base = now
			end
			local v = want(h.base)
			h.ours = v
			if not same(now, v) then
				inst[prop] = v
			end
		end
		h.check()
	end

	-- fly, walls, freeze: looked at every frame, and only while the farm stands still. The farm wins ----------------------------
	local flying = true -- the key lands and takes off again while the switch stays on
	local rig: any = nil
	local lift: any = { up = false, down = false } -- the two buttons of a touch screen
	local function liftButtons(): any -- a phone has no Space and no Q
		if not UserInputService.TouchEnabled then
			return nil
		end
		local gui: any = nil
		local ok = pcall(function()
			gui = Instance.new("ScreenGui")
			gui.Name = "PanelLift"
			gui.ResetOnSpawn = false
			for i, way in { "up", "down" } do
				local b: any = Instance.new("TextButton")
				b.Name = way
				b.Text = way == "up" and "Up" or "Down"
				b.TextSize = 18
				b.Font = Enum.Font.BuilderSansBold
				b.TextColor3 = Color3.fromRGB(236, 238, 243)
				b.BackgroundColor3 = Color3.fromRGB(12, 13, 17)
				b.BackgroundTransparency = 0.25
				b.AnchorPoint = Vector2.new(1, 0.5)
				b.Position = UDim2.new(1, -16, 0.4, i == 1 and -34 or 34) -- above the jump button of Roblox
				b.Size = UDim2.fromOffset(64, 60)
				b.Parent = gui
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, 10)
				corner.Parent = b
				b.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.Touch then
						lift[way] = true
					end
				end)
				b.InputEnded:Connect(function(input) -- also when the finger slides off the button
					if input.UserInputType == Enum.UserInputType.Touch then
						lift[way] = false
					end
				end)
			end
			gui.Parent = (gethui and gethui()) or LocalPlayer:FindFirstChild("PlayerGui")
		end)
		if not ok and gui then
			pcall(gui.Destroy, gui)
			return nil
		end
		return gui
	end
	local function dropRig()
		local r = rig
		rig = nil
		if r then
			letGo("limp")
			lift.up, lift.down = false, false
			for _, x in r.parts do
				pcall(x.Destroy, x)
			end
			pcall(function() -- or the character shoots on with the speed of the flight
				r.root.AssemblyLinearVelocity = Vector3.zero
			end)
		end
	end
	local function makeRig(root, hum)
		local at = Instance.new("Attachment")
		at.Name = "PanelFly"
		at.Parent = root
		local push = Instance.new("LinearVelocity")
		push.Attachment0 = at
		push.RelativeTo = Enum.ActuatorRelativeTo.World
		push.MaxForce = math.huge
		push.VectorVelocity = Vector3.zero
		push.Parent = root
		local turn = Instance.new("AlignOrientation")
		turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
		turn.Attachment0 = at
		turn.MaxTorque = math.huge
		turn.Responsiveness = 60
		turn.CFrame = root.CFrame.Rotation
		turn.Parent = root
		rig = { root = root, push = push, turn = turn, parts = { push, turn, at } }
		local buttons = liftButtons()
		if buttons then
			table.insert(rig.parts, buttons)
		end
		hold("limp", hum, "PlatformStand", function()
			return true
		end)
	end
	local function steer(hum)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		elseif api.freeCam and api.freeCam() then -- the same keys move the free camera (92_visuals): hang still
			rig.push.VectorVelocity = Vector3.zero
			return
		end
		local ahead, right = camera.CFrame.LookVector, camera.CFrame.RightVector
		local level = Vector3.new(ahead.X, 0, ahead.Z)
		if level.Magnitude > 0.01 then
			level = level.Unit
			rig.turn.CFrame = CFrame.lookAt(Vector3.zero, level)
		end
		local function down(key)
			return UserInputService:IsKeyDown(key) and 1 or 0
		end
		local typing = UserInputService:GetFocusedTextBox() ~= nil
		-- MoveDirection is the game's own reading of keys, thumbstick and gamepad: level, and turned with the camera
		local go = hum.MoveDirection
		local along, across = go:Dot(level), go:Dot(right)
		if go.Magnitude < 0.05 and not typing then -- a game with controls of its own does not fill it
			along, across = down(Enum.KeyCode.W) - down(Enum.KeyCode.S), down(Enum.KeyCode.D) - down(Enum.KeyCode.A)
		end
		local way = ahead * along + right * across
		if lift.up or not typing and down(Enum.KeyCode.Space) == 1 then
			way += Vector3.new(0, 1, 0)
		end
		if lift.down or not typing and down(Enum.KeyCode.Q) == 1 then
			way -= Vector3.new(0, 1, 0)
		end
		rig.push.VectorVelocity = way.Magnitude > 0.05 and way.Unit * (CFG.FlySpeed * math.min(1, way.Magnitude)) or Vector3.zero
	end
	local ghost: any = { parts = {}, off = {}, at = -1, body = nil }
	local function solid() -- everything we switched off collides again
		for p in ghost.off do
			pcall(function()
				p.CanCollide = true
			end)
		end
		ghost.off = {}
		ghost.body = nil
	end
	local function passThrough(body)
		if ghost.body ~= body or os.clock() - ghost.at > 1 then -- hats and tools come later
			if ghost.body and ghost.body ~= body then
				solid()
			end
			ghost.body, ghost.at, ghost.parts = body, os.clock(), {}
			for _, p in body:GetDescendants() do
				if p:IsA("BasePart") then
					table.insert(ghost.parts, p)
				end
			end
		end
		for _, p in ghost.parts do
			if p.CanCollide then -- the Humanoid switches some of them on again every frame
				p.CanCollide = false
				ghost.off[p] = true
			end
		end
	end
	frame = function()
		local body, root, hum = Ctx.character()
		local free = body ~= nil and not Farm.running and not over
		local ice = free and CFG.Freeze and not moving
		if frozen and (not ice or frozen ~= root) then
			pcall(function()
				frozen.Anchored = false
			end)
			frozen = nil
		end
		if ice and not frozen and not root.Anchored then -- anchored by the game (a scene): leave it alone
			root.Anchored = true
			frozen = root
		end
		if free and CFG.Fly and flying and not CFG.Freeze and not moving then
			if rig and rig.root ~= root then
				dropRig()
			end
			if not rig then
				makeRig(root, hum)
			end
			steer(hum)
		elseif rig then
			dropRig()
		end
		if free and CFG.NoClip then
			passThrough(body)
		elseif ghost.body then
			solid()
		end
	end

	-- listeners exist only while something needs them ----------------------------------------------------------------
	local wires: any = {}
	local function wire(name, on, signal, fn)
		if on and not over then
			if not wires[name] then
				wires[name] = signal():Connect(fn)
			end
		elseif wires[name] then
			local c = wires[name]
			wires[name] = nil
			pcall(function()
				c:Disconnect()
			end)
		end
	end
	local jumpAt = 0
	local function airJump()
		local c, _, hum = Ctx.character()
		if c and not rig and os.clock() - jumpAt >= 0.25 then -- the request repeats while the key is held
			jumpAt = os.clock()
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local function clickTo()
		local camera, c = Workspace.CurrentCamera, LocalPlayer.Character
		if not camera or not c then
			return
		end
		local at = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(at.X, at.Y)
		rayParams.FilterDescendantsInstances = { c }
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * FAR, rayParams)
		if not hit then
			say("Nothing to stand on there", "warn")
			return
		end
		visit("the spot you clicked", function()
			return hop(hit.Position)
		end)
	end
	local toldKey = false
	local function onInput(input, processed)
		if processed then -- a click on a button or a letter in the chat
			return
		elseif CFG.ClickTp and input.UserInputType == Enum.UserInputType.MouseButton1 and UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
			task.spawn(clickTo)
		elseif CFG.Fly and input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == CFG.FlyKey then
			local H = api.Hub
			if H and H.picking and H.picking() then -- the press that chooses the key
				return
			end
			-- one press must not land and start the farm (or hide the panel) at once: the other key wins, and the player hears it once
			local twin = Logic.keyTwin("FlyKey", Ctx.options, CFG)
			if twin then
				if not toldKey then
					toldKey = true
					say(CFG.FlyKey .. " is also: " .. tostring(twin.title) .. ". Choose another fly key", "warn")
				end
				return
			end
			flying = not flying
			frame()
		end
	end
	local NAMES: any = {
		WalkFast = "faster walking", JumpHigh = "higher jumps", JumpAir = "infinite jump", Fly = "fly", NoClip = "walk through walls", Freeze = "freeze",
		LowGravity = "low gravity", ZoomOut = "zoom", WideView = "field of view", ClickTp = "click teleport",
	}
	local function atLeast(key): any -- never below what the game itself gives
		return function(base)
			return math.max(base, CFG[key])
		end
	end
	local apply: any = nil
	local function reborn(char) -- a new character: everything that belongs to it once more
		task.spawn(function()
			if Ctx.waitFor(function() -- it comes in pieces
				return over or (LocalPlayer.Character == char and Ctx.character() ~= nil)
			end, 20, 0.1) and not over then
				apply()
			end
		end)
	end
	apply = function()
		local on = not over
		local _, _, hum = Ctx.character()
		hold("walk", hum, "WalkSpeed", on and CFG.WalkFast and atLeast("WalkFastTo"))
		hold("jump", hum, "JumpHeight", on and CFG.JumpHigh and atLeast("JumpHighTo"))
		hold("jumpMode", hum, "UseJumpPower", on and CFG.JumpHigh and function()
			return false
		end)
		hold("gravity", Workspace, "Gravity", on and CFG.LowGravity and function(base)
			return base * CFG.LowGravityTo / 100
		end)
		hold("zoom", LocalPlayer, "CameraMaxZoomDistance", on and CFG.ZoomOut and atLeast("ZoomOutTo"))
		local camera: any = Workspace.CurrentCamera
		hold("view", camera, "FieldOfView", on and CFG.WideView and function()
			return CFG.WideViewTo
		end, function() -- a scene of the game has the camera: it saves, animates and restores the value itself
			return on and camera.CameraType == Enum.CameraType.Scriptable
		end)
		wire("camera", CFG.WideView, function()
			return Workspace:GetPropertyChangedSignal("CurrentCamera")
		end, function()
			apply()
		end)
		wire("jump", CFG.JumpAir, function()
			return UserInputService.JumpRequest
		end, airJump)
		wire("input", CFG.ClickTp or CFG.Fly, function()
			return UserInputService.InputBegan
		end, onInput)
		wire("body", CFG.WalkFast or CFG.JumpHigh or CFG.Fly or CFG.NoClip or CFG.Freeze, function()
			return LocalPlayer.CharacterAdded
		end, reborn)
		wire("frame", CFG.Fly or CFG.NoClip or CFG.Freeze, function()
			return RunService.Stepped -- before the physics step, so walls are open in time
		end, function()
			Ctx.try("player", frame)
		end)
		frame()
	end
	api.playerApply = apply
	table.insert(Ctx.conns, { Disconnect = function() -- Farm.stop: give everything back at once, a new copy may start right after
		over = true
		stay = nil
		apply()
	end } :: any)

	local P = "Player"
	local function changed()
		apply()
	end
	local function resting(what): any -- these three wait while the farm works: say so when one is switched on
		return function(on)
			flying = true
			apply()
			if on and Farm.running then
				say(what .. " starts when the farm is stopped", "info")
			end
		end
	end
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	Ctx.option({ tab = P, section = "Walking", kind = "toggle", key = "WalkFast", default = false, title = "Faster walking", hint = "Never slower than the game", changed = changed })
	Ctx.option({ tab = P, section = "Walking", kind = "slider", key = "WalkFastTo", default = 50, min = 20, max = 200, step = 5, title = "Walk speed", needs = "WalkFast", changed = changed })
	Ctx.option({ tab = P, section = "Walking", kind = "toggle", key = "JumpHigh", default = false, title = "Higher jumps", changed = changed })
	Ctx.option({ tab = P, section = "Walking", kind = "slider", key = "JumpHighTo", default = 25, min = 10, max = 100, step = 5, title = "Jump height", needs = "JumpHigh", changed = changed })
	Ctx.option({ tab = P, section = "Walking", kind = "toggle", key = "JumpAir", default = false, title = "Infinite jump", hint = "Jump again in the air", changed = changed })

	Ctx.option({ tab = P, section = "Flying", kind = "toggle", key = "Fly", default = false, title = "Fly",
		hint = touch and "Two buttons for up and down. Only while stopped" or "Space up, Q down. Only while the farm is stopped", changed = resting("Flying") })
	Ctx.option({ tab = P, section = "Flying", kind = "slider", key = "FlySpeed", default = 80, min = 20, max = 300, step = 10, title = "Fly speed", needs = "Fly" })
	Ctx.option({ tab = P, section = "Flying", kind = "key", key = "FlyKey", default = "F", title = "Fly key", hint = "Press it to land and to take off again", needs = "Fly", changed = function()
		toldKey = false
	end })

	Ctx.option({ tab = P, section = "Body", kind = "toggle", key = "NoClip", default = false, title = "Walk through walls", hint = "Only while the farm is stopped", changed = resting("Walking through walls") })
	Ctx.option({ tab = P, section = "Body", kind = "toggle", key = "Freeze", default = false, title = "Freeze character", hint = "Hold still. Only while the farm is stopped", changed = resting("Freezing") })
	Ctx.option({ tab = P, section = "Body", kind = "toggle", key = "LowGravity", default = false, title = "Low gravity", hint = "You fall slower and jump further", changed = changed })
	Ctx.option({ tab = P, section = "Body", kind = "slider", key = "LowGravityTo", default = 40, min = 10, max = 90, step = 5, unit = "%", title = "Gravity", needs = "LowGravity", changed = changed })

	Ctx.option({ tab = P, section = "View", kind = "toggle", key = "ZoomOut", default = false, title = "Zoom out further", changed = changed })
	Ctx.option({ tab = P, section = "View", kind = "slider", key = "ZoomOutTo", default = 500, min = 100, max = 2000, step = 50, title = "Furthest zoom", needs = "ZoomOut", changed = changed })
	Ctx.option({ tab = P, section = "View", kind = "toggle", key = "WideView", default = false, title = "Own field of view", hint = "Higher shows more to the left and right", changed = changed })
	Ctx.option({ tab = P, section = "View", kind = "slider", key = "WideViewTo", default = 90, min = 40, max = 120, step = 5, title = "Field of view", needs = "WideView", changed = changed })

	Ctx.option({ tab = P, section = "Character", kind = "button", title = "Reset character", hint = "You start again at the spawn", confirm = true, fn = function()
		local c, _, hum = Ctx.character()
		local why = notNow()
		if not c or why then
			return say(why or "Your character is on its way already", "warn")
		end
		hum.Health = 0
		return say("Your character starts again", "good")
	end })
	Ctx.row("Player extras", function()
		local on = {}
		for k, name in NAMES do
			if CFG[k] then
				table.insert(on, name)
			end
		end
		table.sort(on)
		return #on > 0 and table.concat(on, ", ") or "none"
	end)
	for k in NAMES do
		if CFG[k] then -- left on last time
			apply()
			reborn(LocalPlayer.Character)
			break
		end
	end
end
