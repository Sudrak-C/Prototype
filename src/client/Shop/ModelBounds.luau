--!strict
-- How much room a model takes in the pose it's actually in. Part sizes only
-- describe a skinned mesh's rest pose, and an animation can lift, lean or turn
-- it, so this follows the bones and adds how far the mesh reached past them at
-- rest.

export type Box = {
	low: number, -- world heights
	high: number,
	centre: Vector3, -- of the footprint; its Y means nothing
	radius: number, -- around the centre
	min: Vector3, -- the corners
	max: Vector3,
}

export type ModelBounds = {
	-- Adds the current pose. Returns false while no animation has moved it yet.
	sample: () -> boolean,
	-- Around every sampled pose, or the rest pose if there are none.
	box: () -> Box,
}

local ModelBounds = {}

local FLAT = Vector3.new(1, 0, 1)

local function corners(parts: { BasePart }, space: CFrame): { Vector3 }
	local points = {}
	for _, part in parts do
		local half = part.Size / 2
		for x = -1, 1, 2 do
			for y = -1, 1, 2 do
				for z = -1, 1, 2 do
					local at = part.CFrame * Vector3.new(half.X * x, half.Y * y, half.Z * z)
					table.insert(points, space:PointToObjectSpace(at))
				end
			end
		end
	end
	return points
end

local function around(points: { Vector3 }): Box
	local low, high = points[1], points[1]
	for _, point in points do
		low, high = low:Min(point), high:Max(point)
	end
	local centre = (low + high) / 2
	local radius = 0
	for _, point in points do
		radius = math.max(radius, ((point - centre) * FLAT).Magnitude)
	end
	return { low = low.Y, high = high.Y, centre = centre, radius = radius, min = low, max = high }
end

-- Call before the model's animation starts. nil if it has no parts. Every box
-- is in `frame`'s space (the world's if not given), so its sides follow that.
function ModelBounds.new(model: Model, frame: CFrame?): ModelBounds?
	local space = frame or CFrame.identity
	local all: { BasePart }, visible: { BasePart } = {}, {}
	local bones: { Bone } = {}
	local joints: { any } = {} -- everything an animation can move
	for _, object in model:GetDescendants() do
		if object:IsA("BasePart") then
			table.insert(all, object)
			if object.Transparency < 1 then
				table.insert(visible, object)
			end
		elseif object:IsA("Bone") then
			table.insert(bones, object)
			table.insert(joints, object)
		elseif object:IsA("Motor6D") or object:IsA("AnimationConstraint") then
			table.insert(joints, object)
		end
	end
	local parts = if #visible > 0 then visible else all
	if #parts == 0 then
		return nil
	end

	local function points(): { Vector3 }
		if #bones == 0 then
			return corners(parts, space)
		end
		local list = {}
		for i, bone in bones do
			list[i] = space:PointToObjectSpace(bone.TransformedWorldCFrame.Position)
		end
		return list
	end

	local rest = around(corners(parts, space))
	-- How far the mesh reaches past its bones. Nothing for models without them.
	local skeleton = around(points())
	local below = math.max(skeleton.low - rest.low, 0)
	local above = math.max(rest.high - skeleton.high, 0)
	local beside = math.max(rest.radius - skeleton.radius, 0)
	local under = (skeleton.min - rest.min):Max(Vector3.zero)
	local over = (rest.max - skeleton.max):Max(Vector3.zero)

	local sampled: { Vector3 } = {}
	return {
		sample = function()
			for _, joint in joints do
				if joint.Transform ~= CFrame.identity then
					for _, point in points() do
						table.insert(sampled, point)
					end
					return true
				end
			end
			return false
		end,
		box = function()
			if #sampled == 0 then
				return rest
			end
			local box = around(sampled)
			box.low -= below
			box.high += above
			box.radius += beside
			box.min -= under
			box.max += over
			return box
		end,
	}
end

return ModelBounds
