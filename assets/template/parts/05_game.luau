--[[ The adapter: the only file that knows where the game keeps its data and how its client talks to the server.
	A new project replaces the numbered blocks. All other parts use Ctx.val / Ctx.watch / Ctx.fire / Ctx.ask / Ctx.pad and stay as they are.
	If this part fails while loading, the script does not start and says why in the status file. ]]
do
	-- 1. the game's own modules. Use its price tables and formulas, never typed copies: they stay right after an update
	Ctx.Game.Config = require(Ctx.need(Ctx.need(ReplicatedStorage, "Shared"), "Config"))

	-- 2. reading: path -> the instance that holds the value, plus the attribute name when it is an attribute
	Ctx.need(LocalPlayer, "leaderstats") -- comes some seconds after joining. Before it is there every value looks like a new account
	local STATS = { cash = "Cash", rebirths = "Rebirths" }
	local function source(path)
		local group, key = path[1], path[2]
		if group == "stats" then
			local folder = LocalPlayer:FindFirstChild("leaderstats")
			return folder and folder:FindFirstChild(STATS[key] or key), nil
		elseif group == "upgrades" then
			return LocalPlayer, "Upgrade_" .. key
		elseif group == "daily" and key == "at" then
			return LocalPlayer, "DailyAt"
		end
		return nil, nil
	end
	local split = {} -- "stats/cash" -> { "stats", "cash" }
	local function parts(path)
		if type(path) == "table" then
			return path
		end
		split[path] = split[path] or string.split(path, "/")
		return split[path]
	end
	function Ctx.val(path, default)
		local inst, attribute = source(parts(path))
		local v = nil
		if inst then
			v = if attribute then inst:GetAttribute(attribute) else inst.Value
		end
		if v == nil then
			return default
		end
		return v
	end
	function Ctx.watch(path, fn) -- fn(value) on every change: a connection instead of a loop. Ends at unload
		local inst, attribute = source(parts(path))
		if not inst then
			return nil
		end
		local signal = if attribute then inst:GetAttributeChangedSignal(attribute) else inst.Changed
		return Ctx.bind(signal, function()
			Ctx.try("watch " .. Ctx.key(path), function()
				fn(Ctx.val(path))
			end)
		end)
	end
	-- the main currency: 10_core measures its pace. resets = a counter that goes up when a reset takes the money; leave it out when there is none
	Ctx.MONEY = { path = { "stats", "cash" }, label = "Cash", resets = { "stats", "rebirths" } }
	-- Ctx.premium["stats/gems"] = true                         -- a currency sold for Robux: Ctx.canSpend always says no

	-- 3. server calls. Only what the game's own client sends, with the same arguments, not faster than a player can make it happen.
	--    Seen in the dump and never to be added: BuyGems (a purchase), plus everything with Robux, passes, groups, telemetry, admin.
	local ALLOW = {
		Click = { gap = 0.05, proof = { "stats", "cash" } },
		BuyUpgrade = { ask = true, gap = 0.1 }, -- (name) -> boolean
		Rebirth = { ask = true, gap = 1 }, -- () -> boolean
		ClaimDaily = { gap = 5, proof = { "daily", "at" } },
	}
	local Remotes = Ctx.need(ReplicatedStorage, "Remotes")
	local found, deadline = {}, os.clock() + 10
	for name in ALLOW do
		found[name] = Remotes:WaitForChild(name, math.max(0.1, deadline - os.clock()))
		if not found[name] then -- an event that ended, a renamed remote: only what uses it stops working
			ALLOW[name] = nil
			table.insert(Ctx.stats.missing, name)
		end
	end
	if #Ctx.stats.missing > 0 then
		Ctx.log("the game changed, missing: " .. table.concat(Ctx.stats.missing, ", "))
	end
	Ctx.allow(ALLOW, {
		fire = function(name, ...)
			found[name]:FireServer(...)
		end,
		ask = function(name, ...)
			return found[name]:InvokeServer(...)
		end,
	})

	-- 4. places
	function Ctx.findPad(id)
		local pads = Workspace:FindFirstChild("Pads")
		return pads and pads:FindFirstChild(id)
	end
	Ctx.padReach = 10 -- the server checks a distance. Leave it nil when a pad works by touch: then Ctx.onPad takes the turned box of the part
	Ctx.PLACES = { -- for the Teleports tab: a position or a pad
		{ title = "Spawn", at = Vector3.new(0, 5, 0) },
		{ title = "Rebirth pad", pad = "Rebirth" },
		{ title = "Daily pad", pad = "Daily" },
	}

	-- 5. what the report calls progress and how it sees that a request worked. All fields: top of 90_report
	Ctx.REPORT = {
		money = { { name = "Cash", path = { "stats", "cash" } } },
		marks = {
			{ name = "Rebirth", path = { "stats", "rebirths" }, run = true },
			{ name = "Speed", path = { "upgrades", "Speed" }, step = 10 },
			{ name = "Value", path = { "upgrades", "Value" }, step = 10 },
		},
		requests = {
			Click = "change stats/cash",
			BuyUpgrade = { change = "up upgrades/{1}", by = 1, price = function(name)
				local u = Ctx.Game.Config.Upgrades[name]
				return u and u.base * u.growth ^ Ctx.num({ "upgrades", name }), { "stats", "cash" }
			end },
			Rebirth = "up stats/rebirths",
			ClaimDaily = "change daily/at",
		},
		record = { { "stats", "cash" }, { "stats", "rebirths" }, { "upgrades", "Speed" }, { "upgrades", "Value" }, { "daily", "at" } }, -- the start state for the simulator
	}

	-- 6. optional hooks, nil here:
	-- Ctx.zoneTeleport = function(zone, location) ... return true end   the game's own teleport, used for trips over Ctx.FAR studs
	-- Ctx.resetFlag = function() return boolean end                     the game's "a reset is running" flag: nothing is bought meanwhile
	-- Ctx.Big = { lg =, num =, gte = }                                  amounts beyond 1e308, see variant B
end

--[==[ VARIANT B: a packet module, a client data store and a big-number module. This is how Rarity RNG works; test_core runs this text
against stand-ins. Replace blocks 1 to 3 above with it and put in the names of your game.
do
	-- 1. modules. Without one of the first three nothing works, so an error here is right: the script stops and says why
	local Packages = Ctx.need(ReplicatedStorage, "Packages")
	local Packets = require(Ctx.need(Packages, "Packets"))
	local Bignum = require(Ctx.need(Packages, "Bignum"))
	local client = require(Ctx.need(ReplicatedStorage, "Data")).client -- client.stats.cash() returns the live value
	local Features = Ctx.need(Ctx.need(ReplicatedStorage, "Shared"), "Features")
	for _, name in { "Upgrades", "Resets" } do -- the rest may be missing: only the sections that use it are switched off then
		local ok, m = pcall(function()
			return require(Ctx.need(Features, name, 10))
		end)
		if ok and m ~= nil then
			Ctx.Game[name] = m
		else
			table.insert(Ctx.stats.missing, name)
		end
	end

	-- 2. reading. x() returns the table or value below x, x[key] the next node. Look with x() before you index: asking such a store
	--    for a key that is not there throws, and an account that never used a feature has no key for it
	local function walk(x, path)
		for _, key in path do
			local raw = x()
			if type(raw) ~= "table" then
				return nil
			end
			if raw[key] == nil then
				key = tonumber(key) or key
				if raw[key] == nil then
					return nil
				end
			end
			x = x[key]
		end
		return x
	end
	local split = {}
	function Ctx.node(path) -- the live value object or nil
		if type(path) ~= "table" then
			split[path] = split[path] or string.split(path, "/")
			path = split[path]
		end
		local ok, node = pcall(walk, client, path)
		return ok and node or nil
	end
	function Ctx.val(path, default)
		local node = Ctx.node(path)
		if node == nil then
			return default
		end
		local ok, v = pcall(node)
		if ok and v ~= nil then
			return v
		end
		return default
	end
	Ctx.MONEY = { path = { "stats", "cash" }, label = "Cash" } -- no `resets`: here several different resets take the cash, so 10_core goes by the fall
	Ctx.premium["items/ruby"] = true
	Ctx.Big = {
		lg = function(v)
			return Bignum.gt(v, 0) and Bignum.toNumber(Bignum.log10(v)) or -math.huge
		end,
		num = function(v)
			return Bignum.toNumber(Bignum.toBN(v))
		end,
		gte = Bignum.gte,
	}

	-- 3. server calls: "namespace.packet", and "main.kind" for the one packet that carries many kinds
	local function paid(...) -- the same packet buys with coins or, with one more field, with premium currency
		for _, p in { ... } do
			if type(p) == "table" and (p.rubies or p.withRobux or p.currency ~= nil or p.productId ~= nil or paid(p.data)) then
				return "it would cost Robux or premium currency"
			end
		end
		return nil
	end
	Ctx.allow({
		["main.rebirthReset"] = { gap = 0.5, check = paid, proof = { "stats", "rebirth" } },
		["merchants.requestPurchase"] = { gap = 0.3, check = paid },
		["merchants.stock"] = { ask = true, gap = 1, check = paid },
	}, {
		fire = function(name, payload)
			local ns, packet = string.match(name, "^(%w+)%.(%w+)$")
			if ns == "main" then
				Packets.clientRemotes.packets.main.send({ type = packet, data = payload })
			else
				Packets[ns].packets[packet].send(payload)
			end
		end,
		ask = function(name, payload)
			local ns, query = string.match(name, "^(%w+)%.(%w+)$")
			return Packets[ns].queries[query].invoke(payload)
		end,
	})
end
]==]
