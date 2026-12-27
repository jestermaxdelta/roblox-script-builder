-- the library Ctx.Hub: colours, controls, lists, notifications
local T = require("../testlib").toy()
local roblox = require("@lune/roblox")
local Vector2, Vector3, Enum = roblox.Vector2, roblox.Vector3, roblox.Enum
local PARTS = { "95_hub.luau", "97_ui.luau" } -- the smallest script with a panel
local function world(files) return T.world({ parts = PARTS, files = files }) end
local w = world()
local C, L, H, CFG = w.Ctx, w.Logic, w.Ctx.Hub, w.Ctx.CFG
local function saved() return C.HttpService:JSONDecode(w.files[C.SETTINGS_FILE] or "{}") end
-- the tabs of this game that nobody has put anything into: the tests draw there, whatever the tabs are called
local EMPTY = {}
for _, g in L.TABS do for i = 2, #g do if g[i][1] ~= "Home" and g[i][1] ~= "Log" and not w.seen("Panel/Full/Side/Nav/" .. g[i][1]) then table.insert(EMPTY, g[i][1]) end end end
local TAB, OTHER = EMPTY[1], EMPTY[2]
local function logged(part) local n = 0 for _, l in C.LOG do if string.find(l, part, 1, true) then n += 1 end end return n end

-- the contract: every name is there
for _, name in { "guard", "new", "on", "put", "move", "color", "page", "card", "row", "control", "text", "button", "bar", "stat", "icon", "notify", "open" } do
	T.check("H." .. name, type(H[name]) == "function")
end

-- colours: every theme with every accent can be read
local function light(c) return L.uiLuminance(c[1] / 255, c[2] / 255, c[3] / 255) end
local function contrast(p, a, b) return L.uiContrast(light(p[a]), light(p[b])) end
local accents = { { "Theme" } }
for _, a in L.HUB_ACCENTS do table.insert(accents, a) end
T.check("seven themes, eight accents", #L.HUB_THEMES == 7 and #L.HUB_ACCENTS == 8)
for _, t in L.HUB_THEMES do
	for _, a in accents do
		local p, bad = L.hubPalette(t[1], a[1]), {}
		for _, v in { { "text", "raised", 7 }, { "text", "card", 7 }, { "text", "float", 7 }, { "soft", "float", 4.5 }, { "soft", "card", 5 }, { "soft", "bg", 5 }, { "soft", "side", 5 }, { "soft", "raised", 4.5 }, { "soft", "cardHover", 5 }, { "onAccent", "accent", 4.5 }, { "accent", "card", 4.5 },
			{ "accent", "raised", 3 }, { "warn", "warnBack", 7 }, { "bad", "danger", 4 }, { "bad", "card", 4.5 }, { "good", "card", 4.5 } } do
			local c = contrast(p, v[1], v[2])
			if c < v[3] then table.insert(bad, ("%s on %s %.1f"):format(v[1], v[2], c)) end
		end
		T.check("contrast " .. t[1] .. " " .. a[1], #bad == 0, table.concat(bad, ", "))
	end
	local p = L.hubPalette(t[1])
	T.check("levels " .. t[1], light(p.side) < light(p.bg) and light(p.bg) < light(p.card) and light(p.card) < light(p.raised))
end
do -- a style may bring colours of its own, also light ones: then the text is the dark one
	local own = { bg = { 246, 246, 248 }, side = { 236, 236, 240 }, card = { 255, 255, 255 }, raised = { 226, 226, 232 }, line = { 214, 214, 222 }, text = { 28, 28, 34 }, soft = { 88, 88, 100 }, accent = { 250, 206, 90 }, to = { 240, 160, 60 }, good = { 20, 120, 60 } }
	local p = L.hubPalette("Style", nil, own)
	T.check("colours of a style", p.bg == own.bg and p.good == own.good and p.warn[1] == 255 and p.ownAccent == own.accent and contrast(p, "onAccent", "accent") >= 4.5, contrast(p, "onAccent", "accent"))
	T.check("a theme wins over them", L.hubPalette("Ocean", nil, own).bg == L.hubPalette("Ocean").bg)
end
T.check("Graphite is the standard", L.HUB_THEMES[1][1] == "Graphite" and CFG.HubTheme == "Graphite")
T.check("unknown theme", L.hubPalette("x", "y").bg[1] == L.HUB_THEMES[1][2].bg[1] and L.hubPalette(nil, nil).accent ~= nil)

-- small helpers
T.check("key names", L.keyName("RightControl") == "Right Ctrl" and L.keyName("F") == "F" and L.keyName("F15") == "F 15" and L.keyName("") == "None" and L.keyName(nil) == "None", L.keyName("F15"))
T.check("search words", L.uiMatch("", "x") and L.uiMatch("PACK snow", "Open snow packs") and not L.uiMatch("pack zone", "Open snow packs") and L.uiMatch("(gifts)", "packs (gifts)"))
T.check("values", L.hubValues({ "a", { "b", "Bee" }, { 3 } })[2][2] == "Bee" and L.hubValues({ "a", { 3 } })[2][2] == "3" and #L.hubValues(nil) == 0)
T.check("label", L.hubLabel({ { "b", "Bee" } }, "b") == "Bee" and L.hubLabel({}, "") == "Automatic" and L.hubLabel({}, "gone") == "gone")
local three = L.hubValues({ "a", "b", "c" })
T.check("multi text", L.hubMulti(three, {}) == "All" and L.hubMulti(three, { a = true }) == "2 of 3 on" and L.hubMulti(three, { a = true, b = true, c = true }) == "None" and L.hubMulti(three, "odd") == "All")
T.check("slider grid", L.hubSnap(17, 0, 100, 5) == 15 and L.hubSnap(18, 0, 100, 5) == 20 and L.hubSnap(400, 0, 100, 5) == 100 and L.hubSnap(-3, 0, 100, 5) == 0 and L.hubSnap(0.34, 0, 1, 0.1) == 0.3
	and L.hubSnap("x", 0, 1, 1) == nil and L.hubSnap(0 / 0, 0, 1, 1) == nil)
T.check("numbers", L.hubNumber(15, "%") == "15%" and L.hubNumber(0.5, "s") == "0.5 s" and L.hubNumber(3) == "3" and L.hubNumber(1.25, "x") == "1.25x")
T.check("verbs", L.hubVerb("Save profile") == "Save" and L.hubVerb("Spawn", "Teleports") == "Go" and L.hubVerb("Night mode") == "Run" and L.hubVerb("Set up for AFK") == "Set up" and L.hubVerb("Pause the farm") == "Pause")
T.check("live values are written alike", L.hubSaid("opens at level 3") == "Opens at level 3" and L.hubSaid("13 of 14, next at 1.00e255") == "13 of 14, next at 1e255" and L.hubSaid("x2.5") == "x2.5" and L.hubSaid("1.25e30") == "1.25e30" and L.hubSaid("-") == "-" and L.hubSaid(12) == "12")
local function split(...) return table.concat(L.hubSplit({ ... }, { 0, 0 }, 12), "") end
T.check("cards share two columns evenly", split(300, 300) == "12" and split(200, 200, 100, 100) == "1212" and split(500, 200, 280) == "122" and split() == "" and split(100) == "1", split(500, 200, 280))
T.check("many cards", #L.hubSplit(table.create(20, 100), { 0, 0 }, 12) == 20)
T.check("a filled column gets less", table.concat(L.hubSplit({ 100, 100 }, { 400, 0 }, 12), "") == "22")

-- one of each kind ---------------------------------------------------------------------------
local heard, ran, live = {}, 0, "first"
local spots = { "Oak Yard", "Pine Yard" }
local function add(o) o.tab, o.section = o.tab or TAB, o.section or "Test" return C.option(o) end
add({ kind = "toggle", key = "TTog", default = true, title = "Open packs", hint = "Opens every pack you own", changed = function(v) table.insert(heard, v) end })
add({ kind = "choice", key = "TChoice", default = "", title = "Stand at", needs = "TTog", values = function() return { { "", "Automatic" }, table.unpack(spots) } end })
add({ kind = "multi", key = "TMulti", default = {}, title = "Packs", values = { "Basic", "Snow", { "Gold", "Gold pack" } } })
add({ kind = "slider", key = "TSlide", default = 15, min = 0, max = 100, step = 5, unit = "%", title = "Share", hint = "Of the time" })
add({ kind = "text", key = "TText", default = "", title = "Codes" })
add({ kind = "button", title = "Reset counters", confirm = true, fn = function() ran += 1 return "Counters are zero" end })
add({ kind = "key", key = "TKey", default = "", title = "Quick key" })
add({ kind = "info", title = "Last pack", fn = function() return live, "good" end })
add({ kind = "info", title = "Broken", fn = function() error("boom") end })
add({ kind = "nonsense", key = "TNone", default = 1, title = "Not a kind" })
H.open(TAB)
w.step(1)
local ROWS = "Panel/Full/Stage/Pages/" .. TAB .. "/Scroll/Content/Columns/Left/Test/Rows/"
T.check("page built", w.at(ROWS .. "TTog") ~= nil and w.at("Panel/Full/Stage/Pages/" .. TAB).Visible == true)
T.check("a wrong kind is left out and said once", w.at(ROWS .. "TNone") == nil and logged("unknown kind") == 1, logged("unknown kind"))

local tog = ROWS .. "TTog"
local knobOn = w.at(tog .. "/Right/Switch/Knob").Position
T.check("toggle texts", w.text(tog .. "/Texts/Title") == "Open packs" and w.text(tog .. "/Texts/Hint") == "Opens every pack you own" and w.at(tog).ClassName == "TextButton" and w.at(tog).Size.Y.Offset >= 40)
T.check("toggle on is the accent", w.at(tog .. "/Right/Switch").BackgroundColor3 == H.colors.accent and w.at(tog .. "/Right/Switch").Size.X.Offset == 40 and w.at(tog .. "/Right/Switch").Size.Y.Offset == 22)
w.click(tog)
T.check("toggle off: saved, heard, logged, drawn", CFG.TTog == false and saved().TTog == false and heard[1] == false and logged("Open packs off") == 1 and w.at(tog .. "/Right/Switch/Knob").Position ~= knobOn)

local value = ROWS .. "TChoice/Right/Value"
local popup = function() return w.at("Popup") end
w.click(value)
T.check("folded away and dead while its switch is off", w.at(ROWS .. "TChoice").Visible == false and (popup() == nil or popup().Visible == false) and w.at(ROWS .. "TChoice/Texts/Title").TextColor3 == H.colors.faint and w.at(ROWS .. "TChoice/Branch") ~= nil)
T.check("a jump to it shows its switch", H.rowOf("TChoice") == w.at(tog) and H.allowed({ needs = "TTog" }) == false)
w.click(tog)
T.check("it comes out with the switch", w.at(ROWS .. "TChoice").Visible == true and H.rowOf("TChoice") == w.at(ROWS .. "TChoice"))
T.check("choice shows the default", w.text(value .. "/Text") == "Automatic" and w.at(ROWS .. "TChoice/Texts/Title").TextColor3 == H.colors.text)
w.click(value)
local LINES = "Popup/List/Scroll/Line"
T.check("list opens", popup().Visible == true and w.text(LINES .. "1/Text") == "Automatic" and w.at(LINES .. "1/Tick").Visible == true and w.at(LINES .. "2/Tick").Visible == false and w.at("Popup/List/Search").Visible == false and w.at("Popup/List/All").Visible == false)
w.click(LINES .. "3")
T.check("choice picked", CFG.TChoice == "Pine Yard" and saved().TChoice == "Pine Yard" and popup().Visible == false and w.text(value .. "/Text") == "Pine Yard" and logged("Stand at: Pine Yard") == 1)
w.click(value)
w.click("Popup")
T.check("a click beside the list closes it", popup().Visible == false and CFG.TChoice == "Pine Yard")
for i = 1, 10 do spots[i + 2] = "Spot " .. i end
w.click(value)
T.check("search from nine names on", w.at("Popup/List/Search").Visible == true)
w.type("Popup/List/Search", "spot 7")
T.check("search in the list", w.text(LINES .. "1/Text") == "Spot 7" and w.at(LINES .. "2").Visible == false)
w.type("Popup/List/Search", "zzz")
T.check("nothing found", w.at("Popup/List/Empty").Visible == true and w.at(LINES .. "1").Visible == false)
w.type("Popup/List/Search", "spot 7")
w.click(LINES .. "1")
T.check("picked from the search", CFG.TChoice == "Spot 7")

local many = ROWS .. "TMulti/Right/Value"
T.check("multi shows All", w.text(many .. "/Text") == "All")
w.click(many)
w.click(LINES .. "2")
T.check("multi stores what is off", CFG.TMulti.Snow == true and CFG.TMulti.Basic == nil and C.allowed("TMulti", "Basic") and not C.allowed("TMulti", "Snow") and w.text(many .. "/Text") == "2 of 3 on" and popup().Visible == true, w.text(many .. "/Text"))
w.click("Popup/List/None")
T.check("None", w.text(many .. "/Text") == "None" and CFG.TMulti.Gold == true)
w.click("Popup/List/All")
T.check("All", w.text(many .. "/Text") == "All" and next(CFG.TMulti) == nil and saved().TMulti == nil) -- the file holds only what differs from the default
w.click(LINES .. "3")
w.click("Popup")
T.check("one log line for the whole visit", logged("Packs: 2 of 3 on") == 1 and logged("Packs:") == 1)

local num, area = ROWS .. "TSlide/Right/Number", ROWS .. "TSlide/Texts/Area"
T.check("slider", w.text(num) == "15%" and math.abs(w.at(area .. "/Track/Fill").Size.X.Scale - 0.15) < 0.001)
local track = w.at(area .. "/Track")
track.AbsolutePosition, track.AbsoluteSize = Vector2.new(100, 0), Vector2.new(200, 6)
local UIS = C.UserInputService
local function mouse(kind, x) return { UserInputType = Enum.UserInputType[kind], Position = Vector3.new(x, 0, 0), KeyCode = Enum.KeyCode.Menu } end
w.at(area).InputBegan:Fire(mouse("MouseButton1", 200))
UIS.InputChanged:Fire(mouse("MouseMovement", 243))
T.check("dragging shows, does not save yet", w.text(num) == "70%" and CFG.TSlide == 15, w.text(num))
UIS.InputEnded:Fire(mouse("MouseButton1", 243))
T.check("letting go saves", CFG.TSlide == 70 and saved().TSlide == 70 and logged("Share: 70%") == 1)
UIS.InputChanged:Fire(mouse("MouseMovement", 100))
T.check("no drag after that", w.text(num) == "70%")
w.type(num, "33 %", true)
T.check("typed number lands on the grid", CFG.TSlide == 35 and w.text(num) == "35%", CFG.TSlide)
w.type(num, "junk", true)
T.check("typed junk changes nothing", CFG.TSlide == 35 and w.text(num) == "35%")

local text = w.at(ROWS .. "TText/Texts/Area/Field")
text.Focused:Fire()
text.Text = "FREE, SNOW"
w.step(1)
T.check("typing is not disturbed or saved early", text.Text == "FREE, SNOW" and CFG.TText == "")
text.FocusLost:Fire()
text.FocusLost:Fire()
T.check("text saved once", CFG.TText == "FREE, SNOW" and saved().TText == "FREE, SNOW" and logged("Codes saved") == 1)
C.set("TText", "OTHER")
w.step(1)
T.check("a loaded profile shows", text.Text == "OTHER")

local button = ROWS .. "Reset counters/Right/Button"
T.check("button verb", w.text(button) == "Reset")
w.click(button)
T.check("asks first", ran == 0 and w.text(button) == "Sure?")
w.step(3.5)
T.check("the question goes away", w.text(button) == "Reset")
w.click(button)
w.click(button)
T.check("second click runs it and says so", ran == 1 and w.text(button) == "Reset" and w.text("Toasts/Toast1/Card/Text") == "Counters are zero" and w.at("Toasts/Toast1").Visible == true)

local key = ROWS .. "TKey/Right/Value"
local function press(name) UIS.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode[name], Position = Vector3.new() }, false) end
T.check("no key", w.text(key .. "/Text") == "None")
w.click(key)
T.check("asks for a key", w.text(key .. "/Text") == "Press a key")
press("RightControl")
T.check("key taken, the panel stays", CFG.TKey == "RightControl" and w.text(key .. "/Text") == "Right Ctrl" and w.at("Panel").Visible == true)
w.click(key)
press("Escape")
T.check("Escape keeps the old one", CFG.TKey == "RightControl")
w.click(key)
w.click(key)
T.check("a second click gives up", w.text(key .. "/Text") == "Right Ctrl")
w.click(key)
press("Backspace")
T.check("Backspace clears it", CFG.TKey == "" and w.text(key .. "/Text") == "None")

T.check("live line", w.text(ROWS .. "Last pack/Value") == "First")
T.check("live line in its colour", w.at(ROWS .. "Last pack/Value").TextColor3 == H.colors.good)
live = "second"
w.step(1)
T.check("live line follows", w.text(ROWS .. "Last pack/Value") == "Second")
T.check("a broken line is one log line and a dash", w.text(ROWS .. "Broken/Value") == "-" and logged("row Broken error") == 1)

-- a name too long for the right side gets a line of its own; buttons are higher on a touch screen
add({ kind = "choice", key = "TLong", default = "", title = "Room", values = { { "", "Best one you can beat" }, { "a", "A" } } })
w.step(1)
T.check("long names stand below the title", w.text(ROWS .. "TLong/Texts/Below/Area/Value/Text") == "Best one you can beat" and w.at(ROWS .. "TLong/Right/Value") == nil and w.at(ROWS .. "TChoice/Right/Value").Size.Y.Scale == 1)

-- themes change live, nothing is built again -----------------------------------------------------
local made, before = w.genv.made, w.at("Panel").BackgroundColor3
C.set("HubTheme", "Forest")
w.step(1)
T.check("theme", w.at("Panel").BackgroundColor3 ~= before and w.at("Panel").BackgroundColor3 == H.colors.side and w.at(ROWS .. "TTog/Texts/Title").TextColor3 == H.colors.text and w.genv.made == made)
C.set("HubAccent", "Pink")
w.step(1)
T.check("accent", w.at(tog .. "/Right/Switch").BackgroundColor3 == H.colors.accent and math.abs(H.colors.accent.R * 255 - 250) < 1)

-- hover and press
local b = w.at(value)
local rest = b.BackgroundColor3
b.MouseEnter:Fire()
local over = b.BackgroundColor3
b.MouseButton1Down:Fire()
local down = b.BackgroundColor3
b.MouseButton1Up:Fire()
b.MouseLeave:Fire()
T.check("hover and press", over ~= rest and down ~= over and b.BackgroundColor3 == rest)

-- drawing helpers
do -- a colour set at once wins over a fade that is still on its way: Roblox goes on drawing the fade
	local fades, real = {}, C.TweenService
	C.TweenService = { Create = function(_, inst, _, goal)
		local run: any = {}
		run.Play = function() table.insert(fades, function() if not run.off then for k, v in goal do inst[k] = v end end end) end
		run.Cancel = function() run.off = true end
		return run
	end }
	local x = H.new("TextLabel", { Name = "Probe", TextColor3 = "text", Parent = w.at("Panel") })
	H.color(x, "TextColor3", "soft", 0.2)
	H.color(x, "TextColor3", "bad")
	for _, finish in fades do finish() end
	T.check("a fade on its way does not paint over a new colour", #fades == 1 and x.TextColor3 == H.colors.bad, #fades)
	C.TweenService = real
	H.forget(x)
end
local set, bar = H.bar(w.at("Panel"))
set(0.5)
T.check("bar", bar:FindFirstChild("Fill").Size.X.Scale == 0.5)
set(0 / 0)
T.check("bar with junk", bar:FindFirstChild("Fill").Size.X.Scale == 0)
bar:Destroy()
for _, t in L.TABS do for i = 2, #t do T.check("icon " .. t[i][1], H.ICONS[H.tabIcon(t[i][1], t[i][4])] ~= nil) end end
for _, name in { "Home", "Progress", "Farming", "Upgrades", "Resets", "Items", "Rewards", "Teleports", "Player", "Visuals", "Server", "Interface", "Profiles", "Log" } do T.check("own icon " .. name, H.tabIcon(name) == name) end
T.check("a tab of the game: its icon or the neutral one", H.tabIcon("Pets", "Gem") == "Gem" and H.tabIcon("Pets") == "tab" and H.tabIcon("Pets", "no such") == "tab" and H.ICONS.tab ~= nil)

-- the logo is the first letter of the game, without tags and signs
T.check("name without tags", L.hubName("[UPD 3] Toy Tycoon! (x2)") == "Toy Tycoon!" and L.hubName("\u{1F384}Grow  a Garden") == "Grow a Garden" and L.hubName("[]") == "[]", L.hubName("[UPD 3] Toy Tycoon! (x2)"))
T.check("letter", L.hubLetter("[UPD 3] toy tycoon") == "T" and L.hubLetter("99 Nights") == "9" and L.hubLetter("") == "S" and L.hubLetter(nil) == "S")
do
	local logo = H.logo(w.at("Panel"), 20)
	T.check("logo", logo.Letter.Text == L.hubLetter(C.GAME.name) and logo.BackgroundColor3 == H.colors.accent and logo.Letter.TextColor3 == H.colors.onAccent)
	H.forget(logo)
end

-- notifications: three at most, a long one is not pushed out by short ones ---------------------------
w.step(10)
local function shown() local out = {} for i = 1, 4 do if w.at("Toasts/Toast" .. i) and w.at("Toasts/Toast" .. i).Visible then table.insert(out, w.text("Toasts/Toast" .. i .. "/Card/Text")) end end table.sort(out) return table.concat(out, ",") end
H.notify("reset", "good", 8)
for i = 1, 4 do H.notify("n" .. i) end
T.check("at most three", shown() == "n3,n4,reset", shown())
w.step(4.5)
T.check("short ones leave", shown() == "reset", shown())
w.step(4)
T.check("all gone", shown() == "", shown())
H.notify("same") H.notify("same")
T.check("the same text once", shown() == "same", shown())
w.step(5)
C.set("HubNotify", false)
H.notify("quiet")
T.check("switched off", shown() == "")
-- answers to a click come all the same, and a refusal has no green tick
local function sign() for i = 1, 3 do local t = w.at("Toasts/Toast" .. i) if t and t.Visible then for _, k in { "info", "good", "warn", "bad" } do if t.Card.Disc[k].Visible then return k end end end end return "none" end
add({ kind = "button", title = "Say no", fn = function() return "Press START first", "warn" end })
add({ kind = "button", title = "Say so", fn = function() return "Not possible right now" end })
add({ kind = "toggle", key = "PetNews", default = false, tells = true, title = "Pet messages" })
w.step(1)
w.click(ROWS .. "Say no/Right/Button")
w.step(0.2)
T.check("notifications off: a button still answers", shown() == "Press START first" and CFG.HubNotify == false, shown())
T.check("a refusal has no green tick", sign() == "warn", sign())
w.step(5)
w.click(ROWS .. "Say so/Right/Button")
w.step(0.2)
T.check("an answer without a kind is neutral", sign() == "info", sign())
w.step(5)
w.click(ROWS .. "PetNews")
w.step(0.2)
T.check("a message switch says that nothing will come", CFG.PetNews == true and string.find(shown(), "Show notifications", 1, true) ~= nil, shown())
w.step(9)
w.click(ROWS .. "PetNews")
w.step(0.2)
T.check("not when it is switched off", CFG.PetNews == false and shown() == "", shown())
C.set("HubNotify", true)
w.click(ROWS .. "PetNews")
w.step(0.2)
T.check("not with the notifications on", CFG.PetNews == true and shown() == "", shown())

-- the search shows the longest titles whole: 208 px in the font of the panel
w.type("Panel/Full/Header/Search/Field", "pet messages")
do
	local line = w.at("Popup/List/Scroll/Line1")
	local list = w.at("Popup/List").Size.X.Offset - 12
	local size = line:FindFirstChild("Text").Size.X
	T.check("search: room for long titles", w.text("Popup/List/Scroll/Line1/Text") == "Pet messages" and list * size.Scale + size.Offset >= 208, list * size.Scale + size.Offset)
	T.check("search: the tab still fits", list - (10 + list * size.Scale + size.Offset) - 10 >= 70)
end
w.type("Panel/Full/Header/Search/Field", "")

-- callbacks that fail
add({ kind = "button", title = "Try it", fn = function() error("no luck") end })
w.step(1)
w.click(ROWS .. "Try it/Right/Button")
T.check("a failing button is one log line", logged("no luck") == 1 and w.lastError == nil)

-- pages made by hand: options of the same tab come below ----------------------------------------------
local painted, narrow = 0, nil
H.page({ id = OTHER, build = function(p)
	narrow = p.narrow()
	local rows = H.card(p.left, "Zones", 1)
	H.stat(rows, "Here", function() return "Spawn", "good" end)
	H.text(p.wide, "small", { Name = "Note", Text = "wide text" })
	return { paint = function() painted += 1 end }
end })
add({ tab = OTHER, section = "Settings", kind = "toggle", key = "TPort", default = false, title = "Come back" })
w.step(1)
H.open(OTHER, "TPort")
local COLS = "Panel/Full/Stage/Pages/" .. OTHER .. "/Scroll/Content/"
T.check("hand-made page", narrow == false and painted >= 1 and w.text(COLS .. "Columns/Left/Zones/Rows/Here/Value") == "Spawn" and w.at(COLS .. "Wide").Visible == true, painted)
local made2 = w.at(COLS .. "Columns/Left/Settings") or w.at(COLS .. "Columns/Right/Settings")
T.check("options below it", made2 ~= nil and made2.LayoutOrder > 1 and H.rowOf("TPort").BackgroundTransparency == 0)
w.step(2)
T.check("the flash ends", H.rowOf("TPort").BackgroundTransparency == 1)
local n = painted
H.open(TAB)
w.step(2)
T.check("only the open page paints", painted == n)
T.check("nothing failed in the background", w.lastError == nil and C.stats.errors == 0, w.lastError)
w.Farm.stop()
H.notify("late")
T.check("harmless after stop", w.at("") == nil and w.lastError == nil)

-- reduce motion
w = world({ [C.SETTINGS_FILE] = '{"ReduceMotion":true}' })
w.Ctx.option({ tab = TAB, section = "Test", kind = "toggle", key = "TTog", default = true, title = "Open packs" })
w.step(1)
w.Ctx.Hub.open(TAB)
local tweens = w.genv.tweens
w.click(ROWS .. "TTog")
T.check("reduce motion: nothing slides", w.genv.tweens == tweens and w.Ctx.CFG.TTog == false)
w.Farm.stop()
T.done("hub")
