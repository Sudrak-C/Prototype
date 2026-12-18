--!strict
-- What every full-screen menu (the shop, the armory) changes around itself:
-- while any is open the camera lock is paused, attacks are off (LocalState),
-- and the HUD, chat and player list are hidden. Only one menu at a time.

local StarterGui = game:GetService("StarterGui")

local CameraLock = require(script.Parent.CameraLock)
local Hud = require(script.Parent.Hud)
local LocalState = require(script.Parent.LocalState)

local MenuChrome = {}

-- Roblox's own windows that would cover the menus' top bars.
local COVERING = { Enum.CoreGuiType.Chat, Enum.CoreGuiType.PlayerList }
local hidden: { Enum.CoreGuiType } = {} -- the ones a menu turned off

local open: { [string]: () -> () } = {} -- name -> how to close it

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
