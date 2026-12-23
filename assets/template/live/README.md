# live/: from a green candidate to a farm that is being watched

How, when and with whose permission: `references/live-ops.md` of the skill. Everything here reads `../project.json`.

| file | does |
|---|---|
| `install.sh cand5 --note "why"` | backup, compile check, copy, compare. `--list` versions, `--back <n>` rollback, `--dry` changes nothing |
| `restart.ps1` | closes **every** Roblox window, starts the game, repeats until the farm reports. Needs a yes. `-WhatIf` only shows it, `-Force` although the panel is in use |
| `watch.sh` | one line per event, for the Monitor tool (30 minutes, then start it again) |
| `compile.luau` | `lune run live/compile.luau <file>`: does it compile, exit code 1 if not |
| `boot_head.luau` | goes in front of the script: this game only, once per server, queue for the next server, line in the boots file |
| `state_tail.luau` | goes behind it: records the account's data. Fill in `READ` when the game keeps it in a client module |

```bash
bash candidate.sh cand5 && bash live/install.sh cand5 --note "first run"
powershell -NoProfile -ExecutionPolicy Bypass -File live/restart.ps1 -WhatIf
bash live/watch.sh
```

`project.json`: `slug`, `name`, `placeId`, `work`, `potassium` come from `new_project.py`. Add these by hand (Python patterns, capitals do not count):
- `"progress"`: status line with one group, a number only the farm's own work moves: `"^Requests: \\d+ sent, (\\d+) worked"`
- `"find"`: log line worth a message: `"rebirth \\d+ done|found the "`
- `"place"`: log line that says the farm moved, default `"^stand at "` and the like

Tests: `tests/test_live.luau` (head, tail, the whole autostart file in the bench).
