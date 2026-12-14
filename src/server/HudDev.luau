--!strict
-- Dev-only HUD helpers. /fakecards toggles four fake teammate cards
-- (ReplicatedStorage attribute "FakeCards"; the client draws them).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchConfig = require(ReplicatedStorage.Shared.MatchConfig)
local Commands = require(script.Parent.Commands)

local HudDev = {}

function HudDev.init()
	Commands.register(MatchConfig.Commands.FakeCards, function()
		local on = ReplicatedStorage:GetAttribute("FakeCards") ~= true
		ReplicatedStorage:SetAttribute("FakeCards", on)
		print(`[HUD] fake cards {on and "ON" or "OFF"}`)
	end)
end

return HudDev
