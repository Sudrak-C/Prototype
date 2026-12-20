--!strict
-- The round's heli on this screen (server/Round/Heli): its rotor, the flight with
-- whoever is in it, the camera following it for the Survivor in it, and the fade to
-- black. Everything follows from the heli's attributes. Numbers: RoundConfig.Heli.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HeliMath = require(Shared:WaitForChild("HeliMath"))
local RoundConfig = require(Shared:WaitForChild("RoundConfig"))
local HudRoot = require(script.Parent.Parent.Hud.HudRoot)
local LocalState = require(script.Parent.Parent.LocalState)
local MenuChrome = require(script.Parent.Parent.MenuChrome)
local PlayerCamera = require(script.Parent.Parent.PlayerCamera)
local State = require(script.Parent.State)

local Config = RoundConfig.Heli
local Names = RoundConfig.Map

type Rotor = { object: PVInstance, offset: CFrame }
type Ride = { from: CFrame, startedAt: number, at: Vector3 }

local HeliView = {}

local FADE_ORDER = 55 -- over the HUD and the menus, under the results

local player = Players.LocalPlayer

local known: Model? = nil -- the heli the rotors are from
local rotors: { Rotor } = {} -- each with its place in it
local angle = 0 -- of the rotors
local ride: Ride? = nil -- the camera's, while in it
local black: Frame

-- The heli the round put here, if there is one; not just anything with the tag.
local function find(): (Model?, BasePart?, CFrame?)
	for _, object in CollectionService:GetTagged(Names.HeliTag) do
		local rest = object:GetAttribute("Rest")
		if object:IsA("Model") and object:IsDescendantOf(workspace) and typeof(rest) == "CFrame" then
			local body = object.PrimaryPart
			if body then
				return object, body, rest
			end
		end
	end
	return nil, nil, nil
end

-- The heli, if someone standing here can get on.
function HeliView.near(point: Vector3): Model?
	local model, body = find()
	if not (model and body) or model:GetAttribute("Boarded") == true or model:GetAttribute("LiftsAt") ~= nil then
		return nil
	end
	return if HeliMath.distance(body, point) <= Config.Range then model else nil
end

local function findRotors(model: Model, rest: CFrame)
	known = model
	table.clear(rotors)
	for _, object in model:GetDescendants() do
		if object.Name == Names.HeliRotor and object:IsA("PVInstance") then
			table.insert(rotors, { object = object, offset = rest:ToObjectSpace(object:GetPivot()) })
		end
	end
end

local function carry(model: Model)
	local seat = model:FindFirstChild(Names.HeliSeat, true) or model.PrimaryPart
	if not (seat and seat:IsA("BasePart")) then
		return
	end
	for _, other in Players:GetPlayers() do
		local char = if other:GetAttribute("InHeli") == true then other.Character else nil
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.CFrame = seat.CFrame
		end
	end
end

local function fly(model: Model, rest: CFrame, liftsAt: number?, dt: number)
	if known ~= model then
		findRotors(model, rest)
	end
	local pivot = rest
	if liftsAt then
		pivot = HeliMath.pose(rest, LocalState.now() - liftsAt)
		model:PivotTo(pivot)
		carry(model)
	end
	angle = (angle + math.rad(Config.RotorTurn) * dt) % (2 * math.pi)
	for _, rotor in rotors do
		rotor.object:PivotTo(pivot * rotor.offset * CFrame.Angles(0, angle, 0))
	end
end

-- `at`, or as far from `target` towards it as there's no wall in between.
local function inFrontOfWalls(target: Vector3, at: Vector3, model: Model): Vector3
	local ignore: { Instance } = { model }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local wall = workspace:Raycast(target, at - target, params)
	if not wall then
		return at
	end
	return target + (at - target).Unit * math.max(wall.Distance - Config.Camera.WallGap, 0.5)
end

-- Behind the heli, easing over from where the camera was. It falls behind more and
-- more as the heli flies off.
local function followWith(camera: Camera, model: Model, body: BasePart, rest: CFrame, dt: number)
	local settings = Config.Camera
	local target = body.Position
	local goal = target + rest:VectorToWorldSpace(settings.Offset)
	local current: Ride = ride or { from = camera.CFrame, startedAt = os.clock(), at = goal }
	if not ride then
		ride = current
		PlayerCamera.take()
		MenuChrome.closeOthers("")
	end
	current.at = current.at:Lerp(goal, 1 - math.exp(-dt * settings.Follow))
	local view = CFrame.lookAt(inFrontOfWalls(target, current.at, model), target)
	local t = math.min((os.clock() - current.startedAt) / settings.EaseSeconds, 1)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = if t < 1 then current.from:Lerp(view, t * t * (3 - 2 * t)) else view
end

-- 0 = clear, 1 = black: at the end of the flight, if the Survivor is on it, for
-- everyone in the round. It stays behind the results.
local function darkness(model: Model, liftsAt: number?): number
	local phase = State.phase()
	if
		not liftsAt
		or model:GetAttribute("Boarded") ~= true
		or State.role() == nil
		or (phase ~= "Overtime" and phase ~= "End")
	then
		return 0
	end
	local fadesAt = liftsAt + Config.FlightSeconds - Config.FadeSeconds
	return math.clamp((LocalState.now() - fadesAt) / Config.FadeSeconds, 0, 1)
end

-- Every frame, after Roblox's camera.
function HeliView.update(dt: number)
	local model, body, rest = find()
	local camera = workspace.CurrentCamera
	local dark = 0
	local riding = false
	if model and body and rest then
		local liftsAt = model:GetAttribute("LiftsAt") :: number?
		fly(model, rest, liftsAt, dt)
		dark = darkness(model, liftsAt)
		if camera and player:GetAttribute("InHeli") == true then
			riding = true
			followWith(camera, model, body, rest, dt)
		end
	end
	if ride and not riding then
		ride = nil
		PlayerCamera.restore()
	end
	black.BackgroundTransparency = 1 - dark
end

function HeliView.init()
	black = HudRoot.makeCanvas("RoundFade", FADE_ORDER)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BorderSizePixel = 0
end

return HeliView
