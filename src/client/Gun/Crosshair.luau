--!strict
-- What's in the middle of the screen with a gun out: four plain white lines that open
-- with the spread, only a tiny dot while aiming, or the thin bar of a reload; and the hit
-- marker, a small X (bigger for a headshot). White with a hard black outline, red for a
-- kill. Only what changed is written.
-- The middle is that of the whole screen, top bar and notches included, because that's
-- where the camera looks. While a shot shakes the view, it stays on what's aimed at.
-- GunConfig.Hud.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GunConfig"))
local Quality = require(Shared:WaitForChild("GunQuality"))

local H = Config.Hud
local bar = H.ReloadBar.Size
local MIDDLE = UDim2.fromScale(0.5, 0.5)
local HALF = Vector2.new(0.5, 0.5)

local Crosshair = {}

local gui: ScreenGui
local all: Frame -- everything is in here
local moved = Vector2.zero -- pixels from the middle
local lines: { { frame: Frame, way: Vector2, outline: UIStroke } } = {}
local dot: Frame
local dotOutline: UIStroke
local marks: { { frame: Frame, way: Vector2, outline: UIStroke } } = {}
local track: Frame
local fill: Frame
local hitAt = -math.huge
local hitLook = H.Hit
local hitShown = false
-- As last written.
local wasMiddle, wasFade, wasReload = -1, -1, -1
local wasLines, wasDot = true, true

local function box(parent: Instance, size: UDim2): (Frame, UIStroke)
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
	return frame, outline
end

-- Pops in too big, snaps to its size, and fades.
local function drawHit()
	local age = os.clock() - hitAt
	if age >= hitLook.Seconds then
		if hitShown then
			hitShown = false
			for _, mark in marks do
				mark.frame.Visible = false
			end
		end
		return
	end
	local pop = math.clamp(age / H.PopSeconds, 0, 1)
	local size = hitLook.Pop + (1 - hitLook.Pop) * pop
	local transparency = math.clamp(age / hitLook.Seconds * 2 - 1, 0, 1)
	local middle = (hitLook.Gap + hitLook.Length / 2) * size
	for _, mark in marks do
		if not hitShown then
			mark.frame.BackgroundColor3 = hitLook.Color
			mark.frame.Visible = true
		end
		mark.frame.Size = UDim2.fromOffset(hitLook.Length * size, hitLook.Thickness)
		mark.frame.Position = MIDDLE + UDim2.fromOffset(mark.way.X * middle, mark.way.Y * middle)
		mark.frame.BackgroundTransparency = transparency
		mark.outline.Transparency = transparency
	end
	hitShown = true
end

-- Every frame. `spread` in degrees; `reload` = how far it is, 0 to 1, or nil.
function Crosshair.update(visible: boolean, spread: number, blocked: boolean, reload: number?, aiming: boolean?)
	visible = visible and Quality.On.Hud
	if gui.Enabled ~= visible then
		gui.Enabled = visible
	end
	if not visible then
		return
	end
	local showsDot = reload == nil
	local showsLines = showsDot and not aiming
	if showsLines ~= wasLines then
		wasLines = showsLines
		for _, line in lines do
			line.frame.Visible = showsLines
		end
	end
	if showsDot ~= wasDot then
		wasDot = showsDot
		dot.Visible = showsDot
	end
	local camera = workspace.CurrentCamera
	local gap = H.MinGap
	if camera and showsLines then
		local half = gui.AbsoluteSize.Y / 2
		gap = math.max(gap, half * math.tan(math.rad(spread)) / math.tan(math.rad(camera.FieldOfView / 2)))
	end
	local transparency = if blocked then H.Blocked else 0
	local middle = math.round(gap * 2) / 2 + H.Line.Y / 2 -- half pixels
	if middle ~= wasMiddle then
		wasMiddle = middle
		for _, line in lines do
			line.frame.Position = MIDDLE + UDim2.fromOffset(line.way.X * middle, line.way.Y * middle)
		end
	end
	if transparency ~= wasFade then
		wasFade = transparency
		for _, line in lines do
			line.frame.BackgroundTransparency = transparency
			line.outline.Transparency = transparency
		end
		dot.BackgroundTransparency = transparency
		dotOutline.Transparency = transparency
	end
	drawHit()

	local share = if reload then math.clamp(math.round(reload * bar.X) / bar.X, 0, 1) else -1 -- whole pixels
	if share ~= wasReload then
		if (share < 0) ~= (wasReload < 0) then
			track.Visible = share >= 0
		end
		wasReload = share
		fill.Size = UDim2.fromScale(math.max(share, 0), 1)
	end
end

-- Where this direction is on the screen, in pixels from its middle.
function Crosshair.place(look: Vector3, camera: CFrame, fieldOfView: number, height: number): Vector2
	local way = camera:VectorToObjectSpace(look)
	if way.Z > -0.1 then
		return Vector2.zero
	end
	local scale = height / 2 / math.tan(math.rad(fieldOfView / 2)) / -way.Z
	return Vector2.new(way.X * scale, -way.Y * scale)
end

-- Every frame: keeps it all on this direction, which is the middle of the screen but for
-- the moment of a shot.
function Crosshair.stay(look: Vector3?)
	local camera = workspace.CurrentCamera
	local to = Vector2.zero
	if look and camera and gui.Enabled and not camera.CFrame.LookVector:FuzzyEq(look, 1e-5) then
		to = Crosshair.place(look, camera.CFrame, camera.FieldOfView, gui.AbsoluteSize.Y)
	end
	if to ~= moved then
		moved = to
		all.Position = MIDDLE + UDim2.fromOffset(to.X, to.Y)
	end
end

-- The server says this shot hit someone: "Hit", "Head" or "Kill". A stronger one isn't
-- cut short by a weaker one.
function Crosshair.hit(kind: string)
	local look = if kind == "Kill" then H.KillHit elseif kind == "Head" then H.HeadHit else H.Hit
	local now = os.clock()
	if now - hitAt < hitLook.Seconds * 0.6 and look.Length < hitLook.Length then
		return
	end
	hitAt, hitLook, hitShown = now, look, false
end

function Crosshair.init()
	gui = Instance.new("ScreenGui")
	gui.Name = "GunCrosshair"
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.Enabled = false
	all = Instance.new("Frame")
	all.AnchorPoint = HALF
	all.Position = MIDDLE
	all.Size = UDim2.fromScale(1, 1)
	all.BackgroundTransparency = 1
	all.Parent = gui

	for _, way in { Vector2.new(1, 0), Vector2.new(-1, 0), Vector2.new(0, 1), Vector2.new(0, -1) } do
		local size = if way.X ~= 0 then UDim2.fromOffset(H.Line.Y, H.Line.X) else UDim2.fromOffset(H.Line.X, H.Line.Y)
		local frame, outline = box(all, size)
		table.insert(lines, { frame = frame, way = way, outline = outline })
	end
	dot, dotOutline = box(all, UDim2.fromOffset(H.Dot, H.Dot))
	local slant = math.sqrt(0.5)
	for _, way in { Vector2.new(1, 1), Vector2.new(-1, 1), Vector2.new(1, -1), Vector2.new(-1, -1) } do
		local frame, outline = box(all, UDim2.fromOffset(H.Hit.Length, H.Hit.Thickness))
		frame.Rotation = if way.X == way.Y then 45 else -45
		frame.Visible = false
		table.insert(marks, { frame = frame, way = way * slant, outline = outline })
	end

	track = box(all, UDim2.fromOffset(bar.X, bar.Y))
	track.BackgroundColor3 = H.Outline
	track.BackgroundTransparency = H.ReloadBar.TrackTransparency
	track.Visible = false
	fill = Instance.new("Frame")
	fill.BackgroundColor3 = H.Color
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = track

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return Crosshair
