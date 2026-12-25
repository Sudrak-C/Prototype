--!strict
-- What the Survivor's equipped loadout does: armour (health, damage reduction,
-- speed), perks, the guns (Guns) and the consumables (Items) in their slots. Only one
-- of those is in the hands at a time. Their moves start with it (SurvivorMoves). It's
-- for one body and ends with it. A round's Survivor gets it; /char survivor gives it at
-- any time.
-- The values are in ArmoryConfig; ArmoryStats adds up the stats.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmoryConfig = require(ReplicatedStorage.Shared.ArmoryConfig)
local ArmoryStats = require(ReplicatedStorage.Shared.ArmoryStats)
local ArmoryService = require(script.Parent.Parent.ArmoryService)
local Buffs = require(script.Parent.Parent.Combat.Buffs)
local Damage = require(script.Parent.Parent.Combat.Damage)
local Movement = require(script.Parent.Parent.Combat.Movement)
local Guns = require(script.Parent.Guns)
local Items = require(script.Parent.Items)
local SurvivorMoves = require(script.Parent.SurvivorMoves)

type Kit = {
	char: Model?, -- the body it's on; nil until apply()
	items: { ArmoryConfig.Item }, -- everything equipped, in the order of ArmoryConfig.Slots
	consumables: { [number]: ArmoryConfig.Item }, -- by slot: Consumable2 is 2
	guns: { [number]: string }, -- GunConfig ids by slot: Weapon2 is 2
	perks: ArmoryConfig.PerkDef, -- all equipped perks in one
	hitSpeedReadyAt: number,
}

local SurvivorKit = {}

local kits: { [Player]: Kit } = {}

local perkSlots = 0
for _, slot in ArmoryConfig.Slots do
	if slot.Type == "Perk" then
		perkSlots += 1
	end
end

-- What's equipped in the slots of this type, counted from 1.
local function readSlots(player: Player, slotType: ArmoryConfig.SlotType): { [number]: ArmoryConfig.Item }
	local loadout = ArmoryService.GetLoadout(player)
	local found: { [number]: ArmoryConfig.Item } = {}
	local number = 0
	for _, slot in ArmoryConfig.Slots do
		if slot.Type == slotType then
			number += 1
			local item = loadout[slot.Id]
			if item and not item.ComingSoon then
				found[number] = item
			end
		end
	end
	return found
end

-- Reads the loadout. Call before the Survivor's body is made: the stamina is
-- filled when it spawns (server/Sprint).
function SurvivorKit.prepare(player: Player)
	local loadout = ArmoryService.GetLoadout(player)
	local guns: { [number]: string } = {}
	for number, item in readSlots(player, "Weapon") do
		guns[number] = item.Id
	end
	local kit: Kit = {
		char = nil,
		items = {},
		consumables = readSlots(player, "Consumable"),
		guns = guns,
		perks = {},
		hitSpeedReadyAt = 0,
	}
	for _, slot in ArmoryConfig.Slots do
		local item = loadout[slot.Id]
		if item and not item.ComingSoon then
			table.insert(kit.items, item)
			for key, value in (item.Perk or {}) :: any do
				(kit.perks :: any)[key] = value
			end
		end
	end
	kits[player] = kit
	player:SetAttribute("BonusStamina", ArmoryStats.totals(kit.items).Stamina - ArmoryStats.base().Stamina)
end

-- Puts it on the body.
function SurvivorKit.apply(player: Player, char: Model)
	local kit = kits[player]
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if not (kit and humanoid) then
		return
	end
	kit.char = char
	local totals = ArmoryStats.totals(kit.items)
	humanoid.MaxHealth = totals.Health
	humanoid.Health = totals.Health
	char:SetAttribute("DamageReduction", totals.DamageReduction)
	char:SetAttribute("BaseWalkSpeed", totals.MoveSpeed)
	Movement.refresh(char)
	-- Soft Step. Nothing plays footsteps yet: multiply their volume by this.
	char:SetAttribute("FootstepVolume", kit.perks.Footsteps or 1)

	SurvivorMoves.attach(player, char)
	Guns.give(player, char, kit.guns)
	Items.give(player, char, kit.consumables, kit.perks)
	local equipped: { string } = {}
	for _, item in kit.items do
		if item.Type == "Perk" then
			table.insert(equipped, item.Id)
		end
	end
	for number = 1, perkSlots do
		player:SetAttribute("Perk" .. number, equipped[number])
	end
end

-- New consumables, as they're equipped now (/items). False without a loadout on.
function SurvivorKit.refill(player: Player): boolean
	local kit = kits[player]
	local char = kit and kit.char
	if not (kit and char) or char ~= player.Character then
		return false
	end
	kit.consumables = readSlots(player, "Consumable")
	Items.give(player, char, kit.consumables, kit.perks)
	return true
end

-- Lights up the ring of the perk that just did something. `field` is the field of
-- PerkDef that did it.
function SurvivorKit.perkFired(player: Player, field: string)
	local kit = kits[player]
	if not kit then
		return
	end
	for _, item in kit.items do
		if item.Perk and (item.Perk :: any)[field] ~= nil then
			local remote = ReplicatedStorage.Remotes:WaitForChild("ItemRequest") :: RemoteEvent
			remote:FireClient(player, "Perk", item.Id)
		end
	end
end

-- All the Survivor's perks in one; empty for anyone else.
function SurvivorKit.perks(player: Player): ArmoryConfig.PerkDef
	local kit = kits[player]
	return if kit then kit.perks else {}
end

function SurvivorKit.clear(player: Player)
	kits[player] = nil
	Guns.clear(player)
	Items.clear(player)
	player:SetAttribute("BonusStamina", nil)
	for number = 1, perkSlots do
		player:SetAttribute("Perk" .. number, nil)
	end
end

-- The loadout ends with the body it's on. One still waiting for its body stays.
local function watch(player: Player)
	player.CharacterRemoving:Connect(function(char)
		local kit = kits[player]
		if kit and kit.char == char then
			SurvivorKit.clear(player)
		end
	end)
	player.CharacterAdded:Connect(function(char)
		local kit = kits[player]
		if kit and kit.char and kit.char ~= char then
			SurvivorKit.clear(player)
		end
	end)
end

function SurvivorKit.init()
	Items.init()
	Guns.init()
	SurvivorMoves.init()
	Items.onPerk = SurvivorKit.perkFired
	Items.onHold = Guns.putAway
	Guns.onEquip = Items.putAway

	-- Second Wind.
	Damage.onHit(function(_info, target, dealt)
		local player = Players:GetPlayerFromCharacter(target)
		local kit = if player then kits[player] else nil
		local burst = kit and kit.perks.HitSpeed
		local now = workspace:GetServerTimeNow()
		if player and kit and burst and dealt > 0 and now >= kit.hitSpeedReadyAt then
			kit.hitSpeedReadyAt = now + burst.Cooldown
			Buffs.add(target, "SecondWind", { Speed = burst.Multiplier }, burst.Seconds)
			SurvivorKit.perkFired(player, "HitSpeed")
		end
	end)
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(SurvivorKit.clear)
end

return SurvivorKit
