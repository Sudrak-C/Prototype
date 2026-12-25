--!strict
-- The Survivor's consumables: up to three slots, one use each. An item is taken in
-- the hand, and used by holding its key for its UseSeconds. The client only says
-- what it wants; what's in the hand, the time and the effect are decided here.
-- Letting go, being hit or stunned, another item, dying, a lever or the heli stop
-- it, and then the item isn't used up. What each does is its `Use` in ArmoryConfig.
--   ItemRequest (client -> server)   ("Hold", slot?) nil = put it away
--                                    ("Start", slot) | ("Stop")
--   ItemRequest (server -> client)   ("Refused", slot) | ("Perk", perkId), SurvivorKit's
--   Effects (server -> everyone)     ("Healed", character, itemId)
--   player attributes                listed in shared/SurvivorUiConfig
--   character attribute UsingItem    no sprinting meanwhile (server/Sprint)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ArmoryConfig = require(ReplicatedStorage.Shared.ArmoryConfig)
local UiConfig = require(ReplicatedStorage.Shared.SurvivorUiConfig)
local Targets = require(ReplicatedStorage.Shared.Targets)
local Buffs = require(script.Parent.Parent.Combat.Buffs)
local Damage = require(script.Parent.Parent.Combat.Damage)
local Movement = require(script.Parent.Parent.Combat.Movement)
local Status = require(script.Parent.Parent.Combat.Status)
local Sprint = require(script.Parent.Parent.Sprint)
local Pings = require(script.Parent.Pings)

type Bag = {
	player: Player,
	char: Model,
	items: { [number]: ArmoryConfig.Item }, -- by slot; empty slots are left out
	used: { [number]: boolean },
	perks: ArmoryConfig.PerkDef,
	held: number?, -- slot
	model: Model?, -- what's in the hand
	endsAt: number?, -- server time the use is done; nil = not using it
}

local Items = {}

-- Set by SurvivorKit: a perk with this PerkDef field did something.
Items.onPerk = nil :: ((player: Player, field: string) -> ())?
-- Also set there: an item was taken in the hand.
Items.onHold = nil :: ((player: Player) -> ())?

local SLOTS = #UiConfig.Keys.Items
local HANDS = { "RightHand", "Right Arm" } -- R15, R6
local GRIP = "RightGripAttachment"

-- No items in these phases. Outside rounds they work, for whoever has some.
local CLOSED = { Roll = true, End = true }

local bags: { [Player]: Bag } = {}
local remote: RemoteEvent

-- Flies in an arc, slides down walls, and pings where it comes to rest.
local function throwDecoy(char: Model, root: BasePart, use: ArmoryConfig.UseDef)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local forward = if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis
	local position = root.Position + Vector3.new(0, 1.5, 0)
	local velocity = forward * (use.ThrowSpeed or 0) + Vector3.new(0, use.ThrowUp or 0, 0)

	local ignore: { Instance } = { char }
	for _, target in Targets.list() do
		table.insert(ignore, target.model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true

	local part = Instance.new("Part")
	part.Name = "Decoy"
	part.Size = Vector3.new(0.8, 0.8, 0.8)
	part.Color = Color3.fromRGB(40, 40, 40)
	part.Material = Enum.Material.Metal
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Position = position
	part.Parent = workspace

	local elapsed = 0
	while elapsed < (use.MaxFlight or 5) do
		local dt = RunService.Heartbeat:Wait()
		elapsed += dt
		velocity -= Vector3.new(0, workspace.Gravity * dt, 0)
		local hit = workspace:Raycast(position, velocity * dt, params)
		if hit then
			position = hit.Position + hit.Normal * 0.4
			if hit.Normal.Y > 0.5 then
				break
			end
			velocity = Vector3.new(0, math.min(velocity.Y, 0), 0) -- a wall: falls down along it
		else
			position += velocity * dt
		end
		part.Position = position
	end
	part.Position = position
	Pings.send("Loud", position)
	task.delay(use.LieSeconds or 0, part.Destroy, part)
end

local function placeholder(): Model
	local model = Instance.new("Model")
	local part = Instance.new("Part")
	part.Size = UiConfig.Placeholder.Size
	part.Color = UiConfig.Placeholder.Color
	part.Material = UiConfig.Placeholder.Material
	part.Parent = model
	model.PrimaryPart = part
	return model
end

-- The Model with the item's name from ReplicatedStorage.ItemModels, or a simple
-- part, held at its pivot by the right hand.
local function putInHand(char: Model, item: ArmoryConfig.Item): Model?
	local hand: Instance? = nil
	for _, name in HANDS do
		hand = hand or char:FindFirstChild(name)
	end
	if not (hand and hand:IsA("BasePart")) then
		return nil
	end
	local folder = ReplicatedStorage:FindFirstChild(UiConfig.Placeholder.Folder)
	local template = folder and folder:FindFirstChild(item.Name)
	local model = if template and template:IsA("Model") then template:Clone() else placeholder()
	model.Name = "HeldItem"

	local grip = hand:FindFirstChild(GRIP)
	local offset = if grip and grip:IsA("Attachment") then grip.CFrame else CFrame.new(0, -hand.Size.Y / 2, 0)
	model:PivotTo(hand.CFrame * offset)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			local weld = Instance.new("Weld")
			weld.Part0 = hand
			weld.Part1 = part
			weld.C0 = hand.CFrame:ToObjectSpace(part.CFrame)
			weld.Parent = part
		end
	end
	model.Parent = char
	return model
end

-- Whether this body can be using an item right now.
local function canUse(bag: Bag): boolean
	local char, player = bag.char, bag.player
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	return player.Character == char
		and char:IsDescendantOf(workspace)
		and humanoid ~= nil
		and humanoid.Health > 0
		and char:GetAttribute("Role") == "Survivor"
		and not CLOSED[ReplicatedStorage:GetAttribute("RoundPhase") :: any]
		and not Status.isStunned(char)
		and not Status.isBusy(char)
		and char:GetAttribute("Held") ~= true
		and player:GetAttribute("PullingLever") == nil
		and player:GetAttribute("BoardingHeli") == nil
		and player:GetAttribute("InHeli") == nil
end

-- A heal at full health.
local function isPointless(bag: Bag, def: ArmoryConfig.UseDef): boolean
	local humanoid = bag.char:FindFirstChildOfClass("Humanoid")
	return def.Kind == "Heal" and humanoid ~= nil and humanoid.Health >= humanoid.MaxHealth
end

-- Ends the use without its effect; the item stays.
local function stopUse(bag: Bag)
	if not bag.endsAt then
		return
	end
	bag.endsAt = nil
	bag.player:SetAttribute("UseStartsAt", nil)
	bag.player:SetAttribute("UseEndsAt", nil)
	bag.char:SetAttribute("UsingItem", nil)
	Movement.slow(bag.char, nil, "ItemSlow")
end

-- Takes the item of `slot` in the hand; nil = puts it away.
local function hold(bag: Bag, slot: number?)
	stopUse(bag)
	if bag.model then
		bag.model:Destroy()
		bag.model = nil
	end
	bag.held = slot
	bag.player:SetAttribute("HeldItem", slot)
	if slot then
		bag.model = putInHand(bag.char, bag.items[slot])
		if Items.onHold then
			Items.onHold(bag.player)
		end
	end
end

local function onHold(bag: Bag, slot: any)
	if slot == nil then
		hold(bag, nil)
	elseif typeof(slot) == "number" and bag.items[slot] and not bag.used[slot] and slot ~= bag.held then
		local humanoid = bag.char:FindFirstChildOfClass("Humanoid")
		if bag.player.Character == bag.char and humanoid and humanoid.Health > 0 then
			hold(bag, slot)
		end
	end
end

local function onStart(bag: Bag, slot: any)
	local item = if slot ~= nil and slot == bag.held then bag.items[slot] else nil
	local def = item and item.Use
	if bag.endsAt or not def then
		return
	end
	if not canUse(bag) or isPointless(bag, def) then
		remote:FireClient(bag.player, "Refused", slot)
		return
	end
	local seconds = def.UseSeconds
	if def.Kind == "Heal" and bag.perks.HealSpeed then
		seconds /= bag.perks.HealSpeed
		if Items.onPerk then
			Items.onPerk(bag.player, "HealSpeed")
		end
	end
	local now = workspace:GetServerTimeNow()
	bag.endsAt = now + seconds
	bag.player:SetAttribute("UseStartsAt", now)
	bag.player:SetAttribute("UseEndsAt", now + seconds)
	bag.char:SetAttribute("UsingItem", true)
	Movement.slow(bag.char, ArmoryConfig.UsingWalkMultiplier, "ItemSlow")
end

local function takeEffect(bag: Bag, item: ArmoryConfig.Item, def: ArmoryConfig.UseDef)
	local char = bag.char
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if def.Kind == "Heal" and humanoid then
		local amount = humanoid.MaxHealth * (def.HealShare or 0) * (bag.perks.HealAmount or 1)
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
		local effects = ReplicatedStorage.Remotes.Effects :: RemoteEvent
		effects:FireAllClients("Healed", char, item.Id)
	elseif def.Kind == "Boost" then
		local mods = { Speed = def.Speed or 1, FireRate = def.FireRateMultiplier or 1 }
		Buffs.add(char, item.Id, mods, def.Seconds or 0)
		Sprint.give(bag.player, def.Stamina or 0)
	elseif def.Kind == "Decoy" and root and root:IsA("BasePart") then
		task.spawn(throwDecoy, char, root, def)
	end
end

-- The time is up: the item does its thing and is gone.
local function complete(bag: Bag)
	local slot = bag.held :: number
	local item = bag.items[slot]
	local def = item.Use :: ArmoryConfig.UseDef
	stopUse(bag)
	if isPointless(bag, def) then -- healed by something else meanwhile
		remote:FireClient(bag.player, "Refused", slot)
		return
	end
	bag.used[slot] = true
	bag.player:SetAttribute("ItemUsed" .. slot, true)
	hold(bag, nil)
	takeEffect(bag, item, def)
end

local function step()
	for _, bag in bags do
		if bag.endsAt then
			if not canUse(bag) then
				stopUse(bag)
			elseif workspace:GetServerTimeNow() >= bag.endsAt then
				complete(bag)
			end
		end
	end
end

-- Puts the item away, for something else in the hand (Guns).
function Items.putAway(player: Player)
	local bag = bags[player]
	if bag and bag.held then
		hold(bag, nil)
	end
end

function Items.clear(player: Player)
	local bag = bags[player]
	if bag then
		hold(bag, nil)
		bags[player] = nil
	end
	for slot = 1, SLOTS do
		player:SetAttribute("Item" .. slot, nil)
		player:SetAttribute("ItemUsed" .. slot, nil)
	end
end

-- Fresh items for this body, by slot.
function Items.give(player: Player, char: Model, items: { [number]: ArmoryConfig.Item }, perks: ArmoryConfig.PerkDef)
	Items.clear(player)
	local usable: { [number]: ArmoryConfig.Item } = {}
	for slot, item in items do
		if item.Use then
			usable[slot] = item
			player:SetAttribute("Item" .. slot, item.Id)
		end
	end
	bags[player] = { player = player, char = char, items = usable, used = {}, perks = perks }
end

function Items.init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ItemRequest") :: RemoteEvent
	remote.OnServerEvent:Connect(function(player, kind, slot)
		local bag = bags[player]
		if not bag then
			return
		elseif kind == "Hold" then
			onHold(bag, slot)
		elseif kind == "Start" then
			onStart(bag, slot)
		elseif kind == "Stop" then
			stopUse(bag)
		end
	end)
	Damage.onHit(function(_info, target)
		local player = Players:GetPlayerFromCharacter(target)
		local bag = if player then bags[player] else nil
		if bag then
			stopUse(bag)
		end
	end)
	RunService.Heartbeat:Connect(step)
end

return Items
