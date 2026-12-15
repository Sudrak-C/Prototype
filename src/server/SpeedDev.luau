--!strict
-- Dev command: /speed shows or hides your real speed on screen
-- (client/SpeedReadout).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Commands = require(script.Parent.Commands)

local SpeedDev = {}

function SpeedDev.init()
	Commands.register(CombatConfig.Debug.Commands.Speed, function(player)
		player:SetAttribute("SpeedReadout", player:GetAttribute("SpeedReadout") ~= true)
	end)
end

return SpeedDev
