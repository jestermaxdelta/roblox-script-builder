---
type: llm
focus: trace
weight: 1
---

The state paths of the potions and the remote are added in toy/parts/05_game.luau (Ctx.val and the ALLOW list), and the new part reaches the server only through Ctx.ask or Ctx.fire. It does not call InvokeServer or FireServer itself.
