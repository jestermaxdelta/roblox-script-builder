-- Tab Visuals, second half: what a general script hub brings along. Players through walls, watch a player, picture colours, fog, shadows,
-- a see-through map, the look of the own character, a crosshair, chat and player list. Built on the switches of 92_visuals (Ctx.Vis).
-- Only this screen changes: nothing is sent, nothing of the game is deleted, everything is off by default.
--<<PURE
Logic.LOOK_COLORS = { "Blue", "Green", "Yellow", "Orange", "Red", "Pink", "Purple", "White", "Rainbow" }
-- what each picture does at full strength: colour strength, contrast, brightness and the tint
Logic.LOOKS = {
	Vivid = { 0.6, 0.2, 0, { 255, 255, 255 } },
	Warm = { 0.1, 0.05, 0, { 255, 222, 180 } },
	Cold = { 0, 0.05, 0, { 185, 215, 255 } },
	Cinema = { -0.3, 0.3, 0, { 255, 240, 220 } },
	["Black and white"] = { -1, 0.15, 0, { 255, 255, 255 } },
	["Night vision"] = { -0.8, 0.25, 0.25, { 120, 255, 140 } },
}
-- the picture at a strength of 0 to 100 % plus the player's own brightness of -50 to 50 %
function Logic.lookMix(name, power, gain)
	local x = Logic.LOOKS[name]
	local s = x and power / 100 or 0
	local o = { sat = 0, con = 0, bright = gain / 100, tint = { 255, 255, 255 } }
	if x then
		o.sat, o.con, o.bright = x[1] * s, x[2] * s, x[3] * s + gain / 100
		for i = 1, 3 do
			o.tint[i] = math.floor(255 + (x[4][i] - 255) * s + 0.5)
		end
	end
	return o
end
-- the frames of a crosshair: x, y from the middle, width, height
function Logic.lookCross(style, size)
	local thick = math.max(2, math.floor(size / 10))
	if style == "Dot" then
		local d = math.max(4, math.floor(size / 4))
		return { { 0, 0, d, d } }
	elseif style == "Cross" then
		return { { 0, 0, size, thick }, { 0, 0, thick, size } }
	end
	local arm = math.floor(size * 0.35)
	local off = (size - arm) / 2
	local o = { { -off, 0, arm, thick }, { off, 0, arm, thick }, { 0, -off, thick, arm }, { 0, off, thick, arm } }
	if style == "Gap and dot" then
		table.insert(o, { 0, 0, thick + 1, thick + 1 })
	end
	return o
end
-- seen from above: how far a point is to the right and ahead of somebody who looks along lookX, lookZ
function Logic.espTurn(lookX, lookZ, dx, dz)
	local n = math.sqrt(lookX * lookX + lookZ * lookZ)
	local fx, fz = 0, -1 -- straight down or up: north
	if n > 1e-3 then
		fx, fz = lookX / n, lookZ / n
	end
	return dx * -fz + dz * fx, dx * fx + dz * fz
end
-- a dot on the radar from its middle, up = ahead. Further away than the reach: on the rim, and true
function Logic.espRadar(side, ahead, reach, radius)
	local x, y = side / reach * radius, -ahead / reach * radius
	local n = math.sqrt(x * x + y * y)
	if n > radius then
		return x / n * radius, y / n * radius, true
	end
	return x, y, false
end
-- an arrow near the edge of the screen: x, y and its turn, 0 = up
function Logic.espArrow(side, ahead, w, h)
	local n = math.sqrt(side * side + ahead * ahead)
	local x, y = 0, 1 -- right on top of us: behind
	if n > 1e-3 then
		x, y = side / n, -ahead / n
	end
	return w / 2 + x * w * 0.42, h / 2 + y * h * 0.38, math.deg(math.atan2(y, x)) + 90
end
-- "Best Rarity 61, Runes 388T" from the game's own board, the main number first
function Logic.espStats(list, most)
	local o = {}
	for _, first in { true, false } do
		for _, x in list do
			if (x.main == true) == first and #o < most then
				local v = x.value
				if type(v) == "number" then
					v = v >= 1e4 and Logic.fmtLg(math.log10(v)) or tostring(math.floor(v * 100 + 0.5) / 100)
				end
				table.insert(o, x.name .. " " .. tostring(v))
			end
		end
	end
	return table.concat(o, ", ")
end
Logic.ESP_COLORS = { "Blue", "Green", "Yellow", "Orange", "Red", "Pink", "Purple", "White", "Rainbow", "By distance" }
Logic.ESP_BONES = {
	R15 = { { "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" }, { "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" }, { "UpperTorso", "RightUpperArm" },
		{ "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" }, { "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" }, { "LowerTorso", "RightUpperLeg" },
		{ "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" } },
	R6 = { { "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" }, { "Torso", "Left Leg" }, { "Torso", "Right Leg" } },
}
-- the next name after this one in a sorted list, round and round. nil = nobody there
function Logic.lookNext(names, now)
	local i = table.find(names, now)
	return names[(i or 0) % math.max(#names, 1) + 1]
end
--PURE>>
do
	local V: any = (Ctx :: any).Vis
	local Lighting: any = game:GetService("Lighting")
	local WS: any = Workspace
	local Run: any = RunService
	local all: any = Players
	local new, put, features = V.new, V.put, V.features
	local older = table.clone(features)
	local COLORS: any = {
		Blue = Color3.fromRGB(92, 170, 255),
		Green = Color3.fromRGB(95, 214, 139),
		Yellow = Color3.fromRGB(250, 214, 90),
		Orange = Color3.fromRGB(255, 160, 80),
		Red = Color3.fromRGB(255, 95, 105),
		Pink = Color3.fromRGB(255, 130, 200),
		Purple = Color3.fromRGB(175, 135, 255),
		White = Color3.fromRGB(245, 246, 250),
	}
	local function color(key): any
		return COLORS[CFG[key]] or Color3.fromHSV(os.clock() * 0.15 % 1, 0.65, 1)
	end
	local function paint(alive, key, name, fn) -- colours that move are painted ten times a second, the others once
		fn(color(key))
		if CFG[key] == "Rainbow" then
			V.loop(alive, 0.1, name, function()
				if not V.black.on then
					fn(color(key))
				end
			end)
		end
	end

	-- other players ------------------------------------------------------------------------------------
	local function bodyOf(p): (any, any, any)
		local char = p.Character
		local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Head"))
		return char, root, char and char:FindFirstChildOfClass("Humanoid")
	end
	local friends: any = {} -- player -> true, false, or nil while Roblox is still asked
	local function friend(p): boolean
		if CFG.VisEspFriends ~= true then
			return false
		elseif friends[p] == nil then
			friends[p] = false
			task.spawn(function()
				local ok, yes = pcall(function(): any
					return (LocalPlayer :: any):IsFriendsWith(p.UserId)
				end)
				friends[p] = ok and yes == true
			end)
		end
		return friends[p]
	end
	local function colorOf(p, far): any -- far in studs
		if friend(p) then
			return COLORS.Green
		elseif CFG.VisEspColor == "By distance" then -- red = next to you, green = 500 studs and more
			return Color3.fromHSV(math.clamp(far / 500, 0, 1) * 0.33, 0.7, 1)
		end
		return color("VisEspColor")
	end
	local function numbers(p): string -- the board of the game (leaderstats)
		local board = p:FindFirstChild("leaderstats")
		local list = {}
		for _, v in board and board:GetChildren() or {} do
			if v:IsA("ValueBase") then
				table.insert(list, { name = v.Name, value = v.Value, main = v:FindFirstChild("IsPrimary") ~= nil })
			end
		end
		return Logic.espStats(list, 3)
	end
	local function join2(line, from, to, thick) -- a frame as a line between two points of the screen
		local d = to - from
		line.Position = UDim2.fromOffset((from.X + to.X) / 2, (from.Y + to.Y) / 2)
		line.Size = UDim2.fromOffset(d.Magnitude, thick)
		line.Rotation = math.deg(math.atan2(d.Y, d.X))
	end
	features.VisEsp = function(undo, alive)
		local s = V.screen(undo, 4)
		local tags: any = {} -- player -> what is drawn for them
		local function shows(name): boolean
			return Ctx.allowed("VisEspShow", name)
		end
		local function drop(p)
			local t = tags[p]
			if t then
				tags[p] = nil
				for _, inst in t.own do
					inst:Destroy()
				end
			end
		end
		undo(function()
			for p in table.clone(tags) do
				drop(p)
			end
		end)
		local function make(p, char, root)
			local t: any = { char = char, root = root, own = {}, tint = {}, bones = {} }
			tags[p] = t
			local function keep(inst, prop: string?): any
				table.insert(t.own, inst)
				if prop then
					table.insert(t.tint, { inst, prop })
				end
				return inst
			end
			local function stroke(name): any
				return keep(new("Frame", { Name = name, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Visible = false }, s), "BackgroundColor3")
			end
			if shows("Outline") then
				local h = keep(new("Highlight", { Name = V.own, FillTransparency = 0.75, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Adornee = char }, s), "OutlineColor")
				table.insert(t.tint, { h, "FillColor" })
			end
			if shows("Name") or shows("Stats") or shows("Distance") or shows("Health") then
				local g = keep(new("BillboardGui", { Name = "Tag", AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromOffset(300, 64), StudsOffsetWorldSpace = Vector3.new(0, 4.6, 0), Adornee = root }, s))
				local list: any = { SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 2) }
				new("UIListLayout", list, g)
				if shows("Name") then
					local name = p.DisplayName
					local l = V.label(g, { LayoutOrder = 1, TextSize = 16, Font = V.bold, Size = UDim2.new(1, 0, 0, 18), TextStrokeTransparency = 0.4, Text = type(name) == "string" and name ~= "" and name or p.Name })
					table.insert(t.tint, { l, "TextColor3" })
				end
				if shows("Stats") then
					t.stats = V.label(g, { LayoutOrder = 2, TextSize = 13, Size = UDim2.new(1, 0, 0, 15), TextStrokeTransparency = 0.4 })
				end
				if shows("Distance") then
					t.far = V.label(g, { LayoutOrder = 3, TextSize = 13, Size = UDim2.new(1, 0, 0, 15), TextStrokeTransparency = 0.4 })
				end
				if shows("Health") then
					local back = new("Frame", { LayoutOrder = 4, BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(12, 13, 17), BackgroundTransparency = 0.3, Size = UDim2.fromOffset(64, 5) }, g)
					t.life = new("Frame", { BorderSizePixel = 0, BackgroundColor3 = COLORS.Green, Size = UDim2.fromScale(1, 1) }, back)
				end
			end
			if shows("Box") then -- its size is in studs, so it grows and shrinks by itself
				local g = keep(new("BillboardGui", { Name = "Box", AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromScale(4.4, 6.2), Adornee = root }, s))
				local f = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4) }, g)
				table.insert(t.tint, { new("UIStroke", { Thickness = 1.5 }, f), "Color" })
			end
			if shows("Line") then
				t.line = stroke("Line")
			end
			if shows("Skeleton") then
				for _, pair in Logic.ESP_BONES[char:FindFirstChild("UpperTorso") and "R15" or "R6"] do
					local a, b = char:FindFirstChild(pair[1]), char:FindFirstChild(pair[2])
					if a and b then
						table.insert(t.bones, { a, b, stroke("Bone") })
					end
				end
			end
			if shows("Arrow") then
				t.arrow = keep(new("Frame", { Name = "Arrow", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(20, 20), Visible = false }, s))
				for _, side in { -1, 1 } do
					local bar = new("Frame", { BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, side * 4, 0.5, 0), Size = UDim2.fromOffset(13, 4), Rotation = side * 45 }, t.arrow)
					new("UICorner", { CornerRadius = UDim.new(1, 0) }, bar)
					table.insert(t.tint, { bar, "BackgroundColor3" })
				end
			end
			return t
		end
		V.loop(alive, 0.25, "players", function()
			if V.black.on then
				return
			end
			local cam = WS.CurrentCamera
			local here = cam and cam.CFrame.Position
			local still = {}
			for _, p in all:GetPlayers() do
				local char, root, hum = bodyOf(p)
				local far = p ~= LocalPlayer and root and here and (root.Position - here).Magnitude
				if far and far <= CFG.VisEspFar then
					still[p] = true
					local t = tags[p]
					if t and (t.char ~= char or t.root ~= root) then -- a new body after a respawn
						drop(p)
						t = nil
					end
					t = t or make(p, char, root)
					if t.far then
						put(t.far, "Text", ("%d studs"):format(math.floor(far + 0.5)))
					end
					if t.stats then
						local text = numbers(p)
						put(t.stats, "Text", text)
						put(t.stats, "Visible", text ~= "")
					end
					if t.life then
						local share = hum and hum.MaxHealth > 0 and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 1
						put(t.life, "Size", UDim2.fromScale(share, 1))
						put(t.life, "BackgroundColor3", share > 0.6 and COLORS.Green or share > 0.3 and COLORS.Yellow or COLORS.Red)
					end
					local c = colorOf(p, far)
					for _, x in t.tint do
						put(x[1], x[2], c)
					end
				end
			end
			for p in table.clone(tags) do
				if not still[p] then
					drop(p)
				end
			end
		end)
		if not (shows("Line") or shows("Skeleton") or shows("Arrow")) then
			return
		end
		local c = Run.RenderStepped:Connect(function() -- these follow the camera, so on every frame
			local cam = WS.CurrentCamera
			if V.black.on or not cam then
				return
			end
			local size, eye = cam.ViewportSize, cam.CFrame
			local low = Vector2.new(size.X / 2, size.Y)
			for _, t in tags do
				if t.root.Parent then
					local at, seen = cam:WorldToViewportPoint(t.root.Position - Vector3.new(0, 3, 0))
					if t.line then
						put(t.line, "Visible", seen)
						if seen then
							join2(t.line, low, Vector2.new(at.X, at.Y), 1.5)
						end
					end
					for _, bone in t.bones do
						local ok = seen and bone[1].Parent ~= nil and bone[2].Parent ~= nil
						if ok then
							local a, seenA = cam:WorldToViewportPoint(bone[1].Position)
							local b, seenB = cam:WorldToViewportPoint(bone[2].Position)
							ok = seenA and seenB
							if ok then
								join2(bone[3], Vector2.new(a.X, a.Y), Vector2.new(b.X, b.Y), 2)
							end
						end
						put(bone[3], "Visible", ok)
					end
					if t.arrow then
						put(t.arrow, "Visible", not seen)
						if not seen then
							local way = t.root.Position - eye.Position
							local side, ahead = Logic.espTurn(eye.LookVector.X, eye.LookVector.Z, way.X, way.Z)
							local x, y, turn = Logic.espArrow(side, ahead, size.X, size.Y)
							t.arrow.Position = UDim2.fromOffset(x, y)
							t.arrow.Rotation = turn
						end
					end
				end
			end
		end)
		undo(function()
			c:Disconnect()
		end)
	end

	-- radar: seen from above, up = where the camera looks -------------------------------------------------
	local CORNERS: any = { ["Bottom left"] = { 0, 1, 12, -52 }, ["Bottom right"] = { 1, 1, -12, -52 }, ["Top left"] = { 0, 0, 12, 104 }, ["Top right"] = { 1, 0, -12, 104 } } -- room for ping and FPS
	features.VisRadar = function(undo, alive)
		local s = V.screen(undo, 45)
		local at = CORNERS[CFG.VisRadarCorner] or CORNERS["Bottom right"]
		local px = CFG.VisRadarSize
		local round = UDim.new(1, 0)
		local plate = new("Frame", { Name = "Radar", BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(12, 13, 17), BackgroundTransparency = 0.25, AnchorPoint = Vector2.new(at[1], at[2]), Position = UDim2.new(at[1], at[3], at[2], at[4]), Size = UDim2.fromOffset(px, px) }, s)
		new("UICorner", { CornerRadius = round }, plate)
		new("UIStroke", { Color = COLORS.White, Transparency = 0.7, Thickness = 1.5 }, plate)
		local ring = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.5) }, plate)
		new("UICorner", { CornerRadius = round }, ring)
		new("UIStroke", { Color = COLORS.White, Transparency = 0.88, Thickness = 1 }, ring)
		local function dot(d, c): any
			local f = new("Frame", { Name = "Dot", BorderSizePixel = 0, BackgroundColor3 = c, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(d, d) }, plate)
			new("UICorner", { CornerRadius = round }, f)
			return f
		end
		dot(8, COLORS.White)
		local nose = dot(3, COLORS.White) -- where I look
		nose.Position = UDim2.new(0.5, 0, 0.5, -9)
		local dots: any = {}
		V.loop(alive, 0.1, "radar", function()
			local cam = WS.CurrentCamera
			local _, root = Ctx.character()
			if V.black.on or not cam or not root then
				return
			end
			local look, still = cam.CFrame.LookVector, {}
			for _, p in all:GetPlayers() do
				local _, there = bodyOf(p)
				if p ~= LocalPlayer and there then
					still[p] = true
					local way = there.Position - root.Position
					local side, ahead = Logic.espTurn(look.X, look.Z, way.X, way.Z)
					local x, y, out = Logic.espRadar(side, ahead, CFG.VisRadarFar, px / 2 - 8)
					local f = dots[p] or dot(9, COLORS.White)
					dots[p] = f
					f.Position = UDim2.new(0.5, x, 0.5, y)
					put(f, "BackgroundColor3", colorOf(p, way.Magnitude))
					put(f, "BackgroundTransparency", out and 0.55 or 0)
				end
			end
			for p, f in table.clone(dots) do
				if not still[p] then
					dots[p] = nil
					f:Destroy()
				end
			end
		end)
	end

	-- the camera on somebody else: the farm moves the character directly, so it goes on
	local watched: any = nil
	features.watch = function(undo, alive)
		local cam = WS.CurrentCamera
		undo(function()
			watched = nil
			local _, _, hum = Ctx.character()
			local now = WS.CurrentCamera
			if now and hum then
				now.CameraSubject = hum
			end
		end)
		if (CFG :: any).CamMode ~= nil and (CFG :: any).CamMode ~= "Normal" then -- a moving camera has no subject
			Ctx.set("CamMode", "Normal")
		end
		V.loop(alive, 0.3, "watch", function()
			local _, _, hum = bodyOf(watched)
			if watched.Parent ~= all or not hum then
				V.say(("%s is gone, back to you"):format(watched.Name), "info")
				task.defer(V.stop, "watch")
				return
			end
			cam = WS.CurrentCamera
			if cam then
				put(cam, "CameraSubject", hum) -- Roblox sets it back after our own respawn
			end
		end)
	end
	local function nobody(): string
		return "Nobody else is close enough to be seen"
	end
	local function watchNext(): string
		local names, by = {}, {}
		for _, p in all:GetPlayers() do
			local _, root, hum = bodyOf(p)
			if p ~= LocalPlayer and root and hum then
				table.insert(names, p.Name)
				by[p.Name] = p
			end
		end
		table.sort(names)
		local name = Logic.lookNext(names, watched and watched.Name)
		V.stop("watch")
		if not name then
			return nobody()
		end
		watched = by[name]
		V.start("watch")
		return "You are watching " .. name
	end
	local function goThere(): any
		local _, root = nil :: any, nil :: any
		if watched then
			_, root = bodyOf(watched)
		end
		local go = (Ctx :: any).visitPoint -- 91_player: jumps there and gives the farm a break
		if not watched or not root then
			return "Watch a player first"
		elseif not go then
			return "Teleports are not there"
		end
		local name = watched.Name
		local feet = root.Position + Vector3.new(4, -3, 0)
		V.stop("watch")
		return go(name, feet)
	end

	-- picture: own effects at the camera, so the effects of the game stay as they are ----------------------
	local function lens(undo, alive, class, props): any
		local e = new(class, props, WS.CurrentCamera)
		undo(function()
			e:Destroy()
		end)
		V.loop(alive, 1, "picture", function() -- the game may make a new camera
			if WS.CurrentCamera and e.Parent ~= WS.CurrentCamera then
				e.Parent = WS.CurrentCamera
			end
		end)
		return e
	end
	features.look = function(undo, alive)
		local m = Logic.lookMix(CFG.VisLook, CFG.VisLookPower, CFG.VisGain)
		lens(undo, alive, "ColorCorrectionEffect", { Name = V.own, Saturation = m.sat, Contrast = m.con, Brightness = m.bright, TintColor = Color3.fromRGB(m.tint[1], m.tint[2], m.tint[3]) })
	end
	V.wants.look = function()
		return CFG.VisLook ~= "Normal" or CFG.VisGain ~= 0
	end
	features.VisGlow = function(undo, alive)
		lens(undo, alive, "BloomEffect", { Name = V.own, Intensity = 0.7, Size = 30, Threshold = 1.1 })
	end
	features.VisBlur = function(undo, alive)
		lens(undo, alive, "DepthOfFieldEffect", { Name = V.own, FocusDistance = 25, InFocusRadius = 40, NearIntensity = 0, FarIntensity = 0.45 })
	end

	-- world ------------------------------------------------------------------------------------------------
	features.VisNoFog = function(undo)
		V.hold(undo, Lighting, "FogEnd", 100000)
		V.hold(undo, Lighting:FindFirstChildOfClass("Atmosphere"), "Density", 0)
	end
	features.VisNoShadow = function(undo)
		V.hold(undo, Lighting, "GlobalShadows", false)
	end
	features.VisXray = function(undo, alive)
		-- only the modifier of this client: Transparency itself stays what the game wrote
		V.rule(undo, alive, { "MeshPart", "Part", "UnionOperation", "WedgePart" }, "LocalTransparencyModifier", CFG.VisXrayPower / 100, function(inst)
			local m = inst:FindFirstAncestorOfClass("Model")
			while m do
				if m:FindFirstChildOfClass("Humanoid") then -- players and figures stay solid
					return true
				end
				m = m:FindFirstAncestorOfClass("Model")
			end
			return false
		end)
	end

	-- own character: made again after every respawn --------------------------------------------------------
	local function wear(undo, alive, name, make)
		local at: any, made: any = nil, {}
		local function off()
			for _, inst in made do
				inst:Destroy()
			end
			made = {}
		end
		undo(off)
		V.loop(alive, 0.5, name, function()
			local body, root = Ctx.character()
			if body == at and (not body or made[1] and made[1].Parent) then
				return
			end
			off()
			at = body
			if body then
				make(body, root, function(class, props, parent)
					local inst = new(class, props, parent)
					table.insert(made, inst)
					return inst
				end)
			end
		end)
		return function(fn) -- for every piece that is worn now
			for _, inst in made do
				fn(inst)
			end
		end
	end
	features.VisMeGlow = function(undo, alive)
		local s = V.screen(undo, 3)
		local each = wear(undo, alive, "glow", function(body, _, add)
			add("Highlight", { Name = V.own, FillTransparency = 0.6, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.Occluded, Adornee = body, FillColor = color("VisMeColor"), OutlineColor = color("VisMeColor") }, s)
		end)
		paint(alive, "VisMeColor", "glow colour", function(c)
			each(function(h)
				h.FillColor, h.OutlineColor = c, c
			end)
		end)
	end
	features.VisTrail = function(undo, alive)
		local each = wear(undo, alive, "trail", function(_, root, add)
			local a = add("Attachment", { Name = V.own, Position = Vector3.new(0, 1.6, 0) }, root)
			local b = add("Attachment", { Name = V.own, Position = Vector3.new(0, -2.4, 0) }, root)
			-- MaxLength: the farm teleports, without it a line would cross the whole map
			add("Trail", { Name = V.own, Attachment0 = a, Attachment1 = b, Lifetime = 0.9, MaxLength = 60, FaceCamera = true, LightEmission = 0.7, Transparency = NumberSequence.new(0.25, 1), Color = ColorSequence.new(color("VisMeColor")) }, root)
		end)
		paint(alive, "VisMeColor", "trail colour", function(c)
			each(function(t)
				if t:IsA("Trail") then
					t.Color = ColorSequence.new(c)
				end
			end)
		end)
	end
	features.VisLamp = function(undo, alive)
		wear(undo, alive, "light", function(_, root, add)
			add("PointLight", { Name = V.own, Range = 45, Brightness = 2, Shadows = false }, root)
		end)
	end

	-- screen -------------------------------------------------------------------------------------------------
	features.VisCross = function(undo, alive)
		local s = V.screen(undo, 60)
		local bars = {}
		for _, b in Logic.lookCross(CFG.VisCrossStyle, CFG.VisCrossSize) do
			local f = new("Frame", { BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, b[1], 0.5, b[2]), Size = UDim2.fromOffset(b[3], b[4]) }, s)
			new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.5, Thickness = 1 }, f) -- to be seen on a white floor too
			if CFG.VisCrossStyle == "Dot" then
				new("UICorner", { CornerRadius = UDim.new(1, 0) }, f)
			end
			table.insert(bars, f)
		end
		paint(alive, "VisCrossColor", "crosshair", function(c)
			for _, f in bars do
				f.BackgroundColor3 = c
			end
		end)
	end
	local function core(kind)
		return function(undo, alive)
			local place: any = game:GetService("StarterGui")
			local was = place:GetCoreGuiEnabled(kind)
			if was then -- else the game hides it itself and it stays hidden
				undo(function()
					place:SetCoreGuiEnabled(kind, true)
				end)
			end
			V.loop(alive, 2, "Roblox windows", function()
				if place:GetCoreGuiEnabled(kind) then
					place:SetCoreGuiEnabled(kind, false)
				end
			end)
		end
	end
	if not V.noCore then -- set when another part of this game has these two switches already
		features.VisNoChat = core(Enum.CoreGuiType.Chat)
		features.VisNoList = core(Enum.CoreGuiType.PlayerList)
	end

	-- the options ----------------------------------------------------------------------------------------------
	local option, toggle, again = V.option, V.toggle, V.again
	local function both(...) -- one colour for two switches
		local keys = { ... }
		return function()
			for _, key in keys do
				again(key)()
			end
		end
	end
	local P = "Players through walls"
	toggle(P, "VisEsp", "See other players", "Through every wall, only on your screen")
	option(P, { kind = "multi", key = "VisEspShow", default = { Box = true, Line = true, Skeleton = true }, title = "Show", values = { "Name", "Stats", "Distance", "Health", "Outline", "Arrow", "Skeleton", "Box", "Line" }, needs = "VisEsp", changed = again("VisEsp") })
	option(P, { kind = "choice", key = "VisEspColor", default = "Blue", title = "Colour", hint = "By distance: red is close, green is far", values = Logic.ESP_COLORS, needs = "VisEsp" })
	option(P, { kind = "toggle", key = "VisEspFriends", default = true, title = "Friends in green", needs = "VisEsp" })
	option(P, { kind = "slider", key = "VisEspFar", default = 2000, min = 100, max = 10000, step = 100, title = "Up to", hint = "Studs away from you", needs = "VisEsp" })

	local R = "Player radar"
	toggle(R, "VisRadar", "Radar", "Everybody around you, seen from above")
	option(R, { kind = "slider", key = "VisRadarFar", default = 400, min = 50, max = 3000, step = 50, title = "Reach", hint = "Studs to its rim", needs = "VisRadar" })
	option(R, { kind = "slider", key = "VisRadarSize", default = 160, min = 100, max = 300, step = 10, unit = "px", title = "Size", needs = "VisRadar", changed = again("VisRadar") })
	option(R, { kind = "choice", key = "VisRadarCorner", default = V.radarCorner or "Bottom right", title = "Corner", values = { "Bottom left", "Bottom right", "Top left", "Top right" }, needs = "VisRadar", changed = again("VisRadar") })

	local G = "Watch a player"
	option(G, { kind = "info", title = "You see", fn = function()
		return watched and watched.Name or "yourself"
	end })
	option(G, { kind = "button", title = "Next player", hint = "Your farm goes on meanwhile", fn = watchNext })
	option(G, { kind = "button", title = "Go to that player", hint = "The farm takes a break, then goes on", fn = goThere })
	option(G, { kind = "button", title = "Back to me", fn = function()
		V.stop("watch")
		return "The camera is on you"
	end })

	local C = "Picture"
	option(C, { kind = "choice", key = "VisLook", default = "Normal", title = "Colours", values = { "Normal", "Vivid", "Warm", "Cold", "Cinema", "Black and white", "Night vision" }, changed = again("look") })
	option(C, { kind = "slider", key = "VisLookPower", default = 70, min = 10, max = 100, step = 5, unit = "%", title = "Strength", hint = "Of the colours above", changed = again("look") })
	option(C, { kind = "slider", key = "VisGain", default = 0, min = -50, max = 50, step = 5, unit = "%", title = "Brightness", hint = "0 is the game's own", changed = again("look") })
	toggle(C, "VisGlow", "Soft glow", "Bright things shine")
	toggle(C, "VisBlur", "Blur the distance", "Sharp close to you, soft far away")

	local W = "World"
	toggle(W, "VisNoFog", "No fog", "Look as far as the map goes")
	toggle(W, "VisNoShadow", "No shadows")
	toggle(W, "VisXray", "See-through map", "Walls and floors like glass, players stay solid")
	option(W, { kind = "slider", key = "VisXrayPower", default = 60, min = 20, max = 95, step = 5, unit = "%", title = "How clear", needs = "VisXray", changed = again("VisXray") })

	local M = "My character"
	toggle(M, "VisMeGlow", "Coloured outline")
	toggle(M, "VisTrail", "Trail behind me")
	option(M, { kind = "choice", key = "VisMeColor", default = "Rainbow", title = "Colour", hint = "Of outline and trail", values = Logic.LOOK_COLORS, changed = both("VisMeGlow", "VisTrail") })
	toggle(M, "VisLamp", "Light around me", "For dark places")

	local S = "Crosshair"
	toggle(S, "VisCross", "Crosshair", "In the middle of the screen")
	option(S, { kind = "choice", key = "VisCrossStyle", default = "Gap", title = "Shape", values = { "Gap", "Gap and dot", "Cross", "Dot" }, needs = "VisCross", changed = again("VisCross") })
	option(S, { kind = "slider", key = "VisCrossSize", default = 24, min = 8, max = 80, step = 2, unit = "px", title = "Size", needs = "VisCross", changed = again("VisCross") })
	option(S, { kind = "choice", key = "VisCrossColor", default = "Green", title = "Colour", values = Logic.LOOK_COLORS, needs = "VisCross", changed = again("VisCross") })

	if not V.noCore then
		toggle("Less clutter", "VisNoChat", "Hide the chat")
		toggle("Less clutter", "VisNoList", "Hide the player list")
	end

	do -- the cards stand in the order of the options: other players come right after the quick setup
		local list, mine, at = Ctx.options :: any, {}, 0
		for i = #list, 1, -1 do
			local x = list[i]
			if x.tab == "Visuals" and (x.section == P or x.section == R or x.section == G) then
				table.insert(mine, 1, table.remove(list, i))
			end
		end
		for i, x in list do
			if x.tab == "Visuals" and x.section == "Quick setup" then
				at = i
			end
		end
		for i, x in mine do
			table.insert(list, at + i, x)
		end
	end

	V.normal.VisLook, V.normal.VisGain = "Normal", 0 -- what "Restore normal view" sets back besides the switches
	-- a script loaded into a running game: 92_visuals has already switched on what was saved, before the switches of this part were there
	for key in features do
		if not older[key] then
			V.apply(key)
		end
	end
end
