--!strict
-- What the tester sees of the monster line-up besides the monsters (server/GunLab/
-- Monsters builds those): the zones the server really checks, as it sends them, and a
-- small mark where each bullet landed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GunConfig = require(Shared:WaitForChild("GunConfig"))
local GunPacket = require(Shared:WaitForChild("GunPacket"))
local LabConfig = require(Shared:WaitForChild("GunLabConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))

local M = LabConfig.Monsters

type Drawn = { kind: string, line: CylinderHandleAdornment?, ball: SphereHandleAdornment?, start: SphereHandleAdornment?, box: BoxHandleAdornment? }

local Monsters = {
	allowance = false, -- draws them as big as the server still accepts, for the network's sake
	marks = false,
}

local KEEP = 0.6 -- seconds a body's shapes stay without news: it died, or was removed

local folder: Folder? = nil
local anchor: Part? = nil
local bodies: { [number]: { drawn: { [number]: Drawn }, at: number } } = {}
local listening: RBXScriptConnection? = nil
local marks: { Part } = {}

local function home(): (Folder, Part)
	if not (folder and anchor) then
		local new = Instance.new("Folder")
		new.Name = "GunLabMarks"
		local part = Instance.new("Part")
		part.Name = "Origin"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Transparency = 1
		part.Size = Vector3.one * 0.1
		part.CFrame = CFrame.identity
		part.Parent = new
		new.Parent = workspace
		folder, anchor = new, part
	end
	return folder :: Folder, anchor :: Part
end

local function adorn(class: string, isHead: boolean): any
	local parent, part = home()
	local shape = Instance.new(class) :: any
	shape.Adornee = part
	shape.AlwaysOnTop = true
	shape.ZIndex = if isHead then 2 else 1
	shape.Color3 = if isHead then M.HeadColor else M.BodyColor
	shape.Transparency = 0.62
	shape.Parent = parent
	return shape
end

local function draw(drawn: Drawn, solid: GunPacket.Solid)
	local isHead = solid.kind == "Head"
	local more = if not Monsters.allowance
		then 0
		elseif isHead then GunConfig.Server.HeadSlack
		else GunConfig.Server.LagSlack
	local frame, size = solid.frame, solid.size
	if frame and size then
		local box = drawn.box or adorn("BoxHandleAdornment", isHead)
		drawn.box = box
		box.CFrame = frame
		box.Size = size + Vector3.one * more * 2
		return
	end
	local radius = solid.radius + more
	local along = solid.b - solid.a
	local ball = drawn.ball or adorn("SphereHandleAdornment", isHead)
	drawn.ball = ball
	ball.Radius = radius
	ball.CFrame = CFrame.new(solid.b)
	local start = drawn.start or adorn("SphereHandleAdornment", isHead)
	drawn.start = start
	start.Radius = radius
	start.CFrame = CFrame.new(solid.a)
	local line = drawn.line or adorn("CylinderHandleAdornment", isHead)
	drawn.line = line
	line.Visible = along.Magnitude > 0.05
	if line.Visible then
		line.Radius = radius
		line.Height = along.Magnitude
		line.CFrame = CFrame.lookAt((solid.a + solid.b) / 2, solid.b)
	end
end

local function drop(number: number)
	local body = bodies[number]
	bodies[number] = nil
	if body then
		for _, drawn in body.drawn do
			for _, shape in { drawn.line, drawn.ball, drawn.start, drawn.box } :: { any } do
				shape:Destroy()
			end
		end
	end
end

local function onShape(data: any)
	if typeof(data) ~= "buffer" then
		return
	end
	local number, _, solids = GunPacket.readShape(data)
	local body = bodies[number] or { drawn = {}, at = 0 }
	bodies[number] = body
	body.at = os.clock()
	for i, solid in solids do
		local drawn = body.drawn[i]
		if not drawn then
			drawn = { kind = solid.kind, line = nil, ball = nil, start = nil, box = nil }
			body.drawn[i] = drawn
		end
		draw(drawn, solid)
	end
	for other, old in bodies do
		if os.clock() - old.at > KEEP then
			drop(other)
		end
	end
end

function Monsters.showHitboxes(on: boolean)
	if listening then
		listening:Disconnect()
		listening = nil
	end
	if on then
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GunLabShape") :: UnreliableRemoteEvent
		listening = remote.OnClientEvent:Connect(onShape)
	else
		for number in table.clone(bodies) do
			drop(number)
		end
	end
end

function Monsters.hitboxesShown(): boolean
	return listening ~= nil
end

function Monsters.clearMarks()
	for _, mark in marks do
		mark:Destroy()
	end
	table.clear(marks)
end

-- `list` = { { at, ok, text } }, from the server.
function Monsters.addMarks(list: any)
	if not Monsters.marks or type(list) ~= "table" then
		return
	end
	local parent = home()
	for _, hit in list do
		if #marks >= M.Marks then
			(table.remove(marks, 1) :: Part):Destroy()
		end
		local color = if hit.ok then M.Good else M.Bad
		local mark = Instance.new("Part")
		mark.Name = "Hit"
		mark.Shape = Enum.PartType.Ball
		mark.Anchored = true
		mark.CanCollide = false
		mark.CanQuery = false
		mark.CanTouch = false
		mark.CastShadow = false
		mark.Material = Enum.Material.SmoothPlastic
		mark.Color = color
		mark.Size = Vector3.one * 0.3
		mark.Position = hit.at
		if hit.text ~= "" then
			local gui = Instance.new("BillboardGui")
			gui.Size = UDim2.fromOffset(90, 18)
			gui.StudsOffsetWorldSpace = Vector3.new(0, 0.6, 0)
			gui.AlwaysOnTop = true
			gui.LightInfluence = 0
			gui.Adornee = mark
			local text = Instance.new("TextLabel")
			text.BackgroundTransparency = 1
			text.Size = UDim2.fromScale(1, 1)
			text.Font = UiConfig.Fonts.Body
			text.TextSize = 15
			text.TextColor3 = color
			text.TextStrokeColor3 = Color3.new(0, 0, 0)
			text.TextStrokeTransparency = 0
			text.Text = hit.text
			text.Parent = gui
			gui.Parent = mark
		end
		mark.Parent = parent
		table.insert(marks, mark)
	end
end

function Monsters.clear()
	Monsters.showHitboxes(false)
	Monsters.clearMarks()
	Monsters.allowance, Monsters.marks = false, false
	if folder then
		folder:Destroy()
		folder, anchor = nil, nil
	end
end

return Monsters
