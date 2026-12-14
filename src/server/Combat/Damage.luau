--!strict
-- The single entry point for ALL damage and crowd control.
-- Every attack calls Damage.apply.

export type DamageInfo = {
	attacker: Model?, -- attacking character (player or NPC); nil for environment
	target: Humanoid,
	amount: number,
	source: string, -- attack id, e.g. "M1"
	stun: number?, -- seconds
	knockback: number?, -- studs/second away from the attacker
	parryable: boolean?, -- default true
}

local Damage = {}

-- Returns the damage actually dealt (0 if nothing happened).
function Damage.apply(info: DamageInfo): number
	local target = info.target
	if target.Health <= 0 or not target:IsDescendantOf(workspace) then
		return 0
	end

	local dealt = 0
	if info.amount > 0 then
		dealt = math.min(info.amount, target.Health)
		target.Health -= dealt
	end

	return dealt
end

return Damage
