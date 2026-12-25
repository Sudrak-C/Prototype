--!strict
-- What's in the middle of the screen with a gun out: four plain white lines that open
-- with the spread, the hit marker (bigger for a headshot), and the thin bar of a reload.
-- White with a hard black outline. GunConfig.Hud.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GunConfig"))

local H = Config.Hud
local MIDDLE = UDim2.fromScale(0.5, 0.5)
local HALF = Vector2.new(0.5, 0.5)

local Crosshair = {}

local gui: ScreenGui
local lines: { { frame: Frame, way: Vector2 } } = {}
local dot: Frame
local marks: { { frame: Frame, way: Vector2 } } = {}
local track: Frame
local fill: Frame
local hitUntil, hitSeconds = 0, 1

local function box(parent: Instance, size: UDim2): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = HALF
	frame.Position = MIDDLE
	frame.Size = size
	frame.BackgroundColor3 = H.Color
	frame.BorderSizePixel = 0
	local outline = Instance.new("UIStroke")
	outline.Color = H.Outline
	outline.Thickness = 1
	outline.LineJoinMode = Enum.LineJoinMode.Miter
	outline.Parent = frame
	frame.Parent = parent
	return frame
end

local function fade(frame: Frame, transparency: number)
	frame.BackgroundTransparency = transparency
	local outline = frame:FindFirstChildOfClass("UIStroke")
	if outline then
		outline.Transparency = transparency
	end
end

-- Every frame. `spread` in degrees; `reload` = how far it is, 0 to 1, or nil.
function Crosshair.update(visible: boolean, spread: number, blocked: boolean, reload: number?)
	gui.Enabled = visible
	if not visible then
		return
	end
	local camera = workspace.CurrentCamera
	local gap = H.MinGap
	if camera then
		local half = camera.ViewportSize.Y / 2
		gap = math.max(gap, half * math.tan(math.rad(spread)) / math.tan(math.rad(camera.FieldOfView / 2)))
	end
	local transparency = if blocked then H.Blocked else 0
	local middle = gap + H.Line.Y / 2
	for _, line in lines do
		line.frame.Position = MIDDLE + UDim2.fromOffset(line.way.X * middle, line.way.Y * middle)
		fade(line.frame, transparency)
	end
	fade(dot, transparency)

	local left = hitUntil - os.clock()
	for _, mark in marks do
		mark.frame.Visible = left > 0
		-- Clear at first, gone at the end.
		fade(mark.frame, math.clamp(1 - left / hitSeconds * 2, 0, 1))
	end

	track.Visible = reload ~= nil
	fill.Size = UDim2.fromScale(math.clamp(reload or 0, 0, 1), 1)
end

-- The server says this shot hit someone.
function Crosshair.hit(head: boolean)
	local look = if head then H.HeadHit else H.Hit
	hitUntil, hitSeconds = os.clock() + look.Seconds, look.Seconds
	local middle = look.Gap + look.Length / 2
	for _, mark in marks do
		mark.frame.Size = UDim2.fromOffset(look.Length, look.Thickness)
		mark.frame.Position = MIDDLE + UDim2.fromOffset(mark.way.X * middle, mark.way.Y * middle)
	end
end

function Crosshair.init()
	gui = Instance.new("ScreenGui")
	gui.Name = "GunCrosshair"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Enabled = false

	for _, way in { Vector2.new(1, 0), Vector2.new(-1, 0), Vector2.new(0, 1), Vector2.new(0, -1) } do
		local size = if way.X ~= 0 then UDim2.fromOffset(H.Line.Y, H.Line.X) else UDim2.fromOffset(H.Line.X, H.Line.Y)
		table.insert(lines, { frame = box(gui, size), way = way })
	end
	dot = box(gui, UDim2.fromOffset(H.Dot, H.Dot))
	local slant = math.sqrt(0.5)
	for _, way in { Vector2.new(1, 1), Vector2.new(-1, 1), Vector2.new(1, -1), Vector2.new(-1, -1) } do
		local frame = box(gui, UDim2.fromOffset(H.Hit.Length, H.Hit.Thickness))
		frame.Rotation = if way.X == way.Y then 45 else -45
		frame.Visible = false
		table.insert(marks, { frame = frame, way = way * slant })
	end

	local bar = H.ReloadBar
	track = box(gui, UDim2.fromOffset(bar.Size.X, bar.Size.Y))
	track.Position = MIDDLE + UDim2.fromOffset(0, bar.Below)
	track.BackgroundColor3 = H.Outline
	track.BackgroundTransparency = bar.TrackTransparency
	track.Visible = false
	fill = Instance.new("Frame")
	fill.BackgroundColor3 = H.Color
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = track

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return Crosshair
