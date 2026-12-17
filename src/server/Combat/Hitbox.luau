--!strict
-- Server-run hitbox queries: NPC attacks, grabs and area attacks.
-- Player melee is in Melee.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HitShape = require(ReplicatedStorage.Shared.HitShape)
local Targets = require(ReplicatedStorage.Shared.Targets)
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local HitboxDebug = require(script.Parent.HitboxDebug)
local PositionHistory = require(script.Parent.PositionHistory)

local Hitbox = {}

local function ignore(attackerChar: Model): OverlapParams
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { attackerChar }
	return params
end

-- The living characters these parts belong to, each once.
local function owners(parts: { BasePart }): { Targets.Target }
	local list: { Targets.Target } = {}
	local seen: { [Model]: boolean } = {}
	for _, part in parts do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and not seen[model] then
			seen[model] = true
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local root = model:FindFirstChild("HumanoidRootPart")
			if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
				table.insert(list, { model = model, humanoid = humanoid, root = root })
			end
		end
	end
	return list
end

local function inBox(attackerChar: Model, cframe: CFrame, size: Vector3): { Targets.Target }
	HitboxDebug.show(cframe, size)
	return owners(workspace:GetPartBoundsInBox(cframe, size, ignore(attackerChar)))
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
	local best: Humanoid? = nil
	local bestDist = maxRange
	for _, target in inBox(attackerChar, rootPart.CFrame * CFrame.new(0, 0, -offset), size) do
		local dist = (target.root.Position - rootPart.Position).Magnitude
		if dist <= bestDist then
			best, bestDist = target.humanoid, dist
		end
	end
	return best
end

-- The closest character inside the box or the cone, now or within the last
-- HitLatencyForgiveness seconds. `frame` comes from Targets.hitFrame.
function Hitbox.closestInShape(
	attackerChar: Model,
	frame: CFrame,
	hitbox: { Size: Vector3, Offset: number, Height: number? },
	cone: Types.ConeDef,
	maxRange: number,
	accept: (model: Model) -> boolean -- only these characters
): Targets.Target?
	local best: Targets.Target? = nil
	local bestDist = maxRange
	local function consider(target: Targets.Target, position: Vector3)
		local dist = (position - frame.Position).Magnitude
		if dist <= bestDist and accept(target.model) then
			best, bestDist = target, dist
		end
	end

	local box = HitShape.box(frame, hitbox)
	for _, target in inBox(attackerChar, box, hitbox.Size) do
		consider(target, target.root.Position)
	end
	HitboxDebug.showCone(frame, cone)
	for _, target in Targets.list(attackerChar) do
		for _, position in PositionHistory.of(target.model, target.root) do
			if
				HitShape.inCone(frame, cone, position)
				or HitShape.inBox(box, hitbox.Size, position, target.root.Size / 2)
			then
				consider(target, position)
			end
		end
	end
	return best
end

-- Every living humanoid (not the attacker) inside the box or the cone, now or
-- within the last HitLatencyForgiveness seconds, closest first. `frame` comes
-- from Targets.hitFrame.
function Hitbox.inCone(
	attackerChar: Model,
	frame: CFrame,
	hitbox: { Size: Vector3, Offset: number, Height: number? },
	cone: Types.ConeDef
): { Humanoid }
	local box = HitShape.box(frame, hitbox)
	HitboxDebug.show(box, hitbox.Size)
	HitboxDebug.showCone(frame, cone)
	local found: { Targets.Target } = {}
	for _, target in Targets.list(attackerChar) do
		for _, position in PositionHistory.of(target.model, target.root) do
			if
				HitShape.inCone(frame, cone, position)
				or HitShape.inBox(box, hitbox.Size, position, target.root.Size / 2)
			then
				table.insert(found, target)
				break
			end
		end
	end
	table.sort(found, function(a, b)
		return (a.root.Position - frame.Position).Magnitude < (b.root.Position - frame.Position).Magnitude
	end)
	local humanoids: { Humanoid } = {}
	for _, target in found do
		table.insert(humanoids, target.humanoid)
	end
	return humanoids
end

-- Every living humanoid (not the attacker) within radius of center, now or
-- within the last HitLatencyForgiveness seconds.
function Hitbox.inRadius(attackerChar: Model, center: Vector3, radius: number): { Humanoid }
	HitboxDebug.showSphere(center, radius)
	local found: { Humanoid } = {}
	local seen: { [Model]: boolean } = {}
	for _, target in owners(workspace:GetPartBoundsInRadius(center, radius, ignore(attackerChar))) do
		seen[target.model] = true
		table.insert(found, target.humanoid)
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
