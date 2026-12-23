# From a client dump to FACTS.md

Use this when a dump of a new game (or of a new version) is there and no `FACTS.md` yet. The dump is what the player's client can see: scripts, objects, texts. Server scripts are never in it.

Contents: 1 Run the tool | 2 What is in the folder | 3 Reading order | 4 What the draft finds and what you look up | 5 From draft to FACTS.md | 6 Formulas and hidden conditions | 7 Server rules that are in no dump | 8 What must be measured live | 9 Decompiler peculiarities

## 1. Run the tool

```
python -I scripts/dump_index.py "<dump>" --out "<work>/FACTS_DRAFT.md"        add --full for uncut lists
```

- Run it before you open any script. Why: in 2 to 14 s it lists every client call with its arguments; by hand that took an agent several minutes per game, and pads that were hidden at dump time are easy to miss.
- Quote the path. Why: dump folders carry the game's name with brackets, spaces and sometimes an emoji.
- Read the header line "Dump layout" first. Why: one of our dumps was stopped half way (no `summary.txt`, no Workspace); all game scripts were there, but no place id and no position.

| Dump | Draft | Time | Calls found | Not resolved |
|---|---|---|---|---|
| Run a Giant Sawmill, 44 plain remotes | 226 lines | 1.4 s | 55 | 0 |
| Rarity RNG, 65 ByteNet packets | 334 lines | 1.7 s | 85 | 2 (`Utils.networker`, printed as not resolved) |
| Become The CEO, floor 8, one remote for everything | 344 lines | 10 s | 146 | 0 |
| Become The CEO, floor 7, stopped dump | 275 lines | 11 s | 145 | 0 |

ByteNet and plain remotes were tested on these real dumps. BridgeNet2, Red, Knit, Net, RbxNet, Warp, Zap and Blink are recognised, but their patterns saw only made-up code (Blink not even that): open two call sites and compare before you trust the list.

## 2. What is in the folder

| Question | File |
|---|---|
| Place id, counts, errors | `summary.txt` (v1), `meta.json` (v2) |
| Which remotes exist | `remotes.txt` |
| What does the client do | `scripts/<id>_<Name>.lua`; the id is the node id, so it leads to the path in the tree |
| Attributes, positions, sizes, texts | `data/nodes.ndjson` (v1, one JSON object per line), `nodes/nodes_*.ndjson` (v2, also has tags) |
| Where does an object hang | `tree.txt`: grep only, it has 4 to 6 MB |
| Prompts, click parts, boards | `interesting/<Class>.txt` |
| Who else was on the server | `players.txt`: private, never copy names or ids out of it |
| Nothing for us | `rebuild/` (33 to 63 MB), `assets.txt` |

- Never print one of the big files. Why: `nodes.ndjson` has 23 to 43 MB and fills the context at once. Filter it with a few lines of Python.
- Look at stronger players in the same dump. Why: their attributes show later stages of the game for free (Sawmill: a player with 10 rebirths showed the prices of the cave pads, which a new player does not have). The draft prints the values that differ.
- Ignore remotes under `RobloxReplicatedStorage` and scripts under `CorePackages`. Why: they belong to Roblox, in one dump they were 3959 of 4184 files.
- A script in `StarterPlayerScripts` runs as a copy under the player. Why it matters: the copy has another id and its lines can differ by one, so two notes about one function can name two files. The tool cites the running copy.

## 3. Reading order that gave results fastest

The Sawmill facts took about 3 minutes in this order, the Rarity core about 2.

1. The draft, sections 1 to 5: network layer, usable calls, config, state.
2. The goal: which numbers do the leaderboards rank, and what does the tutorial make the player do step by step? Why: the tutorial is the core loop in the developer's own words (Sawmill: chop, grab, buy, drop in, take out, sell, hire).
3. The config module, whole. Why: prices, growth, caps and price functions sit in one file (Sawmill: 244 keys in one Config).
4. The function of the main action, from its call up to the function head. Why: the `if` lines above a call are the rules the client already keeps (Sawmill `Hit`: axe interval, distance to the trunk, fewer than 25 logs on the ground, nothing carried).
5. The game's own automatic mode, even if it is sold for Robux. Why: it shows which normal calls the developer thinks are enough for a loop. Only read it, never switch a paid one on.
6. Resets: what each one costs, gives and wipes, in order. Why: this decides the whole plan, and no tool can judge it.
7. Pads, zones and prompts with size and turn. Why: pads are boxes that stand turned in the world (Rarity Chi pad: 15 x 10 studs, turned 110 degrees); a circle test puts you beside them.
8. Side systems: daily, playtime gifts, offline, quests, merchants, codes, events with end dates.

## 4. What the draft finds and what you still look up

Checked against the hand-made facts of two games: the Rarity packets, the 35 Rarity positions and the 60 Sawmill player attributes named there are all in the draft. These parts are not:

| The draft gives | You still look up |
|---|---|
| Call, arguments, `if` conditions, file:line | What the condition means; the value of `v12` when the origin is a parameter |
| NEVER list, sorted by words in names and arguments | Read list 3b by hand. A free gift lands there too, a purchase with a harmless name does not |
| Same remote with other first arguments (`Buy("rebirth")`, `Buy("testpass")`) | Allow by first argument. Why: in the CEO game one remote carries the free actions, the test verbs and the pack purchases |
| Prices, growth, price functions with line | Which currency, which level the function expects (current or next) |
| Lines with powers, unlock functions | The full formula with all multipliers |
| Attributes, template paths, leaderstats | The meaning (`Dropped` = my logs on the ground), and which value is live and which is stale |
| Position, size, turn, price of pads; pads kept in ReplicatedStorage | What a pad does, whether it repeats while you stand on it |
| Cooldown and interval constants | Which of them the server checks |
| Names of automatic settings | Whether an upgrade or a pass switches them on |

- Compare the argument with the button that sends it. Why: Rarity's `useItem` has `amount = tonumber(child.Name)`, which is the number of the button (1, 2, 3 = x1, x5, x25) and not a count.
- Check every argument named `robux`, `currency`, `rubies` or `withRobux` at the call site. Why: the same packet buys for coins with `rubies = false` and for paid rubies with `true`. If the dump does not prove which value is free, block the call and use the pad in the world instead.
- An argument that is a "parameter of send() given to X" is a counter made by the client. Why: the CEO client numbers each action and waits for an `Ack` with that number. Send through the game's own function (there `Juice.act`), so its counter stays in step.

## 5. From draft to FACTS.md

Keep the draft as it is and write `FACTS.md` new. Why: the draft is cut and unchecked; copied text looks like proven text two hours later.

1. Hard rules and the NEVER list on top. Every agent and every section reads them first.
2. State: exact path or attribute, its type, its meaning. Number class or plain number.
3. Calls: exact arguments, what the client checks first, file:line.
4. World: position, size, turn, attribute that identifies the pad, zone name. Say when parts are streamed or parked in ReplicatedStorage until an unlock (Rarity: Oni, Thorn, Santa, Chi), because `Workspace.Buttons` then returns nil and the script must wait, not fail.
5. Systems: for each one cost, requirement, effect, what it resets.
6. Unknown: a list of open questions, each with the live test that answers it.

Mark each fact KNOWN (file:line), INFERRED (from what) or UNKNOWN (server). Why: "the dump suggests" was read as "it is so" more than once; the dump read as if the Chi bonus is lost when you leave the pad, live it was kept.
Prefer a pointer to the live module over a copied table. Why: `require` of the live module gives the new prices after an update, a copied table is silently wrong.
Measured values go into a separate `LIVE_FACTS.md` that beats `FACTS.md`. Why: a new dump may replace the first file, never the second.

## 6. Formulas and hidden conditions

- Follow a price to its function and call that function with the live state; do not type the formula again. Why: multipliers sit in other modules (Rarity: rune price times `boosts.runeCost`, 0.7 with the right boosts).
- Look at unlock conditions in four places: a function (`unlock`, `requirement`, `canX`), a table field (`needs = 5`), the `if` around the button, and the text on the locked sign. Why: a Rarity eclipse needs an upgrade node from the gem tree and a list of amounts, and the two stand in different modules.
- `^` with a level is growth, `log(x, base)` turns money into a reset gain, `min(cap, ...)` is a cap you must not buy past, a chain of `* (1 + a * b)` is a list of multipliers worth buying.
- Check add or multiply before you compare two boosts. Why: a Rarity boost milestone was added to the other boosts live, not multiplied, so the expected gain was too high.
- Exponents above 1e308 need the game's number class or log10. Why: a plain number becomes `inf` and every comparison is true.
- A limit that no client script reads is probably a server rule. Example: the CEO `Economy` holds `BUTTON_RANGE = 6`, `LAND_SLACK = 14` and `TELEPORT_JITTER = 0.5` without one use in the client. Take it as the limit and stay under it. Search for such names:

```
cd "<dump>/scripts" && grep -rhoE "\b[A-Z_]*(RANGE|REACH|SLACK|JITTER|LAG|RATE|COOLDOWN)[A-Z_]*\b" . | sort | uniq -c | awk '$1==1'
```

- A remote table with `rate` and `burst` is the server's token bucket (Realty Empire had one entry per remote). The draft prints it; stay at 80 % of each.

## 7. Server rules that are in no dump

| Rule | How it hit us | How to find it |
|---|---|---|
| Price per item of a bulk buy | Rarity's rune price is per rune: 1e405 x 0.7 x 125M = 8.7e412 an opening. The farm thought the pack was affordable and ran between three pads until it was fixed | Compare money before and after one purchase with bulk above 1 |
| Partial fill | The server opens as many runes as the money covers | Same test with too little money |
| Late state | `tierReset` was refused 5 to 7 s after an element reset, about 15 s later it went through | After each reset, retry with a growing pause and log the refusal text |
| Reach | Resets went through from 117 and 127 studs, the client shows the board up to 200 | Use the distance the client itself checks and act only inside it; note what is accepted there. Do not probe for the limit |
| Rate limits | Answers took 0.4 to 0.9 s, houses 1.5 to 2.5 s | Wait for the changed state, not for a fixed time |
| Pads that repeat | Standing on the pad gave 7 prestiges a second, 3.8 mutations a second | Stand still for 10 s and count |
| Idle rule | The game itself reconnects a player without input after about 18 min | Let one account stand still once, note the time |
| Wear, demand, chances | Realty Empire: constants visible, unit unknown | Snapshots every few seconds, then fit |

- Do not assume that the game lacks a rule because the draft shows none. Why: every rule in this table was invisible in the dump.
- The list of valid codes is never in the dump. Give the player a text field, do not invent codes.

## 8. What must be measured live

Answer time per call; whether the client's own distance is accepted; whether a pad repeats; how long a teleport holds (Rarity: up to 438 studs, 2 of 193 jumps were pulled back); how late the state comes after a reset; what a locked pad looks like; what survives a rejoin; real income per minute against the formula; `workspace.StreamingEnabled`; `game.PlaceVersion`. The dump has none of these.

Take a new dump only after a game update, then compare the config modules. Why: a second dump of the same version shows the same client and still no server rule.

## 9. Decompiler peculiarities (Potassium)

- Names are made up: `u5` is a variable used in inner functions, `v5` a local, `p5` a parameter, `X_ret` the result of a call to `X`. Why it matters: `u5` in two functions can be two things, follow the `-- upvalues:` line.
- `-- Line: 477` is the line in the original source, not in the file. Cite the file line.
- `p1: function`, `p2: userdata`, `p3: table` are notes and not valid Luau; strip them before a bench loads the file: `src:gsub("([%w_%.]+): function(%??)([,%)])", "%1: any%3")`, same for the other two.
- `local x = find(a) or error("no a")` comes out as a bare `error("no a");` followed by `x = nil;`. Why it matters: the module then always fails in the bench although it runs live. Fix: `if not x then error(...) end`.
- A function can be stored first: `local Fire = Utils.Fire; ... Fire("christmasHouse", v8)`. A search for `Utils.Fire(` misses it; the tool follows it.
- `-- Empty bytecode` files are Roblox packages without code, not a failed dump.
- Values such as `inf`, colours and CFrames may be printed as text. Load the live module with `require` when the exact value counts.
- Attributes printed as `None` had a type the dumper could not write.
- v1 dumps miss: CollectionService tags, hold time, reach and text of prompts, streaming settings, place version. Look for the tag names in `GetTagged("...")`; the draft lists them.
