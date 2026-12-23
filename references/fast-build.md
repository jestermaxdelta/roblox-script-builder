# Fast build: first version in under an hour, best form in a few hours

Everything here is measured from the time stamps of four builds: Rarity RNG (13 sections, 25,800 lines, 13 live versions), Become The CEO Tycoon, Run a Giant Sawmill, Realty Empire. T+ = time since the request.
The budgets in part 2 are targets for the template of this skill. They were not measured with it yet: write your own times into NOTES.md.

1. How it really went
2. Phase plan
3. Main session and sub-agents
4. Brief templates
5. Reviews and tests that were worth it
6. Stop rules
7. Express path (one hour, small games)

## 1. How it really went

| step | Rarity RNG | CEO | Sawmill | Realty Empire |
|---|---|---|---|---|
| dump read, facts and bench ready | T+0:09 | T+0:22 | T+0:16 | T+0:05 (facts only) |
| all code written | T+0:43 (14 agents) | T+0:42 (main session alone) | T+0:58 (22 agents) | T+0:06 |
| all tests green | T+0:50 | T+0:44 | T+1:00 | no tests |
| first live run | **T+3:55** | **T+0:50** | never | about T+0:10, by the user |
| first live fault fixed | 14 min after it showed | 2 min, the next one 35 s | - | 1 to 8 min each |
| panel in its final form | T+10:36 (third design) | with version 1 | with version 1 | second design |
| last milestone of the game | T+13:00 | - | - | - |

**What cost the time**
- **Going live late.** Rarity had 1,733 green checks at T+0:50 and ran in the game at T+3:55. In its first 18 live minutes it showed what no test, simulator or reviewer had said: the game moves an idle player to another server after 18 min and the script is gone, pads repeat 4 to 7 times a second, some answers take 2.5 s instead of 0.5 s, and mutation, one of the reset currencies, was spent in the wrong place (10 min lost).
- **The main session waited.** It had nothing to do for 157 of the 235 minutes before the first live run (reviews of 40 to 154 min), 17 of 45 in CEO (eight readers, after which it read the same code again itself), 39 of 61 in Sawmill, 181 of 233 for one Realty feature.
- **Building offline for hours.** The Realty rebuild feature took 3:50 with five verifiers and all checks green. Live it started 0 rebuilds in 9 min. Two short looks at the status file found three more faults.
- **Tuning on a wrong simulator.** Pads not turned, a gem timer 12 times too fast, a bonus "lost" on leaving that live is kept, passes and group bonus of the account ignored (rune speed 150 times too low), a lab that never finished, a price per opening that is per item. At least 17 of 79 tuning runs had to be marked void, others were quietly out of date.
- **Too many processes.** 28 reviewers with their own simulator runs on 8 cores next to the game: after 32 min one had finished. The full test run takes 2 min on a free PC and took up to 14 min in the crowd.
- **The panel was designed three times.** The hub alone took 3:17. It is in the template now: do not design a new one.
- **Fixes waited for the next big version.** One proven rule sat 50 min in the queue behind the hub. When it was put on top of the installed version alone, cash went from 2.4e351 to 7.2e373 in 40 s.
- **Starting Roblox by hand:** 21 min with two failed starts the first time, 11 min with two failed starts another time (process gone without a log). Use `live/`, and check after 30 s that the process is still there.

**What paid off most**
1. A contract file and a test bench BEFORE the agents: 14 agents wrote 13 sections in 34 min (first after 6 min, planner 31, resets 33). The only clash was two tests with the same temp file name.
2. A status file and a report file the session can read. CEO: 27 s of play showed two faults, both explained from the file.
3. Live facts in their own file. They beat FACTS, the strategy and the simulator, always.
4. A calculator on the game's real modules (81 min, one agent): it showed that two "walls" (97 min and over 24 h) were a wrong standing place (5 min and 20 min).
5. The live account's state saved every 5 min and used as the start of the simulator: 1:26 to 1:12 for one milestone, 3:04 to about 2:20 for the next.
6. NOTES.md with decisions, versions and open points. The main session lost its context ten times in 20 hours (the first time after 3.5 min of reading whole dump files) and went on each time from this file.

## 2. Phase plan

Big game (10 or more systems). Phases 3 and 4 run at the same time, that is where the hours are saved.

| phase | target | what | exit test |
|---|---|---|---|
| 0 Start and index | 0:00 to 0:05 | `python scripts/new_project.py --dump "<dump>" --work "<work>"` makes the project and `FACTS_DRAFT.md`: script list by size, remotes, folders, world parts, the player's own data in the dump | you can name every currency, every reset, every place to stand, and how state reaches the client |
| 1 Facts and contract | to 0:15 | FACTS.md: remotes with exact payload and call site, state paths, positions, prices, what each reset wipes, the forbidden list, one owner per file | an agent can write a section without opening more than its own scripts |
| 2 Game layer | to 0:25 | fill `05_game` (state, calls, ALLOW), load the game's real modules in the bench | the engine tests are still green, own test of `05_game`, a purchase remote is refused |
| 3 First live run | 0:25 to 0:50 | only harmless jobs: main income, free rewards, cheapest upgrade. Everything that can wipe progress is OFF. No permission to start Roblox: give the user the file and ask them to load it, then read the status file. New executor or PC: `tools/probe.luau` once | 20 min live without an error, LIVE_FACTS.md filled with the list below |
| 4 Sections | 0:15 to 1:00 | one agent per system, planner and resets first (longest) | each: own test 0 failed, type check clean |
| 5 Full build live | to 1:15 | all sections, checks 1 to 6 of part 5 | one main milestone reached live, nothing repeats without gain |
| 6 Strategy | 1:00 to 2:30 | calculator on the real modules, simulator corrected with LIVE_FACTS, then tuning from the live state | the simulator hits the live income and the next live milestone well enough (20 min live against 17 in the simulator was good enough) |
| 7 Hub settings | 1:15 to 2:00 | each section describes its options, a second agent checks that each one really does something | every switch off and on again leaves the farm as before |
| 7 Extras | 1:30 to 2:15 | only what the user asked for, the template has the rest | off by default, restores exactly |
| before 8: Reviews | 1:15 to 2:15 | at most 5 lenses, order in part 5 | every confirmed finding has a test that fails on the old build |
| 8 Watch | from 1:15 on, all night | monitor on the status file | see below |

**Measure in the first 20 live minutes** (each one was wrong or unknown in at least one build): answer time per call, whether the distance the client itself checks is enough, whether teleports hold, whether standing on a pad repeats, income per second of each place against the formula, what a reset really wipes, whether a bonus stays after leaving, whether a price counts per item or per press, what happens to an idle player (stay longer than 20 min on one server), whether the panel keeps its rights. The idle limit was in the dump all the time (the game's own idle counter): let the facts agent search for `Idled`, idle counters, rejoin and teleport scripts.

**Why resets stay off in the first live build:** a review found that after the last goal the script would have reset a finished account 25 times in 15 min. Switch them on when the wiped list is read from the game and check 5 of part 5 is green.

**Long watch.** `bash live/watch.sh` in the Monitor tool, started again when it expires (30 min). Fill in its `progress`, `place` and `find` patterns, without `progress` a standstill is not seen. It reports a dead status file, restarts, errors, 10 changes of place in 5 min and 15 min without progress. Read the report file yourself once an hour for the rest: a purchase that should have happened and did not. All of these came up after the first live hour: a buying window of 10 s that other purchases used up (reset cycles of 16 min instead of 4), no goal left for one income after the last milestone (100 min unnoticed), hopping between three places every few seconds (229 changes in 2 test minutes). Live faults took 3 to 25 min from notice to installed fix.

**Install rule** (`live/install.sh`, `--back <n>` is the way back). A fix goes on a copy of the INSTALLED version, alone, and live at the next good moment (just after a reset or milestone). A restart costs 26 to 81 s. Do not restart while the user is using the panel.

## 3. Main session and sub-agents

**The main session does itself:** index, facts, contract, `05_game`, the first live run, shared files (00, 01, 99, bench), every install and restart, the live watch, LIVE_FACTS, one-line fixes in files nobody is editing. Reading the dump yourself is faster than readers: 9 min for Rarity against 19 min for eight reader agents in CEO.
**Sub-agents do:** sections, one-lens reviews, the calculator, tuning, option texts, extras.

- **One owner per file, by name, for the whole project.** Send later findings to the same agent: it still knows its code. Write agent id and section into NOTES.md: one brief went to the wrong agent, and the panel was built to the old brief.
- **Contract first, then all agents in one message.** Fourteen briefs sent one after the other took over 2 min. The part that is equal for all belongs in FACTS.md, the brief holds only the scope.
- **Do not wait for all.** Assemble as soon as the first section is there; a missing section is just off.
- **Reviewers and testers work on a frozen copy** (`candidate.sh`), never on the parts others are editing. A test failed once only because its section was being written at that moment.
- **Put the newest live facts into the copy first.** About 16 of 83 findings of one big review described a single wrong rule that the live run settled in the same half hour.
- **How many at once.** Writing agents: 14 were fine. Anything that runs the simulator or all tests: at most 4 heavy processes on 8 threads (`JOBS=2` for the tests while the game runs), through one queue script, and never at the lowest priority (they then got 1 to 2 s of processor time in 5 to 10 min).
- **Section agents run only their own test.** The full run belongs to the main session, once per candidate.
- **Reports at most 25 lines.** Long reports and whole files fill the main context. Long results go into a file.
- **While agents work, the main session is live.** If you have nothing to do before the first live run, the plan is wrong.

## 4. Brief templates

Section agent:
```
You write ONE section of a Luau autofarm script for the Roblox game <GAME>. Folder: <work> (cd there in every Bash call, lune and luau-lsp only work below it).
Read first, completely: FACTS.md, LIVE_FACTS.md (measured, beats FACTS.md), parts/00_skeleton.luau, parts/20_farm.luau (the example to copy), testlib.luau.
Your files, nobody else touches them: parts/<NN_name>.luau, tests/test_<name>.luau. Edit nothing else.
Dump scripts to read: <file names>.
Scope, decisions as pure Logic functions so the test can call them:
- <system>: when <state path and condition> then <call with exact payload>. If the state does not change: <fallback>, then back off.
- Shares: reserves <keys>, standing spot <name>, what 80_brain gets from you <function>.
Rules: calls only through Ctx.fire / Ctx.ask and the ALLOW list (a missing name goes into your report). No Robux or premium currency. Wait for the state to change, not for a fixed time. A trip that brought nothing must back off. A purchase window ends when the purchase is done, not after n seconds. Settings only through Ctx.option.
Assemble to a file name of your own. Delete only files you made.
Done = type check without a line from your file, your test "N passed, 0 failed" on a freshly assembled script.
Report, at most 25 lines: what it does, test numbers, what only the live game can answer, contract changes you need, lines "for <section>: ...".
```

Facts agent (only when the game has more than about 10 systems; the main session goes on meanwhile):
```
Read-only research in a decompiled Roblox client: <dump>. Create only facts_<area>.md.
Area: <systems>. Not yours: <others>. Already known, do not search again: <list>.
For each system: remote name, exact arguments and types, file:line of the client's own call and every condition it checks before (distance, cooldown, unlocked, price); state path and type before and after; prices and caps as formula with the module name; positions and size of pads INCLUDING rotation; what a reset wipes, from the game's own list; what the server decides and the dump cannot show.
Also: idle kick, rejoin and teleport scripts; the values of this player in the dump (passes, boosts, progress).
Every line has its source. "Unknown" is a good answer, a guess is not. At most 120 lines, a recipe per system at the top.
```

Reviewer with one lens:
```
Independent review, lens "<lens>", of the frozen copy <folder>. Read FACTS.md, LIVE_FACTS.md, the open points in NOTES.md. Write only in review/<lens>/.
Question: <one question, for example: can the script get stuck for good or throw away progress, at any stage?>
Attack: <5 to 8 concrete situations>.
You did not write this code: assume it is wrong until you have seen it work. A finding needs proof: a small script that fails today, or a dump line that contradicts the code. No proof = "suspicion", at most 5. Would it happen in the live game, or only in our bench? No style remarks. One process at a time, no simulator run over 1 h of game time. Finish in 40 minutes with what you have.
Report: findings by damage (file:line, what goes wrong and when, proof, smallest fix), suspicions, what you checked and found right.
```
A second agent then gets the findings with: "Try to disprove each one against the CURRENT files. Answer real or not, why, and whether the proposed fix does harm."

Simulator tuner:
```
You find a faster way from <milestone A> to <milestone B>. Start state: <live state file, copy it>. Read NOTES.md (last 25 lines), LIVE_FACTS.md, sim/.
First: does the simulator reach the income and the last milestone of the live report? If not, find out why, correct the simulator, and only then tune.
Then find the bottleneck by calculation, and change WHAT is done or in which ORDER before you change numbers.
Work on frozen copies in <folder>, never in parts/. Compare old and new from the same state with the same 3 seeds; note every run in one line, rejected ones too.
Deliver independent groups in deliver/patch.py, each with its own test and its gain. A group counts only if it is better on all 3 seeds.
Report after 45 minutes with what is proven.
```

## 5. Reviews and tests that were worth it

**Tests, in this order. Stop at the first red one.**
1. Compile check, type check, ALLOW test (seconds).
2. The whole script for 5 virtual minutes against a server that never answers: count trips and calls. It found 36 useless round trips in 5 min in under a minute. The best test per minute.
3. The test of the changed section. A run without its "N passed" line counts as failed: tests ended silently more than once, and one money test quietly fell from 246 to 30 checks when a rule changed. Compare the number with the last run.
4. One simulated hour from a fresh account and one from the live state (about 1.5 min each): errors, violations, stuck points.
5. A finished account (everything bought, last goal reached) for 15 virtual minutes: no resets without end, and there is still a goal.
6. A fresh start of the script every 18 virtual minutes: found a leftover "in dungeon" flag that blocked whole sections after a reconnect.
7. All tests, once, on the exact file that gets installed, with nothing else running.
A live fix needs a test that fails on the old build. The simulator is not that proof: it reached the milestone at the same second with and without the 10 s window fix, because it never ran into the fault.

**Reviews, by what they brought.**
| lens | took | result |
|---|---|---|
| payments and payloads | 40 min | 4 real gaps. Cheap and about money: always, first |
| dead ends and thrown away progress | 107 min | the worst fault of the build (endless resets), accounts stuck at the start, a section blocked for ever. Always |
| live conditions (lag, death, missing parts, renamed module, double start) | 119 min | 6 real weak spots, one renamed module stopped everything. The fixes are in the template skeleton: ask only about new sections |
| safety of the panel (pasted settings, webhook, keys) | 54 min with check | 6 of 6 confirmed. Only when the panel library changes |
| the player's view, with pictures | under 2 h with check | 10 of 12 confirmed: texts, wrong times, a stopped farm that looks healthy |
| movement conflicts | 154 min | no endless loops, 3 jobs that interrupt long stays. Test 2 finds hopping in a minute, so run that first |
| speed and memory | 72 min | under 1 % of a core, two spikes, one stop fault. Only after changes to the skeleton |
| one reviewer per section, 28 at once | 90 to 112 min | many findings already fixed or known from live. Not worth it before the build has run live |
Second opinion on every finding: 35 of 83 fell away, and some proposed fixes would have done harm. No review before the first live run found the idle reconnect.

## 6. Stop rules

- **Go live now** when tests 1 to 3 are green and nothing in the build can wipe progress. Do not wait for reviews, simulator, panel texts or tuning. For later builds: tests 1 to 7.
- **Never tune before the simulator matches the live run.** When a live fact changes the simulator, mark all older results as void in the same minute.
- **Stop a study when the gain is smaller than the spread between seeds.** The same Rarity build reached its first milestone between 3:12 and 3:40. Under 10 % needs more seeds than it is worth.
- **Stop with numbers, go on with order.** Time shares and limits were noise (three studies of the dungeon share: 50 to 90 % no difference, one void, 40 against 75 % 2 min apart), and in Realty 540 simulations said "the settings are already close to the best" while the real limit, no free lots, stood in the live state. What helped was a different order, another place to stand, not wasting an item that is needed later (2 h 40 min in the simulator). The one kind of number that mattered: when to take a reset (up to 9 times the income).
- **Two tuning rounds without an accepted change = done** for this stage. Tune only the stage the account is in or reaches in the next hours.
- **A tie is not installed.** Write it into NOTES.md so nobody tries it again.
- **45 minutes without a live look is too long.** If a feature takes longer, put a small version live.
- **Finished** = last goal reached or steady, one hour live without error, 0 failed on the installed file, open points written down. Then only the watch goes on.

## 7. Express path (one hour, small games)

For a game with one main loop and up to about 8 systems (CEO: 8 areas, 1,800 lines, written by the main session alone). No readers, no simulator, no review round.

| minute | do |
|---|---|
| 0 to 5 | `new_project.py`, then read its draft: remotes, big client modules, the state of the player in the dump |
| 5 to 12 | read the core loop, the shop and the reset from the client's own calls; note payloads, positions, prices |
| 12 to 20 | fill `05_game`, load the price module in the bench |
| 20 to 30 | `20_farm`: income, rewards, upgrades by payback time through `80_brain`; adapt the test |
| 30 to 35 | tests 1 to 3 |
| 35 to 45 | live with resets off, read status and report after 30 s, after 2 min and after 5 min, fix |
| 45 to 60 | resets on after test 5, one agent for the remaining systems, one reviewer "dead ends", watch running |

Copy the CEO loop: start, read the status file after half a minute, fix, test with the live value that broke it, install. Version 2 was ready 2 min after the first look and version 3 needed 35 s. Leave the express path when a second reset layer, a second world or more than 8 systems show up: write the contract and cut it into sections.
