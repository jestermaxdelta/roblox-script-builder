# Extras: what the player gets besides the farm

Read this before you add anything to the tabs Teleports, Player or Visuals, or when the user asks for "cool exploits". That word means these extras: flying, teleports, more FPS, odds, alerts. They change only the user's own screen, character and client.
The general ones are ready in `parts/91_player.luau`, `parts/92_visuals.luau` and `parts/93_looks.luau`. Build the game-specific ones last, after the farm runs: they add comfort, not income.

## Contents
1. [What works in any game](#1-what-works-in-any-game)
2. [Hooks for your game](#2-hooks-for-your-game)
3. [Traps](#3-traps)
4. [Finding ideas in a dump](#4-finding-ideas-in-a-dump)
5. [Is it allowed](#5-is-it-allowed)
6. [Does it really do something](#6-does-it-really-do-something)
7. [Worth it, and not worth it](#7-worth-it-and-not-worth-it)
8. [What was seen live](#8-what-was-seen-live)

## 1. What works in any game
All of it is off by default, comes back exactly when it is switched off or unloaded, and sends nothing (except the game's own teleport, if you name it as `far`, part 2).

| extra | how |
|---|---|
| Teleport list, own saved place, Ctrl + click | set `root.CFrame`, in steps of 400 studs at most; the farm takes a break and goes on by itself |
| Faster walking, higher jumps, infinite jump, low gravity | hold `WalkSpeed`, `JumpHeight` (with `UseJumpPower = false`), `Workspace.Gravity`; `ChangeState(Jumping)` on `JumpRequest` |
| Fly | `LinearVelocity` and `AlignOrientation` on the root, `PlatformStand`; W A S D, Space, Q, a fly key, two buttons on a phone |
| Walk through walls, freeze | `CanCollide = false` on `RunService.Stepped`; `root.Anchored` |
| Zoom, field of view, free camera | `CameraMaxZoomDistance`, `FieldOfView`, own camera in `BindToRenderStep` |
| Low graphics, hide effects, full bright | materials, textures, lamps, shadows, post effects, water; particles, trails, beams; Lighting values |
| Players through walls | `93_looks`: name, the numbers of `leaderstats`, distance, health, `Highlight` outline, skeleton, box, line, an arrow for who is off the screen, friends in green |
| Radar, watch a player, go to a player | dots from above, up = where the camera looks; `CameraSubject`; `Ctx.visitPoint(title, feet)` with a break for the farm |
| Picture | `ColorCorrectionEffect`, `BloomEffect`, `DepthOfFieldEffect` at the camera, so the effects of the game stay as they are |
| No fog, no shadows, see-through map | `FogEnd`, `Atmosphere.Density`, `GlobalShadows`; `LocalTransparencyModifier` on every part that belongs to no character |
| Own outline, trail, light, crosshair, hide chat and player list | made again after a respawn; a `Trail` with `MaxLength`, or each teleport draws a line across the map |
| Hide other players | `LocalTransparencyModifier = 1`, name tags and effects off; the characters stay in the Workspace |
| Black screen while AFK, FPS limit | `Set3dRenderingEnabled(false)` below a cover with goal, phase and run time; `setfpscap` if the executor has it |
| Hide game windows, hide pop-ups, mute | `ScreenGui.Enabled`, a stand-in for the drawing function, one silent `SoundGroup` |

## 2. Hooks for your game
```lua
Ctx.PLACES = { -- in 05_game. Every place becomes a button in Teleports and is found by the search of the panel
	{ title = "Spawn", at = Vector3.new(0, 5, 0) },
	{ title = "Rebirth pad", pad = "Rebirth" },                      -- lands beside the pad
	{ title = "Ice zone", card = "Zones", at = function() return iceFloor() end, -- nil while it is not loaded
		lock = function() return not iceOpen() and "It needs 3 rebirths" or nil end,
		far = function(fire) return fire("Teleport", "Ice") end },   -- the game's own teleport, only used when the place is far or not loaded
}
Ctx.POPUPS = { -- without this list there is no switch "Hide pop-ups"
	{ gui = function() return LocalPlayer.PlayerGui.Main.Offers end },
	{ module = function() return require(path.To.RewardClient) end, name = "showReward" },
}
Ctx.place({ title = "Boss", at = bossPosition })                     -- a place found while playing
```
- `Ctx.inRun()` (true in a dungeon or round) blocks trips and the character reset, because a click would throw the run away.
- `Ctx.goal()` gives the text on the black screen; without it the main currency stands there.
- **More switches on the tab Visuals:** `Ctx.Vis` of `92_visuals` hands out its tools. `Vis.features.MyKey = function(undo, alive) ... end` plus `Vis.toggle("World", "MyKey", "Title", "Hint")` is a complete switch: every change registers its way back with `undo`. `Vis.hold` for a property the game writes too, `Vis.rule` for the same change on thousands of parts, `Vis.screen` for an own window, `Vis.wants.key` when it hangs on more than one switch. Name what you make `Vis.own`, then "Hide effects" and "Low graphics" leave it alone. `Vis.noCore = true` leaves out the switches for chat and player list, `Vis.radarCorner` moves the radar.
- `Ctx.goPlace("Zones/Ice zone")`, `Ctx.stayLeft()` and `Ctx.stayEnd(true or false)` serve a hand-made page.

## 3. Traps
Nearly all have a test in `test_player.luau`, `test_visuals.luau` or `test_looks.luau`. Keep the tests when you change the parts.

**Movement**
- **The farm always wins.** Fly, walls and freeze act only while the farm stands still, checked on every physics step. Why: an anchored or floating character fails every trip, and three failed teleports make the farm walk for 5 minutes.
- **A teleport by the player is a break, not a STOP.** Stop the farm, wait until the running job has given up (`Ctx.busy`), move, go on after 60 s. Why: without the wait the old job pulls the player back within a second. Do not save it as a STOP, or the farm stays off after the next server change.
- **Hold values, do not set them once.** The game writes `WalkSpeed`, `FieldOfView` and `ClockTime` too: a boost, a window that zooms from 65 to 70, day and night. Listen to `GetPropertyChangedSignal`, write yours again, and at the end give back the last value the game wanted, not the one from before the switch.
- **Never be worse than the game.** Use `math.max(game, ours)` for speed, jump and zoom, or "Faster walking" slows a player with a boost down.
- **One key, one job.** When the fly key equals the key that hides the panel or starts the farm, one press does both. The panel refuses a key in use, and the fly key gives way with one message, because a pasted settings text can still make two keys equal.
- **Land beside a pad, not on it.** Standing on a reset pad can already reset. The list does this for every `pad = id`.
- **Go back to a saved place at its exact height.** A search for the floor from above finds the roof.
- **A new character comes in pieces.** `CharacterAdded` fires before root and humanoid are there: wait for both, then apply again.
- **Leave scenes alone.** If the game has anchored the character or set the camera to `Scriptable`, do nothing, or you unfreeze a scene and the camera stays stuck.

**Screen**
- **Two switches can hold the same thing.** "Hide effects" and "Hide other players" both switch off an aura. Each remembering the old value gives a wrong end when they go off in another order. Keep a list of owners per property; only the last one gives the value back.
- **Things come and go.** Use `DescendantAdded` and `DescendantRemoving`, not a loop, and restore a part that leaves: games park models in ReplicatedStorage and use them again.
- **Spread thousands of parts over frames** (3000 a frame here), and handle "switched off half way".
- **`TouchGui` must stay** when the game's windows are hidden: it is the thumbstick and jump button of a phone. Also handle windows that are made again after each death (`ResetOnSpawn`).
- **Replace the drawing, never the function that also sends.** In Rarity RNG the end of the aura roll sends the next roll. Without the whole function auto roll would stop, so only the `play` of the animation module is replaced.
- **Mute through a `SoundGroup`, not `Volume`.** Roblox writes the volume of its own steps and falling again and again.
- **The black screen must not wake from the anti AFK.** Ignore F15 and a click at 0, 0. A moved mouse does not wake it either, a click or a key does.
- **The FPS limit may outlive the script.** It is set in the executor, and after a server change the new copy would take our 15 for the player's own value. `FpsKept` in the settings file remembers the old one. (Whether the limit really survives was never checked.)
- **The right to create windows can be lost** after calling a function of the game ("lacking capability Plugin", seen live). Call `setthreadidentity(8)` before creating instances; details in `executor.md`.
- **A part that loads later misses the start.** `92_visuals` switches on what was saved as soon as the character is there. In a running game that is before the next part has registered anything, so a later part applies its own keys at its end.
- **Look for the name before you add to `Ctx`.** A helper called `Ctx.goTo` replaced the walk of the farm without a message; only the tests of other parts showed it.
- **The free camera never survives a restart.** Somebody who comes back to a camera that does not follow thinks the game is broken.

## 4. Finding ideas in a dump
Look for what the client already knows or already does, and show it earlier, from further away or without the animation.

| look for | search in the dump | becomes |
|---|---|---|
| Windows that open from anywhere | `openFrame`, `Frames`, a menu bar, `.Visible = true` | buttons that open the game's own windows, only those its own menu would open now |
| Odds | tables with `chance`, `weight`, `rarity`, `luck` | the real chance with your luck and the average time for one item |
| Stock and restock | `stock`, `merchant`, `restock`, answers of a query the client sends itself | "on sale now" with price and time to new stock, message for rare items |
| Timers | `endsAt`, `os.time`, `GetServerTimeNow`, `cooldown`, attributes on event objects | an event clock: next free reward, event end, boss, all in one list by time |
| Hidden numbers | the module that computes income, luck or damage | a breakdown: which boost comes from where, what the next level adds |
| Next steps | milestone and achievement tables | the next three with progress and the bonus |
| Waiting that only shows something | animation modules, `task.wait` between a server answer and a window, `TweenService` | skip or hide the drawing after the answer has arrived |
| Buttons a player presses again and again | the click handler of a free button | an ordinary farm job with the same request, on the ALLOW list, at the pace the server accepts |
| Settings the game applies in the client | the settings module: does its change listener send anything? | our switch uses the game's own hide or effects setting, if nothing is sent |

Two details from Rarity RNG that cost time: its open function closes an open window, and a window reads its data only while it opens. So close first, wait one frame, then open. And shrink the panel first, it lies on top.

## 5. Is it allowed
Yes, when all four are true:
1. It changes only the own screen, character or client, **or** it sends a request the game's own client would send in exactly this situation: owned, unlocked, paid for in game, cooldown over, character close enough.
2. It costs no Robux and no premium currency, and it fakes nothing: no group, like or favourite checks.
3. Other players neither lose anything nor are disturbed.
4. The request stands on the ALLOW list and a test covers it.

**A check in the client that says no is a no.** If a button is grey, a gate is shut or a feature is sold or unlocked later, the script waits like a player. Example: the teleport to a hidden area in Rarity RNG stays locked in our list until its gate is open, because no normal client could send it before.
Not in this skill, on purpose: sending requests of features that are paid or still locked, trying which cooldowns or distances the server forgets to check, making prompts reach further. That is a search for holes in the server. If asked, say so in one sentence and offer the list in part 4.
If you find such a hole by accident, do not use it and do not write it into the script.

## 6. Does it really do something
- **Read the listener first.** For each value you change, find who reads it. A setting nobody reads in the client does nothing, however good the switch looks.
- **Bench:** take a snapshot of everything the switch may touch, switch on, expect a difference, switch off, expect none. Then all switches on and off in another order, a respawn, and `Farm.stop()` with everything on. This found the overlap of two switches.
- **Live, one at a time:** note the value before, switch on, wait 10 s, read it again. For movement compare the position on the way and 1 s later: a server that disagrees puts the character back. For FPS note the number before and after for 30 s at the same spot.
- **Odds and forecasts:** compare 1000 real results with the shown chance before you call it exact. If a rule is not in the dump, leave the number out. A guess with two decimals looks like a fact.
- **No effect after the test: remove the option.** A dead switch costs trust in all the others.

## 7. Worth it, and not worth it
Worth it (Rarity RNG; judged by several review agents, the user has only used a few of them so far): the game's windows from anywhere, what is on sale now, odds with the time per item, session statistics, event clock, boost breakdown, alerts for rare finds, black screen, low graphics, own sky and sounds.

Dropped after a look at the code, so do not propose them again without a new reason:

| idea | why not |
|---|---|
| An index of all items | the game's own window shows it, one click away |
| Chance of a new record, "all full in X" | the rule is not in the dump, so it would be a guess |
| Trail behind the character, dancing while farming | the farm teleports, which cuts both; others see the dance |
| Title or name tag picker | no bonus, and it needs one more request |
| Camping for one very rare event item | 0.34 % an hour, and all progress stops |
| Saving potions for a weekend event | its start is not in the client; the farm runs slower while it waits |
| Asking before each big reset | nobody is at the PC; "stop at" options do the same |
| Buying without waiting for answers | saves a few seconds per reset, makes refusals hard to read |

## 8. What was seen live
**Seen in the real game (Rarity RNG):** low graphics, hide effects and black screen were switched on and off by the user with no error (the gain in FPS was not measured). Moves by `CFrame` hold up to 438 studs; 2 of 193 were pulled back, both right after a zone teleport. F15 taps arrive.
**Switched on once with no error, effect not confirmed:** fly, faster walking.
**Not verified live, bench only:** everything else in part 1. The open questions:
- does a server accept high walk speed, flying, open walls or an anchored character. A game may put the character back; then remove the option for that game and do not look for a way around it
- is `MoveDirection` still filled while `PlatformStand` is on (the parts read the keys as a fallback)
- do `setfpscap`, `Set3dRenderingEnabled`, `QualityLevel` and the terrain grass do what they should in the executor
- the two buttons for flying on a phone, the free camera, muting, hiding other players and game windows
- the template versions of these parts themselves: rewritten from the Rarity parts, tested only on the bench
