# Status files, Discord and the Server tab: seeing the live game from outside

You cannot look at the screen while the farm runs, and the person is often asleep. The script therefore writes text files into the executor's workspace, and you read those before you ask for a screenshot. `90_report` writes them and fills them from one table, `Ctx.REPORT`. The method and the numbers below are from Rarity RNG, live for whole nights. This general version was tested on the bench only: not verified live.

## 1 Read everything with one command

Git Bash, `toy` = the slug of the project:
```bash
W="$LOCALAPPDATA/Potassium/workspace/toy"; for f in status report; do printf '\n## %s, %d s old\n' $f $(( $(date +%s) - $(date -r "${W}_$f.txt" +%s) )); cat "${W}_$f.txt"; done; printf '\n## starts, milestones, Roblox running\n'; tail -n 3 "${W}_boots.txt"; tail -n 5 "${W}_history.txt"; tasklist | grep -c RobloxPlayerBeta
```
Something fresher than the last minute: `printf 'report state' > "${W}_ask.txt"`, wait 11 s, read again. The script does what the file says (`status`, `report`, `state`) and empties it.

For a long watch use `live/watch.sh` (one line per event, see `live-ops.md`). Do not poll the files yourself: a watch has to report changes only, our first one repeated the same line.

## 2 The files (`<slug>_` in front)

| file | written | answers |
|---|---|---|
| `status.txt` | every 10 s, also while stopped, and once at the unload | is it running, what does it do, what is wrong |
| `report.txt` | every 60 s of running and at the end | which requests work, which are ignored, when was what reached |
| `history.txt` | one line per milestone, last 300, over all sessions | what happened in the night, how long does one reset take |
| `state.json` | after 40 s, then every 5 min | the account as numbers: start state for the simulator |
| `boots.txt` | one line per start (`live/boot_head.luau`) | who started it when: "autoexec" = Roblox restarted, "teleport queue" = the game changed the server |
| `status_last.txt`, `report_last.txt`, `state_prev.json` | at the first save of a new session, the state at every save | what was going on right before a crash or restart |
| `ask.txt` | by you | a wish from outside |
| `settings.json` | on a change in the panel | what the person switched. Only what differs from the default |
| `webhook.json`, `rejoins.json` | by `93_server` | nothing for you. Never open the first one: it holds an address that works like a password |

## 3 The status file, line by line

```
Toy Tycoon autofarm v1.0.0, written 2026-12-23 18:29:12, running for 1h00m
phase: clicking for Rebirth 3
job: earn
Cash: 86.94K, 1.2K a second
Goal: Rebirth 3: 86.64K of 10M (about 2h17m)
Buying: saving for Value 50, 1m25s
Requests: 39821 sent, 37235 worked, 0 ignored, 2586 only counted
Anti AFK: 70 of 70 key taps arrived, 60 min on this server
Last news: 18:28:40 Value 40
Calls: BuyUpgrade 254, ClaimDaily 1, Click 39564, Rebirth 2
Problems: none

18:29:10 rebirth 2 done
== end
```
| question | line |
|---|---|
| Does it run at all? | 1: the time must be younger than 75 s **and** there is no `NOT running`. An old text once looked like a healthy farm for 16 minutes |
| Why did it stop? | `phase: stopped: <reason>`. `paused` and `stopped` alone = the person did it |
| Does it get richer, when is the next goal? | `Cash`, `Goal` |
| Does it wait for something? | `Buying`, `phase` |
| Does the server accept what it sends? | `Requests`, then the report. `only counted` = more than 3 of one kind were waiting, those are not followed |
| Will it be kicked for idling? | `Anti AFK`: both numbers must grow together |
| What did it try? | `Calls`: a name that is missing here was never sent. Compare with what the farm should do |
| What is wrong? | `Problems`, table in section 5 |

A line for something of your game costs one line of code: `Ctx.row("Pets", fn)` (also in the panel) or `Ctx.statusLines = { { "Pets", fn } }` (file only). Give every section a line that says **why it does nothing right now** ("saving for the reset, 12 min"): live, one count stood still for 100 minutes while everything else looked healthy, and no line said why.

## 4 The report file

```
== Requests: 25 sent, 23 worked, 2 ignored (worked = a change within 3 s)
  Rebirth: sent 2, worked 0, ignored 2, ignored from 85 studs
  BuyUpgrade Speed: sent 12, worked 12, ignored 0, answer after 0.2 s, slowest 0.3 s, took its price 12 of 12 times
== Ignored or late requests, last examples
  Rebirth at 1m30s | Cash 13K | cost 100K of 13K cash | 85 studs from the rebirth pad | server: "You need 100K cash to rebirth"
== Spots
  Daily pad: 2 stays, 17s, 2 gains, repeats while standing: no (2 stays), first after 0.1 s
== Movement
  Teleport: 193 trips, 0 ended more than 8 studs off, 2 were pulled back within 1 s, 191 held (longest 438 studs)
```
It answers the questions a dump cannot, because the server's code is not in a dump: how far away a request still works, whether a pad repeats while you stand on it, whether a price is really taken, how long an answer takes. Found this way live: answers after about 0.5 s, pads that repeat 3.8 and 7 times a second, a reset that is refused for some seconds after another reset.

**Fill the table in `05_game` before the first live run**, or the first run teaches you little. All fields stand at the top of `90_report.luau`:
```lua
Ctx.REPORT = {
	marks = { { name = "Rebirth", path = { "stats", "rebirths" }, run = true }, { name = "Speed", path = { "upgrades", "Speed" }, step = 10 } },
	requests = { BuyUpgrade = { change = "up upgrades/{1}", by = 1, price = priceOf }, Rebirth = { change = "up stats/rebirths", at = whereIsThePad } },
	spots = { { name = "Daily pad", at = whereIsDaily, gives = "daily/at" } },
}
```
Without `requests` the `proof` of the ALLOW list is watched, and a RemoteFunction is judged by its answer. Hand the game's own popups to `Ctx.heard(text)`: the reason of a refusal then stands beside the request.

A milestone counts once per run (between two big resets), because games give levels and zones back after each reset, and getting them back is no news. The panel and Discord read the same `marks`.

## 5 What the script notices by itself (`Problems:`)

| text | usual cause | look at |
|---|---|---|
| `X was ignored 3 times in a row` | too far away, price not there, a lock you do not know, wrong arguments | its examples in the report: distance, price, server text |
| `X refused 2x` | your own ALLOW list or `check` stopped it | the log line `refused X: why` |
| `nothing grew for 12m00s` | stuck, a drained currency, or everything is bought | `phase`, `Buying`, the last log lines |
| `standing at P for 25s without getting anything` | pad locked, price missing, character beside the pad, pad gives once per visit | `Spots`, then `Ctx.nudge()` |
| `eggs failed 5 times: ...` | an error in that job. It rests 5 s, 30 s, 5 min, the others go on | the text names file and line, `assemble.py --where` finds the part |
| `the job eggs has been busy for 2m10s` | a wait without an end | that job: every wait needs a time limit |
| `no character for 40s` | dead and not back, or the game moves the player | `boots.txt`: did a new server follow? |
| `switched off: farm` | a part threw while loading: a renamed module | log line `section ... is switched off` |

**`Problems: none` does not prove that all is well.** For 100 minutes one job simply never asked for anything, with 0 errors. So ask: what should have happened in the last hour, and is it in `Calls` and in the history?

## 6 The state recording for the simulator

Flat JSON, one value per path of `Ctx.val`: `{"_written":1797945146,"daily/at":1797941806.4,"stats/cash":70388.6,"upgrades/Speed":50}`. `sim/run_sim.luau` sets them one by one into the fake server.
- **Record everything the server's rules read, not only what the farm reads**: game passes, group or like bonuses, players online, running boosts with their end time, timers, luck. Ours lacked passes, likes and players online at first, and the simulator was off by x47 in cash.
- **`_written` must be there** (server time). Every timer in the file counts against it. Without it a research was still running for hours in the simulator, and six comparison runs were void.
- **Only names `Ctx.val` knows, no other `_` keys.** One unknown key stops the simulator, and that is right: it would play with a wrong account.
- A game with a data store: `record = function() return client() end` returns the whole table, `plain = function(t) ... end` turns its big-number objects into text such as `1.5e404`.
- No `nan` and no `inf`: JSON cannot hold them, and one of them loses the whole file. `90_report` leaves them out.
- Take two recordings 10 minutes apart: repair the simulator with the first, check it with the second (`state_prev.json` is the one 5 minutes before).

Look into it without printing 800 values into your context:
```bash
python -c "import json,sys;d=json.load(open(sys.argv[1]));print(len(d),'values');[print(k,d[k]) for k in sorted(d) if sys.argv[2] in k]" "${W}_state.json" stats/
```

## 7 Privacy

- The files stay on the PC. Texts for other people ("Copy status text", Discord) go through `Logic.cleanText`: name, display name, user id, server id and webhook addresses are taken out. The status **file** is not cleaned, so never write a player name into a row or a log line.
- Messages of the server are stored without names and long numbers. Arguments of a request with `secret = true` (codes) are never written.
- Paste parts of a state file into a chat or a brief, not the file: it is the whole account.

## 8 Discord and the Server tab (`93_server`, not verified live)

- **The person types the webhook address**, never you. It stands only in `webhook.json`, everywhere else as `discord.com/********`, and error texts of web requests are dropped because they repeat it. Why: in a review an address typed into the field for codes was sent to the game, logged and saved.
- **Messages hold game progress only**: resets, milestones, records, problems (each once in 30 minutes, those from section 5 only after a minute), a report every 30 min, 1 h or 3 h (off by default). 5 s between two messages, a pause as long as a 429 asks for, no more tries after 401, 403 or 404. "Send a test" shows the answer.
- **Rejoin when disconnected** is off by default. It waits 10, 20, 40, 80, 160 s, at most 5 times an hour, counted over server changes. It stays out after moderation, code 268, another device, and the second time the game itself throws the player out (267): then stop and tell the person.
- Rejoin, Change and Smallest server queue the autostart file for the next server. Without that file they say that the script must be started again there. The server list comes from Roblox's public list and needs only the place id. "Unload the script" asks first and counts as STOP, so autostart does not bring the farm back on the next server.

## 9 Traps

- **Half-written files.** Writing is not one step, and a reader can catch half a text. The last line of every text file is `== end`: when it is missing, read again after a second. (A script that gave up while loading writes a short text without it.)
- **Age is not proof of a crash.** During a server change the status was 74 to 95 s old and the farm came back by itself about 25 s later. Another time it was 92 s old because Roblox had died 15 s after its start. So look at three things: age, `boots.txt`, is Roblox running.
- **Times after a restart.** Log lines carry only `HH:MM:SS` in the PC's time, timers of the game are server time. Log, counters and report begin empty at every start: "0 bought" one minute later is no fault. What was before stands in the `_last` files and in the history.
- **A log line that repeats pushes everything else out.** One broken ticker wrote 2,399 lines in 10 minutes, and all 100 kept lines were the same error. `Ctx.log` counts equal lines ("(12 times)"), `Ctx.try` lets a broken job rest, and a file that cannot be written is reported once. Use them, never `print`.
- **"Worked" means: the value changed within 3 s**, not: because of this request. Another income can cause it. Watch something only this request moves (`up upgrades/{1}` instead of cash).
- **The reason of a stop was overwritten** by a job that was still on its way. Set `Farm.halt` together with `Farm.phase`, `99_main` then puts the reason back.
- **Two writers for one file** take turns, and you read a different text each time. `99_main` writes its short status only when `Ctx.statusText` is missing, and the recorder of the autostart file ends when `90_report` starts.
- **Keep the labels.** Monitors and `restart.ps1` read these texts. A nicer Cash line broke the reader of the pace once. New information gets a new line.
- **Cost.** Sizes seen live: status 2 to 2.5 KB, report 4 to 5 KB, state 25 KB with 756 to 834 values. A small file takes about 1 ms (measured while dumping a game). Status every 10 s, report every 60 s and 800 state values every 5 min were never felt. On the bench `90_report` and `93_server` together need 0.7 s of processor time for one hour with 40,000 clicks. Write rarely and whole, never one line per event.
