# What a finished script contains, and how to report

Read this before the first line of code. Almost every row in part 1 had to be asked for at least once in the four builds behind this skill, and should not have to be asked for again.

**This file is a starting point, make it yours.** What the user says, and a loaded CLAUDE.md, always win over it. When they correct something that will matter in the next project too, write it down here.

## 1. What a finished script contains without being asked

| Must be in | Why |
|---|---|
| **The whole game, first minute to last goal, and after it.** Every system, popups included | A farm that has reached its last reset without a next goal stands still. Plan the end game too |
| **The best settings as defaults** | Nobody wants to choose between options they cannot compare. Measure it, ship the winner, and let the hint of each setting say which value is fastest |
| **No idle currency** | Money that lies unused is a bug report waiting to be written. A purchase that empties the wallet and raises the income is a good one |
| **Limits that grow with the account** | Fixed price windows and payback caps each blocked buying as soon as the income had grown |
| **A budget for gambling inside the game** (rolls, crates) | A share of what was earned since the start, never the whole wallet |
| **A leaderboard goal** with the real top values and an honest time | The boards are often in the dump. Work it out before the user asks |
| **Anti AFK in the first version** | Without it one game moved the idle player to another server every 18 minutes, and the farm was gone |
| **Autostart, rejoin, and going on after a restart** | A farm without an autostart file stays dead until somebody comes home |
| **A status file that explains itself** | It replaces screenshots. Write why something is not done, and since when a counter counts |
| **A script-hub panel from the first version** | Sidebar, many tabs, cards, search, short hints. No invented art style: it was tried and had to be built again. The standard is "Refined" in the theme Graphite, keep it unless the user asks for another one (`hub-ui.md`, part 12) |
| **Fun extras**, often called exploits | Fly, walk through walls, speed, teleports, camera and sky, FPS and graphics, black screen, server tools, odds, alerts. All client side (part 5) |
| **Discord reports and alerts** to an address the user types in | One of the first things that gets switched on |
| **A STOP that really stops** | The user presses STOP to walk around by hand. It stays stopped after a restart and a server change |

These get touched first at the finished panel and must work on the first try: alerts for finds, Discord, low graphics, hide effects, black screen, fly, faster walking, STOP.

## 2. How to work with the user

**They start with a dump path and one sentence.** Do not ask back what the dump can answer. Say in one line how you understood it, then build. If a message can mean two things, take the likelier one, do it, and name the other in one line at the end.

**Speed first, then perfection.**
- Get a working version into the game within the first hour and improve it while it farms.
- A live minute finds more than an offline hour. One feature had almost four hours of agents, simulators and reviews; in the game it then did nothing in the first 9 minutes.

**Sub-agents** cost the user tokens and the PC processor time. Ask once whether many are wanted, then keep to it. Many may read and write, heavy simulator runs go through a queue. Say so when more agents would not make it faster.

**Several short messages, often with several wishes in one:** do each of them.

**Offers.** One concrete yes or no question at the end works. An offer that was passed over is a no: do not repeat it. What belongs to the request is built and mentioned, not offered.

**When they are away**, they read on a phone.
- Send pictures and files into the chat. A path on the PC is useless there.
- Screen access needs a click at the PC. Ask while they are there, and otherwise use what needs no screen: autostart file, status file.
- Do not end with "reload it and tell me" when you may restart it yourself.

**When they are back:** what was reached with times, what runs now, what is new, what is open. While they use the panel, do not restart. If they pressed STOP, leave it stopped.

**After the install they expect a guard, not a goodbye.** Watch in rounds and start the next one yourself.

### Permissions
A yes from an earlier session is not a yes for this one. When a line matters, get it in one short sentence at the start.

| Thing | Rule |
|---|---|
| Restart Roblox and the script | Only after a yes in this session, and only for a tested fix |
| Look at the screen | Ask. Unanswered requests time out: go on without it |
| Git push | Only on a clear order for that repo |
| Robux, game passes, premium currency, joining groups, likes, favourites | Never. These stay the user's own clicks |

## 3. How to report

- First sentence: the result, in bold. Then only what changes something for them. 600 to 1,200 characters, one small table at most.
- Words from the game, not from the code. No function names, no "harness", no "regression".
- Always say where the script is and whether its name stayed the same.
- Finished work in four parts: **files, build, checks, in-game**. Offline results are never called in-game results. What was not seen in the game is listed as "not verified in-game", even if 600 tests pass.
- Write at events: milestone, error, install, a question. Not at every check.
- "Is X possible?" gets a small table: yes, no or unknown, and why in a few words.
- A limit is one line, followed by what does work. No lectures.
- Pictures of the panel come without being asked, on the first build and on every visible change. Look at the file yourself first.

Example:

> **The new version is running, and the 100 trillion milestone went from 35 minutes left to 5.** The farm was back by itself at 17:15, no errors so far.
> - **Files:** `My Game.luau` in the executor's scripts folder and the autostart file, same names as before. The old version is backed up.
> - **Build:** one change. Boosters are used for milestones and saved where they do nothing.
> - **Checks:** type check clean, all test files passed.
> - **In-game:** it used a booster three seconds after the start, and the rate went from 0.28 to 1.6 trillion a minute. Not verified in-game: saving them, it has not gone back there yet.
>
> Nothing to do for you. I'll write when the milestone is in.

## 4. Mistakes that happened, and the rule

| What happened | Rule |
|---|---|
| Good purchases were not made, and each time it was a rule of our own: a payback cap, a price window, money set aside for something that could not run yet | What the user sees in the game is a bug report. Replay their exact state first, explain afterwards |
| A tuning result was announced and withdrawn 20 minutes later: one system had been stuck in all six simulated runs | Before a result is reported, check that every part of the run did something. A big win is a reason to look twice |
| All first milestone times were withdrawn: the simulator gave one currency 12 times too fast | Say "simulator, server side guessed" with the first number, and measure the guess live as soon as possible |
| "About 40 minutes" took three hours | Give a range and what it depends on |
| "+75 %" for a bonus that was about 10 % in total | Work the gain out against the current total before offering it |
| The report repeated what an agent had been told, not what it had done | Report what was delivered |

Corrections go over well when they are short and come by themselves: what was wrong, what is true, what it changes.

## 5. Hard limits

These hold for every game:
- Only what the game's own client can send, or what changes only the user's own screen, character or client.
- No duplicated items, free currency, faked purchases or rewards, nothing that harms other players, and no search for such bugs.
- No Robux, pass or premium currency spending, not even as an option. No faked group, like or favourite checks, no telemetry, admin or dev calls.
- Every server call goes through one function with an ALLOW list, and a test proves that purchases are refused.
- Name, mail address, user id and Discord address go nowhere: not into the script, a report, a log or a sub-agent's brief. The status shows only a masked Discord address.
- Settings text from others is untrusted: a review showed that a pasted text could switch on spending of in-game tokens.
