--!strict
-- Where everything in the armory goes, worked out from the screen's size alone
-- (no instances), so it can be checked for any screen. Sizes are shares of the
-- space with limits in pixels (ArmoryUiConfig.Layout), so it fills the screen
-- without big gaps.
--   canvas()  the scale, the top bar and the body under it
--   body()    every slot, title, panel, drawer and the avatar's area in the body
--   slot()    the parts inside one slot

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("ArmoryConfig"))
local Ui = require(Shared:WaitForChild("ArmoryUiConfig"))

local L = Ui.Layout

export type Rect = { x: number, y: number, w: number, h: number }
export type Side = "Left" | "Right" | "Bottom"
export type Sides<T> = { Left: T, Right: T, Bottom: T }

export type Canvas = {
	scale: number, -- screen pixels per layout pixel
	size: Vector2, -- the whole screen, in layout pixels
	topBar: Rect,
	body: Rect,
}

export type Body = {
	titles: Sides<Rect>, -- WEAPONS, GEAR, CONSUMABLES
	slots: { [string]: Rect }, -- by slot id
	loadout: Rect, -- the LOADOUT panel
	stage: Rect, -- the avatar's area
	stageWith: Sides<Rect>, -- the avatar's area while that side's drawer is open
	drawers: Sides<Rect>,
	message: Rect,
}

export type SlotParts = {
	stacked: boolean, -- icon and name in a row, the description under them
	icon: Rect,
	label: Rect,
	name: Rect, -- the tape, with the name inside it
	description: Rect,
}

local Layout = {}

-- Which side of the screen each type of slot sits on; its drawer comes from there.
Layout.SIDES = {
	Weapon = "Left",
	Armour = "Right",
	Perk = "Right",
	Consumable = "Bottom",
} :: { [Config.SlotType]: Side }

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

-- `insetLeft` and `insetBottom` are where Roblox's own buttons end, in screen
-- pixels (GuiService.TopbarInset.Min.X and .Max.Y).
function Layout.canvas(screen: Vector2, insetLeft: number, insetBottom: number): Canvas
	local reference = L.ReferenceSize
	local s = math.min(screen.X / reference.X, screen.Y / reference.Y, L.MaxScale)
	local size = screen / s
	local edge = size * L.TopBarMargin
	local left = edge.X
	if insetLeft > 0 then
		left = math.max(left, insetLeft / s + L.TopBarClearance)
	end
	local margin = size * L.Margin
	local top = math.max(edge.Y + L.TopBarHeight, insetBottom / s) + L.TopBarGap
	return {
		scale = s,
		size = size,
		topBar = rect(left, edge.Y, size.X - left - edge.X, L.TopBarHeight),
		body = rect(margin.X, top, size.X - margin.X * 2, size.Y - top - margin.Y),
	}
end

-- Inside a body of `size` layout pixels; rects are relative to its top left.
function Layout.body(size: Vector2): Body
	local W, H = size.X, size.Y
	local gap, title, middleGap = L.SlotGap, L.SectionTitleHeight, L.MiddleGap
	local column = math.min(math.clamp(W * L.ColumnShare, L.ColumnMin, L.ColumnMax), W * 0.3)
	local right = W - column

	local counts: { [Side]: number } = { Left = 0, Right = 0, Bottom = 0 }
	for _, slot in Config.Slots do
		local side = Layout.SIDES[slot.Type]
		counts[side] += 1
	end

	-- Right: the gear slots, then the LOADOUT panel in the rest of the column.
	local gearCount = counts.Right
	local gear = math.clamp(H * L.GearSlotShare, L.GearSlotMin, L.GearSlotMax)
	if gearCount > 0 then
		gear = math.max(math.min(gear, (H - title - gearCount * gap - L.LoadoutMin) / gearCount), 1)
	end
	local loadoutTop = title + gearCount * (gear + gap)

	-- Middle: the consumables along the bottom, the avatar above them.
	local middleX = column + middleGap
	local middleW = W - middleX * 2
	local bottomH = math.clamp(H * L.ConsumableShare, L.ConsumableMin, L.ConsumableMax)
	local bottomY = H - bottomH
	local bottomW = (middleW - (counts.Bottom - 1) * gap) / math.max(counts.Bottom, 1)
	local stageH = bottomY - title - L.StageGap

	-- Left: the weapon slots over the whole column.
	local leftH = (H - title - (counts.Left - 1) * gap) / math.max(counts.Left, 1)

	local slots: { [string]: Rect } = {}
	local seen: { [Side]: number } = { Left = 0, Right = 0, Bottom = 0 }
	for _, slot in Config.Slots do
		local side = Layout.SIDES[slot.Type]
		seen[side] += 1
		local i = seen[side] - 1
		if side == "Left" then
			slots[slot.Id] = rect(0, title + i * (leftH + gap), column, leftH)
		elseif side == "Right" then
			slots[slot.Id] = rect(right, title + i * (gear + gap), column, gear)
		else
			slots[slot.Id] = rect(middleX + i * (bottomW + gap), bottomY, bottomW, bottomH)
		end
	end

	local drawerW = math.max(column, W * L.DrawerSideShare)
	local drawerH = H * L.DrawerBottomShare
	return {
		titles = {
			Left = rect(0, 0, column, title),
			Right = rect(right, 0, column, title),
			Bottom = rect(middleX, bottomY - title, middleW, title),
		},
		slots = slots,
		loadout = rect(right, loadoutTop, column, H - loadoutTop),
		stage = rect(middleX, 0, middleW, stageH),
		stageWith = {
			Left = rect(drawerW + middleGap, 0, right - middleGap - drawerW - middleGap, stageH),
			Right = rect(middleX, 0, W - drawerW - middleGap - middleX, stageH),
			Bottom = rect(middleX, 0, middleW, H - drawerH - L.StageGap),
		},
		drawers = {
			Left = rect(0, 0, drawerW, H),
			Right = rect(W - drawerW, 0, drawerW, H),
			Bottom = rect(middleX, H - drawerH, middleW, drawerH),
		},
		message = rect(middleX, 0, middleW, 30),
	}
end

-- The parts of a slot `w` x `h`, relative to its top left.
function Layout.slot(w: number, h: number): SlotParts
	local pad = L.SlotPadding
	local innerW, innerH = w - pad * 2, h - pad * 2
	local labelH = L.SlotLabelHeight
	if w / h >= L.StackBelowRatio then
		-- The icon down the left; label, name and description beside it.
		local icon = math.max(math.min(innerH, w * L.IconShare), 0)
		local x = pad + icon + pad
		local textW = w - x - pad
		local nameY = pad + labelH + 2
		local nameH = math.max(math.min(L.NameHeight, innerH - labelH - 2 - L.DescriptionTextSize - 4), 12)
		local descriptionY = nameY + nameH + 4
		return {
			stacked = false,
			icon = rect(pad, pad + (innerH - icon) / 2, icon, icon),
			label = rect(x, pad, textW, labelH),
			name = rect(x, nameY, textW, nameH),
			description = rect(x, descriptionY, textW, h - pad - descriptionY),
		}
	end
	-- Label on top; the icon and name in a row; the description under them.
	local rowY = pad + labelH + 4
	local icon = math.max(math.min(innerH * L.StackedIconShare, innerW * L.IconShare), 0)
	local nameH = math.min(L.NameHeightStacked, icon)
	local descriptionY = rowY + icon + 6
	return {
		stacked = true,
		icon = rect(pad, rowY, icon, icon),
		label = rect(pad, pad, innerW, labelH),
		name = rect(pad + icon + pad, rowY + (icon - nameH) / 2, innerW - icon - pad, nameH),
		description = rect(pad, descriptionY, innerW, h - pad - descriptionY),
	}
end

-- A rect as a Position (its top left) and a Size.
function Layout.udim(r: Rect): (UDim2, UDim2)
	return UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
end

return Layout
