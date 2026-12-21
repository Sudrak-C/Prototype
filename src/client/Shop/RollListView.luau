--!strict
-- The ROLL LIST tab, inside the left panel: the Saviors and the Hunters the
-- player can be rolled as, a row of stamp-ring portraits each (empty rings for
-- the free places), then everything they own that isn't in the list, dimmed.
-- Click one in the list to take it out, a dimmed one to put it in.
-- Settings in ShopUiConfig.RollList.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ShopConfig"))
local Ui = require(Shared:WaitForChild("ShopUiConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Motion)
local Portrait = require(script.Parent.Portrait)
local Sounds = require(script.Parent.Sounds)
local Store = require(script.Parent.Store)
local Widgets = require(script.Parent.Widgets)

local L = Ui.RollList
local M = Ui.Motion

export type Callbacks = {
	click: (entity: Config.Entity, inList: boolean) -> (),
	hover: (entity: Config.Entity, frame: GuiObject, inList: boolean) -> (),
	leave: (frame: GuiObject) -> (),
}

export type RollListView = {
	refresh: () -> (), -- after the player's state changed (rebuilds it)
	setVisible: (visible: boolean) -> (),
	fadeIn: () -> (),
}

local RollListView = {}

local EDGE = Widgets.EDGE
local TABS: { Config.Tab } = { "Protectors", "Hunters" }

local byName: { [string]: Config.Entity } = {}
for _, entity in Config.Entities do
	byName[entity.Name] = entity
end

-- In `panel`, from `top` to `bottom` pixels off its edges, `padding` in from
-- its sides.
function RollListView.new(panel: Frame, padding: number, top: number, bottom: number, on: Callbacks): RollListView
	local scroller, setHeight = Widgets.scroller(panel, padding, top, bottom)
	scroller.Visible = false
	local content = Rough.holder(scroller, UDim2.fromScale(1, 1))
	content.Name = "RollList"

	local cell = L.PortraitSize + L.PortraitGap
	local cellHeight = L.PortraitSize + L.NameGap + L.NameTextSize + 4
	local width = Ui.Panel.Size.X - padding * 2 - Widgets.SCROLLBAR
	local columns = math.max(math.floor((width + L.PortraitGap) / cell), 1)

	local function heading(text: string, y: number, color: Color3?): number
		local label = Widgets.text(content, text, L.HeadingTextSize, color)
		label.Position = UDim2.fromOffset(EDGE, y)
		label.Size = UDim2.new(1, -EDGE - Widgets.SCROLLBAR, 0, L.HeadingTextSize + 4)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.FontFace = Font.new(label.FontFace.Family, Enum.FontWeight.Bold)
		return y + L.HeadingTextSize + 4 + L.HeadingGap
	end

	-- One portrait with its name under it, at place `index` of the grid that
	-- starts at `y`.
	local function place(index: number, y: number): UDim2
		local column = (index - 1) % columns
		local row = (index - 1) // columns
		return UDim2.fromOffset(EDGE + column * cell, y + row * (cellHeight + L.PortraitGap / 2))
	end

	local function portrait(entity: Config.Entity, at: UDim2, inList: boolean)
		local button = Rough.new("TextButton", {
			Name = entity.Name,
			Position = at,
			Size = UDim2.fromOffset(L.PortraitSize, cellHeight),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			ZIndex = Widgets.Z.Content,
		}, content)
		local picture = Portrait.new(button, entity, L.PortraitSize)
		picture.setDim(not inList)
		picture.setRingColor(if inList then Ui.Colors.Border else L.Dim)
		local name = Widgets.text(button, entity.Name, L.NameTextSize, if inList then UiConfig.Colors.Text else L.Dim)
		name.Position = UDim2.fromOffset(-L.PortraitGap / 2, L.PortraitSize + L.NameGap)
		name.Size = UDim2.new(1, L.PortraitGap, 0, L.NameTextSize + 4)
		button.MouseEnter:Connect(function()
			Sounds.play("Hover")
			picture.setRingColor(Ui.Colors.BorderHover)
			on.hover(entity, picture.frame, inList)
		end)
		button.MouseLeave:Connect(function()
			picture.setRingColor(if inList then Ui.Colors.Border else L.Dim)
			on.leave(picture.frame)
		end)
		button.Activated:Connect(function()
			Sounds.play("Click")
			on.click(entity, inList)
		end)
	end

	local function emptyRing(at: UDim2)
		Rough.new("ImageLabel", {
			Name = "Free",
			Position = at,
			Size = UDim2.fromOffset(L.PortraitSize, L.PortraitSize),
			BackgroundTransparency = 1,
			Image = Ui.Images.Ring,
			ImageColor3 = L.EmptyRing,
			ZIndex = Widgets.Z.Content,
		}, content)
	end

	local function rows(count: number): number
		return math.max(math.ceil(count / columns), 1)
	end

	local function refresh()
		for _, child in content:GetChildren() do
			child:Destroy()
		end
		local state = Store.get()
		local y = EDGE
		local listed: { [string]: boolean } = {}
		for _, tab in TABS do
			local list = state.RollList[tab]
			local limit = Config.RollListLimits[tab]
			y = heading(string.format(Ui.Text.RollHeading, (Ui.Text.Tabs :: any)[tab], #list, limit), y, Widgets.accent(tab))
			local index = 0
			for _, name in list do
				local entity = byName[name]
				if entity then
					index += 1
					listed[name] = true
					portrait(entity, place(index, y), true)
				end
			end
			for free = index + 1, math.max(limit, index) do
				emptyRing(place(free, y))
			end
			y += rows(math.max(limit, index)) * (cellHeight + L.PortraitGap / 2) + L.SectionGap
		end

		-- What they own but haven't put in.
		y = heading(Ui.Text.RollOwned, y, UiConfig.Colors.TextDim)
		local index = 0
		for _, entity in Config.Entities do
			if Store.owns(entity) and not listed[entity.Name] then
				index += 1
				portrait(entity, place(index, y), false)
			end
		end
		if index == 0 then
			local none = Widgets.text(content, Ui.Text.RollNoneOwned, L.NoteTextSize, UiConfig.Colors.TextDim)
			none.Position = UDim2.fromOffset(EDGE, y)
			none.Size = UDim2.new(1, -EDGE - Widgets.SCROLLBAR, 0, L.NoteTextSize + 4)
			none.TextXAlignment = Enum.TextXAlignment.Left
			y += L.NoteTextSize + 4
		else
			y += rows(index) * (cellHeight + L.PortraitGap / 2)
		end
		setHeight(y + EDGE)
	end

	return {
		refresh = refresh,
		setVisible = function(visible)
			scroller.Visible = visible
		end,
		fadeIn = function()
			Motion.fadeIn(content, M.InfoFadeTime)
		end,
	}
end

return RollListView
