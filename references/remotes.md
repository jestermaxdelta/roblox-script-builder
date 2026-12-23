# Talking to the server

All of this lives in one part, `parts/05_game.luau`; every other part calls `Ctx.fire(name, ...)` (no answer) or `Ctx.ask(name, ...)` (answer). WHY: a game update changes names and arguments, and then one file has to change and one ALLOW list has to be checked.
**live** = worked in the running game, **offline** = tested against the dumped modules only, **derived** = never met in our four dumps, check it in yours first.

## 1. Which style is it
Start with `<dump>/remotes.txt` (class, connections, path) and leave out `RobloxReplicatedStorage`.

| In the dump | Style | Seen in |
|---|---|---|
| many remotes with speaking names | plain | Sawmill (offline), Realty Empire (live) |
| one or two remotes, first argument is a word | dispatcher | Become The CEO: `Remotes.Buy` with dozens of kinds (live) |
| only 2 or 3 remotes, called Reliable, Unreliable, Query | packet module | Rarity RNG, ByteNet (live) |
| `Packages.Knit`, folders `Services/<Name>/RF` and `RE` | Knit | derived |
| `BridgeNet2`, `ByteNet`, `Red` as a module | packet module | ByteNet live, the others derived |

## 2. Find the arguments
1. `grep -rnE "FireServer|InvokeServer|\.send\(|\.invoke\(" <dump>/scripts` and open the file around each hit. Copy the call with its types. WHY: the "amount" of an item packet was an index (1, 2, 3 for x1, x5, x25), no name would have told us.
2. Read the 30 lines above the call. The checks there (interval, distance, `Loaded`, tutorial, hands empty) are the ones to copy: the server mostly checks the same and drops the rest without a word.
3. Packet modules: the definition file lists every packet with its field types. Send exactly these fields.
4. Decompiled variables are called `u14` or `p18`. Follow them up to where they are set; do not guess from the position.
5. Still unclear: leave it out, say so in the panel, and let the player click it once by hand while the script watches which state changes. WHY: `unlockAuto` has a flag `withRobux`, and the dump does not prove which value is the free one.

## 3. Calling each style

**RemoteEvent** (no answer; the state tells you): `Remotes.Hit:FireServer()`.

**RemoteFunction.** It yields until the server returns, and there is no limit: a server that never returns keeps the thread for ever. Realty answered every call live, so this guard is tested on the bench only. `Ctx.ask` of the template has a limit built in (`timeout`, 5 s, then `nil, "timeout"`); in code without the template:
```lua
local waiting = {}
local function ask(remote, limit, ...) -- true + answer, or false + reason
	if waiting[remote] then return false, "still waiting" end -- never a second thread on a dead call
	local args, res = table.pack(...), nil
	waiting[remote] = true
	task.spawn(function()
		res = table.pack(pcall(remote.InvokeServer, remote, table.unpack(args, 1, args.n)))
		waiting[remote] = nil
	end)
	local t0 = os.clock()
	while not res and os.clock() - t0 < limit do task.wait() end
	if not res then return false, "no answer" end
	return res[1], res[2]
end
```
After "no answer" the action may still have happened: look at the state before sending again. A call that waits also limits the pace: one after the other gives one action per round trip.

**Dispatcher with action ids.** When the game numbers its actions, go through the game's own wrapper, so that its counter stays right for the player's own clicks (live):
```lua
local id
Juice.act("Buy", { quiet = true, send = function(i) id = i Remotes.Buy:FireServer(kind, "buy", i, itemId) end })
-- Remotes.Ack.OnClientEvent(action, ok, id): ok == true is the answer to exactly this id, wait at most 3 s
```

**Packet module** (ByteNet, live): `Packets[namespace].packets[name].send(payload)`, listen with `.listen(fn)`, which returns a function to disconnect.
- Always `pcall`. A payload the library cannot write leaves it unable to send anything, the player's own clicks included. So: never send that kind again, after two different kinds failed in a row stop and say "please rejoin".
- One packet can carry many actions (`main { type = "tierReset", data = ... }`). Then the ALLOW key contains the type: `clientRemotes.main.tierReset`. WHY: allowing `main` would allow everything.
- `.invoke` waits for a ready flag without a limit: use the guard above.

**Knit** (derived): services are folders, so call the remotes inside them directly, `Services.ShopService.RF.Buy:InvokeServer(name)`, with the guard. Look the path up in `remotes.txt`.
**BridgeNet2, Red** (derived): require the module the game's client requires and use the same bridge or event object. Do not write into the raw remote: names are replaced by ids and several calls are packed together.

## 4. Did the server accept
Only the state counts, never "sent without an error". Order: send, wait until the value changed, count. In the template `proof = path` does the counting: unchanged after `within` (3) seconds means ignored.
- Know the normal answer time before calling something ignored. Live: 0.4 to 0.9 s for most, 1.5 to 2.5 s for event machines. Our first wait was too short and logged "did not react" for rewards that had arrived.
- **An ignored request looks like nothing**: no error, no message, the value stays. Count it per name (`sent`, `ignored`) and show it in the report ("169 of 172 packets worked").
- **A refused one** may send a text (`Refused` event, popup) or `{ ok = false, code = "..." }`. Store the last text with its time and log it next to the action. "You can not buy this Tier yet!" was only a delay of 5 to 7 s after another reset.
- Back off per name: 5, 30, 300 s (`Ctx.fire` does it); one success clears it. WHY: without it a request that cannot work goes out in every tick and hides the real problem in the log.
- State in numbered patches (Realty): connect the patch event first, keep patches in a queue, then ask for the snapshot, then apply only those with a higher number. WHY: patches that arrive during the request are lost otherwise.

## 5. How fast
Read the game's own limit first: `rateLimit = { rate, burst }` in the remote definitions, or the interval function in the config (`Config.axeInterval`). Use 80 percent of it, as `gap` in the ALLOW entry (a number or a function). Worked live: 4 packets a second for upgrades, 4 s before the same Realty action again after success, 20 s after a refusal, 3 s between lift rides, 1.5 s between teleports. For a limit with a burst:
```lua
local buckets = {}
local function take(name, rate, burst) -- true: may be sent now
	local now = os.clock()
	local b = buckets[name] or { tokens = 1, t = now }
	buckets[name] = b
	b.tokens, b.t = math.min(burst, b.tokens + (now - b.t) * rate), now
	if b.tokens < 1 then return false end
	b.tokens -= 1
	return true
end
```
Do not use the burst for purchases: before the state has changed the script sees the old level and can buy the same thing twice.

## 6. Pads, zones and prompts instead of remotes
Search the client for the pad's name. No call there means that the server watches the character: stand on it.
- `Ctx.goTo` onto the pad, wait for the state, after half the time step off (14 studs) and on again. WHY: `Touched` fires only on entering.
- Pads can repeat while you stand (3.8 and 7 times a second live): leave at once when one time is enough.
- Boards need the distance the game itself uses (`SurfaceGui.MaxDistance`, or the check above the call), even where the server accepted more.
- Prompts: go there, look the `ProximityPrompt` up again, check `Enabled`, `pcall(fireproximityprompt, prompt)`, then wait for the state. Executors can lack the function: test `type(fireproximityprompt) == "function"` and say so in the panel.
- When the game has its own function for the action (`Firing.play(name)`), it is the fallback.

## 7. The ALLOW list
```lua
local function paid(...) -- a payload with a premium field never leaves; put in the names of your game
	for _, p in { ... } do
		if type(p) == "table" and (p.rubies or p.withRobux or p.currency ~= nil or p.productId ~= nil or paid(p.data)) then
			return "it would cost Robux or premium currency"
		end
	end
	return nil
end
Ctx.allow({ -- in 05_game.luau, block 3
	Click = { gap = 0.05, proof = { "stats", "cash" } }, -- event: Ctx.fire("Click")
	BuyUpgrade = { ask = true, gap = 0.1, check = paid, timeout = 5 }, -- function: Ctx.ask("BuyUpgrade", "Speed")
}, { fire = function(name, ...) found[name]:FireServer(...) end, ask = function(name, ...) return found[name]:InvokeServer(...) end })
```
- A name gets on it only with a feature that uses it and a line in the client that sends it. Start empty. Never fill it with everything from `remotes.txt`.
- Refuse and count what is not on it, also when STOP was pressed while a job was on its way.
- Test: every purchase remote of the dump, sent through `Ctx.fire`, arrives nowhere.
- `check` returning a text refuses the call. The names in `paid` are from one game, look for yours: `Robux`, `productId`, `gamepass`, gems that are sold. A currency that can only be bought, or that the user wants to keep, also goes into `Ctx.premium`, then `Ctx.canSpend` always says no. A currency you earn by playing stays out of it, even if the shop also sells packs of it, otherwise nothing is ever bought.

**Never, not even as an option:** purchases and prompts (`BuyGems`, `promptPurchase`, `FakePassPurchase`, `FakeProductPurchase`, `PremiumBought`), admin and dev (`AdminCommand`, `Admin_*`, `Debug_*`, `testbuy`), reports about the player (`Track`, `ReviewAsked`, `NotifyAsked`, `StarterOffered`), group, like and favourite checks the player did not really do, everything that touches other players' things, and resets the user did not ask for (`Franchise_Start` wipes the account).
