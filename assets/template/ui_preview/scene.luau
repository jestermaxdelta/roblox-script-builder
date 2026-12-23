-- The moment the pictures show. Replace this per game: a start in the middle of the game, so that numbers have a normal length and goals are half done.
-- set takes the paths of Ctx.val. The flat content of a real <slug>_state.json fits here as well: set = serde.decode("json", fs.readFile(...))
return {
	seconds = 240, -- of play before the first picture, against the test server of gamelib.luau
	set = { ["stats/cash"] = 1840, ["stats/rebirths"] = 3, ["upgrades/Speed"] = 14, ["upgrades/Value"] = 21 },
	history = { -- lines of <slug>_history.txt, for "Last milestones"
		"2026-12-22 21:12:09 | rebirth 1 | rebirth 1 | Cash 0",
		"2026-12-23 04:30:32 | rebirth 2 | rebirth 2 + Speed 20 | Cash 1.04M",
		"2026-12-23 05:02:51 | rebirth 3 | rebirth 3 | Cash 12.1M",
	},
	profiles = { "Night", "Long weekend away" }, -- saved profiles, so that their rows are seen too
	news = { { "Rebirth 4 reached", "good" }, { "Speed is at level 20", "info" }, { "2 errors in the last 10 minutes", "warn" } }, -- messages of the picture "small"
}
