--!strict
-- While an item is being used: a thin bar over the health bar, with the item's
-- name and the seconds left above it. The server's times decide (Round/Items).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SurvivorUiConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local Rough = require(script.Parent.Parent.Hud.Rough)
local VitalsView = require(script.Parent.Parent.Hud.VitalsView)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local ItemInfo = require(script.Parent.ItemInfo)

local B = Config.UseBar

local UseBar = {}

local player = Players.LocalPlayer
local track: Frame
local fill: Frame
local label: TextLabel

-- Every frame.
function UseBar.update()
	local from = player:GetAttribute("UseStartsAt") :: number?
	local to = player:GetAttribute("UseEndsAt") :: number?
	local slot = player:GetAttribute("HeldItem") :: number?
	local item = if slot then ItemInfo.get(player:GetAttribute("Item" .. slot)) else nil
	if not (from and to and item) then
		track.Visible = false
		return
	end
	local left = math.clamp(to - LocalState.now(), 0, to - from)
	fill.Size = UDim2.fromScale(1 - left / math.max(to - from, 0.01), 1)
	label.Text = string.format(B.Format, string.upper(item.Name), left)
	track.Visible = true
end

function UseBar.init(canvas: Frame)
	track = Rough.new("Frame", {
		Name = "UseBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -B.Bottom),
		Size = UDim2.fromOffset(VitalsView.WIDTH, B.Height),
		BackgroundColor3 = B.TrackColor,
		BackgroundTransparency = B.TrackTransparency,
		BorderSizePixel = 0,
		Visible = false,
	}, canvas)
	fill = Rough.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = B.Color,
		BorderSizePixel = 0,
	}, track)
	label = Widgets.text(track, "", B.TextSize, B.Color)
	label.FontFace = Font.new(label.FontFace.Family, Enum.FontWeight.Bold)
	label.AnchorPoint = Vector2.new(0, 1)
	label.Position = UDim2.fromOffset(0, -B.TextGap)
	label.Size = UDim2.new(1, 0, 0, B.TextSize + 4)
	Rough.new("UIStroke", { Color = B.TrackColor, Thickness = B.TextStroke }, label)
end

return UseBar
