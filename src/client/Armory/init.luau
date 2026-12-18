--!strict
-- The survivor armory: the player's loadout of weapons, armour, perks and
-- consumables around their own avatar. Opened only by the server for now
-- (ArmoryService.Open, which /survivor uses; later an NPC or workbench prompt),
-- or by Armory.open() from another client script. Closes with < RETURN and Escape
-- (which first only closes the buy confirmation, if that's up).
--   Window   everything on screen while it's open
--   Store    the player's armory; money is the shop's
--   Scene, Slot, Grid, Note, Confirm, Layout   the parts of the window
-- While it's open the camera lock is paused, attacks are off, and the HUD, chat
-- and player list are hidden (MenuChrome). It closes the shop if that's open.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local MenuChrome = require(script.Parent.MenuChrome)
local Ui = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmoryUiConfig"))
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
	-- not reach scripts as a key. So that menu opening also counts. One press
	-- comes as both, so right after Escape closed the buy confirmation the
	-- other half is ignored rather than closing the armory as well.
	local ignoreUntil = 0
	local function escape()
		local current = window
		if not current or os.clock() < ignoreUntil then
			return
		end
		if current.escape() then
			ignoreUntil = os.clock() + Ui.Confirm.EscapeGrace
			return
		end
		Armory.close()
	end
	connections = {
		UserInputService.InputBegan:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.Escape then
				escape()
			end
		end),
		GuiService.MenuOpened:Connect(escape),
	}
end

-- Call once, after Shop.init().
function Armory.init()
	Store.init()
	local open = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ArmoryOpen") :: RemoteEvent
	open.OnClientEvent:Connect(Armory.open)
	-- /gridcols (GridDev): tiles per row, live.
	local columns = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("LoadoutGridColumns") :: RemoteEvent
	columns.OnClientEvent:Connect(function(count: number)
		if typeof(count) ~= "number" then
			return
		end
		local layout: any = Ui.Layout
		layout.GridColumns = math.clamp(math.floor(count), 1, Ui.Layout.GridMaxColumns)
		local current = window
		if current then
			current.refit()
		end
	end)
end

return Armory
