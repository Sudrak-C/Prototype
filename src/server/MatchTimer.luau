--!strict
-- Match countdown (no round system yet). State lives on ReplicatedStorage:
-- TimerRunning, TimerEndsAt (server time), TimerRemaining (when stopped).
-- Dev command: /timer start | /timer reset

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchConfig = require(ReplicatedStorage.Shared.MatchConfig)
local Commands = require(script.Parent.Commands)

local MatchTimer = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

function MatchTimer.remaining(): number
	if ReplicatedStorage:GetAttribute("TimerRunning") == true then
		return math.max(0, (ReplicatedStorage:GetAttribute("TimerEndsAt") :: number) - now())
	end
	return (ReplicatedStorage:GetAttribute("TimerRemaining") :: number?) or MatchConfig.Timer.StartSeconds
end

function MatchTimer.start()
	if ReplicatedStorage:GetAttribute("TimerRunning") == true then
		return
	end
	ReplicatedStorage:SetAttribute("TimerEndsAt", now() + MatchTimer.remaining())
	ReplicatedStorage:SetAttribute("TimerRunning", true)
end

function MatchTimer.reset()
	ReplicatedStorage:SetAttribute("TimerRunning", false)
	ReplicatedStorage:SetAttribute("TimerEndsAt", nil)
	ReplicatedStorage:SetAttribute("TimerRemaining", MatchConfig.Timer.StartSeconds)
end

function MatchTimer.init()
	MatchTimer.reset()
	Commands.register(MatchConfig.Commands.Timer, function(_player, args)
		if args[1] == "start" then
			MatchTimer.start()
		elseif args[1] == "reset" then
			MatchTimer.reset()
		else
			print("[Timer] usage: /timer start | /timer reset")
			return
		end
		print(`[Timer] {args[1]}`)
	end)
end

return MatchTimer
