--!strict
-- The building blocks of the test panel: flat black and white, hard outlines, everything
-- by mouse. Each control only has the connections it needs to be clicked; nothing here
-- runs by itself.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GunLabConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))

local P = Config.Panel
local FONT = UiConfig.Fonts.Body
local PAD = 6

export type Toggle = { button: TextButton, set: (on: boolean) -> () }
export type Slider = { refresh: () -> (), row: Frame }
export type Section = { body: Frame, isOpen: () -> boolean, onOpen: (() -> ())?, open: () -> () }

local Ui = {}

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local object = Instance.new(class) :: any
	for key, value in props do
		object[key] = value
	end
	object.Parent = parent
	return object
end
Ui.new = new

local function outline(parent: Instance, thickness: number, color: Color3?): UIStroke
	return new("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Miter,
		Color = color or P.White,
		Thickness = thickness,
	}, parent)
end

local order = 0
local function nextOrder(): number
	order += 1
	return order
end

-- A column that's as tall as what's in it.
function Ui.column(parent: Instance, gap: number?): Frame
	local frame = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = nextOrder(),
	}, parent)
	new("UIListLayout", { Padding = UDim.new(0, gap or 4), SortOrder = Enum.SortOrder.LayoutOrder }, frame)
	return frame
end

-- Buttons side by side, `columns` in a row.
function Ui.grid(parent: Instance, columns: number): Frame
	local frame = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = nextOrder(),
	}, parent)
	new("UIGridLayout", {
		CellPadding = UDim2.fromOffset(4, 4),
		CellSize = UDim2.new(1 / columns, -math.ceil(4 * (columns - 1) / columns), 0, P.Row),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, frame)
	return frame
end

function Ui.text(parent: Instance, text: string, dim: boolean?): TextLabel
	return new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = FONT,
		TextSize = P.TextSize,
		TextColor3 = if dim then P.Dim else P.White,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Text = text,
		LayoutOrder = nextOrder(),
	}, parent)
end

function Ui.button(parent: Instance, text: string, onClick: () -> ()): TextButton
	local button = new("TextButton", {
		AutoButtonColor = false,
		BackgroundColor3 = P.Dark,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, P.Row),
		Font = FONT,
		TextSize = P.TextSize,
		TextColor3 = P.White,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = text,
		LayoutOrder = nextOrder(),
	}, parent)
	outline(button, 1, P.Dim)
	button.Activated:Connect(onClick)
	return button
end

local function paint(button: TextButton, on: boolean)
	button.BackgroundColor3 = if on then P.White else P.Dark
	button.TextColor3 = if on then P.Black else P.White
end
Ui.paint = paint

-- White while it's on. `onChange` isn't called by set().
function Ui.toggle(parent: Instance, text: string, on: boolean, onChange: (on: boolean) -> ()): Toggle
	local state = on
	local button: TextButton
	button = Ui.button(parent, text, function()
		state = not state
		paint(button, state)
		onChange(state)
	end)
	paint(button, state)
	return {
		button = button,
		set = function(value)
			state = value
			paint(button, value)
		end,
	}
end

-- One of several. Returns what marks another one (nil = none) without a click.
function Ui.choice(
	parent: Instance,
	columns: number,
	names: { { any } }, -- { value, text }
	chosen: any,
	onChange: (value: any) -> ()
): (value: any) -> ()
	local grid = Ui.grid(parent, columns)
	local buttons: { [any]: TextButton } = {}
	local function mark(value: any)
		for key, button in buttons do
			paint(button, key == value)
		end
	end
	for _, entry in names do
		buttons[entry[1]] = Ui.button(grid, entry[2], function()
			mark(entry[1])
			onChange(entry[1])
		end)
	end
	mark(chosen)
	return mark
end

local function shown(value: number, step: number): string
	return string.format(if step >= 1 then "%d" elseif step >= 0.1 then "%.1f" elseif step >= 0.01 then "%.2f" else "%.3f", value)
end

-- `read` gives the value to show; `write` gets every new one.
function Ui.slider(
	parent: Instance,
	label: string,
	min: number,
	max: number,
	step: number,
	read: () -> number,
	write: (value: number) -> ()
): Slider
	local row = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 32),
		LayoutOrder = nextOrder(),
	}, parent)
	local name = Ui.text(row, label)
	name.AutomaticSize = Enum.AutomaticSize.None
	name.Size = UDim2.new(1, 0, 0, 16)
	local number = Ui.text(row, "")
	number.AutomaticSize = Enum.AutomaticSize.None
	number.Size = UDim2.new(1, 0, 0, 16)
	number.TextXAlignment = Enum.TextXAlignment.Right

	local track = new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = P.Dark,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(20, 18),
		Size = UDim2.new(1, -40, 0, 12),
	}, row)
	outline(track, 1, P.Dim)
	local fill = new("Frame", { BackgroundColor3 = P.White, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1) }, track)

	local function refresh()
		local value = read()
		number.Text = shown(value, step)
		fill.Size = UDim2.fromScale(math.clamp((value - min) / (max - min), 0, 1), 1)
	end
	local function set(value: number)
		value = math.clamp(math.round(value / step) * step, min, max)
		if math.abs(value - read()) > step / 100 then
			write(value)
			refresh()
		end
	end
	for _, side in { -1, 1 } do
		local small = Ui.button(row, if side < 0 then "-" else "+", function()
			set(read() + side * step)
		end)
		small.Size = UDim2.fromOffset(16, 12)
		small.AnchorPoint = Vector2.new(if side < 0 then 0 else 1, 0)
		small.Position = UDim2.new(if side < 0 then 0 else 1, 0, 0, 18)
	end

	-- Only while it's being dragged.
	local dragging: { RBXScriptConnection } = {}
	local function release()
		for _, connection in dragging do
			connection:Disconnect()
		end
		table.clear(dragging)
	end
	local function follow(x: number)
		set(min + (max - min) * (x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1))
	end
	track.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		release()
		follow(input.Position.X)
		table.insert(dragging, UserInputService.InputChanged:Connect(function(moved)
			if moved.UserInputType == Enum.UserInputType.MouseMovement then
				follow(moved.Position.X)
			end
		end))
		table.insert(dragging, UserInputService.InputEnded:Connect(function(ended)
			if ended.UserInputType == Enum.UserInputType.MouseButton1 then
				release()
			end
		end))
	end)
	row.Destroying:Connect(release)
	refresh()
	return { refresh = refresh, row = row }
end

-- Text that can be selected and copied, but not changed.
function Ui.copyBox(parent: Instance): TextBox
	local holder = new("ScrollingFrame", {
		BackgroundColor3 = P.Dark,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 130),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.XY,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = P.White,
		Visible = false,
		LayoutOrder = nextOrder(),
	}, parent)
	outline(holder, 1)
	return new("TextBox", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(PAD, PAD),
		Size = UDim2.new(1, -PAD * 2, 0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		Font = Enum.Font.Code,
		TextSize = 13,
		TextColor3 = P.White,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ClearTextOnFocus = false,
		TextEditable = false,
		MultiLine = true,
		Text = "",
	}, holder)
end

function Ui.showCopy(box: TextBox, text: string)
	box.Text = text;
	(box.Parent :: ScrollingFrame).Visible = true
	-- Selected at once; Ctrl+C copies it.
	box:CaptureFocus()
	box.SelectionStart = 1
	box.CursorPosition = #text + 1
end

-- A title that folds its content in and out. `fill` runs the first time it opens.
function Ui.section(parent: Instance, title: string, fill: (body: Frame) -> ()): Section
	local holder = Ui.column(parent, 5)
	local isOpen, filled = false, false
	local body: Frame
	local section: Section
	local header: TextButton
	local function setOpen(open: boolean)
		isOpen = open
		header.Text = `{if open then "-" else "+"}  {title}`
		body.Visible = open
		if open and not filled then
			filled = true
			fill(body)
		end
		if open and section.onOpen then
			section.onOpen()
		end
	end
	header = Ui.button(holder, "", function()
		setOpen(not isOpen)
	end)
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.BackgroundColor3 = P.Black
	new("UIPadding", { PaddingLeft = UDim.new(0, 6) }, header)
	body = Ui.column(holder, 5)
	body.Visible = false
	section = {
		body = body,
		isOpen = function()
			return isOpen
		end,
		onOpen = nil,
		open = function()
			setOpen(true)
		end,
	}
	header.Text = `+  {title}`
	return section
end

-- The window itself: on the left, dragged by its title. Returns where the sections go.
function Ui.window(title: string, onClose: () -> ()): (ScreenGui, ScrollingFrame)
	local gui = new("ScreenGui", {
		Name = "GunLab",
		ResetOnSpawn = false,
		DisplayOrder = 40,
		IgnoreGuiInset = true,
	})
	local camera = workspace.CurrentCamera
	local screen = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local height = math.floor(screen.Y * P.HeightShare)
	local frame = new("Frame", {
		Active = true,
		BackgroundColor3 = P.Black,
		BackgroundTransparency = P.Transparency,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(P.Left, math.floor((screen.Y - height) / 2)),
		Size = UDim2.fromOffset(P.Width, height),
	}, gui)
	outline(frame, 2)
	local bar = new("TextLabel", {
		Active = true,
		BackgroundColor3 = P.White,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 26),
		Font = FONT,
		TextSize = 17,
		TextColor3 = P.Black,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "  " .. title,
	}, frame)
	local close = Ui.button(bar, "X", onClose)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -2, 0, 2)
	close.Size = UDim2.fromOffset(24, 22)

	local dragging: { RBXScriptConnection } = {}
	local function release()
		for _, connection in dragging do
			connection:Disconnect()
		end
		table.clear(dragging)
	end
	bar.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		release()
		local from, start = input.Position, frame.Position
		table.insert(dragging, UserInputService.InputChanged:Connect(function(moved)
			if moved.UserInputType == Enum.UserInputType.MouseMovement then
				local by = moved.Position - from
				frame.Position = UDim2.fromOffset(
					math.clamp(start.X.Offset + by.X, 40 - P.Width, screen.X - 40),
					math.clamp(start.Y.Offset + by.Y, 0, screen.Y - 30)
				)
			end
		end))
		table.insert(dragging, UserInputService.InputEnded:Connect(function(ended)
			if ended.UserInputType == Enum.UserInputType.MouseButton1 then
				release()
			end
		end))
	end)
	gui.Destroying:Connect(release)

	local scroll = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 1, -26),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = P.White,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, frame)
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 14),
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 12),
	}, scroll)
	return gui, scroll
end

return Ui
