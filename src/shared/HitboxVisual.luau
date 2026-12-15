--!strict
-- Builds the translucent red debug box used by /hitboxes (client and server).

local HitboxVisual = {}

local RED = Color3.fromRGB(255, 0, 0)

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

return HitboxVisual
