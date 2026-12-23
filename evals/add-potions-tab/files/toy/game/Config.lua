-- ReplicatedStorage.Shared.Config of the toy game, as a dump would hold it
return {
	Upgrades = {
		Speed = { base = 10, growth = 1.15, max = 50 },
		Value = { base = 25, growth = 1.2, max = 50 },
	},
	Rebirth = { base = 1e5, growth = 10, bonus = 0.5 },
	Daily = { cooldown = 86400, reward = 500 },
	Potions = {
		Cash = { boost = 2, duration = 300 },
		Speed = { boost = 1.5, duration = 300 },
		Mega = { boost = 5, duration = 120 },
	},
}
