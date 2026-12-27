--[[ Tabs Interface (how the panel looks) and Profiles (save, load, rename, copy, paste, undo and reset the settings). Works for any game without a change.
	What a game may add, all optional:
	- table.insert(Logic.HUB_NOTIFY, 1, "Resets")  a kind of message the player can switch off. The kinds in Ctx.milestones are added by themselves
	- Ctx.READY = { { name = "No bosses", hint = "The rest stays automatic", set = { AutoBoss = false } } }  more ready-made profiles
	- an option with private = true is never saved in a profile, never copied and never changed by one; with ask = value a pasted text sets it to
	  that value only when it is pasted twice (for a switch that gives something away) ]]
--<<PURE
do
	-- what the player can switch off under "Notify about". The panel asks Ctx.allowed("HubNotifyOff", kind) before Ctx.news(kind, ...) shows something
	Logic.HUB_NOTIFY = { "Milestones", "Problems" }

	local PROF = { version = 1, name = 24, most = 30, text = 500, list = 200, paste = 60000 }
	Logic.PROF = PROF

	function Logic.profCopy(v)
		return type(v) == "table" and table.clone(v) or v
	end
	-- never saved in a profile, never copied, never changed by one: the time of the last STOP, where the window stands, addresses (whoever has the
	-- address of a webhook can write into that channel)
	function Logic.profPrivate(key, option, value)
		local kind = option and option.kind
		if key == "StoppedAt" or key == "Ui" or (option and option.private) then
			return true
		elseif kind == nil or kind == "text" then -- a switch called WebhookResets is fine, the address is not
			local low = string.lower(tostring(key))
			if string.find(low, "webhook", 1, true) or string.find(low, "url", 1, true) or string.find(low, "token$") or (option and option.tab == "Server") then
				return true
			end
		end
		if type(value) == "string" then
			local text = string.lower(value)
			return string.find(text, "://", 1, true) ~= nil or string.find(text, "webhook", 1, true) ~= nil or string.find(text, "discord", 1, true) ~= nil
		end
		return false
	end
	-- the value as this option can take it, or nil. isKey(name) = a real key of the keyboard
	function Logic.profFit(option, now, value, isKey)
		if type(value) ~= type(now) then
			return nil
		elseif type(value) == "boolean" then
			return value
		elseif type(value) == "number" then
			if value ~= value or math.abs(value) == math.huge then
				return nil
			end
			local low, high, step = option.min, option.max, option.step
			if low and step and step > 0 then
				value = low + math.floor((value - low) / step + 0.5) * step
			end
			return math.clamp(value, low or -math.huge, high or math.huge)
		elseif type(value) == "table" then
			if option.kind ~= "multi" then
				return nil
			end
			local out, n = {}, 0
			for k, v in value do
				if type(k) == "string" and v == true and #k <= 100 and n < PROF.list then
					out[k] = true
					n += 1
				end
			end
			return out
		elseif type(value) ~= "string" or #value > PROF.text or string.find(value, "%c") then
			return nil
		end
		if option.kind == "key" then
			if value == "" and option.default == "" then -- no key chosen is a choice too
				return value
			end
			return isKey(value) and value or nil
		elseif option.kind == "choice" and type(option.values) == "table" then -- a list made while playing can be short of a name right now
			for _, v in option.values do
				if (type(v) == "table" and v[1] or v) == value then
					return value
				end
			end
			return nil
		end
		return value
	end
	-- a name for a profile: one line, no odd spaces, short. "" when nothing is left
	function Logic.profName(text)
		if type(text) ~= "string" then
			return ""
		end
		text = string.gsub(string.gsub(text, "%c", " "), "%s+", " ")
		text = string.match(text, "^ ?(.-) ?$") or ""
		local stop = utf8.len(text) and utf8.offset(text, PROF.name + 1)
		if stop then
			text = string.sub(text, 1, stop - 1)
		elseif not utf8.len(text) then -- broken letters: keep the plain ones
			text = string.sub(string.gsub(text, "[\128-\255]", ""), 1, PROF.name)
		end
		return (string.gsub(text, " $", ""))
	end
	function Logic.profFind(list, name)
		local low = string.lower(name)
		for i, p in list do
			if string.lower(p.name) == low then
				return i, p
			end
		end
		return nil
	end
	function Logic.profFree(list) -- "Profile 3": the first number not in use
		local n = 1
		while Logic.profFind(list, "Profile " .. n) do
			n += 1
		end
		return "Profile " .. n
	end
	-- the decoded file -> the profiles in it that can be used, and how many entries were damaged
	function Logic.profList(data)
		local out, bad = {}, 0
		if type(data) ~= "table" or type(data.profiles) ~= "table" then
			return out, 1
		end
		for _, p in data.profiles do
			local name = type(p) == "table" and Logic.profName(p.name) or ""
			if name == "" or type(p.settings) ~= "table" or Logic.profFind(out, name) or #out >= PROF.most then
				bad += 1
			else
				table.insert(out, { name = name, at = type(p.at) == "number" and p.at == p.at and p.at or 0, settings = p.settings })
			end
		end
		return out, bad
	end
	-- the settings inside a pasted text. A chat may have put quotes, a code block or words around it
	function Logic.profCut(text)
		if type(text) ~= "string" or #text > PROF.paste then
			return nil
		end
		-- from the first { to the last }. Not with "{.*}": that starts over at every brace, and 40,000 of them hold the whole game for most of a minute
		local a, b = string.find(text, "{", 1, true), #text
		while b > 0 and string.byte(text, b) ~= 125 do
			b -= 1
		end
		return a and b > a and string.sub(text, a, b) or nil
	end
	function Logic.profAgo(seconds)
		if type(seconds) ~= "number" or seconds ~= seconds or seconds < 0 or seconds > 86400 * 3650 then
			return "Saved"
		elseif seconds < 60 then
			return "Saved just now"
		elseif seconds < 3600 then
			return ("Saved %d min ago"):format(seconds // 60)
		elseif seconds < 86400 then
			return ("Saved %d h ago"):format(seconds // 3600)
		end
		local days = seconds // 86400
		return days == 1 and "Saved yesterday" or ("Saved %d days ago"):format(days)
	end
end
--PURE>>
do
	local H: any = Ctx.Hub -- nil when the library could not start: the settings and the profiles work without it
	-- Interface ---------------------------------------------------------------------------------
	local accents, dots: any = { { "Theme", "From the theme" } }, { Theme = "ownAccent" }
	for _, a in Logic.HUB_ACCENTS do
		table.insert(accents, a[1])
		dots[a[1]] = Color3.fromRGB(a[2][1], a[2][2], a[2][3])
	end
	local themes: any, styles: any = {}, H and H.styles or {}
	for _, d in styles do
		if d.palette and not themes[1] then -- only a style with colours of its own needs this line
			themes[1] = { "Style", "Colours of the style" }
		end
	end
	for _, t in Logic.HUB_THEMES do
		table.insert(themes, t[1])
	end
	local function dress()
		if not H then
			return
		end
		for _, t in Logic.HUB_THEMES do
			if t[1] == CFG.HubTheme then -- the first dot of the accent list shows the colour this theme brings along
				H.colors.ownAccent = Color3.fromRGB(t[2].accent[1], t[2].accent[2], t[2].accent[3])
			end
		end
		local own = H.look.palette
		if CFG.HubTheme == "Style" and own then
			H.colors.ownAccent = Color3.fromRGB(own.accent[1], own.accent[2], own.accent[3])
		end
		H.retheme()
	end
	local function look(o)
		o.tab = "Interface"
		Ctx.option(o)
	end
	if #styles > 1 then -- the files 95_style_<name>.luau; Classic is always there
		look({ section = "Look", kind = "choice", key = "HubStyle", default = "Refined", title = "UI style", hint = "Another look and layout. Your settings stay", values = function()
			local out = {}
			for i, d in styles do
				out[i] = { d.id, d.title }
			end
			return out
		end, changed = function()
			if H.restyle and H.look.id ~= CFG.HubStyle then
				task.delay(0, H.restyle) -- the button that was clicked goes away with the old window
			end
		end })
	end
	if #styles > 2 then
		look({ section = "Look", kind = "button", title = "Next style", hint = "Click through all of them", verb = "Next", fn = function()
			local to = styles[(table.find(styles, H.look) or 0) % #styles + 1]
			if not H.restyle then
				return "The panel is not ready", "warn"
			end
			task.delay(0, H.restyle, to.id)
			task.delay(0.2, function()
				H.answer("UI style: " .. to.title, "info", 3)
			end)
			return nil
		end })
	end
	look({ section = "Look", kind = "choice", key = "HubTheme", default = Logic.HUB_THEMES[1][1], title = "Theme", hint = "The colours of the whole panel", values = themes, changed = dress })
	look({ section = "Look", kind = "choice", key = "HubAccent", default = "Theme", title = "Accent colour", hint = "The first dot follows the theme", values = accents, swatches = dots, changed = dress })
	look({ section = "Look", kind = "slider", key = "HubScale", default = 100, min = 80, max = 140, step = 5, unit = "%", title = "Size", hint = "Bigger or smaller text and buttons" })
	look({ section = "Look", kind = "slider", key = "HubAlpha", default = 0, min = 0, max = 40, step = 5, unit = "%", title = "Transparency", hint = "How much of the game shows through" })
	look({ section = "Look", kind = "toggle", key = "ReduceMotion", default = false, title = "Reduce motion", hint = "Things change at once instead of sliding" })
	look({ section = "Panel", kind = "key", key = "HubKey", default = "RightControl", title = "Panel key", hint = "Hides the panel and brings it back" })
	look({ section = "Panel", kind = "toggle", key = "HubStartMini", default = false, title = "Start small", hint = "Opens as the small bar" })
	look({ section = "Notifications", kind = "toggle", key = "HubNotify", default = true, title = "Show notifications", hint = "Short messages in the corner" })
	look({ section = "Notifications", kind = "multi", key = "HubNotifyOff", default = {}, title = "Notify about", needs = "HubNotify", values = function()
		local out = table.clone(Logic.HUB_NOTIFY)
		for _, m in (type((Ctx :: any).milestones) == "table" and (Ctx :: any).milestones or {}) :: any do
			if m.kind and not table.find(out, m.kind) then
				table.insert(out, 1, m.kind)
			end
		end
		return out
	end })
	pcall(dress)

	-- Profiles ----------------------------------------------------------------------------------
	local GAME = Ctx.GAME
	local FILE, DAMAGED, COPY = GAME.slug .. "_profiles.json", GAME.slug .. "_profiles_damaged.json", GAME.slug .. "_settings_copy.txt"
	local PROF = Logic.PROF
	local LOOKS = { Interface = true, Server = true, Profiles = true } -- the ready-made profiles leave these tabs alone
	local defaults = {} -- copies: a list the player changes must not change its own default
	for _, o in Ctx.options do
		if o.key then
			defaults[o.key] = Logic.profCopy(o.default)
		end
	end
	local function isKey(name)
		local ok, code = pcall(function()
			return (Enum.KeyCode :: any)[name]
		end)
		return ok and typeof(code) == "EnumItem" and name ~= "Unknown" and name ~= "Escape" and name ~= "F15" -- anti AFK presses F15
	end
	local function known() -- every setting of the panel: key -> its option
		local out = {}
		for _, o in Ctx.options do
			if o.key and out[o.key] == nil and CFG[o.key] ~= nil then
				out[o.key] = o
			end
		end
		for _, t in Ctx.toggles do
			if out[t.key] == nil and type(CFG[t.key]) == "boolean" then
				out[t.key] = t
			end
		end
		return out
	end
	local function current() -- what a profile holds
		local out = {}
		for key, o in known() do
			if not Logic.profPrivate(key, o, CFG[key]) then
				out[key] = Logic.profCopy(CFG[key])
			end
		end
		return out
	end
	local function usable(settings) -- only known settings, each with a value it can take
		local out = {}
		for key, o in known() do
			local v = settings[key]
			if v ~= nil and not Logic.profPrivate(key, o, v) and not Logic.profPrivate(key, o, nil) then
				out[key] = Logic.profFit(o, CFG[key], v, isKey)
			end
		end
		return out
	end
	local function matches(wanted)
		for key, v in wanted do
			if not Logic.same(CFG[key], v) then
				return false
			end
		end
		return next(wanted) ~= nil
	end
	local before = nil -- the settings before the last load or reset
	local function apply(wanted)
		local old, n = current(), 0
		local function put(key)
			local v = wanted[key]
			if v ~= nil and not Logic.same(CFG[key], v) and Ctx.set(key, Logic.profCopy(v)) then
				n += 1
			end
		end
		for _, o in Ctx.options do -- in the order of the panel
			if o.key then
				put(o.key)
			end
		end
		for key in wanted do
			put(key)
		end
		if n > 0 then
			before = old
		end
		return n
	end
	local function changedText(n)
		return n == 0 and "nothing had to change" or n == 1 and "1 setting changed" or n .. " settings changed"
	end

	local list = {} -- the player's own profiles, in the order they were saved
	local damaged = nil -- text of a file that could not be read completely
	local shut = false -- the file is there and cannot be opened: writing now would lose what is in it
	local function read()
		list, damaged, shut = {}, nil, false
		if not (isfile and readfile) then
			return
		end
		local ok, text = pcall(function()
			return isfile(FILE) and readfile(FILE) or false
		end)
		if not ok or type(text) ~= "string" then
			shut = not ok or text ~= false
			return
		end
		local okJ, data = pcall(HttpService.JSONDecode, HttpService, text)
		local bad
		list, bad = Logic.profList(okJ and data or nil)
		if bad > 0 then
			damaged = text
		end
	end
	local function write()
		if not writefile or shut then
			return false
		end
		return (pcall(function()
			if damaged then -- keep what could not be read, it may be repaired by hand
				writefile(DAMAGED, damaged)
				damaged = nil
			end
			local out = {}
			for _, p in list do
				table.insert(out, { name = p.name, at = p.at, settings = p.settings })
			end
			writefile(FILE, HttpService:JSONEncode({ version = PROF.version, profiles = out }))
		end))
	end
	local NO_FILE = "The profile file cannot be written right now"

	local api = {}
	Ctx.profiles = api
	function api.list()
		return list
	end
	function api.read()
		read()
		return list
	end
	function api.save(text)
		read() -- a second game window on this PC may have saved one
		local name = Logic.profName(text)
		if name == "" then
			name = Logic.profFree(list)
		end
		if Logic.profFind(list, name) then
			return false, "That name is taken. Use Overwrite"
		elseif #list >= PROF.most then
			return false, PROF.most .. " profiles are the most. Delete one first"
		end
		table.insert(list, { name = name, at = os.time(), settings = current() })
		if not write() then
			read()
			return false, NO_FILE
		end
		return true, "Saved as " .. name
	end
	function api.overwrite(name)
		read()
		local _, p = Logic.profFind(list, name)
		if not p then
			return false, "That profile is gone"
		end
		p.at, p.settings = os.time(), current()
		if not write() then
			read()
			return false, NO_FILE
		end
		return true, name .. " now holds these settings"
	end
	function api.delete(name)
		read()
		local i = Logic.profFind(list, name)
		if not i then
			return false, "That profile is gone"
		end
		table.remove(list, i)
		if not write() then
			read()
			return false, NO_FILE
		end
		return true, name .. " deleted"
	end
	function api.rename(name, text)
		read()
		local i, p = Logic.profFind(list, name)
		if not p then
			return false, "That profile is gone"
		end
		local new = Logic.profName(text)
		local other = Logic.profFind(list, new)
		if new == "" then
			return false, "Type the new name first"
		elseif other and other ~= i then -- the same name with other capitals is fine
			return false, "That name is taken"
		end
		p.name = new
		if not write() then
			read()
			return false, NO_FILE
		end
		return true, name .. " is now " .. new
	end
	function api.load(name)
		read()
		local _, p = Logic.profFind(list, name)
		if not p then
			return false, "That profile is gone"
		end
		local wanted = usable(p.settings)
		if next(wanted) == nil then
			return false, name .. " holds no settings that fit"
		end
		return true, p.name .. " loaded, " .. changedText(apply(wanted))
	end
	function api.text() -- the settings as text for another PC
		return HttpService:JSONEncode({ version = PROF.version, game = GAME.name, settings = current() })
	end
	-- a text from somebody else can do harm with these that is not seen right away: the farm starts on its own, no key back to the panel.
	-- Every filled text (codes to send) and every option with a field ask is one of them
	local ASK: any = { AutoStart = true, RejoinKick = true, AntiAfk = false, HubNotify = false }
	local function risky(key, o, v)
		return ASK[key] == v or o.ask == v or o.kind == "key" or (type(v) == "string" and v ~= "" and (o.kind == "text" or o.kind == nil))
	end
	local asked: any = { text = "", at = -math.huge }
	function api.paste(text, careful) -- careful = those stay as they are until the same text comes once more. A third value true = it asks for that
		local cut = Logic.profCut(text)
		local ok, data = pcall(HttpService.JSONDecode, HttpService, cut or "")
		local wanted = ok and type(data) == "table" and type(data.settings) == "table" and usable(data.settings) or {}
		if next(wanted) == nil then
			return false, "This is not a settings text"
		end
		local names, again = {}, asked.text == cut and os.clock() - asked.at < 120
		if careful and not again then
			for key, o in known() do
				local v = wanted[key]
				if v ~= nil and not Logic.same(CFG[key], v) and risky(key, o, v) then
					wanted[key] = nil
					table.insert(names, o.title or key)
				end
			end
			table.sort(names)
		end
		local n = apply(wanted)
		if #names > 0 then
			asked = { text = cut, at = os.clock(), before = n > 0 and before or nil }
			return true, (n > 0 and "Settings loaded, " .. changedText(n) or "Nothing changed yet") .. ". Paste the text once more to set these too: " .. table.concat(names, ", "), true
		elseif again and n > 0 and asked.before then
			before = asked.before -- Undo takes both steps back
		end
		asked = { text = "", at = -math.huge }
		return true, "Settings loaded, " .. changedText(n)
	end
	local function base(all) -- the defaults, for every tab or only for the farm itself
		local out = {}
		for key, o in known() do
			local v = defaults[key]
			if v == nil then
				v = o.default
			end
			if v ~= nil and not Logic.profPrivate(key, o, nil) and (all or not (LOOKS[o.tab] or key == "AutoStart")) then
				out[key] = Logic.profCopy(v)
			end
		end
		return out
	end
	function api.reset()
		return true, "All settings reset, " .. changedText(apply(base(true)))
	end
	function api.undo()
		if not before then
			return false, "Nothing to take back"
		end
		apply(usable(before))
		return true, "The settings from before are back"
	end

	-- ready-made profiles: the defaults with a few settings changed. One without its settings in this version is left out
	local FARM: any = {} -- the tabs that spend, reset or fight. Free rewards stay on in "Only rewards"
	for _, group in Logic.TABS do
		if group[1] == "Farm" then
			for i = 2, #group do
				FARM[group[i][1]] = group[i][1] ~= "Rewards" or nil
			end
		end
	end
	local READY = {
		{ name = "All automatic", hint = "The farm decides, the best choice", change = function()
			return true
		end },
		{ name = "Only rewards", hint = "Collects what is free, no farming", change = function(out)
			local options, found, rest = known(), false, false
			for key, v in out do -- the main switches; what hangs on them stays as it is
				local o = options[key]
				if v == true and FARM[o.tab] and not o.needs and o.section ~= "General" then -- General: Anti AFK and the like
					out[key], found = false, true
				end
				rest = rest or v == true and o.tab == "Rewards"
			end
			return found and rest
		end },
		{ name = "AFK night", hint = "All automatic, and the PC draws less", change = function(out)
			local found = false
			for _, key in (Logic :: any).VIS_AFK or {} do -- the list of the Visuals tab
				if type(out[key]) == "boolean" then
					out[key], found = true, true
				end
			end
			return found
		end },
	}
	for i, r in (type((Ctx :: any).READY) == "table" and (Ctx :: any).READY or {}) :: any do
		table.insert(READY, 1 + i, { name = r.name, hint = r.hint, change = function(out)
			local found = false
			for key, v in r.set do
				if type(out[key]) == type(v) then
					out[key], found = Logic.profCopy(v), true
				end
			end
			return found
		end })
	end
	function api.ready() -- { name, hint, settings }
		local out = {}
		for _, r in READY do
			local settings = base(false)
			if next(settings) ~= nil and r.change(settings) then
				table.insert(out, { name = r.name, hint = r.hint, settings = settings })
			end
		end
		return out
	end
	function api.loadReady(name)
		for _, r in api.ready() do
			if r.name == name then
				return true, name .. ", " .. changedText(apply(r.settings))
			end
		end
		return false, "That profile is gone"
	end
	function api.copy()
		local text, put = api.text(), setclipboard or toclipboard
		if put and pcall(put, text) then
			return true, "Copied. Paste it on your other PC"
		elseif writefile and pcall(writefile, COPY, text) then
			return true, "Saved as " .. COPY .. ", copying does not work here"
		end
		return false, "Copying does not work here"
	end
	pcall(read)

	-- the page ------------------------------------------------------------------------------------
	local function tell(ok, text)
		if H then
			(H.answer or H.notify)(text, ok and "good" or "warn")
		end
	end
	local function button(o)
		o.tab, o.kind = "Profiles", "button"
		Ctx.option(o)
	end
	for i, r in api.ready() do
		button({ section = "Ready-made", title = r.name, hint = r.hint, verb = "Load", order = i, fn = function()
			tell(api.loadReady(r.name))
		end })
	end
	button({ section = "Another PC", title = "Copy settings", hint = "As text, without webhook addresses", verb = "Copy", order = 1, fn = function()
		tell(api.copy())
	end })
	Ctx.option({ tab = "Profiles", section = "Another PC", kind = "text", key = "PasteSettings", default = "", private = true, title = "Paste settings", hint = "Loads them as soon as you press Enter",
		placeholder = "Paste the text here", order = 2, changed = function(text)
			CFG.PasteSettings = "" -- the field is empty again, and the text is never saved
			if string.find(text, "%S") then
				local ok, said, more = api.paste(text, true)
				if H then -- always shown: the text may have switched the notifications off
					H.notify(said, ok and not more and "good" or "warn", more and 15 or nil, true)
				end
			end
		end })
	button({ section = "Start over", title = "Undo last load", hint = "Back to the settings from before", verb = "Undo", order = 1, fn = function()
		tell(api.undo())
	end })
	button({ section = "Start over", title = "Reset all settings", hint = "Everything automatic. Your profiles stay", verb = "Reset", style = "danger", confirm = true, order = 2, fn = function()
		tell(api.reset())
	end })

	if not H then
		return
	end
	local ABOUT = "Keeps every setting of all tabs under a name"
	H.page({ id = "Profiles", build = function(p)
		local card = H.card(p.wide, "Your profiles", 1)
		local _, _, top = H.row(card, { name = "Save", title = "Save these settings", hint = ABOUT, order = 1 })
		local area = H.box({ Name = "Area", LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 42), Parent = top.texts })
		local field = H.new("TextBox", {
			Name = "Field",
			Position = UDim2.fromOffset(0, 6),
			Size = UDim2.new(1, -92, 0, 36),
			BackgroundColor3 = "raised",
			Font = H.FONT,
			TextSize = 18,
			TextColor3 = "text",
			PlaceholderText = "Name, for example Night",
			PlaceholderColor3 = "soft",
			Text = "",
			ClearTextOnFocus = false,
			ClipsDescendants = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = area,
		}, { H.corner(8), H.pad(10) })
		local empty = H.row(card, { name = "Empty", title = "No profiles yet", hint = "Set everything the way you like it, then save it here", order = 2 })

		local rows: any = {} -- by name, so that a second click never lands on another profile
		local paint, saveState
		local renaming: string? = nil -- the field above holds the new name of this profile
		local function mode(name)
			renaming = name
			field.Text = name or ""
			top.title.Text = name and "New name for " .. name or "Save these settings"
			top.hint.Text = name and "Press Enter when you are done" or ABOUT
			H.color(top.hint, "TextColor3", "soft")
			saveState.label(name and "Rename" or "Save")
			if name then
				pcall(field.CaptureFocus, field)
			end
		end
		local function act(ok, text) -- a problem also stands next to the field, notifications may be off
			tell(ok, text)
			if ok then
				mode(nil)
			end
			top.hint.Text = ok and ABOUT or text
			H.color(top.hint, "TextColor3", ok and "soft" or "warn")
			paint()
			H.refresh()
			return ok
		end
		local function save()
			if renaming and Logic.profName(field.Text) == renaming then -- nothing typed
				mode(nil)
			elseif renaming then
				act(api.rename(renaming, field.Text))
			else
				act(api.save(field.Text))
			end
		end
		saveState = select(2, H.button(area, { Name = "SaveButton", text = "Save", style = "accent", fn = save, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 6), Size = UDim2.fromOffset(84, 36) }))
		H.on(field, "FocusLost", function(enter)
			if enter then
				save()
			end
		end)
		local function rename(name)
			mode(renaming ~= name and name or nil) -- a second click takes it back
		end
		local BUTTONS: any = { { "Load", 72, api.load }, { "Overwrite", 100, api.overwrite }, { "Rename", 84 }, { "Delete", 76, api.delete } }
		local function make(name, narrow)
			local row, right, parts = H.row(card, { name = "Profile " .. name, title = name, hint = "Saved", width = narrow and 0 or 356, tall = true })
			local at = right
			if narrow then -- no room beside the name: the buttons get two lines of their own
				at = H.box({ Name = "Area", LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 86), Parent = parts.texts })
			end
			local x = 0
			for i, b in BUTTONS do
				local column, line = (i - 1) % 2, (i - 1) // 2
				H.button(at, {
					Name = b[1],
					text = b[1],
					name = b[1] .. " " .. name,
					confirm = b[1] == "Overwrite" or b[1] == "Delete",
					Position = narrow and UDim2.new(column * 0.5, column * 4, 0, 6 + line * 42) or UDim2.fromOffset(x, 0),
					Size = narrow and UDim2.new(0.5, -4, 0, 36) or UDim2.fromOffset(b[2], 32),
					fn = function()
						if b[3] then
							act(b[3](name))
						else
							rename(name)
						end
					end,
				})
				x += b[2] + 8
			end
			return { row = row, hint = parts.hint, narrow = narrow }
		end
		function paint()
			local narrow = p.narrow ~= nil and p.narrow() == true
			local here = {}
			for i, prof in list do
				here[prof.name] = true
				local w = rows[prof.name]
				if w and w.narrow ~= narrow then
					w.row:Destroy()
					w = nil
				end
				if not w then
					w = make(prof.name, narrow)
					rows[prof.name] = w
				end
				prof.wanted = prof.wanted or usable(prof.settings)
				local inUse = matches(prof.wanted)
				H.put(w.row, "LayoutOrder", 10 + i)
				H.put(w.hint, "Text", (inUse and "In use. " or "") .. Logic.profAgo(os.time() - prof.at))
				H.color(w.hint, "TextColor3", inUse and "good" or "soft")
			end
			for name, w in rows do
				if not here[name] then
					w.row:Destroy()
					rows[name] = nil
				end
			end
			H.put(empty, "Visible", #list == 0)
		end
		read()
		paint()
		return { paint = paint, arrange = paint }
	end })
end
