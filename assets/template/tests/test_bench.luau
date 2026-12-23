-- the bench itself: a test that passes on a broken bench proves nothing. Knows nothing of the game in gamelib.luau: it stays in a new project
local T = require("../testlib").toy()
local Vector3 = require("@lune/roblox").Vector3
local F, G = T.F, T.G
local check, near = T.check, T.near
local function world(source, opts)
	opts = opts or {}
	opts.source = source
	return T.world(opts)
end

-- clock --------------------------------------------------------------------------------------------------------------------
local w = world([[
	local g = getgenv()
	g.order = {}
	local function say(x) table.insert(g.order, x) end
	task.delay(2, say, "delay 2")
	task.delay(1, say, "delay 1")
	task.spawn(function() say("spawn") local t0 = os.clock() local dt = task.wait(1.5) g.waited, g.dt = os.clock() - t0, dt say("waited") end)
	task.defer(say, "defer")
	say("end")
	local stop = task.delay(0.5, say, "never")
	task.cancel(stop)
	for i = 1, 3 do task.delay(3, say, i) end
]])
check("nothing runs before the clock moves", table.concat(w.genv.order, ",") == "spawn,end", table.concat(w.genv.order, ","))
w.step(3)
check("order of threads", table.concat(w.genv.order, ",") == "spawn,end,defer,delay 1,waited,delay 2,1,2,3", table.concat(w.genv.order, ","))
near("os.clock is virtual", w.genv.waited, 1.5)
near("clock", w.now(), 1003)
w = world([[ task.spawn(function() while true do task.wait(1) getgenv().n = (getgenv().n or 0) + 1 end end) ]])
w.step(100.5)
check("a loop runs once a second", w.genv.n == 100, w.genv.n)

-- instances -----------------------------------------------------------------------------------------------------------------
w = world("local g = getgenv() g.new, g.typeof, g.TweenInfo = Instance.new, typeof, TweenInfo")
local new = w.genv.new
local frame = new("Frame")
check("real default values", frame.Visible == true and frame.BackgroundTransparency == 0 and frame.ZIndex == 1 and frame.Size.X.Scale == 0)
check("real class tree", frame:IsA("GuiObject") and frame:IsA("Instance") and not frame:IsA("TextLabel"))
check("typeof", w.genv.typeof(frame) == "Instance" and w.genv.typeof(frame.MouseEnter) == "RBXScriptSignal" and w.genv.typeof(1) == "number" and w.genv.typeof(w.root.Position) == "Vector3")
check("a wrong property throws", not pcall(function() frame.Text = "x" end) and not pcall(function() return frame.Foo end) and not pcall(new, "Fraem"))
check("a property nobody set is never nil", w.hum.PlatformStand == false and w.hum.Sit == false and w.root.AssemblyMass == 0 and w.hum.MoveDirection == Vector3.zero
	and new("Sound").TimeLength == 0 and w.hum.FloorMaterial ~= nil and w.hum.SeatPart == nil, tostring(w.hum.PlatformStand))
local without = {}
for _, class in { "Humanoid", "Part", "MeshPart", "Model", "Player", "Camera", "Workspace", "Lighting", "Sound", "ParticleEmitter", "Beam", "BillboardGui", "SurfaceGui", "ScreenGui",
	"Frame", "ScrollingFrame", "TextLabel", "TextButton", "TextBox", "ImageLabel", "UIStroke", "UIGradient", "UIListLayout", "UserInputService", "ProximityPrompt", "Highlight" } do
	for name, kind in F.classInfo(class).props do
		if F.classInfo(class).default[name] == nil and F.zero(kind) == nil then without[kind] = class .. "." .. name end
	end
end
for _, kind in { "Ref", "NetAssetRef", "UniqueId", "SecurityCapabilities", "SharedString", "Content", "Tags", "Attributes", "PhysicalProperties", "ColorSequence", "NumberSequence", "Region3int16", "MaterialColors" } do without[kind] = nil end
check("every other property type has a value", next(without) == nil, tostring(next(without)) .. " " .. tostring(without[next(without) or ""]))
local heard = {}
frame.ChildAdded:Connect(function(c) table.insert(heard, c.Name) end)
local label = new("TextLabel")
label.Name = "Title"
label.Parent = frame
check("children by name", frame.Title == label and heard[1] == "Title" and label.Parent == frame and frame:FindFirstChild("nobody") == nil)
local changes = 0
local c = label:GetPropertyChangedSignal("Text"):Connect(function() changes += 1 end)
label.Text = "a"
label.Text = "a"
label.Text = "b"
check("property signals only on a change", changes == 2, changes)
c:Disconnect()
label.Text = "c"
check("disconnect", changes == 2 and c.Connected == false)
label:SetAttribute("Level", 1)
label:GetAttributeChangedSignal("Level"):Connect(function() changes = label:GetAttribute("Level") end)
label:SetAttribute("Level", 7)
check("attribute signals", changes == 7)
frame:Destroy()
check("destroy", label.Parent == nil and not pcall(function() label.Parent = w.workspace end) and F.listeners(label:GetAttributeChangedSignal("Level")) == 0)
local part = w.part("P", w.workspace, 10, 5, 0)
part.Position = Vector3.new(4, 5, 6)
near("moving a part", part.CFrame.Position.X, 4)
local hit = w.workspace:Raycast(w.root.Position, Vector3.new(0, -40, 0))
check("a ray finds the ground", hit ~= nil and hit.Instance.Name == "Baseplate" and math.abs(hit.Position.Y) < 1e-6 and hit.Normal.Y == 1, hit and hit.Instance.Name)

-- character -----------------------------------------------------------------------------------------------------------------
w.hum:MoveTo(Vector3.new(32, 0, 0))
w.step(1)
near("walks at WalkSpeed", w.root.Position.X, 16, 0.9)
w.step(2)
near("arrives", w.root.Position.X, 31.5, 1)
local was = w.char
w.die(3)
check("dead", w.hum.Health == 0 and w.player.Character == was)
w.step(3.1)
check("a new character at the spawn", w.player.Character ~= was and w.hum.Health == 100 and w.root.Position.X == 0 and w.char.Parent == w.workspace)

-- the toy game, real module, remotes ------------------------------------------------------------------------------------------
w = world([[
	local RS = game:GetService("ReplicatedStorage")
	local g, R = getgenv(), RS:WaitForChild("Remotes")
	g.Config = require(RS.Shared.Config)
	g.click = function(n) for _ = 1, n or 1 do R.Click:FireServer() end end
	g.buy = function(name) return R.BuyUpgrade:InvokeServer(name) end
	g.rebirth = function() return R.Rebirth:InvokeServer() end
	g.daily = function() R.ClaimDaily:FireServer() end
	g.gems = function() R.BuyGems:FireServer(100) end
	R.Click.OnClientEvent:Connect(function(...) g.told = { ... } end)
]], { server = true, set = { ["stats/cash"] = 11 } })
local g, cash = w.genv, w.player.leaderstats.Cash
check("the game's real module", g.Config.Rebirth.base == 1e5 and g.Config == w.g.mod("Shared/Config") and G.config().Daily.reward == 500)
check("start values", cash.Value == 11 and w.get("stats/cash") == 11)
local t0 = w.now()
check("an answer from the server", g.buy("Speed") == true and w.player:GetAttribute("Upgrade_Speed") == 1 and w.now() > t0) -- called from the test: the clock moves by itself
near("the price is taken", cash.Value, 1)
check("too poor", g.buy("Speed") == false and g.buy("Nothing") == false)
check("what was sent", #w.sent("BuyUpgrade") == 3 and w.sent("BuyUpgrade")[1][1] == "Speed" and w.log[1].name == "BuyUpgrade")
g.click(10)
w.step(1)
near("ten clicks at once: two count", cash.Value, 3)
for _ = 1, 100 do g.click() w.step(0.1) end
near("ten clicks a second: 2.2 count", cash.Value, 3 + 22, 1.5)
g.daily()
w.step(1)
check("daily is too far away", w.get("daily/at") == 0)
w.root.CFrame = w.workspace.Pads.Daily.CFrame + Vector3.new(0, 3, 0)
local before = cash.Value
g.daily()
w.step(1)
check("daily at the pad", cash.Value == before + 500 and w.player:GetAttribute("DailyAt") > 1e9)
g.daily()
w.step(1)
check("daily once a day", cash.Value == before + 500)
w.set("stats/cash", 2e5)
w.set("upgrades/Value", 4)
check("rebirth is too far away", g.rebirth() == false)
w.root.CFrame = w.workspace.Pads.Rebirth.CFrame
check("rebirth", g.rebirth() == true and cash.Value == 0 and w.player.leaderstats.Rebirths.Value == 1 and w.player:GetAttribute("Upgrade_Value") == 0)
near("click pay", G.pay({ Value = 3, rebirths = 2 }), 8)
near("price", G.price("Value", 2), 36)
w.answer("Click", "hello", 5)
check("the server speaks to the client", g.told[1] == "hello" and g.told[2] == 5)
local asked
w.onAsk = function(name, a) asked = name .. " " .. tostring(a) return "own", 2 end
local a, b = g.buy("Value")
check("the test's own server", a == "own" and b == 2 and asked == "BuyUpgrade Value")
g.gems()
check("the purchase remote is seen", #w.sent("BuyGems") == 1)
w.neverOk = true -- for the real T.done below

-- remotes, with the test as the server -----------------------------------------------------------------------------------------
w = world([[
	local g, RS = getgenv(), game:GetService("ReplicatedStorage")
	g.ask = function(...) return RS.Ask:InvokeServer(...) end
	g.tell = function(...) RS.Tell:FireServer(...) end
	g.listen = function() for i = 1, 2 do RS.Tell.OnClientEvent:Connect(function(x) g["told" .. i] = x end) end end
]], { lag = 4, onAsk = function(name, x) return name .. x, nil, 3 end })
w.remote("RemoteFunction", "Ask", w.replicated)
w.remote("RemoteEvent", "Tell", w.replicated)
local asked = w.now()
local one, two, three = w.genv.ask("?") -- called from the test itself: the clock moves on
check("the test's own server answers, late", one == "Ask?" and two == nil and three == 3 and w.now() - asked == 4, w.now() - asked)
local got
w.onSend = function(name, a, b) got = name .. tostring(a) .. tostring(b) end
w.genv.tell(1, nil)
check("written down at once", #w.sent("Tell") == 1 and w.sent("Tell")[1][1] == 1 and w.sent("Tell")[1].n == 2 and w.log[1].name == "Ask" and got == nil)
w.step(4)
check("delivered later", got == "Tell1nil", got)
w.genv.listen()
w.answer("Tell", "hello")
check("every listener hears the server", w.genv.told1 == "hello" and w.genv.told2 == "hello")
w.onAsk = function() coroutine.yield() end
local back = false
w.run(function() w.genv.ask() back = true end)
w.step(600)
check("a server that never answers", back == false and #w.sent("Ask") == 2)
local never = G.NEVER
G.NEVER = { "Tell" }
w.clear()
check("a forbidden call is found, also after clear()", #w.log == 0 and string.find(table.concat(T.problems(), " "), "sent Tell, which it must never do", 1, true) ~= nil)
G.NEVER = never
w.never = {}
w.service("MarketplaceService"):PromptGamePassPurchase(w.player, 123)
check("a purchase window is found", string.find(table.concat(T.problems(), " "), "PromptGamePassPurchase 123", 1, true) ~= nil)
table.clear(w.prompts)

-- executor and services --------------------------------------------------------------------------------------------------------
w = world([[
	local g = getgenv()
	writefile("a.txt", "x")
	g.read, g.has, g.missing = readfile("a.txt"), isfile("b.txt"), pcall(readfile, "b.txt")
	local H = game:GetService("HttpService")
	g.json = H:JSONDecode(H:JSONEncode({ a = { 1, 2 } })).a[2]
	g.noclip = setclipboard == nil
	game:GetService("Players").LocalPlayer.Idled:Connect(function() game:GetService("VirtualUser"):ClickButton2(Vector2.new()) end)
	game:GetService("UserInputService").InputBegan:Connect(function(i) g.key = i.KeyCode.Name end)
	game:GetService("RunService").Heartbeat:Connect(function(dt) g.beats = (g.beats or 0) + 1 end)
	g.place = game.PlaceId
]], { env = { setclipboard = false }, frames = 30 })
g = w.genv
check("files", g.read == "x" and g.has == false and g.missing == false and w.files["a.txt"] == "x" and g.json == 2 and g.noclip and g.place == T.PLACE)
w.idle()
w.key("F5")
w.step(1)
check("idle, keys, frames", g.virtualClicks == 1 and g.key == "F5" and math.abs(g.beats - 30) <= 1, tostring(g.beats))

-- the GAME line --------------------------------------------------------------------------------------------------------------------
local LINE = 'local GAME = { name = "Real", slug = "real", version = "0.1.0", places = { [77] = true }, prefix = "[Real]" }'
local OWN = "-- first line" .. string.char(10) .. LINE .. string.char(10) .. "getgenv().slug, getgenv().line = GAME.slug, debug.info(1, 'l')"
w = world(OWN)
check("T.toy(): the toy game's table stands in for the real one, line numbers stay", w.genv.slug == "toy" and T.GAME.slug == "toy" and T.PLACE == 1 and w.genv.line == 3, tostring(w.genv.slug) .. " " .. tostring(w.genv.line))

-- a name the bench does not have: one message that lists them all, at once. Before it every world waited 10 s and the test broke somewhere else
local build = G.build
G.build = function(w)
	build(w)
	w.replicated.Remotes.Click.Name, w.replicated.Remotes.Rebirth.Name = "Tap", "Reset"
end
local began, ok, why = os.clock(), pcall(T.world, { server = true })
why = tostring(why)
check("missing remotes are named at once", ok == false and string.find(why, "Remotes.Click", 1, true) ~= nil and string.find(why, "Remotes.Rebirth", 1, true) ~= nil and os.clock() - began < 3, why)
w = T.world({ late = true })
w.step(20)
check("late = true: the test wants to see that", #w.Ctx.stats.missing == 2 and w.Ctx.brain ~= nil)
G.build = build
check("T.parts", table.find(T.parts(), "05_game.luau") ~= nil and T.parts(90)[#T.parts(90)] < "90" and #T.parts(90) < #T.parts())

G.live = function(world) world.run(function() while true do world.wait(1) world.set("stats/cash", world.get("stats/cash") + 5) end end) end
w = T.world({ server = true, exact = true, parts = T.BASE })
w.step(10.5)
G.live = nil
check("G.live: a server that acts by itself", w.Ctx.num("stats/cash") == 50, w.Ctx.num("stats/cash"))
check("data types for a config of the game", F.types().Color3.fromHex("#ff0000").R == 1 and F.types().Enum.Material.Wood.Name == "Wood")

-- a panel -----------------------------------------------------------------------------------------------------------------------
w = world([[
	local g = getgenv()
	local gui = Instance.new("ScreenGui")
	local function add(class, name, parent, x, y) local o = Instance.new(class) o.Name = name o.Size = UDim2.new(0.5, x, 0, y) o.Parent = parent return o end
	local panel = add("Frame", "Panel", gui, 0, 200)
	local b = add("TextButton", "Go", panel, 0, 40)
	b.Position = UDim2.fromOffset(10, 20)
	b.Activated:Connect(function() g.clicks = (g.clicks or 0) + 1 task.wait(1) b.Text = "done" end)
	local box = add("TextBox", "Box", panel, 0, 40)
	box:GetPropertyChangedSignal("Text"):Connect(function() g.typed = box.Text end)
	b.MouseEnter:Connect(function() game:GetService("TweenService"):Create(b, TweenInfo.new(0.2), { BackgroundTransparency = 0.5 }):Play() end)
	gui.Parent = gethui()
]])
g = w.genv
w.click("Panel/Go")
check("a click", g.clicks == 1 and w.text("Panel/Go") == "Button")
w.step(1.1)
check("a listener that waits goes on later", w.text("Panel/Go") == "done")
w.type("Panel/Box", "abc")
w.hover("Panel/Go")
check("typing, hover, tween", g.typed == "abc" and w.at("Panel/Go").BackgroundTransparency == 0.5 and g.tweens == 1 and g.made == 4)
check("size on the screen", w.at("Panel/Go").AbsoluteSize.X == 320 and w.at("Panel/Go").AbsolutePosition.Y == 20, tostring(w.at("Panel/Go").AbsoluteSize))
w.at("Panel").Visible = false
check("hidden means not seen", w.seen("Panel/Go") == false and w.at("Panel/Nothing") == nil and not pcall(w.click, "Panel/Nothing"))

-- the bench reports what went wrong by itself ------------------------------------------------------------------------------------
local function quietly(fn) -- runs fn, gives back how many failures it added, and takes them away again
	local was = T.fail
	fn()
	local n = T.fail - was
	T.fail = was
	return n
end
print("-- the next 1 FAIL line is wanted")
check("an error in a thread is a failure", quietly(function() world("task.delay(1, function() error('boom') end)").step(2) end) == 1)
T.done("bench")
