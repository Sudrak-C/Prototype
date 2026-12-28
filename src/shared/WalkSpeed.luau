--!strict
-- How fast a character walks: the one sum, from its attributes. The server sets the speed
-- with it (server/Combat/Movement). The Survivor's own client does the same sum with what it
-- already knows itself (client/SurvivorMovement), so it never waits for the server's answer.

local WalkSpeed = {}

-- Each of these attributes multiplies the speed while it's set.
local SHARES = {
	"Buff_Speed", -- set by Buffs
	"SprintMultiplier", -- set by Sprint
	-- Set by Movement.slow():
	"SlowMultiplier",
	"CastSlow",
	"HitSlow",
	"ItemSlow",
	"CrouchSlow",
	"GunHold",
	"GunAim",
	"GunReload",
}

-- `own`: used instead of those attributes. Nil if the character has no speed yet.
function WalkSpeed.of(model: Model, own: { [string]: number }?): number?
	local speed = model:GetAttribute("BaseWalkSpeed") :: number?
	if not speed then
		return nil
	end
	for _, name in SHARES do
		speed *= (own and own[name]) or (model:GetAttribute(name) :: number?) or 1
	end
	return speed
end

return WalkSpeed
