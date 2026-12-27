<p align="center"><img src=".github/banner.png" alt="Roblox Script Builder: the config of a game on the left, the finished script panel on the right" width="100%"></p>

A [Claude Code](https://claude.com/claude-code) skill that turns the dump of a Roblox game into a script that plays the game by itself. You name the dump folder, Claude reads the prices, remotes and resets out of it, builds the farm on a ready engine and panel, and tests it before you load it.

<p align="center"><img src=".github/tour.gif" alt="The panel moving through its tabs and three of its themes" width="868"></p>

<p align="center"><sub>Every picture here is drawn from the real panel code by the skill's own preview tool. The game in it is the small toy game that comes with the template.</sub></p>

## Install

In Claude Code, run each command separately.

```text
/plugin marketplace add jestermaxdelta/roblox-script-builder
/plugin install roblox-script-builder@roblox-script-builder
/reload-plugins
```

Or clone it as a plain skill and restart Claude Code.

```bash
git clone https://github.com/jestermaxdelta/roblox-script-builder.git ~/.claude/skills/roblox-script-builder
```

## Try it

Name the dump and say what you want.

> Using the dump in `dumps/My Game`, build me a script for this game. Fully AFK, start to finish.

It also works on a script that is already running.

> The farm keeps running between two places and earns nothing. Find out why and fix it.

> The game got potions. Add a tab where I pick which ones it uses.

## How it works

<p align="center"><img src=".github/flow.png" alt="Five steps: read, build, test, simulate, watch" width="100%"></p>

The template already runs. It brings the engine, the panel, the reports, the anti-AFK and the test bench, so the work goes into the game itself: its state, its calls, its goals. A small safe version goes live first, and the rest follows while that one farms.

## What a finished script contains

| | |
|---|---|
| **Planner** | Always has a next goal, buys by payback time, and does a reset only when it is worth it |
| **Panel** | 13 tabs in four groups with search, profiles, 7 themes and 2 styles, on a PC and on a phone |
| **Reports** | A status file, a run report and a milestone history. Discord messages go to an address you type in |
| **Staying on** | Anti-AFK, rejoin, and autostart after a server change. STOP stops everything and stays stopped |
| **Extras** | Players through walls with stats, skeleton and radar, fly, teleports, free camera, picture colours, crosshair, low graphics, black screen. All off by default |

<p align="center"><img src=".github/devices.png" alt="The Progress tab on a PC and the menu on a phone" width="100%"></p>

### The status file explains itself

It says what the farm does, what it does not do and why, and what comes next. This one is from the toy game, a little shortened:

```text
Toy Tycoon autofarm v1.0.0, running for 7m00s
phase: clicking for Rebirth 3
Cash: 6.1M, 1.13K a second
Goal: Rebirth 3: 6.1M of 10M (about 57m37s)
Buying: Value 47 pays back only in 1h16m, the reset comes in 57m35s
Anti AFK: 5 of 5 key taps arrived, 7 min on this server
Problems: none
```

### Seven themes

<p align="center"><img src=".github/themes.png" alt="One panel in Graphite, Midnight, Volt, Crimson, Ocean, Forest and Amethyst" width="100%"></p>

## Measured

Three test tasks, one run each, on one PC:

| Task | Time |
|---|---|
| First version for a real game, from a dump of over 100 MB | about 17 min |
| New potions tab in an existing script | about 13 min |
| Find and fix a farm that hops between two places | about 3 min |

All tests of these three projects passed offline. The three scripts have not been played in the live game. The lessons in the references do come from scripts that ran live.

## What you need

- Claude Code and Python 3
- [Rokit](https://github.com/rojo-rbx/rokit), which installs `lune` and `luau-lsp` for the tests
- Git Bash on Windows, for the check and install scripts
- Playwright with Edge or Chrome, for pictures of the panel
- A script executor on Windows. The install files are written for Potassium
- A client dump of the game with its scripts and remotes. [The layouts it reads](references/dump-analysis.md#2-what-is-in-the-folder)

## What it will not build

- Nothing that spends Robux or premium currency. Such calls are missing from the list of allowed calls, and a test proves that they are refused.
- No item duplication, free currency or faked purchases, and nothing that harms other players.
- No group joins, likes or favourites in your name.

Automation can break the rules of a game. What you run on your account is your decision.

## Look inside

- [SKILL.md](SKILL.md): the order of work, and which reference is read when
- [Pitfalls](references/pitfalls.md): the mistakes that cost the most time, with their fixes
- [Architecture](references/architecture.md) and [the template](assets/template): one file per system
- [Your habits](references/user-preferences.md): what a finished script contains and how Claude reports. Edit it, it is meant to be yours
- [Test tasks](evals): the three tasks from the table above

Independent project, not affiliated with Roblox Corporation.
