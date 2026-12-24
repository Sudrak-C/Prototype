--!strict
-- The real 3D scene the survivor loadout menu can use instead of its black
-- viewport, like a lobby in the world. Set up in LOADOUT_SCENE.md.
--   client/Armory/WorldStage   finds the scene, moves the camera, shows the character
--   server/SceneDev            /scene builds or removes a placeholder scene

local LoadoutSceneConfig = {
	-- What the menu looks for in Workspace when it opens. With no such model, or
	-- one without both parts, the menu uses its viewport as before.
	ModelName = "LoadoutScene",
	CameraPart = "SceneCamera", -- the camera goes to its CFrame (looking out of its front face)
	StandPart = "SceneStand", -- the character's feet go on its bottom, facing its front face

	-- The camera flying to the scene and back.
	CameraTime = 0.6,
	CameraStyle = Enum.EasingStyle.Sine,
	CameraDirection = Enum.EasingDirection.InOut,
	-- Degrees; 0 = keep the player's. A "FieldOfView" attribute on the camera
	-- part overrides it for that scene.
	FieldOfView = 0,

	-- The character: a copy of the player as the Survivor, only on their screen.
	-- "" = the character's own idle (its Animate script), or else
	-- ArmoryUiConfig.AvatarIdle.
	IdleAnimation = "",
	DragSpeed = 0.5, -- degrees per pixel of dragging across the middle

	-- /scene: a placeholder to try it out. Positions are studs from Origin,
	-- high above the map so it's out of the way.
	Command = "/scene",
	Placeholder = {
		Origin = Vector3.new(0, 800, 0),
		Floor = { Size = Vector3.new(44, 1, 44), Color = Color3.fromRGB(58, 57, 56), Material = Enum.Material.Slate },
		Ceiling = { Height = 16, Color = Color3.fromRGB(40, 40, 42), Material = Enum.Material.Concrete },
		-- Each { Position (centre, on the floor), Size }.
		Walls = {
			{ Position = Vector3.new(0, 0, -14), Size = Vector3.new(44, 16, 1.5) },
			{ Position = Vector3.new(-14, 0, 0), Size = Vector3.new(1.5, 16, 44) },
			{ Position = Vector3.new(14, 0, 0), Size = Vector3.new(1.5, 16, 44) },
			{ Position = Vector3.new(0, 0, 22), Size = Vector3.new(44, 16, 1.5) },
		},
		WallColor = Color3.fromRGB(82, 78, 74),
		WallMaterial = Enum.Material.Brick,
		Crates = {
			{ Position = Vector3.new(-7, 0, -9), Size = Vector3.new(4, 4, 4), Turn = 12 },
			{ Position = Vector3.new(-7.5, 4, -9.5), Size = Vector3.new(3, 3, 3), Turn = -20 },
			{ Position = Vector3.new(6.5, 0, -10), Size = Vector3.new(5, 3, 3), Turn = -8 },
			{ Position = Vector3.new(9, 0, -4), Size = Vector3.new(3, 2.5, 3), Turn = 30 },
		},
		CrateColor = Color3.fromRGB(104, 88, 70),
		CrateMaterial = Enum.Material.WoodPlanks,
		-- The lamp hanging over the character: the key light.
		Lamp = {
			Position = Vector3.new(1.5, 11, -2),
			Size = Vector3.new(1.4, 0.8, 1.4),
			Color = Color3.fromRGB(200, 200, 196),
			Material = Enum.Material.Metal,
			LightColor = Color3.fromRGB(214, 220, 232),
			Brightness = 4,
			Range = 34,
			Shadows = true,
		},
		-- A soft fill from in front, by the camera, so the side facing it isn't
		-- black. No shadows; an invisible part holds it.
		Fill = {
			Position = Vector3.new(3, 7, 7),
			LightColor = Color3.fromRGB(236, 226, 210),
			Brightness = 1.2,
			Range = 30,
			Shadows = false,
		},
		-- The markers: where the character stands and faces, and the camera.
		Stand = { Position = Vector3.new(0, 0, -3), Facing = Vector3.new(-7, 0, 10) }, -- three-quarter to the camera
		-- Looks a little left of the character, so it stands right of the screen's
		-- middle, between the menu's left side and its weapons.
		Camera = { Position = Vector3.new(1, 5, 10), LookAt = Vector3.new(-2.2, 3.3, -3) },
		CameraFieldOfView = 45,
	},
}

return LoadoutSceneConfig
