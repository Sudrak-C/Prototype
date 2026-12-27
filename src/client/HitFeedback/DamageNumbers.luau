--!strict
-- A number above the body that was hit: pops in big, floats up and fades out.
-- Only with HitFeedbackConfig.DamageNumbers on, or for a profile with a Number of its
-- own, which is smaller and stays beside the head. DamageNumber has the look.
-- The labels are used again, GunQuality.Max.DamageNumbers of them at most, and moved by
-- one loop that only runs while there are any.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("HitFeedbackConfig"))
local Quality = require(Shared:WaitForChild("GunQuality"))

local N = Config.DamageNumber

export type Small = { TextSize: number, HeadTextSize: number, Side: number, Rise: number, Pop: number }
type Entry = {
	gui: BillboardGui,
	label: TextLabel,
	size: number,
	pop: number,
	rise: number,
	start: Vector3,
	at: number, -- os.clock() it appeared
	fade: number, -- as last set
}

local DamageNumbers = {}

local free: { Entry } = {}
local live: { Entry } = {} -- the oldest first
local folder: Folder? = nil
local stepping: RBXScriptConnection? = nil

local function text(amount: number): string
	local rounded = math.round(amount * 10) / 10
	return if rounded == math.floor(rounded) then tostring(math.floor(rounded)) else string.format("%.1f", rounded)
end

local function make(): Entry
	if not folder then
		local new = Instance.new("Folder")
		new.Name = "DamageNumbers"
		new.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		folder = new
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "DamageNumber"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = N.MaxDistance
	gui.ResetOnSpawn = false
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Font.new(N.Font.Family, N.Weight)
	label.TextColor3 = N.Color
	label.TextStrokeColor3 = N.StrokeColor
	label.Parent = gui
	gui.Parent = folder
	return { gui = gui, label = label, size = 0, pop = 1, rise = 0, start = Vector3.zero, at = 0, fade = -1 }
end

local function release(entry: Entry)
	entry.gui.Enabled = false
	entry.gui.Adornee = nil
	table.insert(free, entry)
end

local function step()
	local now = os.clock()
	while live[1] and now - live[1].at >= N.Life do
		release(table.remove(live, 1) :: Entry)
	end
	for _, entry in live do
		local age = now - entry.at
		local rise = 1 - (1 - age / N.Life) ^ 2
		entry.gui.StudsOffsetWorldSpace = entry.start + Vector3.new(0, entry.rise * rise, 0)
		local pop = math.clamp(age / math.max(N.PopTime, 0.001), 0, 1)
		local size = math.round(entry.size * (entry.pop + (1 - entry.pop) * (1 - (1 - pop) ^ 3)))
		if entry.label.TextSize ~= size then
			entry.label.TextSize = size
		end
		local fade = math.clamp((age - (N.Life - N.FadeTime)) / math.max(N.FadeTime, 0.001), 0, 1) ^ 2
		if fade ~= entry.fade then
			entry.fade = fade
			entry.label.TextTransparency = fade
			entry.label.TextStrokeTransparency = N.StrokeTransparency + (1 - N.StrokeTransparency) * fade
		end
	end
	if #live == 0 and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

function DamageNumbers.show(target: Model, amount: number, small: Small?, head: boolean?)
	local part = target:FindFirstChild("Head") or target.PrimaryPart or target:FindFirstChild("HumanoidRootPart")
	if not (part and part:IsA("BasePart")) or not Quality.On.DamageNumbers then
		return
	end

	local angle = math.random() * math.pi * 2
	local side = math.random() * N.Spread
	local start = Vector3.new(math.cos(angle) * side, N.Height, math.sin(angle) * side)
	local textSize, pop, rise = N.TextSize, N.PopScale, N.Rise
	local beside = Vector3.zero
	if small then
		textSize, pop, rise = if head then small.HeadTextSize else small.TextSize, small.Pop, small.Rise
		-- To the right as you see it, each one a little elsewhere.
		start = Vector3.zero
		beside = Vector3.new(
			math.max(part.Size.X, part.Size.Z) / 2 + small.Side * (0.8 + math.random() * 0.6),
			(math.random() - 0.5) * small.Side,
			0
		)
	end

	local entry: Entry
	if #live >= Quality.Max.DamageNumbers then
		entry = table.remove(live, 1) :: Entry
	else
		entry = table.remove(free) or make()
	end
	entry.size, entry.pop, entry.rise = textSize, pop, rise
	entry.start, entry.at, entry.fade = start, os.clock(), -1
	entry.label.Text = text(amount)
	entry.gui.StudsOffset = beside
	entry.gui.Size = UDim2.fromOffset(textSize * 4 * pop, textSize * 2 * pop)
	entry.gui.Adornee = part
	entry.gui.Enabled = true
	table.insert(live, entry)
	step()
	if not stepping then
		stepping = RunService.RenderStepped:Connect(step)
	end
end

function DamageNumbers.count(): number
	return #live
end

return DamageNumbers
