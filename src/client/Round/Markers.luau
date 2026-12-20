--!strict
-- Flat marks over places in the world: the heli for the Survivor and the Saviors,
-- the open exit for whoever it's revealed to (RoundService.revealGateTo), pings and
-- the gates for the Hunter. They're all the same thing (makeMark, place) with
-- another Look: one that's off the screen waits at the edge, with a diamond
-- pointing the way.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig"))
local LocalState = require(script.Parent.Parent.LocalState)
local Rough = require(script.Parent.Parent.Hud.Rough)
local State = require(script.Parent.State)

local C = Config.Ui.Colors
local L = Config.Ui.Marker

type Look = {
	image: string,
	color: Color3, -- of the image, the dot, the diamond and the text
	size: number,
	dot: boolean, -- in its middle
	title: string, -- over the distance; "" = no text
}

type Mark = {
	frame: Frame,
	shapes: { { object: any, property: string } }, -- what fades, with what fades it
	pointer: Frame,
	label: TextLabel,
	position: Vector3,
	look: Look,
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
local revealed: { position: Vector3, endsAt: number }? = nil -- the exit
local heli: Mark? = nil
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

local function makeMark(position: Vector3, look: Look): Mark
	local frame = Rough.holder(canvas, UDim2.fromOffset(look.size, look.size), nil, Vector2.new(0.5, 0.5))
	frame.Name = "RoundMark"
	local image = Rough.new("ImageLabel", {
		Name = "Image",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = look.image,
		ImageColor3 = look.color,
	}, frame)
	local shapes = { { object = image, property = "ImageTransparency" } }
	local function diamond(side: number): Frame
		local new = Rough.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(side, side),
			Rotation = 45,
			BackgroundColor3 = look.color,
			BorderSizePixel = 0,
		}, frame)
		table.insert(shapes, { object = new, property = "BackgroundTransparency" })
		return new
	end
	if look.dot then
		diamond(look.size * 0.2)
	end
	local label = Rough.text(frame, "", L.TextSize, look.color)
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
		look = look,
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
		local out = mark.look.size / 2 + L.PointerSize
		mark.pointer.Position = UDim2.new(0.5, math.cos(angle) * out, 0.5, math.sin(angle) * out)
	end
	local distance = (camera.Focus.Position - mark.position).Magnitude
	if mark.look.title ~= "" then
		mark.label.Text = `{mark.look.title}\n{string.format(Config.Text.Distance, math.round(distance))}`
	end
end

local EXIT: Look = {
	image = Config.Ui.Textures.Ring,
	color = C.Marker,
	size = L.ExitSize,
	dot = true,
	title = Config.Text.Exit,
}
local HELI: Look = {
	image = Config.Ui.Textures.Heli,
	color = Color3.new(1, 1, 1), -- as it is
	size = L.HeliSize,
	dot = false,
	title = Config.Text.Heli,
}

-- Where the heli is now, if there is one this player may know of.
local function heliPosition(): Vector3?
	if not State.isSaviorSide() then
		return nil
	end
	for _, object in CollectionService:GetTagged(Config.Map.HeliTag) do
		if object:IsA("PVInstance") and object:IsDescendantOf(workspace) then
			local body = if object:IsA("Model") then object.PrimaryPart else nil
			return if body then body.Position else object:GetPivot().Position
		end
	end
	return nil
end

local function exitPosition(): Vector3?
	if revealed and (not State.isPlaying() or LocalState.now() >= revealed.endsAt) then
		revealed = nil
	end
	return if revealed then revealed.position else nil
end

-- The open gate, for `seconds` or until the round ends.
function Markers.showExit(position: Vector3, seconds: number?)
	revealed = { position = position, endsAt = LocalState.now() + (seconds or math.huge) }
end

-- A mark for as long as there's a `position`, while the round runs.
-- Returns the mark, made, moved or removed.
local function follow(mark: Mark?, position: Vector3?, look: Look, camera: Camera): Mark?
	if not (position and State.isPlaying()) then
		if mark then
			mark.frame:Destroy()
		end
		return nil
	end
	local new = mark or makeMark(position, look)
	new.position = position
	place(new, camera)
	return new
end

function Markers.ping(kind: string, position: Vector3)
	local settings = Config.Pings[kind]
	if not settings then
		return
	end
	local lasts = settings.Seconds
	table.insert(pings, {
		mark = makeMark(position, {
			image = Config.Ui.Textures.Ring,
			color = C.Ping,
			size = settings.Size,
			dot = settings.Radius <= 0,
			title = if kind == "Gate" then Config.Text.Gate else "",
		}),
		endsAt = LocalState.now() + lasts,
		fadeSeconds = if lasts == math.huge then 0 else lasts * L.FadeShare,
		transparency = settings.Transparency,
	})
end

-- Every frame.
function Markers.update()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	exit = follow(exit, exitPosition(), EXIT, camera)
	heli = follow(heli, heliPosition(), HELI, camera)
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
