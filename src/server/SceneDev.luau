--!strict
-- Dev command: /scene builds a placeholder LoadoutScene high above the map, so
-- the survivor loadout menu shows the character in a real place instead of its
-- viewport. /scene again removes it. A real LoadoutScene (one without the
-- Placeholder attribute) is never removed or replaced. Settings in
-- LoadoutSceneConfig.Placeholder; setting up a real one: LOADOUT_SCENE.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.LoadoutSceneConfig)
local Commands = require(script.Parent.Commands)

local P = Config.Placeholder

local SceneDev = {}

local PLACEHOLDER = "Placeholder" -- attribute on the model this builds

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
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
local function marker(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local new = part(parent, name, size, cframe, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	new.Transparency = 1
	new.CanCollide = false
	new.CanQuery = false
	new.CanTouch = false
	new.CastShadow = false
	return new
end

local function build(): Model
	local model = Instance.new("Model")
	model.Name = Config.ModelName
	model:SetAttribute(PLACEHOLDER, true)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- every client has all of it
	local origin = P.Origin
	local floorTop = origin.Y

	local floor = P.Floor
	part(model, "Floor", floor.Size, CFrame.new(origin - Vector3.new(0, floor.Size.Y / 2, 0)), floor.Color, floor.Material)
	local ceiling = P.Ceiling
	part(
		model,
		"Ceiling",
		Vector3.new(floor.Size.X, 1, floor.Size.Z),
		CFrame.new(origin + Vector3.new(0, ceiling.Height + 0.5, 0)),
		ceiling.Color,
		ceiling.Material
	)
	for i, wall in P.Walls do
		local at = origin + wall.Position + Vector3.new(0, wall.Size.Y / 2, 0)
		part(model, "Wall" .. i, wall.Size, CFrame.new(at), P.WallColor, P.WallMaterial)
	end
	for i, crate in P.Crates do
		local at = origin + crate.Position + Vector3.new(0, crate.Size.Y / 2, 0)
		part(model, "Crate" .. i, crate.Size, CFrame.new(at) * CFrame.Angles(0, math.rad(crate.Turn), 0), P.CrateColor, P.CrateMaterial)
	end

	local lamp = P.Lamp
	local shade = part(model, "Lamp", lamp.Size, CFrame.new(origin + lamp.Position), lamp.Color, lamp.Material)
	shade.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = lamp.LightColor
	light.Brightness = lamp.Brightness
	light.Range = lamp.Range
	light.Shadows = lamp.Shadows
	light.Parent = shade

	local fill = P.Fill
	local holder = marker(model, "FillLight", Vector3.new(0.5, 0.5, 0.5), CFrame.new(origin + fill.Position))
	local soft = Instance.new("PointLight")
	soft.Color = fill.LightColor
	soft.Brightness = fill.Brightness
	soft.Range = fill.Range
	soft.Shadows = fill.Shadows
	soft.Parent = holder

	-- The stand: its bottom on the floor, its front face the way the character faces.
	local stand = P.Stand
	local standAt = origin + stand.Position + Vector3.new(0, 0.1, 0)
	marker(model, Config.StandPart, Vector3.new(2, 0.2, 2), CFrame.lookAt(standAt, standAt + stand.Facing * Vector3.new(1, 0, 1)))
	local camera = P.Camera
	local cameraPart = marker(
		model,
		Config.CameraPart,
		Vector3.new(1, 1, 1),
		CFrame.lookAt(origin + camera.Position, origin + camera.LookAt)
	)
	cameraPart:SetAttribute("FieldOfView", P.CameraFieldOfView)

	model.Parent = Workspace
	return model
end

function SceneDev.init()
	Commands.register(Config.Command, function(player)
		local existing = Workspace:FindFirstChild(Config.ModelName)
		if existing and existing:GetAttribute(PLACEHOLDER) then
			existing:Destroy()
			print(`[Scene] {player.Name} removed the placeholder {Config.ModelName}`)
		elseif existing then
			warn(`[Scene] Workspace already has a real {Config.ModelName}; /scene leaves it alone`)
		else
			build()
			print(`[Scene] {player.Name} built a placeholder {Config.ModelName}; open the loadout menu to see it`)
		end
	end)
end

return SceneDev
