--!strict
-- The torn paper note beside whatever it's about: a hovered tile's name, its
-- description and OWNED / EQUIPPED or its price, or a weapon slot's "Coming
-- soon". Dark text on the paper, a little crooked. It goes to the right of the
-- thing, or to its left when there's no room, and stays on the screen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmoryUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Widgets = require(script.Parent.Parent.Shop.Widgets)

local C = Ui.Colors
local N = Ui.Note

export type Note = {
	-- Next to `anchor`. `status` is the last line ("" = none).
	show: (anchor: GuiObject, title: string, body: string, status: string) -> (),
	hide: () -> (),
	anchor: () -> GuiObject?, -- what it's showing next to, if it's showing
	destroy: () -> (),
}

local Note = {}

local random = Random.new()

-- In `canvas`, whose UIScale is `getScale()`; `bounds` is the canvas's size in
-- layout pixels.
function Note.new(canvas: GuiObject, getScale: () -> number, getBounds: () -> Vector2): Note
	local paper = Rough.new("ImageLabel", {
		Name = "Note",
		BackgroundTransparency = 1,
		Image = Ui.Textures.Note,
		ScaleType = N.ScaleType,
		Size = UDim2.fromOffset(N.Width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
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
	local title = line(1, N.TitleTextSize, C.NoteText, true)
	local body = line(2, N.BodyTextSize, C.NoteBody, false)
	local status = line(3, N.StatusTextSize, C.NoteStatus, true)

	local current: GuiObject? = nil

	-- Beside the anchor, kept inside the canvas.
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
		local x = at.X + size.X + N.Gap
		if x + N.Width > bounds.X - N.Gap then
			x = at.X - N.Gap - N.Width
		end
		local y = at.Y + size.Y / 2 - height / 2
		y = math.clamp(y, N.Gap, math.max(bounds.Y - height - N.Gap, N.Gap))
		paper.Position = UDim2.fromOffset(x, y)
	end
	local sizeChanged = paper:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)

	return {
		show = function(anchor, newTitle, newBody, newStatus)
			local same = current == anchor
			current = anchor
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
