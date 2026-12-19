--!strict
-- Flat marks over places in the world: the open exit and the extraction point for
-- the Survivor and the Saviors, and pings for the Hunter. One that's off the
-- screen waits at the edge, with a diamond pointing the way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local Rough = require(script.Parent.Parent.Hud.Rough)
local State = require(script.Parent.State)

local C = Config.Ui.Colors
local L = Config.Ui.Marker

type Mark = {
	frame: Frame,
	ring: ImageLabel,
	dot: Frame,
	pointer: Frame,
	label: TextLabel,
	position: Vector3,
	title: string, -- above the distance; "" = no text
	size: number,
	radius: number, -- studs; > 0 = the ring is drawn as wide as that
	endsAt: number?, -- for pings
	seconds: number,
}

local Markers = {}

local canvas: Frame
local exits: { [string]: Mark } = {} -- by attribute name
local pings: { Mark } = {}

-- Where a point is on the screen, in shares of it, kept `margin` from the edges.
-- Also whether it's really off the screen, and its depth in studs.
function Markers.project(
	camera: CFrame,
	fieldOfView: number,
	aspect: number,
	point: Vector3,
	margin: number
): (number, number, boolean, number)
	local at = camera:PointToObjectSpace(point)
	local depth = -at.Z
	local tall = math.tan(math.rad(fieldOfView) / 2)
	-- From the middle: 1 = an edge of the screen.
	local divide = math.max(math.abs(depth), 0.01)
	local x = at.X / divide / (tall * aspect)
	local y = -at.Y / divide / tall
	local limit = 1 - margin * 2
	local largest = math.max(math.abs(x), math.abs(y))
	local off = depth <= 0 or largest > limit
	if off then
		if largest < 0.001 then
			x, y, largest = 0, 1, 1 -- exactly behind: at the bottom
		end
		x, y = x / largest * limit, y / largest * limit
	end
	return 0.5 + x / 2, 0.5 + y / 2, off, depth
end

local function makeMark(position: Vector3, title: string, color: Color3, size: number, radius: number): Mark
	local frame = Rough.holder(canvas, UDim2.fromOffset(size, size), nil, Vector2.new(0.5, 0.5))
	frame.Name = "RoundMark"
	local ring = Rough.new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Image = Config.Ui.Textures.Ring,
		ImageColor3 = color,
	}, frame)
	local function diamond(side: number): Frame
		return Rough.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(side, side),
			Rotation = 45,
			BackgroundColor3 = color,
			BorderSizePixel = 0,
		}, frame)
	end
	local label = Rough.text(frame, "", L.TextSize, color)
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 1, 0)
	label.Size = UDim2.fromOffset(180, L.TextSize * 2 + 4)
	label.TextYAlignment = Enum.TextYAlignment.Top
	Rough.new("UIStroke", { Color = C.Box, Thickness = 1.5 }, label)
	return {
		frame = frame,
		ring = ring,
		dot = diamond(size * 0.2),
		pointer = diamond(L.PointerSize),
		label = label,
		position = position,
		title = title,
		size = size,
		radius = radius,
		endsAt = nil,
		seconds = 0,
	}
end

local function place(mark: Mark, camera: Camera)
	local view = camera.ViewportSize
	local aspect = view.X / math.max(view.Y, 1)
	local x, y, off, depth = Markers.project(camera.CFrame, camera.FieldOfView, aspect, mark.position, L.Edge)
	mark.frame.Position = UDim2.fromScale(x, y)

	local size = mark.size
	if mark.radius > 0 and not off then
		-- The canvas is as tall as the screen, in layout pixels.
		local perStud = canvas.Size.Y.Scale * view.Y / (2 * math.tan(math.rad(camera.FieldOfView) / 2) * math.max(depth, 1))
		size = math.clamp(mark.radius * 2 * perStud, size, canvas.Size.Y.Scale * view.Y * 0.8)
	end
	mark.ring.Size = UDim2.fromOffset(size, size)
	mark.dot.Visible = mark.radius <= 0 or off

	mark.pointer.Visible = off
	if off then
		local angle = math.atan2((y - 0.5) / aspect, x - 0.5)
		local out = size / 2 + L.PointerSize
		mark.pointer.Position = UDim2.new(0.5, math.cos(angle) * out, 0.5, math.sin(angle) * out)
	end
	local distance = (camera.Focus.Position - mark.position).Magnitude
	if mark.title ~= "" then
		mark.label.Text = `{mark.title}\n{string.format(Config.Text.Distance, math.round(distance))}`
	end
end

local function setAlpha(mark: Mark, transparency: number)
	mark.ring.ImageTransparency = transparency
	mark.dot.BackgroundTransparency = transparency
	mark.pointer.BackgroundTransparency = transparency
end

local function showExit(attribute: string, title: string)
	local position = ReplicatedStorage:GetAttribute(attribute)
	local wanted = typeof(position) == "Vector3" and State.isPlaying() and State.isSaviorSide()
	local mark = exits[attribute]
	if wanted and not mark then
		exits[attribute] = makeMark(position :: Vector3, title, C.Marker, L.Size, 0)
	elseif mark and not wanted then
		mark.frame:Destroy()
		exits[attribute] = nil
	end
end

function Markers.ping(kind: string, position: Vector3)
	local settings = Config.Pings[kind]
	if settings then
		local mark = makeMark(position, "", C.Ping, L.PingSize, settings.Radius)
		mark.endsAt = LocalState.now() + settings.Seconds
		mark.seconds = settings.Seconds
		table.insert(pings, mark)
	end
end

-- Every frame.
function Markers.update()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	showExit("ExitPosition", Config.Text.Exit)
	showExit("ExtractionPosition", Config.Text.Extraction)
	for _, mark in exits do
		place(mark, camera)
	end
	for i = #pings, 1, -1 do
		local mark = pings[i]
		local left = (mark.endsAt or 0) - LocalState.now()
		if left <= 0 or not State.isPlaying() then
			mark.frame:Destroy()
			table.remove(pings, i)
		else
			place(mark, camera)
			setAlpha(mark, 1 - math.clamp(left / (mark.seconds * L.FadeShare), 0, 1))
		end
	end
end

function Markers.init(hudCanvas: Frame)
	canvas = hudCanvas
end

return Markers
