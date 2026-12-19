--!strict
-- The dark, foggy place the armory is in, on the whole screen behind its UI:
-- a near-black base, smoke drifting slowly in layers and a heavy vignette.
-- Keeps clicks from reaching the game. Then, on a layer of its own in front of
-- the character: see-through grunge over the whole screen, and on it the two
-- black ink smears the UI sits on (from the left edge, and mirrored from the
-- right edge behind the weapons).
-- light() adds what's around the avatar: a faint cold cone of light from
-- above, a dark patch under its feet and low fog in front of them.
-- In front of a real scene (WorldStage) there's no base and no fog.
-- No glow anywhere: flat colours faded with gradients. Settings in
-- ArmoryUiConfig.Scene.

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

-- A smear in from one edge of the screen. Its gradient hides it until open()
-- slides the gradient across (Offset), so it seems painted in from the edge.
-- The right one is turned round, so its solid side is on the right; the
-- gradient turns with it.
local function smear(parent: Instance, width: number, right: boolean): UIGradient
	local image = Rough.new("ImageLabel", {
		Name = if right then "RightSmear" else "LeftSmear",
		AnchorPoint = Vector2.new(if right then 1 else 0, 0.5),
		Position = UDim2.fromScale(if right then 1 else 0, 0.5),
		Size = UDim2.fromScale(width, S.SmearHeight),
		Rotation = if right then 180 else 0,
		BackgroundTransparency = 1,
		Image = Ui.Textures.Smear,
		ImageColor3 = S.SmearColor,
		ImageTransparency = S.SmearTransparency,
		ScaleType = Enum.ScaleType.Stretch,
		ZIndex = 2,
	}, parent)
	-- Shown left of 0.5 (+ Offset), hidden right of 0.55.
	return Rough.new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.55, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Offset = Vector2.new(0.5, 0), -- all shown
	}, image)
end

-- A gui over the whole screen, the top bar's area included.
local function screen(name: string, order: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

-- The background is at DisplayOrder `order`, the grunge and the smears at
-- `coverOrder`; the character goes between them. With `world` (a real
-- LoadoutScene behind it) there's no base and no fog, so the world shows through.
function Scene.new(name: string, order: number, coverOrder: number, world: boolean): Scene
	local gui = screen(name, order)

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

	-- In front of the character. Nothing here takes clicks, so dragging it
	-- still works.
	local coverGui = screen("LoadoutCover", coverOrder)
	local cover = Rough.holder(coverGui, UDim2.fromScale(1, 1))
	if Ui.Textures.Grunge ~= "" then
		Rough.new("ImageLabel", {
			Name = "Grunge",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Ui.Textures.Grunge,
			ImageTransparency = S.GrungeTransparency,
			ScaleType = Enum.ScaleType.Stretch,
			ZIndex = 1,
		}, cover)
	end
	-- The smears over the grunge, so their black is solid behind the UI.
	local left = smear(cover, S.LeftSmearWidth, false)
	local right = smear(cover, S.RightSmearWidth, true)

	return {
		open = function()
			Motion.fadeIn(back, M.SceneFadeTime)
			Motion.fadeIn(cover, M.SceneFadeTime)
			for i, gradient in { left, right } do
				gradient.Offset = Vector2.new(-0.55, 0) -- all hidden
				Motion.tween(
					gradient,
					M.SmearWipeTime,
					M.SmearWipeStyle,
					Enum.EasingDirection.Out,
					{ Offset = Vector2.new(0.5, 0) },
					(i - 1) * M.RightSmearDelay
				)
			end
		end,
		destroy = function()
			for _, drift in drifts do
				drift:Cancel()
			end
			gui:Destroy()
			coverGui:Destroy()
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
