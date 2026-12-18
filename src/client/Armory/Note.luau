--!strict
-- The torn paper note beside whatever it's about: a hovered tile's name, its
-- description, OWNED / EQUIPPED or its price, and a button to BUY or EQUIP
-- it; or a weapon slot's "Coming soon". Dark text on the paper, a little
-- crooked. It goes right next to the thing: to its right, to its left when
-- there's no room, or above or below it; always on the screen. It tells when the mouse is over it, so it
-- can stay open while the mouse moves from the tile to its button.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmoryUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Widgets = require(script.Parent.Parent.Shop.Widgets)

local C = Ui.Colors
local N = Ui.Note

-- The button at the bottom of the note. Disabled ones look greyed out, and
-- clicking them still calls onClick (to say why).
export type Action = { text: string, enabled: boolean, onClick: () -> () }

-- Where a note may go, in canvas layout pixels: not past `right` (say, the
-- WEAPONS column) and not above `top`. `solid` = false: clicks go through the
-- paper (only its button takes them) and it doesn't report the mouse over it.
export type Limits = { right: number?, top: number?, solid: boolean? }

export type Note = {
	-- Next to `anchor`. `status` is the last line ("" = none).
	show: (anchor: GuiObject, title: string, body: string, status: string, action: Action?, limits: Limits?) -> (),
	hide: () -> (),
	anchor: () -> GuiObject?, -- what it's showing next to, if it's showing
	destroy: () -> (),
}

local Note = {}

local random = Random.new()

-- In `canvas`, whose UIScale is `getScale()`; `getBounds()` is the canvas's
-- size in layout pixels. `hovering(true / false)` when the mouse goes over it
-- and leaves it.
function Note.new(
	canvas: GuiObject,
	getScale: () -> number,
	getBounds: () -> Vector2,
	hovering: (over: boolean) -> ()
): Note
	local paper = Rough.new("ImageLabel", {
		Name = "Note",
		BackgroundTransparency = 1,
		Image = Ui.Textures.Note,
		ScaleType = N.ScaleType,
		Size = UDim2.fromOffset(N.Width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Active = true, -- clicks on it don't reach what's behind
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
	paper.MouseEnter:Connect(function()
		if paper.Active then
			hovering(true)
		end
	end)
	paper.MouseLeave:Connect(function()
		if paper.Active then
			hovering(false)
		end
	end)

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

	-- BUY $X / EQUIP: in a holder, because the list places its children and the
	-- button is anchored in its middle (to press in).
	local holder = Rough.new("Frame", {
		LayoutOrder = 4,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, N.ButtonHeight + N.ButtonGap),
		Visible = false,
		ZIndex = 21,
	}, paper)
	local action: Action? = nil
	local button = Widgets.clickable(holder, UDim2.fromOffset(0, N.ButtonGap), UDim2.new(1, 0, 0, N.ButtonHeight), C.NoteButton, function()
		local current = action
		if current then
			current.onClick()
		end
	end)
	button.Name = "Action"
	button.ZIndex = 22
	local border = Widgets.textureFrom(button, Ui.Textures.Box, "Border", C.NoteButtonBorder, Widgets.Z.Border)
	local label = Widgets.text(button, "", N.ButtonTextSize, C.NoteButtonText)
	label.FontFace = Font.new(label.FontFace.Family, Enum.FontWeight.Bold)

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
		show = function(anchor, newTitle, newBody, newStatus, newAction, newLimits)
			local same = current == anchor
			current = anchor
			limits = newLimits
			paper.Active = not (newLimits and newLimits.solid == false)
			title.Text = newTitle
			body.Text = newBody
			body.Visible = newBody ~= ""
			status.Text = newStatus
			status.Visible = newStatus ~= ""
			action = newAction
			holder.Visible = newAction ~= nil
			if newAction then
				label.Text = newAction.text
				label.TextColor3 = if newAction.enabled then C.NoteButtonText else C.NoteButtonOffText
				Widgets.setFill(button, if newAction.enabled then C.NoteButton else C.NoteButtonOff)
				border.ImageColor3 = if newAction.enabled then C.NoteButtonBorder else C.NoteButtonOff
			end
			if not same then
				paper.Rotation = random:NextNumber(-N.Rotation, N.Rotation)
			end
			paper.Visible = true
			place()
		end,
		hide = function()
			current = nil
			action = nil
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
