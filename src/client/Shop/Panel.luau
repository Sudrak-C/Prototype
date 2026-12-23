--!strict
-- The one framed panel on the left of the shop: the worn border (Stitch or
-- Claw, ShopUiConfig.FrameStyle; /frame switches it live), filled with the
-- tab's colour under black grime, darker towards the bottom; the tab's
-- title, the three tabs, and below them the list (EntityList, or RollListView
-- in the ROLL LIST tab). Settings in ShopUiConfig.Panel.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Motion)
local Sounds = require(script.Parent.Sounds)
local Tint = require(script.Parent.Tint)
local Widgets = require(script.Parent.Widgets)

local P = Ui.Panel
local M = Ui.Motion

export type Panel = {
	frame: Frame,
	setTab: (tab: Ui.Tab, seconds: number) -> (), -- the title, the tabs' look and the colours
	setFrameStyle: (style: string) -> (), -- "Stitch" or "Claw"
	setHeight: (top: number, height: number) -> (), -- where it is on the canvas
}

local Panel = {}

local TABS: { Ui.Tab } = { "Protectors", "Hunters", "RollList" }
local BLACK = Color3.new(0, 0, 0)

-- The frame texture for `style`, or the configured one.
function Panel.frameOf(style: string?): Ui.Texture
	return Ui.Frames[style or ""] or Ui.Frames[Ui.FrameStyle] or Ui.Frames.Stitch
end

-- In `parent` (the canvas); the fill follows `tint`, which setTab moves to the
-- tab's colour. `onTab` runs when a tab is clicked.
function Panel.new(parent: Instance, tint: Tint.Tint, onTab: (tab: Ui.Tab) -> ()): Panel
	local frame = Rough.new("Frame", {
		Name = "Panel",
		Position = UDim2.fromOffset(P.Left, P.Top),
		Size = UDim2.fromOffset(P.Width, 0), -- setHeight() does the rest
		BackgroundTransparency = 1,
		Active = true, -- keeps the mouse from what's behind it
		ZIndex = Widgets.Z.Content,
	}, parent)

	-- Inside the border: the tab's colour, the grime (black, so it can't take a
	-- colour itself), black coming in from the bottom, then a little smoke.
	local inside = Rough.new("Frame", {
		Name = "Inside",
		Position = UDim2.fromOffset(P.Inset, P.Inset),
		Size = UDim2.new(1, -P.Inset * 2, 1, -P.Inset * 2),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = Widgets.Z.Back,
	}, frame)
	tint.bind(inside, "BackgroundColor3")
	Rough.new("ImageLabel", {
		Name = "Grime",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = Ui.Images.Grime,
		ImageTransparency = P.GrimeTransparency,
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = Widgets.Z.Back,
	}, inside)
	local darken = Rough.new("Frame", {
		Name = "Darken",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = BLACK,
		BorderSizePixel = 0,
		ZIndex = Widgets.Z.Back,
	}, inside)
	Rough.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(1 - P.DarkenTop, 1 - P.DarkenBottom),
	}, darken)
	if P.SmokeTransparency < 1 then
		Rough.new("ImageLabel", {
			Name = "Smoke",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Ui.Images.Smoke,
			ImageColor3 = Ui.Colors.Border,
			ImageTransparency = P.SmokeTransparency,
			ScaleType = Enum.ScaleType.Crop,
			ZIndex = Widgets.Z.Back,
		}, inside)
	end

	local border = Widgets.textureFrom(frame, Panel.frameOf(nil), "Frame", P.FrameColor, Widgets.Z.Border)

	-- The title and the line under it.
	local width = P.Width - P.Padding * 2
	local title = Widgets.text(frame, "", P.TitleTextSize)
	title.Position = UDim2.fromOffset(P.Padding, P.TitleY)
	title.Size = UDim2.fromOffset(width, P.TitleTextSize)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.FontFace = Font.new(title.FontFace.Family, Enum.FontWeight.Bold)
	local subtitle = Widgets.text(frame, "", P.SubtitleTextSize, UiConfig.Colors.TextDim)
	subtitle.Position = UDim2.fromOffset(P.Padding, P.TitleY + P.TitleTextSize + P.SubtitleGap)
	subtitle.Size = UDim2.fromOffset(width, P.SubtitleTextSize + 4)
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.FontFace = Font.new(subtitle.FontFace.Family, Enum.FontWeight.Regular, Enum.FontStyle.Italic)

	-- The tabs: small worn buttons, the active one filled with its colour.
	type Tab = { frame: TextButton, label: TextLabel, border: ImageLabel }
	local tabs: { [Ui.Tab]: Tab } = {}
	local tabWidth = (width - P.TabGap * (#TABS - 1)) / #TABS
	for i, name in TABS do
		local button = Widgets.clickable(
			frame,
			UDim2.fromOffset(P.Padding + (i - 1) * (tabWidth + P.TabGap), P.TabY),
			UDim2.fromOffset(tabWidth, P.TabHeight),
			Ui.TabIdleFill,
			function()
				Sounds.play("Click")
				onTab(name)
			end
		)
		button.Name = name
		button.BackgroundTransparency = Ui.TabIdleTransparency
		local edge = Widgets.texture(button, "Double", Ui.Colors.BorderDim, Widgets.Z.Border)
		local label = Widgets.text(button, (Ui.Text.Tabs :: any)[name], P.TabTextSize, UiConfig.Colors.TextDim)
		label.FontFace = Font.new(label.FontFace.Family, Enum.FontWeight.Bold)
		tabs[name] = { frame = button, label = label, border = edge }
	end

	local current: Ui.Tab? = nil
	return {
		frame = frame,
		setTab = function(tab, seconds)
			local changed = tab ~= current
			current = tab
			title.Text = (Ui.Text.Titles :: any)[tab]
			subtitle.Text = (Ui.Text.Subtitles :: any)[tab]
			tint.set(Ui.PanelTints[tab], seconds)
			for name, button in tabs do
				local active = name == tab
				Widgets.setFill(button.frame, if active then Ui.TabFills[name] else Ui.TabIdleFill)
				button.frame.BackgroundTransparency = if active then 0 else Ui.TabIdleTransparency
				button.label.TextColor3 = if active then UiConfig.Colors.Text else UiConfig.Colors.TextDim
				button.border.ImageColor3 = if active then Ui.Colors.Border else Ui.Colors.BorderDim
			end
			if changed and seconds > 0 then
				Motion.fadeIn(title, M.InfoFadeTime)
				Motion.fadeIn(subtitle, M.InfoFadeTime)
			end
		end,
		setHeight = function(top, height)
			frame.Position = UDim2.fromOffset(P.Left, top)
			frame.Size = UDim2.fromOffset(P.Width, height)
		end,
		setFrameStyle = function(style)
			local texture = Panel.frameOf(style)
			border.Image = texture.Image
			border.SliceCenter = texture.SliceCenter
			border:SetAttribute("SliceScale", texture.SliceScale)
			local gui = border:FindFirstAncestorOfClass("ScreenGui")
			local factor = (gui and gui:GetAttribute("BorderScale") :: number?) or 1
			border.SliceScale = math.max(texture.SliceScale * factor, 0.01)
			border.Position = UDim2.fromOffset(-texture.Bleed, -texture.Bleed)
			border.Size = UDim2.new(1, texture.Bleed * 2, 1, texture.Bleed * 2)
		end,
	}
end

return Panel
