# Roblox Script Builder

A [Claude Code](https://claude.com/claude-code) skill that writes an autofarm script for a Roblox game. You give it a dump of the game: a folder with the code and objects your client can see. You get one Luau file that plays the game by itself, with a control panel.

**Your account is at risk.** Roblox does not allow the executors that run such scripts, and automation can break a game's rules.

## Install

In Claude Code, run these one at a time:

```text
/plugin marketplace add jestermaxdelta/roblox-script-builder
/plugin install roblox-script-builder@roblox-script-builder
/reload-plugins
```

`/plugin` now lists `roblox-script-builder` as installed. Or skip the plugin: unpack the [ZIP](https://github.com/jestermaxdelta/roblox-script-builder/archive/refs/heads/main.zip) so that `~/.claude/skills/roblox-script-builder/SKILL.md` exists, and restart Claude Code.

<p align="center"><img src=".github/tour.gif" alt="The panel of a finished script, going through the tabs Home, Farming, Upgrades, Teleports and Visuals" width="838"></p>

<p align="center"><sub>The real panel, drawn by the skill's preview tool. Toy Tycoon is the made-up game that comes with it.</sub></p>

## Get ready

You need Windows, Python 3, [Git for Windows](https://git-scm.com/download/win) and the script executor Potassium. No other executor has been tried.

1. **Install [Rokit](https://github.com/rojo-rbx/rokit#installation).** It fetches the two test tools. Allow them once in a new terminal, or Claude cannot install them:

   ```text
   rokit trust lune-org/lune JohnnyMorganz/luau-lsp
   ```

2. **Dump the game** with [Game Dumper](https://github.com/jestermaxdelta/Roblox-Game-Dumper). The folder appears in `%LOCALAPPDATA%\Potassium\workspace\game dumps`.
3. **Optional:** `pip install playwright` lets Claude draw pictures of the panel with your Edge or Chrome.

## Build a script

1. **Tell Claude where the dump is.**

   > Using the dump in `C:\dumps\My Game`, build me a script for this game. Fully AFK, start to finish.

2. **Claude writes the part for your game** and tests it against a fake server, without Roblox. The check ends with `ALL GOOD`.
3. **Check what it may send.** Open `parts/05_game.luau` in the project and read the list `ALLOW`. The script refuses every other call. Nothing that costs Robux or premium currency belongs there, and Claude writes the list anew for each game.
4. **Claude installs the script into Potassium** and backs up the old version. The farm starts the next time you open the game.
5. **Expect fixes in the first live run.** Server rules are in no dump. Resets such as rebirths stay off until the rest runs cleanly.

It also repairs and extends a script you already have:

> The farm keeps running between two places and earns nothing. Find out why and fix it.

## What the script does

- **Plans:** always has a next goal, buys what pays back first and resets only when that is worth it.
- **Stays on:** anti-AFK, rejoin, and a new start after a server change.
- **Reports:** a status file in Potassium's `workspace` folder, and Discord messages if you type in an address.
- **Extras:** teleports, fly, free camera, players through walls, low graphics. All off until you use them.

**Right Ctrl** hides the panel and brings it back. **STOP** stops the farm, also after a server change. Once you have been out of the game for 30 minutes, it starts by itself again.

<p align="center"><img src=".github/devices.png" alt="The Progress tab in a PC window, and the menu at phone size" width="838"></p>

## Measured

Single runs on one PC with version 1.1.0 of the skill. There are no times for newer versions.

| Task | Time |
|---|---|
| [First version for a real game](evals/sawmill-first-version/prompt.md) | about 17 min |
| [New potions tab](evals/add-potions-tab/prompt.md) in an existing script | about 13 min |
| [Fix a farm](evals/hops-between-two-places/prompt.md) that hops between two places | about 3 min |

All three scripts passed their offline tests, but none has been played in the live game. Discord messages and the phone panel have also only been tested offline.

## More

[Your habits](references/user-preferences.md) sets what every script contains. Edit it to suit you. See also [common mistakes and fixes](references/pitfalls.md), [dumps from other tools](references/dump-analysis.md#2-what-is-in-the-folder) and [how a script is built](references/architecture.md).

Not affiliated with Roblox Corporation.
