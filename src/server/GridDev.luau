--!strict
-- Dev command: /gridcols 4 or /gridcols 5 switches how many tiles the survivor
-- loadout menu's grid shows per row, on that player's screen only and live
-- while the menu is open, to compare them. The default is
-- ArmoryUiConfig.Layout.GridColumns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(ReplicatedStorage.Shared.ArmoryUiConfig)
local Commands = require(script.Parent.Commands)

local GridDev = {}

function GridDev.init()
	local remote = ReplicatedStorage.Remotes:WaitForChild("LoadoutGridColumns") :: RemoteEvent
	Commands.register(Ui.GridColumnsCommand, function(player, args)
		local count = tonumber(args[1])
		if not count or count ~= math.floor(count) or count < 1 or count > Ui.Layout.GridMaxColumns then
			warn(`[Grid] {Ui.GridColumnsCommand} 1 to {Ui.Layout.GridMaxColumns}, e.g. {Ui.GridColumnsCommand} 5`)
			return
		end
		remote:FireClient(player, count)
		print(`[Grid] {player.Name}: {count} per row`)
	end)
end

return GridDev
