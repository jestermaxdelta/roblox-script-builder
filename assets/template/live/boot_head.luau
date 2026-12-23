-- Starts the farm by itself in this game only, also after the game moved the player to another server.
-- To switch that off, delete the file "... start.luau" in the executor's autoexec folder.
local BOOT = { slug = "toy", places = { [1] = true } } -- install.sh writes this line from project.json and the GAME table
local bootEnv: any = (getgenv and getgenv()) or _G
do
	local how = ... or "by hand" -- must be read here: inside a function "..." is something else
	if not BOOT.places[game.PlaceId] then -- autoexec runs in EVERY game
		return
	end
	-- autoexec and the teleport queue may both fire: once per server is enough.
	-- The JobId alone is not safe, it can still be empty this early (seen live), so the game object counts too
	local last = bootEnv.ScriptFarmBoot
	if type(last) == "table" and last.slug == BOOT.slug and (last.game == game or (game.JobId ~= "" and last.job == game.JobId)) then
		return
	end
	bootEnv.ScriptFarmBoot = { slug = BOOT.slug, game = game, job = game.JobId }
	local queueNext = queue_on_teleport or queueonteleport
	if queueNext then -- before the waiting below: the game can move the player while it still loads
		pcall(queueNext, ('pcall(function() assert(loadstring(readfile("%s_autostart.luau")))("teleport queue") end)'):format(BOOT.slug))
	end
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	repeat
		task.wait(0.5)
	until game:GetService("Players").LocalPlayer
	task.wait(3)
	pcall(function() -- one line per start: the only proof from outside that a restart worked
		local file = BOOT.slug .. "_boots.txt"
		local old = isfile(file) and readfile(file) or ""
		writefile(file, old:sub(-4000) .. ("%s started by %s, queue %s\n"):format(os.date("%Y-%m-%d %H:%M:%S"), tostring(how), queueNext and "yes" or "no"))
	end)
end
