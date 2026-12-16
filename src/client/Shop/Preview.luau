--!strict
-- The 3D model in the middle of the shop: the entity's rig on a platform,
-- playing its idle. Drag to turn it; left alone it turns slowly by itself.
-- The camera goes round the model, so the rig is never moved by the rotation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)

export type Preview = {
	show: (entity: Config.Entity) -> (),
	clear: () -> (), -- removes the model and stops its animation
	destroy: () -> (),
}

local Preview = {}

local Settings = Ui.Preview
local EMPTY_SIZE = Vector3.new(5, 6, 5) -- frames the empty platform

-- Box around the visible parts (or all, if none are visible).
local function bounds(model: Model): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local function add(visibleOnly: boolean)
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and not (visibleOnly and part.Transparency >= 1) then
				local frame, half = part.CFrame, part.Size / 2
				local reach = frame.RightVector:Abs() * half.X
					+ frame.UpVector:Abs() * half.Y
					+ frame.LookVector:Abs() * half.Z
				low = low:Min(frame.Position - reach)
				high = high:Max(frame.Position + reach)
			end
		end
	end
	add(true)
	if low.X > high.X then
		add(false)
	end
	if low.X > high.X then
		return Vector3.zero, EMPTY_SIZE
	end
	return low, high
end

local function findAnimator(model: Model): Animator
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

local function makeDisc(parent: Instance, color: Color3): Part
	return Rough.new("Part", {
		Shape = Enum.PartType.Cylinder,
		Anchored = true,
		Material = Enum.Material.SmoothPlastic,
		Color = color,
		TopSurface = Enum.SurfaceType.Smooth,
		BottomSurface = Enum.SurfaceType.Smooth,
	}, parent)
end

-- `size` is the size of `parent` before scaling. It must already be on screen
-- (animations only load inside the game).
function Preview.new(parent: GuiObject, size: Vector2): Preview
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

	-- A dark disc on a slightly wider, thinner red one.
	local platform = makeDisc(view, Settings.Platform.Color)
	local rim = makeDisc(view, Settings.Platform.RimColor)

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
	local revealBy = 0 -- show the model now even if its idle hasn't loaded
	local orbit = 0 -- degrees the camera has gone round from the front
	local target, distance = Vector3.zero, 10
	local drag: InputObject? = nil
	local dragX = 0

	local function clear()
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

	-- Platform and camera for a model of this size, standing on y = 0.
	local function frameUp(box: Vector3)
		local settings = Settings.Platform
		local radius = math.max(math.max(box.X, box.Z) * settings.Radius, box.Y * settings.MinRadius)
		local thickness = box.Y * settings.Thickness
		-- Cylinders lie along X; stand them up.
		local upright = CFrame.Angles(0, 0, math.pi / 2)
		platform.Size = Vector3.new(thickness, radius * 2, radius * 2)
		platform.CFrame = CFrame.new(0, -thickness / 2, 0) * upright
		local rimRadius = radius * (1 + settings.RimWidth)
		rim.Size = Vector3.new(thickness * 0.6, rimRadius * 2, rimRadius * 2)
		rim.CFrame = CFrame.new(0, -thickness * 0.7, 0) * upright

		local widest = math.max(rimRadius, Vector2.new(box.X, box.Z).Magnitude / 2)
		local pitch = math.rad(Settings.Pitch)
		local tanY = math.tan(math.rad(Settings.FieldOfView) / 2)
		local tanX = tanY * size.X / size.Y
		local halfHeight = (box.Y + thickness) / 2 + widest * math.sin(pitch)
		target = Vector3.new(0, (box.Y - thickness) / 2, 0)
		distance = math.max(halfHeight / tanY, widest / tanX) * Settings.Margin + widest * 0.4
	end

	local function show(entity: Config.Entity)
		clear()
		orbit = 0
		local folder = ReplicatedStorage:FindFirstChild("ShopModels")
		local template = folder and folder:FindFirstChild(entity.Name)
		noModel.Visible = template == nil
		revealBy = 0
		if not (template and template:IsA("Model")) then
			frameUp(EMPTY_SIZE)
			return
		end

		local clone = template:Clone()
		clone:PivotTo(CFrame.Angles(0, math.rad(entity.Yaw), 0))
		local low, high = bounds(clone)
		local middle = (low + high) / 2
		clone:PivotTo(CFrame.new(-middle.X, -low.Y, -middle.Z) * clone:GetPivot())
		clone.Parent = world
		model = clone
		frameUp(high - low)

		if entity.IdleAnimation ~= "" then
			local animation = Instance.new("Animation")
			animation.AnimationId = entity.IdleAnimation
			local animator = findAnimator(clone)
			local ok, loaded = pcall(animator.LoadAnimation, animator, animation)
			if ok then
				loaded.Looped = true
				loaded.Priority = Enum.AnimationPriority.Idle
				loaded:Play(0)
				track = loaded
				revealBy = os.clock() + Settings.LoadTimeout
			else
				warn(`[Shop] couldn't load the idle of {entity.Name}: {loaded}`)
			end
		end
	end

	local function update(dt: number)
		if not drag then
			orbit -= Settings.SpinSpeed * dt
		end
		local frame = CFrame.new(target)
			* CFrame.Angles(0, math.pi + math.rad(orbit), 0)
			* CFrame.Angles(-math.rad(Settings.Pitch), 0, 0)
			* CFrame.new(0, 0, distance)
		camera.CFrame = frame
		-- The light stays with the viewer, as if the model itself turned.
		view.LightDirection = frame:VectorToWorldSpace(Settings.LightDirection)
		-- Not in its bind pose while the idle is still downloading.
		local waiting = track ~= nil and track.Length == 0 and os.clock() < revealBy
		view.ImageTransparency = if waiting then 1 else 0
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
	frameUp(EMPTY_SIZE)

	return {
		show = show,
		clear = clear,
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
