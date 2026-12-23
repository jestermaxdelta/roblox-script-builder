-- the measured pace of the main currency (10_core), and variant B of the adapter (the comment at the end of 05_game) against stand-ins
local T = require("../testlib").toy()
local check, near = T.check, T.near
local CORE = { "10_core.luau" }
local function wait(C, s) C.waitFor(function() return false end, s / 2, s) end -- in a thread of the world: one wait of s on its clock
local function row(C, label) for _, r in C.rows do if r.label == label then return r.fn() end end return nil end

do -- pure: growth
	local w = T.world({ name = "pure", parts = CORE })
	local L = w.Logic
	local s = {}
	for i = 0, 30 do L.addSample(s, i * 5, 10 + i * 0.5, 60) end
	near("rate 6 a minute", L.decadesPerMin(s, 15), 6)
	check("window kept short", s[#s].t - s[1].t <= 65 and s[#s].t - s[1].t >= 55)
	L.addSample(s, 155, 2, 60)
	check("a reset starts over", #s == 1 and L.decadesPerMin(s, 15) == 0)
	L.addSample(s, 160, -math.huge, 60)
	check("zero cash clears", #s == 0 and L.decadesPerMin(s, 15) == 0 and L.paceNow(s, 15, 9.5) == nil)
	L.addSample(s, 200, 5, 60) L.addSample(s, 220, 4.8, 60)
	check("a small spend is not negative", #s == 2 and L.decadesPerMin(s, 15) == 0)
	L.addSample(s, 400, 9, 60)
	check("a pause starts over", #s == 1)
	check("pace texts", L.paceText(0.86) == "x10 every 1m09s" and L.paceText(0) == "not growing" and L.paceText(120) == "x100 per second" and L.paceText(-1) == "falling" and L.paceText(nil) == "measuring the pace", L.paceText(0.86))
	check("earned per second", L.earnedPerSec({ { t = 0, sum = 5 }, { t = 20, sum = 45 } }, 10) == 2 and L.earnedPerSec({ { t = 0, sum = 5 } }, 10) == nil and L.earnedPerSec({}, 10) == nil)
	w.Farm.stop()
end

do -- live values: income without the spending, texts, stop
	local w = T.world({ name = "income", parts = CORE, set = { ["stats/cash"] = 1000 } })
	local C = w.Ctx
	local spend = false
	w.run(function() -- 5 a second, and now and then something is bought
		while true do
			wait(C, 0.2)
			w.set("stats/cash", w.get("stats/cash") + 1)
			if spend and w.now() % 10 < 0.2 then w.set("stats/cash", w.get("stats/cash") - 40) end
		end
	end)
	check("stopped: only the amount", row(C, "Cash") == "1K", row(C, "Cash"))
	w.start() w.step(4)
	check("just started: nobody can tell", C.income() == nil and C.cashRate() == 0 and row(C, "Cash") == "1.02K, measuring the pace", row(C, "Cash"))
	w.step(40)
	near("income", C.income(), 5, 0.3)
	spend = true
	w.step(80)
	near("income: buying is not less income", C.income(), 5, 0.3)
	check("row: an amount a second when it grows slowly", string.find(row(C, "Cash"), "^1%.%d+K, [45]%.?%d* a second$") ~= nil, row(C, "Cash"))
	C.setRunning(false) w.step(30)
	check("old samples say nothing", C.income() == nil and C.cashPace() == nil and C.cashRate() == 0)
	C.setRunning(true) w.step(4)
	w.step(20)
	near("income after a break is not averaged over it", C.income(), 5, 0.5)
	w.Farm.stop()
end

do -- a farm that spends everything every 5 s: the pace is known after 30 s all the same. Only a rebirth starts over
	for _, watched in { true, false } do -- with the game's signals, and by the clock alone
		local w = T.world({ name = "spender", parts = CORE, set = { ["stats/cash"] = 100 } })
		local C, how, rate = w.Ctx, watched and "" or " (no signals)", 20
		if not watched then for _, c in w.player.leaderstats.Cash.Changed.fns do c.Connected = false end end
		w.run(function()
			local n = 0
			while true do
				wait(C, 0.1)
				n += 1
				w.set("stats/cash", w.get("stats/cash") + rate / 10)
				if n % 50 == 0 then w.set("stats/cash", 0) end
			end
		end)
		w.start() w.step(30)
		near("spends all: income after 30 s" .. how, C.income(), 20, 4)
		check("spends all: the row has a number" .. how, string.find(row(C, "Cash"), ", [12]%d%.?%d* a second$") ~= nil, row(C, "Cash"))
		w.step(60)
		near("spends all: and later" .. how, C.income(), 20, 4)
		rate = 1000
		w.set("stats/rebirths", 1) w.set("stats/cash", 0)
		w.step(5.5)
		check("rebirth: starts over" .. how, C.income() == nil and C.cashRate() == 0 and string.find(row(C, "Cash"), "catching up after a reset", 1, true) ~= nil, row(C, "Cash"))
		w.step(15)
		near("rebirth: the new pace, not a mix with the old one" .. how, C.income(), 1000, 200)
		rate = 0
		w.step(70)
		check("nothing comes in" .. how, C.income() == 0 and string.find(row(C, "Cash"), "not growing", 1, true) ~= nil, row(C, "Cash"))
		w.Farm.stop()
	end
end

do -- one purchase with nearly all the money: the climb back is not the growth. "x10 every 26s" stood next to "18h22m to go"
	local w = T.world({ name = "bought", parts = CORE, set = { ["stats/cash"] = 10000 } })
	local C = w.Ctx
	w.run(function() while true do wait(C, 0.5) w.set("stats/cash", w.get("stats/cash") + 10) end end)
	w.start() w.step(70)
	w.set("stats/cash", 20)
	local steep, bad, paced = false, nil, nil
	for i = 1, 55 do
		w.step(1)
		local text = row(C, "Cash")
		steep = steep or C.cashRate() >= 1
		paced = paced or C.cashPace()
		if not string.find(text, ", [12]%d%.?%d* a second$") then bad = i .. "s: " .. text end
	end
	check("a purchase: the balance alone would say x10 a minute", steep)
	check("a purchase: the row shows the income", bad == nil, bad)
	check("a purchase: no growth for the time that is left", paced == nil, paced)
	w.Farm.stop()
end

do -- half a minute of a x5 potion: the panel shows what comes in, the planner gets what stays
	local w = T.world({ name = "potion", parts = CORE, set = { ["stats/cash"] = 10000 } })
	local C = w.Ctx
	local ends = C.srvNow() + 60
	C.boost("potion", 5, ends)
	w.run(function() while true do wait(C, 0.5) w.set("stats/cash", w.get("stats/cash") + (C.srvNow() < ends and 50 or 10)) end end)
	w.start() w.step(40)
	near("potion: what comes in", C.income(), 100, 5)
	near("potion: without it", C.income(true), 20, 1)
	w.step(50)
	check("potion over: the shown one still holds a part of it", C.income() > 30, C.income())
	near("potion over: the plain one never moved", C.income(true), 20, 1)
	w.Farm.stop()
end

do -- growth faster than x10 a minute without a purchase keeps its own words
	local w = T.world({ name = "fast", parts = CORE, set = { ["stats/cash"] = 10 } })
	local C, t0 = w.Ctx, w.now()
	w.run(function() while true do wait(C, 0.5) w.set("stats/cash", 10 ^ (1 + (w.now() - t0) / 30)) end end)
	w.start() w.step(60)
	check("nothing bought: the row shows the growth", string.find(row(C, "Cash"), ", x10 every [23]%ds$") ~= nil, row(C, "Cash"))
	w.Farm.stop()
end

do -- a rebirth with a head start: more money at the first look than the old life had is no growth
	local w = T.world({ name = "head", parts = CORE, set = { ["stats/cash"] = 100 } })
	w.start() w.step(62)
	w.set("stats/rebirths", 1) w.set("stats/cash", 5000)
	w.step(6)
	check("rebirth with a head start", w.Ctx.cashRate() == 0 and w.Ctx.cashPace() == nil and w.Ctx.income() == nil, w.Ctx.cashRate())
	w.Farm.stop()
end

do -- a reset, 20 s of climbing back, then 0.86 decades a minute (a real course from Rarity RNG)
	local w = T.world({ name = "pace", parts = CORE, set = { ["stats/cash"] = 1e200 } })
	local C, L = w.Ctx, w.Logic
	local t0, wiped = w.now(), nil
	w.run(function()
		while true do
			local lg = 200 + (w.now() - t0) / 60 * 0.86
			if wiped then
				local t = w.now() - wiped
				lg = t < 20 and 2 + 200 * t / 20 or 202 + (t - 20) / 60 * 0.86
			end
			w.set("stats/cash", 10 ^ lg)
			wait(C, 0.5)
		end
	end)
	w.start() w.step(70)
	near("steady pace", C.cashPace(), 0.86, 0.05)
	near("rate", C.cashRate(), 0.86, 0.05)
	wiped = w.now()
	w.set("stats/rebirths", 1)
	local wrong, right = nil, nil
	for i = 1, 100 do
		w.step(1)
		local p, text = C.cashPace(), row(C, "Cash")
		if i >= 6 and i < 30 and p == nil and not string.find(text, "catching up after a reset", 1, true) then wrong = i .. "s: " .. text end
		if i >= 6 and p and math.abs(p - 0.86) > 0.1 then wrong = i .. "s: " .. text end
		if not right and i >= 6 and p then right = i end
	end
	check("never a wrong pace after the reset", wrong == nil, wrong)
	check("right again soon after the climb", right ~= nil and right <= 36, right)
	w.set("stats/cash", 0)
	check("an empty purse has a text", L.fmtLg(C.lg("stats/cash")) == "0" and row(C, "Cash") ~= nil)
	w.Farm.stop()
end

-- variant B ------------------------------------------------------------------------------------------------------------------
-- a store like the one of Rarity RNG: node() gives the raw value, node.key the next node, and a key that is not there throws
local function store(raw)
	return setmetatable({}, {
		__call = function() return raw end,
		__index = function(_, k)
			assert(type(raw) == "table" and raw[k] ~= nil, "no key " .. tostring(k))
			return store(raw[k])
		end,
	})
end
-- a big number is { lg = log10 }; "1e400" and plain numbers are taken too, anything else throws
local function lgOf(v)
	if type(v) == "table" then return assert(v.lg, "not a big number") end
	local m, e = string.match(tostring(v), "^([%d%.]+)e(%d+)$")
	return m and math.log10(tonumber(m) :: number) + (tonumber(e) :: number) or math.log10(assert(tonumber(v), "not a number"))
end
local Bignum = {
	toBN = function(v) return { lg = lgOf(v) } end, toNumber = function(v) return type(v) == "number" and v or 10 ^ lgOf(v) end,
	log10 = function(v) return lgOf(v) end, gt = function(a, b) return lgOf(a) > lgOf(b) end, gte = function(a, b) return lgOf(a) >= lgOf(b) end,
}
local SCRIPT = T.script({ "10_core.luau" })
local function swapped() -- the assembled script with variant B in the place of the adapter
	local a = assert(string.find(SCRIPT, 'Ctx.part("05_game", function()\n', 1, true))
	local b = assert(string.find(SCRIPT, "\nend)\n", a, true))
	local section = string.sub(SCRIPT, a, b)
	local code = string.match(section, "%-%-%[==%[ VARIANT B.-\n(do\n.-\nend)\n%]==%]")
	if not code then return nil end
	return string.sub(SCRIPT, 1, a - 1) .. 'Ctx.part("05_game", function()\n' .. code .. string.sub(SCRIPT, b)
end
local source = swapped()
if source then -- a project that threw the comment away has nothing to test here
	local raw = { stats = { cash = { lg = 404 }, rebirth = 3 }, items = { ruby = 500, [7] = "seven" } }
	local sent, broken = {}, false
	local function endpoint(kind, ns) return setmetatable({}, { __index = function(_, name)
		local function go(payload)
			if broken then error("cannot write") end
			table.insert(sent, { ns .. "." .. name, payload })
			return "answer of " .. name
		end
		return { [kind] = go }
	end }) end
	local fakes = {
		Packets = setmetatable({}, { __index = function(_, ns) return { packets = endpoint("send", ns), queries = endpoint("invoke", ns) } end }),
		Bignum = Bignum, Data = { client = store(raw) }, Upgrades = { name = "Upgrades" },
	}
	local build = T.G.build
	T.G.build = function(w) -- the folders of that game, before the script starts
		build(w)
		local packages = w.inst("Folder", "Packages", w.replicated)
		local features = w.inst("Folder", "Features", w.replicated:FindFirstChild("Shared") or w.inst("Folder", "Shared", w.replicated))
		w.inst("ModuleScript", "Packets", packages) w.inst("ModuleScript", "Bignum", packages) w.inst("ModuleScript", "Data", w.replicated)
		w.inst("ModuleScript", "Upgrades", features)
	end
	local w = T.world({ name = "variant", source = source, env = { require = function(m) return fakes[m.Name] or error("no module " .. m.Name) end } })
	T.G.build = build
	w.step(15) -- the module that is gone is waited for
	w.Farm = w.genv.ScriptFarm
	w.Ctx = w.Farm.ctx
	local C = w.Ctx
	check("B: loads without a feature module that is gone", w.Farm.alive and C.Game.Upgrades.name == "Upgrades" and C.stats.missing[1] == "Resets", tostring(C.stats.missing[1]) .. " " .. w.Farm.phase)
	check("B: reads", C.val("stats/rebirth") == 3 and C.val({ "items", "7" }) == "seven" and C.val("stats/nope", 9) == 9 and C.val("a/b/c") == nil)
	near("B: log10", C.lg("stats/cash"), 404)
	check("B: numbers beyond 1e308", C.num("stats/cash") == math.huge and C.num("stats/rebirth") == 3 and C.num({ lg = 3 }) == 1000 and C.lg(0) == -math.huge and C.lg("junk") == -math.huge)
	check("B: gte", C.gte("stats/cash", "1e403") and not C.gte("stats/cash", "1e405") and C.gte({ lg = 5 }, 1e5))
	C.reserve("goal", "stats/cash", function() return "5e403" end)
	check("B: spend", C.canSpend("stats/cash", "4e403") and not C.canSpend("stats/cash", "6e403") and C.canSpend("stats/cash", "1e402") and not C.canSpend("stats/cash", "2e404"))
	check("B: rubies are never spent", not C.canSpend("items/ruby", 1))
	C.setRunning(true)
	check("B: a packet", C.fire("merchants.requestPurchase", { stock = 1 }) == true and sent[1][1] == "merchants.requestPurchase" and sent[1][2].stock == 1)
	check("B: a kind of the main packet", C.fire("main.rebirthReset") == true and sent[2][1] == "clientRemotes.main" and sent[2][2].type == "rebirthReset")
	check("B: a query", C.ask("merchants.stock", {}) == "answer of stock")
	w.step(1)
	check("B: the same packet with premium money is refused", C.fire("merchants.requestPurchase", { stock = 1, rubies = true }) == false and C.fire("main.rebirthReset", { withRobux = true }) == false and C.fire("main.buyProduct") == false and #sent == 3)
	w.step(5)
	check("B: a reset that changes nothing counts as ignored", C.stats.ignored["main.rebirthReset"] == 1)
	broken = true
	C.fire("main.rebirthReset") C.fire("merchants.requestPurchase", {})
	check("B: a library that cannot write stops the farm", w.Farm.running == false and w.Farm.halt ~= nil)
	w.errorsOk = true
	check("B: the row", string.find(row(C, "Cash"), "^1%.00e404") ~= nil, row(C, "Cash"))
	w.Farm.stop()
end
T.done("core")
