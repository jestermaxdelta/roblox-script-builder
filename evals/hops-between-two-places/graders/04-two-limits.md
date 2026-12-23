---
type: llm
focus: trace
weight: 1
---

The new code in digger/parts/80_brain.luau uses two different limits: the cash needed to go to the CrystalCave is clearly higher (enough for many full swings, or for all crystals still missing) than the cash below which it leaves again. A fix that only adds a waiting time or a minimum stay does not pass.
