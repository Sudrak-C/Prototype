--!strict
-- One card: a square picture with a name plate below it, and a slot-machine
-- reel running through both. The reel scrolls through a list of entries and lands on the one it's told to.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("RollConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Corruption = require(script.Parent.Corruption)
local Faces = require(script.Parent.Faces)
local Session = require(script.Parent.Session)
local Sounds = require(script.Parent.Sounds)

local C = UiConfig.Colors
local Layout = Config.Layout
local Plate = Config.Plate
local Reel = Config.Reel
local Landing = Config.Landing

-- What one stop of the reel shows.
export type Entry = {
	name: string,
	face: Faces.Face,
	entity: string?,
	silhouette: boolean, -- black face, corrupted names
}

-- One full card face: picture and name plate, always moved and shown together.
type Slot = {
	entry: Entry?,
	show: (entry: Entry) -> (),
	-- 0 = in view, 1 = one card further down.
	move: (offset: number) -> (),
	hide: () -> (),
	-- From silhouette to the real thing; the names settle in.
	reveal: () -> (),
}

export type Card = {
	frame: Frame,
	-- Scrolls through entries[1 .. count] and stops on entries[count + 1].
	-- There must be one more after that, for the overshoot. Doesn't wait.
	roll: (entries: { Entry }, count: number, seconds: number) -> (),
	-- Shows the landed entry without its silhouette.
	reveal: () -> (),
	flash: (hold: number) -> (),
}

local Card = {}

local SQUARE = Vector2.new(Layout.SquareSize, Layout.SquareSize)
local PLATE = Vector2.new(Layout.SquareSize, Layout.PlateHeight)
local CARD_SIZE = SQUARE + Vector2.new(0, Layout.PlateGap + Layout.PlateHeight)

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local random = Random.new()

-- Shrinks long names instead of cutting them off.
local function fitText(label: TextLabel, size: number)
	label.TextScaled = true
	Rough.new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 8 }, label)
end

local function makeSlot(session: Session.Session, square: Frame, caption: Frame): Slot
	local picture = Rough.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Config.FaceBack,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Visible = false,
	}, square)

	if UiConfig.GrungeTextureId ~= "" then
		-- A large random crop. Not rotated, because rotated images aren't clipped.
		local side = Layout.SquareSize * UiConfig.Grunge.Scale
		Rough.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(random:NextNumber(0.2, 0.8), random:NextNumber(0.2, 0.8)),
			Size = UDim2.fromOffset(side, side),
			BackgroundTransparency = 1,
			Image = UiConfig.GrungeTextureId,
			ImageColor3 = UiConfig.Grunge.Color,
			ImageTransparency = 1 - UiConfig.Grunge.Opacity,
			ZIndex = 1,
		}, picture)
	end
	local face = Rough.new("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 2,
	}, picture)

	local plate = Rough.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Plate.Color,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Visible = false,
	}, caption)
	local icon = Rough.new("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, Plate.Padding, 0.5, 0),
		Size = UDim2.fromOffset(Plate.IconSize, Plate.IconSize),
		BackgroundColor3 = C.PanelLight,
		BorderSizePixel = 0,
	}, plate)
	local name = Rough.text(plate, "", Plate.NameTextSize)
	fitText(name, Plate.NameTextSize)
	local entity = Rough.text(plate, "", Plate.EntityTextSize, C.Health)
	fitText(entity, Plate.EntityTextSize)
	entity.TextXAlignment = Enum.TextXAlignment.Left

	local left = Plate.Padding * 2 + Plate.IconSize
	entity.Size = UDim2.new(1, -left - Plate.Padding, 0.36, 0)

	local corruptName = Corruption.new(session, name)
	local corruptEntity = Corruption.new(session, entity)

	-- Everything but the texts.
	local function arrange(entry: Entry)
		local hidden = entry.silhouette
		picture.BackgroundColor3 = if hidden then Config.SilhouetteBack else Config.FaceBack
		face.Image = entry.face.image
		face.ImageColor3 = if hidden then BLACK else entry.face.color

		-- With an entity: its icon on the left, both names next to it.
		-- Without: just the name, centred. Hidden looks like the first.
		local withEntity = hidden or entry.entity ~= nil
		icon.Visible = withEntity
		entity.Visible = withEntity
		local known = if entry.entity and not hidden then Config.Entities[entry.entity] else nil
		icon.Image = if known then known.Icon else ""
		entity.Position = UDim2.new(0, left, 0.54, 0)
		if withEntity then
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.Position = UDim2.new(0, left, 0.06, 0)
			name.Size = UDim2.new(1, -left - Plate.Padding, 0.5, 0)
		else
			name.TextXAlignment = Enum.TextXAlignment.Center
			name.Position = UDim2.new(0, Plate.Padding, 0.16, 0)
			name.Size = UDim2.new(1, -Plate.Padding * 2, 0.68, 0)
		end
	end

	local slot = { entry = nil } :: Slot

	function slot.show(entry)
		slot.entry = entry
		arrange(entry)
		if entry.silhouette then
			corruptName.start()
			corruptEntity.start()
		else
			name.Text = entry.name
			entity.Text = entry.entity or ""
		end
		picture.Visible = true
		plate.Visible = true
	end

	function slot.move(offset)
		picture.Position = UDim2.fromScale(0, offset)
		plate.Position = UDim2.fromScale(0, offset)
	end

	function slot.hide()
		picture.Visible = false
		plate.Visible = false
		corruptName.stop()
		corruptEntity.stop()
	end

	function slot.reveal()
		local entry = slot.entry
		if entry and entry.silhouette then
			entry.silhouette = false
			arrange(entry)
			corruptName.settle(entry.name)
			corruptEntity.settle(entry.entity or "")
		end
	end

	return slot
end

-- A bordered panel with a window that cuts off what's inside it.
local function makeWindow(parent: Instance, size: Vector2, y: number): (Frame, Rough.Panel)
	local frame, panel = Rough.panel(parent, size, { grunge = true, outline = C.OutlineDim })
	frame.Position = UDim2.fromOffset(0, y)
	local inset = Layout.ImageInset
	local window = Rough.holder(frame, UDim2.new(1, -inset * 2, 1, -inset * 2), UDim2.fromOffset(inset, inset))
	window.ClipsDescendants = true
	window.ZIndex = Rough.Z.Content
	return window, panel
end

-- `accent` is the outline's colour once it has landed (or been revealed).
function Card.new(
	session: Session.Session,
	sounds: Sounds.Sounds,
	parent: Instance,
	position: UDim2,
	accent: Color3
): Card
	local frame = Rough.holder(parent, UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y), position, Vector2.new(0.5, 0.5))
	local scale = Rough.new("UIScale", {}, frame)
	local square, squarePanel = makeWindow(frame, SQUARE, 0)
	local caption, captionPanel = makeWindow(frame, PLATE, Layout.SquareSize + Layout.PlateGap)
	local function setOutline(color: Color3, thickness: number)
		Rough.setOutline(squarePanel, color, thickness)
		Rough.setOutline(captionPanel, color, thickness)
	end

	local slots: { Slot } = { makeSlot(session, square, caption), makeSlot(session, square, caption) }
	local landed: Slot? = nil
	local card = { frame = frame } :: Card

	local function pop(amount: number)
		session.animate(Landing.PopTime, function(t)
			-- Up in the first quarter, then settles.
			local size = if t < 0.25 then t / 0.25 else 1 - TweenService:GetValue(
				(t - 0.25) / 0.75,
				Enum.EasingStyle.Quad,
				Enum.EasingDirection.Out
			)
			scale.Scale = 1 + amount * size
		end)
	end

	function card.flash(hold)
		setOutline(WHITE, Landing.FlashThickness)
		session.animate(hold + Landing.FlashFade, function(t)
			local fade = math.clamp((t * (hold + Landing.FlashFade) - hold) / Landing.FlashFade, 0, 1)
			setOutline(WHITE:Lerp(accent, fade), 1 + (Landing.FlashThickness - 1) * (1 - fade))
		end)
	end

	function card.roll(entries, count, seconds)
		local lastStop = 0

		-- `position` counts stops: 2.5 is halfway from the 3rd to the 4th entry.
		local function show(position: number)
			local first = math.floor(position)
			for offset = 0, 1 do
				local index = first + offset
				local slot = slots[index % 2 + 1]
				local entry = entries[index + 1]
				if slot.entry ~= entry then
					slot.show(entry)
				end
				slot.move(index - position)
			end

			local stop = math.floor(position + 0.5)
			if stop ~= lastStop then
				lastStop = stop
				sounds.play("Tick")
			end
		end

		local function land()
			landed = slots[count % 2 + 1]
			for _, slot in slots do
				if slot ~= landed then
					slot.hide()
				end
			end
			sounds.play("Thunk")
			pop(Landing.Pop)
			card.flash(Landing.FlashHold)
		end

		session.animate(seconds, function(t)
			show(TweenService:GetValue(t, Reel.EasingStyle, Reel.EasingDirection) * (count + Reel.Overshoot))
			if t >= 1 then
				session.animate(Reel.SettleTime, function(back)
					local eased = TweenService:GetValue(back, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
					show(count + Reel.Overshoot * (1 - eased))
					if back >= 1 then
						land()
					end
				end)
			end
		end)
	end

	function card.reveal()
		if landed then
			landed.reveal()
			pop(Landing.RevealPop)
		end
	end

	return card
end

Card.Size = CARD_SIZE

return Card
