-- Refined: the known window, grown up. Everything is quiet but the next goal: settings lie on plain plates, live numbers stand free,
-- what holds a value is sunk in, what does something is raised, and the tabs stand in groups so that nothing has to be scrolled.
-- Works for any game: groups, tabs and names come from Logic.TABS and Ctx.GAME. Without this file, or when it throws, the panel is Classic (95_hub, 97_ui)
do
	local H: any = Ctx.Hub
	if H then
		local TOUCH = UserInputService.TouchEnabled == true
		local TAB, STEP, LEAST = TOUCH and 40 or 32, TOUCH and 46 or 50, 36 -- height of a tab, of a group, and of a group in a very low window
		local RAIL = 58 -- width of the group rail; a long name of a group makes it wider, up to 78
		local SIDE, SLIM, DRAWER = 208, 186, 268 -- the sidebar with that rail: normal, in a small window, as a menu
		local GAP = 6 -- the page is a sheet that lies this far inside the window
		local WHITE = Color3.new(1, 1, 1)
		local RIGHT, CENTER = Enum.TextXAlignment.Right, Enum.TextXAlignment.Center
		local AUTO = Enum.AutomaticSize.Y
		local put, color, new, box = H.put, H.color, H.new, H.box
		local now: any = nil -- E of the window that stands

		-- signs of the groups, on the 16 px grid of the other icons
		H.ICONS.GroupFarm = { { 7, 7, 2, 7 }, { 1, 3, 6, 5, 2.5 }, { 9, 1, 6, 5, 2.5 }, { 4, 13, 8, 2, 1 } }
		H.ICONS.GroupTools = { { 5, 2, 6, 5, 1.5, 1.5 }, { 1, 5, 14, 4, 1 }, { 1, 10, 14, 4, 1 } }
		local SIGNS: any = { Main = "Home", Farm = "GroupFarm", Tools = "GroupTools", Script = "Interface" }
		local function signOf(t): string -- a group of the game: its own icon = "Gift" in Logic.TABS, else the icon of its first tab
			return t.sign and H.ICONS[t.sign] and t.sign or SIGNS[t.group] or H.tabIcon(t.id, t.icon)
		end

		local function child(inst, name): any
			return inst and inst:FindFirstChild(name) or nil
		end
		local function round(inst, r) -- another corner for something that has one
			local c = inst:FindFirstChildOfClass("UICorner")
			if c then
				put(c, "CornerRadius", r)
			end
		end
		local function bare(inst) -- takes the border and the fill away
			local line = inst:FindFirstChildOfClass("UIStroke")
			if line then
				H.forget(line)
			end
			inst.BackgroundTransparency = 1
		end

		local function tight(rows) -- a plate whose first line brings its own space
			local p = rows:FindFirstChildOfClass("UIPadding")
			if p then
				p.PaddingTop, p.PaddingBottom = UDim.new(0, 4), UDim.new(0, 4)
			end
		end

		local function fitName(E) -- the name of the page: smaller first, then cut with dots
			put(E.pageName, "TextSize", math.clamp(math.floor(24 * (E.nameRoom or 200) / (Logic.hubTextWidth(E.pageName.Text) * 1.6 + 1)), 17, 24))
		end

		-- sidebar: the rail with the groups, and the tabs of one group ------------------------------------------------
		local function showGroup(E, group)
			local n = 0
			for _, t in E.tabs do
				local yes = t.group == group and E.known ~= nil and E.known[t.id] == true
				put(t.button, "Visible", yes)
				if yes then
					put(t.button, "Position", UDim2.fromOffset(2, n * TAB))
					t.y = n * TAB
					n += 1
				end
			end
			put(E.nav, "CanvasSize", UDim2.fromOffset(0, n * TAB))
			if E.group ~= group then
				E.group = group
				E.nav.CanvasPosition = Vector2.new(0, 0)
			end
			for name, g in E.rail do
				local yes = name == group
				g.react.rest = yes and "card" or nil
				g.react.hover, g.react.press = yes and "cardHover" or "card", "raised"
				g.react.paint()
				g.tint(yes and "accent" or "soft", 0.15)
				color(g.label, "TextColor3", yes and "text" or "soft", 0.15)
			end
			local at = E.tabOf[E.ui.page]
			put(E.cursor, "Visible", at ~= nil and at.group == group)
		end
		local function buildRail(E)
			E.rail, E.railList = {}, {}
			local long = 0
			for _, t in E.tabs do
				long = math.max(long, math.ceil(Logic.hubTextWidth(t.group) * 14 / 18)) -- the names are 14 high
			end
			RAIL = math.clamp(long + 16, 58, 78)
			local rail = box({ Name = "Rail", Size = UDim2.fromOffset(RAIL, 4 * STEP), Parent = E.side })
			E.railBox = rail
			for _, t in E.tabs do
				if not E.rail[t.group] then
					local group = t.group
					local b = new("TextButton", { Name = group, Text = "", AutoButtonColor = false, Size = UDim2.fromOffset(RAIL - 10, STEP - 4), Visible = false, Parent = rail }, { H.corner(10) })
					local icon, tint = H.icon(b, signOf(E.tabOf[t.id]), { AnchorPoint = Vector2.new(0.5, 0) })
					local label = H.text(b, "small", { Name = "Label", Text = group, TextSize = 14, TextXAlignment = CENTER, AnchorPoint = Vector2.new(0, 1), Size = UDim2.new(1, 0, 0, 14) })
					local dot = new("Frame", { Name = "Mark", Position = UDim2.new(1, -13, 0, 5), Size = UDim2.fromOffset(6, 6), BackgroundColor3 = "warn", Visible = false, Parent = b }, { H.corner(3) })
					E.rail[group] = { name = group, button = b, icon = icon, tint = tint, label = label, dot = dot, react = H.react(b, nil, "card", "raised") }
					table.insert(E.railList, E.rail[group])
					H.on(b, "Activated", function()
						if E.state.wide then -- the tab of this group that was open last
							local id = E.last[group]
							for _, x in E.tabs do
								if x.group == group and E.known[x.id] and (id == nil or not E.known[id]) then
									id = x.id
								end
							end
							E.open(id)
						else -- in the drawer only the list changes: a tab closes it
							showGroup(E, group)
						end
					end)
				end
			end
		end
		local function fitRail(E, high) -- only groups with something in them
			local n = 0
			for _, g in E.railList do
				n += g.used and 1 or 0
			end
			local step = math.clamp(math.floor(high / math.max(n, 1)), LEAST, STEP)
			local low, flat = step < 48, step < 40
			local at = 0
			for _, g in E.railList do
				put(g.button, "Visible", g.used == true)
				if g.used then
					put(g.button, "Position", UDim2.fromOffset(8, at * step))
					put(g.button, "Size", UDim2.fromOffset(RAIL - 10, step - 4))
					put(g.icon, "Position", UDim2.new(0.5, 0, 0, flat and 1 or low and 4 or 7))
					put(g.label, "Position", UDim2.new(0, 0, 1, flat and 0 or low and -2 or -4))
					at += 1
				end
			end
		end
		local function sight(E, tab) -- scrolls the list so far that the open tab can be seen
			local at, scale = E.nav.CanvasPosition, H.scale or 1 -- CanvasPosition is in screen px
			if tab and tab.y and at and E.high and (tab.y < at.Y / scale or tab.y + TAB > at.Y / scale + E.high) then
				E.nav.CanvasPosition = Vector2.new(0, math.max(0, math.floor((tab.y - E.high / 2) * scale)))
			end
		end
		-- small notes on the tabs: how many tools the player switched on, which part of the farm is off, how many problems there are
		local function marks(E)
			local on, all, mine = {}, {}, {}
			for _, o in Ctx.options do
				if o.kind == "toggle" and o.tab and H.allowed(o) then
					local usual = o.default == true
					all[o.tab] = (all[o.tab] or 0) + (usual and 1 or 0)
					on[o.tab] = (on[o.tab] or 0) + (CFG[o.key] == true and 1 or 0)
					mine[o.tab] = (mine[o.tab] or 0) + (CFG[o.key] == true and not usual and 1 or 0)
				end
			end
			local bad = #(H.troubles() or {})
			for _, t in E.tabs do
				local s, tone = "", "soft"
				if t.id == "Log" and bad > 0 then
					s, tone = tostring(bad), "warn"
				elseif t.group == "Tools" and (mine[t.id] or 0) > 0 then
					s, tone = tostring(mine[t.id]), "accent"
				elseif t.group ~= "Main" and t.group ~= "Script" and (all[t.id] or 0) > 0 and on[t.id] == 0 then
					s = "off"
				end
				put(t.note, "Text", s)
				color(t.note, "TextColor3", tone)
			end
			local log = E.tabOf.Log
			if log then
				put(E.rail[log.group].dot, "Visible", bad > 0)
			end
		end

		-- the parts of a page -------------------------------------------------------------------------------------------
		local function dressHero(p) -- Home: the goal first, how far it is, and only then what happens now
			local card = child(p.wide, "Goal")
			local rows = child(card, "Rows")
			local doing, goal, detail, progress, buy = child(rows, "Now"), child(rows, "Next"), child(rows, "Detail"), child(rows, "Progress"), child(rows, "Buy")
			if not (doing and goal and detail and progress and buy) then
				return
			end
			color(rows, "BackgroundColor3", "tint")
			H.shade(rows, "hero")
			local inset: any = rows:FindFirstChildOfClass("UIPadding")
			inset.PaddingLeft, inset.PaddingRight, inset.PaddingTop, inset.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 4), UDim.new(0, 8)
			goal.LayoutOrder, progress.LayoutOrder, detail.LayoutOrder, doing.LayoutOrder, buy.LayoutOrder = 10, 20, 30, 50, 60
			child(goal, "Hairline").Visible = false
			local name, big = child(child(goal, "What"), "Name"), child(goal, "Big")
			big.AnchorPoint, big.Size = Vector2.new(1, 0), UDim2.fromOffset(190, 36)
			child(goal, "What"):FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 12)
			local zoom = new("UIScale", { Scale = 1, Parent = big })
			child(goal, "Under").Visible = false
			local under = H.text(goal, "small", { Name = "Caption", TextXAlignment = RIGHT, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 14), Size = UDim2.new(0.4, 0, 0, 16) })
			progress.Size = UDim2.new(1, 0, 0, 24)
			local track = child(progress, "Bar")
			for _, x in track:GetChildren() do -- one clean bar instead of 40 cells
				if string.sub(x.Name, 1, 3) == "Cut" then
					H.forget(x)
				end
			end
			new("Frame", { Name = "Rule", Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 1), BackgroundColor3 = "line", Parent = box({ Name = "Line", LayoutOrder = 40, Size = UDim2.new(1, 0, 0, 7), Parent = rows }) })
			local pad: any = doing:FindFirstChildOfClass("UIPadding")
			pad.PaddingLeft, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 58), UDim.new(0, 10), UDim.new(0, 0)
			child(doing, "Text").TextSize = 16
			local word = H.text(doing, "small", { Name = "Caption", Text = "Now", Position = UDim2.fromOffset(-48, 1), Size = UDim2.fromOffset(40, 16) })
			p.hero = { name = name, big = big, zoom = zoom, now = word, pad = pad }
			table.insert(p.paints, function()
				local s = child(goal, "Under").Text
				put(under, "Text", s == "to go" and "Time left" or s == "done" and "Done so far" or "")
			end)
			local news = child(child(p.left, "Milestones"), "Rows")
			if child(news, "M1") then
				tight(news)
				child(child(news, "M1"), "Hairline").Visible = false
			end
			local free: any = {}
			table.insert(p.paints, function() -- the small numbers stand free, like every live number. The page makes them when it knows how many
				local tiles = child(p.below, "Tiles")
				for _, f in tiles and tiles:GetChildren() or {} do
					if f.ClassName == "Frame" and not free[f] then
						free[f] = true
						bare(f)
						child(f, "Label").Position = UDim2.fromOffset(0, 6)
						child(f, "Value").Position = UDim2.fromOffset(0, 25)
						child(f, "Value").TextSize = 20
						child(f, "Value").Size = UDim2.new(1, -6, 0, 20)
					end
				end
			end)
		end
		local function fitPage(E, p) -- after a change of the size
			local wide = E.state.wide
			put(p.head, "Visible", not wide) -- the title bar names the page
			put(p.content, "Position", UDim2.fromOffset(16, wide and 6 or 10))
			if p.hero then
				local large = E.state.width >= 420
				put(p.hero.name, "TextSize", large and 30 or 22)
				put(p.hero.name, "Size", UDim2.new(1, 0, 0, large and 30 or 22))
				put(p.hero.zoom, "Scale", large and 1.35 or 1)
				put(p.hero.big, "Position", UDim2.new(1, -10, 0, large and 31 or 34))
				put(p.hero.now, "Visible", large) -- a narrow line needs the room of the word
				p.hero.pad.PaddingLeft = UDim.new(0, large and 58 or 10)
			end
			if p.segmentParts and p.segmentParts.place then
				p.segmentParts.place(E.state.width)
			end
		end

		H.addStyle({
			id = "Refined",
			title = "Refined",
			metrics = { W = 852, H = 556, SIDE = SIDE, DRAWER = DRAWER, HEAD = 56, FOOT = 112, MIN_W = 600, MIN_H = 380, MINI_W = 384, MINI_H = 64, CHAR = 6.9 },
			texts = { title = { size = 24 }, number = { size = 28 } },
			shades = {
				glass = false, -- a plate is one colour
				edge = false,
				button = false,
				cloud = false,
				cursor = { 0 },
				beam = { 0, function()
					return H.ramp(0, WHITE:Lerp(H.colors.shift, 0.32), 0.7, WHITE, 1, WHITE)
				end },
				hero = { 25, function() -- the only light in the window: from the accent into the colour of a card
					local a, b = H.colors.tint, H.colors.card
					local low = Color3.new(math.min(1, b.R / math.max(a.R, 0.01)), math.min(1, b.G / math.max(a.G, 0.01)), math.min(1, b.B / math.max(a.B, 0.01)))
					return H.ramp(0, WHITE, 0.7, low, 1, low)
				end },
			},

			window = function(E)
				now = E
				E.last = {}
				buildRail(E)
				for _, t in E.tabs do
					t.button.Size = UDim2.new(1, -10, 0, TAB - 2)
					t.icon.Position = UDim2.fromOffset(9, TAB / 2 - 9)
					t.label.Position, t.label.Size = UDim2.fromOffset(33, 0), UDim2.new(1, -33 - 26, 1, 0)
					t.note = H.text(t.button, "small", { Name = "Note", TextSize = 15, TextXAlignment = RIGHT, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 0), Size = UDim2.new(0, 24, 1, 0) })
				end
				color(E.cursor, "BackgroundColor3", "tint")
				E.cursor.Size = UDim2.new(1, -10, 0, TAB - 2)
				E.sky.Visible = false
				E.rim.Thickness = 1
				E.footRule.Visible = false
				bare(E.search)
				E.search.BackgroundTransparency = 0
				bare(E.pill)
				-- the title bar names the page
				E.pageName = H.text(E.header, "title", { Name = "PageName", Size = UDim2.new(0, 200, 0, 26) })
				E.pageLine = H.text(E.header, "small", { Name = "PageLine", Size = UDim2.new(0, 200, 0, 16) })
				-- the small bar shows how far the goal is
				local logo = child(E.mini, "Logo")
				if logo then
					logo.Position = UDim2.fromOffset(16, 20)
				end
				E.miniGoal.Position, E.miniGoal.Size = UDim2.fromOffset(52, 8), UDim2.new(1, -52 - 136, 0, 20)
				E.miniDot.Position = UDim2.fromOffset(52, 34)
				E.miniState.Position, E.miniState.Size = UDim2.fromOffset(66, 29), UDim2.new(1, -66 - 136, 0, 18)
				child(E.mini, "Start").Position = UDim2.new(1, -50, 0, 14)
				E.expand.Position = UDim2.new(1, -8, 0, 14)
				E.miniBar = H.bar(E.mini, { Name = "Share", Position = UDim2.fromOffset(52, 51), Size = UDim2.new(1, -52 - 136, 0, 4) })
				-- H.follow runs with every beat of the panel, also in the small bar
				local follow = H.follow
				H.follow = function()
					follow()
					if E.ui.mini then
						H.guard("panel small bar", function()
							local g, said = E.goal()
							local _, _, _, share = Logic.goalTexts(g, said, Farm.running, E.calm(g))
							E.miniBar(share, share >= 1 and "good" or "accent")
						end)
					elseif E.known then
						H.guard("panel marks", marks, E)
					end
				end
			end,

			arrange = function(E, w, h, wide, phone)
				local s = E.state
				local low = wide and w >= 640 and h < 420 -- a phone held sideways: START/STOP stands in the title bar
				local KNOB = TOUCH and 38 or 32
				local slim = wide and w < 640
				local gap, left = wide and GAP or 0, wide and (slim and SLIM or SIDE) + RAIL - 58 or 0
				local mid = wide and 31 or 28 -- the middle of the title bar
				s.width = w - left - gap - 32
				put(E.side, "Size", UDim2.new(0, wide and left or DRAWER, 1, -56))
				-- the sheet of the page reaches up behind the title bar
				put(E.stage, "Position", UDim2.fromOffset(left, gap))
				put(E.stage, "Size", UDim2.new(1, -left - gap, 1, -2 * gap))
				round(E.stage, UDim.new(0, wide and 11 or 16))
				local lines = s.alert or 0
				local strip = lines == 0 and 0 or math.max(18 + 18 * lines, 36)
				put(E.alert, "Position", UDim2.fromOffset(16, 56 - gap + 4))
				put(E.alert, "Size", UDim2.new(1, -32, 0, math.max(strip, 36)))
				put(E.holder, "Position", UDim2.fromOffset(0, 56 - gap + (lines > 0 and strip + 10 or 0)))
				put(E.holder, "Size", UDim2.new(1, 0, 1, -(56 - gap) - (lines > 0 and strip + 10 or 0)))
				-- title bar
				put(E.brand, "Position", UDim2.fromOffset(16, 0))
				put(E.logo, "Position", UDim2.fromOffset(0, mid - 10))
				put(E.title, "Position", UDim2.fromOffset(29, mid - 10))
				local nameRoom = left - 16 - 29 - 4
				if wide then -- the name of a game can be long: smaller first, then cut with dots
					put(E.title, "TextSize", math.clamp(math.floor(17 * nameRoom / E.titleW), 14, 17))
					put(E.title, "Size", UDim2.fromOffset(nameRoom, 20))
				end
				put(E.hide, "Position", UDim2.new(1, -gap - 6, 0, mid - KNOB / 2))
				put(E.collapse, "Position", UDim2.new(1, -gap - 8 - KNOB, 0, mid - KNOB / 2))
				put(E.menu, "Position", UDim2.fromOffset(6, mid - KNOB / 2))
				put(E.headStart, "Position", UDim2.new(1, -gap - 16 - 2 * KNOB, 0, mid - 18))
				local buttons = gap + 16 + 2 * KNOB + (low and 82 or 0)
				local searchW = w >= 780 and 190 or low and w < 720 and 110 or 140 -- a small phone held sideways: the name of the page needs the room
				if wide then
					put(E.search, "Position", UDim2.new(1, -buttons - searchW, 0, mid - 16))
					put(E.search, "Size", UDim2.fromOffset(searchW, 32))
					put(E.query, "PlaceholderText", searchW < 150 and "Search" or "Search settings")
					put(E.lens, "Position", UDim2.fromOffset(11, 9))
				end
				local room = w - left - 16 - buttons - searchW - 12
				local lined = room >= 280 -- the longest line under a title
				put(E.pageName, "Visible", wide)
				put(E.pageLine, "Visible", wide and lined)
				put(E.pageName, "Position", UDim2.fromOffset(left + 16, lined and 11 or mid - 13))
				put(E.pageName, "Size", UDim2.fromOffset(room, 26))
				E.nameRoom = room
				fitName(E)
				put(E.pageLine, "Position", UDim2.fromOffset(left + 16, 36))
				put(E.pageLine, "Size", UDim2.fromOffset(room, 16))
				-- sidebar: rail, tabs, and below them what the farm does with the button that stops it. When the groups need the height, that part
				-- stands beside the rail
				local foot = not wide and 88 or low and 58 or 112
				local top = wide and 4 or 52
				local high = h - 56 - foot - top
				local used = 0
				for _, g in E.railList do
					used += g.used and 1 or 0
				end
				local beside = wide and used * 44 > high
				local x0 = beside and RAIL or 0
				E.again = { w, h, wide, phone }
				put(E.railBox, "Position", UDim2.fromOffset(0, top))
				put(E.nav, "Position", UDim2.fromOffset(RAIL, top))
				put(E.nav, "Size", UDim2.new(1, -RAIL, 1, -foot - top))
				put(E.foot, "Position", UDim2.new(0, x0, 1, 0))
				put(E.foot, "Size", UDim2.new(1, -x0, 0, foot))
				local numberW = math.min(E.versionW, 60)
				local tight = slim or beside -- no room for the version
				put(E.version, "Parent", E.foot)
				put(E.version, "Visible", not tight)
				E.version.AnchorPoint, E.version.TextXAlignment = Vector2.new(1, 0), RIGHT
				local y, x1 = wide and 31 or 10, beside and 6 or 18
				put(E.version, "Position", UDim2.new(1, -12, 0, y))
				put(E.version, "Size", UDim2.fromOffset(numberW, 18))
				put(E.afkDot, "Position", UDim2.fromOffset(x1, y + 5))
				put(E.afkText, "Position", UDim2.fromOffset(x1 + 16, y))
				put(E.afkText, "Size", UDim2.new(1, tight and -x1 - 24 or -x1 - 16 - 14 - numberW, 0, 18))
				put(E.sideStart, "Position", UDim2.fromOffset(beside and 2 or 10, foot - 50))
				put(E.sideStart, "Size", UDim2.new(1, beside and -12 or -20, 0, 40))
				put(E.pill, "Parent", wide and E.foot or E.header)
				put(E.pill, "BackgroundTransparency", wide and 1 or 0)
				put(E.pillText, "Position", UDim2.fromOffset(wide and 26 or 24, 0))
				s.pillX, s.pillMax = wide and x1 - 10 or 10 + KNOB, wide and left - x0 - 14 or w - 10 - KNOB - 2 * KNOB - 74 - 26
				put(E.pill, "Position", UDim2.fromOffset(s.pillX, wide and 3 or mid - 13))
				for _, t in E.tabs do -- no room for a note in a small window
					put(t.note, "Visible", not slim)
					put(t.label, "Size", UDim2.new(1, slim and -36 or -33 - 26, 1, 0))
				end
				fitRail(E, beside and high + foot or high)
				if E.high ~= high then
					E.high = high
					for _, t in E.tabs do
						if t.id == E.ui.page and t.group == E.group then
							sight(E, t)
						end
					end
				end
				for _, p in E.pages do
					fitPage(E, p)
				end
			end,

			placeTabs = function(E, shown)
				E.known = {}
				local more = false
				for _, t in shown do
					E.known[t.id] = true
					local g = E.rail[t.group]
					more = more or not g.used
					g.used = true
				end
				showGroup(E, E.group or shown[1] and shown[1].group)
				if more and E.again then -- a group came to life: the rail needs another division
					H.look.arrange(E, table.unpack(E.again, 1, 4))
				end
			end,
			aim = function(E, tab, seconds) -- the open tab: its group comes up, the plate moves below it
				local same = E.group == tab.group
				E.last[tab.group] = tab.id
				showGroup(E, tab.group)
				put(E.cursor, "Visible", true)
				if same then
					H.move(E.cursor, "Position", UDim2.fromOffset(2, tab.y or 0), seconds)
				else
					H.place(E.cursor, "Position", UDim2.fromOffset(2, tab.y or 0))
				end
				sight(E, tab)
				put(E.pageName, "Text", tab.name)
				fitName(E)
				put(E.pageLine, "Text", E.tabOf[tab.id].line or "")
			end,
			paintTab = function(_, tab)
				put(tab.mark, "Visible", false) -- plate and colour say it
			end,
			page = function(E, p, id)
				if id == "Home" then
					dressHero(p)
				elseif child(p.wide, "Lines") then -- the log
					tight(child(child(p.wide, "Lines"), "Rows"))
				end
				for _, x in p.content:GetDescendants() do -- fields that a page draws itself
					if x.ClassName == "TextBox" then
						color(x, "BackgroundColor3", "bg")
					end
				end
				fitPage(E, p)
			end,

			over = {
				-- the title stands above the plate, not in it: fewer boxes, and the eye finds the sections
				card = function(_, parent, title, order)
					local card = box({ Name = tostring(title or "Card"), LayoutOrder = order or 0, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = AUTO, Visible = true, Parent = parent }, { H.list(0) })
					if title and title ~= "" then
						H.pad(0, 0, 4, 0).Parent = H.text(card, "heading", { Name = "Title", Text = title, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 32), TextYAlignment = Enum.TextYAlignment.Center })
					end
					return new("Frame", { Name = "Rows", LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = AUTO, BackgroundColor3 = "card", Parent = card }, { H.corner(12), H.list(0), H.pad(4, 12, 4, 6) })
				end,
				row = function(base, card, o)
					local row, right, parts = base(card, o)
					child(row, "Hairline").Visible = false -- the space between two rows is enough
					if card.Name == "Rows" then
						tight(card)
					end
					return row, right, parts
				end,
				strip = function(base, parent, title, options)
					local card, fill = base(parent, title, options)
					bare(card)
					local done = false
					return card, function(n)
						fill(n)
						if not done then -- the cells have their place only now
							done = true
							for _, x in card:GetDescendants() do
								if x.Name == "Rule" then
									x.BackgroundTransparency = 1
								elseif x.Name == "Value" then
									x.TextSize = 20
								elseif x.Name == "Texts" then
									local p = x:FindFirstChildOfClass("UIPadding")
									p.PaddingLeft, p.PaddingTop, p.PaddingBottom = UDim.new(0, 0), UDim.new(0, 2), UDim.new(0, 6)
								end
							end
						end
					end
				end,
				rim = function()
					return H.stroke("line")
				end,
				-- what shows a value is sunk into the plate, what does something is raised
				react = function(base, b, rest, hover, press)
					if b.Name == "Value" then
						return base(b, "bg", "raised", "raisedPress")
					end
					return base(b, rest, hover, press)
				end,
				bar = function(base, parent, props)
					local set, track = base(parent, props)
					local fill = child(track, "Fill")
					round(track, UDim.new(1, 0))
					round(fill, UDim.new(1, 0))
					local quiet = props ~= nil and props.Name == "Bar" and props.Cells == nil -- only the goal has the full accent
					return function(share, tone)
						set(share, quiet and tone == "accent" and "dim" or tone)
						if quiet then
							put(fill, "BackgroundTransparency", tone == "good" and 0.5 or 0) -- what is done steps back
						end
					end, track
				end,
				-- off = an empty ring with a small knob, on = filled with a large one: also clear without colours
				toggle = function(base, card, o)
					local row, parts, paint = base(card, o)
					local right = child(row, "Right")
					child(right, "Switch").Visible = false
					local track = new("Frame", { Name = "Track", Position = UDim2.fromOffset(2, 2), Size = UDim2.fromOffset(36, 18), Parent = right }, { H.corner(9) })
					local ring = new("UIStroke", { Thickness = 2, Color = "faint", Parent = track })
					local knob = new("Frame", { Name = "Knob", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(10, 10), Parent = track }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
					return row, parts, function(open)
						paint(open)
						local yes = CFG[o.key] == true
						color(track, "BackgroundColor3", yes and open and "accent" or "card", 0.15)
						color(ring, "Color", yes and open and "accent" or "faint", 0.15)
						color(knob, "BackgroundColor3", not open and "faint" or yes and "knob" or "soft", 0.15)
						H.move(knob, "Position", UDim2.fromOffset(yes and 27 or 9, 9), 0.28, true)
						H.move(knob, "Size", yes and UDim2.fromOffset(16, 16) or UDim2.fromOffset(10, 10), 0.2)
					end
				end,
				slider = function(base, card, o)
					local row, parts, paint = base(card, o)
					color(child(child(row, "Right"), "Number"), "BackgroundColor3", "bg")
					local track = child(child(parts.texts, "Area"), "Track")
					local knob = child(track, "Knob")
					round(track, UDim.new(1, 0))
					round(child(track, "Fill"), UDim.new(1, 0))
					-- a slim handle with a gap on both sides: the exact place can be read
					knob:FindFirstChildOfClass("UIStroke").Parent = box({ Name = "Rest", Visible = false, Parent = knob })
					knob.Size = UDim2.fromOffset(6, 20)
					new("UIStroke", { Thickness = 5, Color = "card", Parent = knob })
					local area = child(parts.texts, "Area")
					H.on(area, "MouseEnter", function()
						H.move(knob, "Size", UDim2.fromOffset(8, 22), 0.12)
					end)
					H.on(area, "MouseLeave", function()
						H.move(knob, "Size", UDim2.fromOffset(6, 20), 0.12)
					end)
					return row, parts, paint
				end,
				text = function(base, card, o)
					local row, parts, paint = base(card, o)
					color(child(child(parts.texts, "Area"), "Field"), "BackgroundColor3", "bg")
					return row, parts, paint
				end,
				-- the parts of a long page: words on a line, as wide as they are long
				segments = function(_, parent, names, pick)
					local HIGH = TOUCH and 40 or 34
					local bar = box({ Name = "Segments", Size = UDim2.new(1, 0, 0, HIGH + 2), Parent = parent })
					new("Frame", { Name = "Rule", Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = "line", Parent = bar })
					local cursor = new("Frame", { Name = "Cursor", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromOffset(20, 2), BackgroundColor3 = "accent", ZIndex = 2, Parent = bar }, { H.corner(1) })
					local parts: any, open = {}, names[1]
					for i, name in names do
						local b = new("TextButton", { Name = name, Text = name, Font = H.BOLD, TextSize = 17, TextColor3 = "soft", AutoButtonColor = false, Size = UDim2.fromOffset(40, HIGH - 2), ZIndex = 2, Parent = bar }, { H.corner(8) })
						H.react(b, nil, "card", "raised")
						H.on(b, "Activated", function()
							pick(name)
						end)
						parts[i] = { name = name, button = b, word = math.ceil(Logic.hubTextWidth(name)) + 2 }
					end
					local function aim(seconds)
						for _, x in parts do
							color(x.button, "TextColor3", x.name == open and "text" or "soft", 0.15)
							if x.name == open then
								H.move(cursor, "Position", UDim2.new(0, x.at + x.space, 1, 0), seconds)
								H.move(cursor, "Size", UDim2.fromOffset(x.long, 2), seconds)
							end
						end
					end
					local function place(width)
						local sum = 0
						for _, x in parts do
							sum += x.word
						end
						local fit = math.min(1, (width - 4 * #parts) / sum) -- many or long names on a phone: smaller letters
						local size = math.clamp(math.floor(17 * fit), 14, 17)
						for _, x in parts do
							x.long = math.ceil(x.word * size / 17)
							put(x.button, "TextSize", size)
						end
						local space = math.clamp(math.floor((width - sum * size / 17) / math.max(1, #parts - 1) / 2), 2, 14)
						local at = -space -- the first word stands on the edge of the page
						for _, x in parts do
							x.at, x.space = at, space
							put(x.button, "Position", UDim2.fromOffset(at, 0))
							put(x.button, "Size", UDim2.fromOffset(x.long + 2 * space, HIGH - 2))
							at += x.long + 2 * space
						end
						aim()
					end
					place(now and now.state.width or 560)
					return bar, function(name, seconds)
						open = name
						aim(seconds or 0.25)
					end, { bar = bar, cursor = cursor, parts = parts, place = place }
				end,
				halo = function(base, panel, scaler, radius) -- softer, lower, without steps
					local back = base(panel, scaler, radius)
					for i = 1, 9 do
						local ring = child(back, "H" .. i)
						if ring then
							ring.Position, ring.Size = UDim2.new(0.5, 0, 0.5, 8), UDim2.new(1, i * 4 - 2, 1, i * 4 - 2)
							ring.BackgroundTransparency = 0.96
						end
					end
					return back
				end,
			},
		})
	end
end
