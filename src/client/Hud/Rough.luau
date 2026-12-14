--!strict
-- HUD building blocks.
-- Panels use UiConfig.FrameImageId as a 9-slice image (smooth torn/ink edges
-- that never stretch or pixelate). If it's empty they fall back to clean flat
-- panels with a thin outline. UiConfig.GrungeTextureId adds a subtle texture.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiConfig"))

local C = UiConfig.Colors

local Rough = {}

-- ZIndex layers inside a panel (siblings): edge 0, body 1, content 2,
-- grunge 3, overlays 4, outlines 5, text 6+.
Rough.Z = { Content = 2, Grunge = 3, Overlay = 4, Text = 6 }

export type PanelOptions = {
	color: Color3?,
	transparency: number?,
	outline: Color3?, -- edge colour; default: subtle dim line (flat) / none (image)
	grunge: boolean?,
}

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

local function hasFrameImage(): boolean
	return UiConfig.FrameImageId ~= ""
end

local function sliced(parent: Instance, color: Color3, transparency: number, z: number): ImageLabel
	return Rough.new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = UiConfig.FrameImageId,
		ImageColor3 = color,
		ImageTransparency = transparency,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = UiConfig.Frame.SliceCenter,
		SliceScale = UiConfig.Frame.SliceScale,
		Size = UDim2.fromScale(1, 1),
		ZIndex = z,
	}, parent)
end

-- Subtle tiled texture over a panel (no-op if GrungeTextureId is empty).
function Rough.grunge(panel: GuiObject)
	if UiConfig.GrungeTextureId == "" then
		return
	end
	local inset = UiConfig.Frame.Inset
	Rough.new("ImageLabel", {
		Name = "Grunge",
		BackgroundTransparency = 1,
		Image = UiConfig.GrungeTextureId,
		ImageColor3 = UiConfig.Grunge.Color,
		ImageTransparency = UiConfig.Grunge.Transparency,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(UiConfig.Grunge.TileSize, UiConfig.Grunge.TileSize),
		Position = UDim2.fromOffset(inset, inset),
		Size = UDim2.new(1, -inset * 2, 1, -inset * 2),
		ZIndex = Rough.Z.Grunge,
	}, panel)
end

-- Returns (panel, body). Put content inside `panel`. `body` is what carries
-- the colour; change its alpha with Rough.setPanelAlpha.
function Rough.panel(parent: Instance, size: Vector2, options: PanelOptions?): (Frame, GuiObject)
	local opts = options or {}
	local color = opts.color or C.Panel
	local alpha = opts.transparency or UiConfig.PanelTransparency

	local panel: Frame
	local body: GuiObject
	if hasFrameImage() then
		panel = Rough.holder(parent, UDim2.fromOffset(size.X, size.Y))
		body = sliced(panel, color, alpha, 1)
		if opts.outline then
			local w = UiConfig.Frame.OutlineWidth
			local edge = sliced(panel, opts.outline, 0, 0)
			edge.Position = UDim2.fromOffset(-w, -w)
			edge.Size = UDim2.new(1, w * 2, 1, w * 2)
		end
	else
		panel = Rough.new("Frame", {
			Size = UDim2.fromOffset(size.X, size.Y),
			BackgroundColor3 = color,
			BackgroundTransparency = alpha,
			BorderSizePixel = 0,
		}, parent)
		Rough.new("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = opts.outline or C.OutlineDim,
			Thickness = 1,
		}, panel)
		body = panel
	end

	if opts.grunge then
		Rough.grunge(panel)
	end
	return panel, body
end

function Rough.setPanelAlpha(body: GuiObject, alpha: number)
	if body:IsA("ImageLabel") then
		body.ImageTransparency = alpha
	else
		body.BackgroundTransparency = alpha
	end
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

-- Bar on a panel. Returns (panel, fill); set fill.Size = UDim2.fromScale(ratio, 1).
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
