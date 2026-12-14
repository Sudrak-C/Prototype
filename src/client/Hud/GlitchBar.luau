--!strict
-- Overload bar only: blocky pixel edges that keep re-randomising so the bar
-- looks unstable (shifting spikes + small horizontal jitter).
-- Call bar.update(dt, intensity, speed) every frame while visible.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiConfig"))
local Rough = require(script.Parent.Rough)

local G = UiConfig.Overload.Glitch

export type GlitchBar = {
	holder: Frame,
	fill: Frame,
	update: (dt: number, intensity: number, speed: number) -> boolean, -- true when it re-randomised
}

local GlitchBar = {}

function GlitchBar.new(parent: Instance, size: Vector2, fillColor: Color3, backColor: Color3): GlitchBar
	local holder = Rough.holder(parent, UDim2.fromOffset(size.X, size.Y))

	local back = Rough.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = backColor,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
	}, holder)
	local track = Rough.holder(back, UDim2.new(1, -4, 1, -4), UDim2.fromOffset(2, 2))
	local fill = Rough.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = fillColor,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, track)

	local spikes: { Frame } = {}
	for i = 1, G.Spikes do
		spikes[i] = Rough.new("Frame", {
			BackgroundColor3 = backColor,
			BackgroundTransparency = 0.05,
			BorderSizePixel = 0,
			Visible = false,
		}, back)
	end

	local rng = Random.new()
	local timer = 0

	local function reroll(intensity: number)
		local maxDepth = math.max(1, math.round(G.MaxSpikeDepth * intensity))
		local maxLength = math.max(3, math.round(G.MaxSpikeLength * intensity))
		for _, spike in spikes do
			spike.Visible = rng:NextNumber() < 0.25 + 0.75 * intensity
			if spike.Visible then
				local depth = rng:NextInteger(1, maxDepth)
				local length = rng:NextInteger(2, maxLength)
				local roll = rng:NextNumber()
				if roll < 0.42 then -- top
					spike.Position = UDim2.new(rng:NextNumber(0, 0.97), 0, 0, -depth)
					spike.Size = UDim2.fromOffset(length, depth)
				elseif roll < 0.84 then -- bottom
					spike.Position = UDim2.new(rng:NextNumber(0, 0.97), 0, 1, 0)
					spike.Size = UDim2.fromOffset(length, depth)
				elseif roll < 0.92 then -- left end
					spike.Position = UDim2.new(0, -depth, rng:NextNumber(0, 0.6), 0)
					spike.Size = UDim2.fromOffset(depth, math.min(length, size.Y))
				else -- right end
					spike.Position = UDim2.new(1, 0, rng:NextNumber(0, 0.6), 0)
					spike.Size = UDim2.fromOffset(depth, math.min(length, size.Y))
				end
			end
		end
		back.Position = UDim2.fromOffset(math.round(rng:NextNumber(-1, 1) * G.JitterPx * intensity), 0)
	end

	reroll(G.Intensity)

	return {
		holder = holder,
		fill = fill,
		update = function(dt: number, intensity: number, speed: number): boolean
			timer += dt
			if timer < 1 / speed then
				return false
			end
			timer = 0
			reroll(intensity)
			return true
		end,
	}
end

return GlitchBar
