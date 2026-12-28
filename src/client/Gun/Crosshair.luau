--!strict
-- What's in the middle of the screen with a gun out, all of it plain flat white:
--   most guns   four short lines around a dot; only the dot while aiming
--   shotguns    four curved lines, one in each corner, around a dot. They're parts of one
--               circle: the real spread, drawn smaller by Ring.Size on every screen,
--               zoom and field of view. (The pellets land where they always did.)
--   a reload    a thin bar below, and the crosshair fades while the gun can't fire
--   a hit       a small X, bigger for a headshot, red for a kill
-- It opens and closes smoothly. Only what changed is written, and in whole pixels, so
-- everything stays sharp and the same size.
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
local all: Frame -- everything is in here; it has no size, so its corner is the middle
local moved = Vector2.zero -- pixels from the middle
local wasScreen = Vector2.zero
local lines: { { frame: Frame, way: Vector2 } } = {}
local dot: Frame
local rings: { { frame: Frame, stroke: UIStroke } } = {}
local marks: { { frame: Frame, way: Vector2 } } = {}
local track: Frame
local fill: Frame
local hitAt = -math.huge
local hitLook = H.Hit
local hitShown = false
-- Eased from frame to frame.
local shownGun: Config.Gun? = nil
local shown = 0 -- the spread, degrees
local fade = 0
local aimed = 0 -- 1 = the lines are gone
-- As last written.
local wasGap, wasRadius, wasDotFade, wasLineFade, wasReload = -1, -1, -1, -1, -1

local function box(parent: Instance, size: UDim2): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = HALF
	frame.Size = size
	frame.BackgroundColor3 = H.Color
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

local function round(frame: Frame)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = frame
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
	local middle = math.round((hitLook.Gap + hitLook.Length / 2) * size * math.sqrt(0.5))
	local length = math.round(hitLook.Length * size)
	for _, mark in marks do
		if not hitShown then
			mark.frame.BackgroundColor3 = hitLook.Color
			mark.frame.Visible = true
		end
		mark.frame.Size = UDim2.fromOffset(length, hitLook.Thickness)
		mark.frame.Position = UDim2.fromOffset(mark.way.X * middle, mark.way.Y * middle)
		mark.frame.BackgroundTransparency = transparency
	end
	hitShown = true
end

local function towards(value: number, goal: number, speed: number, dt: number): number
	local new = value + (goal - value) * (1 - math.exp(-speed * dt))
	return if math.abs(goal - new) < 0.005 then goal else new
end

-- How many pixels the circle that stands for this spread is wide to each side.
function Crosshair.radius(spread: number, fieldOfView: number, height: number): number
	local exact = height / 2 * math.tan(math.rad(spread)) / math.tan(math.rad(fieldOfView / 2))
	return math.max(math.round(exact * H.Ring.Size), H.Ring.Least)
end

-- How far from the middle the four lines start, in pixels.
function Crosshair.gap(gun: Config.Gun, spread: number): number
	local C = H.Cross
	return math.round(math.clamp(C.Rest + (spread - gun.Spread.Hip) * C.PerDegree, C.Least, C.Most))
end

local function drawRing(fieldOfView: number)
	local radius = Crosshair.radius(shown, fieldOfView, gui.AbsoluteSize.Y)
	if radius ~= wasRadius then
		wasRadius = radius
		-- (The stroke is around the frame. An even size, or it isn't exactly in the middle.)
		local size = (radius - H.Ring.Thickness) * 2
		for _, ring in rings do
			ring.frame.Size = UDim2.fromOffset(size, size)
		end
	end
end

local function drawLines(gun: Config.Gun)
	local gap = Crosshair.gap(gun, shown)
	if gap ~= wasGap then
		wasGap = gap
		for _, line in lines do
			line.frame.Position = UDim2.fromOffset(line.way.X * gap, line.way.Y * gap)
		end
	end
end

-- Every frame, with the gun that's out; nil = nothing to see. `spread` in degrees;
-- `reload` = how far it is, 0 to 1, or nil.
function Crosshair.update(gun: Config.Gun?, spread: number, blocked: boolean, reload: number?, aiming: boolean, dt: number)
	local visible = gun ~= nil and Quality.On.Hud
	if gui.Enabled ~= visible then
		gui.Enabled = visible
	end
	if not (gun and visible) then
		shownGun = nil
		return
	end
	local shotgun = gun.Pellets > 1
	local goalFade, goalAimed = if blocked then H.Blocked else 0, if aiming and not shotgun then 1 else 0
	if gun ~= shownGun then
		shownGun = gun
		shown, fade, aimed = spread, goalFade, goalAimed
		wasLineFade = -1
		for _, ring in rings do
			ring.frame.Visible = shotgun
		end
		local size = if shotgun then H.Ring.Dot else H.Dot
		dot.Size = UDim2.fromOffset(size, size)
	end
	shown = towards(shown, spread, if spread > shown then H.OpenSpeed else H.CloseSpeed, dt)
	fade = towards(fade, goalFade, H.FadeSpeed, dt)
	aimed = towards(aimed, goalAimed, H.FadeSpeed, dt)

	local camera = workspace.CurrentCamera
	if not shotgun then
		drawLines(gun)
	elseif camera then
		drawRing(camera.FieldOfView)
	end
	if fade ~= wasDotFade then
		wasDotFade = fade
		dot.BackgroundTransparency = fade
		for _, ring in rings do
			ring.stroke.Transparency = fade
		end
	end
	local lineFade = if shotgun then 1 else 1 - (1 - fade) * (1 - aimed)
	if lineFade ~= wasLineFade then
		wasLineFade = lineFade
		for _, line in lines do
			line.frame.Visible = lineFade < 1
			line.frame.BackgroundTransparency = lineFade
		end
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

-- A shot with this spread goes off right now: a shotgun's circle is never smaller than it,
-- even if it was still opening.
function Crosshair.shot(spread: number)
	if shownGun and shownGun.Pellets > 1 then
		shown = math.max(shown, spread)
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
-- the moment of a shot. In whole pixels, also on a screen with an odd number of them.
function Crosshair.stay(look: Vector3?)
	local camera = workspace.CurrentCamera
	local screen = gui.AbsoluteSize
	local to = Vector2.zero
	if look and camera and gui.Enabled and not camera.CFrame.LookVector:FuzzyEq(look, 1e-5) then
		to = Crosshair.place(look, camera.CFrame, camera.FieldOfView, screen.Y)
	end
	to = Vector2.new(math.round(to.X), math.round(to.Y))
	if to ~= moved or screen ~= wasScreen then
		moved, wasScreen = to, screen
		all.Position = UDim2.new(
			math.floor(screen.X / 2) / math.max(screen.X, 1),
			to.X,
			math.floor(screen.Y / 2) / math.max(screen.Y, 1),
			to.Y
		)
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

-- A round frame with only a stroke, of which a gradient hides all but the left and the right
-- end: two curved lines of the same circle, H.Ring.Degrees long each. Turned by `degrees`
-- they're in two opposite corners.
local function makeRing(degrees: number)
	local ring = box(all, UDim2.fromOffset(0, 0))
	ring.Name = "Ring"
	ring.BackgroundTransparency = 1
	ring.Rotation = degrees
	ring.Visible = false
	round(ring)
	local ringStroke = Instance.new("UIStroke")
	ringStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ringStroke.Color = H.Color
	ringStroke.Thickness = H.Ring.Thickness
	ringStroke.Parent = ring
	local from = 0.5 - math.sin(math.rad(H.Ring.Degrees / 2)) / 2
	local soft = 0.008 -- about a pixel, so the ends are as smooth as the rest
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90 -- from top to bottom
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(from - soft, 1),
		NumberSequenceKeypoint.new(from + soft, 0),
		NumberSequenceKeypoint.new(1 - from - soft, 0),
		NumberSequenceKeypoint.new(1 - from + soft, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = ringStroke
	table.insert(rings, { frame = ring, stroke = ringStroke })
end

function Crosshair.init()
	gui = Instance.new("ScreenGui")
	gui.Name = "GunCrosshair"
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.Enabled = false
	all = Instance.new("Frame")
	all.Position = MIDDLE
	all.Size = UDim2.fromOffset(0, 0)
	all.BackgroundTransparency = 1
	all.BorderSizePixel = 0
	all.Parent = gui

	local thick, long = H.Cross.Thickness, H.Cross.Length
	for _, way in { Vector2.new(1, 0), Vector2.new(-1, 0), Vector2.new(0, 1), Vector2.new(0, -1) } do
		local frame = box(all, if way.X ~= 0 then UDim2.fromOffset(long, thick) else UDim2.fromOffset(thick, long))
		frame.Name = "Line"
		frame.AnchorPoint = (Vector2.one - way) / 2 -- by its inner end: offsets are whole pixels
		table.insert(lines, { frame = frame, way = way })
	end
	makeRing(45)
	makeRing(-45)
	dot = box(all, UDim2.fromOffset(H.Dot, H.Dot))
	dot.Name = "Dot"
	for _, way in { Vector2.new(1, 1), Vector2.new(-1, 1), Vector2.new(1, -1), Vector2.new(-1, -1) } do
		local frame = box(all, UDim2.fromOffset(H.Hit.Length, H.Hit.Thickness))
		frame.Name = "Mark"
		frame.Rotation = if way.X == way.Y then 45 else -45
		frame.Visible = false
		round(frame) -- which also makes slanted edges smooth
		table.insert(marks, { frame = frame, way = way })
	end

	track = box(all, UDim2.fromOffset(bar.X, bar.Y))
	track.Name = "Reload"
	track.Position = UDim2.fromOffset(0, H.ReloadBar.Below)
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
