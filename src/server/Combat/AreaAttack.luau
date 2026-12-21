--!strict
-- A server-run attack that hits everyone within a radius of the attacker,
-- through Damage.apply. Cancelled if the attacker dies, is stunned or
-- becomes busy (a grab or a cast) first.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Targets = require(ReplicatedStorage.Shared.Targets)
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Damage = require(script.Parent.Damage)
local Hitbox = require(script.Parent.Hitbox)
local HitboxDebug = require(script.Parent.HitboxDebug)
local Status = require(script.Parent.Status)

local AreaAttack = {}

function AreaAttack.schedule(attacker: Model, attack: Types.AreaDef, delay: number)
	local isCast = Status.isBusy(attacker) -- this is what it's busy with (Cast)
	task.delay(delay, function()
		local humanoid = attacker:FindFirstChildOfClass("Humanoid")
		local root = attacker:FindFirstChild("HumanoidRootPart")
		if not (humanoid and root and root:IsA("BasePart")) or not attacker:IsDescendantOf(workspace) then
			return
		end
		if humanoid.Health <= 0 or Status.isStunned(attacker) or (Status.isBusy(attacker) and not isCast) then
			return
		end
		local targets = Hitbox.inRadius(attacker, root.Position, attack.Radius)
		if #targets == 0 then
			HitboxDebug.log(
				`[{attack.Id}] {attacker.Name}'s area hit got nobody; {Targets.describeNearest(attacker, root.CFrame)}`
			)
		end
		for _, target in targets do
			if not Targets.canHit(attacker, target.Parent :: Model) then
				continue
			end
			Damage.apply({
				attacker = attacker,
				target = target,
				amount = attack.Damage,
				stun = attack.Stun,
				knockback = attack.Knockback,
				slow = attack.Slow,
				parryable = attack.Parryable,
				source = attack.Id,
				feedback = attack.Feedback,
			})
		end
	end)
end

return AreaAttack
