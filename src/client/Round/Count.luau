--!strict
-- LEVERS x/5 next to the timer, with a box per lever. For the Survivor and the
-- Saviors.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local State = require(script.Parent.State)

local C = Config.Ui.Colors
local L = Config.Ui.Count

local Count = {}

local holder: Frame
local label: TextLabel
local boxes: { Frame } = {}

function Count.update()
	local total = ReplicatedStorage:GetAttribute("LeversTotal") :: number?
	holder.Visible = total ~= nil and State.isPlaying() and State.isSaviorSide()
	if not total then
		return
	end
	local done = (ReplicatedStorage:GetAttribute("LeversDone") :: number?) or 0
	label.Text = string.format(Config.Text.Levers, done, total)
	for i = #boxes + 1, total do
		local box = Rough.new("Frame", {
			Position = UDim2.fromOffset((i - 1) * (L.BoxSize + L.BoxGap), L.TextSize + 8),
			Size = UDim2.fromOffset(L.BoxSize, L.BoxSize),
			BorderSizePixel = 0,
		}, holder)
		Rough.new("UIStroke", { Color = C.Border, Thickness = 1.5 }, box)
		boxes[i] = box
	end
	for i, box in boxes do
		box.Visible = i <= total
		box.BackgroundColor3 = if i <= done then C.Border else C.Box
	end
end

function Count.init(canvas: Frame)
	holder = Rough.holder(canvas, UDim2.fromOffset(200, 60), UDim2.new(0.5, L.X, 0, L.Y))
	label = Rough.text(holder, "", L.TextSize, C.Text)
	label.Size = UDim2.new(1, 0, 0, L.TextSize + 2)
	label.TextXAlignment = Enum.TextXAlignment.Left
	Rough.new("UIStroke", { Color = C.Box, Thickness = 1.5 }, label) -- readable over bright walls
end

return Count
