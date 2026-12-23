--!strict
-- The selected entity standing in a scene in the world while the shop is open:
-- the shop's own ShopScene (SHOP_SCENE.md) or, without one, the survivor
-- loadout menu's LoadoutScene. The camera flies to the scene's SceneCamera
-- and is turned so SceneStand, where the rig stands, is in the middle of the
-- gap between the shop's two sides.
-- Each rig is measured in its idle pose and scaled, up or down, until it takes
-- HeightShare of the screen's height, or less if it's too wide for the gap; its
-- DisplayScale (ShopConfig) makes it bigger than that, as far as it fits. It
-- fades in and rises a little. Lights behind it give it a rim in the tab's
-- colour, and the fog changes with the tab; in ShopScene it's also night
-- (Environment). Drag across the middle to turn it.
-- All of it is on this client only, and the light, the fog and the camera go
-- back to what they were when the shop closes. Settings in ShopUiConfig.Stage,
-- Moods and Night. Without a scene the window uses Preview instead.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local WorldStage = require(script.Parent.Parent.Armory.WorldStage)
local Environment = require(script.Parent.Environment)
local ModelBounds = require(script.Parent.ModelBounds)
local Preview = require(script.Parent.Preview)

local S = Ui.Stage

-- The gap the model stands in, as shares of the screen's width.
export type Gap = { left: number, right: number }

export type Found = { parts: WorldStage.Parts, name: string }

export type Stage = {
	-- nil = nothing on the stand.
	show: (entity: Config.Entity?, locked: boolean) -> (),
	-- The tab's rim light and fog (Ui.Moods).
	setMood: (tab: Ui.Tab, seconds: number) -> (),
	-- The screen or the gap changed size: frames it again.
	refit: () -> (),
	destroy: () -> (),
}

local Stage = {}

local UP = Vector3.yAxis
local FLAT = Vector3.new(1, 0, 1)

local function yawOf(look: Vector3): number
	return math.atan2(-look.X, -look.Z)
end

local function tween(object: Instance, seconds: number, goal: { [string]: any })
	if seconds > 0 then
		TweenService:Create(object, TweenInfo.new(seconds, Enum.EasingStyle.Quad), goal):Play()
	else
		for property, value in goal do
			(object :: any)[property] = value
		end
	end
end

-- The best scene there is (Stage.Scenes), or nil.
function Stage.find(): Found?
	for _, name in S.Scenes do
		local parts = WorldStage.find(name)
		if parts then
			return { parts = parts, name = name }
		end
	end
	return nil
end

-- Where `point` is on screen, -1..1 across and up, for a camera at `camera`.
-- nil when it's behind the camera.
local function project(camera: CFrame, point: Vector3, tanHalf: number, aspect: number): Vector2?
	local at = camera:PointToObjectSpace(point)
	local depth = -at.Z
	if depth <= 0.01 then
		return nil
	end
	return Vector2.new(at.X / (depth * tanHalf * aspect), at.Y / (depth * tanHalf))
end

-- A level view from `from` with `point` at `x`, `y` on screen (-1..1).
local function aim(from: Vector3, point: Vector3, x: number, y: number, tanHalf: number, aspect: number): CFrame
	local direction = (point - from).Unit
	local ray = Vector3.new(x * tanHalf * aspect, y * tanHalf, -1) -- towards it, seen from the camera
	-- The tilt that gives the ray the direction's height, then the turn.
	local climb = direction.Y * ray.Magnitude / math.sqrt(1 + ray.Y * ray.Y)
	local pitch = math.asin(math.clamp(climb, -1, 1)) - math.atan(ray.Y)
	local tilt = CFrame.Angles(pitch, 0, 0)
	local yaw = yawOf(direction) - yawOf(tilt * ray)
	return CFrame.new(from) * CFrame.Angles(0, yaw, 0) * tilt
end

-- `area` is where dragging turns the model (the middle of the window).
function Stage.new(area: GuiObject, found: Found, getGap: () -> Gap): Stage
	local parts = found.parts
	local own = found.name == S.Scenes[1] -- ShopScene: with the night and the key light
	local camera = Workspace.CurrentCamera
	local alive = true

	local standCFrame = parts.stand.CFrame
	local feet = (standCFrame * CFrame.new(0, -parts.stand.Size.Y / 2, 0)).Position
	local standYaw = yawOf(standCFrame.LookVector)

	local tanHalf = math.tan(math.rad(WorldStage.fieldOfView(parts)) / 2)
	local aspect = 16 / 9
	local view = parts.camera.CFrame
	local gap: Gap = { left = -1, right = -1 } -- look() sets it
	local giveBack = function() end
	-- Whether the view changed.
	local function look(): boolean
		local viewport = camera.ViewportSize
		local shape = if viewport.X > 0 and viewport.Y > 0 then viewport.X / viewport.Y else aspect
		local free = getGap()
		if shape == aspect and free.left == gap.left and free.right == gap.right then
			return false
		end
		aspect, gap = shape, free
		if S.AimCamera then
			view = aim(parts.camera.Position, feet, gap.left + gap.right - 1, 1 - 2 * S.FeetScreenY, tanHalf, aspect)
		end
		giveBack = WorldStage.takeCamera(parts, view)
		return true
	end
	look()

	-- The rim: two lights behind the model, one each side; and the key light.
	local lights = Instance.new("Folder")
	lights.Name = "ShopStageLights"
	lights.Parent = Workspace
	local rims: { PointLight } = {}
	local holders: { BasePart } = {}
	local function makeLight(name: string, look: { [string]: any }): (BasePart, PointLight)
		local holder = Rough.new("Part", {
			Name = name,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Transparency = 1,
			Size = Vector3.new(0.2, 0.2, 0.2),
			CFrame = CFrame.new(feet),
		}, lights)
		return holder, Rough.new("PointLight", look, holder)
	end
	for i = 1, 2 do
		holders[i], rims[i] = makeLight("Rim" .. i, { Brightness = 0, Range = 16, Shadows = false })
	end
	local key, keyLight = makeLight("Key", {
		Color = S.KeyColor,
		Brightness = if own then S.KeyBrightness else 0,
		Range = 16,
		Shadows = false,
	})

	local copy: Model? = nil
	local track: AnimationTrack? = nil
	local localPivot = CFrame.identity -- the copy's pivot with its feet at the origin
	local height = 5
	local dragYaw = 0
	local shownAt = 0
	local prepared = CFrame.identity -- the copy's pivot at the origin, before scaling
	local ownScale = 1 -- the rig's own Model scale
	local displayScale = 1 -- the entity's DisplayScale
	local box: ModelBounds.Box? = nil -- how big it is unscaled, once measured, in frame()'s space
	local bounds: ModelBounds.ModelBounds? = nil -- while it's being measured
	local samples = 0
	local waiting = false -- for that, before fading in
	local revealBy = 0
	local fadeParts: { Instance } = {} -- parts and decals

	local function pose(rise: number)
		local current = copy
		if current then
			current:PivotTo(CFrame.new(feet + UP * rise) * CFrame.Angles(0, standYaw + dragYaw, 0) * localPivot)
		end
	end

	-- On the stand's floor, facing the way the camera looks, but level: +X is
	-- right on screen, +Z towards the camera.
	local function frame(): CFrame
		local ahead = view.LookVector * FLAT
		return CFrame.lookAt(feet, feet + if ahead.Magnitude > 0.01 then ahead else -standCFrame.LookVector * FLAT)
	end

	local function placeLights()
		local from = frame()
		for i, holder in holders do
			local side = if i == 1 then 1 else -1
			holder.CFrame = from * CFrame.new(side * height * S.RimSide, height * S.RimHeight, -height * S.RimDistance)
			rims[i].Range = math.clamp(height * S.RimRange, 4, 60)
		end
		key.CFrame = from * CFrame.new(-height * S.KeySide, height * S.KeyHeight, height * S.KeyDistance)
		keyLight.Range = math.clamp(height * S.KeyRange, 4, 60)
	end

	-- The scale at which a model `size` big, its feet on the stand, takes `share`
	-- of the screen's height, or less: all of it, its near side too, has to stay
	-- in the gap.
	local function fitScale(size: Vector3, share: number): number
		local from = frame()
		local floor = project(view, feet, tanHalf, aspect)
		if not floor or size.Y <= 0 then
			return 1
		end
		local left, right = gap.left * 2 - 1, gap.right * 2 - 1
		local function fits(scale: number): boolean
			local top = project(view, feet + UP * size.Y * scale, tanHalf, aspect)
			if not top or top.Y - floor.Y > share * 2 then
				return false
			end
			for _, side in { -0.5, 0.5 } do
				for _, up in { 0, 1 } do
					local corner = Vector3.new(size.X * side, size.Y * up, size.Z / 2) * scale
					local at = project(view, from * corner, tanHalf, aspect)
					if not at or at.X < left or at.X > right then
						return false
					end
				end
			end
			return true
		end
		local low, high = 1e-3, 1e3
		for _ = 1, 40 do
			local middle = math.sqrt(low * high)
			if fits(middle) then
				low = middle
			else
				high = middle
			end
		end
		return low
	end

	-- Scales the measured model and puts the middle of its footprint on the
	-- stand.
	local function settle()
		local current, measured = copy, box
		if not (current and measured) then
			return
		end
		local size = measured.max - measured.min
		local scale = fitScale(size, S.HeightShare)
		if displayScale ~= 1 then
			local most = math.max(fitScale(size, S.FeetScreenY - S.TopMargin), scale)
			scale = math.min(scale * displayScale, most)
		end
		current:ScaleTo(ownScale * scale)
		height = size.Y * scale
		-- From the bottom of the box to the pivot, as the stand is turned.
		local bottom = Vector3.new(measured.centre.X, measured.min.Y, measured.centre.Z)
		local offset = frame():VectorToWorldSpace(bottom)
		local turned = CFrame.Angles(0, standYaw, 0)
		localPivot = CFrame.new((prepared.Position - turned:VectorToObjectSpace(offset)) * scale) * prepared.Rotation
		placeLights()
	end

	local function clear()
		if track then
			track:Stop(0)
			track:Destroy()
			track = nil
		end
		if copy then
			copy:Destroy()
			copy = nil
		end
		table.clear(fadeParts)
		waiting = false
		bounds = nil
		box = nil
	end

	local function show(entity: Config.Entity?, locked: boolean)
		clear()
		dragYaw = 0
		if not entity then
			return
		end
		local folder = ReplicatedStorage:FindFirstChild("ShopModels")
		local template = folder and folder:FindFirstChild(entity.Name)
		if not (template and template:IsA("Model")) then
			return
		end
		local new = WorldStage.copyOf(template)
		if not new then
			warn(`[Shop] couldn't copy {entity.Name} for the stage`)
			return
		end
		WorldStage.tidy(new)
		new.Name = "ShopModel"

		-- Its own pose first, at the origin: turned by its Yaw, Mixamo rigs put
		-- where their clips expect them.
		new:PivotTo(CFrame.Angles(0, math.rad(entity.Yaw), 0))
		if entity.IdleAnimation ~= "" then
			Preview.alignToMixamo(new)
		end
		prepared = new:GetPivot()
		ownScale = new:GetScale()
		displayScale = entity.DisplayScale or 1

		if locked and Ui.Preview.LockedSilhouette then
			Preview.makeSilhouette(new, S.SilhouetteColor)
		end
		-- Hidden until it fades in.
		for _, object in new:GetDescendants() do
			if object:IsA("BasePart") or object:IsA("Decal") then
				(object :: any).LocalTransparencyModifier = 1
				table.insert(fadeParts, object)
			end
		end

		copy = new
		localPivot = prepared
		pose(0)
		-- Parts that aren't joined to the anchored root would fall: anchor them.
		new.Parent = Workspace
		local root = new:FindFirstChild("HumanoidRootPart") or new.PrimaryPart
		if root and root:IsA("BasePart") then
			root.Anchored = true
		end
		for _, object in new:GetDescendants() do
			if object:IsA("BasePart") and not object.Anchored then
				local assembly = object.AssemblyRootPart
				if not assembly or not assembly.Anchored then
					object.Anchored = true
				end
			end
		end
		-- Measured on the stand; with an idle that's done over the next frames,
		-- pose by pose, while it's still hidden.
		local measuring = ModelBounds.new(new, frame())
		box = if measuring then measuring.box() else nil
		samples = 0
		waiting = true
		revealBy = os.clock() + Ui.Preview.LoadTimeout
		shownAt = os.clock()
		if entity.IdleAnimation ~= "" then
			local animation = Instance.new("Animation")
			animation.AnimationId = entity.IdleAnimation
			local animator = Preview.findAnimator(new)
			local ok, loaded = pcall(animator.LoadAnimation, animator, animation)
			if ok then
				loaded.Looped = true
				loaded.Priority = Enum.AnimationPriority.Idle
				loaded:Play(0)
				track = loaded
				bounds = measuring
			else
				warn(`[Shop] couldn't load the idle of {entity.Name}: {loaded}`)
			end
		end
	end

	local function setMood(tab: Ui.Tab, seconds: number)
		local mood = Ui.Moods[tab]
		for _, rim in rims do
			tween(rim, seconds, { Color = mood.Rim, Brightness = mood.RimBrightness })
		end
		local light = if own then table.clone(Ui.Night.Lighting) else {}
		light.FogColor, light.FogStart, light.FogEnd = mood.FogColor, mood.FogStart, mood.FogEnd
		Environment.set(light, own, seconds)
	end

	-- Steps through the idle, a pose per frame, measuring each (as Preview
	-- does). Whether it's done.
	local function measured(): boolean
		local measuring, playing = bounds, track
		if not (measuring and playing) then
			return true -- nothing moves it
		end
		if playing.Length == 0 then
			return false
		end
		if measuring.sample() then
			samples += 1
		end
		if samples < Ui.Preview.PoseSamples then
			playing.TimePosition = playing.Length * samples / Ui.Preview.PoseSamples
			return false
		end
		playing.TimePosition = 0
		box = measuring.box()
		bounds = nil
		return true
	end

	-- Dragging across the middle turns it.
	local handle = Rough.new("TextButton", {
		Name = "Turn",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		ZIndex = 1,
	}, area)
	local drag: InputObject? = nil
	local dragX = 0
	handle.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if not drag and (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch) then
			drag = input
			dragX = input.Position.X
		end
	end)
	local connections = {
		UserInputService.InputChanged:Connect(function(input)
			local current = drag
			if not current then
				return
			end
			local mouse = current.UserInputType == Enum.UserInputType.MouseButton1
				and input.UserInputType == Enum.UserInputType.MouseMovement
			if mouse or input == current then
				dragYaw += math.rad((input.Position.X - dragX) * S.DragSpeed)
				dragX = input.Position.X
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			local current = drag
			if current and (input == current or input.UserInputType == Enum.UserInputType.MouseButton1) then
				drag = nil
			end
		end),
		-- Waits until it's measured (or LoadTimeout), then fades in rising the
		-- last bit (cubic out).
		RunService.RenderStepped:Connect(function()
			if not copy then
				return
			end
			local now = os.clock()
			if waiting then
				if now < revealBy and not measured() then
					return
				end
				waiting = false
				shownAt = now
				settle()
			end
			local t = if S.FadeTime > 0 then math.clamp((now - shownAt) / S.FadeTime, 0, 1) else 1
			local eased = 1 - (1 - t) ^ 3
			for _, object in fadeParts do
				(object :: any).LocalTransparencyModifier = 1 - eased
			end
			pose(height * S.Rise * (1 - eased))
		end),
	}

	return {
		show = function(entity, locked)
			if alive then
				show(entity, locked)
			end
		end,
		setMood = function(tab, seconds)
			if alive then
				setMood(tab, seconds)
			end
		end,
		refit = function()
			if alive and look() and not waiting then
				settle()
			end
		end,
		destroy = function()
			if not alive then
				return
			end
			alive = false
			for _, connection in connections do
				connection:Disconnect()
			end
			handle:Destroy()
			clear()
			Environment.restore(S.MoodTime)
			lights:Destroy()
			giveBack()
		end,
	}
end

return Stage
