--!strict
-- Dev command: /maptest builds a plain grey lobby and arena with every marker the
-- round needs, high above the place, and /maptest again removes them. A real
-- Map or Lobby (without the Placeholder attribute) is never touched. Sizes and
-- places: RoundConfig.MapTest. Setting up the real one: ROUND_SETUP.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.RoundConfig)

local T = Config.MapTest
local Names = Config.Map

local MapTest = {}

local PLACEHOLDER = "Placeholder" -- attribute on what this builds

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local new = Instance.new("Part")
	new.Name = name
	new.Anchored = true
	new.Size = size
	new.CFrame = cframe
	new.Color = color
	new.Material = T.Material
	new.TopSurface = Enum.SurfaceType.Smooth
	new.BottomSurface = Enum.SurfaceType.Smooth
	new.Parent = parent
	return new
end

local function folder(parent: Instance, name: string): Folder
	local new = Instance.new("Folder")
	new.Name = name
	new.Parent = parent
	return new
end

-- A floor and four walls around `size`, the top of the floor at `origin`.
local function room(parent: Instance, origin: Vector3, size: Vector3)
	local thick = T.WallThickness
	local outer = Vector3.new(size.X + thick * 2, thick, size.Z + thick * 2)
	part(parent, "Floor", outer, CFrame.new(origin - Vector3.new(0, thick / 2, 0)), T.FloorColor)
	local middle = origin + Vector3.new(0, size.Y / 2, 0)
	for i, side in { -1, 1 } do
		local x = Vector3.new(side * (size.X + thick) / 2, 0, 0)
		part(parent, "WallX" .. i, Vector3.new(thick, size.Y, outer.Z), CFrame.new(middle + x), T.WallColor)
		local z = Vector3.new(0, 0, side * (size.Z + thick) / 2)
		part(parent, "WallZ" .. i, Vector3.new(size.X, size.Y, thick), CFrame.new(middle + z), T.WallColor)
	end
end

-- A marker lying on the floor, facing the middle of the arena. Not solid, so
-- nobody trips over it.
local function pad(parent: Instance, name: string, size: Vector3, at: Vector3): Part
	local position = T.Origin + at + Vector3.new(0, size.Y / 2, 0)
	local toMiddle = (T.Origin - position) * Vector3.new(1, 0, 1)
	local facing = if toMiddle.Magnitude > 1 then toMiddle.Unit else -Vector3.zAxis
	-- Squared up with the walls.
	local look = if math.abs(facing.X) > math.abs(facing.Z)
		then Vector3.new(math.sign(facing.X), 0, 0)
		else Vector3.new(0, 0, math.sign(facing.Z))
	local new = part(parent, name, size, CFrame.lookAlong(position, look), T.DetailColor)
	new.CanCollide = false
	return new
end

-- A doorway against a wall: black behind, a frame, the Door that goes away and
-- the Zone in front.
local function gate(parent: Instance, index: number, at: Vector3, turn: number)
	local model = Instance.new("Model")
	model.Name = "Gate" .. index
	local size = T.GateSize
	local base = CFrame.new(T.Origin + at) * CFrame.Angles(0, math.rad(turn), 0)
	local half = size.Y / 2
	part(model, "Back", Vector3.new(size.X, size.Y, 0.4), base * CFrame.new(0, half, size.Z / 2 - 0.2), T.BlackColor)
	for i, side in { -1, 1 } do
		local post = CFrame.new(side * (size.X / 2 - 1), half, 0)
		part(model, "Post" .. i, Vector3.new(2, size.Y, size.Z), base * post, T.DetailColor)
	end
	part(model, "Lintel", Vector3.new(size.X, 2, size.Z), base * CFrame.new(0, size.Y - 1, 0), T.DetailColor)
	local door = Vector3.new(size.X - 4, size.Y - 2, 1)
	part(model, Names.Door, door, base * CFrame.new(0, door.Y / 2, 0), T.WallColor)
	local depth = size.Z + T.ZoneDepth
	local zone = part(
		model,
		Names.Zone,
		Vector3.new(size.X - 2, size.Y, depth),
		base * CFrame.new(0, half, size.Z / 2 - depth / 2),
		T.DetailColor
	)
	zone.Transparency = 1
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CastShadow = false
	model.Parent = parent
end

local function model(name: string): Model
	local new = Instance.new("Model")
	new.Name = name
	new:SetAttribute(PLACEHOLDER, true)
	new.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- every client has all of it
	return new
end

local function build()
	local lobby = model(Names.Lobby)
	local lobbyOrigin = T.Origin + T.LobbyOffset
	room(lobby, lobbyOrigin, T.LobbySize)
	local spawnSize = Vector3.new(T.LobbySize.X * 0.6, T.SpawnSize.Y, T.LobbySize.Z * 0.6)
	local lobbySpawn = pad(lobby, Names.LobbySpawn, spawnSize, T.LobbyOffset)
	lobbySpawn.Color = T.DetailColor
	lobby.Parent = workspace

	local map = model(Names.Name)
	room(map, T.Origin, T.ArenaSize)
	pad(folder(map, Names.SurvivorSpawn), "Spawn", T.SpawnSize, T.SurvivorSpawn)
	pad(folder(map, Names.HunterSpawn), "Spawn", T.SpawnSize, T.HunterSpawn)
	local saviors = folder(map, Names.SaviorSpawns)
	for i, at in T.SaviorSpawns do
		pad(saviors, "Spawn" .. i, T.SpawnSize, at)
	end
	local spots = folder(map, Names.LeverSpots)
	local wall = -T.ArenaSize.Z / 2 + T.LeverFromWall
	for i = 1, T.LeverSpots do
		local x = (i - (T.LeverSpots + 1) / 2) * T.LeverSpacing
		local spot = pad(spots, "Spot" .. i, Vector3.new(4, 0.2, 4), Vector3.new(x, 0, wall))
		spot.CFrame = CFrame.lookAlong(spot.Position, Vector3.zAxis) -- away from the wall
	end
	local gates = folder(map, Names.ExitGates)
	for i, settings in T.Gates do
		gate(gates, i, settings.Position, settings.Turn)
	end
	local extraction = folder(map, Names.Extraction)
	for i, at in T.Extractions do
		pad(extraction, "Point" .. i, T.ExtractionSize, at)
	end
	map.Parent = workspace
end

-- Builds the placeholder, or removes it. Says what it did, or why not.
function MapTest.toggle(): string
	local map = workspace:FindFirstChild(Names.Name)
	local lobby = workspace:FindFirstChild(Names.Lobby)
	for _, existing in { map, lobby } do
		if existing:GetAttribute(PLACEHOLDER) ~= true then
			return `Workspace already has a real {existing.Name}; /maptest leaves it alone`
		end
	end
	if map or lobby then
		for _, existing in { map, lobby } do
			existing:Destroy()
		end
		return "removed the test map"
	end
	build()
	return "built the test map"
end

return MapTest
