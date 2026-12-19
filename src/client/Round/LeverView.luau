--!strict
-- What the Survivor sees at a lever: HOLD E, then one bar with the lever's name,
-- its progress and, on the same bar, the timing checks: a green zone, the
-- perfect part in it and the needle. Only draws; LeverInput decides.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig"))
local Rough = require(script.Parent.Parent.Hud.Rough)
local Motion = require(script.Parent.Parent.Shop.Motion)
local Widgets = require(script.Parent.Parent.Shop.Widgets)

local C = Config.Ui.Colors
local L = Config.Ui.Lever

local LeverView = {}

-- Layers on the bar.
local Z = { Fill = 1, Zone = 2, Perfect = 3, Text = 4, Border = 5, Needle = 6 }

local prompt: Frame
local box: Frame
local title: TextLabel
local percent: TextLabel
local fill: Frame
local check: Frame -- the zone, the needle and the tag
local zone: Frame
local perfect: Frame
local needle: Frame
local tag: TextLabel

local shown = 0 -- the progress the fill is at; it follows the real one

local function block(parent: Instance, color: Color3, z: number): Frame
	return Rough.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z,
	}, parent)
end

-- Light text with a hard dark outline, so it reads on the fill and off it.
local function outlined(parent: Instance, size: number, z: number): TextLabel
	local label = Widgets.text(parent, "", size, C.Text)
	label.FontFace = Font.new(label.FontFace.Family, Enum.FontWeight.Bold)
	label.ZIndex = z
	Rough.new("UIStroke", { Color = C.Ink, Thickness = L.TextStroke }, label)
	return label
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

-- Every frame. `text` nil hides the bar; `progress` nil = no lever, only a test.
function LeverView.showProgress(text: string?, progress: number?, dt: number)
	if not text then
		box.Visible = false
		return
	end
	local goal = progress or 0
	if box.Visible then
		shown += (goal - shown) * math.min(dt / L.SmoothTime, 1)
	else
		shown = goal
		box.Visible = true
	end
	title.Text = text
	percent.Text = if progress then `{math.floor(progress * 100)}%` else ""
	fill.Size = UDim2.fromScale(shown, 1)
end

function LeverView.showCheck(new: Config.Check)
	zone.Position = UDim2.fromScale(new.ZoneFrom, 0)
	zone.Size = UDim2.fromScale(new.ZoneTo - new.ZoneFrom, 1)
	perfect.Position = UDim2.fromScale(new.PerfectFrom, 0)
	perfect.Size = UDim2.fromScale(new.PerfectTo - new.PerfectFrom, 1)
	needle.Position = UDim2.fromScale(0, 0.5)
	local keys = Config.Text.PressKeys
	local input = UserInputService.PreferredInput
	tag.Text = if input == Enum.PreferredInput.Gamepad
		then keys.Gamepad
		elseif input == Enum.PreferredInput.Touch then keys.Touch
		else keys.Keyboard
	tag.Position = UDim2.new((new.ZoneFrom + new.ZoneTo) / 2, 0, 0, -L.Border - L.TagGap)
	check.Visible = true
end

-- 0 = the left end, 1 = the right end.
function LeverView.setNeedle(at: number)
	needle.Position = UDim2.fromScale(math.clamp(at, 0, 1), 0.5)
end

function LeverView.showVerdict(verdict: string)
	tag.Text = Config.Text.Verdicts[verdict] or ""
	if verdict == "Miss" then
		Motion.shake(box, L.MissShake, L.MissShakeTime, L.MissShakeSteps)
		return
	end
	Motion.punch(box, if verdict == "Perfect" then L.PerfectPunch else L.GoodPunch, L.PunchTime)
	fill.BackgroundColor3 = C.ProgressFlash
	Motion.tween(fill, L.FlashTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { BackgroundColor3 = C.Progress })
end

function LeverView.hideCheck()
	check.Visible = false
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
	Widgets.text(prompt, Config.Text.Prompt, L.PromptTextSize, C.Text)

	-- Anchored in its middle, for the punch and the shake.
	box = block(canvas, C.Box, Widgets.Z.Content)
	box.Name = "LeverBar"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.new(0.5, 0, 1, -L.Bottom - L.Height / 2)
	box.Size = UDim2.fromOffset(L.Width, L.Height)
	box.Visible = false
	Widgets.texture(box, "Double", C.Border, Z.Border)

	local track = block(box, C.Track, Z.Fill)
	track.Position = UDim2.fromOffset(L.Border, L.Border)
	track.Size = UDim2.new(1, -L.Border * 2, 1, -L.Border * 2)
	fill = block(track, C.Progress, Z.Fill)
	fill.Size = UDim2.fromScale(0, 1)

	title = outlined(box, L.TextSize, Z.Text)
	title.Position = UDim2.fromOffset(L.TextInset, 0)
	title.Size = UDim2.new(1, -L.TextInset * 2, 1, 0)
	title.TextXAlignment = Enum.TextXAlignment.Left
	percent = outlined(box, L.TextSize, Z.Text)
	percent.Position = title.Position
	percent.Size = title.Size
	percent.TextXAlignment = Enum.TextXAlignment.Right

	-- As big as the track, over it.
	check = Rough.holder(box, track.Size, track.Position)
	check.Name = "Check"
	check.ZIndex = Z.Needle
	check.Visible = false
	zone = block(check, C.Zone, Z.Zone)
	Rough.new("UIStroke", { Color = C.Ink, Thickness = 2 }, zone)
	perfect = block(check, C.Perfect, Z.Perfect)
	needle = block(check, C.Needle, Z.Needle)
	needle.AnchorPoint = Vector2.new(0.5, 0.5)
	needle.Size = UDim2.new(0, L.NeedleWidth, 1, (L.Border + L.NeedleOver) * 2)
	Rough.new("UIStroke", { Color = C.Ink, Thickness = 2 }, needle)
	tag = outlined(check, L.TagTextSize, Z.Text)
	tag.AnchorPoint = Vector2.new(0.5, 1)
	tag.Size = UDim2.fromOffset(140, L.TagTextSize + 4)
end

return LeverView
