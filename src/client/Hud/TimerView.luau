--!strict
-- Top centre: large MM:SS countdown, rough line, caption. Shows the match timer
-- (TimerRunning / TimerEndsAt / TimerRemaining on ReplicatedStorage; in Overtime it
-- counts down to the heli leaving), or how long the round's current phase still
-- takes (RoundPhase / RoundEndsAt).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MatchConfig = require(Shared:WaitForChild("MatchConfig"))
local RoundConfig = require(Shared:WaitForChild("RoundConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local Rough = require(script.Parent.Rough)

local TimerView = {}

TimerView.HEIGHT = 96 -- the Overload bar goes right underneath
TimerView.WIDTH = 220 -- area kept clear of Roblox's top-left buttons

local CAPTIONS = RoundConfig.Text.Captions

local function matchSeconds(): number
	if ReplicatedStorage:GetAttribute("TimerRunning") == true then
		local endsAt = (ReplicatedStorage:GetAttribute("TimerEndsAt") :: number?) or 0
		return math.max(0, endsAt - LocalState.now())
	end
	return (ReplicatedStorage:GetAttribute("TimerRemaining") :: number?) or MatchConfig.Timer.StartSeconds
end

-- The seconds to show and what they are.
local function current(): (number, string)
	local phase = ReplicatedStorage:GetAttribute("RoundPhase")
	local endsAt = ReplicatedStorage:GetAttribute("RoundEndsAt") :: number?
	if endsAt and phase then
		return math.max(0, endsAt - LocalState.now()), (CAPTIONS :: any)[phase]
	end
	local caption = UiConfig.Timer.Caption
	if phase == "Match" then
		caption = CAPTIONS.Match
	elseif phase == "Overtime" then
		caption = CAPTIONS.Overtime
	elseif phase == "Lobby" then
		local waiting = ReplicatedStorage:GetAttribute("RoundWaiting")
		if waiting == "Players" then
			caption = CAPTIONS.WaitingPlayers
		elseif waiting == "Held" then
			caption = CAPTIONS.WaitingHeld
		end
	end
	return matchSeconds(), caption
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
		local left, text = current()
		local seconds = math.ceil(left)
		time.Text = string.format("%02d:%02d", seconds // 60, seconds % 60)
		caption.Text = text
	end)
end

return TimerView
