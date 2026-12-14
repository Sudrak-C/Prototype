--!strict
-- Server-run hitbox queries, for attackers the server controls (NPCs).
-- Player melee runs its hitbox on the client instead (see Melee.lua).

local HitboxDebug = require(script.Parent.HitboxDebug)

local Hitbox = {}

-- Raw box query, excluding the attacker. Draws the box when debug is on.
function Hitbox.query(attackerChar: Model, cframe: CFrame, size: Vector3): { BasePart }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { attackerChar }

	HitboxDebug.show(cframe, size)
	return workspace:GetPartBoundsInBox(cframe, size, params)
end

-- Closest living humanoid (not the attacker) inside a box in front of
-- rootPart, within maxRange studs.
function Hitbox.closestInFront(
	attackerChar: Model,
	rootPart: BasePart,
	size: Vector3,
	offset: number,
	maxRange: number
): Humanoid?
	local boxCFrame = rootPart.CFrame * CFrame.new(0, 0, -offset)
	local parts = Hitbox.query(attackerChar, boxCFrame, size)

	local best: Humanoid? = nil
	local bestDist = math.huge
	local seen: { [Model]: boolean } = {}

	for _, part in parts do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and not seen[model] then
			seen[model] = true
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local targetRoot = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if humanoid and humanoid.Health > 0 and targetRoot then
				local dist = (targetRoot.Position - rootPart.Position).Magnitude
				if dist <= maxRange and dist < bestDist then
					best, bestDist = humanoid, dist
				end
			end
		end
	end

	return best
end

return Hitbox
