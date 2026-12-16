--!strict
-- The client's copy of the player's shop state, and the only place that asks
-- the server for anything. The server decides; its answer replaces the copy.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShopConfig"))

local Store = {}

-- Until the server has answered.
local state: Config.State = { Money = 0, Owned = {}, RollList = { Protectors = {}, Hunters = {} } }
local listeners: { [() -> ()]: boolean } = {}
local busy = false -- one request at a time, so a double click can't ask twice

local remotes: Instance

local function set(new: any)
	if typeof(new) ~= "table" then
		return
	end
	state = new
	for listener in table.clone(listeners) do
		listener()
	end
end

-- Returns nil if the server couldn't be reached.
local function invoke(name: string, ...: any): any
	local remote = remotes:WaitForChild(name) :: RemoteFunction
	local ok, answer = pcall(remote.InvokeServer, remote, ...)
	return if ok then answer else nil
end

-- Waits for the answer. Returns whether it worked, and if not, a key of
-- ShopUiConfig.Messages (nil if it was ignored).
local function request(name: string, ...: any): (boolean, string?)
	if busy then
		return false, nil
	end
	busy = true
	local reply: Config.Reply? = invoke(name, ...)
	busy = false
	if typeof(reply) ~= "table" then
		return false, "Failed"
	end
	set(reply.State)
	return reply.Ok, reply.Error
end

function Store.get(): Config.State
	return state
end

function Store.owns(entity: Config.Entity): boolean
	return table.find(state.Owned, entity.Name) ~= nil
end

function Store.inRollList(entity: Config.Entity): boolean
	return table.find(state.RollList[entity.Tab], entity.Name) ~= nil
end

function Store.canAfford(entity: Config.Entity): boolean
	return state.Money >= entity.Price
end

function Store.buy(entity: Config.Entity): (boolean, string?)
	return request("ShopBuy", entity.Name)
end

function Store.setEquipped(entity: Config.Entity, equipped: boolean): (boolean, string?)
	return request("ShopSetEquipped", entity.Name, equipped)
end

-- Calls fn after every change. Returns a function that stops it.
function Store.onChange(fn: () -> ()): () -> ()
	listeners[fn] = true
	return function()
		listeners[fn] = nil
	end
end

-- Call once.
function Store.init()
	remotes = ReplicatedStorage:WaitForChild("Remotes")
	local changed = remotes:WaitForChild("ShopState") :: RemoteEvent
	changed.OnClientEvent:Connect(set)
	task.spawn(function()
		set(invoke("ShopGetState"))
	end)
end

return Store
