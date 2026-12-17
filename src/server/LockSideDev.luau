--!strict
-- Dev command: /lockside puts your locked camera over the other shoulder.
-- Read by client/CameraLock through the player attribute "LockSide".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CameraConfig = require(ReplicatedStorage.Shared.CameraConfig)
local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Commands = require(script.Parent.Commands)

local LockSideDev = {}

function LockSideDev.init()
	Commands.register(CombatConfig.Debug.Commands.LockSide, function(player)
		local current = player:GetAttribute("LockSide") or CameraConfig.Lock.LockShoulderSide
		local new = if current == "Left" then "Right" else "Left"
		player:SetAttribute("LockSide", new)
		print(`[Lock] {player.Name}'s camera is over the {string.lower(new)} shoulder`)
	end)
end

return LockSideDev
