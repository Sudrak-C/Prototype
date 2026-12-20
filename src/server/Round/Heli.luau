--!strict
-- The extraction: a heli on one of the map's extraction points, and the Survivor
-- boarding it by holding E next to it. The client only says "board" and "let go"
-- (the remote LeverRequest, like at a lever); the rest is decided here. When it
-- leaves and what that means is up to the round. Numbers: RoundConfig.Heli.
--   LeverRequest (client -> server)   ("Board") | ("Release")
--   heli attributes     Rest (its pivot on the ground), Progress (0 to 1),
--                       Boarded, LiftsAt (server time it lifted off)
--   player attributes   BoardingHeli, InHeli
-- On the server it never moves: clients fly it, and who's in it (client/Round/HeliView).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HeliMath = require(ReplicatedStorage.Shared.HeliMath)
local RoundConfig = require(ReplicatedStorage.Shared.RoundConfig)
local Damage = require(script.Parent.Parent.Combat.Damage)
local Movement = require(script.Parent.Parent.Combat.Movement)
local Status = require(script.Parent.Parent.Combat.Status)
local Roster = require(script.Parent.Roster)

local Config = RoundConfig.Heli
local Names = RoundConfig.Map

type Boarding = { player: Player, char: Model, progress: number, unlock: () -> () }

local Heli = {}

local LOCK_SECONDS = 600 -- longer than anyone is held
local FLAT = Vector3.new(1, 0, 1)

-- Set by the round.
Heli.canBoard = nil :: (() -> boolean)?
Heli.onBoarded = nil :: (() -> ())?

local heli: Model? = nil
local boarding: Boarding? = nil
local random = Random.new()

-- A simple heli, until there's a Model "Helicopter" in ReplicatedStorage. Its
-- front is -Z and its sides are open.
local function buildPlaceholder(): Model
	local model = Instance.new("Model")
	local dark, grey, black = Color3.fromRGB(44, 45, 46), Color3.fromRGB(70, 71, 72), Color3.fromRGB(14, 14, 15)
	local function part(parent: Instance, name: string, size: Vector3, at: Vector3, color: Color3): Part
		local new = Instance.new("Part")
		new.Name = name
		new.Size = size
		new.Position = at
		new.Color = color
		new.Material = Enum.Material.Metal
		new.TopSurface = Enum.SurfaceType.Smooth
		new.BottomSurface = Enum.SurfaceType.Smooth
		new.Parent = parent
		return new
	end
	local body = part(model, "Body", Vector3.new(6, 0.5, 9), Vector3.new(0, 1.4, 0), grey)
	part(model, "Roof", Vector3.new(6, 0.6, 9), Vector3.new(0, 8.2, 0), dark)
	part(model, "Back", Vector3.new(6, 6.3, 0.6), Vector3.new(0, 4.8, 4.2), dark)
	part(model, "Nose", Vector3.new(6, 3, 3), Vector3.new(0, 2.65, -6), dark)
	local glass = part(model, "Glass", Vector3.new(5.6, 4, 2.4), Vector3.new(0, 6.15, -5.5), black)
	glass.Transparency = 0.35
	part(model, "Tail", Vector3.new(1.6, 1.6, 11), Vector3.new(0, 6.6, 10), dark)
	part(model, "Fin", Vector3.new(0.5, 4.2, 2.4), Vector3.new(0, 8.4, 14.8), grey)
	part(model, "TailBlade", Vector3.new(0.2, 4.6, 0.4), Vector3.new(0.45, 8.8, 14.8), black)
	part(model, "Mast", Vector3.new(0.7, 1.2, 0.7), Vector3.new(0, 9.1, 0), black)
	for _, x in { -1, 1 } do
		part(model, "Skid", Vector3.new(0.5, 0.4, 10), Vector3.new(x * 2.7, 0.2, 0), black)
		part(model, "Post", Vector3.new(0.5, 6.3, 0.5), Vector3.new(x * 2.75, 4.8, -4.25), dark)
		for _, z in { -2.6, 2.6 } do
			part(model, "Leg", Vector3.new(0.35, 0.8, 0.35), Vector3.new(x * 2.7, 0.8, z), black)
		end
	end

	local rotor = Instance.new("Model")
	rotor.Name = Names.HeliRotor
	rotor.Parent = model
	local blade = part(rotor, "Blade", Vector3.new(22, 0.2, 1), Vector3.new(0, 9.8, 0), black)
	local other = part(rotor, "Blade", Vector3.new(1, 0.2, 22), Vector3.new(0, 9.8, 0), black)
	blade.CanCollide = false
	other.CanCollide = false
	rotor.PrimaryPart = blade

	local seat = part(model, Names.HeliSeat, Vector3.new(1, 1, 1), Vector3.new(0, 4.65, 0.8), black)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.CanQuery = false
	model.PrimaryPart = body
	return model
end

-- The one in ReplicatedStorage, or the simple one, ready to be placed.
local function make(): Model
	local template = ReplicatedStorage:FindFirstChild(Names.HeliModel)
	local model = if template and template:IsA("Model") then template:Clone() else buildPlaceholder()
	local biggest: BasePart? = nil
	for _, object in model:GetDescendants() do
		if object:IsA("BasePart") then
			object.Anchored = true
			if not biggest or object.Size.Magnitude > biggest.Size.Magnitude then
				biggest = object
			end
		end
	end
	if not model.PrimaryPart and biggest then
		-- Without changing which way the model faces.
		local pivot = model:GetPivot()
		biggest.PivotOffset = biggest.CFrame:ToObjectSpace(pivot)
		model.PrimaryPart = biggest
	end
	model.Name = "Heli"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- every client has all of it
	return model
end

-- The height of a model's lowest corner.
local function lowest(model: Model): number
	local height = math.huge
	for _, object in model:GetDescendants() do
		if object:IsA("BasePart") then
			local at, size = object.CFrame, object.Size
			local half = math.abs(at.RightVector.Y) * size.X
				+ math.abs(at.UpVector.Y) * size.Y
				+ math.abs(at.LookVector.Y) * size.Z
			height = math.min(height, at.Position.Y - half / 2)
		end
	end
	return height
end

-- A heli on top of one of these parts, at random, facing the part's front.
function Heli.arrive(parent: Instance, spots: { BasePart })
	Heli.clear()
	local model = make()
	local spot = spots[random:NextInteger(1, #spots)]
	local top = spot.CFrame * Vector3.new(0, spot.Size.Y / 2, 0)
	local look = spot.CFrame.LookVector * FLAT
	local rest = CFrame.lookAlong(top, if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis)
	model:PivotTo(rest)
	rest += Vector3.new(0, top.Y - lowest(model), 0) -- on the ground, wherever its pivot is
	model:PivotTo(rest)
	model:SetAttribute("Rest", rest)
	model:SetAttribute("Progress", 0)
	model.Parent = parent
	CollectionService:AddTag(model, Names.HeliTag)
	heli = model
end

local function stopBoarding()
	local current = boarding
	if not current then
		return
	end
	boarding = nil
	current.unlock()
	current.player:SetAttribute("BoardingHeli", nil)
	if heli then
		heli:SetAttribute("Progress", 0)
	end
end

-- Whether this body can be getting on right now.
local function canHold(char: Model): boolean
	local body = heli and heli.PrimaryPart
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not (body and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart")) then
		return false
	end
	return char:IsDescendantOf(workspace)
		and not Status.isStunned(char)
		and not Status.isBusy(char)
		and char:GetAttribute("Held") ~= true
		and HeliMath.distance(body, root.Position) <= Config.Range + Config.RangeTolerance
		and Heli.canBoard ~= nil
		and Heli.canBoard()
end

local function startBoarding(player: Player)
	local member = Roster.of(player)
	local char = player.Character
	if boarding or not char or not member or member.role ~= "Survivor" or not canHold(char) then
		return
	end
	-- Held in place, so letting go is the way out, like at a lever.
	boarding = { player = player, char = char, progress = 0, unlock = Movement.lock(char, LOCK_SECONDS) }
	player:SetAttribute("BoardingHeli", true)
end

-- Into the heli: out of reach, and stuck there until the round is over.
local function board(player: Player, char: Model)
	local model = heli
	local root = char:FindFirstChild("HumanoidRootPart")
	if not (model and root and root:IsA("BasePart")) then
		return
	end
	char:SetAttribute("Invulnerable", true)
	Status.setBusy(char, true) -- no attacks or parry
	Movement.lock(char, LOCK_SECONDS)
	local seat = model:FindFirstChild(Names.HeliSeat, true) or model.PrimaryPart
	root.Anchored = true
	if seat and seat:IsA("BasePart") then
		root.CFrame = seat.CFrame
	end
	model:SetAttribute("Boarded", true)
	player:SetAttribute("InHeli", true)
	if Heli.onBoarded then
		Heli.onBoarded()
	end
end

local function step(dt: number)
	local current = boarding
	local model = heli
	if not (current and model) then
		return
	end
	if current.player.Character ~= current.char or not canHold(current.char) then
		stopBoarding()
		return
	end
	current.progress += dt / Config.BoardSeconds
	if current.progress >= 1 then
		stopBoarding()
		board(current.player, current.char)
		return
	end
	local shown = math.floor(current.progress * 100) / 100
	if shown ~= model:GetAttribute("Progress") then
		model:SetAttribute("Progress", shown)
	end
end

function Heli.isBoarded(): boolean
	return heli ~= nil and heli:GetAttribute("Boarded") == true
end

-- Up and away, with or without the Survivor.
function Heli.liftOff()
	stopBoarding()
	if heli then
		heli:SetAttribute("LiftsAt", workspace:GetServerTimeNow())
	end
end

-- For someone who gets a new body, or leaves.
function Heli.forget(player: Player)
	if boarding and boarding.player == player then
		stopBoarding()
	end
	player:SetAttribute("InHeli", nil)
end

function Heli.clear()
	stopBoarding()
	if heli then
		heli:Destroy()
		heli = nil
	end
end

function Heli.init()
	local request = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("LeverRequest") :: RemoteEvent
	request.OnServerEvent:Connect(function(player, kind)
		if kind == "Board" then
			startBoarding(player)
		elseif kind == "Release" and boarding and boarding.player == player then
			stopBoarding()
		end
	end)
	Damage.onHit(function(_info, target)
		if boarding and boarding.char == target then
			stopBoarding()
		end
	end)
	Players.PlayerRemoving:Connect(Heli.forget)
	RunService.Heartbeat:Connect(step)
end

return Heli
