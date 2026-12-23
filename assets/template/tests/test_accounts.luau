-- The two accounts every farm has to survive: one that has everything and one that has nothing. Example with the toy game. For your game copy
-- this file under another name, take .toy() away and put in your paths and numbers: the finished account from the caps in the config
-- and the best player of the leaderboard, the empty one from the default data of the game
local T = require("../testlib").toy()
local check = T.check
local function rows(name, w) -- the live lines of the panel: a price of nil or a division by an income of 0 shows up here first
	for _, r in w.Ctx.rows do
		local ok, text = pcall(r.fn)
		text = " " .. tostring(text) .. " "
		check(("%s, row %s"):format(name, r.label), ok and not (string.find(text, "%f[%a]nan%f[%A]") or string.find(text, "%f[%a]inf%f[%A]") or string.find(text, "%f[%a]nil%f[%A]")), text)
	end
end

-- everything bought, the next reset out of reach. Faults seen here: a reset that gives nothing fires in a loop, the farm asks for the
-- 51st level again and again, the goal line is empty and the panel looks broken
local FULL = { ["upgrades/Speed"] = 50, ["upgrades/Value"] = 50, ["stats/rebirths"] = 12, ["stats/cash"] = 4e6 }
for _, resets in { true, false } do
	local name = resets and "finished" or "finished, resets off"
	local w = T.world({ server = true, set = FULL })
	w.Ctx.set("AutoRebirth", resets)
	w.start()
	w.step(1200)
	local goal = w.Ctx.goal()
	check(name .. ": a goal that is left, or it says that everything is done", if resets then string.find(goal, "Rebirth 13: ", 1, true) ~= nil else goal == "everything done", goal)
	check(name .. ": no reset fires", #w.sent("Rebirth") == 0 and w.get("stats/rebirths") == 12, #w.sent("Rebirth"))
	check(name .. ": nothing is bought or asked for", #w.sent("BuyUpgrade") == 0 and w.get("upgrades/Speed") == 50, #w.sent("BuyUpgrade"))
	check(name .. ": it goes on earning", w.get("stats/cash") > 4e6)
	check(name .. ": one trip for the daily reward, not one a minute", #w.sent("ClaimDaily") == 1, #w.sent("ClaimDaily"))
	check(name .. ": it says what it does", string.find(w.Farm.phase, "clicking", 1, true) ~= nil, w.Farm.phase)
	rows(name, w)
end

-- nothing at all. A new account often has no value for what it never used, so reading gives nil and not 0
local w = T.world({ server = true })
for _, name in { "Upgrade_Speed", "Upgrade_Value", "DailyAt" } do w.player:SetAttribute(name, nil) end
rows("empty, before START", w)
w.start()
w.step(30)
check("empty: the first upgrade within 30 s", w.get("upgrades/Speed") + w.get("upgrades/Value") >= 1, w.get("stats/cash"))
check("empty: a goal with an amount", string.find(w.Ctx.goal(), "Rebirth 1: ", 1, true) ~= nil and string.find(w.Ctx.goal(), "of 100K", 1, true) ~= nil, w.Ctx.goal())
rows("empty", w)
w.step(900)
check("empty: the first reset within 15 minutes", w.get("stats/rebirths") == 1, w.Ctx.goal())
T.done("accounts")
