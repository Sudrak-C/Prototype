--!strict
-- The shop. Opens with the button on the left, ShopUiConfig.ToggleKey and
-- /shop; closes with < BACK, the key again and Escape.
--   Window        everything on screen while it's open
--   Store         the player's money, entities and roll list
--   Panel, EntityList, RollListView   the framed panel on the left
--   Stage (a scene in the world, with Environment) or Preview (a viewport)   the model
--   InfoPanel     the right side; Portrait   the round portraits
--   Backdrop, Tint, Motion, Widgets   shared with the armory
-- While it's open the camera lock is paused, attacks are off, and the HUD, the
-- button, chat and player list are hidden (MenuChrome).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local MenuChrome = require(script.Parent.MenuChrome)
local Rough = require(script.Parent.Hud.Rough)
local Sounds = require(script.Sounds)
local Store = require(script.Store)
local Widgets = require(script.Widgets)
local Window = require(script.Window)

local Shop = {}

local NAME = "Shop"

local window: Window.Window? = nil
local connections: { RBXScriptConnection } = {} -- only while it's open
local openButton: ScreenGui

-- The button is gone in these phases of a round (the key still works).
local NO_BUTTON = { Roll = true, Prep = true, Match = true, Overtime = true }

function Shop.isOpen(): boolean
	return window ~= nil
end

function Shop.close()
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

function Shop.open()
	-- Not over another menu (the armory).
	if window or MenuChrome.anyOpen() then
		return
	end
	window = Window.new(function()
		Sounds.play("Click")
		Shop.close()
	end)
	MenuChrome.enter(NAME, Shop.close)

	-- Escape belongs to Roblox: it always opens Roblox's own menu too, and may
	-- not reach scripts as a key. So that menu opening also closes the shop.
	connections = {
		UserInputService.InputBegan:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.Escape then
				Shop.close()
			end
		end),
		GuiService.MenuOpened:Connect(Shop.close),
	}
end

local function makeOpenButton()
	local settings = Ui.OpenButton
	openButton = Instance.new("ScreenGui")
	openButton.Name = "ShopButton"
	openButton.ResetOnSpawn = false
	openButton.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	openButton.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	-- Sized like the HUD. The scale is on a holder: the button has its own for
	-- the press.
	local holder = Rough.holder(openButton, UDim2.fromOffset(settings.Size.X, settings.Size.Y), settings.Position)
	-- Not the gui's Enabled: that's MenuChrome's, for while a menu is open.
	local function showForPhase()
		holder.Visible = not NO_BUTTON[ReplicatedStorage:GetAttribute("RoundPhase") :: any]
	end
	showForPhase()
	ReplicatedStorage:GetAttributeChangedSignal("RoundPhase"):Connect(showForPhase)
	local button = Widgets.button(
		holder,
		UDim2.new(),
		UDim2.fromScale(1, 1),
		settings.TextSize,
		{ text = settings.Text, fill = Ui.Colors.ButtonQuiet, color = UiConfig.Colors.Text, enabled = true },
		function()
			Sounds.play("Click")
			Shop.open()
		end
	)

	local scale = Rough.new("UIScale", {}, holder)
	local function fit()
		local space, reference = openButton.AbsoluteSize, UiConfig.Scale.ReferenceSize
		scale.Scale = math.clamp(
			math.min(space.X / reference.X, space.Y / reference.Y),
			UiConfig.Scale.Min,
			UiConfig.Scale.Max
		)
		Widgets.setScale(openButton, scale.Scale)
	end
	fit()
	openButton:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

	local function showKey()
		local keyboard = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		button.label.Text = if settings.ShowKey and keyboard
			then `{settings.Text} [{UserInputService:GetStringForKeyCode(Ui.ToggleKey)}]`
			else settings.Text
	end
	showKey()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(showKey)
end

-- Call once.
function Shop.init()
	Sounds.init()
	Store.init()
	makeOpenButton()

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or input.KeyCode ~= Ui.ToggleKey then
			return
		end
		if window then
			Shop.close()
		else
			Shop.open()
		end
	end)
	local open = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ShopOpen") :: RemoteEvent
	open.OnClientEvent:Connect(Shop.open)
end

return Shop
