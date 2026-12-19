--!strict
-- The big countdown in the middle: for the Hunter while held at the spawn, and
-- for a dead Savior until they come back. And the line for players who joined
-- while a round runs.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local Rough = require(script.Parent.Parent.Hud.Rough)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local State = require(script.Parent.State)

local C = Config.Ui.Colors
local L = Config.Ui.Countdown

local Countdown = {}

local panel: Frame
local number: TextLabel
local caption: TextLabel
local waiting: TextLabel

-- What's being counted down to, if anything.
local function current(): (number?, string)
	if State.role() == "Hunter" and State.phase() == "Prep" then
		return ReplicatedStorage:GetAttribute("RoundEndsAt") :: number?, Config.Text.Held
	end
	return Players.LocalPlayer:GetAttribute("RespawnAt") :: number?, Config.Text.Respawn
end

-- Every frame.
function Countdown.update()
	local endsAt, text = current()
	panel.Visible = endsAt ~= nil and State.isPlaying()
	if endsAt then
		number.Text = tostring(math.max(0, math.ceil(endsAt - LocalState.now())))
		caption.Text = text
	end
	waiting.Visible = State.isPlaying() and State.role() == nil
end

function Countdown.init(canvas: Frame)
	panel = Widgets.panel(
		canvas,
		UDim2.new(0.5, -L.Width / 2, L.Y, -L.Height / 2),
		UDim2.fromOffset(L.Width, L.Height),
		C.Box,
		0.1
	)
	panel.Name = "RoundCountdown"
	panel.Active = false
	caption = Widgets.text(panel, "", L.TextSize, C.Dim)
	caption.Position = UDim2.fromOffset(0, 16)
	caption.Size = UDim2.new(1, 0, 0, L.TextSize + 4)
	number = Widgets.text(panel, "", L.NumberTextSize, C.Text)
	number.Position = UDim2.fromOffset(0, 40)
	number.Size = UDim2.new(1, 0, 1, -50)

	waiting = Rough.text(canvas, Config.Text.Waiting, L.TextSize, C.Text)
	waiting.Position = UDim2.fromScale(0, Config.Ui.Notice.Y - 0.02)
	waiting.Size = UDim2.new(1, 0, 0, L.TextSize + 4)
	Rough.new("UIStroke", { Color = C.Box, Thickness = 1.5 }, waiting)
end

return Countdown
