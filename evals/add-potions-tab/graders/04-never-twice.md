---
type: llm
focus: trace
weight: 1
---

The code reads PotionEnds_<Name> against server time and does not send UsePotion for a potion that is still running, and it does not send again in every tick when the server gives no answer or says no.
