-- 92_visuals: every switch is off by default, on = works, off and Farm.stop() = exactly as before, also for things the game makes or writes meanwhile
local T = require("../testlib").toy()
local roblox = require("@lune/roblox")
local Enum, Color3, Vector2, Vector3, CFrame = roblox.Enum, roblox.Color3, roblox.Vector2, roblox.Vector3, roblox.CFrame
local check, count = T.check, T.F.listeners
local SWITCHES = { "VisLow", "VisNoEffects", "VisNoPlayers", "VisNoGui", "VisNoPopups", "VisMute", "VisBright", "VisStats", "VisBlack" }
-- runs in front of the script: a drawing module of the game, and the list Ctx.POPUPS the way 05_game would write it, there as soon as Ctx is
local DRAWER = "getgenv().Drawer = { showReward = function() getgenv().shown = (getgenv().shown or 0) + 1 end }; "
local POPUPS = [[
	setmetatable(getgenv(), { __newindex = function(g, k, farm)
		rawset(g, k, farm)
		if k ~= "ScriptFarm" then return end
		setmetatable(farm, { __newindex = function(f, name, ctx)
			rawset(f, name, ctx)
			if name ~= "ctx" then return end
			local gui = game:GetService("Players").LocalPlayer.PlayerGui
			ctx.POPUPS = {
				{ gui = function() return gui.Offers end },
				{ gui = function() return gui.Main.Reward end },
				{ module = function() return getgenv().Drawer end, name = "showReward" },
				{ module = function() return getgenv().Drawer end, name = "gone" },
			}
		end })
	end });
]]

local function world(o)
	o = o or {}
	local x = { cap = o.cap or 144, calls = 0, quality = { QualityLevel = Enum.QualityLevel.Automatic }, grass = true, render = true }
	o.parts = { "10_core.luau", "91_player.luau", "92_visuals.luau" }
	o.env = {
		settings = function() return { Rendering = x.quality } end,
		setfpscap = not o.noCap and function(n) x.cap = n x.calls += 1 end or false,
		getfpscap = not o.noCap and function() return x.cap end or false,
		gethiddenproperty = function(_, k) return k == "Decoration" and x.grass end,
		sethiddenproperty = function(_, k, v) if k == "Decoration" then x.grass = v end end,
	}
	o.prefix = DRAWER .. (o.popups and POPUPS or "")
	local build = T.G.build -- the part under test asks for all this while it loads, so it has to stand before
	T.G.build = function(w)
		build(w)
		w.x = x
		local L = w.service("Lighting")
		for k, v in { Ambient = Color3.new(0.5, 0.5, 0.5), OutdoorAmbient = Color3.new(0.25, 0.25, 0.25), Brightness = 1.5, ClockTime = 9, FogEnd = 500, ExposureCompensation = 0.25, GlobalShadows = true } do L[k] = v end
		w.inst("Atmosphere", "Atmosphere", L, { Density = 0.25, Haze = 1 })
		w.inst("BlurEffect", "Blur", L, { Enabled = true })
		w.inst("ColorCorrectionEffect", "Night", L, { Enabled = false })
		w.lighting = L
		w.sounds = w.service("SoundService")
		w.run_, w.input_ = w.service("RunService"), w.service("UserInputService")
		w.input_.MouseBehavior = Enum.MouseBehavior.Default
		w.run_._p.Set3dRenderingEnabled = function(_, on) x.render = on end
		w.pg = w.player.PlayerGui
		local main = w.inst("ScreenGui", "Main", w.pg, { Enabled = true })
		w.inst("Frame", "Reward", main, { Visible = true })
		w.inst("ScreenGui", "Offers", w.pg, { Enabled = true })
		w.inst("ScreenGui", "Closed", w.pg, { Enabled = false })
		w.inst("ScreenGui", "TouchGui", w.pg, { Enabled = true })
		w.inst("ScreenGui", "ScriptFarmPanel", w.pg, { Enabled = true })
		w.click_ = w.inst("Sound", "Click", w.pg, { Volume = 0.5 })
		w.music = w.inst("Sound", "Music", w.sounds, { Volume = 0.3 })
		-- a piece of the map
		local m = {}
		w.m = m
		m.neon = w.inst("MeshPart", "Neon", w.workspace, { Material = Enum.Material.Neon, CFrame = CFrame.new(0, -50, 0), Size = Vector3.one })
		m.plain = w.inst("Part", "Plain", w.workspace, { Material = Enum.Material.Plastic, CFrame = CFrame.new(0, -60, 0), Size = Vector3.one })
		m.snow = w.inst("Texture", "Snow", m.plain, { Transparency = 0.25 })
		m.lamp = w.inst("PointLight", "Lamp", m.plain, { Enabled = true })
		m.fire = w.inst("ParticleEmitter", "Flame", m.plain, { Enabled = true })
		m.cold = w.inst("ParticleEmitter", "Cold", m.plain, { Enabled = false })
		m.beam = w.inst("Beam", "Ray", m.plain, { Enabled = true })
		m.water = w.inst("Terrain", "Terrain", w.workspace, { WaterWaveSize = 0.15, WaterWaveSpeed = 10, WaterReflectance = 1 })
		w.cam = w.workspace.CurrentCamera
		w.cam.CameraType = Enum.CameraType.Custom
		w.other = w.inst("Player", "Other", w.service("Players"), { UserId = 2 })
		function w.dress(name, x0) -- a character of the other player
			local char = w.inst("Model", name, w.workspace)
			local head = w.inst("Part", "Head", char, { CFrame = CFrame.new(x0, 5, 40), Size = Vector3.one, Material = Enum.Material.Neon, LocalTransparencyModifier = 0 })
			w.inst("Humanoid", "Humanoid", char, { DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer })
			w.inst("ParticleEmitter", "Aura", head, { Enabled = true })
			w.inst("BillboardGui", "Tag", head, { Enabled = true })
			w.other.Character = char
			w.other.CharacterAdded:Fire(char)
			return char
		end
		w.dress("Other", 30)
	end
	local ok, w = pcall(T.world, o)
	T.G.build = build
	assert(ok, w)
	return w
end
local function option(w, key)
	for _, o in w.Ctx.options do if o.key == key or o.title == key then return o end end
	return nil
end
local function set(w, key, v)
	w.Ctx.set(key, v)
	w.step(0.2)
end
local function press(w, title) w.run(option(w, title).fn) end
local function own(w) -- windows of this section
	local o = {}
	for _, g in w.pg:GetChildren() do if g.Name == "PanelView" then table.insert(o, g) end end
	return o
end
local function texts(w)
	local o = {}
	for _, g in own(w) do for _, d in g:GetDescendants() do if d:IsA("TextLabel") then table.insert(o, d.Text) end end end
	return table.concat(o, "|")
end
local function input(w, kind, key, x, y) w.input_.InputBegan:Fire(w.input(kind, key, x, y), false) end
local PROPS = { "Enabled", "Visible", "Material", "Transparency", "SoundGroup", "Volume", "Ambient", "OutdoorAmbient", "Brightness", "ClockTime", "FogEnd", "ExposureCompensation", "GlobalShadows",
	"Density", "Haze", "WaterWaveSize", "WaterWaveSpeed", "WaterReflectance", "LocalTransparencyModifier", "DisplayDistanceType", "FieldOfView", "CameraType" }
local function snapshot(w) -- everything this section may change
	local o = {}
	for _, root in { w.workspace, w.lighting, w.sounds, w.pg } do
		local all = root:GetDescendants()
		table.insert(all, root)
		for _, d in all do
			for _, p in PROPS do
				local v = d._p[p]
				if v ~= nil then o[d:GetFullName() .. "." .. p] = v end
			end
		end
	end
	o.cap, o.render, o.quality, o.grass, o.draw = w.x.cap, w.x.render, w.x.quality.QualityLevel, w.x.grass, w.genv.Drawer.showReward
	return o
end
local function differs(a, b)
	for k, v in a do if b[k] ~= v then return k .. ": " .. tostring(v) .. " -> " .. tostring(b[k]) end end
	for k, v in b do if a[k] == nil then return "new " .. k .. " = " .. tostring(v) end end
	return nil
end
local function wires(w) -- open connections of this section
	local n = 0
	for _, s in { w.workspace.DescendantAdded, w.workspace.DescendantRemoving, w.lighting.ChildAdded, w.lighting:GetPropertyChangedSignal("GlobalShadows"), w.lighting:GetPropertyChangedSignal("ClockTime"), w.sounds.DescendantAdded,
		w.pg.ChildAdded, w.pg.DescendantAdded, w.other.CharacterAdded, w.service("Players").PlayerAdded, w.run_.Heartbeat } do n += count(s) end
	return n
end
local function same(w, first, what)
	local d = differs(first, snapshot(w))
	check(what, d == nil, d)
end

-- pure and options ----------------------------------------------------------------------------------------------------------------
do
	local w = world()
	local L = w.Logic
	check("the farm's own key is not the player", not L.visReal("F15", "Keyboard", 0, 0) and not L.visReal("Unknown", "MouseButton2", 0, 0))
	check("real input", L.visReal("W", "Keyboard", 0, 0) and L.visReal("Unknown", "MouseMovement", 300, 200))
	check("a click wakes, moving does not", L.visWakes("Unknown", "MouseButton1", 5, 5) and not L.visWakes("Unknown", "MouseMovement", 5, 5) and not L.visWakes("F15", "Keyboard", 0, 0))
	check("FPS limits", L.visCap("Off", false, "15") == nil and L.visCap("Off", true, "15") == 15 and L.visCap("60", true, "Same") == 60 and L.visCap("60", false, "15") == 60)
	local first = snapshot(w)
	local idle = wires(w)
	w.start()
	w.step(5)
	same(w, first, "nothing changes by default")
	check("no window, no listener, FPS limit not touched", #own(w) == 0 and wires(w) == idle and idle == 0 and w.x.calls == 0, wires(w))
	local n = 0
	for _, o in w.Ctx.options do
		if o.tab ~= "Visuals" and o.section ~= "Free camera" then continue end
		n += 1
		check("short title " .. o.title, #string.split(o.title, " ") <= 4)
		check("short hint " .. o.title, o.hint == nil or #o.hint <= 60, o.hint)
		check("plain signs " .. o.title, not string.find(o.title .. (o.hint or ""), "[\128-\255]"))
		if o.kind == "toggle" then check("off by default " .. o.title, w.Ctx.CFG[o.key] == false) end
		if o.needs then check("needs a real switch " .. o.title, option(w, o.needs) ~= nil) end
	end
	check("all options there", n == 18, n)
	check("ping in the info line", string.find(option(w, "Right now").fn(), "50 ms", 1, true) ~= nil, option(w, "Right now").fn())
	check("no pop-up switch without a list", option(w, "VisNoPopups") == nil)
	check("nothing sent", #w.log == 0)
	local w2 = world({ noCap = true })
	check("no FPS options without setfpscap, the rest stays", option(w2, "VisFps") == nil and option(w2, "VisBlackFps") == nil and option(w2, "VisLow") ~= nil)
	press(w2, "Set up for AFK")
	press(w2, "Restore normal view")
	w2.Farm.stop()
end

-- every switch alone, then all of them in another order, then Farm.stop ----------------------------------------------------------------
do
	local w = world({ popups = true, frames = 60 })
	w.step(1)
	local first = snapshot(w)
	for _, key in SWITCHES do
		set(w, key, true)
		check(key .. " does something", differs(first, snapshot(w)) ~= nil or #own(w) > 0 or key == "VisBlack")
		set(w, key, false)
		same(w, first, key .. " comes back exactly")
		w.step(5) -- the frame counter ends by itself when nobody looks
		check(key .. " leaves no window and no listener", #own(w) == 0 and wires(w) == 0, #own(w) .. " " .. wires(w))
	end
	for _, key in SWITCHES do set(w, key, true) end
	set(w, "VisFps", "30")
	check("FPS limit 30", w.x.cap == 30)
	for _, i in { 3, 1, 7, 5, 2, 9, 4, 8, 6 } do set(w, SWITCHES[i], false) end
	set(w, "VisFps", "Off")
	same(w, first, "all on, off in another order: exactly as before")
	for _, order in { { "VisNoEffects", "VisNoPlayers" }, { "VisNoPlayers", "VisNoEffects" }, { "VisLow", "VisBright" }, { "VisNoGui", "VisNoPopups" } } do
		for _, back in { { 1, 2 }, { 2, 1 } } do -- both hold the same effect, shadow or window
			set(w, order[1], true)
			set(w, order[2], true)
			set(w, order[back[1]], false)
			set(w, order[back[2]], false)
			same(w, first, "overlap " .. order[1] .. " " .. order[2] .. " " .. back[1])
		end
	end
	press(w, "Set up for AFK")
	for _, key in { "VisBright", "VisStats", "VisNoGui", "VisNoPopups" } do set(w, key, true) end
	set(w, "VisFps", "60")
	press(w, "Show it now")
	w.step(1)
	check("black: the world is not drawn", w.x.render == false and #own(w) == 2, #own(w))
	w.Farm.stop()
	same(w, first, "Farm.stop: exactly as before")
	check("Farm.stop: no window, no listener", #own(w) == 0 and wires(w) == 0, wires(w))
	w.step(30)
	same(w, first, "nothing comes back later")

	-- pop-ups of the game
	w = world({ popups = true })
	w.step(1)
	set(w, "VisNoPopups", true)
	w.genv.Drawer.showReward()
	check("no window, no drawing", w.pg.Offers.Enabled == false and w.pg.Main.Reward.Visible == false and w.genv.shown == nil)
	w.pg.Offers.Enabled = true -- the game opens it
	check("stays closed", w.pg.Offers.Enabled == false and w.pg.Main.Enabled == true)
	check("a renamed function is only noted", string.find(table.concat(w.Ctx.LOG, "\n"), "a pop-up of the game was not found: gone", 1, true) ~= nil)
	set(w, "VisNoPopups", false)
	w.genv.Drawer.showReward()
	check("drawn again, the offer the game wanted is open", w.genv.shown == 1 and w.pg.Offers.Enabled == true)
end

-- low graphics and effects: old and new things ------------------------------------------------------------------------------------------------
do
	local w = world()
	local m, L = w.m, w.lighting
	w.step(1)
	set(w, "VisLow", true)
	check("smooth parts, plain plastic stays", m.neon.Material == Enum.Material.SmoothPlastic and m.plain.Material == Enum.Material.Plastic)
	check("texture, lamp, shadows and glow off", m.snow.Transparency == 1 and m.lamp.Enabled == false and L.GlobalShadows == false and L.Blur.Enabled == false)
	check("water, grass, quality", m.water.WaterWaveSize == 0 and w.x.grass == false and w.x.quality.QualityLevel == Enum.QualityLevel.Level01)
	local late = w.inst("Part", "Late", nil, { Material = Enum.Material.Glass, CFrame = CFrame.new(), Size = Vector3.one })
	late.Parent = w.workspace
	check("a new part too", late.Material == Enum.Material.SmoothPlastic)
	late.Parent = w.replicated
	check("parked by the game: the way it was", late.Material == Enum.Material.Glass)
	local bloom = w.inst("BloomEffect", "New", nil, { Enabled = true })
	bloom.Parent = L
	check("a new glow too", bloom.Enabled == false)
	L.Blur.Enabled = false
	L.Blur.Enabled = true
	check("the game's own write is held back", L.Blur.Enabled == false)
	set(w, "VisBright", true)
	check("day", L.ClockTime == 14 and L.Ambient == Color3.new(1, 1, 1) and L.Atmosphere.Density == 0)
	L.ClockTime = 20.5 -- day and night of the game
	check("stays day", L.ClockTime == 14)
	set(w, "VisLow", false)
	check("shadows stay off while full bright is on", L.GlobalShadows == false and bloom.Enabled == true)
	set(w, "VisBright", false)
	check("shadows back, and the hour the game wanted meanwhile", L.GlobalShadows == true and math.abs(L.ClockTime - 20.5) < 1e-4)
	set(w, "VisNoEffects", true)
	local spark = w.inst("ParticleEmitter", "Spark", nil, { Enabled = true })
	spark.Parent = m.plain
	check("effects off, new ones too", m.fire.Enabled == false and m.beam.Enabled == false and spark.Enabled == false)
	set(w, "VisNoEffects", false)
	check("effects back, the one that was off stays off", m.fire.Enabled and m.beam.Enabled and spark.Enabled and m.cold.Enabled == false)
end

-- other players, windows, sounds ------------------------------------------------------------------------------------------------------------------
do
	local w = world()
	w.step(1)
	set(w, "VisNoPlayers", true)
	local char = w.other.Character
	check("see-through, no name, no aura", char.Head.LocalTransparencyModifier == 1 and char.Head.Transparency == 0 and char.Head.Tag.Enabled == false and char.Head.Aura.Enabled == false
		and char.Humanoid.DisplayDistanceType == Enum.HumanoidDisplayDistanceType.None)
	check("still in the game for its scripts, and I am left alone", char.Parent == w.workspace and w.char.Head.LocalTransparencyModifier ~= 1)
	local hat = w.inst("Part", "Hat", nil, { Size = Vector3.one, CFrame = CFrame.new(), LocalTransparencyModifier = 0 })
	hat.Parent = char
	check("clothes that come later", hat.LocalTransparencyModifier == 1)
	w.other.CharacterRemoving:Fire(char)
	char:Destroy()
	local new = w.dress("Other", 35)
	check("the next character too", new.Head.LocalTransparencyModifier == 1)
	local third = w.inst("Player", "Third", nil, { UserId = 3 })
	third.Parent = w.service("Players")
	w.service("Players").PlayerAdded:Fire(third)
	local body = w.inst("Model", "Third", w.workspace)
	local head = w.inst("Part", "Head", body, { Size = Vector3.one, CFrame = CFrame.new(), LocalTransparencyModifier = 0 })
	third.Character = body
	third.CharacterAdded:Fire(body)
	check("a player who joins", head.LocalTransparencyModifier == 1)
	w.service("Players").PlayerRemoving:Fire(third)
	set(w, "VisNoPlayers", false)
	check("everybody back", new.Head.LocalTransparencyModifier == 0 and new.Head.Tag.Enabled and head.LocalTransparencyModifier == 0 and count(third.CharacterAdded) == 0)

	set(w, "VisNoGui", true)
	check("windows of the game hidden, thumbstick and panel stay", w.pg.Main.Enabled == false and w.pg.TouchGui.Enabled == true and w.pg.ScriptFarmPanel.Enabled == true)
	set(w, "VisStats", true)
	check("own windows stay", own(w)[1].Enabled == true)
	set(w, "VisStats", false)
	w.pg.Main.Enabled = false
	w.pg.Main.Enabled = true
	local again = w.inst("ScreenGui", "Hud", nil, { Enabled = true }) -- ResetOnSpawn makes them new after a death
	again.Parent = w.pg
	check("also when the game opens them, and new ones", w.pg.Main.Enabled == false and again.Enabled == false)
	set(w, "VisNoGui", false)
	check("back, a closed one stays closed", w.pg.Main.Enabled and again.Enabled and w.pg.Closed.Enabled == false)

	set(w, "VisMute", true)
	local quiet = w.music.SoundGroup
	check("silent group", quiet ~= nil and quiet.Volume == 0 and w.click_.SoundGroup == quiet)
	local step = w.inst("Sound", "Steps", nil, { Volume = 0.65 })
	step.Parent = w.workspace
	check("a new sound too, its volume untouched", step.SoundGroup == quiet and step.Volume == 0.65)
	set(w, "VisMute", false)
	check("sounds back", step.SoundGroup == nil and w.music.SoundGroup == nil and w.click_.SoundGroup == nil and quiet.Parent == nil)
end

-- black screen -------------------------------------------------------------------------------------------------------------------------------------
do
	local w = world({ set = { ["stats/cash"] = 2.5e30 } })
	w.step(1)
	w.start()
	set(w, "VisBlack", true)
	set(w, "VisBlackAfter", 2)
	set(w, "VisBlackFps", "15")
	w.step(100)
	check("not yet", w.x.render == true and #own(w) == 0)
	input(w, "Keyboard", "W")
	w.step(100)
	check("a key starts the time again", w.x.render == true)
	input(w, "Keyboard", "F15")
	w.step(25)
	check("black after 2 min without the player", w.x.render == false and #own(w) == 1 and w.x.cap == 15, w.x.cap)
	local s = texts(w)
	check("name, cash, how to get back", string.find(s, T.GAME.name, 1, true) and string.find(s, "Cash|2.5No", 1, true) and string.find(s, "Click to come back", 1, true), s)
	w.step(60)
	check("the time runs", string.find(texts(w), "m%d%ds") ~= nil, texts(w))
	input(w, "Keyboard", "F15")
	input(w, "MouseButton2", nil, 0, 0)
	w.input_.InputChanged:Fire(w.input("MouseMovement", nil, 200, 200))
	w.step(1)
	check("anti AFK and a moved mouse do not wake it", w.x.render == false)
	input(w, "MouseButton1", nil, 400, 300)
	w.step(0.2)
	check("a click does", w.x.render == true and #own(w) == 0 and w.x.cap == 144, w.x.cap)
	w.step(100)
	check("and the time starts new", w.x.render == true)
	w.step(30)
	check("black again", w.x.render == false)
	own(w)[1].Cover.Activated:Fire()
	w.step(0.2)
	check("the cover itself wakes as well", w.x.render == true)
	w.Ctx.setRunning(false)
	press(w, "Show it now")
	w.step(1)
	check("by hand, farm stopped", w.x.render == false and string.find(texts(w), "The farm is stopped", 1, true) ~= nil)
	set(w, "VisBlack", false)
	check("switch off = back", w.x.render == true and #own(w) == 0)
end

-- the FPS limit stays in the executor when the player is moved to another server, the script starts new there --------------------------------------------
do
	local w = world({ files = { [T.GAME.slug .. "_settings.json"] = '{"VisBlack":true,"VisBlackFps":"15"}' } })
	w.step(310)
	check("limit while black", w.x.cap == 15 and w.x.render == false)
	local w2 = world({ cap = 15, files = table.clone(w.files) }) -- moved while AFK: the first copy ends without Farm.stop()
	w2.step(2)
	check("next server: the limit from before is back", w2.x.cap == 144, w2.x.cap)
	w2.step(310)
	check("AFK there too", w2.x.cap == 15)
	input(w2, "MouseButton1", nil, 300, 300)
	w2.step(1)
	check("and awake again", w2.x.cap == 144)
	local w3 = world({ cap = 75, files = table.clone(w.files) }) -- somebody set another one on the way: that one counts
	w3.step(2)
	check("another limit on the next server is left alone", w3.x.cap == 75 and w3.x.calls == 0, w3.x.cap)
	local w4 = world({ files = { [T.GAME.slug .. "_settings.json"] = '{"VisFps":"30"}' } })
	w4.step(1)
	local w5 = world({ cap = 30, files = w4.files })
	w5.step(1)
	check("a limit all the time stays", w5.x.cap == 30)
	set(w5, "VisFps", "Off")
	check("and Off after the move means the one from before", w5.x.cap == 144, w5.x.cap)
end

-- free camera --------------------------------------------------------------------------------------------------------------------------------------------
do
	local w = world({ frames = 60, files = { [T.GAME.slug .. "_settings.json"] = '{"CamMode":"Free"}' } })
	local C, cam = w.Ctx, w.cam
	w.step(1)
	check("never free after a start", C.CFG.CamMode == "Normal" and cam.CameraType == Enum.CameraType.Custom and C.freeCam() == false)
	cam.CFrame = CFrame.new(0, 20, 0)
	C.set("Fly", true)
	set(w, "CamMode", "Free")
	check("the camera is ours", cam.CameraType == Enum.CameraType.Scriptable and C.freeCam() == true)
	w.hum.MoveDirection = Vector3.new(0, 0, -1)
	w.key("W", "down")
	w.key("LeftShift", "down")
	w.step(1)
	check("moves with the keys, three times faster with Shift", math.abs(cam.CFrame.Position.Z + 180) < 8, tostring(cam.CFrame.Position))
	check("the flying character hangs still meanwhile", w.root:FindFirstChildOfClass("LinearVelocity").VectorVelocity.Magnitude == 0)
	w.key("LeftShift", "up")
	w.key("W", "up")
	local held = { RightButton = false }
	w.input_._p.IsMouseButtonPressed = function() return held.RightButton end
	w.input_._p.GetMouseDelta = function() return Vector2.new(100, 0) end
	local was = w.input_.MouseBehavior
	held.RightButton = true
	input(w, "MouseButton2", nil, 300, 300)
	w.step(0.05)
	check("the right button looks around", math.abs(cam.CFrame.LookVector.X) > 0.3 and w.input_.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition)
	held.RightButton = false
	w.step(0.05)
	check("the mouse is free again", w.input_.MouseBehavior == was)
	w.respawn() -- the game hands the camera to the new character
	cam.CameraType = Enum.CameraType.Custom
	w.step(0.1)
	check("stays free after a respawn", cam.CameraType == Enum.CameraType.Scriptable)
	set(w, "CamMode", "Normal")
	check("back to the character", cam.CameraType == Enum.CameraType.Custom and cam.CameraSubject == w.hum and C.freeCam() == false)
	set(w, "CamMode", "Free")
	w.Farm.stop()
	check("unload gives the camera back", cam.CameraType == Enum.CameraType.Custom)
	w.step(0.1)
	check("and leaves it alone", cam.CameraType == Enum.CameraType.Custom)
end

-- ping and FPS, saved switches, thousands of parts ------------------------------------------------------------------------------------------------------------
do
	local w = world({ frames = 60 })
	w.step(1)
	set(w, "VisStats", true)
	w.step(3)
	check("FPS and ping", string.find(texts(w), "[56]%d FPS   50 ms") ~= nil, texts(w))
	set(w, "VisStatsCorner", "Top right")
	check("one window in the new corner", #own(w) == 1 and own(w)[1].Frame.AnchorPoint.X == 1)
	set(w, "VisStats", false)
	w.step(5)
	check("nobody looks: frames are not counted", #own(w) == 0 and count(w.run_.Heartbeat) == 0)
	local w2 = world({ files = { [T.GAME.slug .. "_settings.json"] = '{"VisMute":true,"VisFps":"30","VisLow":true}' } })
	w2.step(1)
	check("saved switches work after a restart", w2.music.SoundGroup ~= nil and w2.x.cap == 30 and w2.m.neon.Material == Enum.Material.SmoothPlastic)
	w2.Farm.stop()
	check("and end with the farm", w2.music.SoundGroup == nil and w2.x.cap == 144 and w2.m.neon.Material == Enum.Material.Neon)
	local w3 = world()
	local folder, list = w3.inst("Folder", "Many", w3.workspace), {}
	for i = 1, 8000 do
		list[i] = w3.inst("MeshPart", "P", nil, { Material = Enum.Material.Neon })
		list[i]._p.Parent = folder
		table.insert(folder._kids, list[i])
	end
	local function smooth()
		local n = 0
		for _, p in list do n += p.Material == Enum.Material.SmoothPlastic and 1 or 0 end
		return n
	end
	w3.step(1)
	w3.Ctx.set("VisLow", true)
	local n = smooth()
	check("a part of the map per frame", n > 2000 and n <= 3000, n)
	w3.Ctx.set("VisLow", false) -- in the middle of it
	w3.step(1)
	check("switched off half way: all as before", smooth() == 0, smooth())
	w3.Ctx.set("VisLow", true)
	w3.step(1)
	check("all of them after some frames", smooth() == 8000, smooth())
end
T.done("visuals")
