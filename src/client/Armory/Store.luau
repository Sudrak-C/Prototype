--!strict
-- The client's copy of the player's armory, and the only place that asks the
-- server for anything about it. The server decides; its answer replaces the
-- copy. Money is the shop's (Shop.Store).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmoryConfig"))
local ShopStore = require(script.Parent.Parent.Shop.Store)

local Store = {}

-- Until the server has answered.
local state: Config.State = { Owned = {}, Loadout = {} }
local listeners: { [() -> ()]: boolean } = {}
local busy = false -- one request at a time, so a double click can't ask twice

local remotes: Instance

local items: { [string]: Config.Item } = {}
for _, item in Config.Items do
	items[item.Id] = item
end

local function set(new: any)
	if typeof(new) ~= "table" or typeof(new.Owned) ~= "table" or typeof(new.Loadout) ~= "table" then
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
-- ArmoryUiConfig.Messages (nil if it was ignored).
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

function Store.item(id: string): Config.Item?
	return items[id]
end

function Store.owns(item: Config.Item): boolean
	return table.find(state.Owned, item.Id) ~= nil
end

function Store.canAfford(item: Config.Item): boolean
	return ShopStore.get().Money >= item.Price
end

-- The item in a slot, or nil.
function Store.equipped(slotId: string): Config.Item?
	local id = state.Loadout[slotId]
	return if id then items[id] else nil
end

-- The first slot other than `except` that holds `item`, or nil.
function Store.slotOf(item: Config.Item, except: string?): string?
	for _, slot in Config.Slots do
		if slot.Id ~= except and state.Loadout[slot.Id] == item.Id then
			return slot.Id
		end
	end
	return nil
end

function Store.buy(item: Config.Item): (boolean, string?)
	return request("ArmoryBuy", item.Id)
end

-- nil empties the slot.
function Store.equip(slotId: string, item: Config.Item?): (boolean, string?)
	return request("ArmoryEquip", slotId, if item then item.Id else nil)
end

-- The player's avatar from the server (ArmoryService), or nil. Yields.
function Store.avatar(): Model?
	local model = invoke("ArmoryAvatar")
	return if typeof(model) == "Instance" and model:IsA("Model") then model else nil
end

-- Calls fn after every change, the money included. Returns a function that
-- stops it.
function Store.onChange(fn: () -> ()): () -> ()
	listeners[fn] = true
	local stopMoney = ShopStore.onChange(fn)
	return function()
		listeners[fn] = nil
		stopMoney()
	end
end

-- Call once, after Shop.Store.init().
function Store.init()
	remotes = ReplicatedStorage:WaitForChild("Remotes")
	local changed = remotes:WaitForChild("ArmoryState") :: RemoteEvent
	changed.OnClientEvent:Connect(set)
	task.spawn(function()
		set(invoke("ArmoryGetState"))
	end)
end

return Store
