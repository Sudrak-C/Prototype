--!strict
-- Builds the translucent debug shapes used by /hitboxes (client and server):
-- red boxes and balls, yellow cones.

local Types = require(script.Parent.CombatTypes)

local HitboxVisual = {}

local RED = Color3.fromRGB(255, 0, 0)
local YELLOW = Color3.fromRGB(255, 200, 0)
local CONE_STEP = 10 -- degrees per piece of the curved side

-- Returns an unparented, purely visual part.
function HitboxVisual.make(size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = "HitboxDebug"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = RED
	part.Transparency = 0.7
	part.Size = size
	part.CFrame = cframe

	local outline = Instance.new("SelectionBox")
	outline.Adornee = part
	outline.Color3 = RED
	outline.LineThickness = 0.03
	outline.Parent = part

	return part
end

-- Same, as a ball.
function HitboxVisual.makeSphere(radius: number, center: Vector3): Part
	local part = HitboxVisual.make(Vector3.one * radius * 2, CFrame.new(center))
	part.Shape = Enum.PartType.Ball
	part:ClearAllChildren() -- no box outline
	return part
end

-- The walls around a cone, unparented. Move it with PivotTo(frame).
function HitboxVisual.makeCone(cone: Types.ConeDef, frame: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "HitboxDebug"
	model.WorldPivot = CFrame.identity
	local height = cone.Height * 2
	local function wall(angle: number, distance: number, size: Vector3)
		local part = HitboxVisual.make(size, CFrame.Angles(0, math.rad(angle), 0) * CFrame.new(0, 0, -distance))
		part:ClearAllChildren()
		part.Color = YELLOW
		part.Parent = model
	end

	local pieces = math.max(1, math.ceil(cone.Angle / CONE_STEP))
	local step = cone.Angle / pieces
	local half = math.rad(step / 2)
	for i = 1, pieces do
		wall(
			-cone.Angle / 2 + step * (i - 0.5),
			cone.Radius * math.cos(half),
			Vector3.new(2 * cone.Radius * math.sin(half), height, 0.05)
		)
	end
	for _, side in { -1, 1 } do
		wall(side * cone.Angle / 2, cone.Radius / 2, Vector3.new(0.05, height, cone.Radius))
	end
	model:PivotTo(frame)
	return model
end

return HitboxVisual
