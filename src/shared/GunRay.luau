--!strict
-- What a shot runs into. Walls are ordinary parts. Bodies are tested here instead of by
-- Roblox, whose rays hit a skinned monster where its mesh stood when it was made, not
-- where its arms and head are now: those are tested as thick lines along their bones,
-- everyone else (R6, R15, dummies) on their parts.
-- Asking a bone where it is costs far more than the sums, so it goes in steps:
--   passes()   is the shot anywhere near this body? Only its root is looked at.
--   read()     where everything on the body is right now, once per shot
--   hits()     only sums on that, as often as needed: first one big box, then the rest

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Config = require(script.Parent.GunConfig)
local GunPacket = require(script.Parent.GunPacket)
local Targets = require(script.Parent.Targets)

type Kind = "Torso" | "Limb" | "Head"
export type Hit = { distance: number, head: boolean, area: string }
export type Shape = {
	solids: { GunPacket.Solid },
	center: Vector3, -- of the big box around all of them
	size: Vector3,
}

local GunRay = {}

-- The monsters of the test panel (server/GunLab): only their owner's guns see them, and
-- no other attack does.
GunRay.LAB_TAG = "GunLabTarget"

local BROAD = 14 -- studs around the root in which all of a body is
local HEAD_BIAS = 0.6 -- a head this far behind the front of the body still counts as hit
local SMALL = { "finger", "thumb", "index", "middle", "ring", "pinky", "toe", "eye", "jaw", "hair" }

type Line = { from: number, to: number, kind: Kind } -- places in `bones`
type Skin = { bones: { Bone }, lines: { Line } }

-- Made once per body.
local skins: { [Model]: Skin } = setmetatable({}, { __mode = "k" }) :: any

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

local function skinOf(model: Model): Skin
	local found = skins[model]
	if found then
		return found
	end
	local skin: Skin = { bones = {}, lines = {} }
	local places: { [Bone]: number } = {}
	local function placeOf(bone: Bone): number
		local place = places[bone]
		if not place then
			table.insert(skin.bones, bone)
			place = #skin.bones
			places[bone] = place
		end
		return place
	end
	for _, bone in model:GetDescendants() do
		if bone:IsA("Bone") then
			local kind = kindOf(bone.Name)
			local parent = bone.Parent
			if kind and parent and parent:IsA("Bone") then
				-- The neck itself still belongs to the body.
				local neck = kind == "Head" and string.find(string.lower(bone.Name), "neck", 1, true) ~= nil
				table.insert(skin.lines, {
					from = placeOf(parent),
					to = placeOf(bone),
					kind = if neck then "Limb" else kind,
				})
			end
		end
	end
	if #skin.lines > 0 then -- not while it's still streaming in
		skins[model] = skin
	end
	return skin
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

local function slab(p: number, d: number, half: number, near: number, far: number): (number, number)
	if math.abs(d) < 1e-6 then
		if math.abs(p) > half then
			return math.huge, -math.huge
		end
		return near, far
	end
	local one, two = (-half - p) / d, (half - p) / d
	return math.max(near, math.min(one, two)), math.min(far, math.max(one, two))
end

local function intoBox(from: Vector3, way: Vector3, half: Vector3): number?
	local near, far = slab(from.X, way.X, half.X, 0, math.huge)
	near, far = slab(from.Y, way.Y, half.Y, near, far)
	near, far = slab(from.Z, way.Z, half.Z, near, far)
	return if near <= far then near else nil
end

-- Whether the ray comes close enough to a body with its root here to look at it at all.
function GunRay.passes(root: Vector3, origin: Vector3, direction: Vector3, range: number, more: number?): boolean
	local reach = BROAD + (more or 0)
	local t = math.clamp((root - origin):Dot(direction), 0, range)
	return (origin + direction * t - root).Magnitude <= reach
end

-- Where everything on the body is right now.
function GunRay.read(model: Model, root: BasePart): Shape
	local solids: { GunPacket.Solid } = {}
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local function add(solid: GunPacket.Solid, least: Vector3, most: Vector3)
		table.insert(solids, solid)
		low, high = low:Min(least), high:Max(most)
	end

	local skin = skinOf(model)
	if #skin.lines > 0 then
		local thick = Config.Bodies[model:GetAttribute("Rig") :: any] or Config.Bodies.Default
		local at: { Vector3 } = table.create(#skin.bones)
		for i, bone in skin.bones do
			at[i] = bone.TransformedWorldCFrame.Position
		end
		for _, line in skin.lines do
			local a, b = at[line.from], at[line.to]
			local radius = thick[line.kind]
			if line.kind == "Head" then
				-- The bone is at the bottom of the head, which goes on the same way.
				local way = b - a
				a, b = b, if way.Magnitude > 0.01 then b + way.Unit * thick.Head else b
			end
			local around = Vector3.one * radius
			add({ kind = line.kind, a = a, b = b, radius = radius }, a:Min(b) - around, a:Max(b) + around)
		end
	else
		for _, part in model:GetChildren() do
			if part:IsA("BasePart") and part ~= root and part.Transparency < 1 then
				local frame, size = part.CFrame, part.Size
				local around = Vector3.one * size.Magnitude / 2
				local place = frame.Position
				local kind = if part.Name == "Head" then "Head" elseif part.Name == "Torso" then "Torso" else "Limb"
				add(
					{ kind = kind, a = place, b = place, radius = 0, frame = frame, size = size },
					place - around,
					place + around
				)
			end
		end
	end
	if #solids == 0 then
		return { solids = solids, center = root.Position, size = Vector3.zero }
	end
	return { solids = solids, center = (low + high) / 2, size = high - low }
end

-- Whether the ray hits a body that was read. `shift` moves the body (to where it was a
-- moment ago); `slack` and `headSlack` make it that much thicker.
function GunRay.hits(
	shape: Shape,
	origin: Vector3,
	direction: Vector3,
	range: number,
	shift: Vector3?,
	slack: number?,
	headSlack: number?
): Hit?
	if #shape.solids == 0 then
		return nil
	end
	if shift then
		origin -= shift -- the same as moving the body
	end
	local grow, headGrow = slack or 0, headSlack or slack or 0
	local all = intoBox(origin - shape.center, direction, shape.size / 2 + Vector3.one * math.max(grow, headGrow))
	if not all or all > range then
		return nil
	end

	local best, head, area = math.huge, math.huge, "Limb"
	for _, solid in shape.solids do
		local isHead = solid.kind == "Head"
		local more = if isHead then headGrow else grow
		local frame, size = solid.frame, solid.size
		local distance = if frame and size
			then intoBox(
				frame:PointToObjectSpace(origin),
				frame:VectorToObjectSpace(direction),
				size / 2 + Vector3.one * more
			)
			else intoLine(origin, direction, solid.a, solid.b, solid.radius + more)
		if distance and distance <= range then
			if isHead then
				head = math.min(head, distance)
			elseif distance < best then
				best, area = distance, solid.kind
			end
		end
	end

	-- (The slack makes the body start earlier than the head.)
	if head <= best + HEAD_BIAS + math.max(grow - headGrow, 0) and head < math.huge then
		return { distance = head, head = true, area = "Head" }
	end
	return if best < math.huge then { distance = best, head = false, area = area } else nil
end

-- All three steps at once, for a single ray.
function GunRay.body(model: Model, root: BasePart, origin: Vector3, direction: Vector3, range: number): Hit?
	if not GunRay.passes(root.Position, origin, direction, range) then
		return nil
	end
	return GunRay.hits(GunRay.read(model, root), origin, direction, range)
end

-- Everyone alive that this shooter's bullets can hit.
function GunRay.targets(shooter: Model): { Targets.Target }
	local list: { Targets.Target } = {}
	for _, target in Targets.hittable(shooter) do
		if Config.TargetRoles[target.model:GetAttribute("Role") :: any] then
			table.insert(list, target)
		end
	end
	local lab = CollectionService:GetTagged(GunRay.LAB_TAG)
	if #lab > 0 then
		local player = Players:GetPlayerFromCharacter(shooter)
		for _, model in lab do
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local root = model:FindFirstChild("HumanoidRootPart")
			if
				player
				and model:IsA("Model")
				and model:GetAttribute("LabOwner") == player.UserId
				and model:IsDescendantOf(workspace)
				and humanoid
				and humanoid.Health > 0
				and root
				and root:IsA("BasePart")
			then
				table.insert(list, { model = model, humanoid = humanoid, root = root })
			end
		end
	end
	return list
end

-- The bodies that bullets don't take for walls, until someone comes or goes.
local bodies: { Instance }? = nil
for _, tag in { "Fighter", GunRay.LAB_TAG } do
	local function changed()
		bodies = nil
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(changed)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(changed)
end

type Cast = (origin: Vector3, offset: Vector3) -> RaycastResult?
local casters: { [Model]: { cast: Cast, params: RaycastParams, bodies: { Instance }? } } =
	setmetatable({}, { __mode = "k" }) :: any

-- The first solid thing on the way. Bodies aren't one: bullets fly through friends.
function GunRay.caster(shooter: Model): Cast
	local known = bodies
	if not known then
		known = CollectionService:GetTagged("Fighter")
		for _, model in CollectionService:GetTagged(GunRay.LAB_TAG) do
			table.insert(known, model)
		end
		bodies = known
	end
	local caster = casters[shooter]
	if not caster then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.RespectCanCollide = true
		caster = {
			params = params,
			bodies = nil,
			cast = function(origin: Vector3, offset: Vector3): RaycastResult?
				return workspace:Raycast(origin, offset, params)
			end,
		}
		casters[shooter] = caster
	end
	if caster.bodies ~= known then
		caster.bodies = known
		local ignore = table.clone(known :: { Instance })
		table.insert(ignore, shooter)
		caster.params.FilterDescendantsInstances = ignore
	end
	return caster.cast
end

return GunRay
