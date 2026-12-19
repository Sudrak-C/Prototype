--!strict
-- Everyone who can be hit: player characters and the dummy, tagged by the
-- server. Also picks who a click was aimed at. Used by client and server.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HitShape = require(script.Parent.HitShape)
local Registry = require(script.Parent.CharacterRegistry)
local RoundConfig = require(script.Parent.RoundConfig)
local Types = require(script.Parent.CombatTypes)

export type Target = { model: Model, humanoid: Humanoid, root: BasePart }

local Targets = {}

local TAG = "Fighter"
local FLAT = Vector3.new(1, 0, 1)

-- Server only.
function Targets.add(model: Model)
	CollectionService:AddTag(model, TAG)
end

-- Everyone alive except `attacker`.
function Targets.list(attacker: Model?): { Target }
	local list: { Target } = {}
	for _, model in CollectionService:GetTagged(TAG) do
		if model == attacker or not model:IsA("Model") or not model:IsDescendantOf(workspace) then
			continue
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local root = model:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			table.insert(list, { model = model, humanoid = humanoid, root = root })
		end
	end
	return list
end

-- The Survivor and the Saviors are on one side while a round runs.
local RUNNING = { Prep = true, Match = true, Overtime = true, End = true }
local SAVIOR_SIDE = { Survivor = true, Protector = true }

-- Whether this attacker's hits work on this character: it has to be one of the
-- TargetRoles of the attacker's character file, if it has any, and during a
-- round not on the same side (RoundConfig.FriendlyFire).
function Targets.canHit(attacker: Model, target: Model): boolean
	if not RoundConfig.FriendlyFire and RUNNING[ReplicatedStorage:GetAttribute("RoundPhase") :: any] then
		if SAVIOR_SIDE[attacker:GetAttribute("Role") :: any] and SAVIOR_SIDE[target:GetAttribute("Role") :: any] then
			return false
		end
	end
	local def = Registry.find(attacker:GetAttribute("CharacterId"))
	local roles = def and def.TargetRoles
	return not roles or roles[target:GetAttribute("Role") :: any] == true
end

-- Everyone alive that `attacker` can hit.
function Targets.hittable(attacker: Model): { Target }
	local list: { Target } = {}
	for _, target in Targets.list(attacker) do
		if Targets.canHit(attacker, target.model) then
			table.insert(list, target)
		end
	end
	return list
end

-- The best target within AimAssistAngle and AimAssistRange of where the camera
-- looked: close to that direction and close by. Keeps aim.target if it's still
-- within both, and remembers the choice there.
function Targets.aimed(attacker: Model, origin: Vector3, aim: Types.AimState): Target?
	local config = aim.config
	local frame = CFrame.lookAlong(origin, aim.look)
	local best: Target? = nil
	local bestScore = math.huge
	for _, target in Targets.hittable(attacker) do
		local angle = HitShape.angleTo(frame, target.root.Position)
		local distance = ((target.root.Position - origin) * FLAT).Magnitude
		if angle > config.AimAssistAngle or distance > config.AimAssistRange then
			continue
		end
		if target.model == aim.target then
			return target
		end
		local score = angle / config.AimAssistAngle + distance / config.AimAssistRange
		if score < bestScore then
			best, bestScore = target, score
		end
	end
	aim.target = if best then best.model else nil
	return best
end

-- Where the attacker is right now and which way its hit goes: towards the
-- aimed target, or else where the body faces.
function Targets.hitFrame(attacker: Model, root: BasePart, aim: Types.AimState?): CFrame
	local target = aim and Targets.aimed(attacker, root.Position, aim)
	if target then
		local offset = (target.root.Position - root.Position) * FLAT
		if offset.Magnitude > 0.01 then
			return CFrame.lookAlong(root.Position, offset.Unit)
		end
	end
	return root.CFrame
end

-- For the /hitboxes log.
function Targets.describeNearest(attacker: Model, frame: CFrame): string
	local nearest: Target? = nil
	local distance = math.huge
	for _, target in Targets.hittable(attacker) do
		local away = (target.root.Position - frame.Position).Magnitude
		if away < distance then
			nearest, distance = target, away
		end
	end
	if not nearest then
		return "nobody around"
	end
	local point = nearest.root.Position
	return string.format(
		"nearest %s: %.1f studs away, %.0f degrees off, %.1f studs %s",
		nearest.model.Name,
		distance,
		HitShape.angleTo(frame, point),
		math.abs(point.Y - frame.Position.Y),
		if point.Y < frame.Position.Y then "lower" else "higher"
	)
end

return Targets
