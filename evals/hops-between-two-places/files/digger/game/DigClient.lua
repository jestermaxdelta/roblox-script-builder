-- from the dump: scripts/0347_DigClient.lua (decompiled, shortened)
local u3 = require(game.ReplicatedStorage.Shared.Config)
local u7 = game.Players.LocalPlayer

-- the text on the swing button, the server counts the same way
local function rocksPerSwing(p1)
	local v2 = u3.Zones[p1]
	local v4 = u7:GetAttribute("Bulk")
	if v2.Price > 0 then
		return math.min(v4, math.floor(u7:GetAttribute("Cash") / v2.Price)), v2.Price
	end
	return v4, 0
end

-- the load bar in the quarry: starts at 0 on entering, pays LoadCash when it is full, a load that is not full is lost on leaving
local function loadShare(p5)
	return math.clamp((workspace:GetServerTimeNow() - u7:GetAttribute("EnteredAt")) / p5.LoadTime % 1, 0, 1)
end

return { rocksPerSwing = rocksPerSwing, loadShare = loadShare }
