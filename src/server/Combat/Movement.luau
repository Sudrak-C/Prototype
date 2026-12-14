--!strict
-- Owns a character's WalkSpeed and jump. Everything that changes movement
-- (stun, speed buffs) calls refresh() instead of setting WalkSpeed directly.

local Movement = {}

-- Speed multiplier source; Buffs plugs in here (see Buffs.lua).
Movement.speedMultiplier = function(_model: Model): number
	return 1
end

local function remember(model: Model, humanoid: Humanoid)
	if model:GetAttribute("BaseWalkSpeed") == nil then
		model:SetAttribute("BaseWalkSpeed", humanoid.WalkSpeed)
	end
	if model:GetAttribute("BaseJumpPower") == nil then
		model:SetAttribute("BaseJumpPower", humanoid.JumpPower)
		model:SetAttribute("BaseJumpHeight", humanoid.JumpHeight)
	end
end

function Movement.refresh(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	remember(model, humanoid)

	if model:GetAttribute("Stunned") == true then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
	else
		humanoid.WalkSpeed = (model:GetAttribute("BaseWalkSpeed") :: number) * Movement.speedMultiplier(model)
		humanoid.JumpPower = model:GetAttribute("BaseJumpPower") :: number
		humanoid.JumpHeight = model:GetAttribute("BaseJumpHeight") :: number
	end
end

return Movement
