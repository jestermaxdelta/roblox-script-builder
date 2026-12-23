--<<PURE
-- the tabs of the toy game: they replace those of 01_logic in the tests of the engine, so that a project can change its own
Logic.TABS = {
	{ "Main", { "Home", "Home", "What the farm does right now" }, { "Progress", "Progress", "How far you are and what comes next" } },
	{
		"Farm",
		{ "Farming", "Farming", "The main switches" },
		{ "Upgrades", "Upgrades", "What the farm buys by itself" },
		{ "Resets", "Resets", "When the farm does a rebirth" },
		{ "Rewards", "Rewards", "Free rewards the farm collects" },
	},
	{
		"Tools",
		{ "Teleports", "Teleports", "Go anywhere with one click" },
		{ "Player", "Player", "Speed, jump, flying and more" },
		{ "Visuals", "Visuals", "More FPS and less on the screen" },
		{ "Server", "Server", "Rejoin, change server, notifications" },
	},
	{
		"Script",
		{ "Interface", "Interface", "Theme, size and keys of this panel" },
		{ "Profiles", "Profiles", "Save, load and reset your settings" },
		{ "Log", "Log", "Everything the farm did" },
	},
}
--PURE>>
