--!strict
-- Where everything in the armory goes, worked out from the screen's size alone
-- (no instances), so it can be checked for any screen. Pixels are layout pixels
-- (ArmoryUiConfig.Layout, on a 1280x720 screen); the sides are shares of the
-- width with limits.
--   canvas()  the scale, the top bar and the body under it
--   body()    every slot, heading, line, the grid and the avatar's area
--   grid()    the tiles inside the grid

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ArmoryConfig"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))

local L = Ui.Layout

export type Rect = { x: number, y: number, w: number, h: number }

export type Canvas = {
	scale: number, -- screen pixels per layout pixel
	size: Vector2, -- the whole screen, in layout pixels
	topBar: Rect,
	body: Rect,
}

export type Body = {
	headings: { [string]: Rect }, -- by slot type: ARMOUR, PERKS, ITEMS, WEAPONS
	slots: { [string]: Rect }, -- by slot id
	dividers: { Rect },
	gridTitle: Rect,
	grid: Rect, -- what's visible of the grid
	scrollbar: Rect,
	stage: Rect, -- the avatar's area
	back: Rect, -- < RETURN
	message: Rect,
}

export type Grid = {
	columns: number,
	tile: Vector2,
	width: number, -- the grid's width for them, padding included
	nameWidth: number, -- the name under a tile, as a share of the tile's width
	-- Where tile `index` (from 1) goes, and how tall `count` tiles are together.
	rect: (index: number) -> Rect,
	height: (count: number) -> number,
}

local Layout = {}

-- Perks are rings; everything else is a box.
function Layout.isRing(slotType: Config.SlotType): boolean
	return slotType == "Perk"
end

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

-- `insetLeft` and `insetBottom` are where Roblox's own buttons end, in screen
-- pixels (GuiService.TopbarInset.Min.X and .Max.Y).
function Layout.canvas(screen: Vector2, insetLeft: number, insetBottom: number): Canvas
	local reference = L.ReferenceSize
	local s = math.min(screen.X / reference.X, screen.Y / reference.Y, L.MaxScale)
	local size = screen / s
	local margin = Vector2.new(size.X * L.MarginX, size.Y * L.MarginY)
	local edge = size * L.TopBarMargin
	local left = margin.X
	if insetLeft > 0 then
		left = math.max(left, insetLeft / s + L.TopBarClearance)
	end
	local top = math.max(edge.Y + L.TopBarHeight, insetBottom / s) + L.TopBarGap
	return {
		scale = s,
		size = size,
		topBar = rect(left, edge.Y, size.X - left - margin.X, L.TopBarHeight),
		body = rect(margin.X, top, size.X - margin.X * 2, size.Y - top - margin.Y),
	}
end

local function slotsOf(slotType: Config.SlotType): { Config.Slot }
	local list = {}
	for _, slot in Config.Slots do
		if slot.Type == slotType then
			table.insert(list, slot)
		end
	end
	return list
end

-- Inside a body of `size` layout pixels; rects are relative to its top left.
function Layout.body(size: Vector2): Body
	local W, H = size.X, size.Y
	local leftW = math.min(math.clamp(W * L.LeftShare, L.LeftMin, L.LeftMax), W * 0.5)
	local weaponW = math.min(math.clamp(W * L.WeaponShare, L.WeaponMin, L.WeaponMax), W * 0.25)
	local headH, headGap, section = L.HeadingHeight, L.HeadingGap, L.SectionGap
	local headings: { [string]: Rect } = {}
	local slots: { [string]: Rect } = {}

	-- Top row: the armour box(es), then the perk rings, each under a heading.
	local rowTop = headH + headGap
	local armourW = L.ArmourHeight * L.ArmourAspect
	local rowH = math.max(L.ArmourHeight, L.RingSize)
	local x = 0
	local armour = slotsOf("Armour")
	if #armour > 0 then
		headings.Armour = rect(0, 0, #armour * (armourW + L.RingGap) - L.RingGap + L.TopRowGap, headH)
		for _, slot in armour do
			slots[slot.Id] = rect(x, rowTop + (rowH - L.ArmourHeight) / 2, armourW, L.ArmourHeight)
			x += armourW + L.RingGap
		end
		x += L.TopRowGap - L.RingGap
	end
	headings.Perk = rect(x, 0, math.max(leftW - x, 1), headH)
	for _, slot in slotsOf("Perk") do
		slots[slot.Id] = rect(x, rowTop + (rowH - L.RingSize) / 2, L.RingSize, L.RingSize)
		x += L.RingSize + L.RingGap
	end
	local y = rowTop + rowH

	-- A line, then the grid's title.
	local dividers = {}
	y += section
	table.insert(dividers, rect(0, y, leftW, 1))
	y += 1 + section
	local gridTitle = rect(0, y, leftW, L.GridTitleHeight)

	-- < RETURN on its own line at the bottom-left; the ITEMS block (a line,
	-- its heading, the slots) is as low as it can go above it.
	local back = rect(0, H - L.ReturnBottom - L.ReturnHeight, L.ReturnWidth, L.ReturnHeight)
	local items = slotsOf("Consumable")
	local count = math.max(#items, 1)
	local itemW = math.max(math.min(L.ItemMax, (leftW - (count - 1) * L.ItemGap) / count), 1)
	local itemH = itemW * L.ItemAspect
	local itemsBlock = 1 + L.ItemsSectionGap + headH + L.ItemsHeadingGap + itemH
	local lowestLine = back.y - L.ReturnGap - itemsBlock

	-- The grid: tiles of a fixed size (as big as GridTileSize, smaller only if
	-- GridRows rows don't fit), packed from the left with small gaps; two rows
	-- tall. The grid reaches GridPadding past them all round so nothing of them
	-- is cut off; its width is set to what its tiles need (Layout.grid).
	local pad = L.GridPadding
	local tilesTop = gridTitle.y + gridTitle.h + L.GridTitleGap
	local room = Vector2.new(leftW, math.max(lowestLine - L.GridBottomGap - tilesTop, 1))
	local tile = Layout.tileSize(room)
	local rows = math.max(L.GridRows, 1)
	local tilesH = rows * (tile + L.GridNameHeight) + (rows - 1) * L.GridRowGap
	local grid = rect(-pad, tilesTop - pad, leftW + pad * 2, tilesH + pad * 2)
	local scrollbar = rect(leftW + (pad - L.ScrollbarWidth) / 2, tilesTop, L.ScrollbarWidth, tilesH)

	-- Right under the grid: a line, ITEMS and its slots.
	local lowerLine = tilesTop + tilesH + L.GridBottomGap
	table.insert(dividers, rect(0, lowerLine, leftW, 1))
	headings.Consumable = rect(0, lowerLine + 1 + L.ItemsSectionGap, leftW, headH)
	local itemsTop = headings.Consumable.y + headH + L.ItemsHeadingGap
	for i, slot in items do
		slots[slot.Id] = rect((i - 1) * (itemW + L.ItemGap), itemsTop, itemW, itemH)
	end

	-- WEAPONS down the right.
	local weaponX = W - weaponW
	headings.Weapon = rect(weaponX, 0, weaponW, headH)
	local weapons = slotsOf("Weapon")
	local wCount = math.max(#weapons, 1)
	local top = headH + headGap
	local weaponH = math.min(weaponW * L.WeaponAspect, (H - top - (wCount - 1) * L.WeaponGap) / wCount)
	for i, slot in weapons do
		slots[slot.Id] = rect(weaponX, top + (i - 1) * (weaponH + L.WeaponGap), weaponW, weaponH)
	end

	-- The avatar between them, the whole height.
	local stageX = leftW + L.StageGap
	local stage = rect(stageX, 0, math.max(weaponX - L.StageGap - stageX, 1), H)
	local message = rect(stage.x, H - L.MessageHeight, stage.w, L.MessageHeight)

	return {
		headings = headings,
		slots = slots,
		dividers = dividers,
		gridTitle = gridTitle,
		grid = grid,
		scrollbar = scrollbar,
		stage = stage,
		back = back,
		message = message,
	}
end

-- The side of a square tile, the same for any number of columns up to
-- GridMaxColumns: at most GridTileSize, smaller only when that many columns
-- don't fit `room` across or GridRows rows don't fit it down.
function Layout.tileSize(room: Vector2): number
	local most = math.max(L.GridMaxColumns, L.GridColumns, 1)
	local rows = math.max(L.GridRows, 1)
	local byWidth = (room.X - (most - 1) * L.GridGap) / most
	local byHeight = (room.Y - (rows - 1) * L.GridRowGap) / rows - L.GridNameHeight
	return math.max(math.min(L.GridTileSize, byWidth, byHeight), 1)
end

-- The tiles of a grid of `size` (tiles plus GridPadding all round) for items
-- of `slotType`: GridColumns across, packed from the left GridGap apart, each
-- with its name under it. Armour tiles are tall (and smaller, to keep GridRows
-- rows), weapons' are wide; perk rings are GridRingScale of a tile. `width` is what they
-- need.
function Layout.grid(size: Vector2, slotType: Config.SlotType): Grid
	local columns = math.max(L.GridColumns, 1)
	local rows = math.max(L.GridRows, 1)
	local pad, name, gap, rowGap = L.GridPadding, L.GridNameHeight, L.GridGap, L.GridRowGap
	local aspect = if slotType == "Armour" then L.TallAspect elseif slotType == "Weapon" then L.WeaponTileAspect else 1
	local square = Layout.tileSize(Vector2.new(size.X - pad * 2, size.Y - pad * 2))
	local byHeight = ((size.Y - pad * 2 - (rows - 1) * rowGap) / rows - name) / aspect
	local w = math.max(math.min(square, byHeight), 1)
	local scale = if slotType == "Perk" then L.GridRingScale else 1
	local shownW, shownH = w * scale, w * aspect * scale
	local pitchX = shownW + gap
	local pitchY = shownH + name + rowGap
	return {
		columns = columns,
		tile = Vector2.new(shownW, shownH),
		width = columns * shownW + (columns - 1) * gap + pad * 2,
		-- The name may use its tile's width and the gap.
		nameWidth = pitchX / shownW,
		rect = function(index)
			local column = (index - 1) % columns
			local row = (index - 1) // columns
			return rect(pad + column * pitchX, pad + row * pitchY, shownW, shownH)
		end,
		height = function(count)
			return math.ceil(count / columns) * pitchY - rowGap + pad * 2
		end,
	}
end


function Layout.udim(r: Rect): (UDim2, UDim2)
	return UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
end

return Layout
