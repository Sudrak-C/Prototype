--!strict
-- The survivor armory: the player's loadout of weapons, armour, perks and
-- consumables around their own avatar. Opened only by the server for now
-- (ArmoryService.Open, which /survivor uses; later an NPC or workbench prompt),
-- or by Armory.open() from another client script. Closes with < RETURN and Escape.
--   Window   everything on screen while it's open
--   Store    the player's armory; money is the shop's
--   Scene, Slot, Grid, Note, Layout   the parts of the window
-- While it's open the camera lock is paused, attacks are off, and the HUD, chat
-- and player list are hidden (MenuChrome). It closes the shop if that's open.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local MenuChrome = require(script.Parent.MenuChrome)
local Sounds = require(script.Parent.Shop.Sounds)
local Store = require(script.Store)
local Window = require(script.Window)

local Armory = {}

local NAME = "Armory"

local window: Window.Window? = nil
local connections: { RBXScriptConnection } = {} -- only while it's open

function Armory.isOpen(): boolean
	return window ~= nil
end

function Armory.close()
	local old = window
	if not old then
		return
	end
	window = nil
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	old.destroy()
	MenuChrome.leave(NAME)
end

function Armory.open()
	if window then
		return
	end
	MenuChrome.closeOthers(NAME)
	window = Window.new(function()
		Sounds.play("Click")
		Armory.close()
	end)
	MenuChrome.enter(NAME, Armory.close)

	-- Escape belongs to Roblox: it always opens Roblox's own menu too, and may
	-- not reach scripts as a key. So that menu opening also closes the armory.
	connections = {
		UserInputService.InputBegan:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.Escape then
				Armory.close()
			end
		end),
		GuiService.MenuOpened:Connect(Armory.close),
	}
end

-- Call once, after Shop.init().
function Armory.init()
	Store.init()
	local open = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ArmoryOpen") :: RemoteEvent
	open.OnClientEvent:Connect(Armory.open)
end

return Armory
