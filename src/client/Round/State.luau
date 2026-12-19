--!strict
-- The round as this player sees it, read from the attributes the server sets
-- (listed in shared/RoundConfig).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local State = {}

local PLAYING = { Prep = true, Match = true, Overtime = true }

function State.phase(): string
	return (ReplicatedStorage:GetAttribute("RoundPhase") :: string?) or "Lobby"
end

-- Prep, Match or Overtime: everyone has their body.
function State.isPlaying(): boolean
	return PLAYING[State.phase()] == true
end

-- "Survivor" | "Protector" | "Hunter", or nil when not in the round.
function State.role(): string?
	return Players.LocalPlayer:GetAttribute("RoundRole") :: string?
end

function State.isSaviorSide(): boolean
	local role = State.role()
	return role == "Survivor" or role == "Protector"
end

return State
