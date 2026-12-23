--[[ Plays the assembled, unchanged script against the fake server (server.luau). Run from the project folder:
	lune run sim/run_sim.luau [hours] [speed] [state.json]
	hours  virtual hours (default 2). speed = income factor (default 1 = real; a high one only to see the late game, never for times)
	state.json  start state: { "stats/cash": 1.5e6, "upgrades/Speed": 12, "_written": 1798000000, ... } = what SAVE and the live recorder write
	Environment:
	SEED=n      luck of the server and of the script. Same seed, script and state = same run
	SCRIPT=path plays this assembled file (compare versions). Default: builds it from parts/, without the panel
	UI=1        with every part. PARTS="10_core.luau,20_farm.luau" = only these
	TRACE=s     a state line every s virtual seconds (default 600). LOG=1 the script's own log lines too. QUIET=1 only the summary
	SET="AutoDaily=false,RebirthHours=3" options of the panel by their key, to compare two values of one option. A wrong key or type ends the run
	UNTIL="Rebirth 3" stop at this milestone. STUCK=min minutes without any progress that count as standing still (default 10)
	SAVE=path   writes the state at the end as a start state. EXPLAIN=click = what makes up this boost at the end (EXPLAIN=1: all)
	TOY=1       plays the toy game of tests/toy/ instead of yours: test_sim checks this file with it
	The last line "RESULT {...}" is for scripts that compare runs. This file knows nothing about the game: srv.text(), srv.save() and the events come from server.luau. ]]
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local T = require("../testlib")
local env = process.env
local function on(name)
	return (env[name] or "") ~= "" and env[name] ~= "0"
end
local S = if on("TOY") then require("../tests/toy/sim/server") else require("./server")
if on("TOY") then
	T.toy()
end
local hours, speed = tonumber(process.args[1]) or 2, tonumber(process.args[2]) or 1
local seed, trace, stuckAfter = tonumber(env.SEED or "") or 1, tonumber(env.TRACE or "") or 600, (tonumber(env.STUCK or "") or 10) * 60

local function clock(s)
	return ("%d:%02d:%02d"):format(s // 3600, s % 3600 // 60, s % 60)
end
local function sorted(t, by)
	local o = {}
	for k, v in t do
		table.insert(o, { k = k, v = v })
	end
	table.sort(o, by or function(a, b)
		return a.v > b.v
	end)
	return o
end

local set, written, unknown = {}, nil, {}
if process.args[3] then
	set, written, unknown = S.start(serde.decode("json", fs.readFile(process.args[3])))
	if #unknown > 0 then
		print(("NOTE %d values of the state file are not used: %s"):format(#unknown, string.sub(table.concat(unknown, ", "), 1, 300)))
	end
end

local parts = nil
if on("PARTS") then
	parts = string.split(env.PARTS, ",")
elseif not on("UI") and not on("SCRIPT") then
	parts = T.parts(90) -- panel, report and extras redraw all the time, a third of the real time in Rarity RNG, and they play nothing
end
local real = os.clock()
local w = T.world({ name = "runsim", seed = seed, parts = parts, set = set, script = on("SCRIPT") and env.SCRIPT or nil })
if written then
	w.base += written - w.time() -- timers are server times: with another clock merchants and research waited for hours that never came
end
local Ctx, srv = w.Ctx, nil
assert(Ctx, "the script did not start: " .. tostring(w.lastError))
local chosen = {} -- SET: the text "false" counts as on in Luau, so every value gets its real type and is printed, a run with the wrong setting looks like any other
for key, text in string.gmatch(env.SET or "", "%s*([%w_]+)%s*=%s*([^,]*)") do
	local v: any = string.match(text, "^(.-)%s*$")
	if v == "true" or v == "false" then
		v = v == "true"
	elseif type(Ctx.CFG[key]) ~= "string" then
		v = tonumber(v) or v
	end
	if not Ctx.set(key, v) then
		error(("SET: %s"):format(Ctx.CFG[key] == nil and "no option " .. key .. " in these parts" or ("%s takes a %s, not %q"):format(key, type(Ctx.CFG[key]), tostring(v))), 0)
	end
	chosen[key] = v
	print(("setting  %s = %s"):format(key, tostring(v)))
end
if on("SET") and next(chosen) == nil then
	error("SET: write it as SET=" .. '"Key=value,Key=value"', 0)
end
local function job()
	return tostring(w.Farm and w.Farm.job or "-")
end
local function goal()
	if type(Ctx.goal) == "function" then
		local ok, v = pcall(Ctx.goal)
		return ok and tostring(v) or "goal error: " .. tostring(v)
	end
	return "-"
end
local function line(text)
	if not on("QUIET") then
		print(("%s  %-28s %-46s %s"):format(clock(w.now() - srv.started), text, srv.text(), goal()))
	end
end
local reached = {} -- first time of every milestone, for RESULT
srv = S.attach(w, { speed = speed, seed = seed, onEvent = function(text)
	if not reached[text] then
		reached[text] = math.floor(w.now() - srv.started)
	end
	line(text)
end })
local log, errors = Ctx.log, {} -- counted here: the script keeps only its last lines
function Ctx.log(...)
	log(...)
	local text = string.gsub(tostring(Ctx.LOG[#Ctx.LOG]), "^%d+:%d+:%d+ ", "")
	if on("LOG") then
		print("    log " .. clock(w.now() - srv.started) .. " " .. text)
	end
	text = string.gsub(text, " %(%d+ times%)$", "")
	if string.find(string.lower(text), "error") or string.find(text, "failed") then
		errors[text] = (errors[text] or 0) + 1
	end
end

w.start()
local stop, stuck, lastStuck, nextTrace, jobs = hours * 3600, {}, -math.huge, trace, {}
while w.now() - srv.started < stop do
	w.step(1)
	w.clear() -- the packet record would grow for the whole run
	local t = w.now() - srv.started
	jobs[job()] = (jobs[job()] or 0) + 1
	if t >= nextTrace then
		nextTrace += trace
		line("... at " .. srv.place .. ", job " .. job())
	end
	if srv.idle() >= stuckAfter and w.now() - lastStuck >= stuckAfter then
		lastStuck = w.now()
		table.insert(stuck, ("%s nothing gained for %d min: %s | at %s | job %s | goal %s"):format(clock(t), srv.idle() // 60, srv.text(), srv.place, job(), goal()))
		print("STUCK " .. stuck[#stuck])
	end
	if on("UNTIL") and reached[env.UNTIL] then
		break
	end
end

local ran = w.now() - srv.started
print(("\n== %s virtual in %.1f s real (speed x%g, seed %d) =="):format(clock(ran), os.clock() - real, speed, seed))
print("end      " .. srv.text() .. " | goal " .. goal())
for title, t in { place = srv.spots, job = jobs } do
	print("-- time per " .. title)
	for _, x in sorted(t) do
		if x.v / ran >= 0.002 then
			print(("%6.1f%%  %s"):format(100 * x.v / ran, x.k))
		end
	end
end
print("-- packets per minute")
for _, x in sorted(srv.packets) do
	print(("%8.2f  %-20s %d"):format(x.v / ran * 60, x.k, x.v))
end
local function show(title, t)
	local list = sorted(t, function(a, b)
		return a.v.count > b.v.count
	end)
	print(("-- %s: %d kinds"):format(title, #list))
	for _, x in list do
		print(("%6dx %s  [%s .. %s]  %s"):format(x.v.count, x.k, clock(x.v.first), clock(x.v.last), x.v.example))
	end
	return #list
end
local bad = show("VIOLATIONS (not allowed when sent)", srv.violations)
show("late (state changed before the server handled it)", srv.late)
show("notes (allowed but useless)", srv.notes)
if srv.dailyOpen then
	print(("-- the daily reward lay ready for %s"):format(clock(srv.dailyOpen)))
end
print(("-- script: %d errors, refused %s, ignored by the server %s, task error %s"):format(Ctx.stats.errors, serde.encode("json", Ctx.stats.refused), serde.encode("json", Ctx.stats.ignored), tostring(w.lastError)))
for _, x in sorted(errors) do
	print(("%6dx %s"):format(x.v, x.k))
end
print("-- stuck: " .. #stuck)
for _, s in stuck do
	print("   " .. s)
end
if on("EXPLAIN") then
	for name, v in srv.boosts do
		if env.EXPLAIN == "1" or env.EXPLAIN == name then
			print(("-- boost %s = %.4g, and what it would lose without each source"):format(name, v))
			for _, x in sorted(srv.explain(name)) do
				print(("   x%-8.4g %s"):format(x.v, x.k))
			end
		end
	end
end
print("-- guesses in this server, to be answered live: " .. table.concat(S.GUESSES, "; "))
if on("SAVE") then
	fs.writeFile(env.SAVE, serde.encode("json", srv.save()))
end
print("RESULT " .. serde.encode("json", { seed = seed, set = env.SET, hours = ran / 3600, errors = Ctx.stats.errors, stuck = #stuck, violations = bad, reached = reached, final = srv.save() }))
