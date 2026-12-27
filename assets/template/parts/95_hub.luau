--<<PURE
-- the look: name -> colours as { r, g, b }. Everything else (hover, press, soft backs) is worked out in Logic.hubPalette.
-- A new theme has to pass the contrast checks of tests/test_hub.luau
Logic.HUB_THEMES = { -- the first one is the standard. to = the partner of the accent: fills run from one to the other
	{ "Graphite", { bg = { 18, 18, 20 }, side = { 11, 11, 12 }, card = { 28, 28, 31 }, raised = { 48, 48, 52 }, line = { 58, 58, 63 }, text = { 242, 242, 244 }, soft = { 180, 180, 186 }, accent = { 230, 232, 238 }, to = { 128, 134, 150 } } },
	{ "Midnight", { bg = { 13, 15, 24 }, side = { 8, 9, 16 }, card = { 23, 26, 40 }, raised = { 38, 43, 63 }, line = { 46, 52, 76 }, text = { 238, 242, 251 }, soft = { 168, 176, 202 }, accent = { 92, 190, 255 }, to = { 92, 104, 255 } } },
	{ "Volt", { bg = { 14, 16, 14 }, side = { 8, 9, 8 }, card = { 24, 27, 24 }, raised = { 41, 46, 41 }, line = { 50, 57, 49 }, text = { 241, 245, 238 }, soft = { 174, 184, 170 }, accent = { 200, 250, 92 }, to = { 60, 214, 92 } } },
	{ "Crimson", { bg = { 21, 12, 16 }, side = { 13, 7, 10 }, card = { 34, 21, 27 }, raised = { 56, 36, 45 }, line = { 68, 43, 54 }, text = { 248, 239, 242 }, soft = { 204, 176, 186 }, accent = { 255, 106, 128 }, to = { 196, 62, 128 } } },
	{ "Ocean", { bg = { 9, 18, 24 }, side = { 5, 11, 16 }, card = { 16, 30, 39 }, raised = { 29, 49, 62 }, line = { 34, 58, 73 }, text = { 234, 245, 249 }, soft = { 158, 188, 202 }, accent = { 66, 220, 236 }, to = { 44, 128, 236 } } },
	{ "Forest", { bg = { 11, 18, 15 }, side = { 6, 11, 9 }, card = { 19, 30, 25 }, raised = { 34, 52, 43 }, line = { 40, 62, 51 }, text = { 236, 245, 239 }, soft = { 164, 189, 175 }, accent = { 96, 226, 146 }, to = { 30, 168, 146 } } },
	{ "Amethyst", { bg = { 18, 14, 27 }, side = { 11, 8, 17 }, card = { 29, 23, 43 }, raised = { 49, 40, 70 }, line = { 60, 49, 85 }, text = { 242, 238, 249 }, soft = { 188, 177, 211 }, accent = { 190, 146, 255 }, to = { 112, 92, 255 } } },
}
Logic.HUB_ACCENTS = { -- name, colour, its partner. "Theme" = the accent of the theme
	{ "Blue", { 126, 164, 255 }, { 84, 96, 255 } },
	{ "Teal", { 78, 216, 200 }, { 40, 136, 200 } },
	{ "Green", { 112, 220, 116 }, { 40, 168, 116 } },
	{ "Yellow", { 244, 206, 84 }, { 236, 132, 60 } },
	{ "Orange", { 250, 152, 82 }, { 236, 78, 82 } },
	{ "Red", { 250, 104, 108 }, { 188, 48, 108 } },
	{ "Pink", { 250, 130, 186 }, { 168, 84, 186 } },
	{ "Violet", { 184, 146, 255 }, { 104, 92, 255 } },
}
function Logic.uiLuminance(r, g, b)
	local function lin(c)
		return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
end
function Logic.uiContrast(a, b) -- two luminances
	return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
end
-- theme and accent name -> every colour of the panel as { r, g, b } 0..255. Unknown names give the default look
function Logic.hubPalette(theme, accent, own) -- own = the colours of a style, for the theme "Style"
	local base: any = own or Logic.HUB_THEMES[1][2]
	for _, t in Logic.HUB_THEMES do
		if t[1] == theme then
			base = t[2]
		end
	end
	local p: any = table.clone(base)
	p.ownAccent = base.accent -- the dot "From the theme" in the list of accent colours
	for _, a in Logic.HUB_ACCENTS do
		if a[1] == accent then
			p.accent, p.to = a[2], a[3]
		end
	end
	p.good, p.warn, p.bad = base.good or { 98, 208, 142 }, base.warn or { 255, 210, 96 }, base.bad or { 255, 122, 122 } -- a light style brings darker ones
	local function mix(a, b, t)
		return { math.round(a[1] + (b[1] - a[1]) * t), math.round(a[2] + (b[2] - a[2]) * t), math.round(a[3] + (b[3] - a[3]) * t) }
	end
	local function light(c)
		return Logic.uiLuminance(c[1] / 255, c[2] / 255, c[3] / 255)
	end
	local dark = mix(light(p.side) <= light(p.text) and p.side or p.text, { 0, 0, 0 }, 0.3) -- in a light style the text is the dark one
	p.onAccent = Logic.uiContrast(light(dark), light(p.accent)) >= Logic.uiContrast(1, light(p.accent)) and dark or { 255, 255, 255 }
	p.cardHover, p.cardPress = mix(p.card, p.text, 0.05), mix(p.card, p.text, 0.09) -- a row under the pointer
	p.raisedHover, p.raisedPress = mix(p.raised, p.text, 0.1), mix(p.raised, p.text, 0.03)
	p.accentHover, p.accentPress = mix(p.accent, { 255, 255, 255 }, 0.16), mix(p.accent, p.bg, 0.16)
	p.danger, p.dangerHover, p.dangerPress = mix(p.card, p.bad, 0.2), mix(p.card, p.bad, 0.32), mix(p.card, p.bad, 0.14)
	p.tint = mix(p.card, p.accent, 0.2) -- a quiet accent area: the chosen line in a list
	p.dim = mix(p.card, p.accent, 0.5) -- bars that are not finished
	p.float = mix(p.card, p.raised, 0.4) -- lists that open above everything
	p.warnBack = mix(p.bg, p.warn, 0.14)
	p.off = mix(p.raised, p.text, 0.06) -- the track of a switch that is off
	p.faint = mix(p.soft, p.card, 0.5) -- text of something that cannot be used now
	p.edge = mix(p.line, p.text, 0.22) -- the lit upper edge of a card
	p.knob = Logic.uiContrast(light(p.text), light(p.accent)) >= 1.7 and p.text or p.onAccent -- the knob of a switch that is on
	p.shift = {} -- times the accent = its partner; a gradient can only make a colour darker
	for i = 1, 3 do
		p.shift[i] = math.floor(math.min(1, p.to[i] / math.max(p.accent[i], 1)) * 255)
	end
	return p
end
-- "RightControl" -> "Right Ctrl"
function Logic.keyName(name)
	if type(name) ~= "string" or name == "" or name == "Unknown" then
		return "None"
	end
	local s = string.gsub(string.gsub(name, "Control", "Ctrl"), "(%l)(%u)", "%1 %2")
	return (string.gsub(s, "(%a)(%d)", "%1 %2"))
end
-- true when every word of the search text appears in the haystack
function Logic.uiMatch(query, haystack)
	haystack = string.lower(haystack)
	for word in string.gmatch(string.lower(query), "%S+") do
		if not string.find(haystack, word, 1, true) then
			return false
		end
	end
	return true
end
-- a list of names, or of { value, label } -> { { value, label }, ... }
function Logic.hubValues(values)
	local out = {}
	for _, v in type(values) == "table" and values or {} do
		if type(v) == "table" then
			table.insert(out, { v[1], tostring(v[2] ~= nil and v[2] or v[1]) })
		else
			table.insert(out, { v, tostring(v) })
		end
	end
	return out
end
function Logic.hubLabel(values, value) -- text of the chosen value
	for _, v in values do
		if v[1] == value then
			return v[2]
		end
	end
	return (value == nil or value == "") and "Automatic" or tostring(value)
end
function Logic.hubMulti(values, off): (string, number) -- what a "multi" shows: "All", "None" or "5 of 7 on"
	local n = 0
	for _, v in values do
		if not (type(off) == "table" and off[v[1]] == true) then
			n += 1
		end
	end
	return n == #values and "All" or n == 0 and "None" or ("%d of %d on"):format(n, #values), n
end
-- about how wide a text of the "body" style gets (px); 16/18 of it for a hint
function Logic.hubTextWidth(s)
	local w = 0
	for c in string.gmatch(tostring(s), ".") do
		w += string.find("iljtfrI.,:;'!|()", c, 1, true) and 4.9 or c == " " and 4.2 or string.find("mwMW%", c, 1, true) and 12 or string.find(c, "[%u%d]") and 9 or 8.1
	end
	return w
end
-- a live value the way the panel writes it: "opens at level 3" -> "Opens at level 3", "1.00e255" -> "1e255"
function Logic.hubSaid(v)
	local s = string.gsub(tostring(v), "(%d)%.00e(%d)", "%1e%2")
	return (string.gsub(s, "^(%l)(%l)", function(a, b)
		return string.upper(a) .. b
	end))
end
-- shares cards of these heights between two columns -> { 1, 2, 1, ... }. The columns end close to each other, and a card that comes
-- later in the list does not stand higher than an earlier one. base = what the columns hold already, gap = px between cards
function Logic.hubSplit(heights, base, gap)
	local n = #heights
	local best, cost = {}, math.huge
	for code = 0, n <= 11 and 2 ^ n - 1 or 0 do
		local tall, at, tops, wrong = { base[1], base[2] }, {}, {}, 0
		for i, h in heights do
			local c = n <= 11 and bit32.extract(code, n - i) + 1 or tall[1] <= tall[2] and 1 or 2
			at[i], tops[i] = c, tall[c]
			tall[c] += h + gap
			for k = 1, i - 1 do
				wrong += math.max(0, tops[k] - tops[i] - 8)
			end
		end
		local now = math.max(tall[1], tall[2]) + wrong * 0.25
		if now < cost - 0.01 then
			best, cost = at, now
		end
	end
	return best
end
-- a number on the grid of a slider: min, min + step, ... max
function Logic.hubSnap(v, min, max, step): number?
	local x = tonumber(v)
	if not x or x ~= x then
		return nil
	end
	step = step or 1
	x = math.clamp(min + math.floor((x - min) / step + 0.5) * step, min, max)
	return math.floor(x * 1e6 + 0.5) / 1e6
end
function Logic.hubNumber(v, unit) -- 0.5, "s" -> "0.5 s", 15, "%" -> "15%"
	local s = v == math.floor(v) and string.format("%d", v) or (string.gsub(string.format("%.2f", v), "0+$", ""))
	unit = unit or ""
	return s .. ((unit == "" or unit == "%" or unit == "x") and unit or " " .. unit)
end
Logic.HUB_VERBS = {}
for v in string.gmatch("Add Apply Buy Change Claim Clear Collect Copy Craft Create Delete Equip Export Find Forget Go Hatch Hide Import Join Leave Load Open Paste Pause Prestige Rebirth Redeem Refresh Rejoin Remove Rename Reset Respawn Restart Restore Return Roll Save Sell Send Set Show Skip Start Stop Switch Teleport Test Try Undo Unequip Unload Unlock Update Upgrade Use Visit Walk", "%a+") do
	Logic.HUB_VERBS[v] = true
end
function Logic.hubVerb(title, tab) -- the word on the button of a row
	title = tostring(title or "")
	if string.find(title, "^Set up") then
		return "Set up"
	end
	local first = string.match(title, "^%a+") or ""
	return Logic.HUB_VERBS[first] and first or tab == "Teleports" and "Go" or "Run"
end
-- the name of a game without its tags and signs: "[UPD 3] Toy Tycoon! (x2)" -> "Toy Tycoon!"
function Logic.hubName(name)
	local s = string.gsub(string.gsub(string.gsub(tostring(name or ""), "%b[]", " "), "%b()", " "), "[^ -~]", "")
	s = string.gsub(string.gsub(s, "%s+", " "), "^%s*(.-)%s*$", "%1")
	return string.find(s, "%w") and s or tostring(name or "")
end
function Logic.hubLetter(name) -- the letter of the logo
	return string.upper(string.match(Logic.hubName(name), "%w") or "S")
end
--PURE>>
do
	-- the building blocks of the panel: colours, texts, cards, controls, lists, notifications. 97_ui.luau puts the window around them
	local H: any = { pages = {}, screen = nil, alive = true }
	Ctx.Hub = H
	Ctx.setting("ReduceMotion", false)
	Ctx.setting("HubTheme", Logic.HUB_THEMES[1][1]) -- the Hub settings are described in 96_profiles.luau; the panel also works without that section
	Ctx.setting("HubAccent", "Theme")
	Ctx.setting("HubNotify", true)
	Ctx.setting("HubStyle", "Refined") -- 95_style_refined.luau. A style that is not there gives Classic, the look of this file

	-- styles: a file 95_style_<name>.luau adds a whole other look and layout with H.addStyle{ ... }. Everything in it is optional but id and title:
	--   palette  { bg side card raised line text soft accent to = { r, g, b } }, used while the theme is "Style"
	--   radius(r) -> r   stroke = thickness   fonts = { body, bold, heavy = Enum.Font, wide = Font or false }   texts = { title = { size =, color =, font = } }
	--   shades   { glass = false or { rotation, function() return ColorSequence end, NumberSequence or nil }, ... }, false = plain
	--   halo = false: no shadow around the window   over = { card = function(base, ...) ... }: stands in for H.card and so on, base is the ready-made one
	--   metrics, window, arrange, placeTabs, paintTab, aim, enter, page: see 97_ui
	-- A style that throws is no problem of the player: H.fault takes the panel back to Classic
	H.styles, H.look = {}, { id = "Classic", title = "Classic" }
	table.insert(H.styles, H.look)
	function H.addStyle(def)
		table.insert(H.styles, def)
		return def
	end

	function H.fault(_why) end -- 97_ui: the open style threw, the window is built again in the first look
	local inner = false -- the last error came out of a function of this file, not out of the style that stands in for it
	local function ours(fn): any
		return function(...)
			local out = table.pack(pcall(fn, ...))
			if not out[1] then
				inner = true
				error(out[2], 0)
			end
			return table.unpack(out, 2, out.n)
		end
	end
	local function styled(over, ...): ...any -- runs a function of the style
		inner = false
		local out = table.pack(pcall(over, ...))
		if not out[1] then
			if not inner then
				H.fault(out[2])
			end
			error(out[2], 0)
		end
		return table.unpack(out, 2, out.n)
	end

	local conns = {}
	local kept: any = {} -- what the library itself listens to (sliders, key picker): it stays when the window is built again
	function H.stop() -- 97_ui calls this from Ctx.uiDestroy
		H.alive = false
		for _, all in { conns, kept } do
			for _, c in all do
				pcall(function()
					c:Disconnect()
				end)
			end
			table.clear(all)
		end
	end

	local cleaners: any = {} -- what has to be forgotten when the window is built again
	function H.reset() -- the window goes, the library stays: 97_ui builds the next one in another style
		for _, c in conns do
			pcall(function()
				c:Disconnect()
			end)
		end
		table.clear(conns)
		for _, fn in cleaners do
			fn()
		end
	end

	-- every drawing step and every callback goes through this ------------------------------------
	-- live: a thread sometimes comes back from the game's own functions without the right to create parts of the panel
	-- ("lacking capability Plugin"), and a page stays half drawn. So every step takes the right again, and one that lost it inside runs once more.
	-- A page also lost it twice in a row while its cards were placed: that step comes again a little later, before anything is said
	local failed = {}
	local setIdentity: any = setthreadidentity or (getgenv and (getgenv() :: any).setthreadidentity)
	local function raise()
		if type(setIdentity) == "function" then
			pcall(setIdentity, 8)
		end
	end
	local BUILDS = { panel = true, ["panel again"] = true } -- these steps make the window themselves
	local function run(tries, name, fn, ...): any
		raise()
		local window = H.screen
		local ok, v = pcall(fn, ...)
		local lost = not ok and type(setIdentity) == "function" and string.find(tostring(v), "lacking capability", 1, true) ~= nil
		if lost then
			raise()
			ok, v = pcall(fn, ...)
			lost = not ok and string.find(tostring(v), "lacking capability", 1, true) ~= nil
		end
		if ok then
			return v
		elseif H.screen ~= window and not BUILDS[name] then -- another style came while this step waited, its window is gone
			return nil
		end
		if lost and tries < 5 and (name == "panel page" or string.sub(name, 1, 5) == "page ") then -- placing the cards again does no harm
			local args = table.pack(...)
			task.delay(0.3, function()
				if H.alive and H.screen == window then
					run(tries + 1, name, fn, table.unpack(args, 1, args.n))
				end
			end)
			return nil
		end
		if not failed[name] then
			failed[name] = true
			Ctx.log(name .. " error: " .. tostring(v))
		end
		return nil
	end
	function H.guard(name, fn, ...): any -- result of fn, or nil; each failing name is logged once
		return run(0, name, fn, ...)
	end
	local guard = H.guard
	function H.keep(signal, fn)
		if signal then
			table.insert(kept, Ctx.bind(signal, fn))
		end
	end
	function H.bind(signal, fn)
		if signal then
			table.insert(conns, Ctx.bind(signal, fn))
		end
	end
	function H.on(inst, signalName, fn)
		local name = "panel " .. tostring(inst.Name)
		H.bind(inst[signalName], function(...)
			if H.alive then
				guard(name, fn, ...)
			end
		end)
	end
	local on = H.on
	function H.put(inst, prop, value) -- write only what changed
		raise()
		if inst[prop] ~= value then
			inst[prop] = value
		end
	end
	local put = H.put

	-- motion: 0.12 to 0.2 s, only when something changes ------------------------------------------
	local systemCalm = false
	pcall(function()
		systemCalm = (game:GetService("GuiService") :: any).ReducedMotionEnabled == true
	end)
	local tweenInfo = {}
	local aims: any = {} -- inst -> { prop = where it is going }
	local runs: any = setmetatable({}, { __mode = "k" }) -- inst -> { prop = the movement on its way }
	function H.place(inst, prop, value) -- at once, and H.move starts from here
		aims[inst] = aims[inst] or {}
		aims[inst][prop] = value
		local run = runs[inst] and runs[inst][prop]
		if run then -- live: a movement still on its way painted over the new value
			runs[inst][prop] = nil
			run:Cancel()
		end
		inst[prop] = value
	end
	function H.calm()
		return CFG.ReduceMotion == true or systemCalm or H.screen == nil or not H.screen.Enabled
	end
	function H.move(inst, prop, value, seconds, springy) -- springy = a little too far, then back: only for what the player just touched
		local aim = aims[inst]
		local from = aim and aim[prop]
		if from == value then
			return
		elseif from == nil or not seconds or H.calm() then
			H.place(inst, prop, value) -- the first paint does not move either
			return
		end
		aim[prop] = value
		local kind = springy and -seconds or seconds
		tweenInfo[kind] = tweenInfo[kind] or TweenInfo.new(seconds, springy and Enum.EasingStyle.Back or Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		local run = Ctx.TweenService:Create(inst, tweenInfo[kind], { [prop] = value })
		runs[inst] = runs[inst] or {}
		runs[inst][prop] = run
		run:Play()
	end

	-- colours --------------------------------------------------------------------------------------
	-- names: bg side card raised line text soft accent onAccent good warn bad, and faint tint dim off float warnBack danger, *Hover, *Press
	H.colors = {}
	local bound: any = {} -- inst -> { prop = name of the colour }
	table.insert(cleaners, function()
		table.clear(bound)
		table.clear(aims)
	end)
	local function readTheme()
		for name, c in Logic.hubPalette(CFG.HubTheme, CFG.HubAccent, CFG.HubTheme == "Style" and H.look.palette or nil) do
			H.colors[name] = Color3.fromRGB(c[1], c[2], c[3])
		end
	end
	readTheme()
	function H.color(inst, prop, name, seconds) -- the property follows the theme from now on
		local b = bound[inst]
		if not b then
			b = {}
			bound[inst] = b
		end
		if b[prop] == name then
			return
		end
		local first = b[prop] == nil
		b[prop] = name
		if first or not seconds then
			H.place(inst, prop, H.colors[name])
		else
			H.move(inst, prop, H.colors[name], seconds)
		end
	end
	local color = H.color
	local relight: any = nil -- below: the gradients of the theme
	function H.forget(root) -- removes a part of the panel for good: its colours and aims would keep it in memory
		for _, x in root:GetDescendants() do
			bound[x], aims[x] = nil, nil
			if relight then
				relight(x)
			end
		end
		bound[root], aims[root] = nil, nil
		root:Destroy()
	end
	function H.retheme() -- after a change of CFG.HubTheme or CFG.HubAccent: every colour, live, nothing is rebuilt
		readTheme()
		local away: any = {} -- what is on a tab nobody sees changes without a tween
		for _, frame in H.away() do
			for _, x in frame:GetDescendants() do
				away[x] = true
			end
		end
		for inst, props in bound do
			for prop, name in props do
				H.move(inst, prop, H.colors[name], not away[inst] and 0.2 or nil)
			end
		end
		if relight then
			relight()
		end
	end

	-- building ---------------------------------------------------------------------------------------
	local FLAT = { Frame = true, TextLabel = true, TextButton = true, ScrollingFrame = true, TextBox = true, ImageLabel = true }
	function H.new(class, props, children): any -- a colour may be given by its name: BackgroundColor3 = "card"
		raise()
		local o: any = Instance.new(class)
		if FLAT[class] then
			o.BorderSizePixel = 0
		end
		for k, v in props or {} do
			if k ~= "Parent" then
				if type(v) == "string" and (k == "Color" or string.sub(k, -6) == "Color3") then
					color(o, k, v)
				else
					o[k] = v
				end
			end
		end
		for _, c in children or {} do
			c.Parent = o
		end
		if props and props.Parent then
			o.Parent = props.Parent
		end
		return o
	end
	local new = H.new
	function H.box(props, children): any -- an invisible frame
		props.BackgroundTransparency = 1
		return new("Frame", props, children)
	end
	local box = H.box
	function H.corner(r): any
		return new("UICorner", { CornerRadius = UDim.new(0, H.look.radius and H.look.radius(r) or r) })
	end
	local corner = H.corner
	function H.pad(left, top, right, bottom): any
		return new("UIPadding", { PaddingLeft = UDim.new(0, left), PaddingTop = UDim.new(0, top or 0), PaddingRight = UDim.new(0, right or left), PaddingBottom = UDim.new(0, bottom or top or 0) })
	end
	local pad = H.pad
	function H.list(gap, horizontal): any
		local l = new("UIListLayout", { Padding = UDim.new(0, gap or 0), SortOrder = Enum.SortOrder.LayoutOrder })
		if horizontal then
			l.FillDirection = Enum.FillDirection.Horizontal
		end
		return l
	end
	local list = H.list
	function H.stroke(name): any
		return new("UIStroke", { Thickness = H.look.stroke or 1, Color = name or "line", ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
	end
	local stroke = H.stroke

	-- light --------------------------------------------------------------------------------------------
	-- A UIGradient multiplies the colour below it: the same shade fits every theme and tone. Kinds:
	--   glass  the fill of a card, a little darker towards the bottom        edge  the border of a card, lit from above
	--   beam   a fill in the accent, from its partner colour to the accent   fade  a column of a chart, darker at its foot
	--   ray    a border with one bright spot that H.orbit sends around it    cloud a soft light that ends in nothing
	local lit: any = {} -- UIGradient -> its colours, for a change of the theme
	local WHITE = Color3.new(1, 1, 1)
	local function grey(v)
		return Color3.new(v, v, v)
	end
	local function ramp(...) -- 0, colour, 0.5, colour, 1, colour
		local points, args = {}, { ... }
		for i = 1, #args, 2 do
			table.insert(points, ColorSequenceKeypoint.new(args[i], args[i + 1]))
		end
		return ColorSequence.new(points)
	end
	local function veil(...) -- the same for the transparency
		local points, args = {}, { ... }
		for i = 1, #args, 2 do
			table.insert(points, NumberSequenceKeypoint.new(args[i], args[i + 1]))
		end
		return NumberSequence.new(points)
	end
	local SHADES: any = {
		glass = { 90, function()
			return ramp(0, WHITE, 1, grey(0.8))
		end },
		edge = { 90, function()
			return ramp(0, WHITE, 0.35, grey(0.62), 1, grey(0.5))
		end },
		fade = { 90, function()
			return ramp(0, WHITE, 1, grey(0.42))
		end },
		beam = { 0, function()
			return ramp(0, H.colors.shift, 0.85, WHITE, 1, WHITE)
		end },
		button = { 20, function()
			return ramp(0, WHITE:Lerp(H.colors.shift, 0.6), 0.45, WHITE, 1, WHITE:Lerp(H.colors.shift, 0.35))
		end },
		ray = { 0, function()
			local dim = grey(0.3)
			return ramp(0, dim, 0.3, dim, 0.5, WHITE, 0.7, dim, 1, dim)
		end },
		cloud = { 90, nil, veil(0, 0.84, 1, 1) },
		cursor = { 0, nil, veil(0, 0.56, 0.5, 0.82, 1, 0.93) },
		sheen = { 0, nil, veil(0, 1, 0.35, 1, 0.5, 0.55, 0.65, 1, 1, 1) },
	}
	table.insert(cleaners, function()
		table.clear(lit)
	end)
	H.ramp, H.veil, H.grey = ramp, veil, grey -- for the styles
	function H.shade(parent, kind, rotation): any
		raise()
		local s = SHADES[kind]
		local own = H.look.shades and H.look.shades[kind]
		if own == false then -- plain: no change of the colour, and a light that is not there
			s = { 0, function()
				return ramp(0, WHITE, 1, WHITE)
			end, s[3] and veil(0, 1, 1, 1) or nil }
		elseif own then
			s = own
		end
		local g: any = Instance.new("UIGradient")
		g.Name = "Shade"
		g.Rotation = rotation or s[1]
		if s[2] then
			g.Color = s[2]()
			lit[g] = s[2]
		end
		if s[3] then
			g.Transparency = s[3]
		end
		g.Parent = parent
		return g
	end
	-- what moves for as long as the farm works: the light around the window, the one in the big bar, the ring of the status dot.
	-- The engine does the moving, the script only starts and stops it: at STOP, in the small bar, with "Reduce motion" everything stands still
	local loops: any = {}
	function H.loop(inst, seconds, rest, goal, pause, first) -- rest = how it looks when it stands still, first = where every round begins when that is something else
		for k, v in rest do
			inst[k] = v
		end
		local how = TweenInfo.new(seconds, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false, pause or 0)
		table.insert(loops, { inst = inst, rest = rest, goal = goal, how = how, first = first, on = false })
	end
	table.insert(cleaners, function()
		for _, l in loops do
			if l.tween then
				l.tween:Cancel()
			end
		end
		table.clear(loops)
	end)
	function H.alight(yes)
		yes = yes == true and not H.calm()
		for i = #loops, 1, -1 do
			local l = loops[i]
			if l.inst.Parent == nil then -- its page was built again
				table.remove(loops, i)
			elseif l.on ~= yes then
				l.on = yes
				if yes then
					for k, v in l.first or {} do
						l.inst[k] = v
					end
					l.tween = Ctx.TweenService:Create(l.inst, l.how, l.goal)
					l.tween:Play()
				else
					l.tween:Cancel()
					l.tween = nil
					for k, v in l.rest do
						l.inst[k] = v
					end
				end
			end
		end
	end
	function H.glowDot(dot): any -- a status dot with a ring that spreads. Returns the ring, its colour is set like the one of the dot
		local ring = new("Frame", { Name = "Ring", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(8, 8), BackgroundTransparency = 1, Parent = dot }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		H.loop(ring, 1.8, { Size = UDim2.fromOffset(8, 8), BackgroundTransparency = 1 }, { Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1 }, 0.3, { BackgroundTransparency = 0.35 })
		return ring
	end
	-- a soft shadow around the window. It is no child of the window, which clips; it follows place, size and scale
	function H.halo(panel, scaler, radius): any
		local back = box({ Name = "Halo", ZIndex = 0, Parent = panel.Parent })
		for i = 1, H.look.halo == false and 0 or 9 do
			new("Frame", { Name = "H" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 4), Size = UDim2.new(1, i * 5, 1, i * 5), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.945, Parent = back }, { corner(radius + math.floor(i * 2.5)) })
		end
		local function follow()
			local s, at, size = scaler.Scale, panel.Position, panel.Size
			if not at or not size then
				return
			end
			put(back, "Position", at)
			put(back, "Size", UDim2.new(size.X.Scale, size.X.Offset * s, size.Y.Scale, size.Y.Offset * s))
			put(back, "Visible", panel.Visible)
		end
		for _, prop in { "Position", "Size", "Visible" } do
			H.bind(panel:GetPropertyChangedSignal(prop), follow)
		end
		H.bind(scaler:GetPropertyChangedSignal("Scale"), follow)
		follow()
		H.follow = follow -- the refresh calls it too, so the shadow is never left behind
		return back
	end

	function relight(gone) -- gone = this one was removed
		if gone then
			lit[gone] = nil
			return
		end
		for g, paint in lit do
			g.Color = paint()
		end
	end

	-- texts. TextSize is the line height: Builder Sans letters are 1/1.26 of it, so 18 looks like 14 px elsewhere
	local MEDIUM, BOLD, HEAVY = Enum.Font.BuilderSansMedium, Enum.Font.BuilderSansBold, Enum.Font.BuilderSansExtraBold
	H.FONT, H.BOLD, H.HEAVY = MEDIUM, BOLD, HEAVY
	-- the wide cut of the same family, for titles and big numbers. It comes with the player, not from the web; without it they are Builder Sans
	local WIDER: any = nil
	pcall(function()
		WIDER = Font.new("rbxasset://fonts/families/BuilderExtended.json", Enum.FontWeight.Bold)
	end)
	H.WIDE = WIDER
	local STYLES: any = {}
	function H.useStyle(id) -- before the window is built. An unknown name gives the first look
		H.look = H.styles[1]
		for _, d in H.styles do
			if d.id == id then
				H.look = d
			end
		end
		local f = H.look.fonts or {}
		MEDIUM, BOLD, HEAVY = f.body or Enum.Font.BuilderSansMedium, f.bold or f.body or Enum.Font.BuilderSansBold, f.heavy or f.bold or Enum.Font.BuilderSansExtraBold
		H.FONT, H.BOLD, H.HEAVY = MEDIUM, BOLD, HEAVY
		H.WIDE = f.wide == nil and WIDER or f.wide or nil
		STYLES = {
			title = { BOLD, 22, "text", true },
			heading = { BOLD, 18, "text" },
			body = { MEDIUM, 18, "text" },
			small = { MEDIUM, 16, "soft" },
			number = { HEAVY, 26, "text", true },
			label = { BOLD, 14, "soft", true },
		}
		for name, t in H.look.texts or {} do
			local base = STYLES[name]
			STYLES[name] = { t.font or base[1], t.size or base[2], t.color or base[3], t.wide == nil and base[4] or t.wide }
		end
		readTheme()
	end
	H.useStyle(nil)
	local LEFT, RIGHT, CENTER = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center
	-- without a Size the text fills the width and grows downwards; with one it is cut at the end
	function H.text(parent, style, props): any
		local s = STYLES[style] or STYLES.body
		local p: any = props and table.clone(props) or {}
		p.Text = p.Text or ""
		if s[4] and H.WIDE and p.Font == nil then
			p.FontFace = p.FontFace or H.WIDE
		else
			p.Font = p.Font or s[1]
		end
		p.TextSize = p.TextSize or s[2]
		p.TextColor3 = p.TextColor3 or s[3]
		p.BackgroundTransparency = p.BackgroundTransparency or 1
		p.TextXAlignment = p.TextXAlignment or LEFT
		if p.Size == nil or p.AutomaticSize then
			p.Size = p.Size or UDim2.new(1, 0, 0, p.TextSize)
			p.TextWrapped = true
			p.AutomaticSize = p.AutomaticSize or Enum.AutomaticSize.Y
			p.TextYAlignment = p.TextYAlignment or Enum.TextYAlignment.Top
		elseif not p.TextWrapped then
			p.TextTruncate = p.TextTruncate or Enum.TextTruncate.AtEnd
		end
		p.Parent = parent
		local label = new("TextLabel", p)
		if H.look.text then
			H.look.text(label, style)
		end
		return label
	end
	local text = H.text

	-- icons from plain frames on a 16 px grid, { x, y, w, h, corner?, ring?, turned? }. Only "close" is turned: scroll areas do not clip turned frames
	local function steps(x, y, n, dx, dy) -- a 45 degree line
		local o = {}
		for i = 0, n - 1 do
			o[i + 1] = { x + i * dx, y + i * dy, 2, 2 }
		end
		return o
	end
	local function join(...)
		local o = {}
		for _, t in { ... } do
			for _, r in t do
				table.insert(o, r)
			end
		end
		return o
	end
	local PEAK = { { 7, 2, 2, 1 }, { 6, 3, 4, 1 }, { 5, 4, 6, 1 }, { 4, 5, 8, 1 }, { 3, 6, 10, 1 } }
	local ICONS: any = { -- tabs by their id; Gem Ring Drop Castle Gift are spare ones for the tabs of a game
		Home = join(PEAK, { { 2, 7, 12, 1 }, { 3, 8, 4, 6 }, { 9, 8, 4, 6 }, { 7, 8, 2, 2 } }),
		Progress = { { 2, 9, 3, 5, 1 }, { 6.5, 6, 3, 8, 1 }, { 11, 2, 3, 12, 1 } },
		Farming = { { 2, 2, 5, 5, 1 }, { 9, 2, 5, 5, 1 }, { 2, 9, 5, 5, 1 }, { 9, 9, 5, 5, 1 } },
		Upgrades = join(PEAK, { { 6, 7, 4, 7, 1 } }),
		Resets = { { 2, 4, 9, 2 }, { 11, 2, 1, 6 }, { 12, 3, 1, 4 }, { 13, 4, 1, 2 }, { 5, 10, 9, 2 }, { 4, 8, 1, 6 }, { 3, 9, 1, 4 }, { 2, 10, 1, 2 } },
		Gem = { { 7, 1, 2, 14 }, { 6, 2, 4, 12 }, { 5, 3, 6, 10 }, { 4, 4, 8, 8 }, { 3, 5, 10, 6 }, { 2, 6, 12, 4 } },
		Ring = { { 2, 2, 12, 12, 6, 2 }, { 6, 6, 4, 4, 2 } },
		Drop = { { 7, 1, 2, 4 }, { 6, 3, 4, 4 }, { 5, 5, 6, 4 }, { 3, 6, 10, 9, 5 } },
		Castle = { { 2, 2, 3, 4 }, { 6.5, 2, 3, 4 }, { 11, 2, 3, 4 }, { 2, 6, 12, 3 }, { 2, 9, 4, 5 }, { 10, 9, 4, 5 } },
		Items = { { 5, 1, 6, 6, 3, 2 }, { 2, 5, 12, 9, 2 } },
		Rewards = { { 5, 2, 6, 7, 3 }, { 4, 2, 8, 3 }, { 2, 3, 12, 3, 1.5, 1 }, { 7, 8, 2, 4 }, { 4, 12, 8, 2, 1 } },
		Gift = { { 2, 5, 5, 3, 1 }, { 9, 5, 5, 3, 1 }, { 3, 9, 4, 5, 1 }, { 9, 9, 4, 5, 1 }, { 4, 2, 3, 2, 1 }, { 9, 2, 3, 2, 1 } },
		Teleports = { { 3, 1, 10, 10, 5, 3 }, { 5, 10, 6, 1 }, { 6, 11, 4, 2 }, { 7, 13, 2, 2 } },
		Players = { { 3, 3, 5, 5, 2.5 }, { 0.5, 9, 10, 5, 2.5 }, { 10, 4, 4, 4, 2 }, { 11.5, 9, 4, 4, 2 } },
		Player = { { 5, 2, 6, 6, 3 }, { 2, 9, 12, 5, 2.5 } },
		Visuals = { { 1, 4, 14, 8, 4, 2 }, { 6, 6, 4, 4, 2 } },
		Server = { { 2, 3, 8, 4, 1 }, { 11, 3, 3, 4, 1 }, { 2, 9, 8, 4, 1 }, { 11, 9, 3, 4, 1 } },
		Interface = { { 1, 4, 14, 2, 1 }, { 9, 2, 3, 6, 1.5 }, { 1, 10, 14, 2, 1 }, { 4, 8, 3, 6, 1.5 } },
		Profiles = { { 2, 2, 12, 12, 2, 2 }, { 5, 3, 6, 3 }, { 5, 9, 6, 4 } },
		Log = { { 2, 3, 12, 2, 1 }, { 2, 7, 8, 2, 1 }, { 2, 11, 10, 2, 1 } },
		tab = { { 2, 2, 12, 12, 3, 2 }, { 6, 6, 4, 4, 1 } }, -- for a tab without an icon of its own
		search = join({ { 1, 1, 10, 10, 5, 2 } }, steps(9, 9, 5, 1, 1)),
		menu = { { 2, 3, 12, 2, 1 }, { 2, 7, 12, 2, 1 }, { 2, 11, 12, 2, 1 } },
		minus = { { 3, 7, 10, 2, 1 } },
		plus = { { 3, 7, 10, 2, 1 }, { 7, 3, 2, 10, 1 } },
		close = { { 1.5, 7, 13, 2, 1, false, 45 }, { 1.5, 7, 13, 2, 1, false, -45 } },
		down = join(steps(4, 6, 4, 1, 1), steps(10, 6, 3, -1, 1)),
		right = join(steps(5, 3, 5, 1, 1), steps(5, 11, 4, 1, -1)),
		tick = join(steps(4, 7, 3, 1, 1), steps(7, 8, 4, 1, -1)), -- the same inside a disc of 16 px
		check = join(steps(2, 7, 4, 1, 1), steps(6, 9, 7, 1, -1)),
		info = { { 7, 2, 2, 2, 1 }, { 7, 6, 2, 8, 1 } },
		warn = { { 7, 2, 2, 8, 1 }, { 7, 12, 2, 2, 1 } },
		play = { { 4, 2, 2, 12 }, { 6, 3, 2, 10 }, { 8, 4, 2, 8 }, { 10, 5, 1, 6 }, { 11, 6, 1, 4 }, { 12, 7, 1, 2 } },
		stop = { { 3, 3, 10, 10, 2 } },
		grip = { { 11, 11, 2, 2, 1 }, { 7, 11, 2, 2, 1 }, { 11, 7, 2, 2, 1 } },
	}
	H.ICONS = ICONS
	-- props may hold tone (name of a colour) and px (size). Returns the frame and tint(name of a colour)
	function H.icon(parent, name, props): (any, any)
		local p: any = props and table.clone(props) or {}
		local tone, scale = p.tone or "soft", (p.px or 16) / 16
		p.tone, p.px = nil, nil
		p.Name = p.Name or "Icon"
		p.Size = UDim2.fromOffset(16 * scale, 16 * scale)
		p.Parent = parent
		local holder = box(p)
		local parts: any = {}
		for _, r in ICONS[name] or ICONS.info do
			local ring = r[6] or nil
			local cut = ring or 0 -- the stroke of a ring lies outside its frame
			local f = new("Frame", {
				Position = UDim2.fromOffset((r[1] + cut) * scale, (r[2] + cut) * scale),
				Size = UDim2.fromOffset((r[3] - 2 * cut) * scale, (r[4] - 2 * cut) * scale),
				BackgroundTransparency = ring and 1 or 0,
			}, r[5] and { corner(math.max(0, r[5] - cut) * scale) } or nil)
			if r[7] then
				f.Rotation = r[7]
			end
			if ring then
				table.insert(parts, { new("UIStroke", { Thickness = ring * scale, Parent = f }), "Color" })
			else
				table.insert(parts, { f, "BackgroundColor3" })
			end
			f.Parent = holder
		end
		local function tint(colorName, seconds)
			for _, part in parts do
				color(part[1], part[2], colorName, seconds)
			end
		end
		tint(tone)
		return holder, tint
	end
	function H.tabIcon(id, name): string -- name = the fourth field of a tab in Logic.TABS, for example "Gem"
		return ICONS[name or ""] and name or ICONS[id] and id or "tab"
	end
	function H.logo(parent, px): any -- a plate with the first letter of the game: drawn, so it needs no picture of anybody
		local f = new("Frame", { Name = "Logo", Size = UDim2.fromOffset(px, px), BackgroundColor3 = "accent", Parent = parent }, { corner(math.floor(px * 0.3)) })
		H.shade(f, "button", 45)
		H.text(f, "body", { Name = "Letter", Text = Logic.hubLetter(Ctx.GAME.name), Font = H.HEAVY, TextSize = math.floor(px * 0.9), TextColor3 = "onAccent", TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None, Size = UDim2.fromScale(1, 1) })
		return f
	end

	-- hover and press for anything that can be clicked: rest, hover and press are names of colours, rest = nil is see-through
	function H.react(b, rest, hover, press): any
		local over, down = false, false
		local api: any = { rest = rest, hover = hover, press = press, off = false }
		function api.paint()
			local name = not api.off and (down and api.press or over and api.hover) or api.rest
			if name then
				color(b, "BackgroundColor3", name, 0.12)
			end
			H.move(b, "BackgroundTransparency", name and 0 or 1, 0.12)
		end
		on(b, "MouseEnter", function()
			over = true
			api.paint()
		end)
		on(b, "MouseLeave", function()
			over, down = false, false
			api.paint()
		end)
		on(b, "MouseButton1Down", function()
			down = true
			api.paint()
		end)
		on(b, "MouseButton1Up", function()
			down = false
			api.paint()
		end)
		if not rest then
			color(b, "BackgroundColor3", hover)
		end
		api.paint()
		return api
	end

	local LOOKS: any = { accent = { "accent", "accentHover", "accentPress", "onAccent" }, plain = { "raised", "raisedHover", "raisedPress", "text" }, danger = { "danger", "dangerHover", "dangerPress", "bad" } }
	-- { text, style = "accent" | "plain" | "danger", fn, confirm, Size, Position, ... }. fn runs in its own thread, a text it returns is shown.
	-- Returns the button and its state: state.style(name), state.label(text)
	function H.button(parent, o): (any, any)
		local props: any = {}
		for k, v in o do
			if string.match(k, "^%u") then
				props[k] = v
			end
		end
		local label = o.text or props.Text or ""
		props.Name = props.Name or "Button"
		props.Text = label
		props.Font = props.Font or BOLD
		props.TextSize = props.TextSize or 18
		props.AutoButtonColor = false
		props.Size = props.Size or UDim2.new(1, 0, 0, 36)
		props.Parent = parent
		local b = new("TextButton", props, { corner(o.corner or 9) })
		local state = H.react(b, "raised", "raisedHover", "raisedPress")
		local shine = H.shade(b, "button")
		on(b, "MouseEnter", function() -- the light runs over it once
			if shine.Enabled then
				H.place(shine, "Offset", Vector2.new(-0.6, 0))
				H.move(shine, "Offset", Vector2.new(0, 0), 0.5)
			end
		end)
		local look = o.style or "plain"
		local shown: any = nil
		local function dress(name)
			if name ~= shown then
				shown = name
				local c = LOOKS[name] or LOOKS.plain
				state.rest, state.hover, state.press = c[1], c[2], c[3]
				color(b, "TextColor3", c[4])
				put(shine, "Enabled", name == "accent")
				state.paint()
			end
		end
		local asked: any = nil
		function state.style(name)
			look = name
			if not asked then
				dress(name)
			end
		end
		function state.label(t)
			label = t
			if not asked then
				put(b, "Text", t)
			end
		end
		dress(look)
		local function calm()
			asked = nil
			b.Text = label
			dress(look)
		end
		on(b, "Activated", function()
			if state.off then
				return
			elseif o.confirm and not asked then -- the second click within 3 s counts
				local mine = {}
				asked = mine
				b.Text = "Sure?"
				dress("danger")
				task.delay(3, function()
					if asked == mine and H.alive then
						guard("panel button", calm)
					end
				end)
				return
			elseif asked then
				calm()
			end
			if o.fn then
				task.spawn(function()
					local tone: any = nil -- fn may return the kind as a second value. A green tick would call every refusal a success
					local said = guard("button " .. tostring(o.name or label), function()
						local answer, kind = o.fn()
						tone = kind
						return answer
					end)
					if type(said) == "string" and said ~= "" then
						H.answer(said, tone or "info")
					end
				end)
			end
		end)
		return b, state
	end

	-- a progress bar: returns set(0..1, colour?) and the frame
	function H.bar(parent, props): (any, any)
		local p: any = props and table.clone(props) or {}
		local cells = p.Cells -- a number: the bar is cut into that many cells, and a light runs through it while the farm works
		p.Cells = nil
		p.Name = p.Name or "Bar"
		p.Size = p.Size or UDim2.new(1, 0, 0, 6)
		p.BackgroundColor3 = p.BackgroundColor3 or "raised"
		p.Parent = parent
		local track = new("Frame", p, { corner(3) })
		local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = "accent", Parent = track }, { corner(3) })
		local beam = H.shade(fill, "beam")
		if cells then
			local light = new("Frame", { Name = "Light", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0, Parent = fill }, { corner(3) })
			H.loop(H.shade(light, "sheen"), 2.2, { Offset = Vector2.new(-1, 0) }, { Offset = Vector2.new(1, 0) }, 0.6)
			for i = 1, cells - 1 do
				new("Frame", { Name = "Cut" .. i, Position = UDim2.new(i / cells, -1, 0, 0), Size = UDim2.new(0, 2, 1, 0), BackgroundColor3 = "card", ZIndex = 3, Parent = track })
			end
		end
		return function(share, tone)
			put(beam, "Enabled", tone == nil or tone == "accent")
			share = tonumber(share) or 0
			share = share == share and math.clamp(share, 0, 1) or 0
			H.move(fill, "Size", UDim2.fromScale(math.floor(share * 500) / 500, 1), 0.35)
			color(fill, "BackgroundColor3", tone or "accent")
		end, track
	end

	-- cards and rows -----------------------------------------------------------------------------------
	function H.rim(): any -- the border of a card, lit from above
		local s = stroke("edge")
		H.shade(s, "edge")
		return s
	end
	local TALL = UserInputService.TouchEnabled == true and 36 or 32 -- height of buttons and lists in a row
	local EDGE = 14 -- from the edge of a card to its text; the rows themselves stand 4 px inside, for their round hover plate
	-- returns the frame for the rows; its Parent is the card
	function H.card(parent, title, order): any
		local card = new("Frame", {
			Name = tostring(title or "Card"),
			LayoutOrder = order or 0,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = "card",
			Visible = true,
			Parent = parent,
		}, { corner(13), H.rim(), list(0) })
		H.shade(card, "glass")
		if title and title ~= "" then
			pad(EDGE).Parent = text(card, "heading", { Name = "Title", Text = title, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 42), TextYAlignment = Enum.TextYAlignment.Center })
		end
		return box({ Name = "Rows", LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card }, { list(0), pad(4, 0, 4, 4) })
	end
	local made = 0
	-- { title, hint, order, name, width = room for the control on the right, tall = the control is a button or a field, click = the whole row is a button,
	-- indent }. Returns the row, the frame on the right, and a table with title, hint and texts
	function H.row(card, o): (any, any, any)
		made += 1
		local width = o.width or 0
		local indent = EDGE - 4 + (o.indent and 14 or 0)
		local row = new(o.click and "TextButton" or "Frame", {
			Name = tostring(o.name or o.title or "Row"),
			LayoutOrder = o.order or made,
			Size = UDim2.new(1, 0, 0, 44),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Visible = true,
			Parent = card,
		}, { corner(8) })
		if o.click then
			row.Text = ""
			row.AutoButtonColor = false
		end
		new("Frame", { Name = "Hairline", Position = UDim2.fromOffset(EDGE - 4, 0), Size = UDim2.new(1, -2 * (EDGE - 4), 0, 1), BackgroundColor3 = "line", Parent = row })
		local hinted = o.hint ~= nil and o.hint ~= ""
		local top = o.tall and 6 or hinted and 10 or 13
		local texts = box({ Name = "Texts", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = row }, {
			list(o.tall and 4 or 2),
			pad(indent, top, EDGE - 4, o.tall and not hinted and 6 or 11),
		})
		local room = width > 0 and width + 10 or 0
		local parts: any = { texts = texts, top = top }
		if o.title then
			parts.title = text(texts, "body", { Name = "Title", Text = o.title, LayoutOrder = 1, Size = UDim2.new(1, -room, 0, o.tall and TALL or 18), AutomaticSize = Enum.AutomaticSize.Y, TextYAlignment = Enum.TextYAlignment.Center })
		end
		if hinted then
			parts.hint = text(texts, "small", { Name = "Hint", Text = o.hint, LayoutOrder = 2, Size = UDim2.new(1, o.tall and 0 or -room, 0, 16), AutomaticSize = Enum.AutomaticSize.Y })
		end
		local right = box({ Name = "Right", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -(EDGE - 4), 0, o.tall and 6 or hinted and 16 or 11), Size = UDim2.fromOffset(width, o.tall and TALL or 22), Visible = width > 0, Parent = row })
		if o.indent then
			new("Frame", { Name = "Branch", Position = UDim2.fromOffset(EDGE, top + (o.tall and TALL / 2 - 7 or 2)), Size = UDim2.fromOffset(2, 14), BackgroundColor3 = "off", Parent = row }, { corner(1) })
		end
		return row, right, parts
	end

	-- what a page paints every half second: everything made by H.stat and H.control while the page is built
	local making: any = nil
	function H.collect(paints, fn, ...): any -- 97_ui builds a page inside this
		local before = making
		making = paints
		local ok, v = pcall(fn, ...)
		making = before
		if not ok then
			error(v, 0)
		end
		return v
	end
	local function live(fn)
		if making then
			table.insert(making, fn)
		end
		guard("panel first paint", fn)
	end

	-- a live line: soft name on the left, the value on the right. fn() -> text, name of a colour or nil
	function H.stat(card, title, fn, order): any
		local titled = title ~= nil and title ~= ""
		local row, _, parts = H.row(card, { title = titled and title or nil, order = order, name = titled and title or "Info" })
		if titled then
			color(parts.title, "TextColor3", "soft")
			parts.title.Size = UDim2.new(0.42, -10, 0, 18)
		end
		local value: any
		local share: any = nil
		local function split(v) -- the longer of the two gets more room
			local s = titled and math.clamp(math.ceil(#v / (#v + #title) * 5) / 5, 0.4, 0.6) or 1
			if #v > 24 then
				s = titled and 0.6 or 1
			elseif titled and #v <= 6 then
				s = 0.25
			end
			if titled and s ~= share then
				share = s
				put(parts.title, "Size", UDim2.new(1 - s, -10, 0, 18))
				put(value, "Position", UDim2.fromScale(1 - s, 0))
				put(value, "Size", UDim2.new(s, -(EDGE - 4), 0, 43))
			end
		end
		value = text(row, "body", {
			Name = "Value",
			Position = UDim2.new(titled and 0.42 or 0, titled and 0 or EDGE - 4, 0, 0),
			Size = UDim2.new(titled and 0.58 or 1, titled and -(EDGE - 4) or -2 * (EDGE - 4), 0, 43),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextXAlignment = titled and RIGHT or LEFT,
		})
		pad(0, 13, 0, 12).Parent = value
		local name = "row " .. tostring(title or "info")
		local function paint()
			local v, tone = nil, nil
			guard(name, function()
				v, tone = fn()
			end)
			local shown = (v == nil or v == "") and "-" or tostring(v)
			split(shown)
			put(value, "Text", shown)
			color(value, "TextColor3", tone or "text")
		end
		live(paint)
		return { row = row, value = value, paint = paint }
	end

	-- the list above everything: one for all dropdowns ------------------------------------------------------
	local pop: any = nil
	table.insert(cleaners, function()
		pop, H.popup = nil, nil
	end)
	local LINE_H = UserInputService.TouchEnabled == true and 40 or 36
	local function buildPopup()
		local layer = new("TextButton", { Name = "Popup", Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 50, Parent = H.screen })
		local frame = new("Frame", { Name = "List", BackgroundColor3 = "float", Active = true, Parent = layer }, { corner(10), stroke("off") })
		local scaler = new("UIScale", { Scale = 1, Parent = frame })
		local field = new("TextBox", {
			Name = "Search",
			Position = UDim2.fromOffset(6, 6),
			Size = UDim2.new(1, -12, 0, 34),
			BackgroundColor3 = "raised",
			Font = MEDIUM,
			TextSize = 18,
			TextColor3 = "text",
			PlaceholderText = "Search",
			PlaceholderColor3 = "soft",
			Text = "",
			ClearTextOnFocus = false,
			TextXAlignment = LEFT,
			Parent = frame,
		}, { corner(7), pad(10) })
		local all = H.button(frame, { Name = "All", text = "All", Size = UDim2.new(0.5, -9, 0, 34), corner = 7 })
		local none = H.button(frame, { Name = "None", text = "None", Size = UDim2.new(0.5, -9, 0, 34), corner = 7 })
		local scroll = new("ScrollingFrame", {
			Name = "Scroll",
			BackgroundTransparency = 1,
			CanvasSize = UDim2.fromOffset(0, 0),
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = "off",
			Parent = frame,
		})
		local empty = text(frame, "small", { Name = "Empty", Text = "Nothing found", TextXAlignment = CENTER, Size = UDim2.new(1, 0, 0, 36), Visible = false })
		pop = { layer = layer, frame = frame, scaler = scaler, search = field, all = all, none = none, scroll = scroll, empty = empty, lines = {}, open = nil }
		H.popup = pop
		on(layer, "Activated", function()
			H.closeList()
		end)
		for b, yes in { [all] = true, [none] = false } do
			on(b, "Activated", function()
				if pop.open and pop.open.setAll then
					pop.open.setAll(yes)
					pop.paint()
				end
			end)
		end
		local function line(i)
			local w = pop.lines[i]
			if not w then
				w = {}
				w.button = new("TextButton", { Name = "Line" .. i, Text = "", AutoButtonColor = false, Position = UDim2.fromOffset(6, (i - 1) * LINE_H), Size = UDim2.new(1, -12, 0, LINE_H - 2), Visible = true, Parent = scroll }, { corner(7) })
				w.react = H.react(w.button, nil, "raised", "raisedPress")
				w.text = text(w.button, "body", { Name = "Text", Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -40, 1, 0) })
				w.note = text(w.button, "small", { Name = "Note", TextXAlignment = RIGHT, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.new(0.35, 0, 1, 0), Visible = false })
				w.tick, w.tint = H.icon(w.button, "check", { Name = "Tick", tone = "accent", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, LINE_H / 2 - 9) })
				on(w.button, "Activated", function()
					local o, v = pop.open, w.value
					if o and v ~= nil then
						if not o.many then
							H.closeList()
						end
						o.pick(v)
						pop.paint()
					end
				end)
				pop.lines[i] = w
			end
			return w
		end
		function pop.paint()
			local o = pop.open
			if not o then
				return
			end
			local query, n = field.Visible and tostring(field.Text or "") or "", 0
			for _, v in o.values do
				if n < 60 and Logic.uiMatch(query, v[2] .. " " .. tostring(v[3] or "")) then
					n += 1
					local w = line(n)
					w.value = v[1]
					local yes = o.has ~= nil and o.has(v[1]) == true
					put(w.button, "Visible", true)
					put(w.text, "Text", v[2])
					put(w.text, "Size", UDim2.new(1, v[3] and -94 or -40, 1, 0)) -- a note is the name of a tab, at most 70 px
					put(w.note, "Text", v[3] or "")
					put(w.note, "Visible", v[3] ~= nil)
					color(w.text, "TextColor3", (yes or not o.many) and "text" or "soft")
					put(w.text, "Font", yes and not o.many and BOLD or MEDIUM)
					put(w.tick, "Visible", yes)
				end
			end
			for i = n + 1, #pop.lines do
				put(pop.lines[i].button, "Visible", false)
			end
			put(empty, "Visible", n == 0)
			put(empty, "Position", UDim2.fromOffset(0, pop.head))
			put(scroll, "CanvasSize", UDim2.fromOffset(0, n * LINE_H))
			local h = pop.head + math.clamp(n, 1, pop.max) * LINE_H + 4
			put(frame, "Size", UDim2.fromOffset(pop.width, h))
			pop.settle(h)
		end
		H.bind(field:GetPropertyChangedSignal("Text"), function()
			guard("panel list", pop.paint)
		end)
	end
	-- { values = { { value, label, note? } }, has(value), pick(value), many, setAll(bool), closed(), width, search = false }
	function H.openList(anchor, o)
		if not H.screen then
			return
		elseif not pop then
			buildPopup()
		end
		local scale = H.scale or 1
		pop.open, pop.anchor = o, anchor
		pop.search.Text = ""
		put(pop.scaler, "Scale", scale)
		local searching = o.search ~= false and #o.values >= 9
		put(pop.search, "Visible", searching)
		put(pop.all, "Visible", o.setAll ~= nil)
		put(pop.none, "Visible", o.setAll ~= nil)
		put(pop.all, "Position", UDim2.fromOffset(6, searching and 44 or 6))
		put(pop.none, "Position", UDim2.new(0.5, 3, 0, searching and 44 or 6))
		pop.head = 6 + (searching and 38 or 0) + (o.setAll and 38 or 0)
		put(pop.scroll, "Position", UDim2.fromOffset(0, pop.head))
		put(pop.scroll, "Size", UDim2.new(1, -2, 1, -pop.head - 4))
		put(pop.scroll, "CanvasPosition", Vector2.new(0, 0))
		local at, size, origin, room = anchor.AbsolutePosition, anchor.AbsoluteSize, pop.layer.AbsolutePosition, pop.layer.AbsoluteSize
		local known = at and size and origin and room and room.X > 0 and true or false
		pop.width = math.max(o.width or 196, known and math.floor(size.X / scale) or 0)
		pop.max = known and math.clamp(math.floor((room.Y / scale - 16 - pop.head) / LINE_H), 2, 8) or 8
		function pop.settle(h)
			if known then -- below the control, above it when there is no room
				local w = pop.width * scale
				local x = math.clamp(at.X + size.X - w - origin.X, 8, math.max(8, room.X - w - 8))
				local y = at.Y + size.Y + 6 - origin.Y
				if y + h * scale > room.Y - 8 then
					local above = at.Y - origin.Y - 6 - h * scale
					y = above >= 8 and above or math.max(8, room.Y - 8 - h * scale)
				end
				put(pop.frame, "Position", UDim2.fromOffset(math.floor(x), math.floor(y)))
			end
		end
		put(pop.layer, "Visible", true)
		pop.paint()
	end
	function H.closeList()
		if pop and pop.open then
			local o = pop.open
			pop.open = nil
			put(pop.layer, "Visible", false)
			if o.closed then
				o.closed()
			end
		end
	end

	-- controls --------------------------------------------------------------------------------------------------
	local function allowedNow(o) -- false while the switch this one depends on is off
		local key, n = o.needs, 0
		while key and n < 4 do
			if CFG[key] == false then
				return false
			end
			local up = nil
			for _, x in Ctx.options do
				if x.key == key then
					up = x.needs
				end
			end
			key, n = up, n + 1
		end
		return true
	end
	function H.values(o): any
		local v = o.values
		if type(v) == "function" then
			v = guard("list " .. tostring(o.key), v)
		end
		return Logic.hubValues(v)
	end
	local function say(o, what)
		Ctx.log(tostring(o.title) .. what)
	end
	H.allowed = allowedNow
	local rowsOf: any = {} -- key or title -> row, for H.flash
	local needsOf: any = {} -- key or title -> the switch it hangs on
	table.insert(cleaners, function()
		table.clear(rowsOf)
	end)
	-- each maker returns the row, its texts and paint(open); open = false while the option is greyed out
	local KIND: any = {}
	function KIND.toggle(card, o): (any, any, any)
		local row, right, parts = H.row(card, { title = o.title, hint = o.hint, order = o.order, name = o.key, width = 40, click = true, indent = o.needs })
		local plate = H.react(row, nil, "cardHover", "cardPress")
		local track = new("Frame", { Name = "Switch", Size = UDim2.fromOffset(40, 22), Parent = right }, { corner(11) })
		local beam = H.shade(track, "beam")
		local glow = new("UIStroke", { Thickness = 3, Color = "accent", Transparency = 1, Parent = track })
		local knob = new("Frame", { Name = "Knob", Size = UDim2.fromOffset(16, 16), Parent = track }, { corner(8) })
		on(row, "Activated", function()
			if allowedNow(o) then
				local yes = CFG[o.key] ~= true
				Ctx.set(o.key, yes)
				say(o, yes and " on" or " off")
				if yes and o.tells and CFG.HubNotify == false then -- a switch that does nothing but show messages
					H.answer('No message will come: "Show notifications" on the Interface tab is off', "warn", 8)
				end
				H.refresh()
			end
		end)
		return row, parts, function(open)
			local yes = CFG[o.key] == true
			plate.off = not open
			color(track, "BackgroundColor3", not open and "raised" or yes and "accent" or "off", 0.15)
			color(knob, "BackgroundColor3", not open and "faint" or yes and "knob" or "soft", 0.15)
			H.move(knob, "Position", UDim2.fromOffset(yes and 21 or 3, 3), 0.28, true)
			put(beam, "Enabled", yes and open == true)
			H.move(glow, "Transparency", yes and open and 0.8 or 1, 0.2)
		end
	end
	-- a button that shows a value: the closed dropdown and the key picker. SLIM leaves the title room for one line
	local WIDE, SLIM = 132, 108
	local function valueButton(right, arrow): (any, any, any)
		local b = new("TextButton", { Name = "Value", Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), Parent = right }, { corner(8) })
		local react = H.react(b, "raised", "raisedHover", "raisedPress")
		local label = text(b, "body", { Name = "Text", Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, arrow and -30 or -20, 1, 0), TextXAlignment = arrow and LEFT or CENTER })
		local tint: any = nil
		if arrow then
			tint = select(2, H.icon(b, "down", { Name = "Arrow", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, TALL / 2 - 8) }))
		end
		return b, label, function(open)
			react.off = not open
			color(label, "TextColor3", open and "text" or "faint")
			if tint then
				tint(open and "soft" or "faint")
			end
		end
	end
	function KIND.choice(card, o): (any, any, any)
		local widest = 0
		for _, v in H.values(o) do
			widest = math.max(widest, Logic.hubTextWidth(v[2]))
		end
		local long = widest > WIDE - 30 -- a name that would be cut on the right gets a line of its own
		local row, right, parts = H.row(card, { title = o.title, hint = o.hint, order = o.order, name = o.key, width = not long and (widest > SLIM - 30 and WIDE or SLIM) or nil, tall = not long, indent = o.needs })
		if long then
			right = box({ Name = "Area", Size = UDim2.new(1, 0, 0, TALL), Position = UDim2.fromOffset(0, 6), Parent = box({ Name = "Below", LayoutOrder = 3, Size = UDim2.new(1, 0, 0, TALL + 6), Parent = parts.texts }) })
		end
		local b, label, shade = valueButton(right, true)
		on(b, "Activated", function()
			if allowedNow(o) then
				H.openList(b, {
					values = H.values(o),
					has = function(v)
						return CFG[o.key] == v
					end,
					pick = function(v)
						if CFG[o.key] ~= v then
							Ctx.set(o.key, v)
							say(o, ": " .. Logic.hubLabel(H.values(o), v))
							H.refresh()
						end
					end,
				})
			end
		end)
		return row, parts, function(open)
			put(label, "Text", Logic.hubLabel(H.values(o), CFG[o.key]))
			shade(open)
		end
	end
	function KIND.multi(card, o): (any, any, any)
		local row, right, parts = H.row(card, { title = o.title, hint = o.hint, order = o.order, name = o.key, width = SLIM, tall = true, indent = o.needs })
		local b, label, shade = valueButton(right, true)
		local function change(edit)
			local off = type(CFG[o.key]) == "table" and table.clone(CFG[o.key]) or {}
			edit(off)
			Ctx.set(o.key, off)
			H.refresh()
		end
		on(b, "Activated", function()
			if allowedNow(o) then
				local values = H.values(o)
				local before = Logic.hubMulti(values, CFG[o.key])
				H.openList(b, {
					values = values,
					many = true,
					has = function(v)
						return Ctx.allowed(o.key, v)
					end,
					pick = function(v)
						change(function(off)
							off[v] = not off[v] and true or nil
						end)
					end,
					setAll = function(yes)
						change(function(off)
							for _, v in values do
								off[v[1]] = not yes and true or nil
							end
						end)
					end,
					closed = function()
						local after = Logic.hubMulti(values, CFG[o.key])
						if after ~= before then
							say(o, ": " .. after)
						end
					end,
				})
			end
		end)
		return row, parts, function(open)
			put(label, "Text", (Logic.hubMulti(H.values(o), CFG[o.key])))
			shade(open)
		end
	end
	local MOUSE, TOUCH, MOVE = Enum.UserInputType.MouseButton1, Enum.UserInputType.Touch, Enum.UserInputType.MouseMovement
	local sliding: any = nil
	H.keep(UserInputService.InputChanged, function(input)
		if sliding and (input == sliding.input or (sliding.mouse and input.UserInputType == MOVE)) then
			guard("panel slider", sliding.to, input.Position.X)
		end
	end)
	H.keep(UserInputService.InputEnded, function(input)
		if sliding and (input == sliding.input or (sliding.mouse and input.UserInputType == MOUSE)) then
			local s = sliding
			sliding = nil
			guard("panel slider", s.done)
		end
	end)
	function KIND.slider(card, o): (any, any, any)
		local min, max, step = o.min or 0, o.max or 100, o.step or 1
		local row, right, parts = H.row(card, { title = o.title, hint = o.hint, order = o.order, name = o.key, width = 72, tall = true, indent = o.needs })
		local field = new("TextBox", { Name = "Number", Size = UDim2.fromScale(1, 1), BackgroundColor3 = "raised", Font = BOLD, TextSize = 18, TextColor3 = "text", Text = "", ClearTextOnFocus = true, Parent = right }, { corner(8) })
		local area = box({ Name = "Area", LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 26), Active = true, Parent = parts.texts })
		local track = new("Frame", { Name = "Track", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 2), Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = "raised", Parent = area }, { corner(3) })
		local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = "accent", Parent = track }, { corner(3) })
		local knob = new("Frame", { Name = "Knob", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = "text", ZIndex = 2, Parent = track }, { corner(8) })
		local beam = H.shade(fill, "beam")
		local glow = new("UIStroke", { Thickness = 4, Color = "accent", Transparency = 0.8, Parent = knob })
		local typing, held = false, nil :: any
		local function show(v)
			local share = max > min and math.clamp((v - min) / (max - min), 0, 1) or 0
			put(fill, "Size", UDim2.fromScale(share, 1))
			put(knob, "Position", UDim2.new(share, 8 - 16 * share, 0.5, 0)) -- the knob stays inside the track
			if not typing then
				put(field, "Text", Logic.hubNumber(v, o.unit))
			end
		end
		local function set(x)
			local v = Logic.hubSnap(x, min, max, step)
			if v and v ~= CFG[o.key] then
				Ctx.set(o.key, v)
				say(o, ": " .. Logic.hubNumber(v, o.unit))
			end
			H.refresh()
		end
		on(area, "InputBegan", function(input)
			local mouse = input.UserInputType == MOUSE
			if (mouse or input.UserInputType == TOUCH) and allowedNow(o) then
				local at, size = track.AbsolutePosition, track.AbsoluteSize
				if not at or not size or size.X <= 0 then
					return
				end
				if H.scrolling then
					H.scrolling(false) -- the finger moves the knob, not the page
				end
				local s: any = { input = input, mouse = mouse }
				function s.to(x)
					held = Logic.hubSnap(min + math.clamp((x - at.X) / size.X, 0, 1) * (max - min), min, max, step)
					show(held)
				end
				function s.done()
					local v = held
					held = nil
					if H.scrolling then
						H.scrolling(true)
					end
					set(v) -- saved once, when the knob is let go
				end
				sliding = s
				s.to(input.Position.X)
			end
		end)
		on(field, "Focused", function()
			typing = true
		end)
		on(field, "FocusLost", function()
			typing = false
			local v = tonumber((string.match(tostring(field.Text or ""), "%-?%d+%.?%d*")))
			if v and allowedNow(o) then
				set(v)
			end
			show(tonumber(CFG[o.key]) or min)
		end)
		return row, parts, function(open)
			show(held or tonumber(CFG[o.key]) or min)
			put(field, "TextEditable", open)
			color(field, "TextColor3", open and "text" or "faint")
			color(fill, "BackgroundColor3", open and "accent" or "off")
			put(beam, "Enabled", open == true)
			H.move(glow, "Transparency", not open and 1 or held and 0.55 or 0.8, 0.15)
			color(knob, "BackgroundColor3", open and "text" or "faint")
		end
	end
	function KIND.text(card, o): (any, any, any)
		local row, _, parts = H.row(card, { title = o.title, hint = o.hint, order = o.order, name = o.key, indent = o.needs })
		local wrap = box({ Name = "Area", LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 42), Parent = parts.texts })
		local field = new("TextBox", {
			Name = "Field",
			Position = UDim2.fromOffset(0, 6),
			Size = UDim2.new(1, 0, 0, 36),
			BackgroundColor3 = "raised",
			Font = MEDIUM,
			TextSize = 18,
			TextColor3 = "text",
			PlaceholderText = o.placeholder or "Type here",
			PlaceholderColor3 = "soft",
			Text = tostring(CFG[o.key] or ""),
			ClearTextOnFocus = false,
			ClipsDescendants = true,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = LEFT,
			Parent = wrap,
		}, { corner(8), pad(10) })
		local typing, shown = false, CFG[o.key]
		on(field, "Focused", function()
			typing = true
		end)
		on(field, "FocusLost", function()
			typing = false
			local v = tostring(field.Text or "")
			if type(CFG[o.key]) == "string" and v ~= CFG[o.key] and allowedNow(o) then
				shown = v
				Ctx.set(o.key, v)
				say(o, " saved")
				H.refresh()
			end
		end)
		return row, parts, function(open)
			if not typing and CFG[o.key] ~= shown then -- changed from outside: a profile was loaded
				shown = CFG[o.key]
				put(field, "Text", tostring(shown or ""))
			end
			put(field, "TextEditable", open)
			color(field, "TextColor3", open and "text" or "faint")
		end
	end
	function KIND.button(card, o): (any, any, any)
		local row, right, parts = H.row(card, { title = o.title, hint = o.hint, order = o.order, name = o.key or o.title, width = 84, tall = true, indent = o.needs })
		local b, state = H.button(right, {
			text = o.verb or o.text or Logic.hubVerb(o.title, o.tab),
			name = o.title,
			style = o.style,
			confirm = o.confirm,
			Size = UDim2.fromScale(1, 1),
			fn = function(): (any, any)
				local said, kind = nil, nil
				if allowedNow(o) and o.fn then
					said, kind = o.fn()
					H.refresh()
				end
				return said, kind
			end,
		})
		local rest = o.style == "danger" and "bad" or o.style == "accent" and "onAccent" or "text"
		return row, parts, function(open)
			if state.off == open then
				state.off = not open
				state.paint()
				color(b, "TextColor3", open and rest or "faint")
			end
		end
	end
	local picking: any = nil
	local pickedAt = -1
	H.keep(UserInputService.InputBegan, function(input)
		if picking and input.UserInputType == Enum.UserInputType.Keyboard then
			local p = picking
			picking = nil
			pickedAt = os.clock()
			guard("panel key", p, input.KeyCode)
		end
	end)
	function H.picking(): boolean -- true for the press that chooses a key, too: the panel must not hide with it
		return picking ~= nil or os.clock() - pickedAt < 0.05
	end
	function KIND.key(card, o): (any, any, any)
		local row, right, parts = H.row(card, { title = o.title, hint = o.hint, order = o.order, name = o.key, width = WIDE, tall = true, indent = o.needs })
		local b, label, shade = valueButton(right, false)
		local mine: any = nil
		on(b, "Activated", function()
			if not allowedNow(o) then
				return
			elseif picking then -- a second click gives up
				picking = nil
				H.refresh()
				return
			end
			mine = function(code)
				local name = code.Name
				if name == "Backspace" and o.default == "" then
					name = "" -- no key
				end
				local other: any = nil -- one press would do both
				for _, x in Ctx.options do
					if x.kind == "key" and x.key ~= o.key and name ~= "" and CFG[x.key] == name and allowedNow(x) then
						other = x
					end
				end
				if other then
					local tell = (H :: any).answer or H.notify
					tell(("%s is taken: %s. Choose another key"):format(Logic.keyName(name), tostring(other.title)), "warn")
				elseif name ~= "Escape" and name ~= "Unknown" and name ~= "F15" and -- F15 is what anti AFK presses
					 name ~= CFG[o.key] then
					Ctx.set(o.key, name)
					say(o, ": " .. Logic.keyName(name))
				end
				H.refresh()
			end
			picking = mine
			H.refresh()
		end)
		return row, parts, function(open)
			local waiting = mine ~= nil and picking == mine
			put(label, "Text", waiting and "Press a key" or Logic.keyName(CFG[o.key]))
			if waiting then
				color(label, "TextColor3", "accent")
			else
				shade(open)
			end
		end
	end
	local SAID = { good = true, warn = true, bad = true, soft = true, text = true }
	local function said(o): (any, any) -- the text of an "info" and its colour
		local v, tone = nil, nil
		if o.fn then
			v, tone = o.fn()
		end
		if v == nil or v == "" then
			return "-", "soft"
		end
		return v, SAID[tone] and tone or nil
	end
	function KIND.info(card, o): (any, any, any)
		local s = H.stat(card, o.title, function()
			local v, tone = said(o)
			return Logic.hubSaid(v), tone
		end, o.order)
		return s.row, {}, function()
			s.paint()
		end
	end
	-- colours as dots: a choice whose option has swatches = { [value] = Color3 or the name of a colour }
	local function swatches(card, o): (any, any, any)
		local row, _, parts = H.row(card, { title = o.title, hint = o.hint, order = o.order, name = o.key, indent = o.needs })
		local area = box({ Name = "Area", LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 42), Parent = parts.texts })
		local values = H.values(o)
		local dots = {}
		for i, v in values do
			local b = new("TextButton", { Name = tostring(v[1]), Text = "", AutoButtonColor = false, Position = UDim2.new((i - 1) / #values, 0, 0, 6), Size = UDim2.new(1 / #values, 0, 0, 36), BackgroundTransparency = 1, Parent = area })
			new("Frame", { Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundColor3 = o.swatches[v[1]] or "accent", Parent = b }, { corner(9) })
			local ring = box({ Name = "Ring", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(24, 24), Visible = false, Parent = b }, { corner(12), new("UIStroke", { Thickness = 2, Color = "text" }) })
			on(b, "Activated", function()
				if CFG[o.key] ~= v[1] then
					Ctx.set(o.key, v[1])
					say(o, ": " .. v[2])
					H.refresh()
				end
			end)
			dots[i] = { v[1], ring }
		end
		return row, parts, function()
			for _, d in dots do
				put(d[2], "Visible", CFG[o.key] == d[1])
			end
		end
	end

	-- a function of a style in place of one of this file. What the style forgets to hand back is taken from base:
	-- a style for buttons that returns two of three values once broke every page with a button row
	local function instead(over, base, ...): ...any
		local kept: any = nil
		local out: any = table.pack(styled(over, ours(function(...)
			kept = table.pack(base(...))
			return table.unpack(kept, 1, kept.n)
		end), ...))
		if kept then
			for i = 1, kept.n do
				if out[i] == nil then
					out[i] = kept[i]
				end
			end
			out.n = math.max(out.n, kept.n)
		end
		return table.unpack(out, 1, out.n)
	end

	-- draws one option. Returns { row, paint }; paint() brings it up to date and runs by itself while its page is open
	function H.control(card, o): any
		local make = o.swatches and swatches or KIND[o.kind]
		if not make then
			error("unknown kind of option: " .. tostring(o.kind))
		end
		local over = H.look.over and H.look.over[o.swatches and "swatches" or o.kind]
		if over then
			local base = make
			make = function(...)
				return instead(over, base, ...)
			end
		end
		local own = making
		making = nil -- the control paints its parts itself
		local ok, row, parts, inner = pcall(make, card, o)
		making = own
		if not ok then
			error(row, 0)
		end
		local w: any = { row = row, option = o }
		function w.paint()
			local there = o.kind == "button" or o.kind == "info" or CFG[o.key] ~= nil -- a section that could not start has no setting
			local open = allowedNow(o)
			put(row, "Visible", there and open) -- what hangs on a switch comes out once the switch is on: a page shows only what can be used
			if there then
				if parts.title then
					color(parts.title, "TextColor3", open and "text" or "faint")
				end
				if parts.hint then
					color(parts.hint, "TextColor3", open and "soft" or "faint")
				end
				inner(open)
			end
		end
		rowsOf[tostring(o.key or o.title)] = row
		needsOf[tostring(o.key or o.title)] = o.needs
		live(w.paint)
		return w
	end
	-- a card with nothing but live values: a strip over the whole width, the name small and the value below it.
	-- Returns the card and arrange(number of values in a line); the last value takes what is left of its line
	function H.strip(parent, title, options): (any, any)
		local card = new("Frame", { Name = title, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = "card", Parent = parent }, { corner(13), H.rim(), list(0), pad(0, 2, 0, 2) })
		H.shade(card, "glass")
		local lines, cells = {}, {}
		for i, o in options do
			local cell = box({ Name = o.title, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, { corner(8) })
			local rule = new("Frame", { Name = "Rule", Position = UDim2.fromOffset(0, 12), Size = UDim2.fromOffset(1, 34), BackgroundColor3 = "line", Parent = cell })
			local texts = box({ Name = "Texts", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = cell }, { list(2), pad(EDGE, 10, 8, 11) })
			text(texts, "small", { Name = "Title", Text = o.title, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 16) })
			local value = text(texts, "heading", { Name = "Value", LayoutOrder = 2 })
			cells[i] = { cell, rule }
			rowsOf[tostring(o.key or o.title)] = cell
			live(function()
				local v, tone = nil, nil
				guard("row " .. tostring(o.title), function() -- passes on only one value
					v, tone = said(o)
				end)
				put(value, "Text", Logic.hubSaid(v or "-"))
				color(value, "TextColor3", v == nil and "soft" or tone or "text")
			end)
		end
		local across = 0
		return card, function(n)
			if n == across then
				return
			end
			across = n
			for i, c in cells do
				local at, col = (i - 1) // n + 1, (i - 1) % n
				if not lines[at] then
					lines[at] = box({ Name = "Line" .. at, LayoutOrder = at, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card }, { list(0, true) })
				end
				put(c[1], "Parent", lines[at])
				put(c[1], "Size", UDim2.new((i == #cells and n - col or 1) / n, 0, 0, 0))
				put(c[2], "Visible", col > 0)
			end
			for i, l in lines do
				put(l, "Visible", i <= math.ceil(#cells / n))
			end
		end
	end
	function H.rowOf(key): any -- of a setting that is folded away: the row of its switch
		local row = rowsOf[tostring(key)]
		for _ = 1, 4 do
			if row and not row.Visible and needsOf[tostring(key)] then
				key = needsOf[tostring(key)]
				row = rowsOf[tostring(key)]
			end
		end
		return row
	end
	-- a row of small buttons, one of them is on: the parts of a long page. Returns the frame and paint(name)
	function H.segments(parent, names, pick): (any, any)
		local TALL_S = UserInputService.TouchEnabled == true and 38 or 32
		local from, wide, sum = {}, {}, 0 -- of each part, as a share of the bar; six equal parts are too narrow for "Colours" on a phone
		for i, name in names do
			wide[i] = UserInputService.TouchEnabled == true and #names > 4 and math.max(#name, 4) + 3 or 1
			sum += wide[i]
		end
		for i in names do
			wide[i] /= sum
			from[i] = i == 1 and 0 or from[i - 1] + wide[i - 1]
		end
		local bar = new("Frame", { Name = "Segments", Size = UDim2.new(1, 0, 0, TALL_S + 6), BackgroundColor3 = "side", Parent = parent }, { corner(11), stroke("line") })
		local cursor = new("Frame", { Name = "Cursor", Position = UDim2.fromOffset(3, 3), Size = UDim2.new(wide[1], -6, 0, TALL_S), BackgroundColor3 = "raised", Parent = bar }, { corner(8) })
		local parts: any = {}
		for i, name in names do
			local b = new("TextButton", { Name = name, Text = name, Font = BOLD, TextSize = 17, TextColor3 = "soft", BackgroundTransparency = 1, AutoButtonColor = false, Position = UDim2.new(from[i], 3, 0, 3), Size = UDim2.new(wide[i], -6, 0, TALL_S), ZIndex = 2, Parent = bar }, { corner(8) })
			on(b, "Activated", function()
				pick(name)
			end)
			parts[i] = { name = name, button = b }
		end
		return bar, function(now, seconds)
			for i, x in parts do
				color(x.button, "TextColor3", x.name == now and "text" or "soft", 0.15)
				if x.name == now then
					H.move(cursor, "Position", UDim2.new(from[i], 3, 0, 3), seconds or 0.25)
					if wide[i] ~= wide[1] or sum ~= #names then
						H.move(cursor, "Size", UDim2.new(wide[i], -6, 0, TALL_S), seconds or 0.25)
					end
				end
			end
		end, { bar = bar, cursor = cursor, parts = parts }
	end
	local flashed: any = setmetatable({}, { __mode = "k" }) -- how see-through a row was before it lit up
	function H.flash(key): boolean -- shows where a setting is: its row lights up for a moment
		local row = H.rowOf(key)
		if not row then
			return false
		end
		local before = bound[row] and bound[row].BackgroundColor3 or "cardHover"
		flashed[row] = flashed[row] or row.BackgroundTransparency or 1
		color(row, "BackgroundColor3", "tint")
		H.place(row, "BackgroundTransparency", 0)
		task.delay(1.2, function()
			if H.alive then
				guard("panel flash", function()
					H.move(row, "BackgroundTransparency", flashed[row] or 1, 0.2)
					flashed[row] = nil
					task.wait(0.2)
					color(row, "BackgroundColor3", before)
				end)
			end
		end)
		return true
	end

	-- pages and tabs: 97_ui.luau replaces open and refresh once the window stands -------------------------------------
	function H.page(def): any -- { id, build = function(p) ... return { paint = function() end } end }
		H.pages[def.id] = def
		return def
	end
	function H.open(tab, key)
		H.wanted = { tab, key }
	end
	function H.refresh() end
	function H.away(): any -- the built pages that are not open
		return {}
	end

	-- notifications: bottom right, at most three -------------------------------------------------------------------
	local TONES: any = { info = "accent", good = "good", warn = "warn", bad = "bad" }
	local SIGNS = { info = "info", good = "check", warn = "warn", bad = "close" }
	local toasts: any = {}
	local holder: any = nil
	local turn = 0
	table.insert(cleaners, function()
		toasts, holder = {}, nil
		H.screen, H.follow = nil, nil
		function H.refresh() end
		function H.open(tab, key)
			H.wanted = { tab, key }
		end
	end)
	function H.answer(what, kind, seconds) -- to something the player just did: also with the notifications switched off. H.notify does not wait, so nobody sees the change
		local shown = CFG.HubNotify
		CFG.HubNotify = true
		pcall(H.notify, what, kind, seconds)
		CFG.HubNotify = shown
	end
	local function toastCard(): any
		local scale = H.scale or 1
		if not holder then
			holder = box({ Name = "Toasts", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.fromOffset(300, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 60, Parent = H.screen }, { list(8), new("UIScale", { Scale = 1 }) })
		end
		put(holder:FindFirstChildOfClass("UIScale"), "Scale", scale)
		local room = H.screen.AbsoluteSize
		put(holder, "Size", UDim2.fromOffset(room and room.X > 0 and math.min(300, math.floor(room.X / scale) - 24) or 300, 0))
		local free, oldest = nil :: any, nil :: any
		for _, t in toasts do
			if not t.on then
				free = free or t
			elseif not oldest or t.keep < oldest.keep or (t.keep == oldest.keep and t.order < oldest.order) then
				oldest = t
			end
		end
		if free then
			return free
		elseif #toasts >= 3 then
			return oldest
		end
		local t: any = { on = false, keep = 0, order = 0 }
		t.slot = box({ Name = "Toast" .. #toasts + 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false, Parent = holder })
		t.card = new("TextButton", { Name = "Card", Text = "", AutoButtonColor = false, Size = UDim2.new(1, 0, 0, 48), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = "card", Parent = t.slot }, { corner(13), H.rim() })
		t.line = new("Frame", { Name = "Time", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 13, 1, -1), Size = UDim2.new(1, -26, 0, 2), Parent = t.card }, { corner(1) })
		t.disc = new("Frame", { Name = "Disc", Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(24, 24), Parent = t.card }, { corner(12) })
		t.signs = {}
		for kind, name in SIGNS do
			t.signs[kind] = H.icon(t.disc, name, { Name = kind, tone = "side", Position = UDim2.fromOffset(4, 4), Visible = false })
		end
		t.text = text(t.card, "body", { Name = "Text", Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -58, 0, 47), AutomaticSize = Enum.AutomaticSize.Y })
		pad(0, 15, 0, 14).Parent = t.text
		on(t.card, "Activated", function()
			t.on = false
			put(t.slot, "Visible", false)
		end)
		table.insert(toasts, t)
		return t
	end
	function H.notify(what, kind, seconds, must) -- kind: info good warn bad. must = also with the notifications switched off
		if not H.alive or not H.screen or (CFG.HubNotify == false and not must) then
			return
		end
		guard("notification", function()
			local tone = TONES[kind] and kind or "info"
			local stay = seconds or 4
			local t: any = nil
			for _, x in toasts do -- the same text again: it only stays longer
				if x.on and x.text.Text == tostring(what) then
					t = x
				end
			end
			local fresh = t == nil
			t = t or toastCard()
			turn += 1
			local mine = turn
			t.on, t.order, t.keep = true, mine, stay
			put(t.text, "Text", tostring(what))
			color(t.disc, "BackgroundColor3", TONES[tone])
			color(t.line, "BackgroundColor3", TONES[tone])
			for name, sign in t.signs do
				put(sign, "Visible", name == tone)
			end
			put(t.slot, "LayoutOrder", mine)
			put(t.slot, "Visible", true)
			if fresh then
				H.place(t.card, "Position", UDim2.fromOffset(40, 0))
				H.move(t.card, "Position", UDim2.fromOffset(0, 0), 0.3, true)
			end
			H.place(t.line, "Size", UDim2.new(1, -26, 0, 2))
			if not H.calm() then
				Ctx.TweenService:Create(t.line, TweenInfo.new(stay, Enum.EasingStyle.Linear), { Size = UDim2.fromOffset(0, 2) }):Play()
			end
			task.delay(stay, function()
				if H.alive and t.on and t.order == mine then
					t.on = false
					put(t.slot, "Visible", false)
				end
			end)
		end)
	end

	-- what a style may stand in for: over.card(base, parent, title, order) and so on. base is the function of this file
	H.base = {}
	for _, name in { "card", "row", "button", "bar", "strip", "rim", "stat", "logo", "icon", "react", "segments", "halo", "glowDot" } do
		local base = ours(H[name])
		H.base[name] = base
		H[name] = function(...)
			local over = H.look.over and H.look.over[name]
			if over then
				return styled(over, base, ...) -- base is H.base[name] itself: a style can tell by it who calls
			end
			return base(...)
		end
	end
end
