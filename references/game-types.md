# Kinds of games and what an autofarm needs in each

Read section 1 and the section of your type before you write the first job. Most games are two types at once: take the main loop from one and the side jobs from the other.
How sure a statement is: **live** = seen in the running game, **offline** = built and tested against the dumped modules, never confirmed in the game, **derived** = not built yet, worked out from the others.
Our four projects: Realty Empire (property tycoon, live), Become The CEO Tycoon (pad tycoon, short live runs), Run a Giant Sawmill (carry tycoon, offline only), Rarity RNG (RNG and incremental, live for a day, all resets done).
Code uses the names of the template: `Ctx.val`, `Ctx.fire`, `Ctx.goTo`, `Ctx.job` (moves the character, one per tick), `Ctx.ticker` (background, never moves it).

## Contents
1. Find the type and build the first version
2. Rules that held in every type
3. Tycoon
4. Simulator with zones
5. RNG and incremental with resets
6. Dungeon and wave combat
7. Obby and collect-a-thon
8. Offline, cooldown and playtime rewards
9. Seasonal events

## 1. Find the type and build the first version

| Seen in the dump | Type | First version (first hour) |
|---|---|---|
| `Plots` or `Towers` with an owner attribute, parts with a `Price`, machines, workers | tycoon (3) | core loop by hand, buy by payback, rebirth |
| capacity or backpack, sell zone, zones with a price, pets or eggs | simulator (4) | fill, sell, upgrade, next zone |
| chances, luck, rolls, amounts as text ("1.5e404"), three or more reset layers | RNG, incremental (5) | stand at the best place, buy all boards, first two resets |
| rooms, mobs with health, `endTime`, join and leave remotes | dungeon (6) | join, stand, leave at a fixed room |
| `Checkpoints`, `Stage` in leaderstats, many equal touch parts | obby, collect-a-thon (7) | nearest thing first |
| `DailyAt`, `GiftsClaimed`, `OfflinePending` | rewards (8) | one ticker, in every game |
| a module or zone named after a season, an end time | event (9) | last, as a part that can be switched off |

Side systems come after the core loop earns. WHY: in the Sawmill 22 agents wrote ten sections at once, 603 offline tests passed and the script never ran in the game; the CEO script went in early and its first 27 live seconds showed two faults no test had (an order stored as a number, pads that did not fire).

## 2. Rules that held in every type

- **Name the bottleneck, and ask again after every milestone.** Realty: cash at first, then listings on the market, then tenants (about 38 a minute for the whole account), at last the script's own actions per tick. Each time the old rule kept optimising what was no longer short.
- **Compare everything in one unit.** Small numbers: seconds until a purchase has paid for itself. Huge numbers: decades (log10) of the main currency per minute, travel included.
- **Rare big actions before many small ones, each kind with its own budget.** WHY: 80 repairs a minute used all 20 actions of a tick, 0 rebuilds in 9 minutes while $220B piled up. After that fix 7,400 fit-outs of $120 did the same (live).
- **Big goals first when they are close.** Reserve the money for the next reset, but let purchases of 1 to 2 percent of it through, they pay back before the reset.
- **Two thresholds for every change of place**: one to go, a lower one to leave, and a minimum stay (30 s worked). WHY: one threshold made the farm hop between three rune packs every 3 to 10 s and earn nothing (live).
- **Use the median of the last windows, not the mean.** WHY: a burst of 1,214 signings made the rate read 253 a minute instead of 38 and every plan was wrong (live).
- **After the last goal there must be another goal.** WHY: after the final eclipse nothing asked for rune packs any more and they stood still for more than an hour and a half (live).
- Job numbers that worked (low runs first): 100 last reset layer, 150 tier or zone unlock, 200 other resets, 250 long farms, 300 timed rewards, 350 dungeon, 400 boards and shops, 450 event, 900 stand at the best place.

## 3. Tycoon

**State.** Plot: `Workspace.Plots.PlotN` with attribute `Owner == UserId`, or an index attribute on the player. Money and levels are player attributes (Sawmill), JSON text in attributes (CEO: `HttpService:JSONDecode`), or one snapshot plus numbered patches (Realty, see remotes.md). Config module with price tables: call its functions, do not copy the numbers.
**Remotes.** Often none for buying: the server sells a pad to whoever stands on it. Boards take `Buy(kind)`, big tycoons one RemoteFunction per action.
**Bottleneck.** First your own hands, then income per price, late the supply (listings, tenants) or the reset cost. Sawmill simulator: up to rebirth 13 a rebirth takes 11 to 34 minutes, from rebirth 17 the cost doubles while the multiplier grows only x1.25, one rebirth takes 1 to 11 hours, and most income is offline earnings and gifts.

| Job | Prio | Does |
|---|---|---|
| unblock | first | closes cards and cutscenes, waits while the root part is anchored |
| rebirth | 100 | the moment the server allows it |
| boss or gate | 150 | when the floor is complete |
| buy | 300 | best payback, standing at the pad or board |
| quest, camp, cave | 350 to 500 | side systems |
| work | 900 | carry, chop, press: whatever has no staff yet |
| wait | 950 | stands on the pad of the next purchase |

**Order and why.** Shortest payback with the waiting time counted in. CEO simulator: first run 5h03m against 5h44m with cheapest first (12 percent).
The template has this ready: `Logic.nextBuy` in `80_brain` takes what each section offers with `Ctx.offer(name, fn)`, counts the waiting time in, leaves the money for a reset that is close alone, and buys things without income last. A machine that runs by itself gets `slow = 0.6` in its offer (the price counts less, see Traps) instead of another picker.

**Traps.**
- An item can earn nothing alone (a new line without staff). Rate it together with the hires it needs: copy the state, `LineLoop.apply` the item, then the cheapest hires until the rate rises, and divide by the summed price.
- Items without any income can still be needed (the boss opens at 100 percent): the code above buys them last, not never.
- The payback the game shows can leave out costs. Realty shows price / rent; tax made big owned buildings poor and leasing them good. Build the net figure from the game's own formulas.
- An automatic payback limit ("what is normal at my size") looked clever and blocked the best purchase, the office (live). A fixed ceiling of 24 h won in the simulator (x5.22 against x4.93 in 6 h).
- A belt that lets a machine run by itself is worth more than the next machine: `slow = 0.6` in its offer (offline).
- Touch zones fire only on entering. Already inside: step out past the edge, then in again.
- While the tutorial runs, boards are locked and pads can be hidden: ask the game's own lock function (`Config.tutoLocked`).
- What survives a rebirth goes first: CEO "Head Start" keeps 2 percent of the cash per level and cuts the second cycle from 3h53m to 1h00m (simulator).
- Never auto-use anything that resets the account for a prestige the user did not ask for (Realty `Franchise_Start`).

**Panel.** Farming: core loop, buy, save window. Resets: rebirth on or off, hold back an amount. Workers or Staff: target rarity, share of the earnings (10 percent). Rewards. Home: next purchase with price and time, income per second, rebirth cost with time.
**Carry loop**, decided by one pure function: full hands or nothing more of the same kind: deliver; output waiting: collect; ground not full: chop; else collect.

## 4. Simulator with zones

A classic click or pet simulator is **not built yet: derived**. The parts marked (R) are live from Rarity RNG, (S) offline from the Sawmill.
**State.** Main currency, amount carried and capacity, zones unlocked, upgrade levels, pets and what is equipped.
**Remotes.** Swing or click (no arguments, interval from the config), sell by touch, `UnlockZone(name)`, `BuyUpgrade(name)`, hatch with earned currency, equip best. Eggs or luck for Robux never.
**Bottleneck.** Capacity and the way to the seller at first, then the multiplier of the zone, late the pets (which is type 5).

| Job | Prio | Does |
|---|---|---|
| zone unlock | 150 | as soon as it is affordable, then move there |
| sell | 200 | at full capacity, or when nothing of the same kind is left (S) |
| upgrades | 400 or ticker | by payback; capacity and speed count as income per trip |
| hatch | 450 | only while the pets raise income more than the next zone would |
| farm | 900 | the place with the most income per minute, travel included |

**Order and why.** Next zone before upgrades when its price is within a few minutes of income: every later purchase then happens at the higher rate. In Rarity RNG a layer within one decade of cash was always worth taking first (R, simulator). Check it with your own numbers.
**Moving.** Use the game's own teleport between zones, `CFrame` inside a zone. Live (R): CFrame jumps held up to 438 studs, 2 of 193 were pulled back, both right after a zone teleport; the game's teleport needs 1.5 s between two calls.
`Ctx.travel(feet, zone)` does both: over 700 studs first `Ctx.zoneTeleport` (you write it in `05_game.luau`), then the last metres with `Ctx.goTo`. Without a teleport of the game it makes hops of 400 studs.
**Traps.** Locked pads and doors can be parked in ReplicatedStorage until they open: look them up again, never cache nil (R). A pad can be a turned box: test with `CFrame:PointToObjectSpace`, not with a radius (R). Three pulled-back jumps within 20 s or more: walk for 5 minutes, but do not save that as the user's setting (R).
**Panel.** Farming: zone "best" or a fixed one, sell at percent full. Pets: hatch on or off, which egg, stop at rarity, equip best. Upgrades: boards on or off, limit as percent of the money.

## 5. RNG and incremental with resets

**State.** A tree of values, amounts as number, text or big-number table: only ever compare through `Ctx.lg` (log10) or `Ctx.gte`. Layers (rebirth, prestige, tier, element, eclipse), each with cost, gain and a list of what it wipes.
**Remotes.** One packet per reset and per upgrade. Rolling and opening usually need no packet: the server watches who stands on the pad and repeats while the character stands there (live: 3.8 resets a second on one pad, 7 on another).
**Bottleneck.** The multipliers, not the speed of rolling: luck x10 brought 0.7 decades of cash, income x10 brought 1.1 to 1.4. One character can stand at one place: **where to stand** is the whole game.

| Job | Prio | Does |
|---|---|---|
| last layer | 100 | when every requirement is met |
| tier, zone | 150 | at once |
| small resets | 200 | by the rules below |
| long farms | 250 to 350 | with an end |
| boards out of reach | 400 | one trip, several purchases |
| stand | 900 | the best place for the next open requirement |
| (ticker) upgrades in reach, autos, potions | - | 4 packets a second at most |

**Where to stand.** For each place: decades of the main currency it adds in t seconds, for several t, divided by t plus travel; the best slope wins. Change only for a clear gain.
The template has this ready: `Logic.pickStand` in `80_brain`, with minimum stay and factor two.

**Order and why** (Rarity RNG, simulator with the game's tables, then live):
- Requirements that raise the income as well come before plain counters. Blossoms and chi before runes: 20 minutes to the next zone instead of days.
- A place whose requirement is done gets weight 0. The first planner stood at finished rune packs for hours (0.12 decades an hour against 1 in five minutes elsewhere).
- A short stand worth a decade a minute goes before everything else: Eclipse 6 after 1h19m instead of 1h26m (3 seeds).
- There is no reset ratio for all layers. Same game: water best at a gain of x100,000, mutation at x10 before the first eclipse and at 3 percent after it, roots at x0.5 to x2, corruption at x3. Simulate each layer with 4 to 6 ratios.
- What a layer needs *held* is saved, not spent, shortly before.
- Permanent currency (gems) first into the node that raises its own income, then into the gate node.

**Traps.**
- A reset wipes the savings for the next layer. Ask "how long until that goal" first; close goals block the reset.
- Right after a reset the server refuses the next layer for some seconds ("You can not buy this Tier yet!", 5 to 7 s). Try again, do not mark it as failed.
- After a reset several sections spend at once. A window of 10 s for one board was over before its turn came: 16 minutes a cycle instead of 4 until it was 90 s (live).
- "One price per open" can be a price for every item of the bulk: the server then opens as many as the cash covers. A place counts as payable when the cash covers 60 s or all that is missing there, and is left below 2 s.
- Bonuses that build up while standing: measure whether leaving loses them. We believed the code reading ("lost on leaving"); live they were kept and paid everywhere, which turned the plan around.
- A drop zone filled up while the character was away and stopped at a cap (38 to 40 drops after about 25 s): a visit of 4 s takes it all (live). Short visits then beat standing there (simulator).

**Panel.** Farming: pick the best place, do first, always stand at. Resets: one switch per layer and "save for the next one". Upgrades: boards off (multi), limit. One tab per farm. Progress: every requirement with have, need and time.

## 6. Dungeon and wave combat

Built for rooms where the server deals the damage around the character (Rarity RNG, live on the easiest dungeon). Combat with a weapon and a hit remote: **not built yet: derived**. Only against the game's mobs, never against players.
**State.** Current dungeon, room, `endTime`, mobs with position and health, damage, interval and reach of a hit, coins.
**Remotes.** Join with the type, leave, auto. With weapons: hit or skill with the target; keep the interval and range the client checks itself.
**Bottleneck.** Hits per mob and stops per room, then the fixed time between rooms (0.7 s). Live: 5 rooms in 73 to 82 s, 25 coins on average.
**Jobs.** `dungeon` 350: join, clear, leave, go home. `lab` or shop 400: spend the coins on the way. Between runs all other jobs get their turn.
**Order and why.** Stand where most living mobs are in reach (try each mob, the middle of each pair, the centre of the circle through each three), stay until none of them is left, then the next place. Leave at the room where coins per minute start to fall; learn the room time as `fixed + scale * hitTime`. Join only while the coins buy something: a dungeon share of 0.75 while an important research was open beat 0.4 and 0.2 (3 seeds).
**Traps.**
- After a reconnect the state can still say "in a dungeon". Every section that asked it stood still. Ask one function that checks the place of the character too (template: `Ctx.inRun`, replaced by the dungeon part).
- A run the player started by hand belongs to the player: do not move the character.
- A long stay elsewhere can keep the dungeon waiting for ever: long stays need a maximum and a gap for waiting jobs.
- Dying is normal: the character is nil for seconds, no error, no failed try.

**Panel.** Dungeon: on or off, type "best" or fixed, leave at room, share of the time, what the coins are for. Info: run, room, coins per minute.

## 7. Obby and collect-a-thon

Collecting is built: cash rain and presents (Realty), stars, presents and spores (Rarity RNG, live). An obby with stages is **not built yet: derived**.
**State.** Drops: a folder or a tag, or a list of ids and positions from a server event. Obby: `Stage` in leaderstats, numbered checkpoint parts.
**Remotes.** Mostly touch: the game's client sends the pickup itself when the character arrives. Rain: `Rain_Collect({ ids })`, at most 12 ids and only within reach.
**Bottleneck.** Travel between the things, not the number of them.
**Jobs.** `collect` 400 to 450, 3 s a call, so that urgent jobs get in between. Main loop only in a pure collecting game.
**Order and why.** Nearest first, several in reach at once. A drop counts only from landing (`fall` seconds + 0.15 s) until shortly before it disappears.
```lua
local function nearest(drops, at, now) -- { pos, ripeAt, dieAt, tries, retryAt? }
	local best, far
	for _, d in drops do
		if now >= d.ripeAt and now < d.dieAt - 1 and d.tries < 3 and now >= (d.retryAt or 0) then
			local m = (d.pos - at).Magnitude
			if not far or m < far then best, far = d, m end
		end
	end
	return best
end
```
Obby (derived): go to stage + 1, touch its checkpoint, wait until `Stage` has changed, then the next. One at a time and in order; if the stage does not count, walk that part. Stop at the last stage or rebirth if the game has one.
**Traps.** A second try needs a step away first, or touching does nothing (stars). Ids of picked-up things come back in the answer: drop only those, others may have been taken by the game's own collector. Give up a thing after 2 or 3 tries, for 10, 40, 160 minutes.
**Panel.** What to collect (multi), glide or teleport, share of the time.

## 8. Offline, cooldown and playtime rewards

In every game, built in all four projects. **State.** Time of the last claim, day number, bit mask or list of claimed gifts, `OfflinePending`. **Remotes.** `ClaimDaily()`, `ClaimGift(i)`, `ClaimOffline()`, or a circle to stand in.
**Bottleneck.** None, it costs a second. Forgetting it costs a day. In the late Sawmill it is most of the income (simulator).
**Jobs.** A ticker every 5 s for claims without movement, a job at 300 for circles.
```lua
local WAIT, book = { 5, 30, 300 }, {}
local function claim(key, due, send, done) -- done() reads the state, never the answer
	local b = book[key] or { n = 0, at = 0 }
	if not due or os.clock() < b.at then return end
	b.n += 1
	b.at, book[key] = os.clock() + WAIT[math.min(b.n, #WAIT)], b
	if send() and Ctx.waitFor(done, 3) then book[key] = nil end
end
-- daily: last claimed day < math.floor(Ctx.srvNow() / 86400). Gift i: bit i - 1 is clear and the minutes are over
```
**Traps.** Always server time (`Workspace:GetServerTimeNow()`), never the PC clock. The day can turn at the game's own hour: read `dayOf`. Claim offline money once per offer. Playtime gifts may start again with every join: worth a check, not known for the Sawmill. Codes: only those named in the game's config or typed by the user, once each. Group, like and favourite rewards: only when the player really did it, default off.
**Panel.** Rewards: one switch per kind, the time until the next one, a text field for codes.

## 9. Seasonal events

Built twice: Christmas in Rarity RNG (live), Santa and money rain in Realty. **State.** End time, event currency, houses or drops with cooldowns, calendar day.
**Bottleneck.** The character's time. The event competes with the main goal.
**Jobs.** `event` 450 with a time budget; daily parts at 300. The budget grows with the running time times the share (5 percent) and is capped at 120 s; no trip while the main goal is less than 60 s away.
**Order and why.** Permanent boosts first, then what helps the next goal, decoration never. Consumables (rune bulk x3.5) are used when they help the goal of now or the next one. Hold one back only while the code can say for what and until when (`efficiency.md` section 9).
**Traps.** Load the event module with a time limit and switch only this part off when it is missing: after the event it will be. Read the end from the game. Answers can be slower than elsewhere (houses 1.5 to 2.5 s against 0.5 s): a short wait logged "did not react" while the presents came in. Test whether drops arrive outside the event zone before standing there (they did). Finish with a trip home, or the next job starts 1,000 studs away.
**Panel.** Its own tab, so that it can go: on or off, share of the time, what to buy, keep an amount.
