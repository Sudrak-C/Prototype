--!strict
-- What a shot runs into. Walls are ordinary parts. Bodies are tested here instead of by
-- Roblox, whose rays hit a skinned monster where its mesh stood when it was made, not
-- where its arms and head are now: those are tested as thick lines along their bones,
-- everyone else (R6, R15, dummies) on their parts.

local CollectionService = game:GetService("CollectionService")

local Config = require(script.Parent.GunConfig)
local Targets = require(script.Parent.Targets)

export type Hit = { distance: number, head: boolean }

type Kind = "Torso" | "Limb" | "Head"
type Line = { bone: Bone, from: Bone?, kind: Kind }

local GunRay = {}

local BROAD = 14 -- studs around the root in which all of a body is
local HEAD_BIAS = 0.6 -- a head this far behind the front of the body still counts as hit
local SMALL = { "finger", "thumb", "index", "middle", "ring", "pinky", "toe", "eye", "jaw", "hair" }

-- Bones by body; made once.
local skins: { [Model]: { Line } } = setmetatable({}, { __mode = "k" }) :: any

local function kindOf(name: string): Kind?
	local lower = string.lower(name)
	for _, small in SMALL do
		if string.find(lower, small, 1, true) then
			return nil
		end
	end
	if string.find(lower, "head", 1, true) or string.find(lower, "neck", 1, true) then
		return "Head"
	end
	for _, word in { "spine", "hips", "pelvis", "chest" } do
		if string.find(lower, word, 1, true) then
			return "Torso"
		end
	end
	return "Limb"
end

local function skinOf(model: Model): { Line }
	local found = skins[model]
	if found then
		return found
	end
	local lines: { Line } = {}
	for _, bone in model:GetDescendants() do
		if bone:IsA("Bone") then
			local kind = kindOf(bone.Name)
			local parent = bone.Parent
			if kind and parent and parent:IsA("Bone") then
				-- The neck itself still belongs to the body.
				local neck = kind == "Head" and string.find(string.lower(bone.Name), "neck", 1, true) ~= nil
				table.insert(lines, { bone = bone, from = parent, kind = if neck then "Limb" else kind })
			end
		end
	end
	if #lines > 0 then -- not while it's still streaming in
		skins[model] = lines
	end
	return lines
end

-- How far along the ray it goes into the thick line from a to b, or nil.
local function intoLine(origin: Vector3, direction: Vector3, a: Vector3, b: Vector3, radius: number): number?
	local along = b - a
	local between = origin - a
	local length = along:Dot(along)
	local slant = along:Dot(direction)
	local start = direction:Dot(between)
	local s = 0
	if length > 1e-6 then
		local away = along:Dot(between)
		local flat = length - slant * slant
		s = if flat > 1e-6 then math.clamp((away - slant * start) / flat, 0, 1) else 0
	end
	local point = a + along * s
	local t = math.max((point - origin):Dot(direction), 0)
	if length > 1e-6 then
		-- Once more from the ray's side, for when an end was the closest.
		s = math.clamp((origin + direction * t - a):Dot(along) / length, 0, 1)
		point = a + along * s
		t = math.max((point - origin):Dot(direction), 0)
	end
	local miss = (origin + direction * t - point).Magnitude
	if miss > radius then
		return nil
	end
	return math.max(t - math.sqrt(radius * radius - miss * miss), 0)
end

local function intoBox(origin: Vector3, direction: Vector3, box: CFrame, size: Vector3): number?
	local from = box:PointToObjectSpace(origin)
	local way = box:VectorToObjectSpace(direction)
	local near, far = 0, math.huge
	for _, axis in { "X", "Y", "Z" } do
		local p, d, half = (from :: any)[axis], (way :: any)[axis], (size :: any)[axis] / 2
		if math.abs(d) < 1e-6 then
			if math.abs(p) > half then
				return nil
			end
		else
			local one, two = (-half - p) / d, (half - p) / d
			near = math.max(near, math.min(one, two))
			far = math.min(far, math.max(one, two))
		end
	end
	return if near <= far then near else nil
end

-- Whether the ray hits this body. `shift` moves the body (to where it was a moment ago);
-- `slack` and `headSlack` make it that much thicker.
function GunRay.body(
	model: Model,
	root: BasePart,
	origin: Vector3,
	direction: Vector3,
	range: number,
	shift: Vector3?,
	slack: number?,
	headSlack: number?
): Hit?
	origin -= shift or Vector3.zero -- the same as moving the body
	local grow, headGrow = slack or 0, headSlack or slack or 0
	if not intoLine(origin, direction, root.Position, root.Position, BROAD + grow) then
		return nil
	end
	local best, head = math.huge, math.huge
	local function consider(distance: number?, isHead: boolean)
		if distance and distance <= range then
			if isHead then
				head = math.min(head, distance)
			else
				best = math.min(best, distance)
			end
		end
	end

	local lines = skinOf(model)
	if #lines > 0 then
		local thick = Config.Bodies[model:GetAttribute("Rig") :: any] or Config.Bodies.Default
		for _, line in lines do
			local at = line.bone.TransformedWorldCFrame.Position
			local from = (line.from :: Bone).TransformedWorldCFrame.Position
			if line.kind == "Head" then
				-- The bone is at the bottom of the head, which goes on the same way.
				local way = at - from
				local tip = if way.Magnitude > 0.01 then at + way.Unit * thick.Head else at
				consider(intoLine(origin, direction, at, tip, thick.Head + headGrow), true)
			else
				consider(intoLine(origin, direction, from, at, thick[line.kind] + grow), false)
			end
		end
	else
		for _, part in model:GetChildren() do
			if part:IsA("BasePart") and part ~= root and part.Transparency < 1 then
				local isHead = part.Name == "Head"
				local more = if isHead then headGrow else grow
				consider(intoBox(origin, direction, part.CFrame, part.Size + Vector3.one * more * 2), isHead)
			end
		end
	end

	-- (The slack makes the body start earlier than the head.)
	if head <= best + HEAD_BIAS + math.max(grow - headGrow, 0) and head < math.huge then
		return { distance = head, head = true }
	end
	return if best < math.huge then { distance = best, head = false } else nil
end

-- Everyone alive that this shooter's bullets can hit.
function GunRay.targets(shooter: Model): { Targets.Target }
	local list: { Targets.Target } = {}
	for _, target in Targets.hittable(shooter) do
		if Config.TargetRoles[target.model:GetAttribute("Role") :: any] then
			table.insert(list, target)
		end
	end
	return list
end

-- The first solid thing on the way. Bodies aren't one: bullets fly through friends.
function GunRay.caster(shooter: Model): (origin: Vector3, offset: Vector3) -> RaycastResult?
	local ignore: { Instance } = CollectionService:GetTagged("Fighter")
	table.insert(ignore, shooter)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return function(origin, offset)
		return workspace:Raycast(origin, offset, params)
	end
end

return GunRay
