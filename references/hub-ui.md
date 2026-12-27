# The panel: parts 95 to 97

The panel is finished code. For a new game you fill in names, tabs and options; you do not draw anything. `95_hub.luau` is the library (`Ctx.Hub`, called H below: colours, controls, lists, notifications), `97_ui.luau` is the window (title bar, sidebar, pages, search, small bar, problem line). `95_style_refined.luau` is the standard look, **Refined**, in the theme **Graphite**: a new project opens with it and needs no change for that. Without that file, or when it throws, the panel shows **Classic**, the look of the other two files, and the farm goes on. `96_pages.luau` adds Home, Progress and Log, `96_profiles.luau` adds Interface and Profiles. Every part from 90 on may be missing: `if Ctx.Hub then`.
Rarity RNG used this panel live. Tabs, a switch and the whole look were seen in the game. Dragging, dropdowns on every tab and phones were only tested on the bench: **not verified live**. The fallback to Classic and extra groups were tested on the bench only.

## Contents
1. [The look and why](#1-the-look-and-why)
2. [A white picture is the capture, not the panel](#2-a-white-picture-is-the-capture-not-the-panel)
3. [What you change for a game](#3-what-you-change-for-a-game)
4. [Options: all kinds and fields](#4-options-all-kinds-and-fields)
5. [A whole tab as an example](#5-a-whole-tab-as-an-example)
6. [Titles and hints](#6-titles-and-hints)
7. [A page made by hand](#7-a-page-made-by-hand)
8. [What the panel shows at any time](#8-what-the-panel-shows-at-any-time)
9. [News](#9-news)
10. [Traps](#10-traps)
11. [Check list and sizes](#11-check-list-and-sizes)
12. [Styles: Refined, Classic, another one](#12-styles-refined-classic-another-one)

## 1. The look and why

The first design was an artistic page around one big picture. It looked impressive and was slow to use, and it was thrown away for this one: a well-known kind of window, done very well. Do not invent an art style, do not put decoration where a setting could stand.
Of 23 looks tried later, the calmest one was kept: Refined in Graphite. Start from it, do not design a new one.

| Decision | Why |
|---|---|
| Sidebar with many tabs in groups, one page with cards | a player finds a setting by its place, not by scrolling one long list |
| Refined: a rail with the groups, beside it only the tabs of the open group | the sidebar never has to be scrolled, also with six groups or on a phone |
| Refined: plain plates without borders, one light only, behind the next goal | the eye goes to the goal first, settings stay quiet |
| Title left, control right, one grey line of hint below | the eye runs down one edge |
| Two columns from 560 px page width, else one | short lines, less scrolling, and phones work with the same code |
| Text 18 and 16, titles 22 to 24, only the names on the rail are 14 | Builder Sans: TextSize is the line height, the letters are 1/1.26 of it. 18 looks like 14 px in a browser |
| Soft text has a contrast of 5:1 or more, tested for every theme | the panel lies over a bright, moving game |
| One accent colour; green, yellow and red only mean good, warning, problem | a second bright colour makes both worthless |
| No emoji, no pictures | an asset id can be deleted or blocked and leaves a white box. The logo is the first letter of the game, the icons are frames |
| Light shows state: it runs around the window edge while the farm works, stands still after STOP and turns yellow for a problem | the player sees from the corner of the eye whether it runs. Glow that says nothing is only noise |
| Classic: gradients in three places only: what is on or filled (accent to partner colour), the sky behind the page title, lit card edges | everywhere else they fight with the text |
| One thing glides: the light behind the selected tab moves to the next one | the eye follows it, so the change of page needs no other effect |
| Titles and big numbers in Builder Extended, all else in Builder Sans | a wide letter makes a number a headline without more size |
| Motion 0.12 to 0.3 s, endless loops only for the state light, all off with "Reduce motion" | longer motion makes the panel feel slow |
| START/STOP, state and Anti AFK stay in sight on every tab | these are the three things a player looks for |

| | Refined | Classic |
|---|---|---|
| Window, smallest | 852x556, 600x380 | 780x520, 520x360 |
| Title bar, sidebar, menu on phones | 56, 208, 268 | 44, 172, 224 |
| Rail | 58, up to 78 for a long group name | none |
| Small bar | 384x64 | 420x56 |

Both: rows 40 or more, toggle 40x22, touch targets 36 or more. Seven themes, eight accents, each with a partner colour for the gradients (`to`). The first theme in `Logic.HUB_THEMES` is the standard.
Only values that differ from the standard are saved. So a player who chose a theme or a style keeps it, and one who never chose gets the new standard.

## 2. A white picture is the capture, not the panel

The first picture sent to the user came from `PrintWindow`, and that gives a white image for the Roblox window. Panel and game were fine.
**Rule:** open every picture yourself before you send it. For the live window `CopyFromScreen` on the window rectangle worked; ask `WindowFromPoint` first whether another window covers it. Everything else (sizes, themes, long texts) is drawn without Roblox by `ui_preview/`.

## 3. What you change for a game

| What | Where |
|---|---|
| Name, version, file names | `GAME` in `00_skeleton`. The title drops tags: "[UPD 3] Toy Tycoon (x2)" becomes "Toy Tycoon", logo letter T |
| Tabs | `Logic.TABS` in `01_logic`: `{ "Group", { "Id", "Name", "One line below the title", "Icon" } }`. A tab nobody puts anything into stays hidden |
| Groups | one more entry in the same list: `{ "Christmas", icon = "Gift", { "Xmas", "Christmas", "The winter event" } }`. Without `icon` it shows the icon of its first tab. Up to six groups fit in every size, names up to about 10 letters. Without a filled tab the group stays hidden |
| Parts of a long tab | `Logic.SUBTABS` in `01_logic`: `Visuals = { { "FPS", { "More FPS", "AFK screen" } }, { "World", { "Picture" } } }` = tab, then one short word and the titles of its cards. A card named nowhere stands in the last part. Use it from about six cards. Search and `H.open` find a setting in its part |
| Icon | found by the id: Home Progress Farming Upgrades Resets Items Rewards Teleports Player Visuals Server Interface Profiles Log. Spare ones for the fourth field: `Gem Ring Drop Castle Gift`. Else a neutral one |
| Names of parts for the player | `Logic.UI_PARTS = { pets = "pets" }` in `01_logic`, used in "Pets could not start" |
| Where the game's own buttons are | `GAME.hud = { { "Main/Cash", 0.08, 0.53, 0.16, 0.06, 50 } }`: path below PlayerGui, centre x and y, width and height as shares of the screen, weight 50 = always there, 1 = now and then. Without the list the visible frames are measured 3, 10 and 30 s after the start (not verified live). A place the player chose always wins |
| Milestones that become messages | `Ctx.REPORT.marks` in `05_game`, see section 9 |

## 4. Options: all kinds and fields

A part describes an option, the panel draws it. The part reads the value as `CFG.Key` in its loop. Options may be added later, also while the tab is open.

| kind | Value in CFG | Looks like | Own fields |
|---|---|---|---|
| `toggle` | true/false | switch, the whole row is the button | `tells = true`: it only shows messages, so switching it on warns when notifications are off |
| `choice` | one name | dropdown, with search from 9 lines | `values = { "A", { "id", "Shown name" } }` or a function; `swatches` = coloured dots |
| `multi` | what is OFF: `{ Name = true }` | dropdown with ticks, All, None | `values`. Read it with `Ctx.allowed(key, name)` |
| `slider` | number | bar and a field to type in | `min max step unit` |
| `text` | string | input field below the title | `placeholder`, `private = true` (never in a profile or a copy) |
| `key` | name of a KeyCode, "" = none | field that waits for a key | |
| `button` | none | button with a verb | `fn` returns text and kind; `verb` or `text` = the word on it, `style = "accent"` or `"danger"`, `confirm = true` = "Sure?" for 3 s |
| `info` | none | live line; a card with only short ones becomes a strip on top | `fn` returns text and a colour name (`good warn bad soft`) |

Fields for all: `tab`, `section` (the card), `key`, `default`, `title`, `hint`, `order`, `needs = "OtherKey"` (indented, folded away while the other one is off; a search for it leads to that switch), `changed = function(value)`.

- `multi` stores what is off, because then a pet the game adds next week is on by itself.
- Change values only with `Ctx.set(key, value)`. It checks the type, calls `changed`, saves, and the panel follows. A direct `CFG.x = y` is lost at the next start.
- The default is the fastest value. Whatever helps the farm is on by itself (potions, boosts, rewards; the hint says what gets used up). Off by default is only what changes the player's own view or character, and what cannot be undone. A new option must never make a running farm slower.
- `values` as a function for everything the game can grow; it is called when the list opens. A fixed table drops a saved value that is no longer in it.
- No option for Robux, passes or premium money, also not switched off.

## 5. A whole tab as an example

```lua
-- 50_pets.luau. In 01_logic, group "Farm": { "Pets", "Pets", "Which eggs to open and what to keep", "Ring" }
local PETS = "Pets"
local EGGS = { { "", "Automatic" }, { "forest", "Forest egg" }, { "desert", "Desert egg" } }
Ctx.option({ tab = PETS, section = "Right now", kind = "info", title = "Opening", order = 1, fn = function()
	return CFG.HatchEggs and "Forest egg" or "Off", CFG.HatchEggs and "good" or "soft"
end })
Ctx.option({ tab = PETS, section = "Right now", kind = "info", title = "Eggs per minute", order = 2, fn = function()
	return Logic.fmtLg(math.log10(1520)) -- "1.52K"
end })
Ctx.option({ tab = PETS, section = "Eggs", kind = "toggle", key = "HatchEggs", default = true, order = 1,
	title = "Open eggs", hint = "Stands at the best egg you can pay for" })
Ctx.option({ tab = PETS, section = "Eggs", kind = "choice", key = "EggName", default = "", order = 2, needs = "HatchEggs",
	title = "Only this egg", hint = "Automatic takes the best one", values = EGGS })
Ctx.option({ tab = PETS, section = "Eggs", kind = "slider", key = "EggShare", default = 20, min = 0, max = 100, step = 5, unit = "%", order = 3,
	needs = "HatchEggs", title = "Share of your cash", hint = "More makes upgrades slower" })
Ctx.option({ tab = PETS, section = "Keep", kind = "multi", key = "KeepPetsOff", default = {}, order = 1,
	title = "Keep these pets", hint = "All others are deleted", values = function() return { "Common", "Rare", "Legendary" } end })
Ctx.option({ tab = PETS, section = "Keep", kind = "text", key = "KeepNames", default = "", order = 2, placeholder = "Dragon, Cat",
	title = "Never delete", hint = "Names, with a comma between them" })
Ctx.option({ tab = PETS, section = "Keep", kind = "key", key = "EggKey", default = "", order = 3, title = "Key for one egg" })
Ctx.option({ tab = PETS, section = "Keep", kind = "button", order = 4, style = "danger", confirm = true,
	title = "Delete all others now", hint = "This cannot be undone", fn = function()
	if not Farm.running then
		return "Start the farm first", "warn" -- without "warn" a refusal looks like a success
	end
	return "12 pets deleted", "good"
end })
```
This gives a strip with two live values, a card "Eggs" on the left and a card "Keep" on the right, all in the search and in the profiles.

## 6. Titles and hints

The test: a player who has never seen the script reads title and hint once, about two seconds, and knows what a press does.
- Title: 1 to 4 words, what the player gets, a verb first when the farm does something: "Open eggs", not "Egg module" or "AutoHatchEnabled".
- Hint: at most 60 characters, one sentence, no full stop. It says the thing nobody can guess: the price ("More makes upgrades slower"), the exception ("unless you pressed STOP"), or when it matters. If it only repeats the title, leave it out.
- The words of the game: what stands on the game's own button, never the name of the remote, the module or our section.
- No "enable", no "disable", no double negative. "Keep dead pets off" is a riddle.
- Numbers with a unit, times as "5m" or "2h 10m", big numbers the way the game writes them (`Logic.fmtLg`).
- A choice names the automatic value first and says what it does. `""` = automatic.
- Three to six options in a card. More: a second card, not a longer one.

## 7. A page made by hand

Only for what options cannot say: a map, a table, a time line. Options of the same tab still appear, below your cards.

```lua
local H = Ctx.Hub
if H then
	H.page({ id = "Teleports", build = function(p) -- runs when the tab is opened for the first time
		local rows = H.card(p.left, "Zones", 1) -- p.left, p.right, p.wide (above the columns), p.below, p.narrow(), p.width()
		H.stat(rows, "You are in", function() return "Desert", "good" end)
		H.text(p.wide, "small", { Name = "Note", Text = "Click a zone to go there" })
		local _, right = H.row(rows, { title = "Spawn", hint = "The first zone", width = 84, tall = true })
		H.button(right, { text = "Go", name = "go to Spawn", fn = function() return "On the way", "info" end })
		local bar = H.new("Frame", { Name = "Bar", Size = UDim2.new(0, 0, 0, 4), BackgroundColor3 = "accent", Parent = p.wide })
		return { paint = function() -- twice a second, only while this tab is open
			H.put(bar, "Size", UDim2.new(0.4, 0, 0, 4))
		end }
	end })
end
```
- Create with `H.new` and a colour name (`bg side card raised line text soft accent good warn bad`): then a new theme recolours it. A fixed `Color3` stays as it is.
- Text styles: `title heading body small label number`. Without `Size` the text wraps and grows downwards, with one it is cut with dots.
- Light: `H.shade(frame, "beam")` lays accent to partner over a fill, `H.rim()` is the lit edge of a card, `H.loop(object, seconds, rest, goal, pause)` an endless tween that stops with the farm and with "Reduce motion". Never start a loop with TweenService yourself: it would run on after unload.
- In `paint` write with `H.put` (and `H.color`), never directly: they write only what changed.
- Create once in `build`, show and hide in `paint`. Creating in `paint` is the leak of section 10. If it cannot be avoided, `H.forget(frame)` before the old one goes.
- Own loops, `Connect` and `task.spawn` in a page go through `Ctx.bind` and `H.guard(name, fn)`, or they run on after unload and lose their rights.
- `H.open("Teleports", "KeyOfAnOption")` jumps to a setting, `H.notify(text, "good", 4)` shows a message, `H.answer` is the same for an answer to a click, `H.small(true)` makes room for a window of the game and `H.small(false)` gives it back.

## 8. What the panel shows at any time

| Question | Where | Comes from |
|---|---|---|
| Is it running? | dot and text in the title bar, small bar, START or STOP | `Farm.running` |
| What is it doing now? | Home | `Farm.phase`: write it before every step, in words for a player ("buying Speed 12") |
| What comes next, and when? | Home, Progress, small bar | the goal of `80_brain`. A time is shown only when it is steady |
| What is wrong? | yellow line above every page, at most two | `H.troubles()` |

- The yellow line has five sources: the farm gave up ("the game can no longer send, please rejoin"), parts that could not start (named with `UI_PARTS`), one job busy for more than 15 minutes, Anti AFK without effect, errors in the last 10 minutes. A click opens Log.
- "Stopped" always says by whom: "Stopped by you", "Ready to start", "Stopped by itself" with the reason in the yellow line. Pressing START must not hide the reason, or the player presses it for ever.
- Nothing may be left out quietly: a part that is off, a value that cannot be read ("not readable") and a job that waits all have a text.
- Small bar: state with the running time or the problem, the next goal, START/STOP. This is how the panel looks most of the time, so it must be enough.

## 9. News

`Ctx.news(kind, text, tone, seconds)` shows a message, from any part and at any time. The player switches kinds off under Interface. Four seconds, eight for resets, three at once at most; the same text again only stays longer.
Records need no code: the panel reads `Ctx.REPORT.marks`, the list of the report. Extra fields for the player: `kind`, `say = function(n) return "Zone " .. n .. " is open" end`, `best = function() return highestEver end`.
- Only a new record is news. After a rebirth the farm wins back forty levels in a minute, and nobody wants forty messages.
- `path` and `get` give nil while the data is not loaded. A 0 there makes the first real number look like a record.
- Not news: every purchase, every egg, "farm is running". Test: would the player look up for it?

## 10. Traps

**Lost thread rights.** Live twice: "The current thread cannot access 'Instance' (lacking capability Plugin)" in the middle of drawing, the page stayed half empty. H takes identity 8 again in `H.new`, `H.put` and `H.guard`, tries once more, and a failed step of a page comes back 0.3 s later, up to five times. So: nothing in a page may use `Instance.new` or write a property around H. A click is not repeated, or it would buy twice. More in `executor.md`, section 5.
**Rebuilding for ever.** A page that threw was built again twice a second, about 70 MB a minute, because tables still held the old instances. Now: `H.forget`, and waiting times from 5 s to 5 min with the reason on the page.
**Text cut off.** The width of a text is only an estimate before it is drawn (`Logic.hubTextWidth`). Give a label the rest of the row, wrap hints, and let only names be cut, with dots. Check with the longest name of the game and with "Run a Giant Sawmill" as title.
**Lists below other things.** Dropdowns live in a layer of their own above the window (`ZIndexBehavior = Sibling`), not in the row: a scrolling frame would cut them off. They open upwards when there is no room, and close with a click beside them, when the tab changes and when the panel is moved.
**Paint cost.** The panel paints twice a second, only the open tab, nothing while hidden. An unchanged refresh writes no property at all (tested). While resizing only the open tab is laid out, the others when they are opened. No `RenderStepped`.
**AbsoluteSize in the first frame** is 0 or old. The height of a new page is known one step later: `task.delay(0.05, ...)`. Never divide by it unchecked.
**Scaling.** A `UIScale` sits on the window. `AbsoluteSize`, `AbsoluteContentSize` and `CanvasPosition` are screen px, `Size` and `CanvasSize` are unscaled: divide by `H.scale`, or a scroll area ends too early at 140 %. The mouse is in screen px too.
**The top bar.** The ScreenGui starts 58 px below the top of the screen on the PC we measured. Use sizes of the gui, not of the camera.
**Turned frames** are not clipped by a scrolling frame. The icons use a few: keep them small and away from edges.
**gethui, CoreGui, PlayerGui** in this order, and take the first that keeps the gui. An old panel of the same name is removed in all three: the game or a second start may have left one.
**UIGradient multiplies.** Its colours are multiplied with the colour below, so the frame under a gradient is white (text and strokes too) and the gradient carries the colour. On an accent-coloured frame it comes out dark and dirty.
**The shadow is a sibling.** It lies beside the window in the ScreenGui with a lower `ZIndex`, not inside it: `ClipsDescendants` would cut it off. It has to follow position, size, scale and visibility of the window.
**White boxes.** A Frame made with `Instance.new` is light grey with a border until somebody sets the colours, and a picture that does not load leaves a hole. `H.new` takes the border off and sets every property before `Parent`; always give it a colour or `BackgroundTransparency = 1`. Do not use images.
**The forced small bar** is not the player's choice. `H.small` marks it, so the next start opens the window again.
**Close is not stop.** The x hides the panel (RightControl brings it back, or the button on a phone) and the farm goes on. STOP lasts over a rejoin.

## 11. Check list and sizes

Draw the panel without Roblox with `ui_preview/` (it reports text that is cut or overlaps, letters under 11 px, contrast under 4.5 and small buttons), then look at the pictures yourself.
Sizes: 375x812 and 812x375 (phone, with touch), 560x420, 965x1000 (half a screen), 1280x720, 1920x1080, 2560x1440.

- [ ] `lune run tests/test_hub.luau`, `test_ui` and `test_styles` print 0 failed, the type check of the assembled file is clean.
- [ ] Every tab at every size, once more at 140 % and with the longest names of the game: nothing cut, nothing on top of something else.
- [ ] Light follows the state: running, STOP, a problem, "Reduce motion".
- [ ] Every theme: soft text on cards and text on the accent are readable.
- [ ] The five states: fresh start, running, paused, stopped by the player, stopped by a problem. Can you tell which in two seconds?
- [ ] Every title and hint read aloud against section 6. No name of a remote, no internal key.
- [ ] Every button pressed while the farm is stopped: a refusal says so and is yellow.
- [ ] Search finds each setting by the word a player would type.
- [ ] A second start replaces the panel, unload leaves nothing behind, a missing part 96 or 80 leaves a usable panel, a missing style file leaves Classic.
- [ ] Beside the HUD of the game, not over it, at 1280x720 and 1920x1080.
- [ ] Live: a picture of the real window, opened by you before the user gets it. Then every tab, a dropdown, dragging, resizing. Say what you did not see live.

## 12. Styles: Refined, Classic, another one

The player changes the style under Interface, "UI style". The list shows the styles whose files are there, and with only one there is no such line. The window is built again on the same page. Settings, theme and accent stay, and each style keeps its own place and size.

Another style is one more file, `parts/95_style_<name>.luau`. The name has to sort after `95_hub` and before `96_`. Start from a copy of `95_style_refined.luau` or from this:

```lua
do
	local H = Ctx.Hub
	if H then
		H.addStyle({
			id = "Paper", title = "Paper",
			metrics = { W = 800, H = 540 },
			texts = { title = { size = 24 } },
			shades = { cloud = false },
			over = { card = function(base, ...)
				local rows, card = base(...) -- the ready-made card, then change it
				return rows, card
			end },
		})
	end
end
```
- Everything but `id` and `title` may be left out. What is left out looks like Classic. The full list of fields stands above `H.addStyle` in `95_hub`, the functions for the window (`window arrange placeTabs paintTab aim enter page`) near the top of `97_ui`.
- `palette = { bg = { 10, 10, 12 }, ... }` gives a style its own colours: the theme list then gets the line "Style". Refined has none, it uses the theme.
- To make it the standard: `Ctx.setting("HubStyle", "Paper")` in `95_hub`.
- Draw with `H.new`, `H.put` and `H.color`, connect with `H.bind`. All of that is cleaned up when the window is built again. `H.keep` is only for listeners of the library itself.
- A style that throws goes back to Classic, and the log says why ("UI style Paper error: ..."). The setting is not changed, so the repaired file works at the next start.
- Take the names of tabs and groups from `E.tabs` and `Logic.TABS`, never from a fixed list, or the tabs of the next game are missing.
- Then add it to the loops of `tests/test_styles.luau` and draw it: `python ui_preview/render.py --style=Paper --sheet`.
