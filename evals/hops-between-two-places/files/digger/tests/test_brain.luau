-- lune run tests/test_brain.luau   (from the project folder)
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local src = fs.readFile("parts/80_brain.luau")
local pure = string.match(src, "%-%-<<PURE\n(.-)%-%-PURE>>")
local Logic = luau.load("local Logic = {}\n" .. pure .. "\nreturn Logic")()

local n, bad = 0, 0
local function check(ok, what)
	n += 1
	if not ok then
		bad += 1
		print("FAIL " .. what)
	end
end

check(Logic.pickSpot({ cash = 0, crystals = 0, want = 3000, price = 50000 }) == "Quarry", "no cash: earn first")
check(Logic.pickSpot({ cash = 1e12, crystals = 0, want = 3000, price = 50000 }) == "CrystalCave", "rich: get the crystals")
check(Logic.pickSpot({ cash = 1e12, crystals = 3000, want = 3000, price = 50000 }) == "Quarry", "crystals done: back to cash")

print(string.format("%d passed, %d failed", n - bad, bad))
