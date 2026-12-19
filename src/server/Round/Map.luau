--!strict
-- Finds the map's markers in Workspace (names in RoundConfig.Map; ROUND_SETUP.md).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Names = require(ReplicatedStorage.Shared.RoundConfig).Map

export type Gate = { model: Model, zone: BasePart }
export type Found = {
	root: Instance,
	survivorSpawns: { BasePart },
	saviorSpawns: { BasePart },
	hunterSpawns: { BasePart },
	leverSpots: { BasePart },
	gates: { Gate },
	extraction: BasePart,
}

local Map = {}

local random = Random.new()

-- A folder's parts, or the part itself if there's no folder around it.
local function partsOf(parent: Instance, name: string): { BasePart }
	local found = parent:FindFirstChild(name)
	if not found then
		return {}
	elseif found:IsA("BasePart") then
		return { found }
	end
	local parts = {}
	for _, object in found:GetDescendants() do
		if object:IsA("BasePart") then
			table.insert(parts, object)
		end
	end
	return parts
end

-- The map, or nil and what's wrong with it.
function Map.find(): (Found?, string?)
	local root = workspace:FindFirstChild(Names.Name)
	if not root then
		return nil, `no Workspace.{Names.Name}`
	end

	local gates: { Gate } = {}
	local gateFolder = root:FindFirstChild(Names.ExitGates)
	for _, model in if gateFolder then gateFolder:GetChildren() else {} do
		local zone = model:FindFirstChild(Names.Zone, true)
		if model:IsA("Model") and zone and zone:IsA("BasePart") then
			table.insert(gates, { model = model, zone = zone })
		end
	end
	local found = {
		root = root,
		survivorSpawns = partsOf(root, Names.SurvivorSpawn),
		saviorSpawns = partsOf(root, Names.SaviorSpawns),
		hunterSpawns = partsOf(root, Names.HunterSpawn),
		leverSpots = partsOf(root, Names.LeverSpots),
		gates = gates,
	}
	for key, name in
		{
			survivorSpawns = Names.SurvivorSpawn,
			saviorSpawns = Names.SaviorSpawns,
			hunterSpawns = Names.HunterSpawn,
			leverSpots = Names.LeverSpots,
		}
	do
		if #(found :: any)[key] == 0 then
			return nil, `Workspace.{Names.Name}.{name} has no parts in it`
		end
	end
	if #gates == 0 then
		return nil, `Workspace.{Names.Name}.{Names.ExitGates} has no Model with a Part "{Names.Zone}"`
	end
	local extraction = partsOf(root, Names.Extraction)[1]
	if not extraction then
		return nil, `no Part Workspace.{Names.Name}.{Names.Extraction}`
	end
	local complete: Found = found :: any
	complete.extraction = extraction
	return complete, nil
end

function Map.lobbySpawn(): BasePart?
	local lobby = workspace:FindFirstChild(Names.Lobby)
	local spawns = if lobby then partsOf(lobby, Names.LobbySpawn) else {}
	return spawns[1]
end

-- A floor point somewhere on top of a part, facing its front, at least 2 studs
-- from its edges if it's big enough.
function Map.pointOn(part: BasePart): CFrame
	local size = part.Size
	local x = math.max(size.X / 2 - 2, 0)
	local z = math.max(size.Z / 2 - 2, 0)
	local at = part.CFrame * Vector3.new(random:NextNumber(-x, x), size.Y / 2, random:NextNumber(-z, z))
	local look = part.CFrame.LookVector * Vector3.new(1, 0, 1)
	return CFrame.lookAlong(at, if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis)
end

-- Whether a root part at `position` is in a zone, or on it within ZoneHeight.
function Map.isInside(zone: BasePart, position: Vector3): boolean
	local at = zone.CFrame:PointToObjectSpace(position)
	local half = zone.Size / 2
	return math.abs(at.X) <= half.X
		and math.abs(at.Z) <= half.Z
		and at.Y >= -half.Y - 1
		and at.Y <= half.Y + Names.ZoneHeight
end

return Map
