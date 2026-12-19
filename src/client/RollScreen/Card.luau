--!strict
-- One card: a square with a sketched border, filled by a picture on smoke, with
-- a name plate across the bottom, and a slot-machine reel running through both.
-- The reel scrolls through a list of entries and lands on the one it is told to.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("RollConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Widgets = require(script.Parent.Parent.Shop.Widgets)
local Corruption = require(script.Parent.Corruption)
local Faces = require(script.Parent.Faces)
local Session = require(script.Parent.Session)
local Sounds = require(script.Parent.Sounds)

local C = UiConfig.Colors
local Layout = Config.Layout
local Plate = Config.Plate
local Reel = Config.Reel
local Landing = Config.Landing
local Look = Config.Card

-- What one stop of the reel shows.
export type Entry = {
	name: string,
	face: Faces.Face,
	entity: string?,
	silhouette: boolean, -- black face, corrupted names
}

-- What the reel moves: a picture and its names. They move in step, but the
-- names only inside the plate, so they never cross a face.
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
	-- `pop` is how much it grows on landing (default: Landing.Pop).
	roll: (entries: { Entry }, count: number, seconds: number, pop: number?) -> (),
	-- Shows the landed entry without its silhouette.
	reveal: () -> (),
	flash: (hold: number) -> (),
}

local Card = {}

local CARD_SIZE = Vector2.new(Layout.SquareSize, Layout.SquareSize)

local WHITE = Color3.new(1, 1, 1)
local LINE_DIM = 0.75 -- transparency of the accent line before it has landed
local BLACK = Color3.new(0, 0, 0)

local random = Random.new()

-- Shrinks long names instead of cutting them off.
local function fitText(label: TextLabel, size: number)
	label.TextScaled = true
	Rough.new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 8 }, label)
end

local function makeSlot(session: Session.Session, window: Frame, plate: Frame, accent: Color3): Slot
	local picture = Rough.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Config.FaceBack,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Visible = false,
	}, window)

	if UiConfig.GrungeTextureId ~= "" then
		-- A large random crop. Not rotated, because rotated images aren't clipped.
		local side = Layout.SquareSize * Look.SmokeScale
		Rough.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(random:NextNumber(0.35, 0.65), random:NextNumber(0.35, 0.65)),
			Size = UDim2.fromOffset(side, side),
			BackgroundTransparency = 1,
			Image = UiConfig.GrungeTextureId,
			ImageColor3 = Look.SmokeColor,
			ImageTransparency = 1 - Look.SmokeOpacity,
			ZIndex = 1,
		}, picture)
	end
	-- Moved up by the offset, and enlarged if that would uncover an edge (the
	-- plate hides the bottom one).
	local up = Layout.FaceVerticalOffset
	local size = math.max(1, 1 - 2 * up, 1 + 2 * (up - Layout.PlateHeight))
	local face = Rough.new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5 - up),
		Size = UDim2.fromScale(size, size),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 2,
	}, picture)

	local names = Rough.holder(plate, UDim2.fromScale(1, 1))
	names.Visible = false
	local icon = Rough.new("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, Plate.Padding, 0.5, 0),
		Size = UDim2.fromOffset(Plate.IconSize, Plate.IconSize),
		BackgroundColor3 = C.PanelLight,
		BorderSizePixel = 0,
	}, names)
	local name = Rough.text(names, "", Plate.NameTextSize)
	fitText(name, Plate.NameTextSize)
	local entity = Rough.text(names, "", Plate.EntityTextSize, accent)
	fitText(entity, Plate.EntityTextSize)
	entity.TextXAlignment = Enum.TextXAlignment.Left

	local left = Plate.Padding * 2 + Plate.IconSize
	entity.Size = UDim2.new(1, -left - Plate.Padding, 0.42, 0)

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
			name.Position = UDim2.new(0, left, 0.04, 0)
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
		names.Visible = true
	end

	function slot.move(offset)
		picture.Position = UDim2.fromScale(0, offset)
		names.Position = UDim2.fromScale(0, offset)
	end

	function slot.hide()
		picture.Visible = false
		names.Visible = false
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

-- `accent` colours the entity's name and the thin line over the plate. `border` is
-- one of ShopUiConfig.Textures.
function Card.new(
	session: Session.Session,
	sounds: Sounds.Sounds,
	parent: Instance,
	position: UDim2,
	accent: Color3,
	border: string
): Card
	local frame = Rough.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y),
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
	}, parent)
	local edge = Widgets.texture(frame, border, Look.BorderDim, Rough.Z.Outline)
	local thickness = edge.SliceScale
	local scale = Rough.new("UIScale", {}, frame)

	-- Cuts off everything outside the border; the plate does the same inside it.
	local inset = Layout.ImageInset
	local window = Rough.holder(frame, UDim2.new(1, -inset * 2, 1, -inset * 2), UDim2.fromOffset(inset, inset))
	window.ClipsDescendants = true
	window.ZIndex = Rough.Z.Content
	local plate = Rough.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, Layout.PlateHeight),
		BackgroundColor3 = Plate.Color,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 2, -- over the pictures
	}, window)

	local line = Rough.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1 - Layout.PlateHeight),
		Size = UDim2.new(1, 0, 0, Look.LineHeight),
		BackgroundColor3 = accent,
		BackgroundTransparency = LINE_DIM,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, window)

	local slots: { Slot } = {
		makeSlot(session, window, plate, accent),
		makeSlot(session, window, plate, accent),
	}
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
		session.animate(hold + Landing.FlashFade, function(t)
			local fade = math.clamp((t * (hold + Landing.FlashFade) - hold) / Landing.FlashFade, 0, 1)
			edge.ImageColor3 = WHITE:Lerp(Look.Border, fade)
			edge.SliceScale = thickness * (1 + (Landing.FlashThickness - 1) * (1 - fade))
			line.BackgroundTransparency = 0
		end)
	end

	function card.roll(entries, count, seconds, popSize)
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
			pop(popSize or Landing.Pop)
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
