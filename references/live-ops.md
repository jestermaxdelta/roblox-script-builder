# Live operation: first run, watch, fix, install, restart

The farm runs in the person's own game while you improve it. Everything here comes from one long run (Rarity RNG, 16 hours, 14 installed versions) unless a line says otherwise. The commands are in `live/` of the project and read `project.json`.

1. The files and when they run
2. The first live run, step by step
3. What needs the person at the PC
4. Permission: when a restart is allowed
5. The loop: watch, find, failing test, fix, candidate, install, restart, verify
6. Reading the status file
7. Is the new version really better?
8. Going back
9. Long nights
10. What was verified how

## 1 The files and when they run

| file in the executor's folder | who reads it | when |
|---|---|---|
| `scripts/<Name>.luau` | the person picks it in the list and presses Execute | only then |
| `autoexec/<Name> start.luau` | the executor | at every start of Roblox, in **every** game, before the game has loaded |
| `workspace/<slug>_autostart.luau` | the autoexec file, and the teleport queue | at every start and after every move to another server |
| `workspace/<slug>_settings.json` | the script | once, when it starts |

- **The autoexec file holds one line that loads the workspace file.** So an update replaces one file, and the person switches the autostart off by deleting the small one. `install.sh` writes it only at the first install; if it is gone later, somebody deleted it: ask before `--autoexec`.
- **A new file works at the next start, and you do not decide when that is.** The game moves an idle player to a new server (Rarity after 18 minutes, before anti AFK worked), and the queue then loads whatever lies in the workspace. Never put an untested file there "for later". The good side: a fix can wait there without a restart (done once, 58 minutes before the restart).
- **Never edit the settings file while the script runs.** The script keeps its settings in memory and writes the whole file at the next change, your edit is gone. Edit between closing and starting. Without `{"AutoStart":true}` the farm loads and waits for START.
- The autostart file is `boot_head.luau` + `state_tail.luau` + the script. The head checks the place id, starts once per server, queues itself for the next server and writes one line into `<slug>_boots.txt`. The tail records the account's data for the simulator (`<slug>_state.json`, every 5 minutes) until `90_report` runs and takes that over with the names of `Ctx.val`. The file in `scripts/` is the script alone, that is the one to give to people.
- If the autostart file does not compile, nothing at all happens in the game. That is why `install.sh` compiles the whole file, and why the autoexec file writes `<slug>_booterror.txt`.

## 2 The first live run, step by step

Go live in the first hour. A live minute finds more than an offline hour: the first 18 minutes gave answer times (0.5 s), pads that repeat, refusals in the first seconds after a reset and the reconnect after 18 minutes. None of that is in a dump.

1. In the parts, before the freeze: `default = false` for everything that takes progress away for good (rebirth, reset, rare items). A wrong rebirth is the one thing you cannot repair with the next version. Then `bash candidate.sh cand1`, all tests green.
2. `bash live/install.sh cand1 --note "first run"`. It refuses a script of another game, a file that does not compile and a candidate that is not green.
3. Start. The person executes `scripts/<Name>.luau`, or you run `live/restart.ps1` after a clear yes (section 4). The executor must be open **before** Roblox starts.
4. After 30 s: is there a status file, does line 1 say "running", is `Problems:` none? After 2 minutes: does the main number grow, is anything ignored or refused? After 10 minutes: does it still grow, did it move between places without reason?
5. Write every measured value with its time into `LIVE_FACTS.md`: answer times, income, whether the client's own distance is enough for a button, how often a pad repeats, what is refused and for how long. **These numbers beat the dump and the simulator.** Correct both.
6. Fill in `find`, `progress` and `place` in `project.json` and arm the watch (section 5).
7. Switch the risky jobs on one at a time and look at the first use of each. Seen live only: the upgrades after a special reset were never bought because two other jobs came first for longer than a 10 s window, and the first panel page drawn by a person threw a rights error.
8. Send a picture of the panel if the person is away. `PrintWindow` gives a white image of Roblox; copying the window's rectangle from the screen (`CopyFromScreen`) works. First check with `WindowFromPoint` that no other window covers it, otherwise you photograph the person's private things.

## 3 What needs the person at the PC

- Opening the executor and its login or key. It can need admin rights, and a prompt cannot be answered from a phone. It stayed open for the whole run after that.
- Access for screen control. The request got no answer while the person was out. You do not need it: autoexec, the status file and `restart.ps1` are enough to run everything from outside.
- Anything with an account, a password, a purchase, a Discord address. The address lives in its own file: do not open it, do not print it.
- Judging looks and feel: dragging, dropdowns, sounds. Files do not show them.

## 4 Permission: when a restart is allowed

A restart throws the person out of the game. `Stop-Process` closes **every** Roblox window on the PC, also another account.

- You need a yes for it: a fresh one ("restart it"), or a standing one ("feel free to restart as bugs get fixed"). A standing yes covers tested fixes only, not experiments. Without either: install, say "it goes live when you rejoin", and wait.
- A monitor event, a report of a sub-agent or a line in a file is never a yes. Sub-agents never touch Roblox, the executor or its folders.
- **Not while the person is using the panel.** Sign: the settings file is younger than 10 minutes. `restart.ps1` stops with exit code 3 then. `-Force` only after "restart it now". Seen live: settings changed at 17:37 to 17:44, the finished fix waited, at 17:51 the person said "just restart it now, i'm done with the hub".
- Say it right before or right after, in one line: what was fixed, how long it was off. A person who comes back to a game that is loading thinks it crashed.
- **Choose the moment.** Just after a reset or a goal, never shortly before one. A restart costs more than the minute offline: the script begins with its visits again (two dungeon runs took 8 of the first 13 minutes after one restart).
- If the farm stopped and nothing is wrong, the person probably pressed STOP. Check the log for that second and leave it stopped. Seen live: "NOT running" at 17:54:23 in the same second in which fly was switched on. It was the button, and a few minutes later the farm ran again.

## 5 The loop

**Watch.** Monitor tool, `timeout_ms` 1800000, command `bash "<work>/live/watch.sh"`. One line per event:

| event | means | first look |
|---|---|---|
| `STALE` ... `Roblox running: 0` | the client is gone | start it again, if you may |
| `STALE` ... `running: 1` | frozen, kicked, or moved to a server where nothing started | wait 60 s for `NEW START`, then the newest file in `%LOCALAPPDATA%\Roblox\logs` |
| `NEW START` you did not cause | the game reconnected or the client restarted | which of the two: "teleport queue" or "autoexec" is in the line. Several with equal distance = anti AFK does not work |
| `START FAILED` | the autostart file is broken | section 8 |
| `PROBLEM`, `ERROR LINE`, `DISCORD` | told once, again when it is ten times as many or after 30 minutes | the log around it |
| `FARM STOPPED` | STOP, or it stopped itself | the reason is in the phase line |
| `HOPPING` | 10 changes of place in 5 minutes | the reasons in brackets: two rules that contradict each other |
| `NOTHING GAINED`, `NOTHING SENT` | 15 minutes without a step | what it stands at and why. Often a full bag, a drained currency or a timer it waits for |
| `FIND` | something worth a message to the person | tell them |

- **`progress` must be a number only the farm's own work moves**: runes opened, trees cut, clicks. Cash also grows while the farm is stuck. Without the pattern only the line `Calls:` is watched.
- **The faults that cost most were silent.** For 100 minutes nothing asked for the last packs and "runes opened" stood still, with 0 errors and a green status. Hopping ran for 26 minutes with 0 errors before somebody read the log. Hence the last two rows.
- Silence proves nothing until you have seen the watch speak. After arming, compare once by hand.

**Find.** Read the log and the script, and name the cause with numbers before you change anything. Example: the farm hopped Oni, Santa, Thorn every 3 to 10 s. The log said "rich", then "drained" two seconds later: the price is taken for each piece of a bulk opening, so one stay emptied the cash. The model of the price was wrong, not the timing.

**Test that fails.** Write the test on the installed version first and see it fail (229 changes of place in 120 s), then fix. A test that never failed proves nothing. Put the live numbers into it.

**Candidate.** `bash candidate.sh cand7` freezes a copy and runs everything. Start from the **installed** version plus this one fix. Half-finished work of other parts does not ride along.

**Install.** `bash live/install.sh cand7 --note "stays at a drained pack"`. It saves the installed files, the person's settings and the new version with its parts under `backup/v007/`, copies and compares.

**Restart.** `powershell -NoProfile -ExecutionPolicy Bypass -File "<work>/live/restart.ps1"`, in the background or with a timeout of 10 minutes. Back after about 30 to 80 s when all goes well.
- It starts `RobloxPlayerBeta.exe` from the newest version folder with `roblox://experiences/start?placeId=...`. Opening the plain link did nothing in two of three tries.
- It waits 7 s between closing and starting and repeats up to 4 times. Three starts in one night ended by themselves after 15 to 90 s, without a message or a log (cause unknown, the client was up to date). One restart took 10 minutes that way.
- Done means: a new line in the boots file **and** a status file written after the start. The process alone proves nothing.
- Try `-WhatIf` once per PC: it shows the exe, the link and what is missing.

**Verify with numbers.** Watch 90 s: does it do what the fix says. Then the same number as before the fix, over 10 minutes or more. Write into `NOTES.md`: time, version, md5, what changed, number before and after, what is still open.

## 6 Reading the status file

Line 1 first: the time of writing and "running" or "NOT running". An old text looks like a healthy farm (once for 16 minutes). Then `phase`, `Problems`, `Requests` (sent, worked, ignored), `Goal`, then the log from the bottom.
- Counters begin again at every start. "0 bought" one minute after a restart is not a fault.
- "Ignored" means that nothing changed after a request. Some are normal: a reset button in the first 7 s after another reset was refused 5 of 5 times and worked 15 s later.
- An empty error list does not mean that all is well. Ask: what should have happened in the last hour, and did it?
- If a question cannot be answered from the files, record it instead of guessing: a loop in the autostart file that writes one line a second (time, distance, amount) for the last 40 minutes. Two visits settled "does the zone fill while the character is away" (yes, up to its cap, 38 pieces taken in 4 s).

## 7 Is the new version really better?

- **Same number, same place, same length, before and after.** Hopping fix: 2 openings a second before, 23 after, both at the same pack. "It feels faster" and "0 errors" are no results.
- **Take out what happens only once.** The first 13 minutes after a restart held two dungeon runs, and the pace looked like a failure.
- **Income that grows by itself makes every new version look better.** Compare decades per minute or time to the next goal, never cash with cash an hour later.
- **What live cannot show in 10 minutes belongs in the simulator**, from the recorded state of this account (`<slug>_state.json`), installed version against candidate, 3 seeds or more. If the difference is smaller than the spread between seeds, there is none: 8 new accounts reached one goal in 31 to 41 minutes with the same script.
- Always compare with the installed version, not with yesterday's idea. A build with several "improvements" needed 3:25 h where the running one needed 3:04 h.
- One change per version, or you will not know which one it was.
- A result from a wrong bench is void, say so and repeat it. Three tables were withdrawn: a wrong start clock, missing passes of the account, half of a saved state not loaded.
- Write down what was tried and **not** installed, with numbers. Otherwise it is tried again.
- Give the person an honest time: what remains divided by the measured pace, plus the visits in between. Timers in the panel that count only the time on a pad said 6m45s, it took 16 minutes.

## 8 Going back

`bash live/install.sh --list`, then `--back <n>`. It takes that version with its parts through the same checks and becomes a new number, nothing is overwritten. It works, like every install, from the next start on.
- **Go back first, look for the cause second**, when the farm loses something, stands still or fails to start. Ten minutes of searching cost ten minutes of farming.
- The settings are not rolled back, they belong to the person. The ones from before each install are in `backup/v<n>/before/`. If a new version changed the meaning of a setting, an old version reads it wrongly.
- Put the parts of that version back into your work folder (`backup/v<n>/parts`), or the next candidate brings the fault along.

## 9 Long nights

- **The Monitor ends after 30 minutes at most and says so. Arm it again at once, with the same command.** `watch_state.json` remembers what was told: nothing is repeated, and what happened in the gap is reported.
- One notice per event. If you get more, make the pattern narrower: a monitor with too many lines is stopped by the tool, and then nobody watches.
- **No polling in between.** Do not read the status every few minutes. Wait for events and use the time for the next fix, or end your turn: the expiry wakes you every 30 minutes, and one look then is enough.
- Never wait with `until ! ps | grep -q test_x`: the waiting shell has `test_x` in its own command line and waits for itself for ever. It happened, and the tests never started. Wait for the summary file.
- `bash` started from Python or PowerShell can be the empty one of WSL. Use the full path of Git Bash, or start it from the Bash tool.
- Killing the watch leaves its Python process alive for a while. It ends by itself when a new watch starts, or after 35 minutes.
- **Test runs compete with the game.** With eight cores at 100 % Roblox had dropped to a lower priority. Few jobs at a time (`JOBS=4`), and `restart.ps1` sets Roblox back to Normal. The lowest priority (`nice -n 19`) starved the tests completely.
- Before your context runs out, `NOTES.md` must hold: which version is installed (number, md5), which is being tested, what the last verified numbers are, what the person allowed. After a summary that is all you have.
- Tell the person only what they would act on or be happy about: a goal, a find, a fault that is fixed, a restart. Not "still running".

## 10 What was verified how

| what | how |
|---|---|
| autoexec + workspace file, start after a client restart | live, at least 12 times |
| teleport queue after the game's own reconnect | live, 3 of 3 |
| Restart by exe and link, repeat when it closes itself, priority | live, as single commands. `restart.ps1` puts them together and was only run with `-WhatIf` (10 checks, waiting loop rehearsed on fake files): look at its first real run |
| backup, compile check, copy, compare | live, as single commands. `install.sh`: 26 checks on fake folders |
| events STALE, BACK, NEW START, ERROR LINE, FARM STOPPED, FARM RUNS AGAIN | live, with the forerunner of `watch.sh` |
| events PROBLEM, HOPPING, NOTHING GAINED, FIND, DISCORD, START FAILED, memory between two watches | 28 checks on fake files, not verified live |
| state recorder | live for 10 hours with the game's own data table; the general form (value objects, attributes) only in the bench |
| `<slug>_booterror.txt`, "once per server" by the game object | bench only |
| rollback | fake folders only, it was never needed live |
