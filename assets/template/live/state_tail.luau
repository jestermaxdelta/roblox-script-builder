
-- Recorder (reads only): the account's own data as a flat table in <slug>_state.json, first after 40 s, then every 5 minutes.
-- It is the start state for the simulator and the proof for "what did the account really have at 14:15".
-- Part of the autostart file only, not of the script a player gets. 90_report writes the same file with the names of Ctx.val: when that part
-- runs it takes the token over and this recorder ends. This one still works when the script itself cannot start.
task.spawn(function()
	-- Most games keep the player's data in a client module. Return that table here: function() return require(ReplicatedStorage.Data).client() end
	-- nil = only leaderstats, value objects and attributes of the player are recorded
	local READ: (() -> any)? = nil
	if not writefile then
		return
	end
	local mine = {} -- an own token, not the JobId: that can still be empty when this runs (seen live: nothing was recorded for an hour)
	bootEnv.ScriptFarmRecorder = mine
	local me = game:GetService("Players").LocalPlayer
	local flat: any
	local function put(path, v)
		local kind = type(v)
		if kind == "number" then
			if v == v and math.abs(v) ~= math.huge then -- JSON has no inf and no nan, one of them loses the whole file
				flat[path] = v
			end
		elseif kind == "string" or kind == "boolean" then
			flat[path] = v
		end
	end
	local function walk(t, path, deep, seen)
		if deep > 8 or seen[t] then
			return
		end
		seen[t] = true
		for k, v in t do
			local p = path == "" and tostring(k) or path .. "/" .. tostring(k)
			if type(v) ~= "table" then
				put(p, v)
				continue
			end
			local sign, lg = rawget(v, 1), rawget(v, 2)
			if (sign == 1 or sign == 0 or sign == -1) and type(lg) == "number" and rawget(v, 3) == nil then -- a common big number: { sign, log10 }
				local e = math.floor(lg)
				flat[p] = sign == 0 and 0 or ("%s%.6fe%d"):format(sign < 0 and "-" or "", 10 ^ (lg - e), e)
			else
				walk(v, p, deep + 1, seen)
			end
		end
	end
	local function attributes(x, path)
		for name, v in x:GetAttributes() do
			put(path .. "@" .. name, v)
		end
	end
	local function record()
		flat = {}
		attributes(me, "")
		for _, x in me:GetDescendants() do
			-- PlayerGui and the tools hold thousands of objects and no data
			if x:IsA("ValueBase") and not x:FindFirstAncestorOfClass("PlayerGui") and not x:FindFirstAncestorOfClass("Backpack") then
				local path, up = x.Name, x.Parent
				while up and up ~= me do
					path, up = up.Name .. "/" .. path, up.Parent
				end
				put(path, x.Value)
				attributes(x, path)
			end
		end
		if READ then
			local ok, data = pcall(READ)
			if ok and type(data) == "table" then
				walk(data, "", 0, {})
			else
				flat._error = tostring(data)
			end
		end
		flat._written = math.floor(workspace:GetServerTimeNow()) -- every timer in the data counts in server time
		writefile(BOOT.slug .. "_state.json", game:GetService("HttpService"):JSONEncode(flat))
	end
	task.wait(40)
	while bootEnv.ScriptFarmRecorder == mine do
		pcall(record)
		task.wait(300)
	end
end)
