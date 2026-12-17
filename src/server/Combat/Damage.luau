--!strict
-- The single entry point for ALL damage and crowd control.
-- Every attack calls Damage.apply. Order: parry -> damage -> crowd control
-- (unless Overloaded) -> Overload meter.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.CombatTypes)
local ParryConfig = require(ReplicatedStorage.Shared.CombatConfig).Parry
local Overload = require(script.Parent.Overload)
local Parry = require(script.Parent.Parry)
local Status = require(script.Parent.Status)

export type DamageInfo = {
	attacker: Model?, -- attacking character (player or NPC); nil for environment
	target: Humanoid,
	amount: number,
	source: string, -- attack id, e.g. "M1"
	stun: number?, -- seconds
	knockback: number?, -- studs/second away from the attacker
	slow: Types.SlowDef?,
	parryable: boolean?, -- default true
}

local Damage = {}

local function applyCrowdControl(info: DamageInfo, model: Model)
	local stun = info.stun or 0
	local knockback = info.knockback or 0
	local slow = info.slow
	if slow and slow.ImmuneRoles and slow.ImmuneRoles[model:GetAttribute("Role") :: any] then
		slow = nil
	end
	if stun <= 0 and knockback <= 0 and not slow then
		return
	end
	if Overload.isImmune(model) then
		return
	end

	if stun > 0 then
		Status.stun(model, stun)
	end
	if slow then
		Status.slow(model, slow.Multiplier, slow.Duration)
	end
	if knockback > 0 and info.attacker then
		local attackerRoot = info.attacker:FindFirstChild("HumanoidRootPart")
		if attackerRoot and attackerRoot:IsA("BasePart") then
			Status.knockback(model, attackerRoot.Position, knockback)
		end
	end

	-- Hunters build Overload from CC they take (may end the stun just applied).
	Overload.addCC(model, stun, knockback > 0, slow ~= nil)
end

-- Returns the damage actually dealt (0 if nothing happened).
function Damage.apply(info: DamageInfo): number
	local target = info.target
	local model = target.Parent
	if target.Health <= 0 or not (model and model:IsA("Model")) or not model:IsDescendantOf(workspace) then
		return 0
	end

	-- Parry: block the hit and stun the attacker (through this same function,
	-- so the attacker's Overload counts it).
	if info.parryable ~= false and Parry.isParrying(model) then
		local attackerHumanoid = info.attacker and info.attacker:FindFirstChildOfClass("Humanoid")
		if attackerHumanoid then
			Damage.apply({
				attacker = model,
				target = attackerHumanoid,
				amount = 0,
				stun = ParryConfig.AttackerStun,
				parryable = false,
				source = "Parry",
			})
		end
		return 0
	end

	local amount = info.amount
	if info.attacker then
		amount *= (info.attacker:GetAttribute("Buff_Damage") :: number?) or 1 -- set by Buffs
	end

	local dealt = 0
	if amount > 0 then
		dealt = math.min(amount, target.Health)
		target.Health -= dealt
	end

	if target.Health > 0 then
		applyCrowdControl(info, model)
	end

	return dealt
end

return Damage
