--[[ The generic fakes under the bench: signals, Instances, and the loader for real game modules from a dump. No game facts here.
	Instances know the real classes: Lune carries Roblox's class list, so IsA, default values and wrong member names behave like the
	engine. A wrong name throws "X is not a valid member of ..." here too: a bench that answers nil hides exactly that live error.
	Internals the picture export and tests may read: inst._p (values that were set), inst._kids (array), inst._attrs. ]]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local F = {}
local CFrame, Vector2, Vector3 = roblox.CFrame, roblox.Vector2, roblox.Vector3
function F.here(level) -- the folder of the file that asks, whatever folder lune was started in
	return (string.gsub(debug.info((level or 1) + 1, "s"), "\\", "/"):match("^(.*)/[^/]*$") or ".") .. "/"
end
F.ROOT = F.here() -- the project folder
-- Vector3, Color3, Enum and the other data types as globals for code of the game: F.modules{ env = F.types() }
function F.types()
	local out = {}
	for _, k in { "Vector3", "Vector2", "Vector3int16", "CFrame", "Color3", "UDim2", "UDim", "Enum", "ColorSequence", "ColorSequenceKeypoint", "NumberSequence", "NumberSequenceKeypoint",
		"NumberRange", "Rect", "Font", "BrickColor", "Region3", "Ray", "PhysicalProperties" } do out[k] = roblox[k] end
	return out
end

-- signals ---------------------------------------------------------------------------------------------------------------
-- run(fn, ...) starts a listener as its own thread, like the engine: a listener that waits must not stop the one who fired
local function direct(fn, ...)
	local ok, err = coroutine.resume(coroutine.create(fn), ...)
	if not ok then error(err, 0) end
end
local Signal, Connection = {}, {}
Signal.__index, Connection.__index = Signal, Connection
Signal.__tostring = function() return "Signal" end
function Connection:Disconnect()
	self.Connected = false
	local i = table.find(self._sig.fns, self)
	if i then table.remove(self._sig.fns, i) end
end
function Signal:Connect(fn)
	assert(type(fn) == "function", "Connect needs a function")
	local c = setmetatable({ Connected = true, _fn = fn, _sig = self }, Connection)
	table.insert(self.fns, c)
	return c
end
Signal.ConnectParallel = Signal.Connect
function Signal:Once(fn)
	local c
	c = self:Connect(function(...) c:Disconnect() fn(...) end)
	return c
end
function Signal:Wait()
	local co = coroutine.running()
	self:Once(function(...) coroutine.resume(co, ...) end)
	return coroutine.yield()
end
function Signal:Fire(...)
	if #self.fns == 0 then return end
	for _, c in table.clone(self.fns) do
		if c.Connected then self.run(c._fn, ...) end
	end
end
function F.signal(run) return setmetatable({ fns = {}, run = run or direct }, Signal) end
function F.listeners(sig) return #sig.fns end -- how many are still connected: the test for "cleans up after itself"

-- a stand-in for anything that does not matter: indexing, calling and arithmetic give another stand-in
local function void(name)
	local t
	local same = function() return t end
	t = setmetatable({}, {
		__index = function(_, k)
			if k == "Connect" or k == "Once" then return function() return { Connected = true, Disconnect = function() end } end end
			return void((name or "void") .. "." .. tostring(k))
		end,
		__call = function() return void() end, __newindex = function() end, __tostring = function() return name or "void" end,
		__iter = function() return function() return nil end end, __len = function() return 0 end,
		__mul = same, __add = same, __sub = same, __div = same, __unm = same,
	})
	return t
end
F.void = void

-- classes ---------------------------------------------------------------------------------------------------------------
local db = roblox.getReflectionDatabase()
local classes = {}
local function info(class) -- { is = { [ancestor] = true }, props = { [name] = type name }, default = { [name] = value } }
	local c = classes[class]
	if c then return c end
	c = { is = {}, props = {}, default = {} }
	local at = db:FindClass(class)
	if not at then return nil end
	for k, v in at.DefaultProperties do c.default[k] = v end
	while at do
		c.is[at.Name] = true
		for k, v in at.Properties do c.props[k] = v.Datatype end
		at = at.Superclass and db:FindClass(at.Superclass)
	end
	c.is.Instance = true
	classes[class] = c
	return c
end
F.classInfo = info
-- what a property reads that nobody set and that has no default value in the class list. The type names are those of the class list
-- (Bool, Float32), not Luau's. Only Ref (another instance) and a few types without a Lune value are nil, as in the engine
local ZERO = { Bool = false, Faces = roblox.Faces.new(), Axes = roblox.Axes.new(), String = "", ContentId = "", BinaryString = "", Vector2 = Vector2.new(), Vector3 = Vector3.new(), CFrame = CFrame.new(),
	OptionalCFrame = CFrame.new(), Color3 = roblox.Color3.new(), Color3uint8 = roblox.Color3.new(), UDim = roblox.UDim.new(), UDim2 = roblox.UDim2.new(),
	BrickColor = roblox.BrickColor.new("Medium stone grey"), Rect = roblox.Rect.new(0, 0, 0, 0), NumberRange = roblox.NumberRange.new(0), Font = roblox.Font.new("rbxasset://fonts/families/LegacyArial.json") }
for _, name in { "Float32", "Float64", "Int32", "Int64" } do ZERO[name] = 0 end
function F.zero(kind)
	local v = ZERO[kind]
	if v == nil and string.sub(kind, 1, 5) == "Enum." then -- the item with the smallest number
		for _, item in roblox.Enum[string.sub(kind, 6)]:GetEnumItems() do if v == nil or item.Value < v.Value then v = item end end
		ZERO[kind] = v
	end
	return v
end
-- the class list has no events. An event name missing here is reported as "not a valid member": add it
F.EVENTS = {}
for name in string.gmatch([[Changed ChildAdded ChildRemoved DescendantAdded DescendantRemoving Destroying AncestryChanged AttributeChanged
	Touched TouchEnded CharacterAdded CharacterRemoving CharacterAppearanceLoaded Idled Chatted OnTeleport PlayerAdded PlayerRemoving
	Died HealthChanged StateChanged Running Jumping FreeFalling Seated MoveToFinished
	Activated MouseButton1Click MouseButton2Click MouseButton1Down MouseButton1Up MouseButton2Down MouseButton2Up MouseEnter MouseLeave MouseMoved MouseWheelForward
	MouseWheelBackward InputBegan InputChanged InputEnded TouchTap TouchPan TouchPinch FocusLost Focused SelectionGained SelectionLost
	JumpRequest WindowFocused WindowFocusReleased LastInputTypeChanged TextBoxFocused TextBoxFocusReleased GamepadConnected
	OnClientEvent Triggered PromptShown PromptHidden PromptButtonHoldBegan PromptButtonHoldEnded MouseClick Equipped Unequipped
	Heartbeat RenderStepped Stepped PreRender PreAnimation PreSimulation PostSimulation Completed Ended Loaded Stopped DidLoop
	ErrorMessageChanged MenuOpened MenuClosed ServiceAdded Close MessageOut TeleportInitFailed LocalPlayerArrivedFromTeleport
	PromptProductPurchaseFinished PromptGamePassPurchaseFinished PromptPurchaseFinished MessageReceived ChildReordered]], "%S+") do F.EVENTS[name] = true end

-- Instances -------------------------------------------------------------------------------------------------------------
-- F.space{ run = , wait = , onMiss = } -> new(class, name, parent, props). One space per world.
function F.space(env)
	env = env or {}
	local I, S = {}, { soft = 0 } -- S.soft > 0: a missing child is a stand-in (used while a game module loads and touches screens)
	S.class = I
	local function path(self)
		local up = self._p.Parent
		return (up and up._p.ClassName ~= "DataModel" and path(up) .. "." or "") .. tostring(self._p.Name)
	end
	local function screen(self, k) -- AbsoluteSize and AbsolutePosition without layouts: good enough for "does it fit"
		local up = self._p.Parent
		local cam = S.camera and S.camera._p.ViewportSize or Vector2.new(1280, 720)
		if self._p.ClassName == "ScreenGui" or not up or not info(up._p.ClassName).is.GuiBase2d then
			if k == "AbsoluteSize" then return cam end
			return Vector2.new(0, 0)
		end
		local size, upSize = self.Size, up.AbsoluteSize
		local mine = size and Vector2.new(size.X.Scale * upSize.X + size.X.Offset, size.Y.Scale * upSize.Y + size.Y.Offset) or upSize
		if k == "AbsoluteSize" then return mine end
		local at, pos, anchor = up.AbsolutePosition, self.Position, self.AnchorPoint
		if not pos then return at end
		return Vector2.new(at.X + pos.X.Scale * upSize.X + pos.X.Offset - anchor.X * mine.X, at.Y + pos.Y.Scale * upSize.Y + pos.Y.Offset - anchor.Y * mine.Y)
	end
	I.__index = function(self, k)
		local p = self._p
		local v = p[k]
		if v ~= nil then return v end
		v = I[k]
		if v ~= nil then return v end
		local c = info(p.ClassName)
		if c.props[k] then
			if k == "Position" and p.CFrame then return p.CFrame.Position end
			if (k == "AbsoluteSize" or k == "AbsolutePosition") and c.is.GuiBase2d then return screen(self, k) end
			v = c.default[k]
			if v == nil then v = F.zero(c.props[k]) end
			return v
		end
		if F.EVENTS[k] then
			v = F.signal(env.run)
			p[k] = v
			return v
		end
		for _, kid in self._kids do if kid._p.Name == k then return kid end end
		if S.soft > 0 or S.loose then return S.soft > 0 and void(path(self) .. "." .. tostring(k)) or nil end
		error(("%s is not a valid member of %s \"%s\" (if the engine has it: add it to fakelib.luau)"):format(tostring(k), p.ClassName, path(self)), 2)
	end
	local function changed(self, k)
		local s = self._sigs
		if s and s[k] then s[k]:Fire() end
		local any = self._p.Changed
		if any then any:Fire(k) end
	end
	local function setParent(self, v)
		local p = self._p
		local old = p.Parent
		if old == v then return end
		if self._gone and v then error("The Parent property of " .. tostring(p.Name) .. " is locked", 3) end
		if v ~= nil and (type(v) ~= "table" or not v._kids) then error("Parent must be an Instance", 3) end
		if old then
			local i = table.find(old._kids, self)
			if i then table.remove(old._kids, i) end
		end
		p.Parent = v
		if v then table.insert(v._kids, self) end
		if old and old._p.ChildRemoved then old._p.ChildRemoved:Fire(self) end
		if v and v._p.ChildAdded then v._p.ChildAdded:Fire(self) end
		local x = old
		while x do
			if x._p.DescendantRemoving then x._p.DescendantRemoving:Fire(self) end
			x = x._p.Parent
		end
		x = v
		while x do
			if x._p.DescendantAdded then
				x._p.DescendantAdded:Fire(self)
				for _, d in self:GetDescendants() do x._p.DescendantAdded:Fire(d) end
			end
			x = x._p.Parent
		end
		if p.AncestryChanged then p.AncestryChanged:Fire(self, v) end
		changed(self, "Parent")
	end
	I.__newindex = function(self, k, v)
		if k == "Parent" then return setParent(self, v) end
		local p = self._p
		local c = info(p.ClassName)
		if not c.props[k] and p[k] == nil and not S.loose and type(v) ~= "function" then
			error(("%s is not a valid member of %s \"%s\" (if the engine has it: add it to fakelib.luau)"):format(tostring(k), p.ClassName, path(self)), 2)
		end
		if k == "Position" and p.CFrame then -- a part: moving it keeps its turn
			k, v = "CFrame", CFrame.new(v) * p.CFrame.Rotation
		end
		if p[k] == v and v ~= nil then return end -- the engine fires nothing when the value stays the same
		p[k] = v
		if k == "Value" and p.Changed and c.is.ValueBase then -- .Changed of a value object hands over the value, not the name
			local s = self._sigs
			if s and s.Value then s.Value:Fire() end
			p.Changed:Fire(v)
			return
		end
		changed(self, k)
		if k == "CFrame" then changed(self, "Position") end
	end
	I.__tostring = function(self) return tostring(self._p.Name) end
	function I:IsA(c) return info(self._p.ClassName).is[c] == true end
	function I:GetChildren() return table.clone(self._kids) end
	function I:GetDescendants()
		local o = {}
		local function walk(x) for _, c in x._kids do table.insert(o, c) walk(c) end end
		walk(self)
		return o
	end
	function I:QueryDescendants(c) local o = {} for _, d in self:GetDescendants() do if d:IsA(c) then table.insert(o, d) end end return o end -- class names only
	function I:FindFirstChild(n, deep)
		for _, c in deep and self:GetDescendants() or self._kids do if c._p.Name == n then return c end end
		return nil
	end
	function I:FindFirstChildOfClass(n) for _, c in self._kids do if c._p.ClassName == n then return c end end return nil end
	function I:FindFirstChildWhichIsA(n, deep) for _, c in deep and self:GetDescendants() or self._kids do if c:IsA(n) then return c end end return nil end
	function I:FindFirstAncestor(n) local x = self._p.Parent while x do if x._p.Name == n then return x end x = x._p.Parent end return nil end
	function I:FindFirstAncestorOfClass(n) local x = self._p.Parent while x do if x._p.ClassName == n then return x end x = x._p.Parent end return nil end
	function I:FindFirstAncestorWhichIsA(n) local x = self._p.Parent while x do if x:IsA(n) then return x end x = x._p.Parent end return nil end
	function I:WaitForChild(n, limit)
		local c = self:FindFirstChild(n)
		if c then return c end
		if S.soft > 0 then return void(path(self) .. "." .. tostring(n)) end
		if S.onWait then S.onWait(path(self) .. "." .. tostring(n)) end
		local waited = 0
		while not c and waited < (limit or 60) and env.wait do -- the engine waits for ever without a limit; here that is an error after 60 s
			waited += env.wait(0.1)
			c = self:FindFirstChild(n)
		end
		if not c and not limit then error(("WaitForChild: %s never came to %s"):format(tostring(n), path(self)), 2) end
		return c
	end
	function I:GetAttribute(k) return self._attrs[k] end
	function I:SetAttribute(k, v)
		if self._attrs[k] == v then return end
		self._attrs[k] = v
		local s = self._sigs and self._sigs["@" .. k]
		if s then s:Fire() end
		if self._p.AttributeChanged then self._p.AttributeChanged:Fire(k) end
	end
	function I:GetAttributes() return table.clone(self._attrs) end
	local function sigOf(self, key)
		local s = rawget(self, "_sigs")
		if not s then s = {} rawset(self, "_sigs", s) end
		s[key] = s[key] or F.signal(env.run)
		return s[key]
	end
	function I:GetAttributeChangedSignal(k) return sigOf(self, "@" .. k) end
	function I:GetPropertyChangedSignal(k)
		if not info(self._p.ClassName).props[k] and not S.loose then error(k .. " is not a valid property name.", 2) end
		return sigOf(self, k)
	end
	function I:IsDescendantOf(a) local x = self._p.Parent while x do if x == a then return true end x = x._p.Parent end return false end
	function I:IsAncestorOf(d) return d:IsDescendantOf(self) end
	function I:GetFullName() return path(self) end
	function I:GetDebugId() return tostring(self._id) end
	function I:Destroy()
		if self._gone then return end
		if self._p.Destroying then self._p.Destroying:Fire() end
		setParent(self, nil)
		self._gone = true
		for _, c in table.clone(self._kids) do c:Destroy() end
		for _, v in self._p do if type(v) == "table" and getmetatable(v) == Signal then for _, c in table.clone(v.fns) do c:Disconnect() end end end
		for _, s in self._sigs or {} do for _, c in table.clone(s.fns) do c:Disconnect() end end
	end
	function I:Remove() self.Parent = nil end
	function I:ClearAllChildren() for _, c in table.clone(self._kids) do c:Destroy() end end
	function I:Clone()
		local n = S.new(self._p.ClassName, self._p.Name)
		for k, v in self._p do if k ~= "Parent" and not (type(v) == "table" and getmetatable(v) == Signal) then n._p[k] = v end end
		for k, v in self._attrs do n._attrs[k] = v end
		for k, v in self do if type(k) == "string" and string.sub(k, 1, 1) ~= "_" then rawset(n, k, v) end end
		for _, c in self._kids do c:Clone().Parent = n end
		return n
	end
	local function pivotOf(self)
		if self._p.CFrame then return self._p.CFrame end
		local main = self._p.PrimaryPart
		if main then return main._p.CFrame end
		for _, d in self:GetDescendants() do if d._p.CFrame then return d._p.CFrame end end
		return CFrame.new()
	end
	function I:GetPivot() return pivotOf(self) end
	function I:PivotTo(cf)
		if self._p.CFrame then self.CFrame = cf return end
		local move = cf * pivotOf(self):Inverse()
		for _, d in self:GetDescendants() do if d._p.CFrame then d.CFrame = move * d._p.CFrame end end
	end
	function I:GetBoundingBox() return pivotOf(self), self._p.Size or Vector3.new(4, 4, 4) end
	function I:GetExtentsSize() return self._p.Size or Vector3.new(4, 4, 4) end
	-- text fields and tools the panel uses
	function I:CaptureFocus() self.Focused:Fire() end
	function I:ReleaseFocus(enter) self.FocusLost:Fire(enter == true) end
	function I:Play() self._p.IsPlaying = true end
	function I:Stop() self._p.IsPlaying = false end
	local ids = 0
	function S.new(class, name, parent, props)
		if not info(class) then error(("Unable to create an Instance of type \"%s\""):format(tostring(class)), 2) end
		ids += 1
		local n = setmetatable({ _p = { ClassName = class, Name = name or class }, _kids = {}, _attrs = {}, _sigs = false, _gone = false, _id = ids }, I)
		for k, v in props or {} do n._p[k] = v end
		if parent then n.Parent = parent end
		return n
	end
	function S.is(x) return type(x) == "table" and getmetatable(x) == I end
	return S
end
function F.isSignal(x) return type(x) == "table" and getmetatable(x) == Signal end
function F.isConnection(x) return type(x) == "table" and getmetatable(x) == Connection end

-- real game modules -----------------------------------------------------------------------------------------------------
-- A folder with manifest.json, [{ "path": ["Shared", "Config"], "class": "ModuleScript", "file": "12_Config.lua", "root": "ReplicatedStorage" }],
-- and the sources. Everything is read up front: fs.readFile yields, and that would break the virtual clock.
local dumps = {}
function F.dump(dir)
	local d = dumps[dir]
	if d then return d end
	d = { list = serde.decode("json", fs.readFile(dir .. "/manifest.json")), src = {} }
	for _, m in d.list do
		if m.file and not d.src[m.file] then d.src[m.file] = fs.readFile(dir .. "/" .. m.file) end
	end
	dumps[dir] = d
	return d
end
-- what decompilers get wrong. (1) type notes that are not Luau types ("x: function?") stop the compiler. (2) "local i = find(x) or
-- error(...)" comes out as an error that always runs, followed by "v12 = nil". Add a new game's oddities here
function F.fixSource(src)
	src = string.gsub(src, "error%(([^\n]+)%);\n(%s*)(v%d+) = nil;", "if not %3 then error(%1) end;\n%2")
	for _, t in { "function", "userdata", "table" } do src = string.gsub(src, "([%w_%.]+): " .. t .. "(%??)([,%)])", "%1: any%3") end
	return src
end
-- F.compile(src, names, name) -> function(values in the order of names). The names are locals around the source: luau.load with an
-- environment table makes the same code four times slower. The source sits in a function of its own, so it has its own 200 locals
-- and its "..." is empty, as in the game ("local Layout = ... or require(...)" got the bench's values before)
function F.compile(src, names, label, native)
	local head = #names > 0 and "local " .. table.concat(names, ", ") .. " = ...; " or ""
	return luau.load(head .. "return (function(...) " .. string.gsub(src, "%f[%w]export type%f[%W]", "type") .. "\nend)()", { debugName = label, codegenEnabled = native })
end
-- F.modules{ dump, space, roots = { ReplicatedStorage = inst }, env = { game = ... }, stubs = { ["Packages/Net"] = function(inst) return ... end } }
-- -> { require = , mod = function("Shared/Config"), nodes = { [path] = instance } }. A stub replaces a module that cannot run here (network, data service).
function F.modules(o)
	local M = { nodes = {}, loaded = {} }
	local file, pathOf = {}, {}
	for _, m in o.dump.list do
		local at, path = o.roots[m.root or "ReplicatedStorage"], ""
		assert(at, "manifest.json names a root the bench does not have: " .. tostring(m.root))
		for i, part in m.path do
			path = i == 1 and part or path .. "/" .. part
			local n = M.nodes[path]
			if not n then
				n = o.space.new(i == #m.path and m.class or "Folder", part, at)
				M.nodes[path], pathOf[n] = n, path
			end
			at = n
		end
		file[at] = m.file or nil
		if m.value ~= nil then at._p.Value = m.value end
		for k, v in m.attrs or {} do at._attrs[k] = v end
	end
	local names, vals = {}, {}
	local load
	local asking -- the module whose require runs
	local function fromText(text) -- require("./Economy"), "../Shared/Config", "@self/Part", "@game/ReplicatedStorage/Shared/Config"
		local at = asking and asking._p.Parent
		for i, part in string.split(text, "/") do
			if part == "@self" then at = asking
			elseif part == "@game" then at = o.env.game
			elseif part == ".." then at = at and at._p.Parent
			elseif part ~= "." then at = at and at:FindFirstChild(part) end
			if i == 1 and part ~= "." and part ~= ".." and string.sub(part, 1, 1) ~= "@" then at = nil end
		end
		return at
	end
	function M.require(n)
		if type(n) == "string" then n = fromText(n) or n end
		if type(n) ~= "table" or not pathOf[n] then error(("require of %s, which is not in game/ (pull it with pull_modules.py or give it a stub in gamelib.luau)"):format(tostring(n)), 2) end
		return load(n)
	end
	for k, v in o.env do if k ~= "script" and k ~= "require" then table.insert(names, k) table.insert(vals, v) end end
	table.insert(names, 1, "script")
	table.insert(names, 2, "require")
	load = function(n)
		local was = M.loaded[n]
		if was ~= nil then
			if was == M then error("modules require each other in a circle at " .. pathOf[n]) end
			return was
		end
		local stub = o.stubs and o.stubs[pathOf[n]]
		if stub then M.loaded[n] = stub(n) return M.loaded[n] end
		local src = o.dump.src[file[n] or ""]
		assert(src, "no source for " .. pathOf[n] .. " in the dump: give it a stub")
		M.loaded[n] = M
		o.space.soft += 1
		local before = asking
		asking = n
		local ok, out = pcall(function() return F.compile(F.fixSource(src), names, pathOf[n])(n, M.require, table.unpack(vals)) end)
		asking = before
		o.space.soft -= 1
		if not ok then M.loaded[n] = nil error(("game module %s: %s"):format(pathOf[n], tostring(out)), 0) end
		if out == nil then out = false end
		M.loaded[n] = out
		return out
	end
	function M.mod(path) return M.require(assert(M.nodes[path], "no module " .. path .. " in the dump")) end
	return M
end
return F
