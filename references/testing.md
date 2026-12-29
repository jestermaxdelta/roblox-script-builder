# Testing: the real script against the game's real modules

The bench loads the assembled, unchanged script into a fake Roblox with a virtual clock. The great advantage: **`require` gives the script the game's own config modules from the dump**, so prices, caps, requirements and names are tested against the game and not against what you think you read. Half an hour of play takes about two seconds.

Contents: 1 Files. 2 Bench for a new game. 3 What to test, what not. 4 A live bug: first the test, then the fix. 5 Where tests lied to us. 6 Type checker. 7 Run times and limits. 8 Lune on Windows.

## 1. Files

| file | content | for a new game |
|---|---|---|
| `tests/toy/` | the toy game: adapter, farm, tabs, bench, config, simulator server. The engine tests play it | stays |
| `testlib.luau` | the world: clock, character, services, remotes, files, panel. All calls are listed at its top | stays |
| `fakelib.luau` | signals, Instances, loader for dumped modules | stays; add an event name or a decompiler oddity when one is missing |
| `gamelib.luau` | everything about the game: spawn, pads, remotes, state, server rules, `G.NEVER`, `G.STUBS` | rewrite |
| `game/` | dumped modules and `manifest.json` | made by `pull_modules.py` |
| `check_all.sh` | assemble, type check, all tests, exit code | stays |
| `candidate.sh <name>` | the same on a frozen copy in its own folder; only such a file gets installed | stays |

```lua
local T = require("../testlib")
local w = T.world({ parts = { "20_farm.luau" }, server = true, set = { ["stats/cash"] = 1e6 } })
w.start()                       -- the START button
w.step(60)                      -- 60 seconds of game time
T.check("buys speed first", w.sent("BuyUpgrade")[1][1] == "Speed")
T.done("farm")                  -- the summary line; without it the file counts as failed
```
`tests/test_farm.luau` is the example for a section, `tests/test_bench.luau` shows every function of the bench. `tests/test_accounts.luau` is the example for the finished and the empty account: copy it with your numbers before the first reset goes live.

What the bench does like the engine, because each of these once hid a bug or would have:
- Instances know the real classes (Lune carries Roblox's class list): default values, `IsA`, and **a wrong member name throws**. `if workspace.Boss then` with no Boss is an error live, a bench that answers nil hides it. A property nobody set reads `false`, `0` or `""`, never nil.
- Property and attribute signals fire only when the value changes, every listener runs in its own thread, `Destroy` disconnects.
- `InvokeServer` takes `lag` seconds (default 0.1), `readfile` of a missing file throws, `Humanoid:MoveTo` walks at `WalkSpeed` and gives up after 8 s, tweens of parts travel, rays hit turned boxes.
- `T.done` also fails when a section was switched off, a job threw an error, the script did not start, a remote of `G.NEVER` was sent or a purchase window was opened. `T.problems()` gives the same list as texts.

## 2. Bench for a new game

**Replace the game, never the toy.** A fresh project is green at once and plays the toy game. Its files exist twice: as the start of your game (`parts/`, `gamelib.luau`, `game/`, `sim/server.luau`) and as the fixture of the engine tests (`tests/toy/`, same folders). You replace the first and leave the second alone.

| replace | write new | never touch for a new game |
|---|---|---|
| `parts/05_game.luau`, `parts/20_farm.luau`, `gamelib.luau`, `game/`, `sim/server.luau`, `ui_preview/scene.luau` | your sections 21 to 79 and `tests/test_<name>.luau` for them | `tests/toy/`, the delivered tests, `testlib.luau`, `fakelib.luau` |

- A test that begins with `local T = require("../testlib").toy()` plays the toy game: the engine parts from `parts/`, everything else from `tests/toy/`. All delivered tests do, so they stay green when your game looks different. One that turns red means that the engine changed.
- A test without `.toy()` plays your game. `tests/test_game.luau` is the first one and works for every game: the adapter reads each path the bench holds, the purchases are refused, 15 minutes of play get on, STOP is quiet. `sim/run_sim.luau` and the preview play your game too.
- Checked: all remotes and paths renamed, other tabs, a section of its own and another name, place and version: all delivered tests green. Renamed only in `05_game` and `20_farm`: only `test_game` red.
- The place id comes from the GAME line of `parts/00_skeleton.luau`. In tests write `T.GAME.slug .. "_settings.json"` and `T.PLACE`, never the values.
- A remote or folder the script waits for and `G.build` does not make ends the world at once with all missing names. A test that wants to see the waiting says `late = true`.

1. `python pull_modules.py "<dump>" --list` shows where the modules are. Then `python pull_modules.py "<dump>" ReplicatedStorage/Shared ...` with all paths in one call. It takes modules, folders, value objects and attributes, from all layouts of the dumper. A dump that is only a few scripts: `python pull_modules.py "<dump>" ReplicatedStorage/Shared/Config=scripts/0101_Config.lua` adds or replaces this one module and keeps the rest of `game/`.
2. Load each module once: `w.g.mod("Shared/Config")`. Tried on three dumps: 9 of 9, 45 of 46 and 72 of 74 modules load, with the two repairs for decompiled code in `F.fixSource`. The rest needed a module that was not pulled or had more than 200 locals after decompiling.
3. The error names what is missing. Pull it too, or give it a stub in `G.STUBS`. **Stub only the network and the data service**, never a config or formula module: a stub is your reading of the game, the module is the game. Rarity RNG needed two stubs for 74 modules (packets, data service). For a data service return the game's own template table, then all paths are right from the start.
4. Write `G.build(w)`: remotes with their real names, the player's stats, pads with position, size **and rotation** from the dump, spawn point.
5. Write `G.handle(...)`, the server rules, only as far as a test needs them, each with the word "measured" or "guessed" behind it. The simulator uses the same function.
6. `G.NEVER` = every remote that costs Robux or premium currency.
7. Remotes that are no RemoteEvents (a packet library over buffers): stub the library so that every send lands in `w.log` with its readable name. Keep every listener, not just the last one.

**A game played with the body** (zones, pads bought by standing, carrying) is the biggest job of the bench: most of it happens without a message. Messages go into `G.server`, the rest into `G.live(w)`. Mark every rule as from the dump, measured or guessed. This one is complete, only the head of the file and `G.set`, `G.get`, `G.SPAWN`, `G.NEVER` stay as in the toy (tested on the bench):
```lua
G.paths = { ["me/Coins"] = "Coins", ["me/Carried"] = "Carried", ["me/Saw"] = "Saw" }
function G.build(w)
	local s = { Coins = 0, Carried = 0, Saw = 0, bad = {} }
	w.state = s
	w.remote("RemoteEvent", "Hit", w.replicated)
	w.part("Trunk", w.workspace, 0, 5, 40, 8, 10, 8) -- place, size and turn of all of them from the dump
	w.part("SellZone", w.workspace, 40, 0.5, 0, 12, 3, 8).CanCollide = false
	w.part("SawPad", w.workspace, -30, 0.75, 0, 5, 0.4, 5):SetAttribute("Price", 50)
	function w.push() for _, key in G.paths do w.player:SetAttribute(key, s[key]) end end
	w.push()
end
function G.server(w, name) -- messages. What the real server would drop goes into s.bad, and the test asks that it stays empty
	local s = w.state
	if name == "Hit" then
		local why = (w.root.Position - w.workspace.Trunk.Position).Magnitude > 12 and "too far" or s.Carried >= 5 and "hands full"
		if why then s.bad["Hit " .. why] = (s.bad["Hit " .. why] or 0) + 1 else s.Carried += 1 end
	end
	w.push()
end
local function on(w, part) -- the character stands in the turned box of the part
	local p = part.Parent and w.root.Parent and part.CFrame:PointToObjectSpace(w.root.Position)
	return p and math.abs(p.X) <= part.Size.X / 2 and math.abs(p.Z) <= part.Size.Z / 2 and p.Y > 0 and p.Y < 8
end
function G.live(w) -- the bench starts this in every world with server = true
	local s, sell, pad = w.state, w.workspace.SellZone, w.workspace.SawPad
	w.run(function()
		local stood = 0
		while true do
			w.wait(0.1)
			if s.Carried > 0 and on(w, sell) then s.Carried -= 1 s.Coins += 5 end -- one log each 0.1 s (guessed)
			stood = on(w, pad) and stood + 0.1 or 0
			if stood >= 0.5 and s.Coins >= 50 then s.Coins -= 50 s.Saw = 1 pad:Destroy() end -- 0.5 s (guessed)
			w.push()
		end
	end)
end
```
Then ask in the test that `next(w.state.bad) == nil` after an hour: a call the server would drop is a fault, even when the money is right.

A recorded live state (`<slug>_state.json`) as `set` is the best start value there is. Compare five numbers with the status file before you believe a run: a nested state was once loaded wrong without a message, and the farm looked "stuck at 1e233 cash".

## 3. What to test, what not

Test, in this order:
1. **What must never happen**: a purchase remote is refused, nothing is sent before START and after STOP, an option that is off sends nothing and moves nobody.
2. **Pure decisions** (`Logic.*`) with the real config: cheapest, dearest, maxed, exactly enough, nothing affordable, 1e300 and above, nan. Compare a formula of yours with the game's own function where it has one.
3. **Every job as a whole**: where it goes, what it sends, how often, what it does afterwards. Count calls and trips, "it sent something" is too weak.
4. **Every way the server can answer**: at once, after 4 s (`lag = 8`), `false`, never (`w.onAsk = function() coroutine.yield() end`), and yes without a change of the state.
5. **The world moves**: `w.die()`, pad missing (`Parent = nil`), module renamed, another job took the character away, script started twice, executor function missing (`env = { setclipboard = false }`).
6. **Sections together**: load all parts once per section. Two sections that are right alone can pull the character back and forth.
7. **The panel**: open every page, click every control, read the text back, broken settings file.

Do not test: rules of the server nobody has seen (you only test your guess; measure them live), walls and physics (none here), looks (use `ui_preview/`), which plan is faster (use the simulator), private helpers of a part (they change in the next tuning round and the test costs time for nothing).

## 4. A live bug: first the test, then the fix

Order: rebuild the situation from the log, see the test fail on the version that is live, repair, see it pass, run everything, install the tested file. The failing run is the proof that you found the cause. Without it you installed a guess and lost a restart.

Example with the toy game. Live: nearly nothing is bought when the server is slow.
```lua
-- live: the answer took 4 s, the farm took that for "refused" and rested
local T = require("../testlib")
local w = T.world({ parts = { "10_core.luau", "20_farm.luau", "80_brain.luau" }, server = true, lag = 4, set = { ["stats/cash"] = 300 } })
w.start()
w.step(60)
local bought, asked = w.get("upgrades/Speed") + w.get("upgrades/Value"), #w.sent("BuyUpgrade")
T.check("a late answer is no refusal: it goes on buying", bought >= 10, bought .. " bought, " .. asked .. " asked")
T.check("the test looked at something", asked >= 5, asked)
T.done("slow server")
```
The version that is live lies in its own folder (`candidate.sh` made it). The bench finds its parts next to itself, so the same test file checks whatever folder it lies in:
```bash
cp tests/test_slow_server.luau live7/tests/
lune run live7/tests/test_slow_server.luau    # FAIL ... 6 bought, 6 asked       <- must fail
lune run tests/test_slow_server.luau          # 2 passed, 0 failed
```
- **Each version from its own folder.** Two assembled files started from one folder used the same parts, so "old" and "new" gave the same result.
- **The first version of such a test is often too kind.** The one above first asked for 5 purchases in 60 s and passed on the broken version too. In Rarity RNG a test for "the mutation is spent too early" gave 0 packets on both versions and proved nothing.
- **Rebuild the whole order of events, not only the faulty line.** A farm bought upgrades only within 10 s after a reset. Alone that worked in every test. Live, four other purchases came first and took 15 s. The simulator reached the goal at the same second with and without the fix, only the test with the full sequence showed it.
- If the bench itself is what changed, copy `testlib.luau`, `fakelib.luau` and `gamelib.luau` to the old folder too.
- Keep the test for good, with the live time and the symptom in its first line.

## 5. Where tests lied to us

| what happened | what to do |
|---|---|
| A test ended early (a call that waits, made from the test's own thread) and counted as passed. Another fell quietly from 246 checks to 30 after a rule changed | no summary line = failed (built in). Compare the number of checks with the last run, and check inside the test that it saw enough |
| A missing import made a job throw on every round. The error stood only in the script's log, the test measured "does nothing" | `T.done` prints and counts such errors. `w.errorsOk = true` only for a world that provokes them |
| A section that crashed while loading was skipped, and all other tests stayed green | `T.done` fails on switched off sections |
| The fake server answered at once. Live a Christmas house took 1.5 to 2 s, the script waited 1 s and booked it as "did not react" | test with `lag = 4`. Wait for the change of the state, not for a time |
| Walking was a jump in the bench, so the walking mode looked perfect | fixed here. Walls are still missing: real walking is worse |
| Pads were circles, in the game they are turned boxes. The script stood beside a pad and all tests agreed | take size and rotation from the dump, check the corner points |
| Only the last listener of a packet was kept, the game's own listener was gone | keep all of them |
| A price per opening instead of per rune: the farm looked rich in the bench and hopped between three places live | when live and bench differ, first repair the bench, then the script. Results from before are void |
| A switch given as text: `AutoPayback=false` became `"false"`, which counts as on, so both runs of a comparison were the same | print the settings in use at the start of a comparison |
| The bench used the real clock for one function and the virtual one for the others | `os.time`, `os.clock`, `tick`, `time`, `GetServerTimeNow` all come from the world. Never use Lune's own clock in a fake |
| Two runs of the same test at once deleted each other's temporary file | names are random now. Still: test a frozen copy when others edit |
| A check looked for the end of an error text. It was green in a folder with a short path and red in a long one: the script cuts its lines, and the path stood in front | throw with `error("text", 0)` in tests, that leaves the path out |
| 15 of the faults planted on purpose were noticed by no test | for an important rule change the line (`>` to `<`, limit times 10, `return` at the top) and see a test fail |

What no bench shows: the rights of the thread ("lacking capability Plugin" in a panel that was green in 282 checks), names the game renamed since the dump, kicks, the executor's own window. For these there is only the first minute live.

## 6. Type checker

`check_all.sh` calls `luau-lsp analyze --definitions=@roblox=globalTypes.d.luau build/script.luau`. The definitions (about 1 MB) are looked for in the project and the folders above, else loaded from the luau-lsp repository. `python assemble.py --where build/script.luau 2708` turns a line of the built file into part and line, also for errors from the live log.
- **Unknown globals are not noise.** Hiding all of them because of `getgenv` also hides a misspelt variable, which is nil live. The script allows a list of names (`EXECUTOR`) and reports the rest.
- `DuplicateFunction` is serious: two parts define the same `Logic` function, the later one wins for both. It happened while this template was made (`Logic.paceText`).
- Everything from the game or from a fake is `:: any` once at the place where it enters, not at every use. A comparison of two different types ("cannot be compared") was a real bug each time.
- It does **not** report more than 200 local variables in one function, the script then does not load at all. The bench does: it compiles like the game. Each part runs in a function of its own, so the limit counts per part.
- Zero messages is the only useful state. With 20 known ones nobody sees the new one.

## 7. Run times and limits

- Measured: 1800 s of game time with 10 calls a second take 2 s with all parts (0.3 s with only the engine and one job), a world loads in 0.05 s plus one python start per set of parts. The whole template with 18 test files and about 2,300 checks takes 18 s with 2 jobs. Rarity RNG with 27 files and 7,300 checks took 62 s with 4 jobs, several minutes with two simulator runs beside it.
- `JOBS=4` is right for 8 processor threads. With the game or a simulator running `JOBS=2`, otherwise the game stutters and time limits hit tests that are fine.
- `LIMIT=300` seconds per test. A test that runs into it counts as failed. Tests of the whole script count as heavy: **at most 4 heavy processes on the PC**, with simulators and other agents. A run stopped by a limit of your own command (105 s once) looks like a broken test: start the full check in the background and read `tests/out/`.
- A test over 20 s is usually a loop in steps of 1/60 s, or a full plan calculated every tick. The same loop costs frames live.
- `native = true` in `T.world` made pure number loops 12 times faster and the script itself no faster.

## 8. Lune on Windows

- `lune` and `luau-lsp` come from rokit and work only in or below a folder with `rokit.toml` ("Failed to find tool"). The template has one, the first time run `rokit install` there. If it says a tool is not trusted, the user runs `rokit trust lune-org/lune JohnnyMorganz/luau-lsp` once: the prompt cannot be answered from here.
- Paths inside Luau code: `C:/...`. `/c/...` and `/tmp/...` fail there; Git Bash translates them only as arguments of a command.
- `lune run x.luau | head` ends the test with "The pipe is being closed". Write to a file, then read it.
- `fs.readFile` waits, and a wait inside the virtual clock never comes back. Read files before `T.world`, or give them as `files`.
- `for _, f in t do` calls `t` when it has `__call`. Use `ipairs` for tables of a fake library.
- Lune has no `Enum.KeyCode.Unknown` and no `Random`, `TweenInfo`, `RaycastParams`. The bench brings its own.
