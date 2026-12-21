--!strict
-- "Buy <name> for $X?" on a torn note in the middle of the screen, with YES
-- and NO, over a darkened screen that catches every other click. YES runs the
-- purchase and shows it's busy (it can't be pressed again) until the answer;
-- NO, a click outside it or Escape (via close()) closes it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmoryUiConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Widgets = require(script.Parent.Parent.Shop.Widgets)

local C = Ui.Colors
local K = Ui.Confirm

export type Confirm = {
	-- Shows `question`; YES calls `onYes`, which may yield, then closes.
	open: (question: string, onYes: () -> ()) -> (),
	close: () -> (),
	isOpen: () -> boolean,
	destroy: () -> (),
}

local Confirm = {}

local random = Random.new()

function Confirm.new(canvas: GuiObject, image: string?): Confirm
	local openId = 0
	local busy = false
	local onYes: (() -> ())? = nil

	-- Everything behind: darkened, and a click on it is a NO.
	local catcher = Rough.new("TextButton", {
		Name = "ConfirmBack",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.ConfirmDim,
		BackgroundTransparency = K.DimTransparency,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Active = true,
		Visible = false,
		ZIndex = 30,
	}, canvas)

	local paper = Rough.new("ImageLabel", {
		Name = "Confirm",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1,
		Image = image or Ui.Textures.Note,
		ScaleType = Ui.Note.ScaleType,
		Size = UDim2.fromOffset(K.Width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Active = true, -- clicks on the paper don't count as outside
		Visible = false,
		ZIndex = 31,
	}, canvas)
	Rough.new("UIPadding", {
		PaddingLeft = UDim.new(0, K.Padding),
		PaddingRight = UDim.new(0, K.Padding),
		PaddingTop = UDim.new(0, K.Padding),
		PaddingBottom = UDim.new(0, K.Padding),
	}, paper)
	Rough.new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, K.LineGap),
	}, paper)

	local question = Widgets.text(paper, "", K.TextSize, C.NoteText)
	question.LayoutOrder = 1
	question.Size = UDim2.new(1, 0, 0, 0)
	question.AutomaticSize = Enum.AutomaticSize.Y
	question.TextWrapped = true
	question.TextTruncate = Enum.TextTruncate.None
	question.FontFace = Font.new(question.FontFace.Family, Enum.FontWeight.Bold)
	question.ZIndex = 32

	-- YES and NO side by side, in a holder (the buttons are anchored in their
	-- middles, to press in).
	local row = Rough.new("Frame", {
		Name = "Buttons",
		LayoutOrder = 2,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, K.ButtonHeight),
		ZIndex = 32,
	}, paper)
	local half = UDim2.new(0.5, -K.ButtonGap / 2, 1, 0)

	local close: () -> ()

	local function button(name: string, at: UDim2, fill: Color3, textColor: Color3, onClick: () -> ()): (TextButton, TextLabel, ImageLabel)
		local frame = Widgets.clickable(row, at, half, fill, onClick)
		frame.Name = name
		frame.ZIndex = 33
		local border = Widgets.textureFrom(frame, Ui.Textures.Box, "Border", C.NoteButtonBorder, Widgets.Z.Border)
		local label = Widgets.text(frame, "", K.ButtonTextSize, textColor)
		label.FontFace = Font.new(label.FontFace.Family, Enum.FontWeight.Bold)
		return frame, label, border
	end

	local yes: TextButton, yesLabel: TextLabel, yesBorder: ImageLabel
	-- YES off while a purchase is on its way.
	local function paintYes()
		yesLabel.Text = if busy then Ui.Text.Buying else Ui.Text.Yes
		yesLabel.TextColor3 = if busy then C.NoteButtonOffText else C.NoteButtonText
		Widgets.setFill(yes, if busy then C.NoteButtonOff else C.NoteButton)
		yesBorder.ImageColor3 = if busy then C.NoteButtonOff else C.NoteButtonBorder
	end
	yes, yesLabel, yesBorder = button("Yes", UDim2.new(), C.NoteButton, C.NoteButtonText, function()
		local run = onYes
		if busy or not run then
			return -- already buying: never twice
		end
		busy = true
		local id = openId
		paintYes()
		task.spawn(function()
			run()
			busy = false
			if openId == id then
				close()
			else
				paintYes() -- another question is up by now
			end
		end)
	end)
	local _, noLabel = button("No", UDim2.new(0.5, K.ButtonGap / 2, 0, 0), C.ConfirmNo, C.ConfirmNoText, function()
		close()
	end)
	noLabel.Text = Ui.Text.No

	close = function()
		openId += 1
		onYes = nil
		catcher.Visible = false
		paper.Visible = false
	end
	catcher.Activated:Connect(close)

	return {
		open = function(text, fn)
			openId += 1
			onYes = fn
			question.Text = text
			paintYes() -- a purchase still on its way from before keeps YES off
			paper.Rotation = random:NextNumber(-K.Rotation, K.Rotation)
			catcher.Visible = true
			paper.Visible = true
		end,
		close = function()
			close()
		end,
		isOpen = function()
			return paper.Visible
		end,
		destroy = function()
			close()
			catcher:Destroy()
			paper:Destroy()
		end,
	}
end

return Confirm
