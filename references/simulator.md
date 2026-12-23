# The simulator: hours of the game in minutes

The assembled, unchanged script plays against a fake server on a virtual clock. It answers three questions before the live game has to: does the script get stuck somewhere, which of two versions is faster, when will the next goal come. Files: `sim/server.luau` (the rules of the game), `sim/run_sim.luau` (plays and reports, knows nothing about the game), `sim/slot.sh` (queue for heavy commands), `tests/test_sim.luau`.

The examples are from Rarity RNG: an RNG game with 7 big resets called Eclipses (hours apart at the end) and side currencies such as Chi, spores and roots.

Contents: 1 When it is worth it. 2 The small model. 3 Building one from the dump. 4 Running it. 5 Calibrating. 6 Comparing two versions. 7 Forecasts. 8 Where it lied to us. 9 Run time and process limits.

**The rule above all others: live beats the simulator. When they differ, repair the simulator first, then go on tuning.** A night of tuning against a wrong rule is worth nothing: when the real rule for Chi was measured (it is kept when the character leaves the pad), every run with Chi in it became void and two finished script parts had to be reworked.

## 1. When it is worth it

| game | do |
|---|---|
| long incremental or RNG game: resets, several currencies, a choice every few minutes, hours to the next goal | full simulator (this file). Rarity RNG: 7 resets, the last one takes hours, nobody can try variants of that live |
| tycoon, business game: the only question is what to buy next | small model (section 2) |
| obby, clicker, simulator with one loop, game finished in under two hours | none. Go live, watch the status file, repair. The live game is the better simulator there |
| short event, fighting, other players decide the outcome | none, the server side cannot be guessed |

Order: first a working version live, then the simulator. In the first hour live you measure the rules the simulator would otherwise guess (is a pad repeated while standing, what does a reset keep, how long does an answer take).

## 2. The small model (tycoon, business)

No fake server: load the game's own economy module and the planner of the script (`80_brain`, the pure functions in `Logic`), then loop "ask the planner, wait price / income seconds, buy, income again". 60 lines were enough for an 8 floor tycoon, 640 for a rebirth game with every special case.
- Load the planner from the shipped file, never a copy: the default settings of the script are part of what is tested.
- Every guess stands in one `ASSUME` table with its reason, and each one is varied by half up and down at the end. In Run a Giant Sawmill halving the workers moved rebirth 10 from 2h58m to 4h09m, and "does a tree have a minimum life" moved rebirth 20 from 14 hours to 2.1 days. That tells you what to measure live first.
- Calibrate with what other players show: their attributes in the dump hold play time and rebirths. Model 2h58m to rebirth 10, a real player 2h27m.
- The work of the script is a resource too (calls per tick, trips). The first Realty Empire model left that limit out and preferred hundreds of cheap buildings; it had to be added before the result meant anything.
- What it cannot find: faults of the script itself. For that the full simulator is needed.

## 3. Building one from the dump in an hour

1. **Load, do not type.** Costs, caps, chances, growth and requirement functions come from the game's config modules, loaded by `gamelib.luau`. Only what the server does with them is written by hand. A typed price list is wrong after the first game update, and typing hides reading mistakes.
2. **State** (section 3 of `server.luau`): one table, `w.state` of `gamelib.luau`, shown to the client with `w.push()`. In a game with a client data store that store itself is the state. `RECORDED` translates the names of the live recorder into the paths of `Ctx.val`; keys nobody knows are printed, not swallowed.
3. **Boosts** (section 4): each source calls `push(boost, "add" | "mul", value, source)`, one place adds them up. The source name gives `EXPLAIN` for free: how much each boost is worth at this moment. With that list the missing factors of section 5 were found.
4. **One handler per remote** (section 5) with every check the server can have: price, cap, cooldown, distance, unlocked. The checks are read from the client code that enables the button. It returns why it refuses, or the function that does it. Asked twice: when sent (`violations`) and when handled (`late`).
5. **Clock** (section 7): passive income, timers, restocks, potions running out, the daily reward. Virtual server time, not `os.time()`.
6. **Positions**: distance and shape as in the dump. Pads in Rarity RNG are turned boxes, not circles; before that was built in, all runs with one of the pads were wrong.
7. **Guesses**: a rule nobody has seen goes into `GUESSES` and, if both answers are thinkable, becomes an option of `S.attach`. Run both. The first live hour answers them, then the default changes.
8. **Numbers above 1e300**: keep amounts as log10 inside the server.

```lua
local function lgAdd(a, b) if a < b then a, b = b, a end return (b == -math.huge or a - b > 17) and a or a + math.log10(1 + 10 ^ (b - a)) end
local function lgSub(a, b) if b == -math.huge or a - b > 17 then return a elseif b >= a then return -math.huge end return a + math.log10(1 - 10 ^ (b - a)) end
```

9. **Mass luck** (a million rolls per second): draw the count per tick from the expected value (Poisson below 30, normal above), never roll one by one.
10. **Money remotes** stay in the handler table and answer "asks for a purchase": the simulator then also proves over hours of play that none is sent.
11. **Order**: first the script, then the server, and every answer after a latency. A script that sees its new state at once hides double sends, which the `late` list otherwise shows.

Finished when a new account plays one hour with 0 violations, or each violation is explained. A violation is a fault of the script or a wrong rule in the server; both are worth the look.

## 4. Running it

```bash
bash sim/slot.sh lune run sim/run_sim.luau 3                        # new account, 3 virtual hours
SEED=2 bash sim/slot.sh lune run sim/run_sim.luau 3 1 state.json    # from a recorded account, other luck
SCRIPT=old/full.luau QUIET=1 lune run sim/run_sim.luau 1            # another version, summary only
EXPLAIN=1 SAVE=end.json UNTIL="Rebirth 3" lune run sim/run_sim.luau 6
SET="AutoDaily=false,RebirthHours=3" lune run sim/run_sim.luau 6     # options of the panel by key, printed at the start; a wrong key or type ends the run
```

| switch | does |
|---|---|
| `SEED` | luck of server and script. The server has its own random numbers, so one more `math.random` in the script does not change the luck of everything after it |
| `SCRIPT` | plays an assembled file: how versions are compared (section 6) |
| `STUCK` | minutes without a milestone and without half a percent more cash that count as standing still (10) |
| `TRACE` | seconds between state lines, 60 for tables side by side |
| `LOG` | the script's own log lines with virtual times: the way to see WHY it stands there |
| `SAVE` | end state as a start state. Save shortly before a hard phase, then tune only that phase in minutes |
| `EXPLAIN` | which source gives how much of a boost at the end: the factor that would be missing without it |
| `UNTIL` | stops at a milestone, saves processor time in long comparisons |

Read the summary from the bottom: `RESULT`, `stuck`, errors, violations, then time per place and job. A job with 60 percent of the time is either the plan or the fault. The first 8 hour run of Rarity RNG showed 2.5 hours at one pad with a goal that moved two decades: the pad was wrong, the wall was not real, 20 minutes were enough with the right order.

The second argument (income factor) is for reaching late content quickly to find errors. Never take a time or a comparison from such a run: the balance between the currencies is gone.

## 5. Calibrating against the live game

Needed: two recordings of the account, `<slug>_state.json` from the executor's workspace (every 5 minutes by `90_report` or `live/state_tail.luau`, with the clock in `_written`; `S.start` in `server.luau` reads both kinds of names).
1. **Boosts first.** Load a recording, remove the boost values the game itself recorded, let the server work them out, print real / simulated / ratio for each. A wrong ratio names the missing factor: cash was x47 too low, and that was passes x2.2, Discord x1.1 and players online x6.5, raised by the game's own exponent of 1.4. At the end 36 of 36 boosts were exact.
2. **Check with the second recording**, which was not used for the repair. Otherwise you have only fitted one moment.
3. **Then rates**: gains between the two recordings against a replay of the same minutes.
4. **Then times**: a stretch of the live log from a recorded state, several seeds.
5. Keep the table in the project, one line per quantity, and write behind it what may be trusted:

| what | live | simulator | trust |
|---|---|---|---|
| boosts at a given state | recorded | ratio 1.0000 | yes |
| gems in 590 s | +616366 | +616366 | yes |
| one dungeon run | 1m13s to 1m22s | 1m18s to 1m19s | yes, only this difficulty |
| reset gain, three resets | 14.45K, 23.28K, 22.5K | 14454, 23284, 22498 | yes |
| 772K roots, from the same state | 37:39 | 43:12 to 45:05 | with care |
| Eclipse 4 to 5 | 62 min | 43 to 50 min | no, reason unknown |
| presents in 10 min | 3.8M | 2.9M to 3.1M | no |

Amounts and gains at a given state can be exact. Clock times over more than half an hour are 20 to 40 percent off. What has never been seen live is a guess, however good the rest fits.

**Start states.** Use recordings, not states put together by hand: a state typed from the status text had a key the game does not know, no passes and no likes, and opened runes about 150 times too slowly. Lay a state over the client value by value and start the clock at `_written`: without it merchants and a running research waited for hours that never came, and six comparison runs were void.

## 6. Comparing two versions honestly

```bash
python assemble.py new.luau $(ls parts | grep '^[0-8]\|^99')         # without the panel; the same for old.luau in the folder of the old version
for s in 1 2 3; do for v in old new; do
  SEED=$s SCRIPT=$v.luau QUIET=1 bash sim/slot.sh lune run sim/run_sim.luau 3 1 state.json > out_${v}_$s.txt 2>&1; done; done
grep -H "^RESULT" out_*.txt
```

- Same start state, same hours, same copy of `sim/`, both versions as assembled files. Freeze all of it in an own folder: other work on the parts goes on, and a repair of the server between two runs makes them incomparable. Write into the results table which server the run used.
- At least 3 seeds, 5 to 8 for a new account. The difference must be bigger than the spread of the seeds: "35:05 to 35:51 with a spread of 31 to 41 minutes" means equal. After 45 minutes the cash of two seeds of one version differed by up to two decades.
- One change per comparison. A build with three changes that is faster can hold one that is slower.
- Compare the time to a goal, not the cash at the end. In the toy game a planner that buys too little ends the first hour with 843K cash and one rebirth, the good one with 80K and two.
- Compare from the state the live account is in, and once from a new account so that the start does not get worse.
- **Equal results prove nothing about a repair.** Twice a real live fault was repaired and the simulator showed the same time before and after, because it never came into that situation. The proof is then a small test that builds the situation, fails on the old version and passes on the new one. The simulator only proves that the repair does no harm.
- A faster sub-goal is not a faster game: "quick research first" brought the first research after 17 instead of 33 minutes in two of three seeds, but the same number after 3 hours and fewer of another resource. Not installed.

## 7. Forecasts

Record the live state, run 3 seeds from it, name the range and add what your table says about times.

| forecast | simulator | live |
|---|---|---|
| first roots reset after the forest opened | 17 min | 20 min |
| Eclipse 5 | 05:25 | 05:26:40 |
| Eclipse 7 from the 09:58 state | 1 h | 1 h 21 min |

Tell the player "about 11:00, may be half an hour later", and forecast again from a new state when half the time is over. A long forecast from a new account is only good for the order of the phases.

## 8. Where it lied to us

| lie | what it cost | now |
|---|---|---|
| **price per bulk item**: the server charges every item of a bulk open and opens only as many as the cash covers. The simulator charged one price per open | all runs with paid packs were too cheap for a day, the script drained its cash live | ask of every bulk action: price once or per item, all or partial. Measure cash before and after ONE action |
| **hopping not reproduced**: live the farm changed the pad every 3 to 10 s because the cash was gone when it looked. In the simulator income was added before the script looked | the fault was only visible live | a test with a drained account; live watch that counts changes of place |
| **achievements not played**: the account had the game's own auto claim on, the fake server does not play it | the count stood at 54 in every run while live it rose: the number proved nothing | list what the server leaves out next to the numbers |
| **players online**: a public boost of x6.5 cash for everybody, no word of it in the account's data | new accounts looked twice as slow as they are | look for boards and server-wide boosts, put them into `MEASURED` |
| **missing passes**, group, likes | x47 cash and x42 bulk too little: every decision about that currency was wrong | boosts of a recording against the calculated ones, first of all |
| timer guessed: gems every 5 s instead of 60 | the first goal came after 1:16 in all runs of that evening, with 60 s after 3:36 | a timer that is not in the dump is an option until it is measured |
| nested state files loaded wrongly | "stuck for a night" at a point the real account walked through | after loading, compare a few values of the client with the file |
| one hit on all enemies instead of one at a time | dungeon 60 s instead of 76 s | time one run live |

What they have in common: the config modules were right every time, the rule of the server around them was not. So distrust in this order: what is taken when, what a reset keeps, what runs without the script, who gives boosts from outside.

## 9. Run time and process limits

- One virtual hour of the Rarity script (16 parts, 13,600 lines without the panel) took 15 to 40 s when the PC was free and 2 to 3 minutes when it was full; 10 hours took 9 to 19 minutes.
- The toy game needs 4 s for the 3.3 virtual hours to the third rebirth.
- Leave the panel out (default of `run_sim`): it redraws twice a second, a third of the real time. Next is reading the state through the game's data library: replace `Ctx.val` by a direct walk through the raw table for the run, with one run on the original to prove the same result.
- `w.clear()` every second, or the record of sent packets eats the memory of a long run.
- Every heavy command goes through `sim/slot.sh`, from sub-agents too, and all copies of the project share one queue. Six lune processes keep 8 threads at 100 percent, and the player's game runs on the same PC.
- No `nice`: the shells of an agent already run below normal priority. One step lower and the runs got almost no processor time.
- Runs over 2 minutes in the background with `timeout 3000` and output into a file. Test files that contain a simulation need more than the usual 2 minute limit when others are running.
- Look for leftover lune processes before you start a round, and stop only your own (by their working folder): others may be measuring.
