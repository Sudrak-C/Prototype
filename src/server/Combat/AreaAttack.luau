--!strict
-- A server-run attack that hits everyone within a radius of the attacker,
-- through Damage.apply. Cancelled if the attacker dies, is stunned or
-- starts a grab first.

local Damage = require(script.Parent.Damage)
local Hitbox = require(script.Parent.Hitbox)
local Status = require(script.Parent.Status)

export type AreaDef = {
	Id: string,
	Damage: number,
	Stun: number?,
	Knockback: number?,
	Parryable: boolean?,
	Radius: number,
}

local AreaAttack = {}

function AreaAttack.schedule(attacker: Model, attack: AreaDef, delay: number)
	task.delay(delay, function()
		local humanoid = attacker:FindFirstChildOfClass("Humanoid")
		local root = attacker:FindFirstChild("HumanoidRootPart")
		if not (humanoid and root and root:IsA("BasePart")) or not attacker:IsDescendantOf(workspace) then
			return
		end
		if humanoid.Health <= 0 or Status.isStunned(attacker) or Status.isBusy(attacker) then
			return
		end
		for _, target in Hitbox.inRadius(attacker, root.Position, attack.Radius) do
			Damage.apply({
				attacker = attacker,
				target = target,
				amount = attack.Damage,
				stun = attack.Stun,
				knockback = attack.Knockback,
				parryable = attack.Parryable,
				source = attack.Id,
			})
		end
	end)
end

return AreaAttack
