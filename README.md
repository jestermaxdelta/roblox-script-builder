# Roblox Script Builder

A [Claude Code](https://claude.com/claude-code) skill that writes an autofarm script for a Roblox game. You give it a dump of the game: a folder with the code and objects your client can see. You get one Luau file that plays the game by itself, with a control panel and a status file.

<p align="center"><img src=".github/tour.gif" alt="The panel of a finished script, going through the tabs Home, Farming, Upgrades, Teleports and Visuals" width="838"></p>

<p align="center"><sub>Drawn from the real panel code by the skill's own preview tool. Toy Tycoon is the small made-up game that comes with it.</sub></p>

## Install

In Claude Code, run these one at a time:

```text
/plugin marketplace add jestermaxdelta/roblox-script-builder
/plugin install roblox-script-builder@roblox-script-builder
/reload-plugins
```

`/plugin` now lists `roblox-script-builder` as installed. Or skip the plugin: unpack the [ZIP](https://github.com/jestermaxdelta/roblox-script-builder/archive/refs/heads/main.zip) so that `~/.claude/skills/roblox-script-builder/SKILL.md` exists, and restart Claude Code.

## Get ready

You need Windows, Python 3, [Git for Windows](https://git-scm.com/download/win) and the script executor Potassium. No other executor has been tried.

1. **Install [Rokit](https://github.com/rojo-rbx/rokit#installation).** It fetches the two test tools. Allow them once in a new terminal, or Claude cannot install them:

   ```text
   rokit trust lune-org/lune JohnnyMorganz/luau-lsp
   ```

2. **Dump the game** with [Game Dumper](https://github.com/jestermaxdelta/Roblox-Game-Dumper). The folder appears in `%LOCALAPPDATA%\Potassium\workspace\game dumps`. Other dumps work if they have [one of these layouts](references/dump-analysis.md#2-what-is-in-the-folder).
3. **Optional:** `pip install playwright` lets Claude draw pictures of the panel with your Edge or Chrome.

## Build a script

1. **Tell Claude where the dump is.**

   > Using the dump in `C:\dumps\My Game`, build me a script for this game. Fully AFK, start to finish.

2. **Claude writes the part for your game** from the prices, remotes and resets in the dump. The engine, panel and tests are already there.
3. **It tests the script against a fake server**, without Roblox. The check ends with `ALL GOOD`, and the script is `build/script.luau` in the project folder.
4. **It installs the script into Potassium** and backs up the old version. The farm starts the next time you open the game.

The first version leaves resets such as rebirths off until the rest runs cleanly. Claude asks before it restarts Roblox.

It also works on a script you already have:

> The farm keeps running between two places and earns nothing. Find out why and fix it.

## What the script does

- **Plans.** It always has a next goal, buys what pays back first and resets only when that is worth it.
- **Stays on.** Anti-AFK, rejoin, and a new start after a server change.
- **Reports.** A status file every 10 seconds, a run report, and Discord messages if you type in an address.
- **Extras.** Teleports, fly, free camera, players through walls, radar, low graphics, black screen. All off until you use them.

**Right Ctrl** hides the panel and brings it back. **STOP** stops the farm, also after a server change. Once you have been out of the game for 30 minutes, it starts by itself again.

<p align="center"><img src=".github/devices.png" alt="The Progress tab in a PC window, and the menu at phone size" width="838"></p>

The status file says the same without the game on screen. This is Toy Tycoon after four minutes on the fake server, shortened:

```text
Toy Tycoon autofarm v1.0.0, running for 4m00s
phase: clicking for Rebirth 4
Cash: 24.01K, 1.14K a second
Goal: Rebirth 4: 24.01K of 100M (about 18h22m)
Buying: saving for Value 39, 1s
Anti AFK: 1 of 1 key taps arrived, 4 min on this server
Problems: none
```

Seven themes are under **Script → Interface**:

<p align="center"><img src=".github/themes.png" alt="One panel cut into seven strips: Graphite, Midnight, Volt, Crimson, Ocean, Forest and Amethyst" width="838"></p>

## Measured

How long Claude took for the three [test tasks](evals) in this repo, one run each on one PC, with version 1.1.0:

| Task | Time |
|---|---|
| [First version for a real game](evals/sawmill-first-version/prompt.md), from a dump of over 100 MB | about 17 min |
| [New potions tab](evals/add-potions-tab/prompt.md) in an existing script | about 13 min |
| [Find and fix a farm](evals/hops-between-two-places/prompt.md) that hops between two places | about 3 min |

All three passed their tests offline. None of them has been played in the live game.

## Before you use it

- **Your account is at risk.** Roblox does not allow executors, and automation can break a game's rules.
- **Passing tests do not prove it works live.** Server rules are in no dump, so expect fixes in the first live run. Discord messages and the phone panel have only been tested offline.
- **It never spends Robux or premium currency.** Those calls are blocked, and a test checks that.
- **It does not build** item duplication, free currency, faked purchases or anything that harms other players.

If you see `lune and luau-lsp are missing` or `Failed to find tool`, run `rokit install` in the project folder. If you see `this dump holds no place id`, give Claude the number from the game's address, `roblox.com/games/<number>`.

Edit [your habits](references/user-preferences.md) to change what every script contains and how Claude reports. More: [order of work](SKILL.md), [common mistakes and fixes](references/pitfalls.md), [how a script is built](references/architecture.md).

Not affiliated with Roblox Corporation.
