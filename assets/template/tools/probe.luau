--[[
	Probe: which executor functions are there, and do they work? A person executes it once inside the game and then reads
	<slug>_probe.txt in the executor's workspace folder.

	It writes that one file, sends nothing to the game or the web, and puts everything it makes away again. Functions with an effect
	outside this script (clipboard, FPS limit, teleport queue, prompts, web) are only looked up, never called.
	The file is written before every check: if the client hangs or closes, the last line names the check that did it.
	A check that waits for ever is given up after LIMIT seconds. One that blocks the whole client cannot be given up.
]]
local SLUG = "toy" -- the same as GAME.slug
local LIMIT = 4 -- seconds for one check
local FILE = SLUG .. "_probe.txt" -- plain ASCII only: other letters in a path once closed the client

local genv: any = (getgenv and getgenv()) or _G
-- direct names first, then the executor's shared table. nil = this executor does not have it
local direct: any = {
	getgenv = getgenv, gethui = gethui, loadstring = loadstring, writefile = writefile, readfile = readfile, isfile = isfile,
	appendfile = appendfile, isfolder = isfolder, makefolder = makefolder, listfiles = listfiles, delfile = delfile,
	setthreadidentity = setthreadidentity, setidentity = setidentity, queue_on_teleport = queue_on_teleport, queueonteleport = queueonteleport,
	request = request, http_request = http_request, setclipboard = setclipboard, toclipboard = toclipboard,
	setfpscap = setfpscap, getfpscap = getfpscap, fireproximityprompt = fireproximityprompt, firetouchinterest = firetouchinterest,
	firesignal = firesignal, getconnections = getconnections, getgc = getgc, decompile = decompile, getscriptbytecode = getscriptbytecode,
	getproperties = getproperties, gethiddenproperty = gethiddenproperty, sethiddenproperty = sethiddenproperty,
}
local function tool(...): any
	for _, name in { ... } do
		local f = direct[name]
		if f == nil then
			pcall(function()
				f = genv[name]
			end)
		end
		if type(f) == "function" then
			return f, name
		end
	end
	return nil
end
local function rights() -- calls into game code can take this thread's right to make windows away
	local set = tool("setthreadidentity", "setidentity")
	if set then
		pcall(set, 8)
	end
end

local lines: { string } = {}
local write = tool("writefile")
local function save(running: string?)
	if write then
		pcall(write, FILE, table.concat(lines, "\n") .. (running and "\nrunning  " .. running or "") .. "\n")
	end
end
local count: any = { works = 0, exists = 0, missing = 0, failed = 0, timeout = 0 }
local function note(result, name, text)
	count[result] += 1
	table.insert(lines, ("%-8s %-22s %s"):format(result, name, text or ""))
end

-- names: one function under any of its names. fallback: what the script does without it.
-- fn(f) returns a text when it worked and throws when it did not; no fn = only looked up
local function check(names: { string }, fallback: string, fn: any)
	local f, name = tool(table.unpack(names))
	if not f then
		return note("missing", names[1], "without it: " .. fallback)
	elseif not fn then
		return note("exists", name, "not called. Without it: " .. fallback)
	end
	save(name)
	local done, ok, text = false, false, nil :: any
	local t0 = os.clock()
	local thread = task.spawn(function()
		ok, text = pcall(fn, f)
		done = true
	end)
	while not done and os.clock() - t0 < LIMIT do
		task.wait(0.05)
	end
	if not done then
		pcall(task.cancel, thread)
		return note("timeout", name, ("no answer in %d s. Without it: %s"):format(LIMIT, fallback))
	end
	return note(ok and "works" or "failed", name, tostring(text) .. (ok and "" or ". Without it: " .. fallback))
end
local function ms(fn): number
	local t0 = os.clock()
	fn()
	return (os.clock() - t0) * 1000
end

-- the game first: the same waiting as at an autostart
local t0 = os.clock()
while not game:IsLoaded() and os.clock() - t0 < 30 do
	task.wait(0.5)
end
local LocalPlayer = game:GetService("Players").LocalPlayer
table.insert(lines, ("%s probe, %s, place %s, loaded %s, player there %s, server id %s"):format(SLUG, os.date("%Y-%m-%d %H:%M:%S"),
	tostring(game.PlaceId), tostring(game:IsLoaded()), tostring(LocalPlayer ~= nil), game.JobId == "" and "EMPTY" or "known"))
table.insert(lines, "")

-- shared table and loading ----------------------------------------------------------------------
check({ "getgenv" }, "_G, a second start may then not find the first copy", function(f)
	local env = f()
	env.ScriptFarmProbe = 1
	local same = f().ScriptFarmProbe == 1
	env.ScriptFarmProbe = nil
	assert(same, "it gives a new table on every call")
	return env.writefile and "one table, holds the executor's functions" or "one table"
end)
check({ "loadstring" }, "no start from a file", function(f)
	assert(assert(f("return ... + 1"))(1) == 2, "wrong result")
	return "a chunk runs and gets its arguments"
end)

-- files: everything is tried on the probe's own file ----------------------------------------------
check({ "writefile" }, "settings, status and report are off", function(f)
	return ("%.2f ms for this file"):format(ms(function()
		f(FILE, table.concat(lines, "\n"))
	end))
end)
check({ "readfile" }, "saved settings are not read", function(f)
	assert(#f(FILE) > 0, "the file came back empty")
	return "reads back"
end)
check({ "isfile" }, "reading goes through pcall", function(f)
	assert(f(FILE) == true, "says no to a file that is there")
	assert(not f(SLUG .. "_no_such_file.txt"), "says yes to a file that is not there")
	return "right for a file that is there and one that is not"
end)
check({ "appendfile" }, "keep the lines in a table and write the whole file", function(f)
	local read = assert(tool("readfile"), "no readfile to look at the result")
	f(FILE, "\nappended")
	assert(string.sub(read(FILE), -8) == "appended", "nothing was added")
	return "adds to a file that is there"
end)
check({ "isfolder" }, "no subfolders", function(f)
	assert(not f(SLUG .. "_no_such_folder"), "says yes to a folder that is not there")
	return "says no to a folder that is not there"
end)
check({ "makefolder" }, "no subfolders")
check({ "listfiles" }, "remember the file names yourself")
check({ "delfile" }, "write an empty file instead")

-- rights and windows ------------------------------------------------------------------------------
local function window(parent)
	rights()
	local x = Instance.new("Folder")
	x.Name = "ScriptFarmProbe"
	x.Parent = parent
	local held = x.Parent == parent
	x:Destroy()
	assert(held, "it does not take a child")
	return "takes a child"
end
check({ "setthreadidentity", "setidentity" }, "a page that lost its rights is drawn again later", function(f)
	f(8)
	Instance.new("Folder"):Destroy()
	return "8 is accepted, making an instance works after it"
end)
check({ "gethui" }, "CoreGui, then PlayerGui", function(f)
	return window(f())
end)
direct.CoreGui = function() -- not a function of the executor, only checked in the same way
	return game:GetService("CoreGui")
end
check({ "CoreGui" }, "PlayerGui", function(f)
	return window(f())
end)

-- input: the same F15 tap as the anti AFK ----------------------------------------------------------
direct.VirtualInputManager = function()
	return game:GetService("VirtualInputManager")
end
check({ "VirtualInputManager" }, "a right click through VirtualUser", function(f)
	local input, seen = f(), false
	local c = game:GetService("UserInputService").InputBegan:Connect(function(i)
		seen = seen or i.KeyCode == Enum.KeyCode.F15
	end)
	local ok, err = pcall(function()
		input:SendKeyEvent(true, Enum.KeyCode.F15, false, game)
		task.wait(0.06)
		input:SendKeyEvent(false, Enum.KeyCode.F15, false, game)
		task.wait(0.5)
	end)
	c:Disconnect()
	assert(ok, err)
	assert(seen, "sent, but no InputBegan came")
	return "the F15 tap arrives in InputBegan"
end)

-- signals, prompts, touch ---------------------------------------------------------------------------
check({ "firesignal" }, "getconnections and :Fire() on each", function(f)
	local e, got = Instance.new("BindableEvent"), nil
	e.Event:Connect(function(v)
		got = v
	end)
	f(e.Event, 7)
	task.wait(0.1)
	e:Destroy()
	assert(got == 7, "the listener was not called")
	return "calls a listener of an own signal"
end)
check({ "getconnections" }, "call the game module's own function", function(f)
	return ("%d listeners on LocalPlayer.Idled"):format(#f((LocalPlayer :: any).Idled))
end)
check({ "fireproximityprompt" }, "the game module's own handler, else leave prompts to the player")
check({ "firetouchinterest" }, "stand in the part, that is what we do anyway")

-- the rest --------------------------------------------------------------------------------------------
check({ "queue_on_teleport", "queueonteleport" }, "autoexec starts it again, or the player does")
check({ "request", "http_request" }, "game:HttpGet for reading, no Discord messages")
check({ "setclipboard", "toclipboard" }, "write the text to a file")
check({ "getfpscap" }, "UserGameSettings.FramerateCap", function(f)
	return "now " .. tostring(f())
end)
check({ "setfpscap" }, "leave the FPS options out of the panel")
check({ "gethiddenproperty" }, "leave the grass alone", function(f)
	return "Terrain.Decoration = " .. tostring((f(workspace:FindFirstChildOfClass("Terrain"), "Decoration")))
end)
check({ "sethiddenproperty" }, "leave the grass alone")
check({ "getproperties" }, "the dumper reads its own list of properties", function(f)
	return ("%d properties of Workspace"):format(#f(workspace))
end)
check({ "getgc" }, "find the module by its path")
local module = game:GetService("ReplicatedStorage"):FindFirstChildWhichIsA("ModuleScript", true)
check({ "decompile" }, "the dumper keeps the bytecode", function(f)
	local text: any
	local took = ms(function()
		text = f(assert(module, "no ModuleScript in ReplicatedStorage"))
	end)
	return ("%d letters in %.0f ms%s"):format(#text, took, string.find(text, "^%-%- Empty bytecode") and ", EMPTY bytecode" or "")
end)
check({ "getscriptbytecode" }, "nothing, only the dumper asks for it", function(f)
	return ("%d bytes"):format(#f(assert(module, "no ModuleScript in ReplicatedStorage")))
end)

table.insert(lines, "")
table.insert(lines, ("done: %d work, %d only looked up, %d missing, %d failed, %d without an answer"):format(count.works, count.exists, count.missing,
	count.failed, count.timeout))
save()
print("[probe] " .. lines[#lines] .. (write and ", see " .. FILE or ""))
if not write then -- no file possible: the console is all there is
	print(table.concat(lines, "\n"))
end
