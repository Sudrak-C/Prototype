--!strict
-- The single entry point for ALL damage. Every attack calls Damage.apply.
-- Future hooks (stun, knockback, Overload, parry) go inside apply().

export type DamageInfo = {
	attacker: Player?, -- nil for environment / non-player sources
	target: Humanoid,
	amount: number,
	source: string, -- attack id, e.g. "Punch"
}

local Damage = {}

-- Returns the damage actually dealt (0 if nothing happened).
function Damage.apply(info: DamageInfo): number
	local target = info.target
	if info.amount <= 0 or target.Health <= 0 or not target:IsDescendantOf(workspace) then
		return 0
	end

	-- (later) parry / Overload checks that can cancel or modify the hit.

	local dealt = math.min(info.amount, target.Health)
	target.Health -= dealt

	-- (later) stun / knockback reactions.

	return dealt
end

return Damage
