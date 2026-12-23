--!strict
-- The 3D model in the middle of the shop: the entity's rig on a platform (none
-- when Preview.ShowPlatform is off, as in the armory),
-- playing its idle, or a black silhouette of it if the player doesn't own it.
-- The armory shows the player's own avatar with it (showModel).
-- Drag to turn it; left alone it turns slowly by itself.
-- The camera goes round the model, so the rig is never moved by the rotation.
-- The platform and camera are fitted to the animated pose (ModelBounds).
-- Every new model fades in and rises a little (ShopUiConfig.Motion).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local ModelBounds = require(script.Parent.ModelBounds)

export type ModelOptions = {
	idle: string, -- "rbxassetid://..." or "" for a static pose
	yaw: number, -- degrees
	locked: boolean, -- shown as a silhouette
	accent: Color3, -- the ring around the platform
	name: string, -- for warnings
}

export type Preview = {
	-- `accent` colours the ring around the platform.
	show: (entity: Config.Entity, locked: boolean, accent: Color3) -> (),
	-- A copy of `template` (nil = NO MODEL). The template isn't changed.
	showModel: (template: Model?, options: ModelOptions) -> (),
	clear: () -> (), -- removes the model and stops its animation
	-- The light and the fill at `level` times their brightness (1 = as configured).
	setBrightness: (level: number) -> (),
	-- A new light colour and fill (instead of Preview's), over `seconds`.
	setLighting: (color: Color3, fill: Color3, seconds: number) -> (),
	-- Turns the model up to `degrees` towards the camera and back over `seconds`.
	-- When it already faces the camera it twists that far to one side instead.
	turn: (degrees: number, seconds: number) -> (),
	destroy: () -> (),
}

local Preview = {}

local Settings = Ui.Preview
-- For NO MODEL.
local EMPTY: ModelBounds.Box = {
	low = 0,
	high = 6,
	centre = Vector3.zero,
	radius = 2.5,
	min = Vector3.new(-2.5, 0, -2.5),
	max = Vector3.new(2.5, 6, 2.5),
}

function Preview.findAnimator(model: Model): Animator
	local animator = model:FindFirstChildWhichIsA("Animator", true)
	if animator then
		return animator
	end
	local owner: Instance? = model:FindFirstChildWhichIsA("AnimationController", true)
		or model:FindFirstChildWhichIsA("Humanoid", true)
	if not owner then
		owner = Rough.new("AnimationController", {}, model)
	end
	return Rough.new("Animator", {}, owner)
end

-- Raw Mixamo clips expect the mesh's own pivot on the floor, facing forward.
-- Rigs with a MeshOffset weld hold it differently, and in the game their
-- AlignMixamoAnimations script makes up for that on every frame. That script
-- isn't here, so the whole copy is put where the clip expects it.
function Preview.alignToMixamo(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart")
	local offset = root and root:FindFirstChild("MeshOffset")
	local mesh = offset and offset:IsA("Weld") and offset.Part1
	if mesh and mesh:FindFirstChild("mixamorig:Hips") then
		local floor = model:GetPivot()
		model:PivotTo(floor * mesh:GetPivot():Inverse() * floor)
	end
end

-- Black from every side: no textures, no colours.
function Preview.makeSilhouette(model: Model, color: Color3?)
	for _, object in model:GetDescendants() do
		if object:IsA("SurfaceAppearance") or object:IsA("Decal") then
			object:Destroy()
		elseif object:IsA("BasePart") then
			object.Color = color or Settings.SilhouetteColor
			object.Material = Enum.Material.SmoothPlastic
			object.Reflectance = 0
			if object:IsA("MeshPart") then
				object.TextureID = ""
			end
		elseif object:IsA("SpecialMesh") then
			object.TextureId = ""
		end
	end
end

local function makeDisc(parent: Instance, color: Color3, material: Enum.Material): Part
	return Rough.new("Part", {
		Shape = Enum.PartType.Cylinder,
		Anchored = true,
		Material = material,
		Color = color,
		TopSurface = Enum.SurfaceType.Smooth,
		BottomSurface = Enum.SurfaceType.Smooth,
	}, parent)
end

-- Fills `parent`, which must already be on screen (animations only load inside
-- the game). The model stays within `share` of its width, in the middle.
-- `overrides` replaces some of ShopUiConfig.Preview (and ModelFadeTime /
-- ModelRise of ShopUiConfig.Motion) for this preview only.
function Preview.new(parent: GuiObject, share: number, overrides: { [string]: any }?): Preview
	local Settings: typeof(Ui.Preview) = if overrides
		then setmetatable(table.clone(overrides), { __index = Ui.Preview }) :: any
		else Ui.Preview
	local fadeTime: number = (overrides and overrides.ModelFadeTime) or Ui.Motion.ModelFadeTime
	local rise: number = (overrides and overrides.ModelRise) or Ui.Motion.ModelRise

	local view = Rough.new("ViewportFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Settings.Ambient,
		LightColor = Settings.LightColor,
		ZIndex = 1,
	}, parent)
	local camera = Rough.new("Camera", { FieldOfView = Settings.FieldOfView }, view)
	view.CurrentCamera = camera
	local world = Rough.new("WorldModel", {}, view)

	-- A rough stone disc with a thin flat ring around its top edge. The texture
	-- is on the Right face, which is the one on top once the cylinder stands.
	local platform = makeDisc(view, Settings.Platform.Color, Settings.Platform.Material)
	local ring = makeDisc(view, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	local wear: Texture? = nil
	if Settings.Platform.Texture ~= "" then
		wear = Rough.new("Texture", {
			Texture = Settings.Platform.Texture,
			Face = Enum.NormalId.Right,
			Color3 = Settings.Platform.TextureColor,
			Transparency = 1 - Settings.Platform.TextureOpacity,
		}, platform)
	end
	if not Settings.ShowPlatform then
		platform.Transparency, ring.Transparency = 1, 1
		if wear then
			wear.Transparency = 1
		end
	end

	local noModel = Rough.text(parent, Ui.Text.NoModel, 40, UiConfig.Colors.OutlineDim)
	noModel.Visible = false

	-- On top, so that dragging doesn't reach the game.
	local handle = Rough.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		ZIndex = 10,
	}, parent)

	local model: Model? = nil
	local track: AnimationTrack? = nil
	local measuring: ModelBounds.ModelBounds? = nil -- still looking at the idle's poses
	local samples = 0
	local revealBy = 0 -- show the model now even if it hasn't been measured
	local shownAt = os.clock() -- when the fade-in started; the empty platform fades in too

	local box = EMPTY
	local aspect = 1 -- of the view; update() corrects it
	local orbit = 0 -- degrees the camera has gone round from the front
	local target, eyeHeight, distance = Vector3.zero, 0, 10
	local pitch = 0 -- radians the camera looks up
	local drag: InputObject? = nil
	local dragX = 0
	local basePivot = CFrame.identity -- the model's own, before a turn
	local baseYaw = 0 -- radians it was turned by when shown
	local turning: { from: number, seconds: number, angle: number }? = nil

	local function clear()
		measuring = nil
		if track then
			track:Stop(0)
			track:Destroy()
			track = nil
		end
		if model then
			model:Destroy()
			model = nil
		end
	end

	-- Moves the camera back until the model fits with CameraMargin above and
	-- beside it, and the platform fits below it, from every side. Then tilts it so
	-- that both together are in the middle of the view.
	local function placeCamera(thickness: number, ringRadius: number)
		local height = box.high - box.low
		target = Vector3.new(box.centre.X, (box.low + box.high) / 2, box.centre.Z)
		eyeHeight = (Settings.CameraHeight - 0.5) * height

		local fov = math.rad(Settings.FieldOfView)
		local margin = math.clamp(Settings.CameraMargin, 0, 0.45)
		local halfWidth = math.tan(fov / 2) * aspect * share
		local above = height / 2 - eyeHeight -- from the camera's height to the top...
		local below = height / 2 + eyeHeight -- ...and down to the feet

		-- Everything turns, so what has to fit is the circles it makes. The angle
		-- up to the highest point of one, `rise` above the camera.
		local function angle(rise: number, radius: number, from: number): number
			return math.atan(rise / (if rise > 0 then from - radius else from + radius))
		end
		local function across(radius: number, from: number): number
			return radius / math.sqrt(from * from - radius * radius)
		end
		-- The highest and lowest angles in view, the margin included.
		local function extent(from: number): (number, number)
			local top = angle(above, box.radius, from)
			return top + margin * fov, -angle(below + thickness, ringRadius, from)
		end
		local function fits(from: number): boolean
			local top, bottom = extent(from)
			return top - bottom <= fov
				and math.atan(above / from) + math.atan(below / from) <= Settings.ModelHeightFraction * fov
				and across(box.radius, from) <= halfWidth * (1 - 2 * margin)
				and across(ringRadius, from) <= halfWidth
		end

		local near = math.max(box.radius, ringRadius) * 1.01
		local far = near + math.max(height, 1)
		while not fits(far) and far < 1e5 do
			near, far = far, far * 2
		end
		for _ = 1, 24 do
			local middle = (near + far) / 2
			if fits(middle) then
				far = middle
			else
				near = middle
			end
		end
		distance = far
		local top, bottom = extent(far)
		pitch = (top + bottom) / 2
	end

	-- Puts the platform right under the model's lowest point, then the camera.
	local function setBox(new: ModelBounds.Box)
		box = new
		local settings = Settings.Platform
		local height = box.high - box.low
		local radius = math.max(box.radius * 2 * settings.Radius, height * settings.MinRadius)
		local thickness = height * settings.Thickness
		local ringRadius = radius * (1 + settings.RingWidth)
		local ringThickness = height * settings.RingThickness
		local top = CFrame.new(box.centre.X, box.low, box.centre.Z)
		local upright = CFrame.Angles(0, 0, math.pi / 2) -- cylinders lie along X
		platform.Size = Vector3.new(thickness, radius * 2, radius * 2)
		platform.CFrame = top * CFrame.new(0, -thickness / 2, 0) * upright
		ring.Size = Vector3.new(ringThickness, ringRadius * 2, ringRadius * 2)
		ring.CFrame = top * CFrame.new(0, -ringThickness * 0.7, 0) * upright -- just below the top
		if wear then
			local tile = radius * 2 * settings.TextureScale
			wear.StudsPerTileU, wear.StudsPerTileV = tile, tile
		end
		if Settings.ShowPlatform then
			placeCamera(thickness, ringRadius)
		else
			placeCamera(0, box.radius) -- nothing under the feet to fit
		end
	end

	local function showModel(template: Model?, options: ModelOptions)
		clear()
		ring.Color = options.accent
		orbit = 0
		shownAt = os.clock()
		noModel.Visible = template == nil
		if not template then
			setBox(EMPTY)
			return
		end

		local clone = template:Clone()
		clone:PivotTo(CFrame.Angles(0, math.rad(options.yaw), 0))
		baseYaw = math.rad(options.yaw)
		if options.idle ~= "" then
			Preview.alignToMixamo(clone)
		end
		basePivot = clone:GetPivot()
		turning = nil
		if options.locked and Settings.LockedSilhouette then
			Preview.makeSilhouette(clone, Settings.SilhouetteColor)
		end
		clone.Parent = world
		model = clone
		local bounds = ModelBounds.new(clone)
		setBox(if bounds then bounds.box() else EMPTY)

		if options.idle ~= "" then
			local animation = Instance.new("Animation")
			animation.AnimationId = options.idle
			local animator = Preview.findAnimator(clone)
			local ok, loaded = pcall(animator.LoadAnimation, animator, animation)
			if ok then
				loaded.Looped = true
				loaded.Priority = Enum.AnimationPriority.Idle
				loaded:Play(0)
				track = loaded
				measuring = bounds
				samples = 0
				revealBy = os.clock() + Settings.LoadTimeout
			else
				warn(`[Shop] couldn't load the idle of {options.name}: {loaded}`)
			end
		end
	end

	local function show(entity: Config.Entity, locked: boolean, accent: Color3)
		local folder = ReplicatedStorage:FindFirstChild("ShopModels")
		local template = folder and folder:FindFirstChild(entity.Name)
		showModel(if template and template:IsA("Model") then template else nil, {
			idle = entity.IdleAnimation,
			yaw = entity.Yaw,
			locked = locked,
			accent = accent,
			name = entity.Name,
		})
	end

	-- Steps through the whole idle, one pose per frame, and frames all of them.
	-- Each frame sees the pose that was asked for on the one before.
	local function measure()
		local bounds, playing = measuring, track
		if not (bounds and playing) or playing.Length == 0 then
			return
		end
		if bounds.sample() then
			samples += 1
		end
		if samples < Settings.PoseSamples then
			playing.TimePosition = playing.Length * samples / Settings.PoseSamples
		else
			playing.TimePosition = 0
			measuring = nil
			setBox(bounds.box())
		end
	end

	local function update(dt: number)
		measure()
		local size = view.AbsoluteSize
		local newAspect = if size.Y > 0 then size.X / size.Y else aspect
		if newAspect ~= aspect then
			aspect = newAspect
			setBox(box)
		end
		if not drag then
			orbit -= Settings.SpinSpeed * dt
		end
		local frame = CFrame.new(target)
			* CFrame.Angles(0, math.pi + math.rad(orbit), 0)
			* CFrame.new(0, eyeHeight, distance)
			* CFrame.Angles(pitch, 0, 0)
		camera.CFrame = frame
		-- The light stays with the viewer, as if the model itself turned.
		view.LightDirection = frame:VectorToWorldSpace(Settings.LightDirection)
		-- Hidden while it's being measured, unless that takes too long. Then it
		-- fades in, rising the last few pixels (cubic out).
		local now = os.clock()
		local hidden = measuring ~= nil and now < revealBy
		if hidden then
			shownAt = now
		end
		local t = if fadeTime > 0 then math.clamp((now - shownAt) / fadeTime, 0, 1) else 1
		local eased = 1 - (1 - t) ^ 3
		view.ImageTransparency = if hidden then 1 else 1 - eased
		view.Position = UDim2.fromOffset(0, rise * (1 - eased))

		-- A turn: out to its angle and back, on a sine.
		local turn, current = turning, model
		if turn and current then
			local progress = (now - turn.from) / turn.seconds
			local yaw = if progress >= 1 then 0 else turn.angle * math.sin(math.pi * progress)
			if progress >= 1 then
				turning = nil
			end
			current:PivotTo(CFrame.new(basePivot.Position) * CFrame.Angles(0, yaw, 0) * basePivot.Rotation)
		end
	end

	local lightColor, ambient = Settings.LightColor, Settings.Ambient
	local brightness = 1
	local lightTween: Tween? = nil
	local function paintLight(seconds: number)
		local black = Color3.new(0, 0, 0)
		local amount = 1 - math.clamp(brightness, 0, 1)
		local goal = { LightColor = lightColor:Lerp(black, amount), Ambient = ambient:Lerp(black, amount) }
		if lightTween then
			lightTween:Cancel()
			lightTween = nil
		end
		if seconds > 0 then
			local tween = TweenService:Create(view, TweenInfo.new(seconds, Enum.EasingStyle.Quad), goal)
			lightTween = tween
			tween:Play()
		else
			view.LightColor, view.Ambient = goal.LightColor, goal.Ambient
		end
	end

	local function setBrightness(level: number)
		brightness = level
		paintLight(0)
	end

	local function setLighting(color: Color3, fill: Color3, seconds: number)
		lightColor, ambient = color, fill
		paintLight(seconds)
	end

	local function turn(degrees: number, seconds: number)
		if not model or seconds <= 0 then
			return
		end
		-- The camera has gone round by `orbit`; the model faces it when turned as much.
		local towards = math.rad(orbit) - baseYaw
		towards = (towards + math.pi) % (2 * math.pi) - math.pi
		local most = math.rad(degrees)
		local angle = if math.abs(towards) > math.rad(5)
			then math.sign(towards) * math.min(math.abs(towards), most)
			else most
		turning = { from = os.clock(), seconds = seconds, angle = angle }
	end

	handle.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if not drag and (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch) then
			drag = input
			dragX = input.Position.X
		end
	end)
	-- These see the mouse outside the preview too. Removed in destroy().
	local connections = {
		UserInputService.InputChanged:Connect(function(input)
			local current = drag
			if not current then
				return
			end
			local mouse = current.UserInputType == Enum.UserInputType.MouseButton1
				and input.UserInputType == Enum.UserInputType.MouseMovement
			if mouse or input == current then
				orbit -= (input.Position.X - dragX) * Settings.DragSpeed
				dragX = input.Position.X
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			local current = drag
			if current and (input == current or input.UserInputType == Enum.UserInputType.MouseButton1) then
				drag = nil
			end
		end),
		RunService.RenderStepped:Connect(update),
	}
	setBox(EMPTY)

	return {
		show = show,
		showModel = showModel,
		clear = clear,
		setBrightness = setBrightness,
		setLighting = setLighting,
		turn = turn,
		destroy = function()
			for _, connection in connections do
				connection:Disconnect()
			end
			clear()
			view:Destroy()
		end,
	}
end

return Preview
