--!strict
-- A number above the body that was hit: pops in big, floats up and fades out.
-- Only with HitFeedbackConfig.DamageNumbers on, or for a profile with a Number of its
-- own, which is smaller and starts where the shot hit. DamageNumber has the look.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HitFeedbackConfig"))

local N = Config.DamageNumber

export type Small = { TextSize: number, HeadTextSize: number }

local DamageNumbers = {}

local function text(amount: number): string
	local rounded = math.round(amount * 10) / 10
	return if rounded == math.floor(rounded) then tostring(math.floor(rounded)) else string.format("%.1f", rounded)
end

function DamageNumbers.show(target: Model, amount: number, small: Small?, at: Vector3?, head: boolean?)
	local part = target:FindFirstChild("Head") or target.PrimaryPart or target:FindFirstChild("HumanoidRootPart")
	if not (part and part:IsA("BasePart")) then
		return
	end

	local angle = math.random() * math.pi * 2
	local side = math.random() * N.Spread
	local start = Vector3.new(math.cos(angle) * side, N.Height, math.sin(angle) * side)
	local textSize = N.TextSize
	if small then
		textSize = if head then small.HeadTextSize else small.TextSize
		if at then
			start = at - part.Position + start * Vector3.new(1, 0.4, 1)
		end
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "DamageNumber"
	gui.Adornee = part
	gui.Size = UDim2.fromOffset(textSize * 4, textSize * 2)
	gui.StudsOffsetWorldSpace = start
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = N.MaxDistance

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Font.new(N.Font.Family, N.Weight)
	label.Text = text(amount)
	label.TextSize = textSize
	label.TextColor3 = N.Color
	label.TextStrokeColor3 = N.StrokeColor
	label.TextStrokeTransparency = N.StrokeTransparency
	label.Parent = gui

	local scale = Instance.new("UIScale")
	scale.Scale = N.PopScale
	scale.Parent = label

	gui.Parent = part

	TweenService:Create(scale, TweenInfo.new(N.PopTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	TweenService:Create(
		gui,
		TweenInfo.new(N.Life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ StudsOffsetWorldSpace = start + Vector3.new(0, N.Rise, 0) }
	):Play()
	TweenService:Create(
		label,
		TweenInfo.new(N.FadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, math.max(N.Life - N.FadeTime, 0)),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	):Play()
	task.delay(N.Life, function()
		gui:Destroy()
	end)
end

return DamageNumbers
