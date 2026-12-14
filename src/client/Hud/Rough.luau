--!strict
-- Building blocks for the gritty HUD look, made only from flat Frames:
-- jagged-edged panels, hand-drawn-looking outlines and lines, bars and text.
-- Shapes come from a seeded Random so each element looks the same every time.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiConfig"))

local C = UiConfig.Colors

local Rough = {}

function Rough.new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className) :: any
	for key, value in props do
		inst[key] = value
	end
	inst.Parent = parent
	return inst
end

-- Transparent container.
function Rough.holder(parent: Instance, size: UDim2, position: UDim2?, anchor: Vector2?): Frame
	return Rough.new("Frame", {
		BackgroundTransparency = 1,
		Size = size,
		Position = position or UDim2.new(),
		AnchorPoint = anchor or Vector2.zero,
	}, parent)
end

function Rough.text(parent: Instance, text: string, size: number, color: Color3?, font: Enum.Font?): TextLabel
	return Rough.new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Font = font or UiConfig.Fonts.Body,
		TextSize = size,
		TextColor3 = color or C.Text,
		Text = text,
		ZIndex = 6,
	}, parent)
end

-- Dark flat panel whose edges are broken up by small chips sticking out.
function Rough.panel(parent: Instance, size: Vector2, seed: number, color: Color3?, transparency: number?): Frame
	local bg = color or C.Panel
	local alpha = transparency or UiConfig.PanelTransparency
	local panel = Rough.new("Frame", {
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = bg,
		BackgroundTransparency = alpha,
		BorderSizePixel = 0,
	}, parent)

	local rng = Random.new(seed)
	local chips = math.max(4, math.floor((size.X + size.Y) / 16))
	for _ = 1, chips do
		local side = rng:NextInteger(1, 4)
		local depth = rng:NextInteger(1, 3)
		local length = rng:NextInteger(3, 12)
		local chip = Rough.new("Frame", {
			BackgroundColor3 = bg,
			BackgroundTransparency = alpha,
			BorderSizePixel = 0,
		}, panel)
		if side == 1 then -- top
			chip.Position = UDim2.new(rng:NextNumber(0.02, 0.9), 0, 0, -depth)
			chip.Size = UDim2.fromOffset(length, depth)
		elseif side == 2 then -- bottom
			chip.Position = UDim2.new(rng:NextNumber(0.02, 0.9), 0, 1, 0)
			chip.Size = UDim2.fromOffset(length, depth)
		elseif side == 3 then -- left
			chip.Position = UDim2.new(0, -depth, rng:NextNumber(0.02, 0.85), 0)
			chip.Size = UDim2.fromOffset(depth, length)
		else -- right
			chip.Position = UDim2.new(1, 0, rng:NextNumber(0.02, 0.85), 0)
			chip.Size = UDim2.fromOffset(depth, length)
		end
	end
	return panel
end

-- Rough outline: each side is a few slightly tilted, uneven strokes.
function Rough.outline(frame: GuiObject, seed: number, color: Color3?)
	local rng = Random.new(seed)
	local segments = 3
	for side = 1, 4 do
		for i = 1, segments do
			local along = (i - 0.5) / segments
			local length = 1 / segments + 0.04
			local thickness = rng:NextInteger(1, 2)
			local jitter = rng:NextNumber(-1, 1)
			local seg = Rough.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = color or C.Outline,
				BackgroundTransparency = rng:NextNumber(0, 0.35),
				BorderSizePixel = 0,
				Rotation = rng:NextNumber(-1.5, 1.5),
				ZIndex = 5,
			}, frame)
			if side == 1 then
				seg.Position = UDim2.new(along, 0, 0, jitter)
				seg.Size = UDim2.new(length, 0, 0, thickness)
			elseif side == 2 then
				seg.Position = UDim2.new(along, 0, 1, jitter)
				seg.Size = UDim2.new(length, 0, 0, thickness)
			elseif side == 3 then
				seg.Position = UDim2.new(0, jitter, along, 0)
				seg.Size = UDim2.new(0, thickness, length, 0)
			else
				seg.Position = UDim2.new(1, jitter, along, 0)
				seg.Size = UDim2.new(0, thickness, length, 0)
			end
		end
	end
end

-- Thin rough horizontal line, centred in a holder of the given width.
function Rough.line(parent: Instance, width: number, seed: number, color: Color3?): Frame
	local holder = Rough.holder(parent, UDim2.fromOffset(width, 4))
	local rng = Random.new(seed)
	local segments = 7
	for i = 1, segments do
		Rough.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new((i - 0.5) / segments, 0, 0.5, rng:NextNumber(-0.8, 0.8)),
			Size = UDim2.new(1 / segments + 0.03, 0, 0, rng:NextInteger(1, 2)),
			Rotation = rng:NextNumber(-1, 1),
			BackgroundColor3 = color or C.Text,
			BackgroundTransparency = rng:NextNumber(0, 0.4),
			BorderSizePixel = 0,
		}, holder)
	end
	return holder
end

-- Jagged bar. Returns the panel and the fill (set fill.Size = UDim2.fromScale(ratio, 1)).
function Rough.bar(parent: Instance, size: Vector2, seed: number, fillColor: Color3, backColor: Color3): (Frame, Frame)
	local back = Rough.panel(parent, size, seed, backColor, 0.05)
	local inset = math.min(2, math.floor(size.Y / 4))
	local track = Rough.holder(back, UDim2.new(1, -inset * 2, 1, -inset * 2), UDim2.fromOffset(inset, inset))
	local fill = Rough.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = fillColor,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, track)
	return back, fill
end

return Rough
