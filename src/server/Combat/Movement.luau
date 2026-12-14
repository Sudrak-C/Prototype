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
		local speedMult = ((model:GetAttribute("Buff_Speed") :: number?) or 1) -- set by Buffs
			* ((model:GetAttribute("SprintMultiplier") :: number?) or 1) -- set by Sprint
		humanoid.WalkSpeed = (model:GetAttribute("BaseWalkSpeed") :: number) * speedMult
		humanoid.JumpPower = model:GetAttribute("BaseJumpPower") :: number
		humanoid.JumpHeight = model:GetAttribute("BaseJumpHeight") :: number
	end
end

return Movement
