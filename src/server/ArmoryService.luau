--!strict
-- Owns every player's survivor armory: the items they own and their equipped
-- loadout. Clients only ask; everything is checked here. Items are paid with
-- the shop's money (ShopService.Spend).
-- In memory only, like the shop: rejoining starts over. To save it, load in
-- `create` and save in `release`; nothing else needs to change.
-- ArmoryService.Open(player) opens the menu on their screen: for /survivor now,
-- and later for a ProximityPrompt on an NPC or a workbench.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.ArmoryConfig)
local Commands = require(script.Parent.Commands)
local ShopService = require(script.Parent.ShopService)

local ArmoryService = {}

local states: { [Player]: Config.State } = {}

local items: { [string]: Config.Item } = {}
for _, item in Config.Items do
	assert(not items[item.Id], `ArmoryConfig has two items with the Id "{item.Id}"`)
	assert(Config.Types[item.Type], `ArmoryConfig item "{item.Id}" has an unknown Type "{item.Type}"`)
	items[item.Id] = item
end

local slots: { [string]: Config.Slot } = {}
for _, slot in Config.Slots do
	assert(not slots[slot.Id], `ArmoryConfig has two slots with the Id "{slot.Id}"`)
	assert(Config.Types[slot.Type], `ArmoryConfig slot "{slot.Id}" has an unknown Type "{slot.Type}"`)
	slots[slot.Id] = slot
end

local function create(_player: Player): Config.State
	local state: Config.State = { Owned = {}, Loadout = {} }
	for _, item in Config.Items do
		if item.OwnedByDefault and not item.ComingSoon then
			table.insert(state.Owned, item.Id)
		end
	end
	for slotId, itemId in Config.StartLoadout do
		local slot, item = slots[slotId], items[itemId]
		if slot and item and item.Type == slot.Type and table.find(state.Owned, itemId) then
			state.Loadout[slotId] = itemId
		end
	end
	return state
end

local avatars: { [Player]: Model } = {}
local building: { [Player]: boolean } = {}

local function release(player: Player)
	states[player] = nil
	local avatar = avatars[player]
	if avatar then
		avatar:Destroy()
		avatars[player] = nil
	end
	building[player] = nil
end

-- The player's own table. Only this module may change it.
function ArmoryService.GetState(player: Player): Config.State
	local state = states[player]
	if not state then
		state = create(player)
		states[player] = state
	end
	return state
end

-- What's in each slot, for the gameplay that will use it: slot id -> item.
function ArmoryService.GetLoadout(player: Player): { [string]: Config.Item }
	local loadout = {}
	for slotId, itemId in ArmoryService.GetState(player).Loadout do
		loadout[slotId] = items[itemId]
	end
	return loadout
end

local function reply(player: Player, problem: string?): Config.Reply
	return { Ok = problem == nil, Error = problem, State = ArmoryService.GetState(player) }
end

-- `id` comes from the client and can be anything.
local function findItem(id: any): Config.Item?
	return if typeof(id) == "string" then items[id] else nil
end

function ArmoryService.Buy(player: Player, id: any): Config.Reply
	local state = ArmoryService.GetState(player)
	local item = findItem(id)
	if not item then
		return reply(player, "UnknownItem")
	elseif item.ComingSoon then
		return reply(player, "ComingSoon")
	elseif table.find(state.Owned, item.Id) then
		return reply(player, "AlreadyOwned")
	elseif not ShopService.Spend(player, item.Price) then
		return reply(player, "NotEnoughMoney")
	end
	table.insert(state.Owned, item.Id)
	return reply(player)
end

-- Puts an owned item in a slot of its type, or empties the slot when `id` is nil.
function ArmoryService.Equip(player: Player, slotId: any, id: any): Config.Reply
	local state = ArmoryService.GetState(player)
	local slot = if typeof(slotId) == "string" then slots[slotId] else nil
	if not slot then
		return reply(player, "UnknownSlot")
	end
	if id == nil then
		state.Loadout[slot.Id] = nil
		return reply(player)
	end
	local item = findItem(id)
	if not item then
		return reply(player, "UnknownItem")
	elseif item.Type ~= slot.Type then
		return reply(player, "WrongSlot")
	elseif item.ComingSoon then
		return reply(player, "ComingSoon")
	elseif not table.find(state.Owned, item.Id) then
		return reply(player, "NotOwned")
	end
	if Config.Types[item.Type].Unique then
		for otherSlot, otherItem in state.Loadout do
			if otherSlot ~= slot.Id and otherItem == item.Id then
				return reply(player, "AlreadyEquipped")
			end
		end
	end
	state.Loadout[slot.Id] = item.Id
	return reply(player)
end

-- Sends the player's state to their client, after a change it didn't ask for.
function ArmoryService.Push(player: Player)
	local remote = ReplicatedStorage.Remotes:WaitForChild("ArmoryState") :: RemoteEvent
	remote:FireClient(player, ArmoryService.GetState(player))
end

-- Opens the armory on the player's screen.
function ArmoryService.Open(player: Player)
	local remote = ReplicatedStorage.Remotes:WaitForChild("ArmoryOpen") :: RemoteEvent
	remote:FireClient(player)
end

-- The player's own Roblox avatar, built once on the server (clients can't build
-- one from a HumanoidDescription). It's kept in a disabled ScreenGui in their
-- PlayerGui, so only their client gets a copy; the menu clones it.
local function buildAvatar(player: Player): Model?
	local ok, found = pcall(Players.GetHumanoidDescriptionFromUserIdAsync, Players, player.UserId)
	-- Test players in Studio have no avatar: they get the default one.
	local description: HumanoidDescription = if ok then found else Instance.new("HumanoidDescription")
	local built, model = pcall(Players.CreateHumanoidModelFromDescriptionAsync, Players, description, Config.Avatar.RigType)
	if not built then
		warn(`[Armory] couldn't build the avatar of {player.Name}: {model}`)
		return nil
	end
	for _, object in model:GetDescendants() do
		-- The Animate and Health scripts would run on the client once they're in PlayerGui.
		if object:IsA("LuaSourceContainer") then
			object:Destroy()
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = true
	end
	model.Name = "Avatar"

	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		model:Destroy()
		return nil
	end
	local holder = Instance.new("ScreenGui")
	holder.Name = "ArmoryAvatar"
	holder.Enabled = false
	holder.ResetOnSpawn = false
	model.Parent = holder
	holder.Parent = playerGui
	return model
end

function ArmoryService.GetAvatar(player: Player): Model?
	while building[player] do
		task.wait()
	end
	local avatar = avatars[player]
	if avatar and avatar.Parent then
		return avatar
	end
	building[player] = true
	local model = buildAvatar(player)
	building[player] = nil
	if model and player.Parent then
		avatars[player] = model
		return model
	end
	return nil
end

function ArmoryService.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local getState = remotes:WaitForChild("ArmoryGetState") :: RemoteFunction
	local buy = remotes:WaitForChild("ArmoryBuy") :: RemoteFunction
	local equip = remotes:WaitForChild("ArmoryEquip") :: RemoteFunction
	local avatar = remotes:WaitForChild("ArmoryAvatar") :: RemoteFunction

	getState.OnServerInvoke = function(player)
		return ArmoryService.GetState(player)
	end
	buy.OnServerInvoke = function(player, id)
		return ArmoryService.Buy(player, id)
	end
	equip.OnServerInvoke = function(player, slotId, id)
		return ArmoryService.Equip(player, slotId, id)
	end
	avatar.OnServerInvoke = function(player)
		return ArmoryService.GetAvatar(player)
	end
	Players.PlayerRemoving:Connect(release)

	Commands.register(Config.Commands.Open, function(player)
		ArmoryService.Open(player)
	end)
end

return ArmoryService
