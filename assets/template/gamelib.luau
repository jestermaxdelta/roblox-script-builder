--[[ Everything the bench knows about THIS game. A fresh project has the toy game here, the same file as tests/toy/gamelib.luau: the example
	to copy. Replace this one and the folder game/ for a new game, never the one in tests/toy/. The place id comes from the GAME line.
	G.build(w)    puts the game's things into a fake world: stats, remotes, pads
	G.paths       the same path names as Ctx.val: { get, set } on the server state. T.world{ set = { ["stats/cash"] = 5 } } uses them
	G.new(), G.handle(state, name, args, now, pos)   the server's rules without any Roblox object, for the simulator and for tests
	G.live(w)     not needed by the toy game: what the server does by itself (machines, pads one stands on). references/testing.md, section 2
	G.config()    the game's real Config module without a world, for tests of pure logic ]]
local roblox = require("@lune/roblox")
local F = require("./fakelib")
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local G = { signal = F.signal, void = F.void }

G.DUMP = F.here() .. "game" -- manifest.json and the sources of the dumped modules
G.SPAWN = Vector3.new(0, 5, 0)
G.PADS = { Rebirth = Vector3.new(60, 1, 0), Daily = Vector3.new(0, 1, 60) }
G.REACH = 10 -- studs
-- remotes that cost real money or must never be sent for another reason. T.done fails when any world sent one
G.NEVER = { "BuyGems" }
-- modules that cannot run on the bench (network library, data service): G.STUBS["Packages/Net"] = function(inst) return stand-in end
G.STUBS = {}

-- the server's rules -----------------------------------------------------------------------------------------------------
local config
function G.config()
	if not config then
		local space = F.space()
		local root = space.new("ReplicatedStorage")
		config = F.modules({ dump = F.dump(G.DUMP), space = space, roots = { ReplicatedStorage = root }, env = F.types(), stubs = G.STUBS }).mod("Shared/Config")
	end
	return config
end
function G.new()
	return { cash = 0, rebirths = 0, Speed = 0, Value = 0, dailyAt = 0, counted = 0, ignored = 0 }
end
function G.price(name, level)
	local u = G.config().Upgrades[name]
	return u.base * u.growth ^ level
end
function G.rebirthPrice(rebirths) return G.config().Rebirth.base * G.config().Rebirth.growth ^ rebirths end
function G.pay(s) return (1 + s.Value) * (1 + G.config().Rebirth.bonus * s.rebirths) end -- cash of one click
function G.clickCap(s) return 2 + 0.2 * s.Speed end -- clicks a second that count
local function near(pos, pad) return pos ~= nil and (pos - G.PADS[pad]).Magnitude <= G.REACH end
local RULES = {
	Click = function(s, _, now)
		-- a filled bucket: at most one second of clicks may come at once, the rest is dropped without a word like on a real server
		local cap = G.clickCap(s)
		s.tokens = math.min(cap, (s.tokens or cap) + (now - (s.tokenAt or now)) * cap)
		s.tokenAt = now
		if s.tokens < 1 - 1e-6 then s.ignored += 1 return end
		s.tokens -= 1
		s.counted += 1
		s.cash += G.pay(s)
	end,
	BuyUpgrade = function(s, args)
		local name = args[1]
		local u = G.config().Upgrades[name]
		if not u or s[name] >= u.max then return false end
		local price = G.price(name, s[name])
		if s.cash < price then return false end
		s.cash -= price
		s[name] += 1
		return true
	end,
	Rebirth = function(s, _, _, pos)
		if not near(pos, "Rebirth") or s.cash < G.rebirthPrice(s.rebirths) then return false end
		s.cash, s.Speed, s.Value = 0, 0, 0
		s.rebirths += 1
		return true
	end,
	ClaimDaily = function(s, _, now, pos)
		if not near(pos, "Daily") or now - s.dailyAt < G.config().Daily.cooldown then return end
		s.dailyAt = now
		s.cash += G.config().Daily.reward
	end,
}
-- one message at the server. now = server time in seconds, pos = Vector3 of the character or nil. Returns what the remote answers
function G.handle(s, name, args, now, pos)
	local rule = RULES[name]
	if rule then return rule(s, args or {}, now, pos) end
	return nil
end

-- the game in a fake world -----------------------------------------------------------------------------------------------
G.paths = {
	["stats/cash"] = "cash", ["stats/rebirths"] = "rebirths", ["upgrades/Speed"] = "Speed", ["upgrades/Value"] = "Value", ["daily/at"] = "dailyAt",
}
function G.build(w)
	local s = G.new()
	w.state = s
	local remotes = w.inst("Folder", "Remotes", w.replicated)
	w.remote("RemoteEvent", "Click", remotes)
	w.remote("RemoteFunction", "BuyUpgrade", remotes)
	w.remote("RemoteFunction", "Rebirth", remotes)
	w.remote("RemoteEvent", "ClaimDaily", remotes)
	w.remote("RemoteEvent", "BuyGems", remotes)
	local stats = w.inst("Folder", "leaderstats", w.player)
	local cash = w.inst("NumberValue", "Cash", stats, { Value = 0 })
	local rebirths = w.inst("NumberValue", "Rebirths", stats, { Value = 0 })
	w.part("Baseplate", w.workspace, 0, -1, 0, 400, 2, 400)
	local pads = w.inst("Folder", "Pads", w.workspace)
	for name, at in G.PADS do w.part(name, pads, at.X, at.Y, at.Z, 8, 1, 8) end
	-- w.push() shows the server state to the client. The bench calls it after every handled message and after w.set
	function w.push()
		cash.Value, rebirths.Value = s.cash, s.rebirths
		w.player:SetAttribute("Upgrade_Speed", s.Speed)
		w.player:SetAttribute("Upgrade_Value", s.Value)
		w.player:SetAttribute("DailyAt", s.dailyAt)
	end
	w.push()
end
function G.set(w, path, v)
	local key = assert(G.paths[path], "gamelib.luau: no path " .. tostring(path))
	w.state[key] = v
	w.push()
end
function G.get(w, path) return w.state[assert(G.paths[path], "gamelib.luau: no path " .. tostring(path))] end
-- a message of the script reaches the server (only in worlds with server = true)
function G.server(w, name, args)
	local r = G.handle(w.state, name, args, w.time(), w.root and w.root.Position)
	w.push()
	return r
end
return G
