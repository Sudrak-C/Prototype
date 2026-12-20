--!strict
-- Flat marks over places in the world: the open exit for the Survivor and the
-- Saviors, and pings for the Hunter. One that's off the screen waits at the edge,
-- with a diamond pointing the way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local Rough = require(script.Parent.Parent.Hud.Rough)
local State = require(script.Parent.State)

local C = Config.Ui.Colors
local L = Config.Ui.Marker

type Mark = {
	frame: Frame,
	shapes: { { object: any, property: string } }, -- what fades, with what fades it
	pointer: Frame,
	label: TextLabel,
	position: Vector3,
	title: string, -- above the distance; "" = no text
	size: number,
}

type Ping = {
	mark: Mark,
	endsAt: number,
	fadeSeconds: number, -- at the end; 0 = it stays as it is
	transparency: number, -- at its clearest
}

local Markers = {}

local canvas: Frame
local exit: Mark? = nil
local pings: { Ping } = {}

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

-- `line` nil = the stamped ring, else a plain ring that thick. `dot` = in its middle.
local function makeMark(position: Vector3, title: string, color: Color3, size: number, line: number?, dot: boolean): Mark
	local frame = Rough.holder(canvas, UDim2.fromOffset(size, size), nil, Vector2.new(0.5, 0.5))
	frame.Name = "RoundMark"
	local shapes = {}
	if line then
		local ring = Rough.holder(frame, UDim2.fromScale(1, 1))
		ring.Name = "Ring"
		Rough.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, ring)
		local stroke = Rough.new("UIStroke", { Color = color, Thickness = line }, ring)
		table.insert(shapes, { object = stroke, property = "Transparency" })
	else
		Rough.new("ImageLabel", {
			Name = "Ring",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Config.Ui.Textures.Ring,
			ImageColor3 = color,
		}, frame)
	end
	local function diamond(side: number): Frame
		local new = Rough.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(side, side),
			Rotation = 45,
			BackgroundColor3 = color,
			BorderSizePixel = 0,
		}, frame)
		table.insert(shapes, { object = new, property = "BackgroundTransparency" })
		return new
	end
	if dot then
		diamond(size * 0.2)
	end
	local label = Rough.text(frame, "", L.TextSize, color)
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 1, 0)
	label.Size = UDim2.fromOffset(180, L.TextSize * 2 + 4)
	label.TextYAlignment = Enum.TextYAlignment.Top
	Rough.new("UIStroke", { Color = C.Box, Thickness = 1.5 }, label)
	return {
		frame = frame,
		shapes = shapes,
		pointer = diamond(L.PointerSize),
		label = label,
		position = position,
		title = title,
		size = size,
	}
end

local function place(mark: Mark, camera: Camera)
	local view = camera.ViewportSize
	local aspect = view.X / math.max(view.Y, 1)
	local x, y, off = Markers.project(camera.CFrame, camera.FieldOfView, aspect, mark.position, L.Edge)
	mark.frame.Position = UDim2.fromScale(x, y)

	mark.pointer.Visible = off
	if off then
		local angle = math.atan2((y - 0.5) / aspect, x - 0.5)
		local out = mark.size / 2 + L.PointerSize
		mark.pointer.Position = UDim2.new(0.5, math.cos(angle) * out, 0.5, math.sin(angle) * out)
	end
	local distance = (camera.Focus.Position - mark.position).Magnitude
	if mark.title ~= "" then
		mark.label.Text = `{mark.title}\n{string.format(Config.Text.Distance, math.round(distance))}`
	end
end

local function showExit()
	local position = ReplicatedStorage:GetAttribute("ExitPosition")
	local wanted = typeof(position) == "Vector3" and State.isPlaying() and State.isSaviorSide()
	if wanted and not exit then
		exit = makeMark(position :: Vector3, Config.Text.Exit, C.Marker, L.Size, nil, true)
	elseif exit and not wanted then
		exit.frame:Destroy()
		exit = nil
	end
end

-- `seconds` if the server gives it another time than its own.
function Markers.ping(kind: string, position: Vector3, seconds: number?)
	local settings = Config.Pings[kind]
	if not settings then
		return
	end
	local gate = kind == "Gate"
	local lasts = seconds or settings.Seconds
	table.insert(pings, {
		mark = makeMark(
			position,
			if gate then Config.Text.Gate else "",
			C.Ping,
			settings.Size,
			settings.Thickness,
			settings.Radius <= 0
		),
		endsAt = LocalState.now() + lasts,
		fadeSeconds = if gate then 0 else lasts * L.FadeShare,
		transparency = settings.Transparency,
	})
end

-- Every frame.
function Markers.update()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	showExit()
	if exit then
		place(exit, camera)
	end
	for i = #pings, 1, -1 do
		local ping = pings[i]
		local left = ping.endsAt - LocalState.now()
		if left <= 0 or not State.isPlaying() then
			ping.mark.frame:Destroy()
			table.remove(pings, i)
		else
			place(ping.mark, camera)
			local opacity = if ping.fadeSeconds > 0 then math.min(left / ping.fadeSeconds, 1) else 1
			for _, shape in ping.mark.shapes do
				shape.object[shape.property] = 1 - (1 - ping.transparency) * opacity
			end
		end
	end
end

function Markers.init(hudCanvas: Frame)
	canvas = hudCanvas
end

return Markers
