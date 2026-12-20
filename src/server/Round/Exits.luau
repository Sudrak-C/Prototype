--!strict
-- The way out: one random gate, opened for all to see once all levers are done,
-- or in secret when the time runs out. It gets the attribute Open = true; parts
-- (or models) named "Door" in it disappear while it's open.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.RoundConfig)
local Map = require(script.Parent.Map)

type DoorPart = { part: BasePart, transparency: number, canCollide: boolean }

local Exits = {}

local open: Map.Gate? = nil
local doors: { DoorPart } = {} -- as they were, to close them again
local random = Random.new()

function Exits.reset()
	if open then
		open.model:SetAttribute("Open", nil)
		open = nil
	end
	for _, door in doors do
		door.part.Transparency = door.transparency
		door.part.CanCollide = door.canCollide
	end
	table.clear(doors)
	ReplicatedStorage:SetAttribute("ExitPosition", nil)
end

local function openDoor(object: Instance)
	local parts = object:GetDescendants()
	table.insert(parts, object)
	for _, part in parts do
		if part:IsA("BasePart") then
			table.insert(doors, { part = part, transparency = part.Transparency, canCollide = part.CanCollide })
			part.Transparency = 1
			part.CanCollide = false
		end
	end
end

-- Opens a random gate, unless one is open already.
function Exits.open(map: Map.Found)
	if open then
		return
	end
	local gate = map.gates[random:NextInteger(1, #map.gates)]
	open = gate
	gate.model:SetAttribute("Open", true)
	for _, object in gate.model:GetDescendants() do
		if object.Name == Config.Map.Door then
			openDoor(object)
		end
	end
end

-- Shows the open gate to the Survivor and the Saviors (client/Round/Markers).
function Exits.reveal()
	if open then
		ReplicatedStorage:SetAttribute("ExitPosition", open.zone.Position)
	end
end

function Exits.isRevealed(): boolean
	return ReplicatedStorage:GetAttribute("ExitPosition") ~= nil
end

-- The open gate, if someone standing here got out by it.
function Exits.usedBy(position: Vector3): Map.Gate?
	return if open and Map.isInside(open.zone, position) then open else nil
end

-- What to call a gate on the results screen: its attribute Label, or the side of
-- the map it's on (north = -Z).
function Exits.label(map: Map.Found, gate: Map.Gate): string
	local label = gate.model:GetAttribute("Label")
	if typeof(label) == "string" and label ~= "" then
		return label
	end
	local words = Config.Text.Sides
	local middle = Vector3.zero
	for _, spot in map.leverSpots do
		middle += spot.Position
	end
	for _, other in map.gates do
		middle += other.zone.Position
	end
	local from = gate.zone.Position - middle / (#map.leverSpots + #map.gates)
	if math.abs(from.X) > math.abs(from.Z) then
		return if from.X > 0 then words.East else words.West
	end
	return if from.Z > 0 then words.South else words.North
end

return Exits
