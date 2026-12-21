--!strict
-- The selected entity standing in the world's LoadoutScene while the shop is
-- open (the same scene as the survivor loadout menu: LoadoutSceneConfig,
-- LOADOUT_SCENE.md). The camera flies to the scene's ShopCamera part, or else
-- its SceneCamera, turned so the stand is in the middle of the screen; the
-- rig stands on ShopStand, or else SceneStand. Big rigs are shrunk until they
-- fit the view. Each selection fades in and rises a little. Lights behind it
-- give it a rim in the tab's colour, and the fog changes with the tab (red
-- rim and dark fog for Hunters, a cold blue rim and mist for Saviors). Drag
-- across the middle to turn it.
-- All of it is on this client only, and the fog and the camera go back to
-- what they were when the shop closes. Settings in ShopUiConfig.Stage and
-- ShopUiConfig.Moods. Without a scene the window uses Preview instead.

local Lighting = game:GetService("Lighting")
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
local Preview = require(script.Parent.Preview)

local S = Ui.Stage

export type Stage = {
	-- nil = nothing on the stand.
	show: (entity: Config.Entity?, locked: boolean) -> (),
	-- The tab's rim light and fog (Ui.Moods); a tab without a mood puts the
	-- world's own fog back and turns the rim off.
	setMood: (tab: string, seconds: number) -> (),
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

function Stage.find(): WorldStage.Parts?
	return WorldStage.find(S.CameraPart, S.StandPart)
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

-- The camera part's view, turned about its own position so the stand is at
-- StandScreenX of the screen's width.
local function aim(parts: WorldStage.Parts, feet: Vector3, tanHalf: number, aspect: number): CFrame
	local camera = parts.camera.CFrame
	if S.StandScreenX < 0 then
		return camera
	end
	local at = camera:PointToObjectSpace(feet)
	local now = math.atan2(at.X, -at.Z) -- right of the middle is positive
	local wanted = math.atan((S.StandScreenX * 2 - 1) * tanHalf * aspect)
	return CFrame.new(camera.Position) * CFrame.Angles(0, -(now - wanted), 0) * camera.Rotation
end

-- `area` is where dragging turns the model (the middle of the window).
function Stage.new(area: GuiObject, parts: WorldStage.Parts): Stage
	local camera = Workspace.CurrentCamera
	local alive = true

	local standCFrame = parts.stand.CFrame
	local feet = (standCFrame * CFrame.new(0, -parts.stand.Size.Y / 2, 0)).Position
	local standYaw = yawOf(standCFrame.LookVector)

	local viewport = camera.ViewportSize
	local aspect = if viewport.Y > 0 then viewport.X / viewport.Y else 16 / 9
	local tanHalf = math.tan(math.rad(WorldStage.fieldOfView(parts)) / 2)
	local view = aim(parts, feet, tanHalf, aspect)
	local giveBack = WorldStage.takeCamera(parts, view)

	-- The rim: two lights behind the model, one each side.
	local lights = Instance.new("Folder")
	lights.Name = "ShopStageLights"
	lights.Parent = Workspace
	local rims: { PointLight } = {}
	local holders: { BasePart } = {}
	for i = 1, 2 do
		local holder = Rough.new("Part", {
			Name = "Rim" .. i,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Transparency = 1,
			Size = Vector3.new(0.2, 0.2, 0.2),
			CFrame = CFrame.new(feet),
		}, lights)
		holders[i] = holder
		rims[i] = Rough.new("PointLight", { Brightness = 0, Range = 16, Shadows = false }, holder)
	end

	-- The world's fog, to put back.
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local fog = { FogColor = Lighting.FogColor, FogStart = Lighting.FogStart, FogEnd = Lighting.FogEnd }
	local air = atmosphere
		and { Density = atmosphere.Density, Color = atmosphere.Color, Decay = atmosphere.Decay, Haze = atmosphere.Haze }

	local copy: Model? = nil
	local track: AnimationTrack? = nil
	local localPivot = CFrame.identity -- the copy's pivot with its feet at the origin
	local height = 5
	local dragYaw = 0
	local shownAt = 0
	local waiting = false -- for the idle, before fading in
	local revealBy = 0
	local fadeParts: { Instance } = {} -- parts and decals

	local function pose(rise: number)
		local current = copy
		if current then
			current:PivotTo(CFrame.new(feet + UP * rise) * CFrame.Angles(0, standYaw + dragYaw, 0) * localPivot)
		end
	end

	local function placeRims()
		local towards = ((feet - view.Position) * FLAT)
		local away = if towards.Magnitude > 0.01 then towards.Unit else -standCFrame.LookVector
		local side = away:Cross(UP)
		for i, holder in holders do
			local sign = if i == 1 then 1 else -1
			holder.CFrame = CFrame.new(
				feet + away * height * S.RimDistance + side * sign * height * S.RimSide + UP * height * S.RimHeight
			)
			rims[i].Range = math.clamp(height * S.RimRange, 4, 60)
		end
	end

	-- The largest size up to 1 at which a model `size` big, standing on the
	-- stand, keeps TopMargin under the top of the screen and stays within
	-- WidthShare across the middle.
	local function fitScale(size: Vector3): number
		local right = view.RightVector * FLAT
		right = if right.Magnitude > 0.01 then right.Unit else Vector3.xAxis
		local centre = project(view, feet, tanHalf, aspect)
		local middle = if centre then centre.X else 0
		local radius = math.max(size.X, size.Z) / 2
		local function fits(scale: number): boolean
			local top = project(view, feet + UP * size.Y * scale, tanHalf, aspect)
			if not top or top.Y > 1 - 2 * S.TopMargin then
				return false
			end
			for _, sign in { -1, 1 } do
				local edge = project(view, feet + UP * size.Y * scale / 2 + right * sign * radius * scale, tanHalf, aspect)
				if not edge or math.abs(edge.X - middle) > S.WidthShare then
					return false
				end
			end
			return true
		end
		if fits(1) then
			return 1
		end
		local low, high = 0.01, 1
		for _ = 1, 20 do
			local middleScale = (low + high) / 2
			if fits(middleScale) then
				low = middleScale
			else
				high = middleScale
			end
		end
		return low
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
		-- where their clips expect them, shrunk to fit.
		new:PivotTo(CFrame.Angles(0, math.rad(entity.Yaw), 0))
		if entity.IdleAnimation ~= "" then
			Preview.alignToMixamo(new)
		end
		local _, size = new:GetBoundingBox()
		local scale = fitScale(size)
		if scale < 1 then
			new:ScaleTo(new:GetScale() * scale)
		end
		local box, scaled = new:GetBoundingBox()
		local low = box.Position.Y - scaled.Y / 2
		local pivot = new:GetPivot()
		localPivot = CFrame.new(pivot.Position.X, pivot.Position.Y - low, pivot.Position.Z) * pivot.Rotation
		-- Round the stand, not wherever the rig's pivot is.
		localPivot = CFrame.new(-box.Position.X, 0, -box.Position.Z) * localPivot
		height = scaled.Y

		if locked and Ui.Preview.LockedSilhouette then
			Preview.makeSilhouette(new, Ui.Preview.SilhouetteColor)
		end
		-- Hidden until it fades in.
		for _, object in new:GetDescendants() do
			if object:IsA("BasePart") or object:IsA("Decal") then
				(object :: any).LocalTransparencyModifier = 1
				table.insert(fadeParts, object)
			end
		end

		copy = new
		pose(height * S.Rise)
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
		placeRims()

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
			else
				warn(`[Shop] couldn't load the idle of {entity.Name}: {loaded}`)
			end
		end
	end

	local function setMood(tab: string, seconds: number)
		local mood = (Ui.Moods :: any)[tab]
		for _, rim in rims do
			tween(rim, seconds, if mood then { Color = mood.Rim, Brightness = mood.RimBrightness } else { Brightness = 0 })
		end
		if atmosphere and air then
			tween(
				atmosphere,
				seconds,
				if mood
					then {
						Density = mood.AtmosphereDensity,
						Color = mood.AtmosphereColor,
						Decay = mood.AtmosphereDecay,
						Haze = mood.AtmosphereHaze,
					}
					else air
			)
		else
			tween(
				Lighting,
				seconds,
				if mood then { FogColor = mood.FogColor, FogStart = mood.FogStart, FogEnd = mood.FogEnd } else fog
			)
		end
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
		-- Waits for the idle (or LoadTimeout), then fades in rising the last
		-- bit (cubic out).
		RunService.RenderStepped:Connect(function()
			if not copy then
				return
			end
			local now = os.clock()
			if waiting then
				local playing = track
				if not playing or playing.Length > 0 or now >= revealBy then
					waiting = false
					shownAt = now
				else
					return
				end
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
			setMood("", Ui.Stage.MoodTime) -- the world's own fog again
			lights:Destroy()
			giveBack()
		end,
	}
end

return Stage
