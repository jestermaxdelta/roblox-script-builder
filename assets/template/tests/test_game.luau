-- The real game: parts/05_game, your sections, gamelib.luau and game/ together. Every other delivered test plays the toy game of tests/toy/,
-- so this file and your own tests are the ones that notice a mistake in them. It knows no names, it stays as it is in every project.
local T = require("../testlib")
local G, check = T.G, T.check
local function calls(w) -- what went to the server of the game
	local n, names = 0, {}
	for _, s in w.log do if s.name ~= "HttpGet" then n += 1 names[s.name] = true end end
	local list = {}
	for name in names do table.insert(list, name) end
	return n, table.concat(list, ", ")
end
local function numbers(w) -- every number of the server state by its path
	local out = {}
	for path in G.paths do
		local v = w.get(path)
		if type(v) == "number" then out[path] = v end
	end
	return out
end

-- the adapter reads what the bench holds, each path by itself: two swapped names are found too
local w = T.world({})
local value = 3
for path in numbers(w) do
	value += 1
	w.set(path, value)
	check("05_game reads " .. path, w.Ctx.num(path) == value, ("%s, the server has %d"):format(tostring(w.Ctx.val(path)), value))
end
check("gamelib.luau has paths with numbers", value > 3)
for _, path in w.Ctx.REPORT and w.Ctx.REPORT.record or {} do
	check("the bench knows " .. w.Ctx.key(path) .. " of Ctx.REPORT.record", G.paths[w.Ctx.key(path)] ~= nil)
end
check("nothing is missing for the script", #w.Ctx.stats.missing == 0, table.concat(w.Ctx.stats.missing, ", "))
for _, name in G.NEVER do -- the purchases
	check(name .. " is refused", w.Ctx.fire(name) == false and w.Ctx.ask(name) == nil and #w.sent(name) == 0)
end

-- a quarter of an hour from the start of a new account, answered by the rules in gamelib.luau
w = T.world({ server = true })
w.step(10)
check("nothing is sent before START", calls(w) == 0, select(2, calls(w)))
local before = numbers(w)
w.start()
w.step(900)
local grew = {}
for path, v in numbers(w) do if v > before[path] then table.insert(grew, path) end end
check("the farm sends something", calls(w) > 0)
check("and it gets on", #grew > 0, "no number of the state is higher after 15 minutes, sent: " .. select(2, calls(w)))
check("nothing was refused by the ALLOW list", next(w.Ctx.stats.refused) == nil, next(w.Ctx.stats.refused))
w.Ctx.setRunning(false)
w.step(5)
w.clear()
w.step(60)
check("nothing is sent after STOP", calls(w) == 0, select(2, calls(w)))

-- nobody answers for five minutes: T.done fails on every error in a job
w = T.world({})
w.start()
w.step(300)
check("a dead server: it goes on trying, not faster than 25 calls a second", calls(w) > 0 and calls(w) < 7500, calls(w))
T.done("game")
