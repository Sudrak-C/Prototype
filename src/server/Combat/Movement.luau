--!strict
-- Owns a character's WalkSpeed and jump. Everything that changes movement
-- (stun, speed buffs) calls refresh() instead of setting WalkSpeed directly.

local Movement = {}

local function remember(model: Model, humanoid: Humanoid)
	if model:GetAttribute("BaseWalkSpeed") == nil then
		model:SetAttribute("BaseWalkSpeed", humanoid.WalkSpeed)
	end
	if model:GetAttribute("BaseJumpPower") == nil then
		model:SetAttribute("BaseJumpPower", humanoid.JumpPower)
		model:SetAttribute("BaseJumpHeight", humanoid.JumpHeight)
	end
end

-- Each of these multiplies the speed while it's set.
local SLOWS = {
	"SlowMultiplier",
	"CastSlow",
	"HitSlow",
	"ItemSlow",
	"CrouchSlow",
	"GunHold",
	"GunAim",
	"GunReload",
}

local lockCounts: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

function Movement.refresh(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	remember(model, humanoid)

	if model:GetAttribute("Stunned") == true or model:GetAttribute("MoveLocked") == true then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
	else
		local speedMult = ((model:GetAttribute("Buff_Speed") :: number?) or 1) -- set by Buffs
			* ((model:GetAttribute("SprintMultiplier") :: number?) or 1) -- set by Sprint
		for _, name in SLOWS do -- set by slow()
			speedMult *= (model:GetAttribute(name) :: number?) or 1
		end
		humanoid.WalkSpeed = (model:GetAttribute("BaseWalkSpeed") :: number) * speedMult
		humanoid.JumpPower = model:GetAttribute("BaseJumpPower") :: number
		humanoid.JumpHeight = model:GetAttribute("BaseJumpHeight") :: number
	end
end

-- Slows walking to a fraction of normal until called again with nil. `name` is
-- one of SLOWS: being grabbed (default), its own cast, being hit by a slow,
-- using an item (server/Round/Items), crouching (server/Round/SurvivorMoves), or
-- carrying, aiming or reloading a gun (server/Round/Guns).
function Movement.slow(model: Model, multiplier: number?, name: string?)
	model:SetAttribute(name or "SlowMultiplier", multiplier)
	Movement.refresh(model)
end

-- Stops a character walking and jumping for a while, without stunning it.
-- Returns a function that ends it early.
function Movement.lock(model: Model, seconds: number): () -> ()
	local count = (lockCounts[model] or 0) + 1
	lockCounts[model] = count
	model:SetAttribute("MoveLocked", true)
	Movement.refresh(model)
	local function unlock()
		if lockCounts[model] == count and model:GetAttribute("MoveLocked") then
			model:SetAttribute("MoveLocked", nil)
			Movement.refresh(model)
		end
	end
	task.delay(seconds, unlock)
	return unlock
end

return Movement
