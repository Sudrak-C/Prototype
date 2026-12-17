--!strict
-- The shop. Opens with the button on the left, ShopUiConfig.ToggleKey and
-- /shop; closes with X, the key again and Escape.
--   Window        everything on screen while it's open
--   Store         the player's money, entities and roll list
--   EntityList, Preview, InfoPanel, RollListView   the parts of the window
-- While it's open the camera lock is paused, attacks are off, and the HUD, chat
-- and player list are hidden.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local CameraLock = require(script.Parent.CameraLock)
local Hud = require(script.Parent.Hud)
local LocalState = require(script.Parent.LocalState)
local Rough = require(script.Parent.Hud.Rough)
local Sounds = require(script.Sounds)
local Store = require(script.Store)
local Widgets = require(script.Widgets)
local Window = require(script.Window)

local Shop = {}

local window: Window.Window? = nil
local connections: { RBXScriptConnection } = {} -- only while it's open
local openButton: ScreenGui

-- Roblox's own windows that would cover the tabs and the money.
local COVERING = { Enum.CoreGuiType.Chat, Enum.CoreGuiType.PlayerList }
local hidden: { Enum.CoreGuiType } = {} -- the ones the shop turned off

local function hideCovering()
	for _, kind in COVERING do
		if StarterGui:GetCoreGuiEnabled(kind) then
			StarterGui:SetCoreGuiEnabled(kind, false)
			table.insert(hidden, kind)
		end
	end
end

local function showCovering()
	for _, kind in hidden do
		StarterGui:SetCoreGuiEnabled(kind, true)
	end
	table.clear(hidden)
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
	openButton.Enabled = true
	showCovering()
	Hud.setVisible(true)
	LocalState.menuOpen = false
	CameraLock.setMenuOpen("Shop", false)
end

function Shop.open()
	if window then
		return
	end
	window = Window.new(function()
		Sounds.play("Click")
		Shop.close()
	end)
	openButton.Enabled = false
	hideCovering()
	Hud.setVisible(false)
	LocalState.menuOpen = true
	CameraLock.setMenuOpen("Shop", true)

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

	local button = Widgets.button(
		openButton,
		settings.Position,
		UDim2.fromOffset(settings.Size.X, settings.Size.Y),
		settings.TextSize,
		{ text = settings.Text, fill = Ui.Colors.ButtonQuiet, color = UiConfig.Colors.Text, enabled = true },
		function()
			Sounds.play("Click")
			Shop.open()
		end
	)

	-- Sized like the HUD.
	local scale = Rough.new("UIScale", {}, button.frame)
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
