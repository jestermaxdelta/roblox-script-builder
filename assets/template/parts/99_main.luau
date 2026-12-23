do
	if not Farm.alive then
		Farm.stop() -- started again while this copy was loading, or the game changed: take down what was built so far
		return
	end
	local function step()
		if not Ctx.character() then
			Farm.phase = "waiting for the character"
			return
		end
		for _, j in Ctx.jobs do
			if not Farm.running then -- stopped during the job before this one
				return
			end
			local ok, did = Ctx.try(j.name, j.fn)
			if ok and did then
				Farm.job = j.name
				return
			end
		end
		Farm.job = "idle"
		Farm.phase = "nothing to do"
	end

	-- "Wait while I move": the farm lets go of the character until 10 s after the player's last own step
	Ctx.option({ tab = "Farming", section = "General", kind = "toggle", key = "WaitWhileMoving", default = false, title = "Wait while I move",
		hint = "Goes on 10 seconds after your own last step", order = 4 })
	local HANDS = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right }
	local handsAt = -math.huge
	local function handsLeft(): number? -- seconds until the farm goes on, nil = it does not wait
		local left = CFG.WaitWhileMoving and 10 - (os.clock() - handsAt) or 0
		return left > 0 and left or nil
	end
	local function handsOn()
		if not CFG.WaitWhileMoving then
			handsAt = -math.huge
			return false
		end
		pcall(function()
			local _, _, hum = Ctx.character()
			local moving = false
			if Ctx.moveMode() == "Teleport" then -- also a thumbstick or a touch screen
				moving = hum ~= nil and hum.MoveDirection.Magnitude > 0.1
			elseif not UserInputService:GetFocusedTextBox() then -- on foot the farm's own steps look the same there, so only the keys tell
				for _, key in HANDS do
					moving = moving or UserInputService:IsKeyDown(key)
				end
			end
			if moving then
				handsAt = os.clock()
			end
		end)
		return handsLeft() ~= nil
	end

	local settle -- below: while the farm stands still, the phase says why
	local stepAt = os.clock() -- when the last round of jobs came back
	task.spawn(function()
		while Farm.alive do
			if Farm.running and handsOn() then
				Farm.job, Farm.phase = "-", "waiting while you move, goes on in " .. Logic.clock(math.ceil(handsLeft() or 0))
				stepAt = os.clock()
				task.wait(0.1)
			elseif Farm.running then
				Ctx.busy = true
				step()
				Ctx.busy = false
				stepAt = os.clock()
				if not Farm.running then
					Farm.job = "-"
					settle()
				end
				task.wait(0.1)
			else
				stepAt = os.clock()
				task.wait(0.25)
			end
		end
	end)

	-- pause: the farm stops and goes on by itself. The end is a clock time in the settings, so it also holds after a move to another server
	Ctx.setting("PausedUntil", 0) -- os.time, 0 = no pause
	Ctx.option({ tab = "Farming", section = "Pause", kind = "slider", key = "PauseMinutes", default = 15, min = 5, max = 120, step = 5, unit = "min", title = "Pause length", order = 1 })
	local function pauseLeft()
		local left = (tonumber(CFG.PausedUntil) or 0) - os.time()
		return left > 0 and left <= 7260 and left or nil -- more than the longest pause: the clock was changed
	end
	local function paused()
		return not Farm.running and pauseLeft() ~= nil
	end
	local function pauseTo(at)
		if CFG.PausedUntil ~= at then
			CFG.PausedUntil = at
			Ctx.saveSettings()
		end
	end
	function settle() -- a job that was on its way at the stop may have written over the reason
		if Farm.running then
			return
		end
		local left, phase = pauseLeft(), tostring(Farm.phase)
		if left then
			Farm.phase = "paused, goes on in " .. Logic.clock(left)
		elseif Farm.halt then
			Farm.phase = Farm.halt
		elseif phase ~= "idle" and not string.find(phase, "^stopped") and not string.find(phase, "^on a break") then -- the break after a teleport (91_player)
			Farm.phase = "stopped"
		end
	end
	function Ctx.resting(): string? -- for the panel: what the farm waits for before it goes on by itself
		local hands, left, stay = handsLeft(), pauseLeft(), Ctx.stayLeft
		if Farm.running then
			return hands and "Waiting, " .. Logic.clock(math.ceil(hands)) .. " left" or nil
		elseif left then
			return "Paused, " .. Logic.clock(left) .. " left"
		end
		local away = stay and stay()
		return away and "On a break, " .. Logic.clock(math.ceil(away)) .. " left" or nil
	end
	local begun = false -- START was pressed here, or STOP on the last server
	local setRunning = Ctx.setRunning
	function Ctx.setRunning(on) -- START and STOP end a pause
		pauseTo(0)
		if on then
			begun, Farm.halt = true, nil
			if CFG.StoppedAt ~= 0 then -- also at a start by itself: an old STOP must not be renewed later
				CFG.StoppedAt = 0
				Ctx.saveSettings()
			end
		end
		return setRunning(on)
	end
	Ctx.option({ tab = "Farming", section = "Pause", kind = "button", title = "Pause the farm", hint = "Goes on by itself. Press again to stay stopped", order = 2, fn = function()
		if pauseLeft() then
			pauseTo(0)
			CFG.StoppedAt = os.time()
			Ctx.saveSettings()
			Farm.phase = "stopped"
			return "Pause over, the farm stays stopped"
		elseif not Farm.running then
			if not (Ctx.stayLeft and Ctx.stayLeft()) then
				return "The farm is not running"
			end
			Ctx.stayEnd(false) -- a break after a teleport (91_player) would start the farm again in a moment: the pause takes over
			CFG.StoppedAt = 0
		end
		local minutes = math.clamp(CFG.PauseMinutes, 1, 120)
		setRunning(false)
		pauseTo(os.time() + minutes * 60)
		settle()
		return ("Paused for %d minutes"):format(minutes)
	end })
	Ctx.option({ tab = "Farming", section = "Pause", kind = "info", title = "Pause ends", order = 3, fn = function()
		local left = not Farm.running and pauseLeft()
		return left and "in " .. Logic.clock(left) or "not paused"
	end })
	task.spawn(function()
		while Farm.alive do
			task.wait(1)
			if not Farm.running and Farm.alive then
				if CFG.PausedUntil ~= 0 and not pauseLeft() then
					Ctx.log("the pause is over")
					Ctx.setRunning(true)
				elseif CFG.StoppedAt > 0 and os.time() - CFG.StoppedAt >= 300 then -- STOP holds as long as the player stays here, and 30 min more
					CFG.StoppedAt = os.time()
					Ctx.saveSettings()
				end
				settle()
			end
		end
	end)

	-- Anti AFK. Roblox kicks after 20 idle minutes. A game can have its own rule on top: Rarity RNG moved an idle player to a new server after
	-- about 18, and its client counted key presses itself, only the fourth one within 30 s as activity. So: five taps, every 4 minutes.
	-- F15 is on no normal keyboard. Check in the dump that nothing listens to it. The farm only presses the key, the rest is the game's own code.
	local afk = { tapping = false, hung = false, tries = 0, seen = 0, joined = os.clock() }
	-- From the first START on, also in a pause and after STOP. Not after the script stopped itself: there a new server is the way out
	function Ctx.afkTaps(): boolean
		return CFG.AntiAfk and not Farm.halt and (Farm.running or begun or paused())
	end
	local function typing() -- a key or a click would take the cursor out of the text, and whoever types is not idle
		local ok, box = pcall(function()
			return UserInputService:GetFocusedTextBox()
		end)
		return ok and box ~= nil
	end
	local function tap(mayClick) -- true when something was pressed
		local ok = pcall(function()
			local input = game:GetService("VirtualInputManager")
			input:SendKeyEvent(true, Enum.KeyCode.F15, false, game)
			task.wait(0.06)
			input:SendKeyEvent(false, Enum.KeyCode.F15, false, game)
		end)
		if not ok and mayClick then -- no key presses in this executor: a right click counts as well
			pcall(function()
				local VirtualUser = game:GetService("VirtualUser")
				VirtualUser:CaptureController()
				VirtualUser:ClickButton2(Vector2.new())
			end)
		end
		return ok or mayClick
	end
	Ctx.bind(UserInputService.InputBegan, function(input)
		if afk.tapping and (input.KeyCode == Enum.KeyCode.F15 or input.UserInputType == Enum.UserInputType.MouseButton2) then
			afk.seen += 1
		end
	end)
	local function active(idle)
		if afk.tapping or not Ctx.afkTaps() then
			return
		end
		-- a job that never comes back would hold the farm for good. Without taps the player is moved or kicked, and there the script starts fresh
		if os.clock() - stepAt > 900 then
			if not afk.hung then
				afk.hung = true
				Ctx.log("stuck for 15 min in: " .. tostring(Farm.phase) .. ". No more key taps, so the game reconnects and the farm starts fresh")
			end
			return
		end
		afk.hung = false
		afk.tapping = true
		for _ = 1, 5 do
			if not Ctx.afkTaps() then
				break
			end
			if not typing() then
				-- after STOP the player may be at the mouse: a click only when Roblox reports idling
				afk.tries += 1
				if not tap(idle == true or Farm.running or paused()) then
					afk.tries -= 1
				end
			end
			task.wait(1.4)
		end
		afk.tapping = false
	end
	Ctx.ticker("antiAfk", 240, active)
	task.spawn(function() -- tickers rest while the farm stands still, but that can be longer than the game lets a player stand idle
		while Farm.alive do
			task.wait(240)
			if not Farm.running then
				Ctx.try("antiAfk pause", active)
			end
		end
	end)
	Ctx.bind(LocalPlayer.Idled, function()
		active(true)
	end)
	Ctx.row("Anti AFK", function()
		if not CFG.AntiAfk then
			return "off"
		end
		return ("%d of %d key taps arrived, %d min on this server"):format(afk.seen, afk.tries, (os.clock() - afk.joined) // 60)
	end)

	-- status file for checking a run from outside. It is written while the farm is stopped too, and carries its time: an old text must not look
	-- like a running farm. live/ reads it, keep the first two lines, "Problems:" and the last line. With 90_report loaded that part writes a longer one
	local function status()
		local ran = Farm.running and ", running for " .. Logic.clock(os.clock() - Farm.started) or ", NOT running"
		local out = { GAME.name .. " autofarm v" .. Ctx.VERSION .. ", written " .. os.date("%Y-%m-%d %H:%M:%S") .. ran, "phase: " .. tostring(Farm.phase) }
		for _, r in Ctx.rows do
			local ok, v = pcall(r.fn)
			table.insert(out, r.label .. ": " .. (ok and tostring(v) or "error"))
		end
		local calls = {}
		for name, n in Ctx.stats.sent do
			local no = Ctx.stats.ignored[name]
			table.insert(calls, name .. " " .. n .. (no and (" (%d ignored)"):format(no) or ""))
		end
		table.sort(calls)
		table.insert(out, "Calls: " .. (#calls > 0 and table.concat(calls, ", ") or "none"))
		local wrong = {}
		for name, n in Ctx.stats.refused do
			table.insert(wrong, name .. " refused " .. tostring(n) .. "x")
		end
		table.sort(wrong)
		if Ctx.stats.errors > 0 then
			table.insert(wrong, 1, "errors: " .. Ctx.stats.errors)
		end
		table.insert(out, "Problems: " .. (#wrong > 0 and table.concat(wrong, ", ") or "none"))
		table.insert(out, "")
		for _, l in Ctx.LOG do
			table.insert(out, l)
		end
		table.insert(out, "== end") -- writing is not atomic: who does not see this line reads again
		writefile(Ctx.STATUS_FILE, table.concat(out, "\n"))
	end
	Ctx.option({ tab = "Farming", section = "Files", kind = "toggle", key = "StatusFile", default = true, title = "Status file", hint = "Saves what the farm is doing every 10 seconds", order = 3 })
	task.spawn(function()
		while Farm.alive do
			task.wait(10)
			if Farm.alive and writefile and CFG.StatusFile and not Ctx.statusText then
				Ctx.try("status file", status)
			end
		end
	end)

	local names = {}
	for _, j in Ctx.jobs do
		table.insert(names, j.name)
	end
	local money = Ctx.MONEY and Ctx.MONEY.label .. " " .. Logic.fmtLg(Ctx.lg(Ctx.MONEY.path)) .. ", " or "" -- 05_game may leave it out
	Ctx.log(("loaded v%s: %sjobs %s"):format(Ctx.VERSION, money, #names > 0 and table.concat(names, ",") or "none"))
	local stopped = Ctx.stoppedByHand()
	begun = stopped
	if not stopped then
		CFG.StoppedAt = 0 -- too old to count
	end
	if not CFG.AutoStart then
		pauseTo(0)
	elseif pauseLeft() then
		Ctx.log("still paused for " .. Logic.clock(pauseLeft()))
	else
		pauseTo(0)
		if stopped then
			Farm.phase = "stopped"
			Ctx.log("stays stopped: STOP was pressed on the last server")
		else
			Ctx.setRunning(true)
		end
	end
end
