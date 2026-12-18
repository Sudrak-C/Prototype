--!strict
-- What's behind the avatar, as if it stood under a workbench lamp: a faint warm
-- pool of light on and around the plate, and slow smoke drifting behind it.
-- Both are the smoke texture, tinted, at low opacity, with edges that fade out
-- (no glow). The lamp flickers now and then: the pool and the light on the
-- avatar dip in quick steps. Settings in ArmoryUiConfig.Scene.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ui = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmoryUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Preview = require(script.Parent.Parent.Shop.Preview)

local S = Ui.Scene
local SMOKE = "rbxassetid://79267713786011"

export type Scene = {
	flicker: (strong: boolean) -> (), -- right now; strong for an equip
	destroy: () -> (),
}

type Step = { ends: number, level: number } -- seconds after the flicker started

local Scene = {}

local random = Random.new()

-- Transparent at both ends, `edge` of the way in from each.
local function fadeAtEnds(edge: number): NumberSequence
	local e = math.clamp(edge, 0.01, 0.49)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(e, 0),
		NumberSequenceKeypoint.new(1 - e, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- A box whose contents fade out towards all four sides: two canvas groups, one
-- fading across and one down. Returns the outer one and where to put things.
local function softBox(parent: Instance, edge: number, z: number): (CanvasGroup, CanvasGroup)
	local outer = Rough.new("CanvasGroup", { BackgroundTransparency = 1, ZIndex = z }, parent)
	Rough.new("UIGradient", { Transparency = fadeAtEnds(edge) }, outer)
	local inner = Rough.new("CanvasGroup", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, outer)
	Rough.new("UIGradient", { Rotation = 90, Transparency = fadeAtEnds(edge) }, inner)
	return outer, inner
end

-- A few dips: { until, brightness } steps, then back to 1.
local function pattern(strong: boolean): { Step }
	local f = S.Flicker
	local dips = if strong then S.EquipFlicker.Dips else random:NextInteger(f.DipsMin, f.DipsMax)
	local low = if strong then S.EquipFlicker.DepthMin else f.DepthMin
	local high = if strong then S.EquipFlicker.DepthMax else f.DepthMax
	local steps: { Step } = {}
	local t = 0
	for i = 1, dips do
		t += random:NextNumber(f.DipTimeMin, f.DipTimeMax)
		table.insert(steps, { ends = t, level = random:NextNumber(low, high) })
		if i < dips then
			t += random:NextNumber(f.GapMin, f.GapMax)
			table.insert(steps, { ends = t, level = 1 })
		end
	end
	return steps
end

-- Behind the preview in `stage` (the preview is at ZIndex 1).
function Scene.new(stage: GuiObject, preview: Preview.Preview): Scene
	-- Smoke, drifting behind everything.
	local smokeBox, smokeInner = softBox(stage, S.SmokeEdge, -1)
	smokeBox.Size = UDim2.fromScale(1, 1)
	local smoke = Rough.new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(S.SmokeSize, S.SmokeSize),
		BackgroundTransparency = 1,
		Image = SMOKE,
		ImageColor3 = S.SmokeColor,
		ImageTransparency = 1 - S.SmokeOpacity,
		Rotation = random:NextNumber(0, 360),
	}, smokeInner)
	Rough.new("UIAspectRatioConstraint", { AspectRatio = 1, DominantAxis = Enum.DominantAxis.Width }, smoke)

	-- The pool of lamp light around the plate.
	local poolBox, poolInner = softBox(stage, S.PoolEdge, 0)
	poolBox.AnchorPoint = Vector2.new(0.5, 0.5)
	poolBox.Position = UDim2.fromScale(0.5, S.PoolCentreY)
	poolBox.Size = UDim2.fromScale(S.PoolWidth, S.PoolHeight)
	local pool = Rough.new("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = SMOKE,
		ImageColor3 = S.PoolColor,
		ImageTransparency = 1 - S.PoolOpacity,
		ScaleType = Enum.ScaleType.Crop,
	}, poolInner)

	local start = os.clock()
	local turn = smoke.Rotation
	local steps: { Step }? = nil
	local flickerFrom = 0
	local nextFlicker = start + random:NextNumber(S.Flicker.EveryMin, S.Flicker.EveryMax)
	local lastLevel = -1

	local function flicker(strong: boolean)
		steps = pattern(strong)
		flickerFrom = os.clock()
	end

	local connection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local t = now - start

		-- The smoke wanders in a slow loop and turns.
		local phase = t / math.max(S.SmokeDriftTime, 0.1) * math.pi * 2
		smoke.Position = UDim2.fromScale(
			0.5 + math.sin(phase) * S.SmokeDrift,
			0.5 + math.cos(phase * 0.7) * S.SmokeDrift
		)
		smoke.Rotation = turn + t * S.SmokeTurnSpeed

		-- The lamp: full brightness, except during a flicker.
		if not steps and now >= nextFlicker then
			flicker(false)
		end
		local level = 1
		local current = steps
		if current then
			local elapsed = now - flickerFrom
			local found = false
			for _, step in current do
				if elapsed < step.ends then
					level = step.level
					found = true
					break
				end
			end
			if not found then
				steps = nil
				nextFlicker = now + random:NextNumber(S.Flicker.EveryMin, S.Flicker.EveryMax)
			end
		end
		if level ~= lastLevel then
			lastLevel = level
			pool.ImageTransparency = 1 - S.PoolOpacity * level
			preview.setBrightness(level)
		end
	end)

	return {
		flicker = flicker,
		destroy = function()
			connection:Disconnect()
		end,
	}
end

return Scene
