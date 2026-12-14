--!strict
-- Match HUD. Each piece is its own file; this just lays them out.
--   top centre:    TimerView, OverloadView (Hunters + Protectors)
--   bottom centre: VitalsView (health + stamina)
--   bottom left:   TeamCards (Protectors)
--   bottom right:  AbilitySlots (Protectors, Hunters) / ammo placeholder (Survivors)

local StarterGui = game:GetService("StarterGui")

local AbilitySlots = require(script.AbilitySlots)
local HudRoot = require(script.HudRoot)
local OverloadView = require(script.OverloadView)
local TeamCards = require(script.TeamCards)
local TimerView = require(script.TimerView)
local VitalsView = require(script.VitalsView)

local Hud = {}

function Hud.init()
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health, false)

	local canvas = HudRoot.create()
	TimerView.init(canvas)
	OverloadView.init(canvas, TimerView.HEIGHT + 6)
	VitalsView.init(canvas)
	TeamCards.init(canvas)
	AbilitySlots.init(canvas)
end

return Hud
