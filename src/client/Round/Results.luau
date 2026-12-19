--!strict
-- The results screen: who won, and a line per player with their stats and the
-- money they got. Counts as a menu (MenuChrome): the HUD is hidden and attacks
-- are off while it's up.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig"))
local HudRoot = require(script.Parent.Parent.Hud.HudRoot)
local MenuChrome = require(script.Parent.Parent.MenuChrome)
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Parent.Shop.Motion)
local Widgets = require(script.Parent.Parent.Shop.Widgets)

local C = Config.Ui.Colors
local L = Config.Ui.Results
local T = Config.Text

local Results = {}

local NAME = "RoundResults"
local DISPLAY_ORDER = 60 -- over the menus, under the roll screen
local PADDING = 18

local canvas: Frame
local page: Frame? = nil

local function columnText(row: Config.ResultRow, key: string): string
	if key == "Role" then
		return T.Roles[row.Role] or row.Role
	elseif key == "Entity" then
		return if row.Entity == "" then T.OwnAvatar else row.Entity
	elseif key == "Alive" then
		return string.format("%d:%02d", row.Alive // 60, row.Alive % 60)
	elseif key == "Earned" then
		return Widgets.money(row.Earned)
	end
	return tostring((row :: any)[key])
end

-- One line of cells; `cell(column)` gives each one's text and colour.
local function makeLine(parent: Instance, y: number, height: number, size: number, cell: (key: string, title: string) -> (string, Color3))
	local x = 0
	for _, column in L.Columns do
		local text, color = cell(column.Key, column.Title)
		local label = Widgets.text(parent, text, size, color)
		label.Position = UDim2.new(x, 10, 0, y)
		label.Size = UDim2.new(column.Width, -20, 0, height)
		label.TextXAlignment = if column.Left then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		x += column.Width
	end
end

local function build(data: Config.ResultsData): Frame
	local new = Rough.holder(canvas, UDim2.fromScale(1, 1))
	new.Name = "Page"
	local dim = Rough.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = L.Dim,
		BorderSizePixel = 0,
		Active = true,
		ZIndex = 0,
	}, new)
	Widgets.smoke(dim)

	local heading = Rough.holder(
		new,
		UDim2.fromOffset(L.HeadingWidth, L.HeadingHeight),
		UDim2.fromScale(0.5, 0.09),
		Vector2.new(0.5, 0)
	)
	heading.Name = "Heading"
	Widgets.texture(heading, "Brush", C.Border, Widgets.Z.Brush)
	local title = Widgets.text(heading, T.Outcomes[data.Outcome] or data.Outcome, L.HeadingTextSize, C.Ink)
	title.FontFace = Font.new(title.FontFace.Family, Enum.FontWeight.Bold)

	local winner = Config.Winners[data.Outcome]
	local line = if winner == "Hunter" then T.HunterWins elseif winner == "Saviors" then T.SaviorsWin else T.NobodyWins
	local accent = if winner == "Hunter" then C.Roles.Hunter elseif winner == "Saviors" then C.Roles.Protector else C.Dim
	local sub = Widgets.text(new, line, L.SubTextSize, C.Text)
	sub.AnchorPoint = Vector2.new(0.5, 0)
	sub.Position = UDim2.new(0.5, 0, 0.09, L.HeadingHeight + 14)
	sub.Size = UDim2.fromOffset(L.HeadingWidth, L.SubTextSize + 6)
	Rough.new("Frame", { -- the only bit of the side's colour
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.09, L.HeadingHeight + 14 + L.SubTextSize + 12),
		Size = UDim2.fromOffset(120, 3),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
	}, new)

	local rowsTop = PADDING + L.HeaderTextSize + 14
	local height = rowsTop + #data.Rows * L.RowHeight + PADDING
	local top = L.HeadingHeight + 14 + L.SubTextSize + 34
	local box = Widgets.panel(
		new,
		UDim2.new(0.5, -L.Width / 2, 0.09, top),
		UDim2.fromOffset(L.Width, height),
		C.Box,
		0.1
	)
	box.Name = "Rows"
	local inside = Rough.holder(box, UDim2.new(1, -PADDING * 2, 1, 0), UDim2.fromOffset(PADDING, 0))
	inside.ZIndex = Widgets.Z.Content
	makeLine(inside, PADDING, L.HeaderTextSize + 4, L.HeaderTextSize, function(_, header)
		return header, C.Dim
	end)
	for i, row in data.Rows do
		local own = row.UserId == Players.LocalPlayer.UserId
		local strip = Rough.new("Frame", {
			Name = "Row" .. i,
			Position = UDim2.fromOffset(0, rowsTop + (i - 1) * L.RowHeight),
			Size = UDim2.new(1, 0, 0, L.RowHeight),
			BackgroundColor3 = if own then C.OwnRow else C.Row,
			BackgroundTransparency = if own or i % 2 == 1 then 0 else 1,
			BorderSizePixel = 0,
			ZIndex = Widgets.Z.Content,
		}, inside)
		makeLine(strip, 0, L.RowHeight, L.RowTextSize, function(key)
			local color = if key == "Role"
				then (C.Roles :: any)[row.Role] or C.Text
				elseif key == "Earned" and not row.Won then C.Dim
				else C.Text
			return columnText(row, key), color
		end)
	end

	Motion.slideIn(heading, Vector2.new(0, -40), 0.35, Enum.EasingStyle.Quart)
	return new
end

function Results.hide()
	local old = page
	if old then
		page = nil
		old:Destroy()
		;(canvas.Parent :: ScreenGui).Enabled = false
		MenuChrome.leave(NAME)
	end
end

function Results.show(data: Config.ResultsData)
	Results.hide()
	MenuChrome.closeOthers(NAME)
	page = build(data)
	;(canvas.Parent :: ScreenGui).Enabled = true
	MenuChrome.enter(NAME, Results.hide)
end

function Results.init()
	canvas = HudRoot.makeCanvas(NAME, DISPLAY_ORDER)
	;(canvas.Parent :: ScreenGui).Enabled = false
end

return Results
