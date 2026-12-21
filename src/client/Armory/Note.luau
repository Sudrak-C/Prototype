--!strict
-- The torn paper note beside whatever it's about: a hovered tile's name, its
-- description and one small hint line (what a click does: buy, equip or
-- remove); or a weapon slot's "Coming soon". Information only: no buttons, and
-- clicks go straight through it. Dark text on the paper, a little crooked. It
-- goes right next to the thing: to its right, to its left when there's no room,
-- or above or below it; always on the screen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmoryUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Widgets = require(script.Parent.Parent.Shop.Widgets)

local C = Ui.Colors
local N = Ui.Note

-- Where a note may go, in canvas layout pixels: not past `right` (say, the
-- WEAPONS column) and not above `top`.
export type Limits = { right: number?, top: number? }

export type Note = {
	-- Next to `anchor`. `status` is the hint line at the bottom ("" = none).
	-- `tag` sits right of the title, on its line (the price, or OWNED / EQUIPPED,
	-- dimmed with `dim`); nil = none.
	show: (
		anchor: GuiObject,
		title: string,
		body: string,
		status: string,
		limits: Limits?,
		tag: { text: string, dim: boolean }?
	) -> (),
	hide: () -> (),
	anchor: () -> GuiObject?, -- what it's showing next to, if it's showing
	destroy: () -> (),
}

local Note = {}

local random = Random.new()

-- In `canvas`, whose UIScale is `getScale()`; `getBounds()` is the canvas's
-- size in layout pixels. `image` replaces ArmoryUiConfig.Textures.Note.
function Note.new(canvas: GuiObject, getScale: () -> number, getBounds: () -> Vector2, image: string?): Note
	local paper = Rough.new("ImageLabel", {
		Name = "Note",
		BackgroundTransparency = 1,
		Image = image or Ui.Textures.Note,
		ScaleType = N.ScaleType,
		Size = UDim2.fromOffset(N.Width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Active = false, -- clicks go through to what's behind
		Visible = false,
		ZIndex = 20,
	}, canvas)
	Rough.new("UIPadding", {
		PaddingLeft = UDim.new(0, N.Padding),
		PaddingRight = UDim.new(0, N.Padding),
		PaddingTop = UDim.new(0, N.Padding),
		PaddingBottom = UDim.new(0, N.Padding),
	}, paper)
	Rough.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, N.LineGap),
	}, paper)
	local function line(order: number, size: number, color: Color3, bold: boolean): TextLabel
		local label = Widgets.text(paper, "", size, color)
		label.LayoutOrder = order
		label.Size = UDim2.new(1, 0, 0, 0)
		label.AutomaticSize = Enum.AutomaticSize.Y
		label.TextWrapped = true
		label.TextTruncate = Enum.TextTruncate.None
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.ZIndex = 21
		if bold then
			label.FontFace = Font.new(label.FontFace.Family, Enum.FontWeight.Bold)
		end
		return label
	end
	-- The header: the name on the left, taking what's left of the line, and the
	-- tag right-aligned beside it.
	local header = Rough.new("Frame", {
		Name = "Header",
		LayoutOrder = 1,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 21,
	}, paper)
	Rough.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, N.TagGap),
	}, header)
	local title = line(1, N.TitleTextSize, C.NoteText, true)
	title.Parent = header
	title.Size = UDim2.new(0, 0, 0, 0) -- the flex item gives it the width
	Rough.new("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }, title)
	local tag = Widgets.text(header, "", N.TagTextSize, C.NoteText)
	tag.Name = "Tag"
	tag.LayoutOrder = 2
	tag.Size = UDim2.new(0, 0, 0, 0)
	tag.AutomaticSize = Enum.AutomaticSize.XY
	tag.TextWrapped = false
	tag.TextTruncate = Enum.TextTruncate.None
	tag.TextXAlignment = Enum.TextXAlignment.Right
	tag.FontFace = Font.new(tag.FontFace.Family, Enum.FontWeight.Bold)
	tag.ZIndex = 21
	local body = line(2, N.BodyTextSize, C.NoteBody, false)
	local status = line(3, N.HintTextSize, C.NoteStatus, false) -- the small hint at the bottom

	local current: GuiObject? = nil
	local limits: Limits? = nil

	-- Right next to the anchor: to its right, centred on it; to its left if
	-- that would cross `right`; above (or below) it if neither side has room.
	-- Never above `top` (unless it goes below the anchor), always on the canvas.
	local function place()
		local anchor = current
		if not anchor then
			return
		end
		local scale = math.max(getScale(), 0.01)
		local origin = canvas.AbsolutePosition
		local at = (anchor.AbsolutePosition - origin) / scale
		local size = anchor.AbsoluteSize / scale
		local bounds = getBounds()
		local height = paper.AbsoluteSize.Y / scale
		local right = math.min(if limits and limits.right then limits.right else math.huge, bounds.X - N.Gap)
		local top = math.max(if limits and limits.top then limits.top else 0, N.Gap)
		local bottom = math.max(bounds.Y - height - N.Gap, top)
		local x = at.X + size.X + N.Gap
		local y = at.Y + size.Y / 2 - height / 2
		if x + N.Width > right then
			x = at.X - N.Gap - N.Width
		end
		if x < N.Gap then
			x = math.clamp(at.X + size.X / 2 - N.Width / 2, N.Gap, math.max(right - N.Width, N.Gap))
			y = at.Y - N.Gap - height
			if y < top then
				y = at.Y + size.Y + N.Gap
			end
			y = math.clamp(y, N.Gap, math.max(bounds.Y - height - N.Gap, N.Gap))
		else
			y = math.clamp(y, top, bottom)
		end
		paper.Position = UDim2.fromOffset(x, y)
	end
	local sizeChanged = paper:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)

	return {
		show = function(anchor, newTitle, newBody, newStatus, newLimits, newTag)
			tag.Visible = newTag ~= nil
			if newTag then
				tag.Text = newTag.text
				tag.TextColor3 = if newTag.dim then C.NoteTagDim else C.NoteText
			end
			local same = current == anchor
			current = anchor
			limits = newLimits
			title.Text = newTitle
			body.Text = newBody
			body.Visible = newBody ~= ""
			status.Text = newStatus
			status.Visible = newStatus ~= ""
			if not same then
				paper.Rotation = random:NextNumber(-N.Rotation, N.Rotation)
			end
			paper.Visible = true
			place()
		end,
		hide = function()
			current = nil
			paper.Visible = false
		end,
		anchor = function()
			return current
		end,
		destroy = function()
			sizeChanged:Disconnect()
			paper:Destroy()
		end,
	}
end

return Note
