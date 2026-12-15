--!strict
-- Server-run hitbox queries: NPC attacks, grabs and area attacks.
-- Player melee runs its hitbox on the client instead (see Melee.lua).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HitShape = require(ReplicatedStorage.Shared.HitShape)
local Targets = require(ReplicatedStorage.Shared.Targets)
local HitboxDebug = require(script.Parent.HitboxDebug)
local PositionHistory = require(script.Parent.PositionHistory)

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
-- rootPart, within maxRange studs. With `forgiving`, being there within the
-- last HitLatencyForgiveness seconds is enough.
function Hitbox.closestInFront(
	attackerChar: Model,
	rootPart: BasePart,
	size: Vector3,
	offset: number,
	maxRange: number,
	accept: ((model: Model) -> boolean)?, -- only these characters
	forgiving: boolean?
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
			if humanoid and humanoid.Health > 0 and targetRoot and (not accept or accept(model)) then
				local dist = (targetRoot.Position - rootPart.Position).Magnitude
				if dist <= maxRange and dist < bestDist then
					best, bestDist = humanoid, dist
				end
			end
		end
	end

	if forgiving then
		for _, target in Targets.list(attackerChar) do
			if accept and not accept(target.model) then
				continue
			end
			for _, position in PositionHistory.of(target.model, target.root) do
				local dist = (position - rootPart.Position).Magnitude
				if
					dist <= maxRange
					and dist < bestDist
					and HitShape.inBox(boxCFrame, size, position, target.root.Size / 2)
				then
					best, bestDist = target.humanoid, dist
				end
			end
		end
	end

	return best
end

-- Every living humanoid (not the attacker) within radius of center, now or
-- within the last HitLatencyForgiveness seconds.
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
	for _, target in Targets.list(attackerChar) do
		if seen[target.model] then
			continue
		end
		for _, position in PositionHistory.of(target.model, target.root) do
			if (position - center).Magnitude <= radius then
				table.insert(found, target.humanoid)
				break
			end
		end
	end
	return found
end

return Hitbox
