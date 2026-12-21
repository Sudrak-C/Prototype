--!strict
-- The single entry point for ALL damage and crowd control.
-- Every attack calls Damage.apply. Order: parry -> damage -> crowd control
-- (unless Overloaded) -> Overload meter -> onHit listeners -> hit feedback
-- (Combat/HitFeedback: every client shows the flash, shake, sound and hit-stop).
-- Attributes on the target's model: Invulnerable (nothing happens to it) and
-- DamageReduction (0.25 = 25% less), both set by the round.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.CombatTypes)
local ParryConfig = require(ReplicatedStorage.Shared.CombatConfig).Parry
local HitFeedback = require(script.Parent.HitFeedback)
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
	-- How it looks and feels (shared/HitFeedbackConfig): the attack's Feedback
	-- field. nil = Default, false = nothing.
	feedback: Types.Feedback?,
}

local Damage = {}

local listeners: { (info: DamageInfo, target: Model, dealt: number) -> () } = {}

-- Calls `fn` after every hit that wasn't parried, with the damage it did (0 for
-- one that only stuns, say).
function Damage.onHit(fn: (info: DamageInfo, target: Model, dealt: number) -> ())
	table.insert(listeners, fn)
end

local function applyCrowdControl(info: DamageInfo, model: Model)
	local stun = info.stun or 0
	local knockback = info.knockback or 0
	local slow = info.slow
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
	if model:GetAttribute("Invulnerable") == true then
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
				feedback = false, -- the parry has its own, below
			})
		end
		HitFeedback.parried(model, info.attacker, info.source)
		return 0
	end

	local amount = info.amount
	if info.attacker then
		amount *= (info.attacker:GetAttribute("Buff_Damage") :: number?) or 1 -- set by Buffs
	end

	amount *= 1 - math.clamp((model:GetAttribute("DamageReduction") :: number?) or 0, 0, 1)

	local dealt = 0
	if amount > 0 then
		dealt = math.min(amount, target.Health)
		target.Health -= dealt
	end

	if target.Health > 0 then
		applyCrowdControl(info, model)
	end
	for _, listener in listeners do
		listener(info, model, dealt)
	end
	HitFeedback.hit(info.attacker, model, dealt, info.source, info.feedback)

	return dealt
end

return Damage
