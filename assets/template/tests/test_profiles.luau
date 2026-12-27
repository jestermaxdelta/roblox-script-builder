-- The tabs Interface and Profiles (96_profiles.luau): pure functions, the profile file, texts from another PC, the page with the real library.
local T = require("../testlib").toy()
local serde = require("@lune/serde")
local FILE, SETS = T.GAME.slug .. "_profiles.json", T.GAME.slug .. "_settings.json"
local HOOK = "https://discord.com/api/webhooks/123/secret"
local function decode(s)
	return serde.decode("json", s)
end
local function has(s, part)
	return type(s) == "string" and string.find(string.lower(s), string.lower(part), 1, true) ~= nil
end
local count = 0
-- the skeleton and this part, with the kinds of options the other sections have
local function world(files, env, more)
	count += 1
	local w = T.world({ name = "prof" .. count, parts = { "95_hub.luau", "96_profiles.luau", more }, files = files, env = env })
	local C = w.Ctx
	local heard = {}
	w.heard = heard
	local function opt(o)
		o.changed = function(v)
			table.insert(heard, { o.key, v })
		end
		return C.option(o)
	end
	opt({ tab = "Farming", section = "Clicking", kind = "toggle", key = "AutoClick", default = true, title = "Click" })
	opt({ tab = "Farming", section = "Clicking", kind = "choice", key = "Spot", default = "", title = "Spot", values = function() return { "" } end })
	opt({ tab = "Upgrades", section = "Buy", kind = "toggle", key = "AutoBuy", default = true, title = "Buy upgrades" })
	opt({ tab = "Upgrades", section = "Buy", kind = "toggle", key = "AutoPotions", default = true, title = "Potions" })
	opt({ tab = "Upgrades", section = "Buy", kind = "multi", key = "UpgradesOff", default = {}, values = { "Luck", "Speed", "Value" }, title = "Which ones", needs = "AutoBuy" })
	opt({ tab = "Resets", section = "Rebirth", kind = "toggle", key = "AutoRebirth", default = true, title = "Rebirth" })
	opt({ tab = "Resets", section = "Rebirth", kind = "slider", key = "RebirthShare", default = 15, min = 0, max = 50, step = 5, title = "Time" })
	opt({ tab = "Rewards", section = "Rewards", kind = "toggle", key = "AutoRewards", default = true, title = "Rewards" })
	opt({ tab = "Rewards", section = "Rewards", kind = "toggle", key = "GiveGifts", default = false, title = "Give gifts away", ask = true })
	opt({ tab = "Rewards", section = "Codes", kind = "text", key = "Codes", default = "", title = "Codes" })
	opt({ tab = "Server", section = "Discord", kind = "text", key = "WebhookUrl", default = "", title = "Webhook" })
	opt({ tab = "Server", section = "Discord", kind = "toggle", key = "WebhookResets", default = false, title = "Resets" })
	opt({ tab = "Server", section = "Server", kind = "toggle", key = "RejoinKick", default = false, title = "Rejoin" })
	opt({ tab = "Server", section = "Server", kind = "text", key = "Friend", default = "", title = "Friend", private = true })
	C.setting("Ui", { x = 5, y = 6 })
	return w, C, C.CFG, C.profiles
end

-- pure code ----------------------------------------------------------------------------------
local w, C, CFG, P = world()
local L = w.Logic
T.check("name is cleaned", L.profName("  my\n  night \t run ") == "my night run", L.profName("  my\n  night \t run "))
T.check("name is cut by letters", L.profName(string.rep("ä", 40)) == string.rep("ä", 24) and #L.profName(string.rep("x", 40)) == 24)
T.check("no name", L.profName("   ") == "" and L.profName(nil) == "" and L.profName(5) == "")
T.check("broken letters in a name", L.profName("ab\255cd") == "abcd", L.profName("ab\255cd"))
T.check("first free number", L.profFree({ { name = "profile 1" }, { name = "Profile 3" } }) == "Profile 2")
T.check("private keys", L.profPrivate("StoppedAt") and L.profPrivate("Ui") and L.profPrivate("DiscordWebhook") and L.profPrivate("HookUrl") and not L.profPrivate("GiveGifts") and not L.profPrivate("AutoClick", nil, true))
T.check("private values", L.profPrivate("Codes", nil, "x " .. HOOK) and L.profPrivate("A", nil, "Discord.gg/x") and not L.profPrivate("Codes", nil, "WINTER, NEW"))
local slider = { kind = "slider", min = 80, max = 140, step = 5 }
T.check("slider value", L.profFit(slider, 100, 500) == 140 and L.profFit(slider, 100, -5) == 80 and L.profFit(slider, 100, 101) == 100 and L.profFit(slider, 100, 0 / 0) == nil
	and L.profFit(slider, 100, math.huge) == nil and L.profFit(slider, 100, "100") == nil)
T.check("choice value", L.profFit({ kind = "choice", values = { "a", { "b", "B" } } }, "a", "b") == "b" and L.profFit({ kind = "choice", values = { "a" } }, "a", "z") == nil)
T.check("list value", L.same(L.profFit({ kind = "multi" }, {}, { a = true, b = false, c = 1, [3] = true }), { a = true }) and L.profFit({ kind = "text" }, {}, { a = true }) == nil)
local function isReal(name)
	return name == "K"
end
T.check("no key chosen is kept, a key is never emptied", L.profFit({ kind = "key", default = "" }, "", "", isReal) == "" and L.profFit({ kind = "key", default = "RightControl" }, "RightControl", "", isReal) == nil
	and L.profFit({ kind = "key", default = "" }, "", "K", isReal) == "K" and L.profFit({ kind = "key", default = "" }, "", "nokey", isReal) == nil)
T.check("text value", L.profFit({ kind = "text" }, "", "a\nb") == nil and L.profFit({ kind = "text" }, "", string.rep("a", 501)) == nil and L.profFit({ kind = "text" }, "", "a b") == "a b")
T.check("time texts", L.profAgo(5) == "Saved just now" and L.profAgo(600) == "Saved 10 min ago" and L.profAgo(7300) == "Saved 2 h ago" and L.profAgo(90000) == "Saved yesterday"
	and L.profAgo(200000) == "Saved 2 days ago" and L.profAgo(-5) == "Saved" and L.profAgo(0 / 0) == "Saved")
T.check("text around the settings", L.profCut('here:\n```{"a":{"b":1}}``` ok') == '{"a":{"b":1}}' and L.profCut("nothing") == nil and L.profCut(string.rep("{", 70000)) == nil and L.profCut(nil) == nil)

-- the Interface options ------------------------------------------------------------------------
local want = { HubStyle = "Refined", HubTheme = "Graphite", HubAccent = "Theme", HubScale = 100, HubAlpha = 0, HubKey = "RightControl", ReduceMotion = false, HubNotify = true, HubStartMini = false }
for key, v in want do
	T.check("default " .. key, CFG[key] == v, CFG[key])
end
T.check("all news are on", type(CFG.HubNotifyOff) == "table" and C.allowed("HubNotifyOff", "Milestones") and #L.HUB_NOTIFY == 2)
local seen, long = {}, {}
for _, o in C.options do
	if o.tab == "Interface" or o.tab == "Profiles" then
		if o.key then
			T.check("one option for " .. o.key, not seen[o.key])
			seen[o.key] = true
		end
		if #(o.hint or "") > 60 or not o.title or not o.section then
			table.insert(long, tostring(o.title))
		end
	end
end
T.check("texts are short", #long == 0, table.concat(long, ", "))

-- save, load, overwrite, delete ------------------------------------------------------------------
CFG.WebhookUrl, CFG.StoppedAt = HOOK, 77
C.set("AutoClick", false)
C.set("RebirthShare", 30)
C.set("UpgradesOff", { Value = true })
C.set("Codes", "WINTER")
C.set("HubTheme", "Ocean")
local ok, text = P.save("  Night ")
T.check("saved", ok and text == "Saved as Night" and #P.list() == 1, text)
local file = decode(w.files[FILE])
local s = file.profiles[1].settings
T.check("file holds the settings", s.AutoClick == false and s.RebirthShare == 30 and s.UpgradesOff.Value == true and s.Codes == "WINTER" and s.HubTheme == "Ocean" and s.RejoinKick == false)
T.check("file holds nothing private", s.StoppedAt == nil and s.Ui == nil and s.WebhookUrl == nil and s.Friend == nil and not has(w.files[FILE], "webhooks") and not has(w.files[FILE], "Tester"), w.files[FILE])
ok, text = P.save("night")
T.check("a name only once", not ok and #P.list() == 1, text)
ok, text = P.save("")
T.check("a name by itself", ok and P.list()[2].name == "Profile 1", text)
C.set("UpgradesOff", { Luck = true })
T.check("a saved list is a copy", decode(w.files[FILE]).profiles[1].settings.UpgradesOff.Luck == nil)
C.set("AutoClick", true)
C.set("RebirthShare", 15)
C.set("HubTheme", "Forest")
CFG.StoppedAt, CFG.WebhookUrl = 99, HOOK .. "2"
table.clear(w.heard)
ok, text = P.load("Night")
T.check("loaded", ok and text == "Night loaded, 4 settings changed", text)
T.check("the values are back", CFG.AutoClick == false and CFG.RebirthShare == 30 and CFG.HubTheme == "Ocean" and CFG.UpgradesOff.Value == true and CFG.UpgradesOff.Luck == nil)
T.check("sections hear about it once", #w.heard == 3, #w.heard)
T.check("private settings stay", CFG.StoppedAt == 99 and CFG.WebhookUrl == HOOK .. "2" and CFG.Ui.x == 5)
T.check("saved in the settings file", decode(w.files[SETS]).RebirthShare == 30)
CFG.UpgradesOff.Speed = true -- the panel may change the list in place
ok, text = P.load("Night")
T.check("a loaded list is a copy", ok and CFG.UpgradesOff.Speed == nil and text == "Night loaded, 1 setting changed", text)
ok, text = P.load("Night")
T.check("load twice", ok and text == "Night loaded, nothing had to change", text)
C.set("RebirthShare", 45)
ok, text = P.overwrite("Night")
T.check("overwritten", ok and decode(w.files[FILE]).profiles[1].settings.RebirthShare == 45 and #P.list() == 2, text)
ok, text = P.delete("Profile 1")
T.check("deleted", ok and #decode(w.files[FILE]).profiles == 1 and #P.list() == 1, text)
ok, text = P.rename("Night", " Best  night ")
T.check("renamed", ok and text == "Night is now Best night" and #P.list() == 1 and decode(w.files[FILE]).profiles[1].name == "Best night" and decode(w.files[FILE]).profiles[1].settings.RebirthShare == 45, text)
T.check("the same name in other letters", P.rename("Best night", "NIGHT") and P.rename("NIGHT", "night") and P.list()[1].name == "night")
P.save("Day")
T.check("a taken name is refused", not P.rename("night", "DAY") and P.list()[1].name == "night" and select(2, P.rename("night", "Day")) == "That name is taken")
T.check("no name is refused", not P.rename("night", "  ") and not P.rename("night", nil) and not P.rename("nobody", "x"))
P.rename("night", "Night")
P.delete("Day")
T.check("gone is gone", not P.load("Profile 1") and not P.delete("Profile 1") and not P.overwrite("Profile 1"))
for i = 1, 40 do
	P.save("n" .. i)
end
T.check("a limit", #P.list() == L.PROF.most and not P.save("one more"), #P.list())

-- text for another PC ------------------------------------------------------------------------------
CFG.WebhookUrl, CFG.Codes = HOOK, "see " .. HOOK
local sent = P.text()
T.check("text without private things", not has(sent, "webhooks") and not has(sent, "secret") and not has(sent, "StoppedAt") and not has(sent, "\"Ui\"") and not has(sent, "Tester"), sent)
CFG.Codes = "WINTER"
sent = P.text()
local w2, C2, CFG2, P2 = world({})
CFG2.WebhookUrl = "mine"
ok, text = P2.paste("my settings:\n```" .. sent .. "```")
T.check("pasted on another PC", ok and CFG2.AutoClick == false and CFG2.RebirthShare == 45 and CFG2.HubTheme == "Ocean" and CFG2.Codes == "WINTER" and CFG2.WebhookUrl == "mine", text)
T.check("every setting arrived", P2.text() ~= nil and L.same(decode(P2.text()).settings.UpgradesOff, decode(sent).settings.UpgradesOff))
for _, junk in { "", "hello", "{", "{}", "[]", "null", '{"settings":5}', '{"settings":{}}', '{"settings":{"Nope":1}}', string.rep("x", 70000), "}{", '{"settings":[1,2]}' } do
	ok, text = P2.paste(junk)
	T.check("no settings text: " .. string.sub(junk, 1, 24), not ok and text == "This is not a settings text", text)
end
T.check("no text at all", not P2.paste(nil) and not P2.paste(5))
local evil = serde.encode("json", { settings = { AutoClick = "yes", Move = "Fly", RebirthShare = 1e9, HubKey = "Nope", HubScale = 3, HubTheme = 5, Codes = "a\nb", StoppedAt = 5, Ui = { x = 1 },
	WebhookUrl = "https://bad.example/x", Spot = "https://bad.example", UpgradesOff = { Value = 1, Luck = true }, Injected = true, AutoBuy = false } })
ok, text = P2.paste(evil)
T.check("only known settings of the right kind", ok and CFG2.AutoClick == false and CFG2.Move == "Teleport" and CFG2.RebirthShare == 50 and CFG2.HubKey == "RightControl" and CFG2.HubScale == 80
	and CFG2.HubTheme == "Ocean" and CFG2.Codes == "WINTER" and CFG2.StoppedAt == 0 and CFG2.Ui.x == 5 and CFG2.WebhookUrl == "mine" and CFG2.Spot == "" and CFG2.UpgradesOff.Luck == true
	and CFG2.UpgradesOff.Value == nil and CFG2.Injected == nil and CFG2.AutoBuy == false, text)
T.check("a key of the keyboard", P2.paste('{"settings":{"HubKey":"K"}}') and CFG2.HubKey == "K")
T.check("no key at all", not P2.paste('{"settings":{"HubKey":"GetEnumItems"}}') and not P2.paste('{"settings":{"HubKey":"Escape"}}') and not P2.paste('{"settings":{"HubKey":""}}') and CFG2.HubKey == "K")
T.check("a spot that is not open yet", P2.paste('{"settings":{"Spot":"Moon"}}') and CFG2.Spot == "Moon")

-- take back, ready-made profiles, reset ---------------------------------------------------------------
w, C, CFG, P = world({})
T.check("nothing to take back", not P.undo())
local names = {}
for _, r in P.ready() do
	table.insert(names, r.name)
	T.check("short hint: " .. r.name, #r.hint <= 60 and #r.name <= 24)
end
T.check("ready-made profiles", table.concat(names, ",") == "All automatic,Only rewards", table.concat(names, ","))
C.set("HubTheme", "Crimson")
C.set("AutoStart", true)
C.set("WebhookResets", true)
C.set("Move", "Walk")
ok, text = P.loadReady("All automatic")
T.check("all automatic", ok and CFG.AutoRebirth and CFG.AutoBuy and CFG.Move == "Teleport", text)
T.check("the look and the start stay", CFG.HubTheme == "Crimson" and CFG.AutoStart == true and CFG.WebhookResets == true)
ok, text = P.loadReady("Only rewards")
T.check("only rewards", ok and not CFG.AutoClick and not CFG.AutoBuy and not CFG.AutoRebirth and not CFG.AutoPotions and CFG.AutoRewards and CFG.AntiAfk and not CFG.GiveGifts, text)
ok, text = P.undo()
T.check("taken back", ok and CFG.AutoClick and CFG.AutoBuy and CFG.AutoRebirth, text)
P.loadReady("Only rewards")
P.loadReady("All automatic")
T.check("everything automatic", CFG.AutoPotions and CFG.AutoRebirth and CFG.AutoClick and CFG.HubTheme == "Crimson")
T.check("an unknown one", not P.loadReady("nope"))
CFG.HubNotifyOff.Problems = true -- in place: the default must not follow
CFG.WebhookUrl, CFG.StoppedAt = HOOK, 55
P.save("keep")
ok, text = P.reset()
T.check("reset", ok and CFG.HubTheme == "Graphite" and CFG.AutoStart == false and CFG.WebhookResets == false and C.allowed("HubNotifyOff", "Problems"), text)
T.check("reset keeps the window, the address and the profiles", CFG.Ui.x == 5 and CFG.WebhookUrl == HOOK and CFG.StoppedAt == 55 and #P.read() == 1)
P.undo()
T.check("a reset can be taken back", CFG.HubTheme == "Crimson" and CFG.AutoStart and not C.allowed("HubNotifyOff", "Problems"))

-- damaged files ------------------------------------------------------------------------------------------
local good = { name = "Good", at = 5, settings = { AutoClick = false } }
for name, content in {
	empty = "", text = "hello", cut = '{"version":1,"profiles":[{"name":"a","set', null = "null", number = "5", list = "[1,2]", noList = '{"profiles":5}',
} do
	w, C, CFG, P = world({ [FILE] = content })
	T.check("damaged file: " .. name, #C.off == 0 and #P.list() == 0 and CFG.AutoClick == true)
	ok, text = P.save("New")
	T.check("saving after a damaged file: " .. name, ok and #decode(w.files[FILE]).profiles == 1 and w.files[T.GAME.slug .. "_profiles_damaged.json"] == content, text)
end
w, C, CFG, P = world({ [FILE] = serde.encode("json", { profiles = { good, 5, "x", { name = 5 }, { name = "No settings" }, { name = "good", settings = {} }, { name = "Odd", at = "x", settings = { AutoClick = "no" } } } }) })
T.check("the good profiles of a damaged file stay", #P.list() == 2 and P.list()[1].name == "Good" and P.list()[2].at == 0)
T.check("a good one loads", P.load("Good") and CFG.AutoClick == false)
ok, text = P.load("Odd")
T.check("one without a usable setting", not ok and text == "Odd holds no settings that fit", text)

-- a file that cannot be opened is never written over; an executor without files
w, C, CFG, P = world({ [FILE] = serde.encode("json", { profiles = { good } }) })
local text0 = w.files[FILE]
w.files[FILE] = 5 -- readfile gives no text
ok, text = P.save("New")
T.check("a file that cannot be read stays", not ok and w.files[FILE] == 5 and #P.list() == 0, text)
w.files[FILE] = text0
T.check("and is back later", #P.read() == 1 and P.save("New") and #P.list() == 2)

-- the page, with the real library and a small stand-in for the window ------------------------------------------
local roblox = require("@lune/roblox")
local function open(files)
	count += 1
	local w = T.world({ name = "profpage" .. count, files = files or {}, parts = { "95_hub.luau", "96_profiles.luau" } })
	local H = w.Ctx.Hub
	H.screen = H.new("ScreenGui", { Name = "Stand", Enabled = true, Parent = w.Ctx.LocalPlayer.PlayerGui })
	local said, slim = {}, false
	H.notify = function(text, kind)
		table.insert(said, { text, kind })
	end
	local wide = H.box({ Name = "Wide", Size = roblox.UDim2.fromOffset(570, 0), Parent = H.screen })
	local more = H.card(wide, "More", 2)
	local paints = {}
	local page = H.collect(paints, H.pages.Profiles.build, { wide = wide, left = wide, right = wide, narrow = function()
		return slim
	end })
	local rows = {}
	for _, o in w.Ctx.options do
		if o.tab == "Profiles" or o.tab == "Interface" then
			rows[o.key or o.title] = H.collect(paints, H.control, more, o)
		end
	end
	local v = { w = w, C = w.Ctx, CFG = w.Ctx.CFG, H = H, said = said, page = page, rows = rows, card = wide["Your profiles"].Rows }
	function v.last()
		local x = said[#said]
		return x and x[1] or "", x and x[2] or ""
	end
	function v.narrow(yes)
		slim = yes
		page.paint()
	end
	function v.saved() -- the names on the page in their order
		local out = {}
		for _, r in v.card:GetChildren() do
			local name = string.match(r.Name, "^Profile (.+)")
			if name then
				table.insert(out, { name, r.LayoutOrder })
			end
		end
		table.sort(out, function(a, b)
			return a[2] < b[2]
		end)
		for i, x in out do
			out[i] = x[1]
		end
		return table.concat(out, ",")
	end
	function v.press(name, button)
		local b = v.card:FindFirstChild("Profile " .. name):FindFirstChild(button, true)
		b.Activated:Fire()
		return b
	end
	return v
end
local function name(v, text, enter)
	local area = v.card.Save.Texts.Area
	area.Field.Text = text
	if enter then
		area.Field.FocusLost:Fire(true)
	else
		area.SaveButton.Activated:Fire()
	end
	return area.Field.Text
end
local v = open()
T.check("page without profiles", v.card.Empty.Visible == true and v.saved() == "")
T.check("saved from the page", name(v, "Night") == "" and v.saved() == "Night" and v.card.Empty.Visible == false and v.last() == "Saved as Night", v.last())
T.check("Enter saves too", name(v, "Day", true) == "" and v.saved() == "Night,Day")
v.card.Save.Texts.Area.Field.FocusLost:Fire(false)
T.check("leaving the field saves nothing", v.saved() == "Night,Day")
T.check("a taken name stays in the field, with the reason next to it", name(v, "day") == "day" and v.card.Save.Texts.Hint.Text == "That name is taken. Use Overwrite" and select(2, v.last()) == "warn")
local hint = v.card["Profile Night"].Texts.Hint
T.check("in use", hint.Text == "In use. Saved just now", hint.Text)
v.C.set("HubScale", 120)
v.w.step(700)
v.page.paint()
T.check("no longer in use", hint.Text == "Saved 11 min ago", hint.Text)
v.press("Night", "Load")
T.check("loaded from the page", v.CFG.HubScale == 100 and v.last() == "Night loaded, 1 setting changed" and string.sub(hint.Text, 1, 6) == "In use", v.last())
T.check("the reason is gone", v.card.Save.Texts.Hint.Text ~= "That name is taken. Use Overwrite")
local b = v.press("Night", "Delete")
T.check("one click deletes nothing", v.saved() == "Night,Day" and b.Text == "Sure?", b.Text)
v.w.step(4)
T.check("the question goes away", b.Text == "Delete")
v.press("Night", "Delete")
v.w.step(1)
v.press("Night", "Delete")
T.check("the second click deletes", v.saved() == "Day" and v.last() == "Night deleted", v.saved())
v.C.set("HubAlpha", 20)
v.press("Day", "Overwrite")
v.press("Day", "Overwrite")
v.C.set("HubAlpha", 0)
v.press("Day", "Load")
T.check("overwritten from the page", v.CFG.HubAlpha == 20 and v.saved() == "Day")
v.narrow(true)
local row = v.card["Profile Day"]
T.check("narrow page: buttons on their own line", row.Texts:FindFirstChild("Area") ~= nil and row.Texts.Area:FindFirstChild("Load") ~= nil and row.Right.Visible == false and v.saved() == "Day")
v.press("Day", "Load")
v.narrow(false)
T.check("wide page: buttons on the right", v.card["Profile Day"].Right:FindFirstChild("Load") ~= nil and v.saved() == "Day")
-- a new name: the button puts the old name into the field above
v.press("Day", "Rename")
local save = v.card.Save.Texts
T.check("rename asks for the name", save.Area.Field.Text == "Day" and save.Title.Text == "New name for Day" and save.Area.SaveButton.Text == "Rename", save.Title.Text)
T.check("renamed from the page", name(v, "Noon", true) == "" and v.saved() == "Noon" and save.Title.Text == "Save these settings" and save.Area.SaveButton.Text == "Save" and v.last() == "Day is now Noon", v.last())
v.press("Noon", "Rename")
v.press("Noon", "Rename")
T.check("a second click takes it back", save.Area.Field.Text == "" and save.Area.SaveButton.Text == "Save" and v.saved() == "Noon")
name(v, "Two")
v.press("Two", "Rename")
T.check("a taken new name stays in the field", name(v, "noon") == "noon" and save.Hint.Text == "That name is taken" and save.Area.SaveButton.Text == "Rename" and v.saved() == "Noon,Two", save.Hint.Text)
name(v, "Two")
T.check("the same name ends it", save.Area.SaveButton.Text == "Save" and save.Area.Field.Text == "")
v.press("Two", "Delete")
v.press("Two", "Delete")
v.press("Noon", "Rename")
name(v, "Day")
-- another game window on this PC saved one
local other = decode(v.w.files[FILE])
table.insert(other.profiles, { name = "Other", at = 1, settings = { HubScale = 90 } })
v.w.files[FILE] = serde.encode("json", other)
name(v, "Third")
T.check("profiles of a second window stay", v.saved() == "Day,Other,Third" and #decode(v.w.files[FILE]).profiles == 3, v.saved())
-- the rows the panel draws by itself
local function run(title)
	v.rows[title].row.Right.Button.Activated:Fire()
	return v.last()
end
T.check("copy", run("Copy settings") == "Copied. Paste it on your other PC" and decode(v.w.genv.clip).settings.HubAlpha == 20, v.last())
local clip = v.w.genv.clip
T.check("undo", run("Undo last load") == "The settings from before are back", v.last())
run("Reset all settings")
T.check("reset asks first", v.CFG.HubAlpha == 0 or v.CFG.HubAlpha == 20)
local alpha = v.CFG.HubAlpha
v.C.set("HubAlpha", 35)
v.w.step(4)
run("Reset all settings")
T.check("one click resets nothing", v.CFG.HubAlpha == 35, alpha)
run("Reset all settings")
T.check("the second one does", v.CFG.HubAlpha == 0 and string.find(v.last(), "All settings reset", 1, true) ~= nil, v.last())
local paste = v.rows.PasteSettings.row.Texts.Area.Field
paste.Text = clip
paste.FocusLost:Fire(true)
v.w.step(0.1)
v.rows.PasteSettings.paint()
T.check("paste", v.CFG.HubAlpha == 20 and paste.Text == "" and v.CFG.PasteSettings == "" and not has(v.w.files[SETS], "game"), v.last() .. " " .. paste.Text)
paste.Text = "junk"
paste.FocusLost:Fire(true)
v.rows.PasteSettings.paint()
T.check("paste junk", v.last() == "This is not a settings text" and select(2, v.last()) == "warn" and paste.Text == "")
T.check("ready-made rows", v.rows["All automatic"] ~= nil and v.rows["Only rewards"] == nil) -- this small world has no farm switches
-- theme and accent reach the library
local function rgb(c)
	return ("%d,%d,%d"):format(math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255))
end
v.C.set("HubTheme", "Forest")
local L2 = v.w.Logic
local function pal(theme, accent, k)
	return table.concat(L2.hubPalette(theme, accent)[k], ",")
end
T.check("the theme changes live", rgb(v.H.colors.bg) == pal("Forest", "Theme", "bg") and rgb(v.H.colors.accent) == pal("Forest", "Theme", "accent"), rgb(v.H.colors.bg))
v.C.set("HubAccent", "Rose")
T.check("the accent too", rgb(v.H.colors.accent) == pal("Forest", "Rose", "accent") and rgb(v.H.colors.ownAccent) == pal("Forest", "Theme", "accent"), rgb(v.H.colors.accent))
T.check("every theme and accent of the library can be chosen", #v.rows.HubAccent.option.values == #L2.HUB_ACCENTS + 1 and #v.rows.HubTheme.option.values == #L2.HUB_THEMES)
v = open({ [SETS] = serde.encode("json", { HubTheme = "Ocean", HubNotify = false }) })
T.check("the saved theme is there from the start", rgb(v.H.colors.bg) == pal("Ocean", "Theme", "bg"))
T.check("no errors in the panel", v.C.stats.errors == 0 and #v.C.off == 0)
for _, l in v.C.LOG do
	T.check("no fault in the log", not has(l, "error"), l)
end

-- the whole script: every setting of every section goes into a text and comes back ---------------------------------
w = T.world({ name = "proffull" })
w.errorsOk = true -- the fake world lacks a few things a changed setting may touch
C, CFG, P = w.Ctx, w.Ctx.CFG, w.Ctx.profiles
L = w.Logic
T.check("the section runs in the whole script", P ~= nil and not table.find(C.off, "profiles"), table.concat(C.off, ", "))
local start = P.text()
local own, private, changed = {}, {}, 0
for _, o in C.options do
	if o.key and o.key ~= "PasteSettings" then
		own[o.key] = o
		if L.profPrivate(o.key, o, nil) then
			table.insert(private, o.key)
		end
	end
end
T.check("no private value of the whole script is a farm switch", #private < 8, table.concat(private, ","))
for key, o in own do
	local v = CFG[key]
	if o.kind == "toggle" then
		C.set(key, not v)
	elseif o.kind == "slider" then
		C.set(key, v == o.max and o.min or o.max)
	elseif o.kind == "multi" then
		C.set(key, { Something = true })
	elseif o.kind == "choice" and type(o.values) == "table" then
		local last = o.values[#o.values]
		C.set(key, type(last) == "table" and last[1] or last)
	elseif o.kind == "text" then
		C.set(key, L.profPrivate(key, o, nil) and HOOK or "ABC")
	end
end
local other2 = P.text()
T.check("nothing private in the text of the whole script", not has(other2, "webhooks/") and not has(other2, "secret") and not has(other2, "Tester"))
T.check("reset gives the start again", P.reset() and P.text() == start or serde.encode("json", decode(P.text()), false) == serde.encode("json", decode(start), false))
for key, o in own do
	if not L.profPrivate(key, o, nil) then
		local d = o.default
		if not L.same(CFG[key], d) then
			T.check("default again: " .. key, false, tostring(CFG[key]))
		end
		changed += 1
	end
end
ok, text = P.paste(other2)
local a, b2 = decode(other2).settings, decode(P.text()).settings
for key, v in a do
	if not L.same(v, b2[key]) then
		T.check("came back: " .. key, false, tostring(v) .. " " .. tostring(b2[key]))
	end
end
T.check("all settings were looked at", changed > 8, changed)
P.reset()
local kept = {}
for _, key in { "HubTheme", "HubScale", "RejoinKick", "AutoStart" } do
	if own[key] then
		kept[key] = CFG[key]
	end
end
T.check("every ready-made profile is there", #P.ready() >= (L.VIS_AFK and 3 or 2), #P.ready())
for _, r in P.ready() do
	P.reset()
	T.check("ready-made in the whole script: " .. r.name, P.loadReady(r.name))
	for key, v in kept do
		T.check(r.name .. " leaves " .. key, CFG[key] == v)
	end
	for key, v in r.settings do
		if not L.same(CFG[key], v) then
			T.check(r.name .. " sets " .. key, false, tostring(CFG[key]))
		end
	end
end
if L.VIS_AFK then -- 92_visuals is there
	P.loadReady("AFK night")
	for _, key in L.VIS_AFK do
		T.check("AFK night: " .. key, CFG[key] == true)
	end
	T.check("AFK night farms on", CFG.AntiAfk)
	P.loadReady("All automatic")
	T.check("a normal screen in the morning", CFG[L.VIS_AFK[1]] == false)
end
w.Farm.stop()

-- what a game adds: kinds of messages, ready-made profiles ------------------------------------------------------------
do
	local fs, process = require("@lune/fs"), require("@lune/process")
	local src = T.script({ "95_hub.luau", "96_profiles.luau" })
	local at = string.find(src, 'Ctx.part("96_profiles"', 1, true)
	src = string.sub(src, 1, at - 1) .. [[
		Ctx.option({ tab = "Farming", section = "Fights", kind = "toggle", key = "AutoBoss", default = true, title = "Bosses" })
		table.insert(Logic.HUB_NOTIFY, 1, "Bosses")
		Ctx.milestones = { { kind = "Resets", value = function() return 1 end, text = tostring } }
		Ctx.READY = { { name = "No bosses", hint = "The rest stays automatic", set = { AutoBoss = false } }, { name = "Not in this game", hint = "", set = { Nope = true } } }
	]] .. string.sub(src, at)
	local w = T.world({ name = "profgame", source = src })
	local P, names, kinds = w.Ctx.profiles, {}, nil
	for _, r in P.ready() do table.insert(names, r.name) end
	T.check("ready-made profiles of the game", table.concat(names, ",") == "All automatic,No bosses", table.concat(names, ","))
	T.check("and it loads", P.loadReady("No bosses") and w.Ctx.CFG.AutoBoss == false and P.loadReady("All automatic") and w.Ctx.CFG.AutoBoss == true)
	for _, o in w.Ctx.options do if o.key == "HubNotifyOff" then kinds = o.values() end end
	T.check("kinds of messages of the game", kinds ~= nil and table.concat(kinds, ",") == "Resets,Bosses,Milestones,Problems", kinds and table.concat(kinds, ","))
	w.Farm.stop()
end

-- the settings file holds only what differs from its default: profiles, reset and a new start still mean the same --------------------
do
	local w = world({})
	local C = w.Ctx
	local P = C.profiles
	C.set("AutoClick", false)
	C.set("RebirthShare", 30)
	C.set("UpgradesOff", { Luck = true })
	T.check("round trip: saved", P.save("Night"))
	local night = decode(w.files[SETS])
	local function same(a, b)
		return a.AutoClick == false and b.AutoClick == false and a.RebirthShare == 30 and b.RebirthShare == 30 and a.UpgradesOff.Luck == true and b.UpgradesOff.Luck == true and a.AutoPotions == nil and b.AutoPotions == nil
	end
	P.reset()
	local s = decode(w.files[SETS])
	T.check("round trip: after a reset the file holds no choice", s.AutoClick == nil and s.RebirthShare == nil and s.UpgradesOff == nil, w.files[SETS])
	local w2 = world({ [SETS] = w.files[SETS], [FILE] = w.files[FILE] })
	local C2 = w2.Ctx
	T.check("round trip: defaults on the next server", C2.CFG.AutoClick == true and C2.CFG.RebirthShare == 15 and next(C2.CFG.UpgradesOff) == nil)
	local ok, text = C2.profiles.load("Night")
	T.check("round trip: the profile brings everything back", ok and text == "Night loaded, 3 settings changed" and C2.CFG.AutoClick == false and C2.CFG.RebirthShare == 30 and C2.CFG.UpgradesOff.Luck == true, text)
	T.check("round trip: and the file is the one from before", same(decode(w2.files[SETS]), night), w2.files[SETS])
	local w3 = world({ [SETS] = w2.files[SETS], [FILE] = w2.files[FILE] })
	T.check("round trip: also after one more start", w3.Ctx.CFG.AutoClick == false and w3.Ctx.CFG.RebirthShare == 30 and w3.Ctx.CFG.UpgradesOff.Luck == true)
	-- a profile made of defaults takes a choice away again
	w3.Ctx.profiles.loadReady("All automatic")
	T.check("round trip: a ready-made profile clears the file", decode(w3.files[SETS]).RebirthShare == nil and w3.Ctx.CFG.RebirthShare == 15, w3.files[SETS])
	for _, x in { w, w2, w3 } do x.Farm.stop() end
end

do -- a text from somebody else, pasted into the real field of the whole panel
	local w = world({}, nil, "97_ui.luau")
	local C, CFG = w.Ctx, w.Ctx.CFG
	local function shown(part) -- a message in the corner
		for _, d in C.LocalPlayer.PlayerGui:FindFirstChild("ScriptFarmPanel"):GetDescendants() do
			if d.ClassName == "TextLabel" and d.Parent.Name == "Card" and d.Parent.Parent.Visible and string.find(d.Text, part, 1, true) then
				return d.Text
			end
		end
		return nil
	end
	local function calm()
		return CFG.GiveGifts == false and CFG.AutoStart == false and CFG.RejoinKick == false and CFG.AntiAfk == true and CFG.HubNotify == true and CFG.Codes == "" and CFG.HubKey == "RightControl"
	end
	local foreign = '{"settings":{"HubTheme":"Ocean","HubNotify":false,"GiveGifts":true,"RejoinKick":true,"AutoStart":true,"AntiAfk":false,"HubKey":"P","Codes":"aa,ab"}}'
	C.set("PasteSettings", foreign)
	T.check("foreign text: the harmless part is loaded, the rest waits", CFG.HubTheme == "Ocean" and calm())
	local said = shown("Settings loaded, 1 setting changed. Paste the text once more to set these too: ") or ""
	T.check("foreign text: says which ones wait", said ~= "", said)
	for _, key in { "GiveGifts", "AutoStart", "RejoinKick", "AntiAfk", "HubNotify", "HubKey", "Codes" } do
		local title = "?"
		for _, o in C.options do
			title = o.key == key and o.title or title
		end
		T.check("foreign text: names " .. key, string.find(said, title, 1, true) ~= nil, title .. " / " .. said)
	end
	C.set("PasteSettings", '{"settings":{"GiveGifts":true}}')
	T.check("another text asks again", calm() and shown("Nothing changed yet. Paste the text once more") ~= nil)
	C.set("PasteSettings", foreign)
	w.step(200)
	C.set("PasteSettings", foreign)
	T.check("much later it asks again", calm())
	C.set("PasteSettings", foreign)
	T.check("the same text once more loads everything", CFG.GiveGifts and CFG.AutoStart and CFG.RejoinKick and CFG.AntiAfk == false and CFG.HubNotify == false and CFG.Codes == "aa,ab" and CFG.HubKey == "P")
	T.check("the result is shown with the notifications off", shown("Settings loaded, 7 settings changed") ~= nil)
	C.set("HubTheme", "Midnight")
	C.set("HubNotify", true)
	C.set("PasteSettings", '{"settings":{"HubTheme":"Forest","HubKey":"K"}}')
	C.set("PasteSettings", '{"settings":{"HubTheme":"Forest","HubKey":"K"}}')
	T.check("both steps are in", CFG.HubTheme == "Forest" and CFG.HubKey == "K")
	C.profiles.undo()
	T.check("Undo takes both steps back", CFG.HubTheme == "Midnight" and CFG.HubKey == "P", CFG.HubTheme .. " " .. CFG.HubKey)
	-- the key that anti AFK presses
	local ok = C.profiles.paste('{"settings":{"HubKey":"F15","StartKey":"F15"}}')
	T.check("F15 is no key for the panel", not ok and CFG.HubKey == "P" and (CFG.StartKey or "") == "", CFG.HubKey)
	w.Farm.stop()
	-- a text full of braces
	local cut, t0 = w.Logic.profCut, os.clock()
	T.check("only braces hold no settings", cut('{"settings":{' .. string.rep("{", 20000)) == nil)
	T.check("and that is known at once", os.clock() - t0 < 1, os.clock() - t0)
	T.check("first to last brace", cut("}a{b}c}d{") == "{b}c}" and cut("{}") == "{}" and cut("}{") == nil and cut("}") == nil and cut("") == nil)
end

T.done("profiles")
