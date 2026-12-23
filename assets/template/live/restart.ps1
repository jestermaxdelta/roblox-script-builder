<#
restart.ps1: closes Roblox, starts it again in the game and waits until the farm runs. Needs a yes of the person, see references/live-ops.md.
  powershell -NoProfile -ExecutionPolicy Bypass -File <work>/live/restart.ps1 [-Force] [-WhatIf]
Takes 40 to 90 s, up to 10 minutes when Roblox does not come up: run it in the background or with a long timeout.
Exit code: 0 farm runs, 1 not after all tries, 2 something is missing, 3 somebody is using the panel, 4 the script itself failed to start.
-WhatIf only prints what would happen. With -Rehearse n it also plays the waiting loop against the files, as if the first n starts closed by themselves.
#>
[CmdletBinding()]
param(
	[string]$Project = "",
	[string]$Exe = "",         # another RobloxPlayerBeta.exe than the newest one
	[int]$Wait = 7,            # seconds between closing and starting. Started at once, the new one can close itself
	[int]$Tries = 4,
	[int]$Seconds = 150,       # for one try. The farm reported after 21 to 60 s when all was well
	[int]$QuietMinutes = 10,   # a younger settings file means that somebody is using the panel
	[switch]$Force,            # the person said "restart now"
	[switch]$WhatIf,
	[int]$Rehearse = -1
)
$ErrorActionPreference = "Stop"
$name = "RobloxPlayerBeta"
if (-not $Project) { $Project = Join-Path (Split-Path -Parent $PSScriptRoot) "project.json" }
try { $p = Get-Content -Raw -Encoding UTF8 -LiteralPath $Project | ConvertFrom-Json } catch { Write-Host "MISSING: $Project cannot be read"; exit 2 }
$slug = $p.slug
$folder = Join-Path ([Environment]::ExpandEnvironmentVariables($p.potassium)) "workspace"
$status = Join-Path $folder "${slug}_status.txt"
$boots = Join-Path $folder "${slug}_boots.txt"
$bootError = Join-Path $folder "${slug}_booterror.txt"
$settings = Join-Path $folder "${slug}_settings.json"
$place = [long]$p.placeId
$script:started = 0

function Test-Game {
	if ($WhatIf -and $Rehearse -ge 0) { return ($script:started -gt $Rehearse) }
	return [bool](Get-Process -Name $name -ErrorAction SilentlyContinue)
}
function Stop-Game {
	if ($WhatIf) { Write-Host "WHATIF: would close $name"; return }
	Get-Process -Name $name -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
}
function Start-Game {
	$script:started++
	$link = "roblox://experiences/start?placeId=$place"
	# the exe itself: opening the plain link did nothing in two of three tries
	if ($WhatIf) { Write-Host "WHATIF: would start `"$Exe`" $link"; return }
	Start-Process -FilePath $Exe -ArgumentList $link | Out-Null
}
function Get-LastBoot {
	if (-not (Test-Path -LiteralPath $boots)) { return "" }
	return [string](Get-Content -LiteralPath $boots -Tail 1 -ErrorAction SilentlyContinue)
}
function Test-Newer($file, $from) {
	return ((Test-Path -LiteralPath $file) -and ((Get-Item -LiteralPath $file).LastWriteTime -gt $from))
}

if (-not (Test-Path -LiteralPath (Join-Path $folder "${slug}_autostart.luau"))) { Write-Host "MISSING: ${slug}_autostart.luau in $folder, run install.sh first"; exit 2 }
if (-not (Get-ChildItem -LiteralPath (Join-Path (Split-Path -Parent $folder) "autoexec") -File -ErrorAction SilentlyContinue | Select-String -SimpleMatch "${slug}_autostart.luau" -List)) {
	Write-Host "MISSING: no file in autoexec loads ${slug}_autostart.luau, the farm would not start. See install.sh --autoexec"; exit 2
}
if (-not $Exe) { # the folder name changes with every Roblox update, so take the newest
	$roots = @("$env:ProgramFiles\Roblox\Versions", "${env:ProgramFiles(x86)}\Roblox\Versions", "$env:LOCALAPPDATA\Roblox\Versions")
	$found = $roots | Where-Object { Test-Path $_ } | ForEach-Object { Get-ChildItem -Path "$_\*\$name.exe" -ErrorAction SilentlyContinue } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
	if (-not $found) { Write-Host "MISSING: no $name.exe in $($roots -join ', ')"; exit 2 }
	$Exe = $found.FullName
}
if (-not (Get-Process -Name "Potassium*" -ErrorAction SilentlyContinue)) { Write-Host "note: no process called Potassium. Without the executor the farm does not start" }

if ((Test-Path -LiteralPath $settings) -and (Test-Path -LiteralPath $boots) -and -not $Force) {
	$minutes = ((Get-Date) - (Get-Item -LiteralPath $settings).LastWriteTime).TotalMinutes
	if ($minutes -lt $QuietMinutes) {
		Write-Host ("IN USE: the settings were changed {0:n0} min ago. Wait until {1} min have passed, or -Force after the person said yes" -f $minutes, $QuietMinutes)
		if (-not $WhatIf) { exit 3 }
	}
}

$before = Get-LastBoot
$begin = Get-Date
for ($try = 1; $try -le $Tries; $try++) {
	Stop-Game
	if ($WhatIf -and $Rehearse -lt 0) {
		Write-Host "WHATIF: would wait $Wait s"
		Start-Game
		Write-Host "WHATIF: would wait up to $Seconds s for a new line in $boots (last: $before) and a newer $status, and try up to $Tries times"
		exit 0
	}
	Start-Sleep -Seconds $Wait
	$from = Get-Date
	Start-Game
	$gone = 0
	$why = "no sign of the farm after $Seconds s"
	while (((Get-Date) - $from).TotalSeconds -lt $Seconds) {
		Start-Sleep -Seconds 2
		if (Test-Newer $bootError $from) {
			Write-Host "SCRIPT FAILED TO START: $(Get-Content -Raw -LiteralPath $bootError)"
			exit 4
		}
		if ((Get-LastBoot) -ne $before -and (Test-Newer $status $from)) {
			if (-not $WhatIf) { # Windows can leave it at a lower priority after heavy test runs
				Get-Process -Name $name -ErrorAction SilentlyContinue | ForEach-Object { try { $_.PriorityClass = "Normal" } catch {} }
			}
			Write-Host ("RUNNING after {0:n0} s, try {1}: {2}" -f ((Get-Date) - $begin).TotalSeconds, $try, (Get-LastBoot))
			Get-Content -LiteralPath $status -Encoding UTF8 | Select-Object -First 2 | ForEach-Object { Write-Host "  $_" }
			Get-Content -LiteralPath $status -Encoding UTF8 | Select-String "^Problems:" | ForEach-Object { Write-Host "  $_" }
			exit 0
		}
		# seen three times in one night: the new Roblox closes itself within 15 to 90 s, without a message or a log
		if (Test-Game) { $gone = 0 } else { $gone++ }
		if ($gone -ge 5) { $why = "Roblox closed by itself"; break }
	}
	Write-Host "try ${try}: $why"
}
Write-Host "NOT RUNNING after $Tries tries. Read the newest file in %LOCALAPPDATA%\Roblox\logs"
exit 1
