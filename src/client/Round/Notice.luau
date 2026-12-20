--!strict
-- Messages in the upper middle: dark text on a brush stroke. A new one replaces
-- the last.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Parent.Shop.Motion)
local Widgets = require(script.Parent.Parent.Shop.Widgets)

local C = Config.Ui.Colors
local L = Config.Ui.Notice

local Notice = {}

local group: CanvasGroup
local label: TextLabel
local shown = 0

local function fade(transparency: number)
	Motion.tween(group, L.FadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { GroupTransparency = transparency })
end

-- `name` is one of RoundConfig.Text.Notices; the rest fills in its %d's.
function Notice.show(name: string, ...: any)
	local text = Config.Text.Notices[name]
	if not text then
		return
	end
	shown += 1
	local id = shown
	label.Text = if select("#", ...) > 0 then string.format(text, ...) else text
	group.Visible = true
	fade(0)
	task.delay(L.Seconds, function()
		if shown == id then
			fade(1)
			task.wait(L.FadeTime)
			if shown == id then
				group.Visible = false
			end
		end
	end)
end

function Notice.init(canvas: Frame)
	group = Rough.new("CanvasGroup", {
		Name = "RoundNotice",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, L.Y),
		Size = UDim2.fromOffset(L.Width + 40, L.Height + 20),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
	}, canvas)
	local strip = Rough.holder(
		group,
		UDim2.fromOffset(L.Width, L.Height),
		UDim2.fromScale(0.5, 0.5),
		Vector2.new(0.5, 0.5)
	)
	Widgets.texture(strip, "Brush", C.Border, Widgets.Z.Brush)
	label = Widgets.text(strip, "", L.TextSize, C.Ink)
	label.Position = UDim2.fromOffset(18, 0)
	label.Size = UDim2.new(1, -36, 1, 0)
	label.TextScaled = true
	Rough.new("UITextSizeConstraint", { MaxTextSize = L.TextSize, MinTextSize = 12 }, label)
	Rough.new("UIPadding", { PaddingTop = UDim.new(0, L.Padding), PaddingBottom = UDim.new(0, L.Padding) }, label)
end

return Notice
