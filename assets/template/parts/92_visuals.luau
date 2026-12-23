-- Tab Visuals (more FPS, less on the screen, black screen while AFK) and the free camera (tab Player).
-- Nothing here sends anything and nothing of the game is deleted. Everything is off by default.
-- The game's parts may fill Ctx.POPUPS = { { gui = function() -> window or label } or { module = function() -> table, name = "showPopUp" }, ... }:
-- then there is a switch "Hide pop-ups" for them
--<<PURE
-- does this input come from the player? The anti AFK of the farm presses F15, or as a fallback the right mouse button at 0, 0
function Logic.visReal(key, kind, x, y)
	if key == "F15" or kind == "Focus" or kind == "None" then
		return false
	end
	if string.sub(tostring(kind), 1, 5) == "Mouse" and x == 0 and y == 0 then
		return false
	end
	return true
end
-- does it end the black screen? Moving the mouse over the window does not, a click, a tap or a key does
function Logic.visWakes(key, kind, x, y)
	return Logic.visReal(key, kind, x, y) and (kind == "MouseButton1" or kind == "Touch" or kind == "Keyboard" or string.sub(tostring(kind), 1, 7) == "Gamepad")
end
-- the FPS limit to set now, nil = the one the player had before
function Logic.visCap(limit, black, blackLimit)
	return black and tonumber(blackLimit) or tonumber(limit)
end
function Logic.visMeter(fps, ping)
	return (fps and ("%d FPS"):format(math.floor(fps + 0.5)) or "- FPS") .. "   " .. (ping and ("%d ms"):format(math.floor(ping + 0.5)) or "- ms")
end
function Logic.visTime(s)
	s = math.max(0, math.floor(s))
	return s >= 3600 and ("%dh%02dm"):format(s // 3600, s % 3600 // 60) or s >= 60 and ("%dm%02ds"):format(s // 60, s % 60) or s .. "s"
end
-- everything "Set up for AFK" switches on
Logic.VIS_AFK = { "VisLow", "VisNoEffects", "VisNoPlayers", "VisMute", "VisBlack" }
--PURE>>
do
	local Lighting: any = game:GetService("Lighting")
	local genv: any = (getgenv and getgenv()) or _G
	local WS: any = Workspace
	local UIS: any = UserInputService
	local Run: any = RunService
	local api: any = Ctx

	local function rights() -- the game's own functions can leave this thread without the right to create windows (seen live)
		local set = setthreadidentity or genv.setthreadidentity
		if type(set) == "function" then
			pcall(set, 8)
		end
	end
	local function say(text, kind: string?)
		local hub = api.Hub
		if hub and hub.notify then
			pcall(hub.notify, text, kind or "info")
		end
	end

	-- switches: every one is a list of undo steps, off = run them backwards ------------------------------
	local features: any = {} -- key -> start(undo, alive)
	local live: any = {} -- key -> its undo steps while it is on
	local function stop(key)
		local steps = live[key]
		if not steps then
			return
		end
		live[key] = nil
		rights()
		for i = #steps, 1, -1 do
			local ok, err = pcall(steps[i])
			if not ok then
				Ctx.log("visuals " .. key .. " could not undo a step: " .. tostring(err))
			end
		end
	end
	local function start(key): boolean -- false when it failed at once
		if live[key] or not Farm.alive or not features[key] then
			return false
		end
		local steps, good = {}, true
		live[key] = steps
		local function alive()
			return live[key] == steps and Farm.alive
		end
		local function undo(fn) -- switched off while the start was still waiting for something: undo at once
			if live[key] == steps then
				table.insert(steps, fn)
			else
				pcall(fn)
			end
		end
		task.spawn(function()
			rights()
			local ok, err = pcall(features[key], undo, alive)
			if not ok then
				good = false
				Ctx.log("visuals " .. key .. " error: " .. tostring(err))
				if live[key] == steps then
					stop(key)
				end
			end
		end)
		return good
	end
	local ready = false -- saved switches wait until the game has loaded
	local wants: any = {} -- key -> is it on? For what is more than one plain switch
	local normal: any = {} -- setting -> its value in the normal view, for the settings that are no switches
	local function apply(key)
		local on = CFG[key] == true
		if wants[key] then
			on = wants[key]()
		end
		if ready and on then
			start(key)
		else
			stop(key)
		end
	end
	local function loop(alive, seconds, name, fn)
		task.spawn(function()
			while alive() do
				rights()
				Ctx.try("visuals " .. name, fn)
				task.wait(seconds)
			end
		end)
	end

	-- one property of one instance, held by any number of switches: the last one wins, and only the last one to go gives the value of the game
	-- back. So "Hide effects" and "Hide other players" can go off in any order. watched = the game writes it too while we hold it: what it
	-- wants is remembered. Without that the value only comes back if nobody has changed it since
	local held: any = setmetatable({}, { __mode = "k" })
	local OWN = "PanelView" -- the name of everything made here and in 93_looks
	local NIL = {}
	local function write(r, inst, prop, value)
		r.busy = true -- the change event comes at once or at the end of the frame, depending on the game
		if value == NIL then
			inst[prop] = nil
		else
			inst[prop] = value
		end
		r.busy = false
		r.wrote = inst[prop] -- read back: Roblox may round a number
	end
	local function grip(inst, prop, me, value, watched)
		held[inst] = held[inst] or {}
		local r = held[inst][prop]
		if not r then
			local v = inst[prop]
			r = { orig = if v == nil then NIL else v, owners = {} }
			held[inst][prop] = r
		end
		if watched and not r.conn then
			r.conn = inst:GetPropertyChangedSignal(prop):Connect(function()
				local v = inst[prop]
				if r.busy or #r.owners == 0 or v == r.wrote then
					return
				end
				r.orig = if v == nil then NIL else v
				write(r, inst, prop, r.owners[#r.owners].value)
			end)
		end
		table.insert(r.owners, { me = me, value = value })
		write(r, inst, prop, value)
	end
	local function release(inst, prop, me)
		local r = held[inst] and held[inst][prop]
		if not r then
			return
		end
		for i, o in r.owners do
			if o.me == me then
				table.remove(r.owners, i)
				break
			end
		end
		local last = r.owners[#r.owners]
		if last then
			write(r, inst, prop, last.value)
			return
		end
		held[inst][prop] = nil
		if next(held[inst]) == nil then
			held[inst] = nil
		end
		if r.conn then
			r.conn:Disconnect()
		elseif inst[prop] ~= r.wrote then
			return
		end
		write(r, inst, prop, r.orig)
	end
	local function hold(undo, inst, prop, value) -- something the game writes too
		if inst then
			local me = {}
			grip(inst, prop, me, value, true)
			undo(function()
				release(inst, prop, me)
			end)
		end
	end
	-- a set of changes that go on many instances: take(inst, prop, value), back(inst), all of it goes back at the end
	local function memo(undo): any
		local me: any = {}
		local took: any = {}
		function me.take(inst, prop, value)
			local mine = took[inst]
			if not (mine and mine[prop]) and (inst[prop] ~= value or held[inst] and held[inst][prop]) then
				mine = mine or {}
				mine[prop] = true
				took[inst] = mine
				grip(inst, prop, me, value, false)
			end
		end
		function me.back(inst)
			local mine = took[inst]
			if mine then
				took[inst] = nil
				for prop in mine do
					pcall(release, inst, prop, me)
				end
			end
		end
		undo(function()
			for inst in table.clone(took) do
				me.back(inst)
			end
		end)
		return me
	end

	-- the same change for every instance of some classes. One engine query for what is there, then only events for what comes and goes
	local rules: any = {} -- class -> list of rules
	local seen: any = nil
	local function watch()
		if next(rules) == nil then
			for _, c in seen or {} do
				c:Disconnect()
			end
			seen = nil
		elseif not seen then
			seen = {
				WS.DescendantAdded:Connect(function(inst)
					for _, r in rules[inst.ClassName] or {} do
						r.take(inst)
					end
				end),
				WS.DescendantRemoving:Connect(function(inst) -- parked, not only destroyed: it leaves the way the game made it
					for _, r in rules[inst.ClassName] or {} do
						r.back(inst)
					end
				end),
			}
		end
	end
	local function every(class): any
		local ok, list = pcall(function()
			return WS:QueryDescendants(class)
		end)
		return ok and type(list) == "table" and list or WS:GetDescendants()
	end
	local function rule(undo, alive, classes, prop, value, skip: any?): any
		local m = memo(undo)
		local r: any = { back = m.back }
		function r.take(inst)
			if inst.Name ~= OWN and not (skip and skip(inst)) then
				m.take(inst, prop, value)
			end
		end
		undo(function() -- runs before the memo gives the values back
			for _, class in classes do
				local list = rules[class]
				local i = list and table.find(list, r)
				if i then
					table.remove(list, i)
					if #list == 0 then
						rules[class] = nil
					end
				end
			end
			watch()
		end)
		if not alive() then
			return r
		end
		for _, class in classes do
			rules[class] = rules[class] or {}
			table.insert(rules[class], r)
		end
		watch()
		local n = 0
		for _, class in classes do
			for _, inst in every(class) do
				if inst.ClassName == class then
					r.take(inst)
				end
				n += 1
				if n % 3000 == 0 then -- thousands of parts: spread over some frames
					task.wait()
					if not alive() then
						return r
					end
				end
			end
		end
		return r
	end

	-- own windows --------------------------------------------------------------------------------
	local FONT, BOLD = Enum.Font.BuilderSansMedium, Enum.Font.BuilderSansBold
	local TEXT, SOFT, BACK = Color3.fromRGB(236, 238, 243), Color3.fromRGB(168, 174, 186), Color3.fromRGB(12, 13, 17)
	local function new(class, props, parent): any
		local o: any = Instance.new(class)
		for k, v in props do
			o[k] = v
		end
		o.Parent = parent
		return o
	end
	local function label(parent, props): any
		local all: any = { BackgroundTransparency = 1, BorderSizePixel = 0, Font = FONT, TextSize = 18, TextColor3 = TEXT, Text = "" }
		for k, v in props do
			all[k] = v
		end
		return new("TextLabel", all, parent)
	end
	local function screen(undo, order): any
		rights()
		local roots: any = {}
		pcall(function()
			table.insert(roots, (gethui and gethui()) or nil)
		end)
		pcall(function()
			table.insert(roots, game:GetService("CoreGui"))
		end)
		table.insert(roots, LocalPlayer:FindFirstChild("PlayerGui"))
		local s = new("ScreenGui", { Name = OWN, ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = order, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, nil)
		undo(function()
			s:Destroy()
		end)
		for _, root in roots do
			if pcall(function()
				s.Parent = root
			end) and s.Parent then
				return s
			end
		end
		error("no place for a window")
	end
	local function put(inst, prop, v)
		if inst[prop] ~= v then
			inst[prop] = v
		end
	end

	-- frames and ping: counted only while somebody looks ------------------------------------------
	local meter: any = { asked = 0, frames = 0, from = 0, fps = nil, conn = nil }
	local function fpsNow(): any
		meter.asked = os.clock()
		if not meter.conn then
			meter.frames, meter.from, meter.fps = 0, os.clock(), nil
			meter.conn = Run.Heartbeat:Connect(function()
				meter.frames += 1
				local now = os.clock()
				if now - meter.from >= 1 then
					meter.fps = meter.frames / (now - meter.from)
					meter.frames, meter.from = 0, now
					if now - meter.asked > 3 and meter.conn then
						meter.conn:Disconnect()
						meter.conn = nil
					end
				end
			end)
		end
		return meter.fps
	end
	local function pingNow(): any
		local ok, ms = pcall(function(): any
			return (game:GetService("Stats") :: any).Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		if ok and type(ms) == "number" then
			return ms
		end
		ok, ms = pcall(function(): any
			return (LocalPlayer :: any):GetNetworkPing() * 1000
		end)
		return ok and type(ms) == "number" and ms or nil
	end

	-- FPS limit ------------------------------------------------------------------------------------
	local setCap: any = setfpscap or genv.setfpscap
	local getCap: any = getfpscap or genv.getfpscap
	local canCap = type(setCap) == "function"
	local black: any = { on = false }
	local before: any = nil -- the limit from before the first change
	local function readCap(): number
		local ok, v = pcall(function(): any
			return getCap()
		end)
		if ok and type(v) == "number" then
			return v
		end
		ok, v = pcall(function(): any
			return ((UserSettings :: any)():GetService("UserGameSettings") :: any).FramerateCap
		end)
		return ok and type(v) == "number" and v > 0 and v or 60 -- Roblox's own standard
	end
	-- the limit may stay in the executor on the way to the next server, this copy does not: so the settings file knows the one from before.
	-- Without this the next copy takes our 15 for the player's own limit and keeps it for good
	local kept: any = Ctx.setting("FpsKept", {}) -- { was, now } while a limit is set, else empty
	if canCap and type(kept.was) == "number" and type(kept.now) == "number" and (type(getCap) ~= "function" or math.abs(readCap() - kept.now) < 1) then
		before = kept.was
	end
	local function cap()
		if not canCap then
			return
		end
		local want: any = Farm.alive and Logic.visCap(ready and CFG.VisFps, black.on, CFG.VisBlackFps) or nil
		if want then
			before = before or readCap()
			pcall(setCap, want)
		elseif before then
			pcall(setCap, before)
			before = nil
		end
		local note: any = before and { was = math.min(before, 1e4), now = want } or {} -- JSON has no "endless"
		if note.was ~= CFG.FpsKept.was or note.now ~= CFG.FpsKept.now then
			CFG.FpsKept = note
			Ctx.saveSettings()
		end
	end

	-- black screen -----------------------------------------------------------------------------------
	local lastInput = os.clock()
	local function render(on)
		pcall(function()
			Run:Set3dRenderingEnabled(on)
		end)
	end
	local function read(input: any): (any, any, any, any)
		local p = input.Position
		return input.KeyCode and input.KeyCode.Name, input.UserInputType and input.UserInputType.Name, p and p.X, p and p.Y
	end
	features.black = function(undo, alive)
		black.on = true
		undo(function()
			black.on = false
			lastInput = os.clock()
			render(true)
			cap()
		end)
		local s = screen(undo, 100000)
		local cover = new("TextButton", { Name = "Cover", Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = BACK, Size = UDim2.fromScale(1, 1), Active = true }, s)
		local box = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -48, 0, 256) }, cover)
		new("UISizeConstraint", { MaxSize = Vector2.new(460, 256) }, box)
		label(box, { Font = BOLD, TextSize = 30, Size = UDim2.new(1, 0, 0, 36), Text = api.GAME and api.GAME.name or "Farm" })
		local rows: any = {
			{ (api.goal or not Ctx.MONEY) and "Goal" or Ctx.MONEY.label, 60, function() -- 80_brain or the game's part sets Ctx.goal, 90_report adds the time left
				return api.goal and (api.goalText or api.goal)() or Ctx.MONEY and Logic.fmtLg(Ctx.lg(Ctx.MONEY.path)) or "-"
			end },
			{ "Now", 40, function()
				return tostring(Farm.phase or "-")
			end },
			{ "Running for", 40, function()
				return Farm.running and Logic.visTime(os.clock() - (Farm.started or os.clock())) or "The farm is stopped"
			end },
		}
		local y = 60
		for _, row in rows do
			new("Frame", { BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(32, 35, 43), Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 1) }, box)
			label(box, { TextColor3 = SOFT, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(0, y), Size = UDim2.new(0.3, 0, 0, row[2]), Text = row[1] })
			row.text = label(box, { TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = true, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.new(0.3, 0, 0, y), Size = UDim2.new(0.7, 0, 0, row[2]) })
			y += row[2]
		end
		label(box, { TextColor3 = SOFT, TextSize = 17, Position = UDim2.new(0, 0, 1, -28), Size = UDim2.new(1, 0, 0, 28), Text = "Click to come back" })
		local function back()
			stop("black")
		end
		local a = cover.Activated:Connect(back)
		local b = UIS.InputBegan:Connect(function(input: any)
			if Logic.visWakes(read(input)) then
				task.defer(back)
			end
		end)
		undo(function()
			a:Disconnect()
			b:Disconnect()
		end)
		render(false) -- last: when a part above fails the player still sees the game
		cap()
		loop(alive, 1, "black screen", function()
			for _, row in rows do
				local ok, v = pcall(row[3])
				put(row.text, "Text", ok and v or "-")
			end
		end)
	end
	features.VisBlack = function(undo, alive)
		lastInput = os.clock()
		local function felt(input: any)
			if Logic.visReal(read(input)) then
				lastInput = os.clock()
			end
		end
		local a, b = UIS.InputBegan:Connect(felt), UIS.InputChanged:Connect(felt)
		undo(function()
			a:Disconnect()
			b:Disconnect()
			stop("black")
		end)
		loop(alive, 2, "AFK timer", function()
			if not black.on and os.clock() - lastInput >= CFG.VisBlackAfter * 60 then
				start("black")
			end
		end)
	end

	-- low graphics, effects, other players ----------------------------------------------------------------
	features.VisLow = function(undo, alive)
		hold(undo, Lighting, "GlobalShadows", false)
		local function effect(inst)
			if inst:IsA("PostEffect") then
				hold(undo, inst, "Enabled", false)
			end
		end
		for _, inst in Lighting:GetChildren() do
			effect(inst)
		end
		local c = Lighting.ChildAdded:Connect(effect)
		undo(function()
			c:Disconnect()
		end)
		pcall(function()
			local r = (settings :: any)().Rendering
			local old = r.QualityLevel
			r.QualityLevel = Enum.QualityLevel.Level01
			undo(function()
				r.QualityLevel = old
			end)
		end)
		local ground = WS:FindFirstChildOfClass("Terrain")
		if ground then
			for prop, v in { WaterWaveSize = 0, WaterWaveSpeed = 0, WaterReflectance = 0 } do
				pcall(hold, undo, ground, prop, v)
			end
			pcall(function() -- scripts cannot reach the grass of the terrain, the executor can
				local get: any, set: any = gethiddenproperty or genv.gethiddenproperty, sethiddenproperty or genv.sethiddenproperty
				if get(ground, "Decoration") == true then
					set(ground, "Decoration", false)
					undo(function()
						set(ground, "Decoration", true)
					end)
				end
			end)
		end
		local PLASTIC = Enum.Material.Plastic
		rule(undo, alive, { "MeshPart", "Part", "UnionOperation" }, "Material", Enum.Material.SmoothPlastic, function(inst)
			return inst.Material == PLASTIC -- looks the same, thousands of writes less
		end)
		rule(undo, alive, { "Texture" }, "Transparency", 1)
		rule(undo, alive, { "PointLight", "SpotLight", "SurfaceLight" }, "Enabled", false)
	end
	local EMITTERS: any = { "ParticleEmitter", "Trail", "Beam", "Fire", "Smoke", "Sparkles" }
	features.VisNoEffects = function(undo, alive)
		rule(undo, alive, EMITTERS, "Enabled", false)
	end
	features.VisNoPlayers = function(undo, alive)
		-- only made see-through: a character taken out of the Workspace breaks the game's own scripts that look for it
		local m = memo(undo)
		local wires: any = {} -- player -> { own = connections, body = connections of the character }
		local function dress(inst)
			if inst:IsA("BasePart") or inst:IsA("Decal") then
				m.take(inst, "LocalTransparencyModifier", 1) -- only this client, and Transparency itself stays what the game wrote
			elseif inst:IsA("BillboardGui") or inst:IsA("Light") or inst:IsA("Highlight") or table.find(EMITTERS, inst.ClassName) then
				m.take(inst, "Enabled", false)
			elseif inst:IsA("Humanoid") then
				m.take(inst, "DisplayDistanceType", Enum.HumanoidDisplayDistanceType.None) -- the name over the head
			end
		end
		local function cut(list)
			for _, c in list do
				c:Disconnect()
			end
			table.clear(list)
		end
		undo(function()
			for _, w in wires do
				cut(w.own)
				cut(w.body)
			end
		end)
		local function follow(p)
			if p == LocalPlayer or wires[p] or not alive() then
				return
			end
			local w: any = { own = {}, body = {} }
			wires[p] = w
			local function body(char)
				cut(w.body)
				if char and alive() then
					table.insert(w.body, char.DescendantAdded:Connect(dress)) -- clothes and tools come later
					for _, inst in char:GetDescendants() do
						dress(inst)
					end
				end
			end
			table.insert(w.own, p.CharacterAdded:Connect(body))
			table.insert(w.own, p.CharacterRemoving:Connect(function(char)
				cut(w.body)
				for _, inst in char:GetDescendants() do
					m.back(inst)
				end
			end))
			body(p.Character)
		end
		local a = Players.PlayerAdded:Connect(follow)
		local b = Players.PlayerRemoving:Connect(function(p)
			local w = wires[p]
			wires[p] = nil
			if w then
				cut(w.own)
				cut(w.body)
			end
		end)
		undo(function()
			a:Disconnect()
			b:Disconnect()
		end)
		for _, p in Players:GetPlayers() do
			follow(p)
		end
	end

	-- less on the screen --------------------------------------------------------------------------------------
	features.VisNoGui = function(undo)
		local place: any = LocalPlayer:FindFirstChild("PlayerGui")
		local function take(inst)
			-- TouchGui holds the thumbstick and the jump button of a phone. The panel and our own windows stand here when gethui is missing
			if inst:IsA("ScreenGui") and inst.Name ~= "TouchGui" and not string.find(inst.Name, "Panel", 1, true) then
				hold(undo, inst, "Enabled", false)
			end
		end
		for _, inst in place:GetChildren() do
			take(inst)
		end
		local c = place.ChildAdded:Connect(take) -- windows with ResetOnSpawn are made new after every death
		undo(function()
			c:Disconnect()
		end)
	end
	-- the game looks its functions up at every call, so another one can stand in for a while. Only for drawing: a function that also sends the
	-- next request (an auto roll that rolls on when its animation ends) must keep running, or the feature stops with its picture
	local function swap(undo, m, name, instead: any?): boolean
		local old = type(m) == "table" and rawget(m, name)
		local stand = instead or function() end
		if type(old) ~= "function" or not pcall(function()
			m[name] = stand
		end) then
			return false -- renamed, or a frozen table
		end
		undo(function()
			if rawget(m, name) == stand then
				m[name] = old
			end
		end)
		return true
	end
	features.VisNoPopups = function(undo)
		for _, p: any in api.POPUPS or {} do
			local ok, x = pcall(p.gui or p.module)
			rights()
			if ok and x and p.gui then
				hold(undo, x, x:IsA("LayerCollector") and "Enabled" or "Visible", false)
			elseif not (ok and swap(undo, x, p.name, p.instead)) then
				Ctx.log("a pop-up of the game was not found: " .. tostring(p.name or x))
			end
		end
	end
	-- sounds: all of them go into one silent group. A volume would be written again by Roblox's own falling and landing sounds
	features.VisMute = function(undo, alive)
		local place: any = game:GetService("SoundService")
		local quiet = new("SoundGroup", { Name = "Quiet", Volume = 0 }, place)
		undo(function()
			quiet:Destroy()
		end)
		local r = rule(undo, alive, { "Sound" }, "SoundGroup", quiet)
		if not alive() then
			return
		end
		local function take(inst)
			if inst:IsA("Sound") then
				r.take(inst)
			end
		end
		for _, root: any in { place, LocalPlayer:FindFirstChild("PlayerGui") } do
			for _, inst in root:GetDescendants() do
				take(inst)
			end
			local a, b = root.DescendantAdded:Connect(take), root.DescendantRemoving:Connect(r.back)
			undo(function()
				a:Disconnect()
				b:Disconnect()
			end)
		end
	end

	-- extra view -------------------------------------------------------------------------------------------
	features.VisBright = function(undo)
		local white = Color3.new(1, 1, 1)
		local day: any = { Ambient = white, OutdoorAmbient = white, Brightness = 2, ClockTime = 14, FogEnd = 100000, ExposureCompensation = 0, GlobalShadows = false }
		for prop, v in day do
			hold(undo, Lighting, prop, v) -- a day and night cycle writes ClockTime all the time
		end
		local air = Lighting:FindFirstChildOfClass("Atmosphere")
		hold(undo, air, "Density", 0)
		hold(undo, air, "Haze", 0)
	end
	local CORNERS: any = { ["Bottom left"] = { 0, 1, 12, -12 }, ["Bottom right"] = { 1, 1, -12, -12 }, ["Top left"] = { 0, 0, 12, 64 }, ["Top right"] = { 1, 0, -12, 64 } }
	features.VisStats = function(undo, alive)
		local s = screen(undo, 50)
		local at = CORNERS[CFG.VisStatsCorner] or CORNERS["Bottom left"]
		local plate = new("Frame", { BorderSizePixel = 0, BackgroundColor3 = BACK, BackgroundTransparency = 0.2, AnchorPoint = Vector2.new(at[1], at[2]), Position = UDim2.new(at[1], at[3], at[2], at[4]), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(144, 30) }, s)
		new("UICorner", { CornerRadius = UDim.new(0, 8) }, plate)
		new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, plate)
		local t = label(plate, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(1, 1) })
		loop(alive, 1, "ping and FPS", function()
			local line = { Logic.visMeter(fpsNow(), pingNow()) }
			if Ctx.allowed("VisStatsMore", "Players") then
				table.insert(line, #Players:GetPlayers() .. " players")
			end
			local _, root = Ctx.character()
			if root and Ctx.allowed("VisStatsMore", "Position") then
				local at = root.Position
				table.insert(line, ("%d, %d, %d"):format(math.floor(at.X + 0.5), math.floor(at.Y + 0.5), math.floor(at.Z + 0.5)))
			end
			if Ctx.allowed("VisStatsMore", "Clock") then
				table.insert(line, tostring(os.date("%H:%M")))
			end
			put(t, "Text", table.concat(line, "   "))
		end)
	end

	-- free camera ------------------------------------------------------------------------------------------------
	-- The farm moves the character directly, never through the camera, so it goes on. One list of undo steps gives everything back, also after an error
	local SCRIPTED, CUSTOM = Enum.CameraType.Scriptable, Enum.CameraType.Custom
	local KEYS: any = Enum.KeyCode
	function api.freeCam(): boolean -- 91_player: a flying character hangs still, the keys belong to the camera
		return live.free ~= nil
	end
	local function everyFrame(undo, step)
		local failed = false
		Run:BindToRenderStep("PanelCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
			if failed then
				return
			end
			local ok, err = pcall(step, dt)
			if not ok then
				failed = true
				Ctx.log("camera error: " .. tostring(err))
				task.defer(function()
					if Farm.alive then
						say("The camera is back to normal", "warn")
						Ctx.set("CamMode", "Normal")
					end
				end)
			end
		end)
		undo(function()
			Run:UnbindFromRenderStep("PanelCamera")
		end)
	end
	features.free = function(undo)
		local now = WS.CurrentCamera
		local was = now.CameraType == SCRIPTED and CUSTOM or now.CameraType -- a scene of the game runs: never end stuck in it
		undo(function()
			local cam = WS.CurrentCamera
			local _, _, hum = Ctx.character()
			if hum and not (cam.CameraSubject and cam.CameraSubject:IsDescendantOf(WS)) then -- a new character came in the meantime
				cam.CameraSubject = hum
			end
			cam.CameraType = was
			if Farm.alive and api.playerApply then -- the own field of view (91_player) waits while another camera is on
				pcall(api.playerApply)
			end
		end)
		local pos = now.CFrame.Position
		local MOST = math.rad(80)
		local pitch, yaw = now.CFrame:ToEulerAnglesYXZ()
		pitch = math.clamp(pitch, -MOST, MOST)
		-- the character does not walk with the keys of the camera
		local actions: any = game:GetService("ContextActionService")
		actions:BindActionAtPriority("PanelCameraKeys", function()
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value + 100, KEYS.W, KEYS.A, KEYS.S, KEYS.D, KEYS.Q, KEYS.E, KEYS.Space, KEYS.LeftShift, KEYS.Up, KEYS.Down, KEYS.Left, KEYS.Right)
		undo(function()
			actions:UnbindAction("PanelCameraKeys")
		end)
		local RIGHT = Enum.UserInputType.MouseButton2
		local mouse: any = nil -- how the mouse was before the right button went down
		local function letMouse()
			if mouse then
				UIS.MouseBehavior = mouse
				mouse = nil
			end
		end
		undo(letMouse)
		local a = UIS.InputBegan:Connect(function(input: any, processed)
			local p = input.Position
			if not processed and not mouse and input.UserInputType == RIGHT and Logic.visReal("Unknown", "MouseButton2", p and p.X, p and p.Y) then
				mouse = UIS.MouseBehavior
				UIS.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
			end
		end)
		local b = UIS.InputEnded:Connect(function(input: any)
			if input.UserInputType == RIGHT then
				letMouse()
			end
		end)
		undo(function()
			a:Disconnect()
			b:Disconnect()
		end)
		local function down(key): number
			return UIS:IsKeyDown(key) and 1 or 0
		end
		everyFrame(undo, function(dt)
			now = WS.CurrentCamera
			if not now then
				return
			elseif now.CameraType ~= SCRIPTED then -- the first frame, or a new character or the end of a scene gave it back
				was = now.CameraType
				now.CameraType = SCRIPTED
			end
			if mouse then
				if UIS:IsMouseButtonPressed(RIGHT) then
					local d = UIS:GetMouseDelta()
					yaw -= d.X * 0.005
					pitch = math.clamp(pitch - d.Y * 0.005, -MOST, MOST)
				else -- let go outside the window
					letMouse()
				end
			end
			local turn = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
			if not UIS:GetFocusedTextBox() then
				local way = turn.RightVector * (down(KEYS.D) - down(KEYS.A)) + turn.LookVector * (down(KEYS.W) - down(KEYS.S)) + Vector3.new(0, down(KEYS.E) - down(KEYS.Q), 0)
				if way.Magnitude > 0.01 then
					pos += way.Unit * (CFG.CamSpeed * (1 + 2 * down(KEYS.LeftShift)) * dt)
				end
			end
			now.CFrame = CFrame.new(pos) * turn
			now.Focus = now.CFrame * CFrame.new(0, 0, -10) -- Roblox draws the map finer around this point
		end)
		say('Free camera is on. Choose "Normal" to get back')
	end
	local function camera()
		stop("free")
		if not ready or CFG.CamMode ~= "Free" then
			return
		elseif UIS.KeyboardEnabled == false then -- a profile from a PC
			say("The free camera needs a keyboard", "warn")
			Ctx.set("CamMode", "Normal")
		elseif not start("free") and Farm.alive then
			say("The camera could not be moved, it stays normal", "warn")
			Ctx.set("CamMode", "Normal")
		end
	end

	-- the options ---------------------------------------------------------------------------------------------
	local count: any = {}
	local function option(section, o)
		count[section] = (count[section] or 0) + 1
		o.tab, o.section, o.order = o.tab or "Visuals", section, count[section]
		return Ctx.option(o)
	end
	local function toggle(section, key, title, hint: string?)
		option(section, { kind = "toggle", key = key, default = false, title = title, hint = hint, changed = function()
			apply(key)
		end })
	end
	local function again(key) -- a detail changed: build it new
		return function()
			stop(key)
			apply(key)
		end
	end
	option("Quick setup", { kind = "info", title = "Right now", fn = function()
		return Logic.visMeter(fpsNow(), pingNow())
	end })
	option("Quick setup", { kind = "button", title = "Set up for AFK", hint = "Everything that saves power, black screen included", fn = function()
		for _, key in Logic.VIS_AFK do
			Ctx.set(key, true)
		end
		return ("Done. The screen turns black after %d min without you"):format(CFG.VisBlackAfter)
	end })
	option("Quick setup", { kind = "button", title = "Restore normal view", hint = "Switches everything on this tab off", fn = function()
		stop("watch")
		for key, v in normal do
			Ctx.set(key, v)
		end
		for key in features do
			if CFG[key] == true then
				Ctx.set(key, false)
			end
		end
		if canCap then
			Ctx.set("VisFps", "Off")
		end
		return "The game looks normal again"
	end })

	if canCap then
		option("More FPS", { kind = "choice", key = "VisFps", default = "Off", title = "FPS limit", hint = "Low saves power, high is smoother", values = { "Off", "15", "30", "60", "120", "240" }, changed = cap })
	end
	toggle("More FPS", "VisLow", "Low graphics", "No shadows, glow, textures and lamps")
	toggle("More FPS", "VisNoEffects", "Hide effects", "No particles, trails and beams")
	toggle("More FPS", "VisNoPlayers", "Hide other players", "Their names too, only for you")

	toggle("AFK screen", "VisBlack", "Black screen while AFK", "Stops drawing the world, the farm goes on")
	option("AFK screen", { kind = "slider", key = "VisBlackAfter", default = 5, min = 1, max = 30, step = 1, unit = "min", title = "Turn black after", hint = "Minutes without mouse or keyboard", needs = "VisBlack" })
	if canCap then
		option("AFK screen", { kind = "choice", key = "VisBlackFps", default = "Same", title = "FPS while black", hint = "Very low can slow the farm a little", values = { { "Same", "No change" }, "15", "30", "60" }, needs = "VisBlack", changed = cap })
	end
	option("AFK screen", { kind = "button", title = "Show it now", hint = "Click anywhere to come back", fn = function()
		task.wait(0.3) -- the click on the button must not wake it at once
		start("black")
	end })

	toggle("Less clutter", "VisNoGui", "Hide game windows", "Buttons and numbers of the game, not this panel")
	if api.POPUPS and #api.POPUPS > 0 then
		toggle("Less clutter", "VisNoPopups", "Hide pop-ups", "Windows that open by themselves")
	end
	toggle("Less clutter", "VisMute", "Mute game sounds", "Music, clicks and steps")

	toggle("Extra view", "VisBright", "Full bright", "Always day, no fog and no shadows")
	toggle("Extra view", "VisStats", "Show ping and FPS")
	option("Extra view", { kind = "choice", key = "VisStatsCorner", default = "Bottom left", title = "Corner", values = { "Bottom left", "Bottom right", "Top left", "Top right" }, needs = "VisStats", changed = again("VisStats") })
	option("Extra view", { kind = "multi", key = "VisStatsMore", default = { Players = true, Position = true, Clock = true }, title = "Also show", values = { "Players", "Position", "Clock" }, needs = "VisStats", changed = again("VisStats") })

	option("Free camera", { tab = "Player", kind = "choice", key = "CamMode", default = "Normal", title = "Camera", hint = "Look around while the farm goes on", values = { "Normal", "Free" }, changed = camera })
	option("Free camera", { tab = "Player", kind = "slider", key = "CamSpeed", default = 60, min = 10, max = 300, step = 10, title = "Free camera speed", hint = "WASD, E up, Q down, Shift faster, right mouse to look" })
	CFG.CamMode = "Normal" -- never after a new start: the player would come back to a camera that does not follow

	-- for 93_looks and for the parts of a game
	;(Ctx :: any).Vis = { features = features, wants = wants, normal = normal, start = start, stop = stop, apply = apply, again = again, loop = loop, hold = hold, rule = rule, screen = screen,
		new = new, label = label, put = put, option = option, toggle = toggle, say = say, black = black, own = OWN, bold = BOLD }

	-- Farm.stop() disconnects everything in Ctx.conns, so this puts the game back as it was
	table.insert(Ctx.conns, { Disconnect = function()
		ready = false
		local keys = {}
		for key in live do
			table.insert(keys, key)
		end
		for _, key in keys do
			stop(key)
		end
		cap()
		if meter.conn then
			meter.conn:Disconnect()
			meter.conn = nil
		end
	end } :: any)
	task.spawn(function() -- what was on last time: once the game has built its map and windows
		Ctx.waitFor(function()
			local ok, loaded = pcall(function(): any
				return (game :: any):IsLoaded()
			end)
			return not Farm.alive or (not ok or loaded == true) and Ctx.character() ~= nil
		end, 30, 0.5)
		if not Farm.alive then
			return
		end
		ready = true
		cap()
		for key in features do
			if key ~= "black" and key ~= "free" then
				apply(key)
			end
		end
	end)
end
