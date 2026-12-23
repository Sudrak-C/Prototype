--!strict
-- Dev command: /scene builds a placeholder LoadoutScene high above the map, so
-- the survivor loadout menu shows the character in a real place instead of its
-- viewport. /scene again removes it. A real LoadoutScene (one without the
-- Placeholder attribute) is never removed or replaced. Settings in
-- LoadoutSceneConfig.Placeholder; setting up a real one: LOADOUT_SCENE.md.
-- /scene shop does the same with the shop's ShopScene, a night forest
-- (ForestScene, ShopUiConfig.Scene; SHOP_SCENE.md).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.LoadoutSceneConfig)
local ShopUi = require(ReplicatedStorage.Shared.ShopUiConfig)
local Commands = require(script.Parent.Commands)
local ForestScene = require(script.Parent.ForestScene)
local SceneParts = require(script.Parent.SceneParts)

local P = Config.Placeholder

local SceneDev = {}

local PLACEHOLDER = "Placeholder" -- attribute on the models this builds

local part, marker = SceneParts.part, SceneParts.marker

local function buildRoom(model: Model)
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
	SceneParts.stand(model, origin + stand.Position, stand.Facing)
	local camera = P.Camera
	SceneParts.camera(model, origin + camera.Position, origin + camera.LookAt, P.CameraFieldOfView)
end

-- What /scene can build: Workspace models, by the word after the command.
local SCENES: { [string]: { name: string, build: (Model) -> (), menu: string } } = {
	[""] = { name = Config.ModelName, build = buildRoom, menu = "loadout menu" },
	shop = { name = ShopUi.Stage.Scenes[1], build = ForestScene.build, menu = "shop" },
}

function SceneDev.init()
	Commands.register(Config.Command, function(player, args)
		local scene = SCENES[args[1] or ""]
		if not scene then
			warn(`[Scene] {Config.Command} (the loadout menu's) | {Config.Command} shop`)
			return
		end
		local existing = Workspace:FindFirstChild(scene.name)
		if existing and existing:GetAttribute(PLACEHOLDER) then
			existing:Destroy()
			print(`[Scene] {player.Name} removed the placeholder {scene.name}`)
		elseif existing then
			warn(`[Scene] Workspace already has a real {scene.name}; {Config.Command} leaves it alone`)
		else
			local model = Instance.new("Model")
			model.Name = scene.name
			model:SetAttribute(PLACEHOLDER, true)
			model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- every client has all of it
			scene.build(model)
			model.Parent = Workspace
			print(`[Scene] {player.Name} built a placeholder {scene.name}; open the {scene.menu} to see it`)
		end
	end)
end

return SceneDev
