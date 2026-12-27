# Seeing the panel: pictures without Roblox

`ui_preview/` draws the panel of the assembled script to PNG files, with no game running. It is how you see your own work, and how a user gets a picture on the phone. Rule: no change to the panel counts as done before you have opened the pictures. Why: the first pictures of one panel showed a cut-off label, a progress bar that looked full too early, unused space and two raw internal names. The tests had not found any of them.

## Make the pictures
From the project folder:

```
python ui_preview/render.py --sheet                        everything, about 40 s
python ui_preview/render.py --sizes=375x812 --tabs=Home    one page on one screen, a few seconds
python ui_preview/render.py --draw problem small           draw the last export again, only these names
```

One command assembles the parts, plays the scene on the test bench, draws every tab, checks each picture and prints what it found. Exit code 1 means a problem or a NOTE (a section that did not load, an option that no page draws).

- Pictures: `ui_preview/out/pictures/<width>x<height>_<tab>.png`, `_end` is the same page scrolled to its end. `_sheet1.png` and so on hold nine pictures each.
- Drawn by itself: every tab at 1280x720 and 375x812; Home, Progress, Farming and Profiles also at 1920x1080, 2560x1440, 965x1000, 560x480 and 812x375; an open list, the search, the phone menu, the small bar with messages, every theme, the other UI styles (`style_Classic`), the problem line, the stopped farm.
- The pictures show Refined in Graphite, the standard. A tab with parts gives one picture for each part: `1280x720_Visuals.png` is the first, `1280x720_Visuals_World.png` another one.
- Other options: `--style=Classic`, `--themes=Ocean`, `--extra=0`, `--seconds=60`, `--script=build/script.luau`, `--to=<folder>`. An unknown option is refused.
- Every run deletes the old pictures first. Why: an old report file was once read as the result of a new run; a picture can fool you in the same way.
- Needs `lune`, `pip install playwright`, and Edge or Chrome (Firefox alone is not enough). With an installed Roblox player it uses the game's own font files. Without one it says so, and then widths are only a guess.

## Set the scene for your game
Edit `ui_preview/scene.luau`: start values by the paths of `Ctx.val`, seconds of play, lines of the history file, saved profiles, three messages. Why: a panel full of zeros hides the long numbers, half-full bars and long names that break a layout. The flat content of a real `<slug>_state.json` fits into `set`, so the pictures show the user's own progress.

Take the middle of the game, and once the end of it: 1e300 amounts, the longest zone name, everything done.

`GAME.hud` in `00_skeleton.luau` (or set in `05_game.luau`) lists what the game itself keeps on the screen. The preview draws these as grey outlines, so you see what the panel covers.

## Judge them
The printed checks find: cut text, text taller than its box, overlapping texts, letters under 11 px, contrast under 4.5, buttons under 30 px (34 on a phone), text off the screen. "0 problems" is only half of the job: raw internal names were found by eye in pictures that had passed every check. Open the sheets with the Read tool, then at least these in full size: Home at 1280x720 and 375x812, the longest settings tab, the phone menu, the problem line, the themes Midnight and Crimson. With groups of your own also 812x375: that is where the rail has the least height.

| Look for | Why the script cannot tell |
|---|---|
| Is it clear in two seconds what the farm does and what comes next? | It checks boxes, not meaning |
| Wrong or insider words: job names, setting keys, "nil", "inf", "-" | They fit perfectly |
| Two texts that contradict each other: "18h to go" beside "x10 every 26 s" | Each one alone is fine |
| Plural and units: "1 errors", "about 0s", 4 digits here and 3 there | Same |
| Large empty areas, one lonely card, a column twice as long as the other | Empty space is no overlap |
| A page that needs scrolling to reach the main thing | It only measures the page |
| Switches without a line that explains them, or a line that only repeats the title | It cannot read |
| One accent colour per page for what matters, warnings only for problems | It checks contrast, not use |
| START in the accent colour while stopped, STOP calm while running | Same |
| The same thing on a phone: nothing squeezed, buttons in reach of a thumb | Sizes pass before comfort does |

Fix, draw again, look again. When a check finds nothing on the first try, plant a mistake once (a text that is far too long) and see that it is reported.

## What the preview cannot show
- **Faults of the executor.** In the live game the same panel can fail with "lacking capability Plugin" after a function of the game has run before it. The guard in `95_hub.luau` takes the identity back; only a live run proves it.
- **Dragging, resizing, scrolling and tweens.** You see the state before and after, never the movement.
- **Sizes that only Roblox knows** (`AbsoluteContentSize`, automatic canvas). The preview works them out in its own way. If a page cannot be scrolled to its end live, look there.
- **The real game behind the panel**: its windows, its colours, the phone notch.
- **Letter widths to the pixel.** Roblox sets small letters 0.33 px further apart than a browser. This was measured on a live picture and is built in; other fonts are not measured (Builder Extended, the font of titles and big numbers, neither).
- **Motion.** A picture shows one moment of the light around the window and of the running shine.

## The last proof: one live picture
Ask first, unless the user has just asked to see the panel. A picture of the screen can hold private things, so the yes must cover "a picture of the Roblox window". Restarting the game, pressing its keys or moving the panel for the picture needs its own yes. With the computer-use tools the user approves the app through `request_access`; never work around a refusal with a script.

- Copy the window's rectangle from the screen (`CopyFromScreen`). `PrintWindow` gives a white picture for Roblox; one was sent to a user, who asked why it was white.
- Before that, check a grid of points with `WindowFromPoint`. Take the picture only when every point belongs to the Roblox window. Why: otherwise chats or mails that lie over the game end up in it. Once every point was covered, and the right answer was no picture.
- Do not bring the window to the front yourself while the user is working. Say that it is covered and wait.

The method worked live; this short form of it is not verified live:

```powershell
Add-Type -AssemblyName System.Drawing
Add-Type 'using System; using System.Runtime.InteropServices; public struct R { public int L, T, Rt, B; } public struct P { public int X, Y; }
public static class W { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
[DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(P p); [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr h, uint f); }'
[void][W]::SetProcessDPIAware()
$h = (Get-Process RobloxPlayerBeta | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1).MainWindowHandle
$r = New-Object R; [void][W]::GetWindowRect($h, [ref]$r); $w = $r.Rt - $r.L; $t = $r.B - $r.T
for ($x = 12; $x -lt $w - 12; $x += 25) { for ($y = 12; $y -lt $t - 12; $y += 25) {
  $p = New-Object P; $p.X = $r.L + $x; $p.Y = $r.T + $y
  if ([W]::GetAncestor([W]::WindowFromPoint($p), 2) -ne $h) { "covered at $x,$y, no picture"; exit 1 } } }
$b = New-Object System.Drawing.Bitmap $w, $t
[System.Drawing.Graphics]::FromImage($b).CopyFromScreen($r.L, $r.T, 0, 0, $b.Size); $b.Save("$PWD\live.png")
```

Open `live.png` yourself before anybody else sees it, compare it with the preview of the same size, and delete it when it is no longer needed.

## Send a picture
Choose one or two: Home on a wide screen and Home on a phone, or the page that changed. `SendUserFile` puts a file on the user's phone. Send single pictures at full size there; a sheet is for your own overview. Say which one is a preview and which one is live.
