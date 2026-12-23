# Pitfalls: every real bug and wrong decision so far

From four games: Rarity RNG (ran live for days, most entries), Realty Empire (live), Become The CEO Tycoon (live), Run a Giant Sawmill (built from the dump, never run live). Times and rates are measured unless marked
"sim" (simulator only) or "not verified live".
Each entry: symptom, cause, **Rule**, **Test** (how a test catches it). `Ctx.*` names are those of `assets/template/`.

## Contents
1. [Read these ten before writing code](#read-these-ten-before-writing-code)
2. [Economy and decisions](#economy-and-decisions)
3. [Resets and order of actions](#resets-and-order-of-actions)
4. [Movement and touching pads](#movement-and-touching-pads)
5. [Remotes and packets](#remotes-and-packets)
6. [Reading state](#reading-state)
7. [Executor traps](#executor-traps)
8. [Panel, settings and autostart](#panel-settings-and-autostart)
9. [Restarts and servers](#restarts-and-servers)
10. [Tests and simulator that lied](#tests-and-simulator-that-lied)
11. [Tooling on Windows](#tooling-on-windows)

## Read these ten before writing code

**1. The farm was gone after 18 minutes.** The game moves a player without real input to a new server (02:14:33 to 02:32:33), and the script does not come along. Cost: 16 minutes offline, and it would have repeated all
night.
Cause: the game has its own idle counter, much shorter than the 20 minutes of Roblox.
**Rule:** before the first long run, install all three: a boot file in autoexec, the same file queued for the next teleport, and anti AFK by a key nothing listens to (F15 every 240 s). Look up the game's own idle
counter in the dump and what resets it. After that one server held for hours.
**Test:** advance the fake clock by one hour without input and expect the key taps; load the script twice with a new server in between and expect one running farm.

**2. The upgrade everybody waited for was never bought.** After a corruption reset the script had 10 s in which the new currency could be spent, but four other purchases came first and took 15 s. The money sat there
twice (9.23K at 09:31 and 09:47). Cost: a cycle took 16 minutes instead of 4, for about an hour.
**Rule:** a "buy now" window ends when the purchase is made or impossible, not after a guessed time. If a limit is needed, make it several times the slowest chain that can come before it (90 s here). Better: buy the
thing that caused the reset first.
**Test:** let the fake server delay every step before the purchase by 5 s and expect the purchase. The simulator showed no difference between old and new, because its steps took no time.

**3. The character hopped between places every 3 to 10 seconds.** The pack price is charged for every item of a bulk, so with too little cash the server opens a part of it. The planner saw "affordable", went there, was
poor after one opening, left, and came back. Cost: roughly 40 minutes at 2.4 openings a second instead of 18.
**Rule:** find out by one live purchase whether a price is per item or per bulk. Give every place two limits. Enter with money for 60 s, or with the price of everything that is still missing there, whichever is less. Leave only below 2 s, or when nothing was paid for some seconds.
- A place that pays only after an unbroken stay (a load bar, a timer that starts again) gets at least one full payout, and is left right after one.
- Once the hopping is gone, a refused teleport or a respawn is no longer repaired by the next hop. Check the real position of the character every few seconds instead of remembering "I am there", and go back after 30 s.
**Test:** run the planner for 120 s with money near the limit and count the changes of place. The old version made 229.

**4. No goal left, so the farm stood still.** After the last milestone nothing asked for three of the packs, and the total stood at 372.6B from 12:30 to 14:10. With a rule for missing items it reached 78T in 2.5 hours.
Same class, caught in review: on a finished account "want == nil" was read as "every reset is fine", 25 resets in 15 minutes took it from Tier 13 to Tier 0.
**Rule:** write down what the farm does when the list of goals is empty, before writing the list. Nil means "nothing to do here", never "allowed". Always keep a last goal that has no end (collection, total, best rate).
**Test:** a state with everything done: no reset in 15 minutes, the character still earns, the status names a goal.

**5. A bonus was guarded that nobody could lose.** The Chi multiplier was believed to be lost on leaving its circle, so stays of up to 9000 s blocked resets, trips and rewards. Live it was kept through leaving,
teleport and reconnect. Cost: about 10 minutes per eclipse, a x1000 reset blocked for 9 minutes, 28 minutes without any trip. With the right rule cash after 2 h was 7.0e379 instead of 8.2e356 (sim).
**Rule:** a rule of the game that you did not measure is a guess. Before protecting or avoiding anything, record the value once a second for some minutes while doing it, and write the result into `LIVE_FACTS.md`.
**Test:** none offline can find it. Make the measurement the first live task and mark open guesses in the code with "not measured".

**6. Only the slowest requirement got attention.** The planner served spores and ignored a 30 s stand worth more than 20 decades of cash; it came 65 minutes late (1.04e350 to 4.8e371 within 5 minutes). In another run
two goals that share one pad had their weights added, which kept the character on the wrong pad for 1 to 7 hours (sim); the right pad needed 7 minutes.
**Rule:** besides the bottleneck, always ask: is there a short action (under a minute) that multiplies anything we still need by 10 or more? Do it at once. One place gets the weight of its best goal, not the sum.
**Test:** a state with one slow need and one cheap big jump: the jump must start within 30 s.

**7. One kind of purchase ate the whole budget.** Realty Empire: upkeep ran first and took all 20 actions of a tick, so 9 minutes passed with 0 rebuilds while cash rose to $220B. After the fix 7,400 fit-outs for $120
each stood in the queue ahead of the rebuilds. Then "upgrades first" kept back $764M for 1,089 upgrades, although 20 run per tick.
**Rule:** every kind of action gets its own share of the budget, the best paying is served first, and money is reserved only for what can run in this tick.
**Test:** a state with 5,000 cheap jobs and one big one: the big one must be done within a few ticks.

**8. The limits left nothing that qualified.** Money piled up while the plan said "nothing to do": a purchase floor above the spendable cash, a payback limit of 4 h that refused everything (x1.15 instead of x2.64 in 6
h, sim), a minimum size that turned down 157 of 161 listings while $1.57B lay idle.
**Rule:** idle money is the alarm. Every filter counts what it refused, the status shows the counts by reason, and when more than a few minutes of income lie idle the limits are loosened step by step.
**Test:** for poor, middle and rich states: either something is bought within a minute or the status names the reserve it is saved for.

**9. The script went live too late.** Rarity RNG had 1,733 green checks after 50 minutes and ran in the game for the first time after 3 h 55. In its first 18 live minutes it showed what no test, simulator or reviewer had
said: idle players are moved to another server, pads repeat by themselves, prices count per item. CEO was live after 50 minutes and fixed its first fault 2 minutes later.
**Rule:** income, free rewards and cheap upgrades go live within the hour with every reset off; the rest is built while that version runs.
**Test:** none offline. Note the time of the first live run in `NOTES.md`; more than an hour needs a reason.

**10. The script did not wait for the answer.** Live answers take 0.4 to 0.9 s for simple packets, 1.5 to 2.5 s for some machines, more under lag. The script noted "did not react", took breaks and made trips again. In
the bench the answer came after 1/60 s, so ten waits could be cut to almost nothing without one failing test.
**Rule:** wait for the state to change, up to at least 3 s for simple and 6 s for slow actions, and accept a late answer: remember the request and credit it when the level arrives. Write down the slowest answer seen
live.
**Test:** the fake server answers 0.7 s late in every test file, and 2.3 s and 3.5 s late in one. Cut each wait once and make sure a test fails.

## Economy and decisions
- **The last step before a milestone starved.** The rule "go where money is rich" left the right pack after 2 minutes for a milestone 4 hours away. **Rule:** compare real times to the goal, with the slow pace on the
  poor place counted in. **Test:** "one item missing, milestone hours away" must stay with the item.
- **A bulk potion was kept back where it helped and burnt where it did not.** 35m31s without it, 5m11s with it. The goal did not say what it counts. **Rule:** each goal names its unit ("items" or "openings"), and
  boosts, places and potions are chosen by that unit. "More than 500" means 501. **Test:** one state per unit, expect the potion in one and not in the other.
- **Goal money was spent shortly before the goal.** 62K of a currency were in hand, 50K were needed, an upgrade took it down to 16K. In another run holding it saved 43 minutes (2:21 instead of 3:04, sim). **Rule:**
  `Ctx.reserve` for the next goal, and every buyer asks `Ctx.canSpend`, without exception. Two purchase rules that skipped the question were found in review. **Test:** grep all purchase calls, and run each buyer with
  cash just above the reserve.
- **An upgrade was bought seconds before the reset that wiped it.** Cost 3 to 4 minutes of saving. **Rule:** near a reset buy only what pays back before it. **Test:** reset due in 60 s, upgrade with 5 minutes payback:
  no purchase.
- **The first purchase never happened because the test for it was too strict.** A new pack was only allowed with money for 5 s of opening (137,000), while a single opening for 10,000 would have made the income 7 to 9
  times bigger. **Rule:** a first purchase that raises income is judged by price, not by how long it can go on. **Test:** money for exactly one.
- **A permanent upgrade tree was bought in list order.** 7M gems went into a comfort node before the node worth x160M cash. **Rule:** order permanent purchases by gain per hour of saving for the current stage, with a
  level limit on each list entry, and print the order with times before running it. **Test:** the strong node is full before the weak one starts.
- **Something was bought that the script never uses.** An "auto" feature for 1000 coins, twice. **Rule:** a skip list for conveniences the script replaces. A boost with factor 1 is worth nothing, whatever its name
  says. **Test:** the item stays at level 0.
- **Cheapest first bought a machine nobody could feed.** Sawmill: the 500K machine came before the 650K belt that feeds it, which doubled a cycle (sim), and a second floor was bought that the hauling job never served.
  **Rule:** list what each purchase needs to pay (feeder, worker, open zone) and buy the set in that order. **Test:** nothing is bought whose input is missing.
- **Resets came too early.** The first one gave 5.72 points where a few more minutes gave 270. **Rule:** reset when the gain per minute of the whole cycle (climb included) is best, with a minimum gain for the first
  one. **Test:** simulate the cycle for several thresholds.
- **Side trips ate the time.** A dungeon took 98% of the first 15 minutes after a big reset, an event 20% for almost nothing, and one trip left 23 s before the goal. **Rule:** every side activity has a time share,
  starts without credit, and waits while a goal is less than 60 s away or a climb is running. **Test:** sum the seconds per activity over 15 minutes.
- **Consumables were gone when needed.** Dice rolled away early cost 2:41 h in one stage (4:04 instead of 1:23, sim). A 75,000 gem potion was crafted long before its use. **Rule:** before using or crafting, look at
  what the next two goals need. Using the same item twice may add time instead of strength: measure it once.
- **A fresh account got stuck where the old account was fast.** It left the only cash place before the auto feature existed, and in one case stood 1544 studs from the board it needed. **Rule:** test the first 30
  minutes from zero on at least 8 seeds. The rich account hides every early bug.
- **A bonus was counted twice.** The game's boost value already held the bonus, the script multiplied again and was off by up to 150 times. **Rule:** learn from the live state whether a shown value is before or after
  the bonus. **Test:** computed rate against recorded rate.
- **The time to the goal was nonsense and steered decisions.** "403 hours" right after a reset (real: 31 minutes), "1m04s" with 26 minutes to go; a goal was skipped because it would "come by itself". **Rule:** a jump
  of more than 3 decades in 20 s restarts the measurement, time away from the place does not count, and until then the text is "time not known yet". No decision may use an unknown time. **Test:** a cash curve with a
  reset inside.
- **The shown payback left out running costs.** Realty Empire's own "pays back" ignores the property tax, about a third of the rent. A listed rent assumes every unit is full. **Rule:** compute from the money that
  really arrives, and use a median over a long window: a burst showed 253 tenant applications a minute where 38 were real.
- **The script undid its own work.** It bought out leases it had signed minutes before ($617M), swapped buildings for trivial gains, planned an upgrade again that was already building, and tore down 80 lots while new
  builds failed (6 left). **Rule:** mark what is in progress and never touch it, set a minimum gain for a replacement, and stop all removals when the last builds failed. **Test:** the fake server refuses every build:
  nothing more is torn down.
- **The wrong model of what is scarce.** "Lots are the limit" (436) was the base of a whole plan; one live snapshot showed 793 buildings sharing lots, and the work was thrown away. **Rule:** take a live snapshot of the
  player's own state before designing the planner.

## Resets and order of actions
- **The server refused a reset although the client showed enough cash.** First explained as "refused for 8 s after a purchase"; that pause would have cost 25 s per climb. Real cause (inferred, the server does not say
  it): an auto feature had just set the cash to 0 on the server while the client still showed the old amount. **Rule:** no fixed pause, retry as soon as the money is back, and switch off auto features that wipe money
  during a climb. With this and the next two entries a climb went from 207 to 126 s (bench). **Test:** a server that keeps its own cash value and refuses by it.
- **The money was gone on arrival.** Another reset wiped it on the way to the pad, three trips were lost. **Rule:** stay at the pad for 8 to 9 s, wait for the money and send again. **Test:** set cash to 0 while the
  character is on its way.
- **A fixed pause after each reset added up.** 1.5 s after each of 33 tiers cost 30 to 35 s per climb. **Rule:** go on when the wipe is seen in the state (0.3 s), and keep the fixed pause only as the upper limit.
  **Test:** count the seconds of a full climb.
- **Two resets fell on each other.** One was sent right after another and wiped the fresh money (2 times in 8 h, sim). A reset pad also repeats several times a second while the character stands on it. **Rule:** one
  owner for all resets, and leave the pad once the reset is seen. **Test:** both resets due at once: exactly one is sent.
- **STOP did not stop what was on its way.** 13 of 40 stops still sent a reset 0.08 to 0.38 s later, 19 of 60 still moved the character. **Rule:** the first line of the one send function and of every movement step asks
  `Farm.running`. **Test:** press STOP at 60 random moments, expect 0 sends and 0 moves afterwards.
- **A multi-step action stopped after its first step.** Filling a tank ended after one step with 84% unspent, because the reason for going was already gone. **Rule:** a job that has started keeps a flag until it is
  finished or impossible. **Test:** count the steps of one visit.

## Movement and touching pads
- **"Not on the pad" while standing on it.** Pads are turned boxes, the script measured a circle. The longest bonus stay was 39 s instead of 2359 s. **Rule:** test the point in the pad's own space
  (`CFrame:PointToObjectSpace`) against half its size, as in `Ctx.onPad`. **Test:** corners of a pad turned by 30 degrees, inside and outside.
- **One lag spike switched teleporting off for good.** Three misses in a row set the mode to Walk and saved it, while the game had only held the character for 2.7 to 5.8 s. **Rule:** a fallback needs misses spread over
  20 s, lasts 5 minutes and is never saved. Stepping off a pad on purpose is no miss. **Test:** hold the character for 6 s: the mode stays.
- **The teleport was undone later and nobody noticed.** **Rule:** look again about 1 s after the jump. Live 2 of 193 were pulled back, both right after a teleport by the game itself; up to 438 studs held. **Test:** a
  server that moves the character back after 0.3 s.
- **A place was visited over and over for nothing.** The event houses were not loaded or refused, and the job came back every 5 s (36 round trips in 5 minutes). **Rule:** every trip that brought nothing doubles its
  pause, up to 10 minutes. **Test:** refuse everything for 5 minutes, count the trips (4 after the fix).
- **313 teleports in the first hour.** Each purchase was its own trip. **Rule:** collect what can be done at a place and do it in one visit; from a teleport on, allow the game's cooldown (1.5 s here) and wait for the
  next slot instead of failing. **Test:** three purchases due at one board: one trip.
- **The wait for a pad's own purchase was wasted.** In the CEO game standing on the pad never bought anything, so each purchase waited 3.5 s before the direct request: about 15 minutes over the 322 purchases of a run
  (estimate). **Rule:** after three failures of the first way go straight to the second (0.35 s). **Test:** a server that ignores touching: time per purchase falls after the third.
- **`FindFirstChild` found the wrong thing.** Four circles had the same name and differed by an attribute, a board carried the name of another one, locked pads were parked in a storage folder. **Rule:** find objects by
  the attribute or id the game's own code uses, and check that they are in Workspace. **Test:** a world with two objects of the same name.
- **Two parts of the script fought for the character.** The farm pulled the player out of a dungeon run started by hand. Two rules with thresholds of 120 and 150 s sent the character to and fro. **Rule:** one
  planner owns the character, and thresholds that belong together are one constant. **Test:** the player starts an activity with the auto option off: no movement.

## Remotes and packets
- **After one bad payload nothing could be sent any more.** The game's packet library broke on a value it could not encode, for the player's own clicks too. **Rule:** check the payload types before sending, never
  repeat a kind that threw, and after two different kinds failed in a row stop and say "rejoin". **Test:** a packet stub that throws once and then stays broken.
- **A normal looking purchase could cost premium currency.** The gate checked the fields of the packet, not the price, and one buying rule went around the gate. An update can change a price at any time. **Rule:**
  `Ctx.canSpend` refuses every path of a premium currency, and the ALLOW list holds only what is used. **Test:** give each item a premium price in turn and expect no send.
- **An option of a remote could not be proven free.** The dump did not show which value of a "with Robux" flag is the free one. **Rule:** do not send it. Ask the player for one click in the panel and go on when the
  state shows it. **Test:** the remote is refused by `Ctx.fire`.
- **A toggle flipped to and fro.** Under heavy lag the answer came after 11 to 16 s, and the script sent the toggle again: 100 sends in 20 minutes. **Rule:** after a toggle wait long, then double the pause, and prefer
  remotes that set a value. **Test:** answers 15 s late: at most a few sends.
- **A second potion was drunk because the answer was late.** For things that are used up a retry costs an item, while the game often just extends or swallows it. **Rule:** never send a second one while the first runs or
  its answer is open, and rest 30, 120, 600 s instead of 5, 30, 300. **Test:** answers 5 s late: one item gone, not two.
- **A number in the packet meant something else.** The "amount" of an item use was an index (1, 2, 3 for x1, x5, x25). **Rule:** copy the call from the game's own client code, with the types, never from the name.
  **Test:** the fake server checks type and range like the real one.
- **A wrong state type crashed the job every 0.5 s.** `open` was a boolean, not a time, and `pick` a number, not a table. **Rule:** check the type of every field in a live state file before using it, and remember
  yourself what you opened. **Test:** run each job on a recorded state.
- **Another action's refusal ended the wait.** The game has one "refused" popup for everything, and the popup of a gift claim ended the wait for a rebirth (Sawmill, found in review). **Rule:** judge an action by its
  own state value, never by a shared message. **Test:** a foreign refusal in the middle of the wait.
- **Claims were repeated for ever.** Codes would have been tried again every 60 s, free rewards without end. **Rule:** a code that got any answer is never sent again; a refused claim backs off up to 10 minutes.
  **Test:** 30 minutes of refusals, count the sends.
- **A secret went to the game server.** A webhook address typed into the field for codes was sent, logged and saved in two files (found in review). **Rule:** check the shape of every text before sending, and mask
  secrets in log, status and report. **Test:** type an address there: no send, no trace in any file.

## Reading state
- **A leftover value blocked whole sections.** After a reconnect the state still said "in a dungeon", and the farm did nothing for 21 minutes (sim). A "reset is running" flag stuck in the same way. **Rule:** a flag
  that blocks work needs an end time, or is ignored after 60 s. **Test:** start with each such flag set.
- **Big numbers compared as text.** Amounts above 1e308 come as strings or tables. **Rule:** only `Ctx.lg` and `Ctx.gte`, never `<` on a raw value, and never the text "false" as a truth value. **Test:** state values
  such as "1.5e404" in every comparison.
- **One glance became a fact until the restart.** A cash reset during a purchase taught the script a wrong price rule. **Rule:** a learned rule needs two confirmations, not across a reset, and expires after 10 minutes.
  **Test:** put a reset into the measurement.
- **After a restart the savings were spent.** Without a measured income the reserve was nil, and 1.6e9 of 2.0e9 were gone within 10 s (sim). **Rule:** with no measurement yet, use the rate from the live boosts or do
  not spend. **Test:** a fresh script with savings just below the goal.
- **A measured rate was stale when a potion ended.** **Rule:** store the measured share of the theoretical rate and multiply it with the live boost. **Test:** let a boost end inside the measurement.
- **Reading was slow.** `GetDescendants` over 2,865 instances four times a frame; reading only the needed children was about 100 times faster. **Rule:** look an instance up once, listen for changes, measure every
  ticker in the bench. **Test:** a limit of milliseconds per step.
- **JSON surprises.** An empty table becomes `[]`, number keys are refused, infinity cannot be written. **Rule:** text keys, and drop NaN and infinity before encoding. **Test:** write and read back a state that holds
  all of these.

## Executor traps
- **"lacking capability Plugin" while drawing the panel.** Live twice, and pages stayed half drawn. After a call into the game's own functions the thread has lost its rights. **Rule:** take them back with
  `setthreadidentity` before each step that creates or changes instances, and try a failed step again 0.3 s later (up to 5 times). Destroying the panel needs it too. **Test:** a bench that takes the right away after
  each game call.
- **Files.** `appendfile` failed on a missing file, so `writefile` first. An emoji in a folder name crashed the game: ASCII names only. Every small file costs about 1 ms: write one big file instead of hundreds.
- **`game.JobId` was empty at the start.** The state recorder compared it, stopped, and two hours of data were missing. **Rule:** a table of your own as the token for "am I still the newest copy". **Test:** start with
  an empty JobId.
- **The FPS limit survived the change of server.** The new copy took the farm's own limit for the player's. **Rule:** whatever outlives the script is saved with its old value before it is changed. **Test:** stop and
  start with the limit on, then switch it off.
- **Luau allows 200 locals in one function.** One file built from many parts reaches it. **Rule:** each part in its own function, shared things in `Ctx`. **Test:** compile the assembled file, not the parts.

## Panel, settings and autostart
- **A switched-off option came back on.** `saved or default` turns a saved `false` into the default. **Rule:** compare with nil. **Test:** save and load every option with its other value.
- **A better default never reached the player.** All values were saved, so the old default (20) stayed after it was changed to 5. **Rule:** save only what differs from the default, with a settings version. A section
  that failed to start must not lose its saved values. **Test:** load a file of the last version.
- **STOP did not last.** The next reconnect started the farm again. **Rule:** save the time of STOP, and do not start by yourself while it is fresh. **Test:** STOP, new server, expect no start.
- **An old status looked like a running farm.** **Rule:** the status file has its own loop, carries the time of writing, and says "NOT running" with the reason. **Test:** stop the farm by an error, read the file.
- **A pasted settings text did harm.** It could switch on trading and hide its own message, set the panel key to the anti AFK key, and 20,000 braces froze the game for 10 s because of the pattern `{.*}` (review).
  **Rule:** a list of allowed keys, a size limit, plain `string.find`, a second click for risky options. **Test:** hostile texts.
- **A page that could not be drawn was built twice a second for ever.** About 70 MB a minute. **Rule:** try again after 5 s, 30 s, 5 minutes, and destroy what was half built. **Test:** a page that always throws, watch
  the instance count.
- **Refusals got a green tick, warnings hid in "Other", raw internal names were shown.** **Rule:** a button returns text and kind, problems stand at the top, every name goes through one label table. **Test:** press
  each button while stopped.

## Restarts and servers
- **Two farms ran at once.** The second start came while the first was still loading and had no stop function yet. **Rule:** the stop function is the first thing the skeleton creates, and the newer copy wins. **Test:**
  start twice within the loading time.
- **One renamed module stopped the whole script.** 0 of 19 sections started. **Rule:** each section starts inside `pcall`; a missing module switches off its section and shows a line in the panel. **Test:** remove each
  module in turn.
- **Two jobs with one name shared an error pause.** 8 runs instead of 5,998 in 600 s. The same bug wrote 2,399 log lines in 10 minutes. **Rule:** own names, pauses of 5 s, 30 s, 5 minutes, the same error logged once in
  10 minutes. **Test:** a job that always throws beside a healthy one.
- **A hanging job and anti AFK together are stuck for good.** **Rule:** no key taps when no job round came back for 15 minutes, so the game's own move to a new server brings a fresh start. **Test:** a job that never
  returns.
- **Rejoining after every kick.** **Rule:** rejoin after a lost connection only. Stay out after a kick by moderation or by Roblox's own client check (code 268), and stop after a repeated kick by the game (267).
  **Test:** each error code once.
- **Roblox died silently after a start.** Two dead starts cost about 10 minutes. **Rule:** look for the process after 30 s and for a fresh status file after 2 minutes. Install during play, restart right after a
  milestone, never while the player uses the panel.
- **The history was gone after a restart.** **Rule:** append milestones with the clock time to a file of their own. **Test:** start twice, both sessions are in it.

## Tests and simulator that lied
The full lists with their fixes are in `testing.md` section 5 and `simulator.md` section 8. The three that cost the most:
- **The simulator gave the opposite answer.** A timer 12 times too fast, missing multipliers (runes 150 times too slow, cash 1/47), a recorded state loaded into the wrong shape, a wrong start clock that blocked the
lab: six runs said a setting was better by 18 decades, and it was clearly worse. A night of tuning was void.
**Rule:** before any tuning, load a recorded live state and compare every rate and boost with the live value to 4 digits. After each run check that every subsystem did something (a run with 0 finished researches is
broken). Compare at least 3 seeds, they differed by up to 30 minutes.
**Test:** one calibration test per recorded state, run before each tuning session.
- **Green because the test ended early.** No line "N passed, 0 failed", or fewer checks than last time, is a failure.
- **The new test also passed on the old build.** Prove each new test by seeing it fail on a copy of the old version in its own folder.

## Tooling on Windows
- **A stopped simulator run went on and overwrote the next one's results.** Stopping a background task ends the shell, not the `lune` processes it started. The log said one thing, the saved state another, and the new
  version looked broken. **Rule:** list the `lune` processes with their start time (`Get-CimInstance Win32_Process`), end only your own old ones, and give every run its own output name.
- **Backslashes vanish in Git Bash heredocs.** A double one can arrive as a single one. **Rule:** no backslashes in heredoc code: `chr(92)`, `chr(10)`, `string.char(10)`, or write the file with the Write tool.
- **Paths and text.** Inside code use `C:/...`, not `/c/...` or `/tmp`. Set `PYTHONIOENCODING=utf-8`, else printing one special character ends the script. Keep project paths short ("File name too long").
- **Lune.** "Failed to find tool" outside the folder with `rokit.toml`. There is no `io` library. `fs.readFile` yields, so read files before a fake scheduler starts. Decompiled files need small repairs before they load
  (type notes, broken lines).
- **A background job waited for itself.** `until ! ps | grep test_x` finds its own command line. Cost 10 minutes. **Rule:** wait for the process id or for a result file, with a time limit.
- **`nice` made runs stand still.** It set the lowest priority, and a run got 1 to 2 s of CPU in 5 to 10 minutes. **Rule:** a queue with a few slots, normal priority.
- **Patches hit the wrong place or nothing.** **Rule:** a patch script checks that each old text exists exactly once, else it writes nothing. A script that deletes or copies refuses an empty folder argument. After an
  install compare the bytes of both files.
- **A search cut by `head` led to "the script has no such code".** **Rule:** count the matches before stating that something is missing.
