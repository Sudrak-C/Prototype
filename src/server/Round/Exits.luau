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

-- Whether someone standing here got out.
function Exits.isOut(position: Vector3): boolean
	for _, zone in open do
		if Map.isInside(zone, position) then
			return true
		end
	end
	return false
end

return Exits
