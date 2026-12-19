--!strict
-- What the Survivor's equipped loadout does in a round: armour (health, damage
-- reduction, speed), perks, and the consumables in their backpack (Items).
-- The values are in ArmoryConfig; ArmoryStats adds up the stats.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmoryConfig = require(ReplicatedStorage.Shared.ArmoryConfig)
local ArmoryStats = require(ReplicatedStorage.Shared.ArmoryStats)
local ArmoryService = require(script.Parent.Parent.ArmoryService)
local Buffs = require(script.Parent.Parent.Combat.Buffs)
local Damage = require(script.Parent.Parent.Combat.Damage)
local Movement = require(script.Parent.Parent.Combat.Movement)
local Items = require(script.Parent.Items)

type Kit = {
	items: { ArmoryConfig.Item }, -- in the order of ArmoryConfig.Slots
	perks: ArmoryConfig.PerkDef, -- all equipped perks in one
	hitSpeedReadyAt: number,
}

local SurvivorKit = {}

local kits: { [Player]: Kit } = {}

-- Reads the loadout. Call before the Survivor's body is made: the stamina is
-- filled when it spawns (server/Sprint).
function SurvivorKit.prepare(player: Player)
	local loadout = ArmoryService.GetLoadout(player)
	local kit: Kit = { items = {}, perks = {}, hitSpeedReadyAt = 0 }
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
	local totals = ArmoryStats.totals(kit.items)
	humanoid.MaxHealth = totals.Health
	humanoid.Health = totals.Health
	char:SetAttribute("DamageReduction", totals.DamageReduction)
	char:SetAttribute("BaseWalkSpeed", totals.MoveSpeed)
	Movement.refresh(char)
	-- Soft Step. Nothing plays footsteps yet: multiply their volume by this.
	char:SetAttribute("FootstepVolume", kit.perks.Footsteps or 1)

	for _, item in kit.items do
		Items.give(player, item, kit.perks)
	end
end

-- All the Survivor's perks in one; empty for anyone else.
function SurvivorKit.perks(player: Player): ArmoryConfig.PerkDef
	local kit = kits[player]
	return if kit then kit.perks else {}
end

function SurvivorKit.clear(player: Player)
	kits[player] = nil
	player:SetAttribute("BonusStamina", nil)
end

function SurvivorKit.init()
	-- Second Wind.
	Damage.onHit(function(_info, target, dealt)
		local player = Players:GetPlayerFromCharacter(target)
		local kit = if player then kits[player] else nil
		local burst = kit and kit.perks.HitSpeed
		local now = workspace:GetServerTimeNow()
		if kit and burst and dealt > 0 and now >= kit.hitSpeedReadyAt then
			kit.hitSpeedReadyAt = now + burst.Cooldown
			Buffs.add(target, "SecondWind", { Speed = burst.Multiplier }, burst.Seconds)
		end
	end)
	Players.PlayerRemoving:Connect(SurvivorKit.clear)
end

return SurvivorKit
