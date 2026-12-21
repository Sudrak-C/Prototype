--!strict
-- Dev command: /frame stitch | /frame claw switches the border of the shop's
-- left panel live, to compare the two (ShopUiConfig.Frames). With no argument
-- it switches to the other one. Read by client/Shop/Window through the player
-- attribute ShopUiConfig.FrameAttribute; lasts until the player leaves.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(ReplicatedStorage.Shared.ShopUiConfig)
local Commands = require(script.Parent.Commands)

local ShopFrameDev = {}

-- "stitch" -> "Stitch", or nil if there's no such frame.
local function styleOf(word: string): string?
	for name in Ui.Frames do
		if string.lower(name) == word then
			return name
		end
	end
	return nil
end

function ShopFrameDev.init()
	Commands.register(Ui.FrameCommand, function(player, args)
		local current = player:GetAttribute(Ui.FrameAttribute)
		if typeof(current) ~= "string" then
			current = Ui.FrameStyle
		end
		local style: string? = nil
		if args[1] then
			style = styleOf(args[1])
			if not style then
				local names = {}
				for name in Ui.Frames do
					table.insert(names, string.lower(name))
				end
				table.sort(names)
				warn(`[Shop] {Ui.FrameCommand} {table.concat(names, " | ")}`)
				return
			end
		else
			-- The next one along, in name order.
			local names = {}
			for name in Ui.Frames do
				table.insert(names, name)
			end
			table.sort(names)
			local at = table.find(names, current) or 0
			style = names[at % #names + 1]
		end
		player:SetAttribute(Ui.FrameAttribute, style)
		print(`[Shop] {player.Name}'s shop frame is {style}`)
	end)
end

return ShopFrameDev
