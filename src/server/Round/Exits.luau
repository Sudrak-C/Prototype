--!strict
-- The ways out: one random gate once all levers are done, and the extraction
-- point in overtime. An open one has the attribute Open = true; parts (or models)
-- named "Door" in a gate disappear while it's open.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.RoundConfig)
local Map = require(script.Parent.Map)

type DoorPart = { part: BasePart, transparency: number, canCollide: boolean }

local Exits = {}

local open: { [Instance]: BasePart } = {} -- the gate or the extraction point -> its zone
local doors: { DoorPart } = {} -- as they were, to close them again
local random = Random.new()

function Exits.reset()
	for object in open do
		object:SetAttribute("Open", nil)
	end
	for _, door in doors do
		door.part.Transparency = door.transparency
		door.part.CanCollide = door.canCollide
	end
	table.clear(open)
	table.clear(doors)
	ReplicatedStorage:SetAttribute("ExitPosition", nil)
	ReplicatedStorage:SetAttribute("ExtractionPosition", nil)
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

function Exits.openGate(map: Map.Found)
	local gate = map.gates[random:NextInteger(1, #map.gates)]
	open[gate.model] = gate.zone
	gate.model:SetAttribute("Open", true)
	for _, object in gate.model:GetDescendants() do
		if object.Name == Config.Map.Door then
			openDoor(object)
		end
	end
	ReplicatedStorage:SetAttribute("ExitPosition", gate.zone.Position)
end

function Exits.openExtraction(map: Map.Found)
	open[map.extraction] = map.extraction
	map.extraction:SetAttribute("Open", true)
	ReplicatedStorage:SetAttribute("ExtractionPosition", map.extraction.Position)
end

-- The gate or extraction point someone standing here got out by, if any.
function Exits.usedBy(position: Vector3): Instance?
	for object, zone in open do
		if Map.isInside(zone, position) then
			return object
		end
	end
	return nil
end

-- What to call a gate on the results screen: its attribute Label, or the side of
-- the map it's on (north = -Z).
function Exits.label(map: Map.Found, object: Instance): string
	local label = object:GetAttribute("Label")
	if typeof(label) == "string" and label ~= "" then
		return label
	end
	local words = Config.Text.Sides
	local zone = open[object]
	if not zone then
		return words.Unknown
	end
	local middle = Vector3.zero
	for _, spot in map.leverSpots do
		middle += spot.Position
	end
	for _, gate in map.gates do
		middle += gate.zone.Position
	end
	local from = zone.Position - middle / (#map.leverSpots + #map.gates)
	if math.abs(from.X) > math.abs(from.Z) then
		return if from.X > 0 then words.East else words.West
	end
	return if from.Z > 0 then words.South else words.North
end

return Exits
