# Efficiency: the best way through any game

How to decide what the farm does next, so that no minute is lost. The code is in the template: `80_brain.luau` (pure functions `Logic.eta`, `payback`, `nextBuy`, `resetWorth`, `pickStand`) and `20_farm.luau` (feeds them for the toy game).

Marks behind a number: (live) = measured in the running game, (sim) = simulator, (calc) = formula or small model. Projects: Rarity RNG (RNG and incremental game, 7 big resets, about 70 multipliers), Realty Empire (tycoon with buildings and tenants), Run a Giant Sawmill (tycoon with rebirths), Become The CEO Tycoon (8 floors), toy game (the one in the template).

## Contents
1. The short version
2. Draw the growth graph
3. Find the bottleneck
4. Payback with measured rates
5. Buy order
6. The early minutes and exponential growth
7. When to reset
8. One character, one place at a time
9. Potions and boosts
10. Idle time, right waiting, cooldown rewards
11. After the end of the main path
12. Live measurement or constant from the simulator
13. Checklist: is it really at maximum?

## 1. The short version

1. Write down what multiplies what. The next thing to do is the one that makes the goal come soonest, not the one that is cheapest, newest or on top of the list.
2. Compare everything in one unit: seconds until the goal. Prices, chances and trips all turn into seconds.
3. Use what really came in over the last minute, not what the game promises. Both were wrong by a factor of 2 to 150 in our projects.
4. A buy, a trip or a reset is right when it pays back before the thing that wipes it.
5. When nothing grows for ten minutes the planner is wrong, not the game. All long stalls of Rarity RNG were faults of our decision, none was a real wall.

## 2. Draw the growth graph

Do it from the dump, before the first line of the farm. One line per source: what it costs, what it multiplies, what wipes it.

```
cash/s  = clicks/s (Speed) x cash per click (Value) x (1 + 0.5 x Rebirths)
Speed, Value  <- cash, wiped by Rebirth
Rebirths      <- cash 1e5 x 10^n, wiped by nothing      <- the end of the graph: this is the goal
Daily         <- 24 h, +500 cash once
```

- **Follow the arrows backwards from the goal.** Whatever has no path to it is not worth a second. In Rarity RNG this removed whole areas from the plan, and it showed one (Blossom) that nobody had looked at.
- **Look for the source that multiplies itself.** Such a loop grows exponentially, everything else in a line. There is usually one loop per phase, and the farm belongs there.
- **Sum or product decides.** Two boosts in the same sum get weaker with every level, a boost with its own factor never does. Read the formula in the game's module, the shop text does not say it.
- **Write down what a reset keeps.** Things that survive are bought before the reset, things that are wiped are not.
- Give every factor its worth right now in decades: `log10(factor after / factor before)`. In a game with 70 multipliers that list is the only view that shows where the next jump is (`EXPLAIN=1` of the simulator prints it).

## 3. Find the bottleneck

Only one thing limits the pace at any moment. More of anything else changes nothing.

- **Test: double each input in the model and see whether the time to the goal moves.** Realty Empire looked like a money problem. It was 36 to 38 new tenants a minute for the whole account (live); empty buildings bought with more money earned nothing. Letting the slow buildings first gave x5.14 instead of x4.68 income after 6 hours (calc).
- **The work of the script is a resource too.** Repairs (80 a minute) used all 20 actions a tick, so in 9 minutes there were 0 rebuilds and 1 buy while 220B lay there (live). Give each kind of work its own share of the calls and do the big ones first.
- **It moves.** Measure again after every reset and every big buy. Clicks limit the first minute of the toy game, the price of the rebirth the rest.
- **Averages lie when there was a burst.** The average said 253 tenants a minute, the median of the last five rounds 38 (live). Use the median, or the rate over the last whole minutes.

Sign that you are at the wrong place: a currency piles up that nobody spends, or an upgrade is bought and the measured pace stays the same.

## 4. Payback with measured rates

`payback = price x slow / promised gain`, with `slow = promised income / measured income`.

| what was promised | what it was | project |
|---|---|---|
| building pays back in 5 h | about 16 h, the game's own text leaves out tax (30% of the rent) and empty rooms | Realty Empire (live) |
| price of one opening | price per rune of the whole bulk: a "rich" zone was empty after one second | Rarity RNG (live) |
| our model of opened runes | the real account opened about 150 times as many | Rarity RNG (live) |
| gem timer 5 s (a guess) | 20 to 60 s | Rarity RNG (live) |

How to measure without fooling yourself:
- Only increases count, a spend is no loss of pace. A second with a drop or a jump is left out (`pace` ticker in `20_farm`).
- Whole stays, slow phases included, never the best second (section 8).
- Halve the sums now and then, so the last minutes count most.
- Before there are 10 s of data, use the formula. Afterwards never again.
- Test the measured number: the time shown for a goal must fit. A display that was wrong by 3x in 28 of 72 looks came from a growth factor trusted for too long (factor 4); trusted for only 1.5 times the seen time it was 6 of 72 (sim). `Logic.eta(have, need, rate, grow, seen)` does that.

## 5. Buy order

**Smallest `seconds until it can be paid + payback` first, affordable or not.** This one rule covers three cases that otherwise need special code: small things that would eat the money for the big one, small things that bring the big one closer, and the stop before a reset.

```lua
local buy, why, target, wait = Logic.nextBuy(list, have, { goal = rebirthPrice, rate = income })
-- why: "buy" now | "save" for target | "goal": only delays the reset | "none"
```

Toy game, time to the first rebirth (calc):

| rule | seconds |
|---|---|
| `nextBuy` with the goal | **606** (stops by itself at Speed 39, Value 28) |
| payback order, but goes on buying until the reset | 1665 |
| cheapest first | 1701 |
| nothing bought | 50000 |

All 2601 plans of the kind "buy up to these two levels, then save" were searched: the best one is the 606 s. The gap closes later: at the third rebirth everything is maxed on the way and the order brings 0.2%.

- **Payback against cheapest first in a real tycoon**: whole run of Become The CEO Tycoon 5h04 against 5h44 (calc).
- **No fixed payback limit.** In 6 hours the income of Realty Empire grew x1.15 with a limit of 4 h and x2.64 without one, from an early state x18.5 against x33.6 (calc). Money that lies there earns nothing, so a slow buy beats none. The only real limit is the end of the period (reset, end of play): `Logic.PLAN.most` in `80_brain`, 24 h as delivered. Raise it when the farm runs for days.
- **Income upgrades before new buildings was wrong**: x4.35 against x4.74 (calc). Put all kinds of buys in one list, never one kind before the other.
- **Leave out tiny buys when calls are the bottleneck.** A buy below 0.05% of the income cost nothing to skip and cut 1189 buys to 108. At 0.1% it already cost 15% (calc).
- **One owner for the money.** Two sections that both spend starve the bigger one: in Realty Empire upgrades took every dollar, so no building was ever bought (live). `Ctx.reserve(name, path, fn)` and `Ctx.canSpend(path, cost)` exist for this.
- **Trap, saving for ever**: the target moves away because something else spends or the income is less than thought. `80_brain` gives up on a target after twice the time it had thought.
- **Do not spend the goal currency just before it is checked.** Keeping it took the seventh Eclipse from 2:30 to 2:17 to 2:27 (sim).
- Side buys while saving: at most what pays back before the goal. Sawmill used 2% of the savings inside a 90 s window as a simple form of the same rule.

## 6. The early minutes and exponential growth

- **Growth multiplies, so the first minutes count double.** 500 cash at the start of the toy game save 51 s of 606, the same 500 at the end save 2 s (calc). In Realty Empire the same 6 hours were worth x33.6 for a small account and x2.64 for a grown one (calc), so a wrong rule costs the most at the start.
- **Upgrades must be bought within seconds after a reset.** In Rarity RNG the farm bought the upgrades of one reset only in the first 10 s after it. Other purchases took 15 s, so the window was missed and a round took 16 minutes; the one time it was caught the round took 4 (live). Make such a window end with the event ("until all are bought"), not with a time.
- **What is permanent and cheap comes first, even when its effect comes later.** One gem upgrade for 5400 gems that was left out cost 6527 s until the last tier (sim). A stand at the first pack before the automatic opening existed brought that feature forward from 35.5 to 27.8 minutes (sim, 5 seeds).
- **"Research first" is not a law.** Doing all quick research before anything else gave the same level after 3 hours (sim). Try such an idea in the model, then drop it.
- Estimate growing things with the logarithm: `t = ln(1 + grow x need / rate) / grow`. The plain division says 14 hours for the first rebirth of the toy game, it takes 10 minutes.

## 7. When to reset

**Compare the time to regain with the gain.** Until the income is back nothing is won, then it is `mult` times as much:

```
even after = regain x mult / (mult - 1)        reset when that is sooner than the end of the period
growing gain: the cycle with the largest ln(mult) / (regain + wait) wins
```

| case | regain | gain | even after |
|---|---|---|---|
| toy, first rebirth | 104 s | x1.5 | 5 min |
| toy, second | 187 s | x1.33 | 12 min |
| toy, third | 318 s | x1.25 | 27 min |
| any, 1% for ten minutes of climbing | 600 s | x1.01 | 17 h, so not now |

Measure `regain`, do not guess it: write down the income before the reset and take the time until it is back.

Small resets that are repeated (Rarity RNG, seconds until tier 9, sim):

| reset when it multiplies by | 1 | 2 | 5 | **10** | 100 | 1000 | 10000 |
|---|---|---|---|---|---|---|---|
| Mutation | 13094 | 12553 | 12034 | **11796** | 12093 | 12400 | 15883 |

- The curve is flat between x5 and x100 and steep outside. Find the flat part, then stop tuning.
- **Every reset has its own best factor.** Another one in the same game was best at x100000, a third between x0.5 and x2, and four times later was already 40% slower. Never copy the factor from one reset to the next.
- **A reset that wipes nothing you need is done at once**, even for a gain of 3%: 33861 s against 53491 s (sim).
- **Reset at once when money buys nothing any more** (`idle = true`), any gain is right then.
- Two resets due at once: one owner for all of them sends exactly one, else the second wipes the fresh money of the first. Collect what a reset wipes before it. More in `pitfalls.md`, "Resets and order of actions".
- New reset rules in Rarity RNG brought Tier 6 from 1:15 to 1:19 down to 0:55 to 1:03 (sim, 3 seeds each).

## 8. One character, one place at a time

Most games have more places than characters. Everything that needs the character competes for the same seconds, so give each place a time share and compare real times.

- **First ask what really needs the character.** Clicking, buying and most remotes do not: make them tickers, they go on during every trip. In Rarity RNG "Chi needs the pad" was wrong, it was paid everywhere (live). The version without that stay, with other repairs in it, ended the same two hours at 7.0e379 instead of 8.2e356 (sim).
- **Seconds until done, slow phases included.** `Logic.pickStand` takes the amount missing, the rate over whole stays and `slow` = time over all / time at full speed. A zone that is rich one minute in thirty is thirty times as slow as its best second.
- **Minimum stay and factor two.** Without them the farm changed place every 3 to 10 seconds (229 changes in 120 s in the test) and opened 2.4 runes a second instead of 18 (live). Stay 30 s and at least one full payout, then leave only for a place that is done in half the time. After the fix the two rarest runes of the area came in one stand of 43 and one of 12 minutes (live).
- **Go when it is rich, not when it is open.** Enter a place that uses up a stock with at least 60 s of stock (or enough for all that is missing there), leave under 2 s. The whole story and the test are in pitfall 3.
- **The richest first starves the rest.** The last rune of an area never came because its zone was rich too seldom. Rank by time to done, not by pace.
- **A place that fills while you are away is visited, not guarded.** The spore zone gave 38 drops in 4 s after a pause: 5.2e6 to 2.3e12 (live).
- **Some stays must not be broken.** An uninterrupted stand took roots from 2.32M to 50.31M, 18 decades for the main currency (live); a stay broken by trips needed 1795 s instead of 1215 s (sim). Trips that can wait ask `Ctx.holdStill()`.
- **A short stand with a big jump goes first.** One decade a minute or more for a few minutes beats every long stay: the sixth Eclipse 1:26 to 1:19 (sim). The same stand came 65 minutes late in the live game because the planner looked at one need only: 1.04e350 to 4.8e371 in 5 minutes.
- **Compare in decades a minute when numbers explode.** Two places looked alike by name, one gave +1.02 and the other +0.06 in 300 s.
- **Is something really coming in?** Nothing for 30 s: step off and on again, then leave the place alone for 5 minutes. The template measures it and logs "brings nothing".
- Travel is part of the price: about 3 s with a teleport, distance / 16 on foot. Two trips to the same corner are one trip.

Long fights are the same question. A dungeon that got 75%, 40% or 20% of the time led to 1:26, 1:28 and over 1:38 for the same goal (sim): give it much or leave it, and test both.

## 9. Potions and boosts

- **Only for the bottleneck, only while it runs.** A bulk potion (x3.5) kept for the long rune goal took it from 22 to 5 hours (calc). The same potion during a phase that waits for something else brings nothing.
- **A boost may help the next goal although it does nothing for this one.** Our rule "no bulk boost while only the number of openings counts" left 121 blueberries and 27 peppermints in the bag for hours (live), and the user asked why. Every rune also counted for the next milestone and the leaderboard. Using them there gave 3.5 times the runes for 1.4 % fewer openings (sim). Before a rule says "not here", list everything the boost raises, not only the current goal.
- **The one good reason to wait is that it would bring nothing right now**, for example when the price is per item and the money is gone: more bulk then opens the same amount. Ask how long the money covers the bigger price (`Ctx.packSecs` in Rarity RNG), and use the item from a quarter of its time on.
- **Do not hoard.** Saving potions from the start was slower than using them, and saving them for the end brought nothing when the stock was large enough anyway (4.24e9 against 3.98e9, sim).
- **But check that they are used at all.** At one late milestone none was drunk and the pace fell from 1.7T to 0.35T a minute (live).
- **Worth buying when `income > price / (seconds x extra share)`.** For the third gem potion that was 8.7 gems a second, for the fourth 55.6.
- **Measure once what a second one of the same kind does**: more strength or only more time. Dice used up early cost 2:41 h in one stage (4:04 instead of 1:23, sim), so look at the next two goals before using something rare.

## 10. Idle time, right waiting, cooldown rewards

- **"Nothing to do" is an error.** The job list needs a last entry that always has work, and the phase text says what the farm waits for. Log every idle stretch over 10 s with its reason.
- **An event that wakes the farm beats a fixed wait.** Wait with a condition (`Ctx.waitFor`) and a limit, never `task.wait(5)` after a call.
- **Waiting is right in exactly these cases**: the reset is closer than the payback of anything on the list; an uninterrupted stay; a refused action that rests (5 s, 30 s, 5 min); a price that comes sooner than a detour takes.
- **Cooldown and session rewards on the way.** They cost seconds and are worth the most when the income is smallest, so shortly before a reset they wait for the minute after it (`HOLD` in `20_farm`). 500 cash right after the first rebirth of the toy game save 34 s.
- **Late in a game they beat playing.** Sawmill: rejoining every 31 minutes for the session gift brought rebirth 40 from 7.9 to 4.0 days and rebirth 58 from 236 to 8.2 days; 8 hours of offline income per 10 minutes online made it 14 days (calc, not verified live). Look for such a reward in every slow game, and ask the user before the farm leaves and rejoins by itself.
- A kick for idling is lost time as well: without real input the client reconnected every 18 minutes (live). See `executor.md`.

## 11. After the end of the main path

The farm must not stop at the last reset. In Rarity RNG the counters stood still for 100 minutes after the end until "the missing rune that comes soonest" became a goal. In the minute after the next one was found, more runes were opened than in the whole game before (372.7B to 1.42T, live).

Order that worked, each as an ordinary goal with seconds until done:
1. **Things nobody has yet** (missing items, index, badges), soonest first. A milestone that is done within 4 hours may go before them. Missing runes fell from 4 to 1 in 3 hours (sim).
2. **Milestones with a reward** (total opened, total earned), as long as the reward multiplies something.
3. **Achievements** that come from normal play.
4. **Leaderboards**: the number the board counts, at the best measured pace. Check whether the board reads a total or a record, that changes the plan.
5. Nothing left: say "everything done", keep the pace of the main currency, and look again after a game update.

**No goal may have a horizon at the end.** With "only what takes less than 4 hours" the list was empty again as soon as everything was bought, although a milestone was 45 minutes away: the planner had its own state "everything done" that went before every other wish, so the farm rolled for 12 of 24 hours (sim, found by asking why the share of time at the useful place was 20 %). Play 24 hours from a finished account in the simulator and read the time per place.

## 12. Live measurement or constant from the simulator

| decide live, all the time | fix once with the simulator |
|---|---|
| income, slow, time to goal, which place, what to buy | reset factors, minimum stay, share of time for a dungeon, horizon |
| changes with account, luck, lag, updates | flat optimum, the same for every account |
| was wrong by 2x to 150x when typed in | loses 2 to 3% when ten times off (section 7) |

- **Live beats the simulator.** When they differ, repair the simulator first and throw the old tables away. A whole table about dungeon shares was void because the research never finished in the simulator.
- **Three seeds at least.** One goal took 31 to 41 minutes by luck alone; a 5% better result of one seed says nothing.
- **Change one thing at a time and keep the list of what brought nothing**, otherwise the next session tries it again. Rejected: quick research first, optional dungeon visits (7:15:39 against 7:12:09), potions saved for the end, an adaptive payback limit.
- **An adaptive rule needs a floor and a test at the edges.** The adaptive limit of Realty Empire (40 minutes) would have blocked all 150 rebuilds with 75 minutes of payback.
- Stall hunting: let the planner's choice play against every single alternative for 300 s. Three stalls were found like that (sim): 97 minutes against 320 s, "never in 24 hours" against 1215 s, and a stay broken by trips.

## 13. Checklist: is it really at maximum?

Look at numbers over ten minutes, not at the screen. The limits are rules of thumb, the direction is what counts:

| look at | right when | if not |
|---|---|---|
| calls the server counted / calls it could count | over 95%, none ignored | click ticker, `gap`, lag |
| measured income / promised income | 0.9 to 1.1 | the formula misses something (section 4) |
| time shown for the goal, now and 10 min ago | went down by about 10 min | rate or growth is wrong |
| money lying there | less than the price of the current target | nothing on the list, or two owners |
| time with phase "nothing to do" | 0 | last job missing |
| changes of place an hour | below 60 | minimum stay, `slow` |
| share of time on trips | below 5% | combine trips, tickers instead of jobs |
| seconds from a reset to the first upgrade | below 3 | buying window, order of jobs |
| income back after a reset | as fast as the calculation | upgrades late, boost forgotten |
| currencies that only grow | none, or known to be useless | an arrow is missing in the graph |
| each multiplier: how far from its cap | the cheapest open one is the target | section 2 |
| refused or unanswered calls | below 1% | `remotes.md` |
| potions left over at a goal | few | section 9 |
| errors, sections switched off | 0 | log |

Then ask the hard question once per phase: **which single change would make the goal come twice as fast?** If the model has an answer, the farm is not at maximum. If all alternatives lose, write down by how much and go on to the next phase.
