-- StarterPlayerScripts.PotionClient (decompiled)
local u1 = game:GetService("ReplicatedStorage")
local u2 = game:GetService("Players").LocalPlayer
local u3 = require(u1.Shared.Config)
local u4 = u1.Remotes

-- attributes on the player: Potion_<Name> = how many you own, PotionEnds_<Name> = server time the running one ends (0 = none)
local function secondsLeft(p5)
	return math.max(0, (u2:GetAttribute("PotionEnds_" .. p5) or 0) - workspace:GetServerTimeNow())
end

local function onUse(p7, p8)
	if (u2:GetAttribute("Potion_" .. p7) or 0) <= 0 then
		return
	end
	if secondsLeft(p7) > 0 then
		p8.Text = "Already active" -- the server takes the potion and starts the time again, nothing is added
		return
	end
	if u4.UsePotion:InvokeServer(p7) then
		p8.Text = "Active"
	end
end

-- the button with the Robux sign
local function onPack(p11)
	u4.BuyPotionPack:FireServer(p11)
end

return { secondsLeft = secondsLeft, onUse = onUse, onPack = onPack, potions = u3.Potions }
