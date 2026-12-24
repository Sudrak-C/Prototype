--!strict
-- Dev command: /parkour builds a small grey course in front of you, to try the
-- Survivor's moves on, and /parkour again removes it. Works in and out of a round.
-- What's in it: SurvivorMovementConfig.Course.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Course = require(ReplicatedStorage.Shared.SurvivorMovementConfig).Course
local CharacterRig = require(script.Parent.Parent.CharacterRig)

local ParkourTest = {}

type Piece = { Size: Vector3, Right: number, Up: number, Forward: number }

local built: Folder? = nil

local function place(part: BasePart, name: string, piece: Piece, floor: CFrame, parent: Instance)
	part.Name = name
	part.Anchored = true
	part.Size = piece.Size
	part.CFrame = floor * CFrame.new(piece.Right, piece.Up + piece.Size.Y / 2, -piece.Forward)
	part.Color = Course.Color
	part.Material = Course.Material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
end

-- Builds it in front of the player, or removes it. Returns what it did.
function ParkourTest.toggle(player: Player): string
	if built and built.Parent then
		built:Destroy()
		built = nil
		return "the parkour course is gone"
	end
	local char = player.Character
	if not (char and char:FindFirstChild("HumanoidRootPart")) then
		return "no body to build the parkour course in front of"
	end

	-- On the floor under them, also when they're in the air.
	local floor = CharacterRig.floorUnder(char)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local bodies: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(bodies, other.Character)
		end
	end
	params.FilterDescendantsInstances = bodies
	params.RespectCanCollide = true
	local below = workspace:Raycast(floor.Position + Vector3.yAxis, Vector3.new(0, -100, 0), params)
	if below then
		floor = floor.Rotation + below.Position
	end

	local folder = Instance.new("Folder")
	folder.Name = "ParkourCourse"
	for _, block in Course.Blocks do
		place(Instance.new("Part"), block.Name, block, floor, folder)
	end
	-- A wedge is high at its back, so it's turned round to go up forwards.
	local ramp = Instance.new("WedgePart")
	place(ramp, "Ramp", Course.Ramp, floor, folder)
	ramp.CFrame *= CFrame.Angles(0, math.pi, 0)
	folder.Parent = workspace
	built = folder
	return `the parkour course is in front of {player.Name}; {Course.Command} again removes it`
end

return ParkourTest
