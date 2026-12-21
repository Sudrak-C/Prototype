--!strict
-- The white flash on a body that's hit: a Highlight that lights up, holds and
-- fades, then is removed, so nothing stays on the body. One per body: a new hit
-- starts it over. Hidden behind walls. HitFeedbackConfig explains the numbers.

local TweenService = game:GetService("TweenService")

export type Spec = {
	Color: Color3,
	Fill: number,
	Outline: number,
	In: number,
	Hold: number,
	Out: number,
}

local Flash = {}

local active: { [Model]: { highlight: Highlight, count: number } } = {}

local function tween(highlight: Highlight, seconds: number, direction: Enum.EasingDirection, goal: { [string]: any })
	if seconds <= 0 then
		for key, value in goal do
			(highlight :: any)[key] = value
		end
		return
	end
	TweenService:Create(highlight, TweenInfo.new(seconds, Enum.EasingStyle.Quad, direction), goal):Play()
end

function Flash.play(model: Model, spec: Spec)
	local entry = active[model]
	if not entry or not entry.highlight.Parent then
		local highlight = Instance.new("Highlight")
		highlight.Name = "HitFlash"
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.FillTransparency = 1
		highlight.OutlineTransparency = 1
		highlight.Adornee = model
		highlight.Parent = model
		entry = { highlight = highlight, count = 0 }
		active[model] = entry
	end
	local current = entry :: { highlight: Highlight, count: number }
	current.count += 1
	local count = current.count
	local highlight = current.highlight
	highlight.FillColor = spec.Color
	highlight.OutlineColor = spec.Color

	tween(highlight, spec.In, Enum.EasingDirection.Out, {
		FillTransparency = spec.Fill,
		OutlineTransparency = spec.Outline,
	})
	task.delay(spec.In + spec.Hold, function()
		if current.count == count then
			tween(highlight, spec.Out, Enum.EasingDirection.In, { FillTransparency = 1, OutlineTransparency = 1 })
		end
	end)
	task.delay(spec.In + spec.Hold + spec.Out + 0.05, function()
		if current.count == count then
			if active[model] == current then
				active[model] = nil
			end
			highlight:Destroy()
		end
	end)
end

return Flash
