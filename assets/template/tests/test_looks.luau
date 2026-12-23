-- 93_looks: everything off by default, on = works, off and Farm.stop() = as before, players that come, leave and respawn
local T = require("../testlib").toy()
local roblox = require("@lune/roblox")
local Enum, Color3, Vector3, CFrame = roblox.Enum, roblox.Color3, roblox.Vector3, roblox.CFrame
local check = T.check
local SWITCHES = { "VisEsp", "VisRadar", "VisGlow", "VisBlur", "VisNoFog", "VisNoShadow", "VisXray", "VisMeGlow", "VisTrail", "VisLamp", "VisCross", "VisNoChat", "VisNoList" }

local function world(files)
	local x: any = { core = {} }
	local build = T.G.build
	T.G.build = function(w)
		build(w)
		w.x = x
		w.light = w.service("Lighting")
		for k, v in { FogEnd = 500, GlobalShadows = true, Brightness = 1 } do w.light[k] = v end
		w.air = w.inst("Atmosphere", "Atmosphere", w.light, { Density = 0.25, Haze = 1 })
		w.cam = w.workspace.CurrentCamera
		w.cam._p.WorldToViewportPoint = function(_, at) return Vector3.new(at.X, at.Y, 10), at.X < 500 end
		local sg = w.service("StarterGui")
		sg._p.GetCoreGuiEnabled = function(_, k) return x.core[k.Name] ~= false end
		sg._p.SetCoreGuiEnabled = function(_, k, on) x.core[k.Name] = on end
		w.wall = w.inst("Part", "Wall", w.workspace, { CFrame = CFrame.new(0, -50, 0), Size = Vector3.one, LocalTransparencyModifier = 0 })
		function w.join(name, x0)
			local p = w.inst("Player", name, w.service("Players"), { UserId = #name + 50, DisplayName = name .. " D" })
			function p._p.body_(x1)
				local old = p._p.Character
				if old then old:Destroy() end
				local char = w.inst("Model", name, w.workspace)
				local root = w.inst("Part", "HumanoidRootPart", char, { CFrame = CFrame.new(x1, 5, 0), Size = Vector3.one, LocalTransparencyModifier = 0 })
				local hum = w.inst("Humanoid", "Humanoid", char, { Health = 50, MaxHealth = 100 })
				p.Character = char
				return char, root, hum
			end
			p._p.body_(x0)
			return p
		end
	end
	local ok, w = pcall(T.world, { parts = { "10_core.luau", "92_visuals.luau", "93_looks.luau" }, files = files and { ["toy_settings.json"] = files } or nil, frames = 60 })
	T.G.build = build
	assert(ok, w)
	w.step(1)
	return w
end
local function set(w, key, v) w.Ctx.set(key, v) w.step(0.6) end
local function option(w, title) for _, o in w.Ctx.options do if o.title == title then return o end end return nil end
local function press(w, title) local r w.run(function() r = option(w, title).fn() end) return r or "" end
local function made(w, class) -- own things of this section, wherever they hang
	local o = {}
	for _, root in { w.pg or w.player.PlayerGui, w.workspace, w.light } do
		for _, d in root:GetDescendants() do if d.ClassName == class and (class ~= "Frame" or true) then table.insert(o, d) end end
	end
	return o
end
local function windows(w) local n = 0 for _, g in w.player.PlayerGui:GetChildren() do if g.Name == "PanelView" then n += 1 end end return n end
local function has(w, text) for _, l in made(w, "TextLabel") do if string.find(l.Text, text, 1, true) then return true end end return false end

do -- the pure part
	local L = world().Logic
	check("a normal picture changes nothing", L.lookMix("Normal", 100, 0).sat == 0 and L.lookMix("Normal", 100, 0).tint[2] == 255)
	check("strength scales", math.abs(L.lookMix("Vivid", 50, 0).sat - 0.3) < 1e-9 and L.lookMix("Black and white", 100, 0).sat == -1)
	check("own brightness on top", math.abs(L.lookMix("Night vision", 100, 20).bright - 0.45) < 1e-9 and L.lookMix("Normal", 100, -50).bright == -0.5)
	check("crosshairs", #L.lookCross("Gap", 24) == 4 and #L.lookCross("Gap and dot", 24) == 5 and #L.lookCross("Cross", 24) == 2 and #L.lookCross("Dot", 24) == 1)
	local g = L.lookCross("Gap", 24)
	check("the gap is open", g[1][1] + g[1][3] / 2 < 0 and g[2][1] - g[2][3] / 2 > 0)
	local side, ahead = L.espTurn(0, -1, 10, -20)
	check("looking north: east is right, north is ahead", side == 10 and ahead == 20)
	side, ahead = L.espTurn(1, 0, 10, -20)
	check("looking east: north is left", side == -20 and ahead == 10, side .. " " .. ahead)
	check("straight down has a north too", select(2, L.espTurn(0, 0, 0, -5)) == 5)
	local x, y, out = L.espRadar(0, 100, 200, 80)
	check("half the way up", x == 0 and y == -40 and out == false)
	x, y, out = L.espRadar(900, 0, 200, 80)
	check("too far: on the rim", x == 80 and math.abs(y) < 1e-9 and out == true)
	local ax, ay, turn = L.espArrow(5, 0, 1000, 500)
	check("arrow to the right", ax == 920 and ay == 250 and turn == 90)
	check("arrow behind", select(3, L.espArrow(0, -5, 1000, 500)) == 180)
	check("long numbers are short", L.espStats({ { name = "Runes", value = 3.2e12 } }, 3) == "Runes 3.2T", L.espStats({ { name = "Runes", value = 3.2e12 } }, 3))
	check("three at most, no board = nothing", L.espStats({ { name = "a", value = 1 }, { name = "b", value = 2 }, { name = "c", value = 3 }, { name = "d", value = 4, main = true } }, 3) == "d 4, a 1, b 2" and L.espStats({}, 3) == "")
	check("round and round", L.lookNext({ "a", "b" }, nil) == "a" and L.lookNext({ "a", "b" }, "a") == "b" and L.lookNext({ "a", "b" }, "b") == "a" and L.lookNext({}, "a") == nil and L.lookNext({ "a" }, "gone") == "a")
end
do -- nothing on by itself
	local w = world()
	local C = w.Ctx
	for _, k in SWITCHES do check(k .. " is off by default", C.CFG[k] == false) end
	check("nothing made", windows(w) == 0 and #made(w, "ColorCorrectionEffect") == 0 and w.light.FogEnd == 500)
	check("every part loaded", #(C.off or {}) == 0, table.concat(C.off or {}, ","))
	w.Farm.stop()
end
do -- players through walls
	local w = world()
	local bob = w.join("Bob", 100)
	set(w, "VisEsp", true)
	check("a tag with the shown name", has(w, "Bob D") and has(w, "studs"))
	check("one outline, no box, no line", #made(w, "Highlight") == 1 and #made(w, "BillboardGui") == 1, #made(w, "BillboardGui"))
	check("the outline is on the body", made(w, "Highlight")[1].Adornee == bob.Character)
	local ann = w.join("Ann", 200)
	w.step(0.6)
	check("who joins gets one too", has(w, "Ann D"))
	bob._p.body_(120) w.step(0.6)
	check("a new body, no old tag left", #made(w, "Highlight") == 2 and (made(w, "Highlight")[1].Adornee == bob.Character or made(w, "Highlight")[2].Adornee == bob.Character))
	ann:Destroy() w.step(0.6)
	check("who leaves is gone", not has(w, "Ann D") and #made(w, "Highlight") == 1)
	set(w, "VisEspFar", 100)
	check("too far away: nothing", #made(w, "Highlight") == 0)
	set(w, "VisEspFar", 2000)
	set(w, "VisEspShow", { Outline = true, Distance = true, Skeleton = true })
	check("only what was chosen", #made(w, "Highlight") == 0 and not has(w, "studs") and has(w, "Bob D") and #made(w, "BillboardGui") == 2)
	set(w, "VisEspColor", "Red")
	local red = false
	for _, l in made(w, "TextLabel") do if l.Text == "Bob D" and l.TextColor3 == Color3.fromRGB(255, 95, 105) then red = true end end
	check("the colour changes at once", red)
	local line
	for _, f in made(w, "Frame") do if f.Name == "Line" then line = f end end
	check("a line to them", line ~= nil and line.Visible == true and line.Size.X.Offset > 0)
	bob._p.body_(900) w.step(0.6)
	for _, f in made(w, "Frame") do if f.Name == "Line" then line = f end end
	check("behind the camera: no line", line ~= nil and line.Visible == false)
	local arrow
	for _, f in made(w, "Frame") do if f.Name == "Arrow" then arrow = f end end
	check("an arrow to who is off the screen", arrow ~= nil and arrow.Visible == true)
	bob._p.body_(120)
	local char = bob.Character
	for i, n in { "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" } do w.inst("Part", n, char, { Position = Vector3.new(120 + i, 5 + i, 0), Size = Vector3.one }) end
	local board = w.inst("Folder", "leaderstats", bob)
	w.inst("StringValue", "Runes", board, { Value = "388T" })
	w.inst("BoolValue", "IsPrimary", w.inst("NumberValue", "Best Rarity", board, { Value = 61 }), { Value = true })
	set(w, "VisEspShow", {})
	local bones = 0
	for _, f in made(w, "Frame") do if f.Name == "Bone" and f.Visible then bones += 1 end end
	check("a skeleton", bones == 5, bones)
	check("no arrow while on the screen", (function() for _, f in made(w, "Frame") do if f.Name == "Arrow" then return not f.Visible end end return false end)())
	check("the numbers of the board, the main one first", has(w, "Best Rarity 61, Runes 388T"))
	local function shade() for _, l in made(w, "TextLabel") do if l.Text == "Bob D" then return l.TextColor3 end end return nil end
	set(w, "VisEspColor", "By distance")
	local near = shade()
	bob.Character.HumanoidRootPart.CFrame = CFrame.new(400, 5, 0) w.step(0.6)
	check("another colour further away", near ~= nil and shade() ~= near, tostring(near) .. " " .. tostring(shade()))
	w.player._p.IsFriendsWith = function(_, id) return id == bob.UserId end
	set(w, "VisEspFriends", false) set(w, "VisEspFriends", true)
	local pal = w.join("Pal", 90)
	w.player._p.IsFriendsWith = function(_, id) return id == pal.UserId end
	w.step(1)
	local ok = false
	for _, l in made(w, "TextLabel") do if l.Text == "Pal D" and l.TextColor3 == Color3.fromRGB(95, 214, 139) then ok = true end end
	check("friends in green", ok)
	set(w, "VisEsp", false)
	check("off: all gone", windows(w) == 0 and #made(w, "BillboardGui") == 0)
	w.Farm.stop()
end
do -- watch a player
	local w = world()
	local _, _, me = w.Ctx.character()
	w.cam.CameraSubject = me
	check("alone: it says so", string.find(press(w, "Next player"), "Nobody", 1, true) ~= nil and w.cam.CameraSubject == me)
	local a, b = w.join("Ann", 50), w.join("Bob", 60)
	check("the first", string.find(press(w, "Next player"), "Ann", 1, true) ~= nil) w.step(0.5)
	check("the camera is there", w.cam.CameraSubject == a.Character:FindFirstChildOfClass("Humanoid"))
	press(w, "Next player") w.step(0.5)
	check("the next", w.cam.CameraSubject == b.Character:FindFirstChildOfClass("Humanoid"))
	b:Destroy() w.step(1)
	check("gone: back to me", w.cam.CameraSubject == me)
	press(w, "Next player") w.step(0.5)
	press(w, "Back to me") w.step(0.5)
	check("back by hand", w.cam.CameraSubject == me)
	press(w, "Next player") w.step(0.5)
	w.Farm.stop() w.step(0.5)
	check("the end gives the camera back", w.cam.CameraSubject == me)
end
do -- radar and jump
	local w = world()
	w.join("Ann", 100) w.join("Bob", 5000)
	set(w, "VisRadar", true)
	local function dots() local n = 0 for _, f in made(w, "Frame") do if f.Name == "Dot" then n += 1 end end return n end
	check("me, my view and two players", dots() == 4, dots())
	w.service("Players"):FindFirstChild("Bob"):Destroy() w.step(0.5)
	check("who leaves is off the radar", dots() == 3, dots())
	set(w, "VisRadarCorner", "Top left")
	check("in another corner", dots() == 3)
	check("nobody watched: it says so", press(w, "Go to that player") == "Watch a player first")
	local went
	w.Ctx.visitPoint = function(name, feet) went = { name, feet } return "there" end
	press(w, "Next player") w.step(0.4)
	check("jump to the watched player", press(w, "Go to that player") == "there" and went[1] == "Ann" and math.abs(went[2].X - 104) < 1)
	set(w, "VisRadar", false)
	check("radar gone", dots() == 0 and windows(w) == 0)
	w.Farm.stop()
end
do -- picture
	local w = world()
	set(w, "VisLook", "Black and white") set(w, "VisLookPower", 100)
	local e = made(w, "ColorCorrectionEffect")
	check("one effect at the camera", #e == 1 and e[1].Saturation == -1 and e[1].Parent == w.cam, #e)
	set(w, "VisLook", "Normal")
	check("normal: gone", #made(w, "ColorCorrectionEffect") == 0)
	set(w, "VisGain", 20)
	check("brightness alone is enough", #made(w, "ColorCorrectionEffect") == 1)
	set(w, "VisGlow", true) set(w, "VisBlur", true)
	check("glow and blur", #made(w, "BloomEffect") == 1 and #made(w, "DepthOfFieldEffect") == 1)
	set(w, "VisLow", true) w.step(1)
	check("low graphics leaves them alone", made(w, "BloomEffect")[1].Enabled ~= false)
	press(w, "Restore normal view") w.step(0.5)
	check("restore: all gone", #made(w, "ColorCorrectionEffect") + #made(w, "BloomEffect") + #made(w, "DepthOfFieldEffect") == 0 and w.Ctx.CFG.VisLook == "Normal" and w.Ctx.CFG.VisGain == 0)
	w.Farm.stop()
end
do -- world
	local w = world()
	local bob = w.join("Bob", 100)
	set(w, "VisNoFog", true) set(w, "VisNoShadow", true)
	check("no fog, no shadows", w.light.FogEnd == 100000 and w.air.Density == 0 and w.light.GlobalShadows == false)
	set(w, "VisBright", true) set(w, "VisNoFog", false)
	check("full bright still holds the fog", w.light.FogEnd == 100000)
	set(w, "VisBright", false)
	check("the last one gives it back", w.light.FogEnd == 500 and w.air.Density == 0.25 and w.light.GlobalShadows == false)
	set(w, "VisNoShadow", false)
	check("shadows back", w.light.GlobalShadows == true)
	set(w, "VisXray", true) w.step(0.5)
	check("walls like glass, players solid", math.abs(w.wall.LocalTransparencyModifier - 0.6) < 1e-6 and bob.Character.HumanoidRootPart.LocalTransparencyModifier == 0)
	set(w, "VisXrayPower", 90) w.step(0.5)
	check("clearer", math.abs(w.wall.LocalTransparencyModifier - 0.9) < 1e-6)
	set(w, "VisXray", false)
	check("walls back", w.wall.LocalTransparencyModifier == 0)
	w.Farm.stop()
end
do -- own character
	local w = world()
	set(w, "VisMeGlow", true) set(w, "VisTrail", true) set(w, "VisLamp", true)
	check("outline, trail and light", #made(w, "Highlight") == 1 and #made(w, "Trail") == 1 and #made(w, "PointLight") == 1)
	check("the trail stays short", made(w, "Trail")[1].MaxLength == 60)
	set(w, "VisMeColor", "Red")
	check("one colour for both", made(w, "Highlight")[1].OutlineColor == Color3.fromRGB(255, 95, 105) and #made(w, "Trail") == 1)
	set(w, "VisNoEffects", true) set(w, "VisLow", true) w.step(1)
	check("hide effects and low graphics leave my own on", made(w, "Trail")[1].Enabled ~= false and made(w, "PointLight")[1].Enabled ~= false)
	made(w, "Trail")[1]:Destroy() made(w, "PointLight")[1]:Destroy()
	for _, d in made(w, "Attachment") do if d.Name == "PanelView" then d:Destroy() end end
	w.step(1.2)
	check("made again when it was lost", #made(w, "Trail") == 1 and #made(w, "PointLight") == 1)
	w.Farm.stop() w.step(0.5)
	check("the end takes all of it away", #made(w, "Highlight") + #made(w, "Trail") + #made(w, "PointLight") == 0 and windows(w) == 0)
end
do -- screen
	local w = world()
	set(w, "VisCross", true)
	local n = #made(w, "Frame")
	check("four bars", n == 4, n)
	set(w, "VisCrossStyle", "Dot")
	check("a dot", #made(w, "Frame") == 1)
	set(w, "VisCross", false)
	check("gone", #made(w, "Frame") == 0)
	set(w, "VisNoChat", true) set(w, "VisNoList", true)
	check("chat and list hidden", w.x.core.Chat == false and w.x.core.PlayerList == false)
	w.x.core.Chat = true w.step(2.2)
	check("stays hidden", w.x.core.Chat == false)
	set(w, "VisNoChat", false)
	check("chat back", w.x.core.Chat == true and w.x.core.PlayerList == false)
	w.Farm.stop() w.step(0.5)
	check("list back at the end", w.x.core.PlayerList == true)
	w = world()
	w.x.core.Chat = false -- the game hides it itself
	set(w, "VisNoChat", true) set(w, "VisNoChat", false)
	check("what the game hides stays hidden", w.x.core.Chat == false)
	set(w, "VisStats", true) w.step(1.2)
	check("ping line without extras", not has(w, "players"))
	set(w, "VisStatsMore", {}) w.step(1.2)
	check("players, position and clock", has(w, "1 players") or has(w, "1 player"))
	w.Farm.stop()
end
do -- saved switches come back, on an own picture too
	local w = world('{"VisCross":true,"VisLook":"Warm"}')
	w.step(2)
	check("after a new start", #made(w, "Frame") == 4 and #made(w, "ColorCorrectionEffect") == 1)
	for _, k in SWITCHES do set(w, k, true) end
	w.step(3)
	check("all at once without an error", w.Ctx.stats.errors == 0 and w.logged("error") + w.logged("could not") == 0, w.Ctx.LOG[#w.Ctx.LOG])
	for _, k in SWITCHES do set(w, k, false) end
	w.Farm.stop()
end
T.done("looks")
