# Architecture of the script

How the parts in `assets/template/parts/` fit together, how to add a section, what `Ctx` offers and what the script may cost. Server calls: `remotes.md`. What to buy and when to reset: `efficiency.md`. Functions of the executor: `executor.md`.

## Contents
1. The parts and their load order
2. PURE blocks
3. The life of a job
4. Priorities
5. A new section in ten minutes
6. The API of Ctx
7. Speed and memory
8. What to change first in a new project

## 1. The parts and their load order
`python assemble.py build/script.luau` joins all files of `parts/` by name into one script. The number is the load order: a part can use what a lower number made. What comes later is looked up at the moment of use (`local b = Ctx.brain and Ctx.brain.refresh()`), because the other part may be missing.

| part | does | for a new game |
|---|---|---|
| `00_skeleton` | GAME table, settings, log, server calls, movement, jobs, tickers, options | first line only |
| `01_logic` | number and time texts, `Logic.TABS` and `Logic.SUBTABS` (groups, tabs and parts of tabs of the panel) | keep, add your tabs |
| `05_game` | the adapter: the only file that knows modules, state paths, remotes and places | write anew |
| `10_core` | measured pace of the main currency | keep |
| `20_farm` | the jobs of the toy game, the example to copy | replace |
| 21 to 79 | one file per system of the game | yours |
| `80_brain` | planner: next purchase, next reset, where to stand | keep, feed it with `Ctx.offer` and `Ctx.spot` |
| `90_report`, `93_server` | status and report files, Discord, rejoin | keep, fill `Ctx.REPORT` |
| `91_player`, `92_visuals`, `93_looks` | extras for the own character and screen | keep |
| `95_hub`, `95_style_refined`, `96_*`, `97_ui` | panel library, the standard look, pages, profiles, window | keep |
| `99_main` | job loop, pause, anti AFK, start | keep |

- Every part except the skeleton and `99_main` runs inside `Ctx.part(name, fn)`. One that throws while loading is switched off, named in the log and in the row "Switched off", and the others go on. WHY: after a game update one renamed module must not end the whole farm.
- `05_game` is the exception. Without the adapter every other part would work on zeros, so the script ends and writes the reason into the status file.
- A game with a packet module, a client data store or numbers beyond 1e308: the comment `VARIANT B` at the end of `05_game` is a ready adapter for that (from Rarity RNG, run by `test_core`). It replaces blocks 1 to 3.
- Each part has its own function, so it also has its own 200 local variables. One file with everything hits that limit of Luau.
- `Ctx`, `CFG`, `Farm`, `Logic`, `LocalPlayer`, `Workspace` and the services at the top of the skeleton are visible in every part. A line of an error message belongs to which part: `python assemble.py --where build/script.luau 1234`.

## 2. PURE blocks
Decisions stand between `--<<PURE` and `--PURE>>` (both at the start of a line) as functions on `Logic`. They get plain numbers and tables and return plain values: no `game`, no `Ctx`, no `task`, no clock. The assembler moves all of them into one block at the top.

WHY: the simulator and the tests load that block alone and play hours of the game in seconds with the same code that runs live. A decision that reads the game itself can only be tested live. So the job collects the facts, `Logic` decides, the job acts:
```lua
local s = { have = Ctx.num(CASH), rate = Ctx.farmRate() }  -- collect
local pick = Logic.nextBuy(offers, s.have, { rate = s.rate }) -- decide, tested without a game
if pick then Ctx.ask("BuyUpgrade", pick.id) end             -- act
```
A formula of the game is not typed into a PURE block. Pass its config module in as an argument (`Logic.farmIncome(C, s)`), then it stays right after an update.

## 3. The life of a job
A job is work that needs the character, or that must not run at the same time as other work. There is one loop in `99_main`, and one job runs at a time.

1. `Ctx.job(name, prio, fn)` registers it while the part loads.
2. While the farm runs, the loop goes through all jobs from the smallest number up, every 0.1 s. Without a living character no job runs.
3. `fn()` returns `false`: nothing to do, the next job is asked. It returns `true`: it did something, and the round starts again at the top. **Never return `true` without having done anything.** A job that only waits and wants its phase text to be seen is the exception: after a round of `false` the phase says "nothing to do", so it returns `true` and has the lowest priority. Every job below would starve.
4. An error rests this job for 5 s, then 30 s, then 5 minutes. The text is logged once in 10 minutes. The other jobs go on.
5. A job returns within about 10 s, normally under 3. A longer stay is many short calls: come back, check, return `true` again. WHY: a more important job gets its turn only between two calls.
6. Every wait inside ends on STOP: `Ctx.waitFor(function() return done() or not Farm.running end, 3)`. After STOP nothing is sent and `Ctx.goTo` moves nothing, but a loop of your own would go on and hold the next START.
7. The result is read from the state, not from the answer. No change: rest 5 s, 30 s, 5 minutes for this one target. WHY: without a rest the same trip repeats for ever and everything below waits.
8. A job that has not returned for 15 minutes counts as hung. The anti AFK taps end, so that the game moves or kicks the player and the script starts fresh on the next server (tested on the bench, not verified live).

**Tickers** (`Ctx.ticker(name, every, fn)`) run beside the jobs: clicking, buying by remote, reading. They go on during every trip and must never move the character. Whatever needs no place belongs into a ticker, otherwise it stops while the character travels.

## 4. Priorities
Small number first, equal numbers in the order in which they were registered. In short: resets 100 to 199, trips 200 to 499, standing and waiting 900 and up.

| number | for | toy game / Rarity RNG |
|---|---|---|
| 100 to 199 | what multiplies everything after it: resets, unlocks, new zones | rebirth 100 / eclipse 100, elements 101, zones 150 |
| 200 to 299 | short trips with a large effect, rewards with a cooldown | daily 200 / reset pads 200 |
| 300 to 399 | runs and rewards that take longer | none / rewards 300, dungeon 350 |
| 400 to 499 | trips that can wait | none / merchants, auras, upgrade board 400 |
| 900 | standing at the best place (`80_brain`) | stand 900 |
| 950 | only sets `Farm.phase`, so that the panel says what the farm waits for | earn 950 |

- A trip that can wait asks `Ctx.holdStill()` first and returns `false` while it is true. WHY: some places pay only after a long stay. The hold needs a maximum length, otherwise the waiting trips never get their turn (dungeons and lab in Rarity RNG).
- While `Ctx.inRun()` is true (dungeon, raid, round) no other job may leave. The section that starts the runs replaces that function.
- A trip that brought nothing needs a rest. WHY: the event job of Rarity RNG went there and back every 5 s until it had one.

## 5. A new section in ten minutes
Example: a chest that can be opened every 10 minutes at a pad. The dump shows the remote `ClaimChest` without arguments, the player attribute `ChestAt` (server time of the last opening) and the pad `Workspace.Pads.Chest`.

**Minutes 1 to 2, `05_game.luau`:** one path in `source(path)`, one line in `ALLOW`.
```lua
		elseif group == "chest" and key == "at" then -- block 2, in source(path)
			return LocalPlayer, "ChestAt"

		ClaimChest = { gap = 5, proof = { "chest", "at" } }, -- block 3, in ALLOW
```
**Minutes 3 to 7, `parts/40_chest.luau`:**
```lua
--<<PURE
function Logic.chestLeft(now, at, cooldown) -- seconds until it opens again, 0 = ready
	return math.max(0, at + cooldown - now)
end
--PURE>>
do
	local AT, COOLDOWN = { "chest", "at" }, 600 -- seconds, the number the game's own timer shows
	local REST, misses, untilT = { 5, 30, 300 }, 0, 0
	Ctx.option({ tab = "Rewards", section = "Chest", kind = "toggle", key = "AutoChest", default = true, title = "Open the chest", hint = "Goes there when it is ready" })
	local function left()
		return Logic.chestLeft(Ctx.srvNow(), Ctx.num(AT), COOLDOWN)
	end
	Ctx.job("chest", 210, function()
		if not CFG.AutoChest or left() > 0 or os.clock() < untilT or Ctx.holdStill() then
			return false -- nothing to do: the next job gets its turn in the same round
		end
		Farm.phase = "opening the chest"
		local before = Ctx.num(AT)
		local function opened() return Ctx.num(AT) > before end
		local sent, why = false, "away"
		if Ctx.stand("Chest") then
			sent, why = Ctx.fire("ClaimChest")
		end
		if why == "early" or why == "stopped" then
			return false -- it never went out: no failed try, asked again next round
		elseif sent then
			Ctx.waitFor(function() return opened() or not Farm.running end, 3)
		end
		if opened() then
			misses = 0
		elseif Farm.running then -- STOP is not a failure
			misses += 1
			untilT = os.clock() + REST[math.min(misses, #REST)]
		end
		return true
	end)
	Ctx.row("Chest", function()
		return not CFG.AutoChest and "off" or left() > 0 and "in " .. Logic.clock(left()) or "ready"
	end)
end
```
**Minutes 8 to 10, `tests/test_chest.luau`:** the server that never answers comes first, it finds most faults.
```lua
local T = require("../testlib")
local w = T.world({ parts = { "40_chest.luau" } })
w.remote("RemoteEvent", "ClaimChest", w.replicated.Remotes) -- belongs into gamelib.luau
w.part("Chest", w.workspace.Pads, 40, 1, 0, 12, 1, 12)
w.step(2) w.start() w.step(60)
local tries = #w.sent("ClaimChest")
T.check("a server that never answers is not flooded", tries >= 2 and tries <= 4, tries)
w.onSend = function(name) if name == "ClaimChest" then w.player:SetAttribute("ChestAt", w.time()) end end
w.step(300) w.clear() w.step(1250)
T.check("one trip per cooldown", #w.sent("ClaimChest") == 2, #w.sent("ClaimChest"))
w.Ctx.set("AutoChest", false) w.clear() w.step(700)
T.check("switched off", #w.sent("ClaimChest") == 0)
T.done("chest")
```
Run `bash check_all.sh chest`. The option appears in the panel by itself. The rest of the files, one line each. Forgetting them cost a tester more time than the section:

| file | what goes in |
|---|---|
| `05_game.luau` | path and ALLOW as above. In `Ctx.REPORT`: `requests` (`ClaimChest = "change chest/at"`), `record` (the path, or the simulator starts without it), `marks` for a milestone |
| `01_logic.luau` | `Logic.TABS`, only for a new tab. An option with an unknown `tab` lands under Farming |
| `gamelib.luau` | the field in `G.new`, `G.paths`, remote and pad in `G.build`, the value in `w.push`, the server's answer in `RULES`. A remote that costs Robux goes into `G.NEVER` |
| `sim/server.luau` | its handler (part 5 there), the recorded name in `RECORDED`, and in `GUESSES` what nobody has seen live yet |
| `ui_preview/scene.luau` | a start value, so that the pictures show the new page half filled |

Two traps in the job itself:
- **Only a call that went out can fail.** `Ctx.fire` and `Ctx.ask` say `"early"`, `"stopped"`, `"refused"` or `"broken"` when nothing was sent. The first two are asked again without a rest, the other two rest for minutes. WHY: counted as failed tries they rested an upgrade that worked.
- **Consumables (potions, tickets, keys) rest 30, 120 and 600 s, not 5, 30 and 300, and never use a second one while the first runs.** WHY: when the state comes late the second try costs a second item. Tell a potion for the income to `Ctx.boost(name, factor, endsAt)`, otherwise the planner takes ten minutes of x5 for the normal income (4564 a second read instead of 612).

Before a section counts as done:
- it has an option to switch it off, and off means that nothing is sent
- a call that is ignored makes it rest, a missing pad or remote does not throw every round
- it says in `Farm.phase` or a row what it does or waits for, with a time
- it pays only after `Ctx.canSpend(path, cost)`, also when the planner chose, and works with the state of an empty and of a finished account

## 6. The API of Ctx
`path` is `"stats/cash"` or `{ "stats", "cash" }`. "log10" means that also amounts beyond 1e308 work.

| state and money | |
|---|---|
| `Ctx.val(path, default)` | the raw value of the game's state, in `05_game` |
| `Ctx.num(v or path, default)` | as a number, never NaN |
| `Ctx.lg(v or path)`, `Ctx.gte(a, b)` | log10 of an amount, `-math.huge` for 0; comparison that also takes big-number objects |
| `Ctx.watch(path, fn)` | calls `fn(value)` on every change, a connection instead of a loop |
| `Ctx.MONEY`, `Ctx.Game`, `Ctx.PLACES`, `Ctx.REPORT` | set in `05_game`: main currency, the game's own modules, places for the Teleports tab, what the report counts |
| `Ctx.Big = { lg, num, gte }` | set in `05_game`: the game's own big-number module, then its amounts work in all functions here |
| `Ctx.income()`, `Ctx.cashRate()` | measured money per second without what was spent, nil = unknown, `income(true)` without boosts; growth in powers of ten per minute |
| `Ctx.boost(name, factor, endsAt)`, `Ctx.boosted()` | a potion or event that raises the income until server time `endsAt`; the product of those that run |
| `Ctx.reserve(name, path, fn)`, `Ctx.reserved(path)` | keeps `fn()` of a currency back for a goal; the largest amount kept back and by whom |
| `Ctx.canSpend(path, cost)` | affordable and above the reserve, or at most 1 % of the balance. Always false for `Ctx.premium[path]` and while the game resets |
| `Ctx.resetFlag = fn`, `Ctx.resetting()` | set in `05_game`: the game's own "a reset is running". While it is true nothing is bought and no reset starts. Ignored after a minute |

| planner (`80_brain`) | |
|---|---|
| `Ctx.offer(name, fn)` | what a section can buy or reset, `{ list, path, have, rate, goal, reset }`, fields at the top of its second half. One source per section, money and kind of reset. `Ctx.offers = fn` is the short form for a single one |
| `Ctx.brain.buy(name)`, `Ctx.brain.due(name)` | the purchase this source is to make now, or nil; true when its reset is worth it and can be paid |
| `Ctx.brain.refresh(path)`, `Ctx.goal()` | the plan of one money (nil = the main one) with the reason; the next goal as a line of text |

| server calls | |
|---|---|
| `Ctx.allow(list, transport)` | the ALLOW list, once in `05_game`. Fields: `ask`, `gap`, `check`, `proof`, `within`, `timeout` (`remotes.md`, part 7) |
| `Ctx.fire(name, ...)` | true when it went out, else false and `"refused"`, `"stopped"`, `"early"` or `"broken"` |
| `Ctx.ask(name, ...)` | the answer, else nil and one of these, `"timeout"` or `"error"` |
| `Ctx.stats`, `Ctx.srvNow()` | counters `sent`, `refused`, `early`, `ignored`, `errors`, `missing`; server time for cooldowns |

| character | |
|---|---|
| `Ctx.character()` | character, root part, humanoid; nil while dead. Ask again after every wait, a respawn makes new ones |
| `Ctx.goTo(feet, opts)`, `Ctx.travel(feet, zone)` | one move, by teleport or on foot as the player chose; the same for far targets, over 700 studs with `Ctx.zoneTeleport` or in hops of 400 (hops not verified live) |
| `Ctx.pad(id)`, `Ctx.onPad(id)`, `Ctx.stand(id, zone)` | the part, or nil while it is locked; standing on it; going there, cheap when already there |
| `Ctx.press(id, done, timeout, zone)` | stands on a pad until `done()` is true and steps off and on once at half time |
| `Ctx.touch(part)`, `Ctx.nudge()` | stand on any part; one step off and back, so that `Touched` fires again |
| `Ctx.spot{...}`, `Ctx.holdStill()`, `Ctx.inRun()` | a place worth standing at (fields: top of `80_brain`); a long stay is on; a run is on that must not be left |

| work and panel | |
|---|---|
| `Ctx.job`, `Ctx.ticker`, `Ctx.try(name, fn)` | parts 3 and 4; runs `fn` with the error rest of a job |
| `Ctx.waitFor(fn, timeout, step)` | waits until `fn()` is true, false after the timeout |
| `Ctx.bind(signal, fn)`, `Ctx.cleanup(fn)` | a connection that ends at unload; anything else to undo there (own parts, changed settings of the client) |
| `Ctx.option{...}`, `Ctx.set(key, value)`, `CFG[key]` | a control of the panel, saved (`hub-ui.md`, part 4); change it with `set`, read it from `CFG` |
| `Ctx.allowed(key, name)` | for kind `multi`, which stores what is switched OFF, so a name the game adds later is on |
| `Ctx.setting(key, default)`, `Ctx.saveSettings()` | a saved value without a control |
| `Ctx.home = { goals, tiles, money }` | set by the game's section: what the pages Home and Progress show (fields: `96_pages`, example: `20_farm`) |
| `Ctx.row(label, fn)`, `Farm.phase` | a live line in panel and status file; what the farm does right now |
| `Ctx.log(...)` | keeps 100 lines, the same text again becomes "(N times)" |
| `Ctx.setRunning(on)`, `Ctx.resting()` | START and STOP from code; why the farm waits at the moment, or nil |
| `Ctx.need(parent, name, seconds)`, `Ctx.giveUp(why)` | `WaitForChild` that ends with a clear error; ends the script with a reason in the status file |

## 7. Speed and memory
The script runs all night beside the game. Numbers from the performance review of Rarity RNG (10,300 lines) on the bench: they count calls and compare versions, they are no frame times of Roblox.

- **Never search the whole tree in a loop.** `GetDescendants` was called 5 times a second and touched 4,330 instances a second, up to 14,325 in one frame. Children by name, once, then a cached reference: 73 a second. The cache checks `inst.Parent` and `IsDescendantOf(Workspace)` before use, because parts are streamed out and rebuilt (`Ctx.pad` does it).
- **Connections instead of loops** for what changes seldom: `Ctx.watch`, `CollectionService:GetInstanceAddedSignal`. Always through `Ctx.bind`. WHY: after the unload three listeners of a packet library were still connected.
- **Every frame runs** only what the eye sees move and what holds the character (fly, a drag in the panel), only while it is on, without a new table or text in it. Everything else is a ticker: 0.05 to 0.25 s for sending, 0.5 to 1 s for decisions, 5 s and more for searches.
- **Budget: 1 ms for a tick, 5 ms for the worst single step.** Longer work is cut with `task.wait()` or its result is kept for some seconds (`20_farm` keeps its calculation ahead for 5 s). First load, resets and the report are the places where many things fall into one frame.
- **Rows are asked about twice a second.** Late in the game they took more than half of the script's time. A row reads a value that a ticker has calculated, it does not calculate.
- **Memory:** every list that grows has a limit (`Ctx.LOG` 100 lines, samples by age). Keys with a part or player as index are removed when it goes. 10 hours on the bench: between 5.6 and 9.1 MB without a trend, the largest tables kept their size from hour 4 on.
- Measure before you change: `os.clock()` around each job and ticker, sorted by time per second. One place is nearly always most of it.

## 8. What to change first in a new project
`scripts/new_project.py` fills in the GAME line (name, slug, version, place ids, log prefix). Then in this order:
1. `05_game.luau` block 2 and `Ctx.MONEY`: a row that shows the right cash in the status file proves the reading.
2. Block 3: ALLOW with the two or three calls of the main income, and the test that every purchase remote is refused. **A remote goes into ALLOW and into `gamelib.luau` in one step.** WHY: the adapter waits 10 s for a remote the bench does not have and then refuses it, and every test fails somewhere else.
3. Block 4: `Ctx.findPad`, `Ctx.padReach`, `Ctx.PLACES`. Block 5: `Ctx.REPORT`, so the first live run already counts what worked.
4. `gamelib.luau` and `game/`: the same state, pads and server rules for the bench (`pull_modules.py` takes the modules from the dump).
5. `20_farm.luau`: the main income as a ticker, `Ctx.offer` with the real prices for the planner. The switch of every reset has `default = false` until the finished-account test has passed and the first live run was looked at.
6. `Logic.TABS` in `01_logic` only when a tab of the panel has nothing to show. Then one new part per system.

Leave the skeleton alone. When it lacks something, add a hook that `05_game` or a section fills, as `Ctx.zoneTeleport` and `Ctx.resetFlag` do, and a check in `test_skeleton.luau`.
