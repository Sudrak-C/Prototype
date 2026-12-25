--!strict
-- The grid of one category's items (armour, perks, items or weapons) under the loadout's
-- top row, each with its name under it: GridColumns across, packed from the
-- left, as many rows as it needs, scrolling down. A thin scroll bar shows at its right
-- edge only while there's more than fits and the mouse is over it.
-- While there's more below, its bottom edge fades out (a gradient over the whole grid, in a CanvasGroup).
-- Perks are rings, armour tall boxes, items squares and weapons wide boxes. Items not owned are dim.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ArmoryConfig"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local Motion = require(script.Parent.Parent.Shop.Motion)
local Layout = require(script.Parent.Layout)
local Slot = require(script.Parent.Slot)
local Store = require(script.Parent.Store)

local C = Ui.Colors
local L = Ui.Layout
local M = Ui.Motion

export type Handlers = {
	click: (item: Config.Item, frame: GuiObject) -> (),
	hover: (item: Config.Item, frame: GuiObject) -> (), -- the mouse went over a tile
	leave: (item: Config.Item) -> (), -- and left it
}

export type Grid = {
	place: (grid: Layout.Rect, scrollbar: Layout.Rect) -> (),
	show: (slotType: Config.SlotType, animate: boolean, delay: number?) -> (), -- its items, scrolled to the top
	refresh: () -> (), -- after the armory changed
	destroy: () -> (),
}

type Tile = { item: Config.Item, slot: Slot.Slot }

local Grid = {}

local function itemsOf(slotType: Config.SlotType): { Config.Item }
	local list = {}
	for _, item in Config.Items do
		if item.Type == slotType and not item.ComingSoon then
			table.insert(list, item)
		end
	end
	return list
end

local function lookOf(item: Config.Item): Slot.Look
	if Store.slotOf(item) then
		return "Equipped"
	end
	return if Store.owns(item) then "Owned" else "Dim"
end

function Grid.new(parent: Instance, handlers: Handlers): Grid
	-- The fade is a gradient over everything in the group.
	local group = Rough.new("CanvasGroup", {
		Name = "Grid",
		BackgroundTransparency = 1,
		ZIndex = Widgets.Z.Content,
	}, parent)
	local fade = math.clamp(L.GridFade, 0.01, 0.99)
	local gradient = Rough.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1 - fade, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, group)
	local scroller = Rough.new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0, -- its own bar instead
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		ZIndex = Widgets.Z.Content,
	}, group)

	-- The scroll bar: just a thin thumb, no track. It shows only while there
	-- are more rows than fit and the mouse is over the grid, fading in and out.
	local track = Rough.new("Frame", {
		Name = "ScrollTrack",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = Widgets.Z.Content,
	}, parent)
	local thumb = Rough.new("Frame", {
		Name = "ScrollThumb",
		BackgroundColor3 = C.ScrollThumb,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = Widgets.Z.Content,
	}, track)

	local tiles: { Tile } = {}
	local shown: Config.SlotType = "Perk"
	local area: Layout.Rect = { x = 0, y = 0, w = 1, h = 1 }
	local bar: Layout.Rect = { x = 0, y = 0, w = 1, h = 1 }
	local contents = 0 -- layout pixels
	local pointed = false -- the mouse is over the grid
	local barShown = false

	local function showBar(on: boolean)
		if on == barShown then
			return
		end
		barShown = on
		Motion.tween(thumb, L.ScrollbarFadeTime, Enum.EasingStyle.Sine, Enum.EasingDirection.Out, {
			BackgroundTransparency = if on then 0 else 1,
		})
	end

	-- The thumb follows the scroll; the fade is there while more is below.
	local function updateBar()
		local window = scroller.AbsoluteWindowSize.Y
		local total = scroller.AbsoluteCanvasSize.Y
		local more = total - window
		if more <= 1 or window <= 0 then
			showBar(false)
			gradient.Enabled = false
			return
		end
		local position = math.clamp(scroller.CanvasPosition.Y / more, 0, 1)
		local share = math.clamp(window / total, 0.1, 1)
		thumb.Size = UDim2.fromScale(1, share)
		thumb.Position = UDim2.fromScale(0, (1 - share) * position)
		gradient.Enabled = position < 0.99
		showBar(pointed)
	end
	local function point(over: boolean)
		pointed = over
		updateBar()
	end
	local connections = {
		scroller:GetPropertyChangedSignal("CanvasPosition"):Connect(updateBar),
		scroller:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(updateBar),
		scroller:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(updateBar),
		scroller.MouseEnter:Connect(function()
			point(true)
		end),
		scroller.MouseLeave:Connect(function()
			point(false)
		end),
	}

	local function layoutTiles()
		local grid = Layout.grid(Vector2.new(area.w, area.h), shown)
		-- As wide as its tiles need, with the scroll bar in its right padding.
		group.Position = UDim2.fromOffset(area.x, area.y)
		group.Size = UDim2.fromOffset(grid.width, area.h)
		local pad = L.GridPadding
		track.Position = UDim2.fromOffset(area.x + grid.width - pad + (pad - bar.w) / 2, bar.y)
		track.Size = UDim2.fromOffset(bar.w, bar.h)
		for i, tile in tiles do
			tile.slot.place(grid.rect(i))
		end
		contents = grid.height(#tiles)
		-- As a share of the frame, so the UIScale can't throw it off.
		local share = contents / math.max(area.h, 1)
		scroller.CanvasSize = UDim2.fromScale(0, if share > 1 then share else 0)
		updateBar()
	end

	local function refresh()
		for _, tile in tiles do
			tile.slot.set(tile.item, lookOf(tile.item))
		end
	end

	local function show(slotType: Config.SlotType, animate: boolean, delay: number?)
		for _, tile in tiles do
			tile.slot.destroy()
		end
		table.clear(tiles)
		shown = slotType
		local ring = Layout.isRing(slotType)
		local nameWidth = Layout.grid(Vector2.new(area.w, area.h), slotType).nameWidth
		for _, item in itemsOf(slotType) do
			local slot: Slot.Slot
			slot = Slot.new(scroller, {
				shape = if ring then "Ring" else "Box",
				caption = false,
				plusSize = L.SlotPlusTextSize,
				nameBelow = nameWidth,
			}, function()
				handlers.click(item, slot.frame)
			end)
			local frame = slot.frame
			frame.Name = item.Id
			frame.MouseEnter:Connect(function()
				handlers.hover(item, frame)
			end)
			frame.MouseLeave:Connect(function()
				handlers.leave(item)
			end)
			frame.SelectionGained:Connect(function()
				handlers.hover(item, frame)
			end)
			frame.SelectionLost:Connect(function()
				handlers.leave(item)
			end)
			table.insert(tiles, { item = item, slot = slot })
		end
		refresh()
		layoutTiles()
		scroller.CanvasPosition = Vector2.zero
		for i, tile in tiles do
			if animate then
				tile.slot.pop((delay or 0) + (i - 1) * M.TileStagger)
			end
		end
	end

	return {
		place = function(grid, scrollbar)
			area = grid
			bar = scrollbar
			layoutTiles()
		end,
		show = show,
		refresh = refresh,
		destroy = function()
			for _, connection in connections do
				connection:Disconnect()
			end
			group:Destroy()
			track:Destroy()
		end,
	}
end

return Grid
