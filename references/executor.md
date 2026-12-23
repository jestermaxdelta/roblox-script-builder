# The executor (Potassium on Windows) and the Roblox client seen from it

What our scripts used and what happened. Four scripts ran or were built with it: an RNG game (about 15 hours live), two tycoons (short to medium live runs) and a sawmill simulator (built, never confirmed live). Read this before you write the skeleton, the panel or an autostart.

Contents: 1 the one pattern, 2 functions, 3 files, 4 start, second start, teleport, 5 thread identity, 6 game modules, 7 remotes and packet modules, 8 touch, prompts, buttons, 9 input and anti AFK, 10 where the panel lives, 11 web, clipboard, FPS, 12 crashes and silent ends, 13 decompiler, 14 Studio, bench, live

Marks: **live** = seen working in the real game. **ran live** = the code ran there without an error, but nobody checked the effect. **bench** = only against our stand-ins. **never** = in the code, not run.

Another PC, another executor or an executor update: set `SLUG` in `tools/probe.luau`, let the person execute it once and read `<slug>_probe.txt`. It looks every function up, tries the harmless ones with a timeout, and names the check that hung or crashed. (The probe itself is bench only so far.)

## 1 The one pattern
Every executor function may be missing. The script must load without it and lose only that feature.
```lua
local genv = (getgenv and getgenv()) or _G
local function tool(...) -- one function under any of its names, looked up when it is needed
	for _, name in { ... } do
		local ok, f = pcall(function() return genv[name] end)
		if ok and type(f) == "function" then return f end
	end
	return nil
end
local copy = setclipboard or toclipboard or tool("setclipboard", "toclipboard")
if not (copy and pcall(copy, text)) then say("This executor cannot copy text") end
```
- Test `if writefile then`, never call and hope: one missing name at the top level stops the whole script.
- An option that needs a missing function is not shown (the FPS options are left out without `setfpscap`). A dead switch looks like a bug to the player.
- Wrap the call in `pcall` too. A function can exist and still throw.

## 2 Functions
| function | what it did for us | without it | seen |
|---|---|---|---|
| `getgenv` | table shared by all executions: a second start finds and stops the first copy | `_G` | live |
| `loadstring(readfile(file))(...)` | starts a 1 MB script from the workspace, arguments arrive in `...` | the person executes it by hand | live |
| `writefile`, `readfile`, `isfile` | settings, status, report, recorder | script runs, nothing is saved | live |
| `appendfile` | big dump files in 1 MB pieces | keep the lines, write the whole file | live |
| `makefolder`, `isfolder` | dump folders, snapshots | flat file names | live |
| `setthreadidentity(8)` | gives a thread back the right to touch windows (section 5) | draw that step again later | live |
| `gethui` | parent of the panel | CoreGui, then PlayerGui | live (which of the three took it was not logged) |
| `queue_on_teleport` | brings the script along to the next server | autoexec, or the person | live, 3 of 3 reconnects |
| `VirtualInputManager:SendKeyEvent` | F15 tap for anti AFK | right click by VirtualUser | live, 45 of 45 taps arrived |
| `VirtualUser` `CaptureController`, `ClickButton2` | right click on `LocalPlayer.Idled` | none | ran live (section 9) |
| `fireproximityprompt` | starts a boss (tycoon), picks up a log (sawmill) | the game module's own function | ran live; the boss started, by the prompt or by the fallback |
| `firesignal`, else `getconnections` and `:Fire()` | presses the game's own Skip button | leave the button to the player | live, which of the two was not logged |
| `getgc(true)` | last resort to find a module's table when its path is gone | skip that feature | in a script that ran live, not known whether it was ever reached |
| `request`, `http_request` | public server list, Discord text | `game:HttpGet` for reading, no Discord | bench (section 11) |
| `setclipboard`, `toclipboard` | copy report or settings | write a file | bench |
| `setfpscap`, `getfpscap` | FPS limit | no such option; the old value also stands in `UserSettings():GetService("UserGameSettings").FramerateCap` | bench |
| `RunService:Set3dRenderingEnabled(false)` (Roblox's own) | black screen while AFK | dark frame only | ran live, switched on and off without errors |
| `gethiddenproperty`, `sethiddenproperty` | grass of the terrain off | leave the grass | ran live inside a pcall, effect not checked |
| `decompile`, `getproperties` | the dump | bytecode from `getscriptbytecode`, own property list | live |
| `firetouchinterest` | nothing: planned once, removed. Standing in the part does the job | | never |

Function hooks are not in the list because no script of ours needed one.

## 3 Files
- Folders in `%LOCALAPPDATA%\Potassium`: `workspace` (root of every `writefile` path), `scripts` (the list a person picks from), `autoexec` (runs by itself). A folder link inside `workspace` works, our dumps go through one (live).
- **Plain ASCII in every path.** A game title with an emoji became a garbled folder name, and the client crashed on the first file written into it (live). Filter names with `gsub("[\128-\255]", "")` and the characters Windows forbids. Text inside the file may hold anything.
- **`appendfile` throws when the file does not exist** (live). First piece with `writefile`, the rest with `appendfile`.
- **Every small file costs about 1 ms** (measured in a dump with two files per object). Collect and write once. Status every 10 s, report every 60 s and 800 state values every 5 min were never felt.
- JSON has no endless and no NaN: skip `v ~= v` and `math.huge` before `JSONEncode`, or the whole save is lost inside its pcall.
- Read settings in a `pcall` and start with the defaults when the file is broken. Save only what differs from the default: a file that stored everything kept an old default alive after we had changed it.
- Put the time of writing and "running" or "NOT running" into the first line of the status file. After a crash or a server change the old text stays and looks like a healthy farm (live: the farm was off for 16 minutes behind such a text).
- What survives: files survive everything. `getgenv` survives a second execution on the same server; whether it survives a teleport was never checked, so nothing may depend on it.

## 4 Start, second start, teleport
- Potassium needs admin rights and must be open first; it then attaches by itself when Roblox starts, and `autoexec` runs (live, every restart). Attaching to a client that was already open: not verified.
- `autoexec` runs in **every** game and **before** the game is there. The order in `live/boot_head.luau` is the one that worked: place id check, once per server, queue for the next teleport, `game:IsLoaded()`, wait for `Players.LocalPlayer`, 3 s more, one line into the boots file, then the script. The queue comes before the waiting because the game can move the player while it still loads.
- Keep the autoexec file at one line that loads `<slug>_autostart.luau` from the workspace. An update then replaces one file and takes effect at the next start, and the person switches it off by deleting the small file.
- Queue again on **every** server. The autostart file does that itself each time, and the chain held over three reconnects. autoexec and the queue may both fire, hence "once per server". `<slug>_boots.txt` gets the time and who started it; it is the only proof of what happened at night. Restarts of the client said "autoexec", the game's own reconnects "teleport queue".
- `game.JobId` can still be empty this early (live: a recorder that used it as its "still my turn" mark recorded nothing). Give each loop an own table as the mark: `local mine = {}; genv.ToyRecorder = mine; while genv.ToyRecorder == mine do ... end`.
- From the start of the client to the first status file: about 20 to 75 s. After a reconnect about 25 s.
- **Second execution** on the same server is normal: people press Execute again. First lines of the script: set `alive` and `running` of the old copy to false, then `pcall(old.stop)`. The copy that is still loading must look at `alive` after every long wait, or both farm. `stop` disconnects everything, also listeners in the game's own packet module: 40 restarts left 41 of them (bench).
- **A teleport or reconnect ends the script without any clean-up.** `stop` does not run. Save at the moment something changes, never "on exit", and expect that an FPS limit or a quality level may still be the one you set.
- A STOP by the player must hold on the next server: store its `os.time()` and do not start by itself within 30 minutes.

## 5 Thread identity ("lacking capability Plugin")
The error is `The current thread cannot access 'Instance' (lacking capability Plugin)`. A thread that could draw a moment ago can no longer create, change or destroy parts of a panel in `gethui` or CoreGui. Seen live on two occasions, only in the panel, never in the farm: a page stayed half drawn. We believe that calls into the game's own functions leave the thread with the game's rights. That cause is not proven. Taking the right back with identity 8 before each step is what helped:
```lua
local set = setthreadidentity or tool("setthreadidentity", "setidentity")
local function raise() if set then pcall(set, 8) end end
local function guard(name, fn, ...) -- every drawing step and every callback of the panel
	raise()
	local ok, v = pcall(fn, ...)
	if not ok and string.find(tostring(v), "lacking capability", 1, true) then
		raise()
		ok, v = pcall(fn, ...)
	end
	if ok then return v end
	logOnce(name, v)
end
```
- This guard kept the panel clean for twelve hours, then one step lost the right **twice in a row**, so one retry is not enough. Since then the maker of elements and the setter of properties call `raise()` themselves (`H.guard`, `H.new`, `H.put` in `parts/95_hub.luau`), and a failed page step comes again 0.3 s later, up to 5 times. No repeat was seen, but that version had run only minutes when this was written.
- Call `raise()` also right before `screen:Destroy()` (otherwise a dead panel stays, silently), before `GuiService:ClearError()` and `GetErrorCode()`, and after a call to a method of a game module inside a drawing step.
- An inner `pcall` must throw this error on (`error(w, 0)`), or the guard never hears of it and the page stays half built. Destroy a half-built page before the retry.
- A page that fails every time must wait longer between tries. Building it again every 0.5 s kept each destroyed copy in memory (bench).

## 6 Game modules with require
- `require` on a client module gives the **same live table** the game uses (live in three games): the player's state, packet module, configs, helper functions. Prefer it to reading texts from the screen.
- Fetch with `WaitForChild(name, seconds)`: 30 s for the few modules nothing works without, 10 s for the rest. Only the first group may stop the start. One renamed module or an ended event then costs one section, not the night.
- It fails when the module moved, throws while loading, or returns something else. Test the shape at once (`type(m.padSpot) == "function"`) and name what is missing in the log: this tells you which part of the next dump to read.
- Values can have other types than the code suggests. Live, "chosen order" was a number and "open" was `true`, not tables or times. Test the type before arithmetic.
- `for _, f in t do` on a table with `__call` calls the table. Use `ipairs` or `pairs` for tables of the game.

## 7 Remotes and packet modules
- Plain remotes: `Remote:FireServer(...)` with exactly the arguments of the game's client works (live, 6 of 6 buys).
- When the dump shows a single remote for everything (ByteNet and similar), traffic is packed into buffers. Do not build them. Call the game's module: `Packets[ns].packets[name].send(payload)` (live, every kind we sent was accepted).
- **A payload the module cannot write breaks it for good.** The writer is left half filled, and afterwards not even the player's own clicks are sent (read in the module's code, tested in the bench). So after a failed send never send this kind again, and after two different kinds stop and ask for a rejoin.
- `send` returns nothing. Success is a change in the state, within 0.4 to 0.9 s, for slow things 1.5 to 2.5 s (live). A wait that was too short called good requests failures.
- `listen(fn)` of such a module returns a function that disconnects. Keep it for `stop`.
- The column "connections" of `remotes.txt` counts the client's listeners, and each `    <- <script>` line below a row names the script of one listener: read that script first. `0` = nobody listens, `-` = unknown or no event (RemoteFunction). Prompts and click detectors are counted too (bench, not yet seen in a live dump).
- A dump with "-" in every row comes from an older dumper that asked the remote instead of its signal. It does not mean that nobody listens.

## 8 Touch, prompts, buttons
- **Touch: put the character there** (`root.CFrame`, speeds set to zero) and stay. Pads, circles, stars and presents worked this way (live). Of 193 jumps of up to 438 studs 2 were pulled back.
- `Touched` does not fire again while you stand inside. Step about 14 studs away and back.
- A pad can ignore a character that was teleported onto it: in one tycoon none did, while the request the pad would send was accepted every time (live). Wait 1.5 s for the pad, then send that request from the pad. After 3 dead pads wait only 0.35 s; this saved about 3 s a buy.
- Prompt: check `Enabled`, stand within `MaxActivationDistance`, `pcall(fireproximityprompt, prompt)`, then wait 2 to 3 s for the state to change. No change: call the function the game's own handler calls, then back off 5, 30, 300 s.
- Button of the game: `firesignal(btn.Activated)`; if that throws or is missing, `:Fire()` on every entry of `getconnections(btn.Activated)`. Look for the button only while it is needed: searching all of PlayerGui is slow.

## 9 Input and anti AFK
- Two clocks run: Roblox's own idle limit of 20 minutes (we never let it run out), and a game can have its own. The RNG game moved idle players to a new server after about 18 minutes (live, four times). Search the dump for `InputBegan` together with `TeleportService`.
- One right click on `LocalPlayer.Idled` did **not** satisfy that game: its client wants the fourth press within 30 s. What works live: 5 taps of F15, 1.4 s apart, every 240 s and on `Idled`. First proof: 21 minutes on one server, 45 of 45 taps arrived.
```lua
local input = game:GetService("VirtualInputManager")
input:SendKeyEvent(true, Enum.KeyCode.F15, false, game)
task.wait(0.06)
input:SendKeyEvent(false, Enum.KeyCode.F15, false, game)
```
- **F15 and no other key:** no normal keyboard has it, and no game we saw listens to it. Space or a letter would jump, open windows or type into a chat. The panel must ignore F15 as well: a "press a key" field that was waiting took the tap for the player's choice (bench).
- Only press the key and let the game's client react. Never send the game's own "I am active" packet.
- The right click (`ClickButton2(Vector2.new())`) stays as the fallback. After STOP use it only when `Idled` fires, because the player may be at the mouse.
- Count the taps that come back in `InputBegan` and show "45 of 45 arrived, 21 min on this server" as a status row. This row proved the fix.
- Hold the taps back when one job has not come back for 15 minutes: the reconnect then gives a fresh start. (Not verified live.)
- Focus: the taps arrived for hours with nobody at the PC. Whether the window was in front or minimised was not recorded.

## 10 Where the panel lives
- Try `gethui()`, `CoreGui`, `PlayerGui` in this order, each in a `pcall`, and take the first where `screen.Parent` sticks. `ResetOnSpawn = false`. Before that, destroy a panel of the same name in all three: a run that died leaves its panel behind.
- Reason: games walk through PlayerGui. The sawmill game switches off every ScreenGui it finds there during cutscenes, in one mode on each frame (read in its code). A panel outside is not hit, and does not disturb the game's own windows.
- With `DisplayOrder = 60` the panel lay above the game's own buttons and lists and below Roblox's top bar (live picture).
- Scope: this is about a panel that works. We do not hide the script from a game, and do not search for or work around anti-cheat. If a game kicks or warns because of the script, stop and tell the person.

## 11 Web, clipboard, FPS
- Nothing here was seen working live. A player saved a webhook address in the real panel, but nobody looked whether a message arrived. Say so to the person until it was seen.
- `request({ Url, Method, Headers, Body })` gives `{ StatusCode, Body, Headers }`. Run it in its own thread and give up after 15 s, or one dead address holds the farm. 429 = wait as told, 401, 403 and 404 = stop for good.
- Never log the error text of a failed request: it can hold the webhook address. Addresses come only from the player, stand in an own file and never in the report.
- FPS limit: read the old value first and write "before" and "now" into the settings. If the limit outlives a teleport (not checked: set 15, rejoin, print `getfpscap()`), the next copy would take the farm's 15 for the player's own value.

## 12 Crashes and silent ends
| what | cause | what to do |
|---|---|---|
| client gone at the first file of a dump | emoji in the folder name | ASCII paths (section 3) |
| client gone 15 s after its start, once; two starts in a row ended without log or message | unknown, client was up to date | check 30 s later that the process lives, else start it again; the next start always worked |
| status file old, client open | the game moved the player to a new server, script gone | teleport queue and autoexec |
| no answer for 20 minutes | decompiler busy with empty scripts | section 13 |

No crash was recorded while a farm was running.

## 13 Decompiler
- A real script takes 16 to 28 ms, one **without bytecode about 400 ms** and returns "-- Empty bytecode". Roblox's own `CorePackages` has 2,900 of those: 99 % of a 20 minute dump. The dumper skips it now, dumps of 46,000 to 81,000 instances took 29 to 155 s (live).
- `game.Name` was "Ugc" in all three finished dumps. The real title comes from `MarketplaceService:GetProductInfoAsync(game.PlaceId).Name`.
- Only what the client has is there: no server scripts. Prices and refusals that live on the server must be measured.
- To load dumped modules in the bench: remove type notes such as `: function` and `: userdata`, and repair `error(...); v3 = nil;`, which was `v3 = find(x) or error(...)`. `-- upvalues` comments are noise.

## 14 Studio, bench, live
| | Studio | bench (Lune) | live |
|---|---|---|---|
| used for | nothing so far; executor functions do not exist there | every test and the simulator | the only proof |
| time | | fake clock, hours in seconds | answers after 0.5 s, reconnects |
| rights | | never lost unless the test world takes them away | lost at times (section 5) |
| windows | | `gethui` is PlayerGui, no text widths, no scrolling | real |
| movement | | sticks at once, "walking" is a jump | 1 % pulled back, death, respawn |
| server | | does what we believe it does | refuses, is late, changes with updates |

Green tests mean "ready to try". Write "not verified live" until the status file of the real game shows it, and write down which path worked: we still do not know whether the prompt or its fallback started the boss.
