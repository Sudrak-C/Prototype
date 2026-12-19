--!strict
-- What the Survivor sees at a lever: HOLD E, the box with its progress, and the
-- timing check on a torn note above it. Only draws; LeverInput decides.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Widgets = require(script.Parent.Parent.Shop.Widgets)

local C = Config.Ui.Colors
local L = Config.Ui.Lever

local LeverView = {}

local prompt: Frame
local box: Frame
local title: TextLabel
local percent: TextLabel
local fill: Frame
local note: ImageLabel
local zone: Frame
local perfect: Frame
local needle: Frame
local hint: TextLabel

local function block(parent: Instance, color: Color3, z: number): Frame
	return Rough.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z,
	}, parent)
end

function LeverView.showPrompt(visible: boolean)
	prompt.Visible = visible
end

-- Whether a finger at this point (InputObject.Position) is on the prompt.
function LeverView.isOnPrompt(point: Vector3): boolean
	local at = Vector2.new(point.X, point.Y) - prompt.AbsolutePosition
	local size = prompt.AbsoluteSize
	return prompt.Visible and at.X >= 0 and at.Y >= 0 and at.X <= size.X and at.Y <= size.Y
end

-- `text` nil hides the box.
function LeverView.showProgress(text: string?, progress: number)
	box.Visible = text ~= nil
	if text then
		title.Text = text
		percent.Text = `{math.floor(progress * 100)}%`
		fill.Size = UDim2.fromScale(progress, 1)
	end
end

function LeverView.showCheck(check: Config.Check)
	zone.Position = UDim2.fromScale(check.ZoneFrom, 0)
	zone.Size = UDim2.fromScale(check.ZoneTo - check.ZoneFrom, 1)
	perfect.Position = UDim2.fromScale(check.PerfectFrom, 0)
	perfect.Size = UDim2.fromScale(check.PerfectTo - check.PerfectFrom, 1)
	needle.Position = UDim2.fromScale(0, 0.5)
	hint.Text = Config.Text.CheckHint
	note.Visible = true
end

-- 0 = the left end, 1 = the right end.
function LeverView.setNeedle(at: number)
	needle.Position = UDim2.fromScale(math.clamp(at, 0, 1), 0.5)
end

function LeverView.showVerdict(verdict: string)
	hint.Text = Config.Text.Verdicts[verdict] or ""
end

function LeverView.hideCheck()
	note.Visible = false
end

function LeverView.init(canvas: Frame)
	prompt = Widgets.panel(
		canvas,
		UDim2.new(0.5, -L.PromptWidth / 2, 1, -L.Bottom - L.PromptHeight),
		UDim2.fromOffset(L.PromptWidth, L.PromptHeight),
		C.Box,
		0.15
	)
	prompt.Name = "LeverPrompt"
	prompt.Active = false
	prompt.Visible = false
	Widgets.text(prompt, Config.Text.Prompt, L.TitleTextSize, C.Text)

	box = Widgets.panel(
		canvas,
		UDim2.new(0.5, -L.Width / 2, 1, -L.Bottom - L.Height),
		UDim2.fromOffset(L.Width, L.Height),
		C.Box,
		0.1
	)
	box.Name = "LeverBox"
	box.Active = false
	box.Visible = false
	title = Widgets.text(box, "", L.TitleTextSize, C.Text)
	title.Position = UDim2.fromOffset(L.Padding, 8)
	title.Size = UDim2.new(1, -L.Padding * 2, 0, L.TitleTextSize + 4)
	title.TextXAlignment = Enum.TextXAlignment.Left
	percent = title:Clone()
	percent.TextXAlignment = Enum.TextXAlignment.Right
	percent.TextColor3 = C.Dim
	percent.Parent = box
	local track = block(box, C.Track, Widgets.Z.Content)
	track.AnchorPoint = Vector2.new(0, 1)
	track.Position = UDim2.new(0, L.Padding, 1, -14)
	track.Size = UDim2.new(1, -L.Padding * 2, 0, L.BarHeight)
	fill = block(track, C.Progress, 1)

	note = Rough.new("ImageLabel", {
		Name = "LeverCheck",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -L.Bottom - L.Height - L.NoteGap),
		Size = UDim2.fromOffset(L.NoteWidth, L.NoteHeight),
		Rotation = -1,
		BackgroundTransparency = 1,
		Image = Config.Ui.Textures.Note,
		Visible = false,
	}, canvas)
	local bar = block(note, C.Track, 1)
	bar.Position = UDim2.new(0, 34, 0, 34)
	bar.Size = UDim2.new(1, -68, 0, L.CheckHeight)
	Rough.new("UIStroke", { Color = C.Ink, Thickness = 2 }, bar)
	zone = block(bar, C.Zone, 2)
	perfect = block(bar, C.Perfect, 3)
	needle = block(bar, C.Needle, 4)
	needle.AnchorPoint = Vector2.new(0.5, 0.5)
	needle.Size = UDim2.new(0, L.NeedleWidth, 1, L.NeedleOver * 2)
	Rough.new("UIStroke", { Color = C.Ink, Thickness = 1.5 }, needle)
	hint = Widgets.text(note, "", L.HintTextSize, C.Ink)
	hint.Position = UDim2.new(0, 0, 0, 34 + L.CheckHeight + L.NeedleOver + 2)
	hint.Size = UDim2.new(1, 0, 0, L.HintTextSize + 6)
end

return LeverView
