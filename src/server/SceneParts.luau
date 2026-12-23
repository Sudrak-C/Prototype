--!strict
-- The parts the placeholder scenes are made of (SceneDev, ForestScene).

local LoadoutSceneConfig = require(game:GetService("ReplicatedStorage").Shared.LoadoutSceneConfig)

local SceneParts = {}

function SceneParts.part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local new = Instance.new("Part")
	new.Name = name
	new.Anchored = true
	new.Size = size
	new.CFrame = cframe
	new.Color = color
	new.Material = material
	new.TopSurface = Enum.SurfaceType.Smooth
	new.BottomSurface = Enum.SurfaceType.Smooth
	new.Parent = parent
	return new
end

-- Invisible, not solid, not hit by rays or touches.
function SceneParts.marker(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local new = SceneParts.part(parent, name, size, cframe, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	new.Transparency = 1
	new.CanCollide = false
	new.CanQuery = false
	new.CanTouch = false
	new.CastShadow = false
	return new
end

-- Where the model stands: `feet` is on the floor, `facing` the way it faces.
function SceneParts.stand(parent: Instance, feet: Vector3, facing: Vector3)
	local size = Vector3.new(2, 0.2, 2)
	local at = feet + Vector3.new(0, size.Y / 2, 0)
	SceneParts.marker(parent, LoadoutSceneConfig.StandPart, size, CFrame.lookAt(at, at + facing * Vector3.new(1, 0, 1)))
end

function SceneParts.camera(parent: Instance, position: Vector3, lookAt: Vector3, fieldOfView: number)
	local new = SceneParts.marker(parent, LoadoutSceneConfig.CameraPart, Vector3.one, CFrame.lookAt(position, lookAt))
	new:SetAttribute("FieldOfView", fieldOfView)
end

return SceneParts
