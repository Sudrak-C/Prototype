--!strict
-- HUD building blocks. Every panel carries both edge styles and shows one:
--   "blocky": stepped jagged chips on the edges, rough segment outline.
--   "smooth": UiConfig.FrameImageId as a 9-slice torn/ink frame; with no
--             image, a clean flat panel with slightly rounded corners and a
--             thin outline.
-- The style comes from the ReplicatedStorage attribute "HudEdgeStyle" (set by
-- /edges) or UiConfig.EdgeStyle, and switches live.
-- Large panels also get the texture (UiConfig.GrungeTextureId) as a big,
-- randomly rotated and offset crop, clipped inside the panel.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiConfig"))

local C = UiConfig.Colors

local Rough = {}

-- ZIndex layers inside a panel (siblings).
Rough.Z = { Edge = 0, Body = 1, Grunge = 2, Content = 3, Overlay = 4, Outline = 5, Text = 6 }

export type PanelOptions = {
	color: Color3?,
	transparency: number?,
	outline: Color3?, -- outline colour (blocky: rough segments, smooth: frame/stroke). Default: none / subtle stroke
	grunge: boolean?, -- show the texture
}

export type Panel = {
	frame: Frame,
	alpha: number,
	chips: { Frame },
	segments: { Frame },
	image: ImageLabel?,
	edge: ImageLabel?,
	stroke: UIStroke,
	corner: UICorner,
	grunge: CanvasGroup?,
	grungeCorner: UICorner?,
}

-- Strong table (Instance keys in weak tables can vanish early); entries are
-- removed when the frame is destroyed.
local panels: { [Frame]: Panel } = {}

local function hasFrameImage(): boolean
	return UiConfig.FrameImageId ~= ""
end

function Rough.style(): string
	local style = ReplicatedStorage:GetAttribute("HudEdgeStyle")
	return if style == "blocky" or style == "smooth" then style else UiConfig.EdgeStyle
end

function Rough.new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className) :: any
	for key, value in props do
		inst[key] = value
	end
	inst.Parent = parent
	return inst
end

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
		ZIndex = Rough.Z.Text,
	}, parent)
end

-- Blocky style: chips sticking out of the edges.
local function makeChips(frame: Frame, size: Vector2, color: Color3, rng: Random): { Frame }
	local chips = {}
	local count = math.max(4, math.floor((size.X + size.Y) / 16))
	for i = 1, count do
		local side = rng:NextInteger(1, 4)
		local depth = rng:NextInteger(1, 3)
		local length = rng:NextInteger(3, 12)
		local chip = Rough.new("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			ZIndex = Rough.Z.Body,
		}, frame)
		if side == 1 then
			chip.Position = UDim2.new(rng:NextNumber(0.02, 0.9), 0, 0, -depth)
			chip.Size = UDim2.fromOffset(length, depth)
		elseif side == 2 then
			chip.Position = UDim2.new(rng:NextNumber(0.02, 0.9), 0, 1, 0)
			chip.Size = UDim2.fromOffset(length, depth)
		elseif side == 3 then
			chip.Position = UDim2.new(0, -depth, rng:NextNumber(0.02, 0.85), 0)
			chip.Size = UDim2.fromOffset(depth, length)
		else
			chip.Position = UDim2.new(1, 0, rng:NextNumber(0.02, 0.85), 0)
			chip.Size = UDim2.fromOffset(depth, length)
		end
		chips[i] = chip
	end
	return chips
end

-- Blocky style: each side is a few slightly tilted, uneven strokes.
local function makeSegments(frame: Frame, color: Color3, rng: Random): { Frame }
	local segments = {}
	local perSide = 3
	for side = 1, 4 do
		for i = 1, perSide do
			local along = (i - 0.5) / perSide
			local length = 1 / perSide + 0.04
			local thickness = rng:NextInteger(1, 2)
			local jitter = rng:NextNumber(-1, 1)
			local seg = Rough.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = color,
				BackgroundTransparency = rng:NextNumber(0, 0.35),
				BorderSizePixel = 0,
				Rotation = rng:NextNumber(-1.5, 1.5),
				ZIndex = Rough.Z.Outline,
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
			table.insert(segments, seg)
		end
	end
	return segments
end

local function sliced(parent: Instance, color: Color3, z: number): ImageLabel
	return Rough.new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = UiConfig.FrameImageId,
		ImageColor3 = color,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = UiConfig.Frame.SliceCenter,
		SliceScale = UiConfig.Frame.SliceScale,
		Size = UDim2.fromScale(1, 1),
		ZIndex = z,
	}, parent)
end

-- Big texture crop: one oversized, randomly rotated/offset image inside a
-- CanvasGroup (which clips it, rotation included, to the panel).
local function makeGrunge(frame: Frame, size: Vector2, rng: Random): (CanvasGroup?, UICorner?)
	if UiConfig.GrungeTextureId == "" or math.min(size.X, size.Y) < UiConfig.Grunge.MinPanelSize then
		return nil, nil
	end
	local group = Rough.new("CanvasGroup", {
		Name = "Grunge",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = Rough.Z.Grunge,
	}, frame)
	local corner = Rough.new("UICorner", {}, group)

	local side = math.max(size.X, size.Y) * UiConfig.Grunge.Scale
	Rough.new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = UiConfig.GrungeTextureId,
		ImageColor3 = UiConfig.Grunge.Color,
		ImageTransparency = 1 - UiConfig.Grunge.Opacity,
		ScaleType = Enum.ScaleType.Stretch,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(rng:NextNumber(0.2, 0.8), rng:NextNumber(0.2, 0.8)),
		Size = UDim2.fromOffset(side, side),
		Rotation = rng:NextNumber(0, 360),
	}, group)
	return group, corner
end

local function apply(panel: Panel)
	local blocky = Rough.style() == "blocky"
	local useImage = not blocky and hasFrameImage()
	local flatSmooth = not blocky and not useImage

	panel.frame.BackgroundTransparency = if useImage then 1 else panel.alpha
	local radius = UDim.new(0, if flatSmooth then UiConfig.Frame.FlatCornerRadius else 0)
	panel.corner.CornerRadius = radius
	panel.stroke.Enabled = flatSmooth

	for _, chip in panel.chips do
		chip.Visible = blocky
		chip.BackgroundTransparency = panel.alpha
	end
	for _, seg in panel.segments do
		seg.Visible = blocky
	end
	if panel.image then
		panel.image.Visible = useImage
		panel.image.ImageTransparency = panel.alpha
	end
	if panel.edge then
		panel.edge.Visible = useImage
	end
	if panel.grunge and panel.grungeCorner then
		local inset = if useImage then UiConfig.Frame.Inset else 0
		panel.grunge.Position = UDim2.fromOffset(inset, inset)
		panel.grunge.Size = UDim2.new(1, -inset * 2, 1, -inset * 2)
		panel.grungeCorner.CornerRadius = radius
	end
end

-- Returns (frame, panel). Put content inside `frame`; pass `panel` to
-- Rough.setPanelAlpha.
function Rough.panel(parent: Instance, size: Vector2, options: PanelOptions?): (Frame, Panel)
	local opts = options or {}
	local color = opts.color or C.Panel
	local rng = Random.new()

	local frame = Rough.new("Frame", {
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
	}, parent)

	local image, edge = nil, nil
	if hasFrameImage() then
		image = sliced(frame, color, Rough.Z.Body)
		if opts.outline then
			local w = UiConfig.Frame.OutlineWidth
			local e = sliced(frame, opts.outline, Rough.Z.Edge)
			e.Position = UDim2.fromOffset(-w, -w)
			e.Size = UDim2.new(1, w * 2, 1, w * 2)
			edge = e
		end
	end

	local grunge, grungeCorner = nil, nil
	if opts.grunge then
		grunge, grungeCorner = makeGrunge(frame, size, rng)
	end

	local panel: Panel = {
		frame = frame,
		alpha = opts.transparency or UiConfig.PanelTransparency,
		chips = makeChips(frame, size, color, rng),
		segments = if opts.outline then makeSegments(frame, opts.outline, rng) else {},
		image = image,
		edge = edge,
		stroke = Rough.new("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = opts.outline or C.OutlineDim,
			Thickness = 1,
		}, frame),
		corner = Rough.new("UICorner", {}, frame),
		grunge = grunge,
		grungeCorner = grungeCorner,
	}
	panels[frame] = panel
	frame.Destroying:Connect(function()
		panels[frame] = nil
	end)
	apply(panel)
	return frame, panel
end

function Rough.setPanelAlpha(panel: Panel, alpha: number)
	panel.alpha = alpha
	apply(panel)
end

-- For panels made with an `outline`.
function Rough.setOutline(panel: Panel, color: Color3, thickness: number)
	panel.stroke.Color = color
	panel.stroke.Thickness = thickness
	for _, segment in panel.segments do
		segment.BackgroundColor3 = color
	end
	if panel.edge then
		panel.edge.ImageColor3 = color
	end
end

-- Re-applies the edge style to every panel when /edges changes it. Call once.
function Rough.watchStyle()
	ReplicatedStorage:GetAttributeChangedSignal("HudEdgeStyle"):Connect(function()
		for _, panel in panels do
			apply(panel)
		end
	end)
end

-- Thin, slightly uneven horizontal line, centred in a holder of the given width.
function Rough.line(parent: Instance, width: number, seed: number, color: Color3?): Frame
	local holder = Rough.holder(parent, UDim2.fromOffset(width, 4))
	local rng = Random.new(seed)
	local segments = 4
	for i = 1, segments do
		Rough.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new((i - 0.5) / segments, 0, 0.5, rng:NextNumber(-0.5, 0.5)),
			Size = UDim2.new(1 / segments + 0.02, 0, 0, if i == 2 then 2 else 1),
			Rotation = rng:NextNumber(-0.6, 0.6),
			BackgroundColor3 = color or C.Text,
			BackgroundTransparency = rng:NextNumber(0, 0.3),
			BorderSizePixel = 0,
		}, holder)
	end
	return holder
end

-- Bar on a panel. Returns (frame, fill); set fill.Size = UDim2.fromScale(ratio, 1).
function Rough.bar(parent: Instance, size: Vector2, fillColor: Color3, backColor: Color3): (Frame, Frame)
	local back = Rough.panel(parent, size, { color = backColor, transparency = 0.05, grunge = true })
	local inset = math.min(UiConfig.Frame.Inset, math.floor(size.Y / 4))
	local track = Rough.holder(back, UDim2.new(1, -inset * 2, 1, -inset * 2), UDim2.fromOffset(inset, inset))
	track.ZIndex = Rough.Z.Content
	local fill = Rough.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = fillColor,
		BorderSizePixel = 0,
		ZIndex = Rough.Z.Content,
	}, track)
	return back, fill
end

return Rough
