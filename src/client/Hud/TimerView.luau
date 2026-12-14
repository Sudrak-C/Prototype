--!strict
-- Top centre: large MM:SS countdown, rough line, caption.
-- Reads TimerRunning / TimerEndsAt / TimerRemaining on ReplicatedStorage.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MatchConfig = require(Shared:WaitForChild("MatchConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local Rough = require(script.Parent.Rough)

local TimerView = {}

TimerView.HEIGHT = 96 -- the Overload bar goes right underneath
TimerView.WIDTH = 220 -- area kept clear of Roblox's top-left buttons

local function remaining(): number
	if ReplicatedStorage:GetAttribute("TimerRunning") == true then
		local endsAt = (ReplicatedStorage:GetAttribute("TimerEndsAt") :: number?) or 0
		return math.max(0, endsAt - LocalState.now())
	end
	return (ReplicatedStorage:GetAttribute("TimerRemaining") :: number?) or MatchConfig.Timer.StartSeconds
end

function TimerView.init(parent: Instance)
	local holder = Rough.holder(parent, UDim2.fromOffset(TimerView.WIDTH, TimerView.HEIGHT), UDim2.fromScale(0.5, 0), Vector2.new(0.5, 0))

	local time = Rough.text(holder, "06:00", 58, nil, UiConfig.Fonts.Timer)
	time.Size = UDim2.new(1, 0, 0, 60)

	local line = Rough.line(holder, 200, 7)
	line.AnchorPoint = Vector2.new(0.5, 0)
	line.Position = UDim2.new(0.5, 0, 0, 60)

	local caption = Rough.text(holder, UiConfig.Timer.Caption, 18, UiConfig.Colors.TextDim)
	caption.Size = UDim2.new(1, 0, 0, 22)
	caption.Position = UDim2.fromOffset(0, 66)

	RunService.RenderStepped:Connect(function()
		local seconds = math.ceil(remaining())
		time.Text = string.format("%02d:%02d", seconds // 60, seconds % 60)
	end)
end

return TimerView
