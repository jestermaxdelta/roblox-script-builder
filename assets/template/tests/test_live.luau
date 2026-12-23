-- live/boot_head.luau and live/state_tail.luau: starts once per server and only in this game, records what the player has.
-- Knows nothing of the toy game: it stays as it is in a new project
local T = require("../testlib").toy()
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local check, near = T.check, T.near
local head, tail = fs.readFile(T.ROOT .. "live/boot_head.luau"), fs.readFile(T.ROOT .. "live/state_tail.luau")
local SLUG = T.GAME.slug
head = string.gsub(head, "local BOOT = [^\n]*", ("local BOOT = { slug = %q, places = { [%d] = true } }"):format(SLUG, T.PLACE)) -- as install.sh does it
local BOOTS, STATE = SLUG .. "_boots.txt", SLUG .. "_state.json"

local function world(opts)
	local queue = {}
	local w = T.world({
		source = "local function boot(...)\n" .. head .. (opts.tail or tail) .. "\n" .. (opts.script or "getgenv().ran = (getgenv().ran or 0) + 1") .. "\nend\ngetgenv().boot = boot\n"
			.. (opts.before or "") .. "\nboot(\"autoexec\")",
		place = opts.place, files = opts.files,
		env = { queue_on_teleport = opts.queue ~= false and function(s) table.insert(queue, s) end or false, queueonteleport = false },
	})
	return w, queue
end
local function lines(w)
	return select(2, string.gsub(w.files[BOOTS] or "", "\n", ""))
end
local function state(w)
	return serde.decode("json", w.files[STATE] or "{}")
end

-- start ------------------------------------------------------------------------------------------------------------------
local w, queue = world({})
check("the next server is queued before anything is waited for", #queue == 1 and w.genv.ran == nil)
check("the queue loads the autostart file", queue[1] ~= nil and string.find(queue[1], 'readfile("' .. SLUG .. '_autostart.luau")', 1, true) ~= nil and string.find(queue[1], '"teleport queue"', 1, true) ~= nil)
w.step(5)
check("the script runs", w.genv.ran == 1)
check("one line in the boots file", lines(w) == 1 and string.find(w.files[BOOTS], "started by autoexec, queue yes", 1, true) ~= nil, w.files[BOOTS])
w.run(function() w.genv.boot("teleport queue") end)
w.step(5)
check("autoexec and queue on one server: one start", w.genv.ran == 1 and lines(w) == 1 and #queue == 1)

local other, otherQueue = world({ place = 987654 })
other.step(400)
check("another game: nothing at all", other.genv.ran == nil and #otherQueue == 0 and next(other.files) == nil)

local empty = world({ before = "game._p.JobId = \"\"" })
empty.step(1)
empty.service("Workspace").Parent._p.JobId = "now it has one"
empty.run(function() empty.genv.boot("teleport queue") end)
empty.step(10)
check("JobId still empty at the first start: one start", empty.genv.ran == 1 and lines(empty) == 1)

local plain = world({ queue = false })
plain.step(5)
check("an executor without a teleport queue", plain.genv.ran == 1 and string.find(plain.files[BOOTS], "queue no", 1, true) ~= nil)

local long = world({ files = { [BOOTS] = string.rep("2026-01-01 00:00:00 started by autoexec, queue yes\n", 500) } })
long.step(5)
check("the boots file does not grow for ever", #long.files[BOOTS] < 4200)

-- recorder ---------------------------------------------------------------------------------------------------------------
check("nothing recorded in the first seconds", w.files[STATE] == nil)
local folder = w.inst("Folder", "Bag", w.player)
local coins = w.inst("NumberValue", "Coins", folder, { Value = 1234 })
w.player:SetAttribute("Level", 7)
w.step(45)
local s = state(w)
near("value objects", s["Bag/Coins"], 1234)
near("attributes", s["@Level"], 7)
near("the time of the recording is server time", s._written, w.time(), 20)
coins.Value = math.huge
w.player:SetAttribute("Level", 8)
w.step(300)
check("an endless number is left out, the rest is there", state(w)["Bag/Coins"] == nil and state(w)["@Level"] == 8)
w.genv.ScriptFarmRecorder = {}
w.player:SetAttribute("Level", 9)
w.step(700)
check("a newer recorder ends this one", state(w)["@Level"] == 8)

local own, n = string.gsub(tail, "local READ: [^\n]*", "local READ: (() -> any)? = function() return { gems = 5, big = { 1, 310.0899 }, none = { 0, 0 }, zones = { Desert = true, deep = { v = 2 } } } end")
local r = world({ tail = own })
r.step(50)
s = state(r)
check("the game's own table, nested and with big numbers", n == 1 and s.gems == 5 and s.big == "1.229986e310" and s.none == 0 and s["zones/Desert"] == true and s["zones/deep/v"] == 2, s.big)
local broken = world({ tail = (string.gsub(tail, "local READ: [^\n]*", "local READ: (() -> any)? = function() error(\"module gone\") end")) })
broken.player:SetAttribute("Level", 7)
broken.step(50)
s = state(broken)
check("a broken READ costs only its own part", s["@Level"] == 7 and string.find(tostring(s._error), "module gone", 1, true) ~= nil)

-- the whole autostart file, as install.sh puts it together ------------------------------------------------------------------
local script = T.script()
local full = world({ script = script, files = { [SLUG .. "_settings.json"] = '{"AutoStart":true}' } })
full.step(30)
local farm = full.genv.ScriptFarm
check("the farm starts by itself", farm ~= nil and farm.running == true, full.lastError or full.warnings[1])
check("and writes its status", string.find(full.files[SLUG .. "_status.txt"] or "", ", running for", 1, true) ~= nil)
if farm then farm.stop() end
T.done("live")
