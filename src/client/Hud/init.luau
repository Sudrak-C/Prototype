--!strict
-- Match HUD. Each piece is its own file; this just lays them out.
--   very top:      TimerView, OverloadView (Hunters + Protectors)
--   bottom centre: VitalsView (health + stamina)
--   bottom left:   TeamCards (Protectors)
--   bottom right:  AbilitySlots (Protectors, Hunters)
-- The Survivor's slots, item bar and perks are in client/Survivor.

local StarterGui = game:GetService("StarterGui")

local AbilitySlots = require(script.AbilitySlots)
local HudRoot = require(script.HudRoot)
local OverloadView = require(script.OverloadView)
local Rough = require(script.Rough)
local TeamCards = require(script.TeamCards)
local TimerView = require(script.TimerView)
local VitalsView = require(script.VitalsView)

local Hud = {}

local canvas: Frame

function Hud.init()
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health, false)
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, false)

	Rough.watchStyle() -- /edges switches panel edges live
	canvas = HudRoot.create()
	local top = HudRoot.topStack(canvas, Vector2.new(420, TimerView.HEIGHT + 60), TimerView.WIDTH)
	TimerView.init(top)
	OverloadView.init(top, TimerView.HEIGHT)
	VitalsView.init(canvas)
	TeamCards.init(canvas)
	AbilitySlots.init(canvas)
end

-- The whole screen, for the round's own parts of the HUD (client/Round). They're
-- hidden with the rest while a menu is open.
function Hud.canvas(): Frame
	return canvas
end

-- For full-screen menus. Everything keeps updating while it's hidden.
function Hud.setVisible(visible: boolean)
	(canvas.Parent :: ScreenGui).Enabled = visible
end

return Hud
