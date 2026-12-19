--!strict
-- What every full-screen menu (the shop, the armory) changes around itself:
-- while any is open the camera lock is paused, attacks are off (LocalState),
-- and the HUD, every other gui in UiConfig.HiddenInMenus (the SHOP button...),
-- chat and player list are hidden. Only one menu at a time.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local UiConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiConfig"))

local CameraLock = require(script.Parent.CameraLock)
local Hud = require(script.Parent.Hud)
local LocalState = require(script.Parent.LocalState)

local MenuChrome = {}

-- Roblox's own windows that would cover the menus' top bars.
local COVERING = { Enum.CoreGuiType.Chat, Enum.CoreGuiType.PlayerList }
local hidden: { Enum.CoreGuiType } = {} -- the ones a menu turned off

local hiddenGuis: { ScreenGui } = {} -- the game's own that a menu turned off

local open: { [string]: () -> () } = {} -- name -> how to close it

local function hideCovering()
	for _, kind in COVERING do
		if StarterGui:GetCoreGuiEnabled(kind) then
			StarterGui:SetCoreGuiEnabled(kind, false)
			table.insert(hidden, kind)
		end
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	for _, name in UiConfig.HiddenInMenus do
		local gui = playerGui:FindFirstChild(name)
		if gui and gui:IsA("ScreenGui") and gui.Enabled then
			gui.Enabled = false
			table.insert(hiddenGuis, gui)
		end
	end
end

local function showCovering()
	for _, kind in hidden do
		StarterGui:SetCoreGuiEnabled(kind, true)
	end
	table.clear(hidden)
	for _, gui in hiddenGuis do
		gui.Enabled = true
	end
	table.clear(hiddenGuis)
end

function MenuChrome.anyOpen(): boolean
	return next(open) ~= nil
end

-- Closes every open menu but `name`.
function MenuChrome.closeOthers(name: string)
	for other, close in table.clone(open) do
		if other ~= name then
			close()
		end
	end
end

-- Call when a menu opens. `close` closes it (and must call leave()).
function MenuChrome.enter(name: string, close: () -> ())
	if not MenuChrome.anyOpen() then
		hideCovering()
		Hud.setVisible(false)
	end
	open[name] = close
	LocalState.menuOpen = true
	CameraLock.setMenuOpen(name, true)
end

-- Call when a menu closes.
function MenuChrome.leave(name: string)
	if not open[name] then
		return
	end
	open[name] = nil
	CameraLock.setMenuOpen(name, false)
	if not MenuChrome.anyOpen() then
		showCovering()
		Hud.setVisible(true)
		LocalState.menuOpen = false
	end
end

return MenuChrome
