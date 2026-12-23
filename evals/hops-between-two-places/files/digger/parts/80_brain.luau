-- Where to stand. Quarry earns cash, CrystalCave turns cash into crystals for the next rebirth.
--<<PURE
-- s = { cash, crystals, want = crystals the next rebirth needs, price = Config.Zones.CrystalCave.Price }
function Logic.pickSpot(s)
	if s.crystals < s.want and s.cash >= s.price then
		return "CrystalCave"
	end
	return "Quarry"
end
--PURE>>

do
	local current = nil
	Ctx.job("stand", 900, function()
		local Config = Ctx.Game.Config
		local spot = Logic.pickSpot({
			cash = Ctx.num({ "stats", "cash" }),
			crystals = Ctx.num({ "stats", "crystals" }),
			want = Config.Rebirth.Crystals,
			price = Config.Zones.CrystalCave.Price,
		})
		if spot ~= current then
			current = spot
			Ctx.stats.moves += 1
			Ctx.log("stand at " .. spot .. (spot == "Quarry" and " (for cash)" or " (for crystals)"))
			Ctx.goZone(spot) -- the game's own teleport, 1.5 s
		end
		Farm.phase = "standing at " .. spot
		return true
	end)
end
