--!strict
-- Owns every player's money, owned entities and roll list. Clients only ask;
-- everything is checked here.
-- In memory only: rejoining starts over. To save it, load in `create` and save
-- in `release`; nothing else needs to change.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.ShopConfig)
local Commands = require(script.Parent.Commands)

local ShopService = {}

local states: { [Player]: Config.State } = {}

local entities: { [string]: Config.Entity } = {}
for _, entity in Config.Entities do
	assert(not entities[entity.Name], `ShopConfig has two entities called "{entity.Name}"`)
	entities[entity.Name] = entity
end

local function create(_player: Player): Config.State
	local state: Config.State = {
		Money = Config.StartMoney,
		Owned = {},
		RollList = { Protectors = {}, Hunters = {} },
	}
	for _, entity in Config.Entities do
		if entity.OwnedByDefault then
			table.insert(state.Owned, entity.Name)
			local list = state.RollList[entity.Tab]
			if Config.DefaultsInRollList and #list < Config.RollListLimits[entity.Tab] then
				table.insert(list, entity.Name)
			end
		end
	end
	return state
end

local function release(player: Player)
	states[player] = nil
end

-- The player's own table. Only this module may change it.
function ShopService.GetState(player: Player): Config.State
	local state = states[player]
	if not state then
		state = create(player)
		states[player] = state
	end
	return state
end

local function reply(player: Player, problem: string?): Config.Reply
	return { Ok = problem == nil, Error = problem, State = ShopService.GetState(player) }
end

-- `name` comes from the client and can be anything.
local function find(name: any): Config.Entity?
	return if typeof(name) == "string" then entities[name] else nil
end

function ShopService.Buy(player: Player, name: any): Config.Reply
	local state = ShopService.GetState(player)
	local entity = find(name)
	if not entity then
		return reply(player, "UnknownEntity")
	elseif table.find(state.Owned, entity.Name) then
		return reply(player, "AlreadyOwned")
	elseif state.Money < entity.Price then
		return reply(player, "NotEnoughMoney")
	end
	state.Money -= entity.Price
	table.insert(state.Owned, entity.Name)
	return reply(player)
end

-- Adds an entity to the player's roll list, or removes it.
function ShopService.SetEquipped(player: Player, name: any, equipped: any): Config.Reply
	local state = ShopService.GetState(player)
	local entity = find(name)
	if not entity then
		return reply(player, "UnknownEntity")
	elseif not table.find(state.Owned, entity.Name) then
		return reply(player, "NotOwned")
	end
	local list = state.RollList[entity.Tab]
	local index = table.find(list, entity.Name)
	if equipped == true and not index then
		if #list >= Config.RollListLimits[entity.Tab] then
			return reply(player, "ListFull")
		end
		table.insert(list, entity.Name)
	elseif equipped ~= true and index then
		table.remove(list, index)
	end
	return reply(player)
end

local function push(player: Player)
	local remote = ReplicatedStorage.Remotes:WaitForChild("ShopState") :: RemoteEvent
	remote:FireClient(player, ShopService.GetState(player))
end

-- Gives money (negative takes it) and tells the player's client.
function ShopService.AddMoney(player: Player, amount: number)
	local state = ShopService.GetState(player)
	state.Money = math.clamp(state.Money + amount, 0, Config.MaxMoney)
	push(player)
end

-- Takes `amount` if the player has that much, and tells their client. For
-- whatever else sells things for the same money (ArmoryService).
function ShopService.Spend(player: Player, amount: number): boolean
	local state = ShopService.GetState(player)
	if amount < 0 or amount ~= amount or state.Money < amount then
		return false
	end
	state.Money -= amount
	push(player)
	return true
end

function ShopService.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local getState = remotes:WaitForChild("ShopGetState") :: RemoteFunction
	local buy = remotes:WaitForChild("ShopBuy") :: RemoteFunction
	local setEquipped = remotes:WaitForChild("ShopSetEquipped") :: RemoteFunction
	local open = remotes:WaitForChild("ShopOpen") :: RemoteEvent

	getState.OnServerInvoke = function(player)
		return ShopService.GetState(player)
	end
	buy.OnServerInvoke = function(player, name)
		return ShopService.Buy(player, name)
	end
	setEquipped.OnServerInvoke = function(player, name, equipped)
		return ShopService.SetEquipped(player, name, equipped)
	end
	Players.PlayerRemoving:Connect(release)

	Commands.registerPublic(Config.Commands.Shop, function(player)
		open:FireClient(player)
	end)
	Commands.register(Config.Commands.Money, function(player, args)
		local amount = tonumber(args[1])
		-- The last check is for NaN.
		if not amount or math.abs(amount) > Config.MaxMoney or amount ~= amount then
			print(`[Shop] use {Config.Commands.Money} <amount>, up to {Config.MaxMoney}`)
			return
		end
		ShopService.AddMoney(player, math.round(amount))
		print(`[Shop] {player.Name} now has ${ShopService.GetState(player).Money}`)
	end)
end

return ShopService
