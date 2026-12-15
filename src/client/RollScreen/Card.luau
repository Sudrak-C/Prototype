--!strict
-- One card: a HUD panel with a slot-machine reel inside. The reel scrolls
-- through a list of entries and lands on the one it's told to.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("RollConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Faces = require(script.Parent.Faces)
local Session = require(script.Parent.Session)
local Sounds = require(script.Parent.Sounds)

local C = UiConfig.Colors
local Layout = Config.Layout
local Reel = Config.Reel
local Landing = Config.Landing

-- What one stop of the reel shows.
export type Entry = {
	name: string,
	face: Faces.Face,
	entity: string?,
	silhouette: boolean, -- black face, everything else hidden
}

type Cell = { frame: Frame, show: (entry: Entry) -> (), move: (y: number) -> () }
-- The cell and the faint copy trailing behind it.
type Slot = { entry: Entry?, cell: Cell, ghost: Cell }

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

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local function makeCell(parent: Instance, hasEntity: boolean, transparency: number): Cell
	local frame = Rough.holder(parent, UDim2.fromScale(1, 1))
	frame.Visible = false

	local side = if hasEntity then Layout.FaceSize else Layout.FaceSizeAlone
	local textHeight = Layout.NameTextSize + 4
	local entityHeight = if hasEntity then Layout.IconSize + 4 else 0
	-- Centred: the face, then the name, then the entity.
	local top = (Layout.Card.Y - side - 6 - textHeight - entityHeight) / 2

	local back = Rough.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, top),
		Size = UDim2.fromOffset(side, side),
		BackgroundColor3 = C.PanelLight,
		BackgroundTransparency = transparency,
		BorderSizePixel = 0,
	}, frame)
	local face = Rough.new("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ImageTransparency = transparency,
	}, back)

	local name = Rough.text(frame, "", Layout.NameTextSize)
	name.Position = UDim2.fromOffset(6, top + side + 6)
	name.Size = UDim2.new(1, -12, 0, textHeight)
	name.TextTransparency = transparency
	name.TextTruncate = Enum.TextTruncate.AtEnd

	local row = Rough.holder(
		frame,
		UDim2.new(1, -12, 0, Layout.IconSize),
		UDim2.fromOffset(6, top + side + 6 + textHeight + 2)
	)
	Rough.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, row)
	local icon = Rough.new("ImageLabel", {
		Size = UDim2.fromOffset(Layout.IconSize, Layout.IconSize),
		BackgroundColor3 = C.PanelLight,
		BackgroundTransparency = transparency,
		BorderSizePixel = 0,
		ImageTransparency = transparency,
		LayoutOrder = 1,
	}, row)
	local entity = Rough.text(row, "", Layout.EntityTextSize, C.Health)
	entity.AutomaticSize = Enum.AutomaticSize.X
	entity.Size = UDim2.fromScale(0, 1)
	entity.TextTransparency = transparency
	entity.LayoutOrder = 2

	return {
		frame = frame,
		show = function(entry)
			local hidden = entry.silhouette
			back.BackgroundColor3 = if hidden then Config.SilhouetteBack else C.PanelLight
			face.Image = entry.face.image
			face.ImageColor3 = if hidden then BLACK else entry.face.color
			name.Text = if hidden then Config.Labels.Hidden else entry.name
			row.Visible = entry.entity ~= nil and not hidden
			entity.Text = entry.entity or ""
			local known = entry.entity and Config.Entities[entry.entity]
			icon.Image = if known then known.Icon else ""
		end,
		move = function(y)
			frame.Position = UDim2.fromScale(0, y)
		end,
	}
end

-- `accent` is the outline's colour once it has landed (or been revealed).
function Card.new(
	session: Session.Session,
	sounds: Sounds.Sounds,
	parent: Instance,
	position: UDim2,
	hasEntity: boolean,
	accent: Color3
): Card
	local frame, panel = Rough.panel(parent, Layout.Card, { grunge = true, outline = C.OutlineDim })
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = position
	local scale = Rough.new("UIScale", {}, frame)

	local window = Rough.holder(frame, UDim2.fromScale(1, 1))
	window.ClipsDescendants = true
	window.ZIndex = Rough.Z.Content

	local slots: { Slot } = {}
	for i = 1, 2 do
		slots[i] = {
			entry = nil,
			ghost = makeCell(window, hasEntity, 1 - Reel.BlurOpacity),
			cell = makeCell(window, hasEntity, 0),
		}
	end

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
		Rough.setOutline(panel, WHITE, Landing.FlashThickness)
		session.animate(hold + Landing.FlashFade, function(t)
			local fade = math.clamp((t * (hold + Landing.FlashFade) - hold) / Landing.FlashFade, 0, 1)
			Rough.setOutline(panel, WHITE:Lerp(accent, fade), 1 + (Landing.FlashThickness - 1) * (1 - fade))
		end)
	end

	function card.roll(entries, count, seconds)
		local lastStop = 0
		local lastPosition, lastTime = 0, os.clock()

		-- `position` counts stops: 2.5 is halfway from the 3rd to the 4th entry.
		local function show(position: number)
			local now = os.clock()
			local speed = math.abs(position - lastPosition) / math.max(now - lastTime, 1 / 240)
			lastPosition, lastTime = position, now
			local trail = math.min(speed * Reel.BlurTime, Reel.BlurMax)

			local first = math.floor(position)
			for offset = 0, 1 do
				local index = first + offset
				local slot = slots[index % 2 + 1]
				local entry = entries[index + 1]
				if slot.entry ~= entry then
					slot.entry = entry
					slot.cell.show(entry)
					slot.ghost.show(entry)
					slot.cell.frame.Visible = true
				end
				local y = index - position
				slot.cell.move(y)
				slot.ghost.move(y + trail)
				slot.ghost.frame.Visible = trail > 0.03 and Reel.BlurOpacity > 0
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
				slot.ghost.frame.Visible = false
				slot.cell.frame.Visible = slot == landed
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
		local slot = landed
		if not (slot and slot.entry) then
			return
		end
		slot.entry.silhouette = false
		slot.cell.show(slot.entry)
		pop(Landing.RevealPop)
	end

	return card
end

return Card
