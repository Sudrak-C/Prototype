--!strict
-- Server-run hitbox queries: NPC attacks, grabs and area attacks.
-- Player melee runs its hitbox on the client instead (see Melee.lua).

local HitboxDebug = require(script.Parent.HitboxDebug)

local Hitbox = {}

export type Options = {
	accept: ((model: Model) -> boolean)?, -- only these characters
	quiet: boolean?, -- don't draw the debug box
}

-- Raw box query, excluding the attacker. Draws the box when debug is on.
function Hitbox.query(attackerChar: Model, cframe: CFrame, size: Vector3, quiet: boolean?): { BasePart }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { attackerChar }

	if not quiet then
		HitboxDebug.show(cframe, size)
	end
	return workspace:GetPartBoundsInBox(cframe, size, params)
end

-- Closest living humanoid (not the attacker) inside a box in front of
-- rootPart, within maxRange studs.
function Hitbox.closestInFront(
	attackerChar: Model,
	rootPart: BasePart,
	size: Vector3,
	offset: number,
	maxRange: number,
	options: Options?
): Humanoid?
	local accept = options and options.accept
	local boxCFrame = rootPart.CFrame * CFrame.new(0, 0, -offset)
	local parts = Hitbox.query(attackerChar, boxCFrame, size, options and options.quiet)

	local best: Humanoid? = nil
	local bestDist = math.huge
	local seen: { [Model]: boolean } = {}

	for _, part in parts do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and not seen[model] then
			seen[model] = true
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local targetRoot = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if humanoid and humanoid.Health > 0 and targetRoot and (not accept or accept(model)) then
				local dist = (targetRoot.Position - rootPart.Position).Magnitude
				if dist <= maxRange and dist < bestDist then
					best, bestDist = humanoid, dist
				end
			end
		end
	end

	return best
end

-- Every living humanoid (not the attacker) within radius of center.
function Hitbox.inRadius(attackerChar: Model, center: Vector3, radius: number): { Humanoid }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { attackerChar }

	HitboxDebug.showSphere(center, radius)
	local found: { Humanoid } = {}
	local seen: { [Model]: boolean } = {}
	for _, part in workspace:GetPartBoundsInRadius(center, radius, params) do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and not seen[model] then
			seen[model] = true
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				table.insert(found, humanoid)
			end
		end
	end
	return found
end

return Hitbox
