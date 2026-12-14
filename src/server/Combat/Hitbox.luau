--!strict
-- Server-side hitbox queries. Reusable by any attack.

local Hitbox = {}

local function aliveHumanoid(model: Model): Humanoid?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		return humanoid
	end
	return nil
end

-- Finds the closest living humanoid (not the attacker) inside a box in front
-- of rootPart, within maxRange studs.
function Hitbox.closestInFront(
	attackerChar: Model,
	rootPart: BasePart,
	size: Vector3,
	offset: number,
	maxRange: number
): Humanoid?
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { attackerChar }

	local boxCFrame = rootPart.CFrame * CFrame.new(0, 0, -offset)
	local parts = workspace:GetPartBoundsInBox(boxCFrame, size, params)

	local best: Humanoid? = nil
	local bestDist = math.huge
	local seen: { [Model]: boolean } = {}

	for _, part in parts do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and not seen[model] then
			seen[model] = true
			local humanoid = aliveHumanoid(model)
			local targetRoot = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if humanoid and targetRoot then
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
