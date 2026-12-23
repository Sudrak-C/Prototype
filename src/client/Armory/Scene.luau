--!strict
-- The dark, foggy place the armory is in, on the whole screen behind its UI:
-- a near-black base, smoke drifting slowly in layers, a heavy vignette, and
-- the grime the UI sits on (in from the left edge, and from the right edge
-- behind the weapons; none in the middle). Keeps clicks from reaching the game.
-- light() adds what's around the avatar: a faint cold cone of light from
-- above, a dark patch under its feet and low fog in front of them.
-- In front of a real scene (WorldStage) only the vignette and the smears are kept.
-- No glow anywhere: flat colours faded with gradients. Settings in
-- ArmoryUiConfig.Scene.

local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Ui = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmoryUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Parent.Shop.Motion)

local S = Ui.Scene
local M = Ui.Motion

export type Scene = {
	open: () -> (), -- fades it in and wipes the smears in from their edges
	destroy: () -> (),
}

local Scene = {}

local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)

local random = Random.new()

-- Texture id -> its size in pixels, or false if it couldn't be read.
local textureSizes: { [string]: Vector2 | false } = {}

-- The grime texture's size in pixels: GrimeTextureSize, or else read once from
-- the texture itself. nil if neither works. Yields.
local function grimeSize(id: string): Vector2?
	local set = S.GrimeTextureSize
	if set.X > 0 and set.Y > 0 then
		return set
	end
	if textureSizes[id] == nil then
		local ok, result = pcall(function()
			local image = AssetService:CreateEditableImageAsync(Content.fromUri(id))
			local size = image.Size
			image:Destroy()
			return size
		end)
		textureSizes[id] = if ok then result else false
		if not ok then
			warn(`[Armory] Grime mirror: couldn't read the size of {id} ({result}). Set Scene.GrimeTextureSize.`)
		end
	end
	return textureSizes[id] or nil
end

-- Mirrors grime left to right. Roblox can't flip an image, but a negative
-- ImageRectSize from the texture's right edge shows it mirrored; that needs its
-- size in pixels. Without one it's turned upside down instead (Rotation 180),
-- which also swaps left and right. (open()'s wipe hides it for the moment this
-- takes; `done` runs once they're turned.)
function Scene.mirror(images: { ImageLabel }, done: (() -> ())?)
	task.spawn(function()
		local size = grimeSize(Ui.Textures.Smear)
		for _, image in images do
			if not image.Parent then
				continue
			end
			if size then
				image.ImageRectOffset = Vector2.new(size.X, 0)
				image.ImageRectSize = Vector2.new(-size.X, size.Y)
			else
				image.Rotation = 180 -- the fade is on the clip, so it stays put
			end
		end
		if done then
			done()
		end
	end)
end

-- Transparent at both ends, `edge` of the way in from each, `opacity` between.
local function fadeAtEnds(edge: number, opacity: number): NumberSequence
	local e = math.clamp(edge, 0.01, 0.49)
	local solid = 1 - opacity
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(e, solid),
		NumberSequenceKeypoint.new(1 - e, solid),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- Grime in from one edge of the screen: the whole of Textures.Smear (untinted by
-- default), stretched over the smear. The right one is its mirror image, so both
-- sides match (FlipGrime swaps which one is mirrored). Its inner `fading` (a
-- share of its width) fades out completely. open() slides that gradient in from
-- the edge (Offset), as if painted in. The fade is on the clip, which also keeps
-- the image within its height.
local function smear(parent: Instance, width: number, fading: number, right: boolean): (UIGradient, ImageLabel)
	local clip = Rough.new("CanvasGroup", { -- so the fade covers the image however it's drawn
		Name = if right then "RightSmear" else "LeftSmear",
		AnchorPoint = Vector2.new(if right then 1 else 0, 0.5),
		Position = UDim2.fromScale(if right then 1 else 0, 0.5),
		Size = UDim2.fromScale(width, S.SmearHeight),
		BackgroundTransparency = 1,
		ZIndex = 4,
	}, parent)
	local image = Rough.new("ImageLabel", {
		Name = "Grime",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = Ui.Textures.Smear,
		ImageColor3 = S.GrimeImageColor,
		ImageTransparency = S.GrimeImageTransparency,
		ScaleType = Enum.ScaleType.Stretch,
	}, clip)
	-- Transparent at the inner side, solid towards the screen's edge.
	local fade = math.clamp(fading, 0.01, 0.99)
	local gradient = Rough.new("UIGradient", {
		Transparency = if right
			then NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(fade, 0),
				NumberSequenceKeypoint.new(1, 0),
			})
			else NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(1 - fade, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
	}, clip)
	return gradient, image
end

-- Black in from one edge of the screen, under the smear there: even for
-- ShadeHold of its width, then fading out.
local function shade(parent: Instance, width: number, right: boolean)
	local dark = Rough.new("Frame", {
		Name = if right then "RightShade" else "LeftShade",
		AnchorPoint = Vector2.new(if right then 1 else 0, 0),
		Position = UDim2.fromScale(if right then 1 else 0, 0),
		Size = UDim2.fromScale(width, 1),
		BackgroundColor3 = S.ShadeColor,
		BackgroundTransparency = S.ShadeTransparency,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, parent)
	local hold = math.clamp(S.ShadeHold, 0.01, 0.99)
	Rough.new("UIGradient", {
		Rotation = if right then 180 else 0,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(hold, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, dark)
end

-- With `world` (a real LoadoutScene behind it) there's no base and no fog, only
-- the vignette and the smears, so the world shows through.
function Scene.new(name: string, order: number, world: boolean): Scene
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local back = Rough.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE, -- the gradient's colours
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Selectable = false,
		Modal = true, -- frees the mouse in first person
	}, gui)
	if world then
		back.BackgroundTransparency = 1
	end
	Rough.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(S.TopColor, S.BottomColor) }, back)

	-- Fog: big smoke layers, each wandering slowly back and forth.
	local drifts: { Tween } = {}
	for _ = 1, if world then 0 else math.max(S.FogLayers, 0) do
		local start = Vector2.new(random:NextNumber(0.3, 0.7), random:NextNumber(0.3, 0.7))
		local turn = random:NextNumber(0, 360)
		local fog = Rough.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(start.X, start.Y),
			Size = UDim2.fromScale(S.FogSize, S.FogSize),
			Rotation = turn,
			BackgroundTransparency = 1,
			Image = Ui.Textures.Smoke,
			ImageColor3 = S.FogColor,
			ImageTransparency = 1 - random:NextNumber(S.FogOpacityMin, S.FogOpacityMax),
			ZIndex = 1,
		}, back)
		Rough.new("UIAspectRatioConstraint", { AspectRatio = 1, DominantAxis = Enum.DominantAxis.Width }, fog)
		local away = start + Vector2.new(random:NextNumber(-1, 1), random:NextNumber(-1, 1)).Unit * S.FogDrift
		local seconds = S.FogDriftTime * random:NextNumber(0.8, 1.2)
		local info = TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
		local drift = TweenService:Create(fog, info, {
			Position = UDim2.fromScale(away.X, away.Y),
			Rotation = turn + random:NextNumber(-S.FogTurn, S.FogTurn),
		})
		drift:Play()
		table.insert(drifts, drift)
	end

	-- Dark edges, over the fog: every layer darkens both pairs of sides once more.
	-- Lighter in front of a real scene.
	local vignetteSize = math.clamp(if world then S.WorldVignetteSize else S.VignetteSize, 0.01, 0.49)
	local vignetteOpacity = if world then S.WorldVignetteOpacity else S.VignetteOpacity
	local edges = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(vignetteSize, 1),
		NumberSequenceKeypoint.new(1 - vignetteSize, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	for _ = 1, math.max(if world then S.WorldVignetteLayers else S.VignetteLayers, 0) do
		for _, rotation in { 0, 90 } do
			local layer = Rough.new("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = BLACK,
				BackgroundTransparency = 1 - vignetteOpacity,
				BorderSizePixel = 0,
				ZIndex = 2,
			}, back)
			Rough.new("UIGradient", { Rotation = rotation, Transparency = edges }, layer)
		end
	end

	-- The smears on their shades, over the vignette and behind the UI.
	shade(back, S.LeftSmearWidth, false)
	shade(back, S.RightSmearWidth, true)
	local left, leftImage = smear(back, S.LeftSmearWidth, S.LeftSmearFade, false)
	local right, rightImage = smear(back, S.RightSmearWidth, S.RightSmearFade, true)
	-- The right one mirrors the left, so they match; FlipGrime mirrors the left instead.
	Scene.mirror({ if S.FlipGrime then leftImage else rightImage })

	return {
		open = function()
			Motion.fadeIn(back, M.SceneFadeTime)
			for i, gradient in { left, right } do
				gradient.Offset = Vector2.new(if i == 1 then -1 else 1, 0) -- all hidden, off its own edge
				Motion.tween(
					gradient,
					M.SmearWipeTime,
					M.SmearWipeStyle,
					Enum.EasingDirection.Out,
					{ Offset = Vector2.zero },
					(i - 1) * M.RightSmearDelay
				)
			end
		end,
		destroy = function()
			for _, drift in drifts do
				drift:Cancel()
			end
			gui:Destroy()
		end,
	}
end

-- Around the avatar, in `stage` under its viewport (which is at ZIndex 1):
-- the cone of light and the shadow behind it, the ground fog in front of it.
function Scene.light(stage: GuiObject)
	-- The cone: bands that start lower and get wider, all reaching the floor, so
	-- they overlap most at the bottom. One CanvasGroup fades the whole cone at
	-- the top and the floor; each band fades out at its own sides.
	local cone = Rough.new("CanvasGroup", {
		Name = "Light",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, S.ConeTop),
		Size = UDim2.fromScale(1, S.ConeBottom - S.ConeTop),
		ZIndex = 0,
	}, stage)
	Rough.new("UIGradient", { Rotation = 90, Transparency = fadeAtEnds(S.ConeEndFade, 1) }, cone)
	local bands = math.max(S.ConeBands, 1)
	local each = 1 - (1 - math.clamp(S.ConeOpacity, 0, 1)) ^ (1 / bands) -- so all of them add up to ConeOpacity
	for i = 1, bands do
		local t = if bands > 1 then (i - 1) / (bands - 1) else 1
		local top = (i - 1) / bands
		local band = Rough.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, top),
			Size = UDim2.fromScale(S.ConeTopWidth + (S.ConeBottomWidth - S.ConeTopWidth) * t, 1 - top),
			BackgroundColor3 = S.ConeColor,
			BorderSizePixel = 0,
		}, cone)
		Rough.new("UIGradient", { Transparency = fadeAtEnds(S.ConeSideSoftness, each) }, band)
	end

	-- A dark patch under the feet.
	local shadow = Rough.new("Frame", {
		Name = "Shadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, S.ShadowY),
		Size = UDim2.fromScale(S.ShadowWidth, S.ShadowHeight),
		BackgroundColor3 = BLACK,
		BorderSizePixel = 0,
		ZIndex = 0,
	}, stage)
	Rough.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, shadow)
	Rough.new("UIGradient", { Transparency = fadeAtEnds(S.ShadowSoftness, S.ShadowOpacity) }, shadow)

	-- Low fog in front of the feet, soft on every side.
	if S.GroundFogOpacity > 0 then
		local fog = Rough.new("CanvasGroup", {
			Name = "GroundFog",
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(0, S.GroundFogTop),
			Size = UDim2.fromScale(1, S.ConeBottom - S.GroundFogTop),
			ZIndex = 2,
		}, stage)
		Rough.new("UIGradient", { Transparency = fadeAtEnds(S.GroundFogSideFade, 1) }, fog)
		local smoke = Rough.new("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Ui.Textures.Smoke,
			ImageColor3 = S.GroundFogColor,
			ImageTransparency = 1 - S.GroundFogOpacity,
			ScaleType = Enum.ScaleType.Crop,
		}, fog)
		Rough.new("UIGradient", { Rotation = 90, Transparency = fadeAtEnds(S.GroundFogEdgeFade, 1) }, smoke)
	end
end

return Scene
