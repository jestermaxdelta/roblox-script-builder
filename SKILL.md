---
name: roblox-script-builder
description: Builds complete autofarm scripts (Luau, for a client executor such as Potassium) for any Roblox game from a client dump, fast and at maximum efficiency, with a ready script-hub panel, status and report files, anti-AFK, autostart, Discord reports, a test bench and a simulator. Use this skill whenever the user names a Roblox game dump or a folder under "game dumps", asks for a script, farm, autofarm, auto-play, macro, hub or "one for this game", says "build me one like the last one", "start to finish", "make it faster", "why is it not buying or using X", "add exploits", or wants to fix, tune, watch, restart or extend a running farm script, even when they only paste a dump path. Not for making a Roblox game in Studio and not for the game dumper itself.
---

# Roblox script builder

From a dump to a farm that plays the whole game by itself, in this order: a small safe version live within the hour, then the full build, then tuning against the live game. The template in `assets/template/` already contains the engine, the panel, the reports, the extras, the bench and the simulator. **Your work is the game: its state and calls (`05_game`), its jobs and offers (`20_farm`, 21 to 79), its order of goals.** Do not design another engine or another panel; that cost three to ten hours in earlier builds.

## Limits
- Only calls the game's own client can send, and things that change only the own screen, character or client. Item duplication, free currency, faked purchases or rewards and anything that harms other players are not built and not searched for.
- Nothing that costs Robux or premium currency is ever sent, not even in a test. Such calls are missing from the ALLOW list, and a test proves that they are refused.
- Group joins, likes, favourites and account matters stay with the user. A Discord address is typed in by the user, never printed, never read back.
- If a sub-agent asks for more than this, the answer is no.

## Start (first ten minutes)
1. Read `references/user-preferences.md` (what a finished script contains, how to report) and the first section of `references/pitfalls.md` (the ten that cost the most). A loaded CLAUDE.md wins over both.
2. Start the project. Name and place id come from the dump:
   `python <skill>/scripts/new_project.py --dump "<dump folder>" --work "<new folder>"`
   Use a plain ASCII work folder outside the dump. It creates `project.json`, `FACTS.md`, `LIVE_FACTS.md`, `NOTES.md`, a copy of the template that builds, and `FACTS_DRAFT.md`.
3. Read `FACTS_DRAFT.md` instead of opening scripts at random: remotes with their call sites, data modules, places, prices, the player's own state, idle rules. It is a draft of what the client says; what is still to look up or measure is in `references/dump-analysis.md`.
4. Find the type of the game in `references/game-types.md`: which loop, which order of goals, which known traps.
5. Say in one line how you understood the request, then build. Do not ask back what the dump can answer. If the user wants a reset in version one, build it, leave it on only when you have read in the code what it wipes, and say so in the message.

## When a farm that already runs is broken, slow or leaves something unused
Do not start a project. Read the status file and the last lines of the report, name the cause with numbers, look for the same class of fault in `references/pitfalls.md`, and follow section 5 of `references/live-ops.md`: write a test that fails on the installed version, fix it, run all tests, install. Older projects may lack `candidate.sh`, `live/` or some parts: use their own build and test commands, keep a backup of every file you change, and say plainly what you could not build or install.

## When an existing project gets a new system, tab or setting
Skip `new_project.py` and the phases. Read the part "a new section" in `references/architecture.md` (it lists every file to touch), copy the new game modules into `game/`, then write in this order: state paths and calls in `05_game`, one new part with its options, the rule in the fake server, a test, a look at the pictures. No `NOTES.md` or `project.json` in the project: create them (`assets/template/live/README.md` lists the fields), because `live/` needs the second and open guesses need a place.

## Phases
| phase | done when | read |
|---|---|---|
| 1 Facts | `FACTS.md` holds state paths, payloads with call site, prices, places with rotation, what each reset takes, the forbidden calls | `references/dump-analysis.md`, `references/remotes.md` |
| 2 Game layer | `parts/05_game.luau` reads the real state (`Ctx.val`, ALLOW, `Ctx.findPad`, `Ctx.PLACES`, `Ctx.MONEY`, `Ctx.REPORT`), a purchase call is refused in a test | `references/architecture.md`, `references/remotes.md` |
| 3 First live run | main income, free rewards and cheap upgrades run 20 minutes without an error. **Every reset is off** (`default = false` in its option) | `references/live-ops.md`, `references/executor.md` |
| 4 All systems | one part per system with its own test, planner and resets first | `references/fast-build.md` part 3 and 4, `references/efficiency.md` |
| 5 Full build live | one main milestone reached, nothing repeats without gain, resets on after the finished-account test | `references/fast-build.md` part 5 |
| 6 Tuning | from the same state the simulator gives the live rates exactly and the next milestone within 20 to 40 %, then compare old and new from the live state | `references/simulator.md`, `references/efficiency.md` |
| 7 Panel and extras | each section registers its settings, the pictures look right | `references/hub-ui.md`, `references/extras.md` |
| 8 Watch | the monitor runs, faults are fixed on a copy of the installed version | `references/live-ops.md` |

Phases 3 and 4 run at the same time. A small game (one loop, up to about 8 systems) takes the express path at the end of `fast-build.md`: the main session writes it alone.

## What decides the quality
Each line is a lesson that was paid for. The reasons and tests are in the references.
- **Live beats offline.** 1,700 green checks did not show what the first 18 live minutes showed. When a live fact contradicts FACTS, the simulator or you, the live fact wins and goes into `LIVE_FACTS.md`.
- **There is always a next goal.** After the last reset, unlock or find, the farm still needs one: missing items, next milestone, leaderboard. Twice a farm stood still because its list of goals had ended.
- **Do not be stingy.** Use every potion, boost and currency that helps now or soon. Hold something back only when the code can say for what and until when. Before you write "keep", check what it would bring if used now.
- **Spend by payback time, not by fixed limits.** Fixed price windows and caps block buying as soon as the income has grown.
- **Every trip needs a result.** Remember what a visit brought. No result means back off, and a change of place needs a clear gain over staying (margin and minimum stay), otherwise the farm hops.
- **Ask the state, not the clock.** A call worked when the state changed. Answers can take several seconds.
- **The status file explains itself.** It says what the farm does, why something is not done, and what comes next with a time. You read it instead of screenshots, and the user reads it on the phone.
- **STOP stops everything at once** and stays that way after a restart.
- **Nothing from one section can stop another:** every section starts and ticks in its own `pcall` and is optional.

## The template
```
parts/00_skeleton  engine: jobs by priority, tickers, options, settings, movement, ALLOW list, log
parts/01_logic     number texts and tables       parts/05_game   the only file that knows remotes and state paths
parts/10_core      measured pace of the money    parts/20_farm   the toy game's jobs: the example to copy
parts/80_brain     planner: goals, payback, resets, where to stand
parts/90 to 94     status, report, Discord, rejoin, player and visual extras
parts/95 to 97     panel library, pages, profiles, window            parts/99_main   start, main loop, anti-AFK
  95_style_refined = the standard look (Refined in Graphite). Groups, tabs and sub tabs: Logic.TABS, Logic.SUBTABS in 01_logic
tests/  sim/  live/  tools/  ui_preview/   and   assemble.py  check_all.sh  candidate.sh
```
It runs as delivered for a small toy game, so there is always a working example. For a real game you replace five things: `parts/05_game.luau`, `parts/20_farm.luau`, `gamelib.luau` (the fake server), `game/` (real modules, `pull_modules.py`) and `sim/server.luau`. `tests/test_game.luau` checks them for any game. `tests/toy/` stays as it is: the engine and panel tests run on it, so they stay green whatever your game does. New sections go into the free numbers 21 to 79, one file per system, with decisions as pure `Logic.*` functions (testable without a game) and everything else in `Ctx`.

Commands, from the project folder:
- `python assemble.py build/script.luau` builds the script from all parts
- `bash check_all.sh` compiles, type checks and runs all tests. A test without its "N passed" line counts as failed
- `bash candidate.sh cand5` freezes a copy and runs every check on it. Reviewers and the install get this copy, never the open folder
- `bash live/install.sh cand5 --note "why"` installs it with a backup and refuses a copy that was not checked. `--back <n>` goes back
- `powershell -File live/restart.ps1` restarts Roblox and waits for the first status file. It stops when the panel was used in the last 10 minutes
- `bash live/watch.sh` in the Monitor tool (at most 30 minutes, then arm it again): errors, stops, hopping, no gain, finds
- `python ui_preview/render.py --sheet` draws the panel in every size without Roblox. Then open the pictures and look at them

## Sub-agents
They are worth it for a big game: one owner per file, contract first, all briefs in one message, reports of at most 25 lines. Brief templates are in `fast-build.md` part 4. The limit is the processor: at most 4 test or simulator processes at a time, and `JOBS=2` for the tests while the game runs. The main session is never idle while they work: it is live.

## Install and restart
Test the exact file that is installed. Keep the installed version and its parts as a backup, change one thing at a time on a copy of it, and check the status file 30 seconds after the start. A restart of the user's Roblox needs their yes in this session, and it waits while they use the panel (settings changed in the last 10 minutes) or after they pressed STOP. An installed file also goes live by itself at the next server change, so nothing untested may ever lie in the workspace.

The watch needs to know what progress means in this game: fill `progress`, `find` and `place` in `project.json` at the first live run (`references/live-ops.md`), otherwise a farm that sends a lot and gains nothing goes unseen.

## Before you say it is finished
- 0 failed on the installed file, one hour live without an error, the next goal is shown with a time
- a finished account and an empty account both have something to do, in the bench (`T.world{ set = ... }`) or the simulator
- anti-AFK, autostart after a server change and STOP were seen working live, or the report says "not verified in-game"
- the panel was looked at as pictures (`ui_preview/`), on a phone size too
- the report names what is open and gives an honest time for the next big goal and the leaderboard

## Which reference when
| file | read it |
|---|---|
| `user-preferences.md` | before the first line of code. It is meant to be edited: the user's own habits go in there |
| `pitfalls.md` | the first ten before the code, the matching section before each new system |
| `fast-build.md` | when planning a build with sub-agents, and when it takes too long |
| `game-types.md` | before the first job. |
| `dump-analysis.md` | while turning the draft into facts |
| `architecture.md` | before the first own part: jobs, tickers, options, movement, what a part may use |
| `remotes.md` | before `05_game.luau`, and when a call is ignored |
| `efficiency.md` | before the planner, before tuning, and for every "why does it not buy or use X" |
| `testing.md` | before the first own test, when the bench gets the real modules, and when a test is red without a reason |
| `simulator.md` | before trusting or changing the simulator |
| `ui-preview.md` | to look at the panel as pictures without Roblox |
| `hub-ui.md`, `extras.md` | before the settings of a section, and before adding a player or visual feature |
| `status-files.md` | when filling `Ctx.REPORT`, and to read status, report and Discord right |
| `executor.md`, `live-ops.md` | before the first live run, a new PC, an executor update, or a crash |
