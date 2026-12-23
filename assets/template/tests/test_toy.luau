-- the toy game of gamelib.luau: its real config module, its remotes, its server rules. Goes when the real game comes in
local T = require("../testlib").toy()
local Vector3 = require("@lune/roblox").Vector3
local G, check, near = T.G, T.check, T.near
local w = T.world({ server = true, set = { ["stats/cash"] = 11 }, source = [[
	local RS = game:GetService("ReplicatedStorage")
	local g, R = getgenv(), RS:WaitForChild("Remotes")
	g.Config = require(RS.Shared.Config)
	g.click = function(n) for _ = 1, n or 1 do R.Click:FireServer() end end
	g.buy = function(name) return R.BuyUpgrade:InvokeServer(name) end
	g.rebirth = function() return R.Rebirth:InvokeServer() end
	g.daily = function() R.ClaimDaily:FireServer() end
	g.gems = function() R.BuyGems:FireServer(100) end
	R.Click.OnClientEvent:Connect(function(...) g.told = { ... } end)
]] })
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
check("and T.done would say so", #T.problems() == 1, T.problems()[1])
w.neverOk = true
T.done("toy game")
