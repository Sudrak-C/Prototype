--!strict
-- What the test panel's displays are made of: a matte floor under a roof, soft lamps, plain
-- grey R6 bodies and names. All of it is only on the tester's screen and in the folder it's given,
-- so nothing is left once that's gone. Colours and light: GunLabConfig.Display.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local D = require(Shared:WaitForChild("GunLabConfig")).Display
local Movement = require(Shared:WaitForChild("SurvivorMovementConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))

local Props = {}

local P = Movement.Playback
local CLIMB_SHARE = 0.7 -- of the walking speed: how fast Roblox climbs, about

function Props.part(parent: Instance, size: Vector3, place: CFrame, color: Color3): Part
	local new = Instance.new("Part")
	new.Anchored = true
	new.CanTouch = false
	new.CastShadow = false
	new.Material = D.Material
	new.TopSurface = Enum.SurfaceType.Smooth
	new.Color = color
	new.Size = size
	new.CFrame = place
	new.Parent = parent
	return new
end

local function lamp(parent: Instance, place: CFrame)
	local bulb = Props.part(parent, Vector3.one * 0.2, place, D.Floor)
	bulb.Name = "Lamp"
	bulb.Transparency = 1
	bulb.CanCollide = false
	bulb.CanQuery = false
	local light = Instance.new("PointLight")
	light.Range = D.LightRange
	light.Brightness = D.LightBrightness
	light.Parent = bulb
end

-- The floor (`top` = the middle of its upper side), the roof that keeps the sun off, and the
-- lamps. `row` = where the bodies stand, from the middle to the back of `top`.
function Props.stage(parent: Instance, size: Vector2, top: CFrame, row: number)
	local floor = Props.part(parent, Vector3.new(size.X, 0.5, size.Y), top * CFrame.new(0, -0.25, 0), D.Floor)
	floor.Name = "Floor"
	local over = Vector3.new(D.RoofOver * 2, 0, D.RoofOver * 2)
	local roof = Props.part(parent, floor.Size + over, top * CFrame.new(0, D.RoofHeight, 0), D.Floor)
	roof.Name = "Roof"
	roof.CastShadow = true
	roof.CanCollide = false
	roof.CanQuery = false
	local spaces = math.max(math.ceil(size.X / D.LampSpacing), 1)
	for i = 0, spaces do
		for _, side in { -1, 1 } do
			lamp(parent, top * CFrame.new((i - spaces / 2) * D.LampSpacing, D.LampHeight, row + side * D.LampAway))
		end
	end
end

function Props.label(at: BasePart, height: number, text: string)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(130, 24)
	gui.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	gui.MaxDistance = 90
	gui.LightInfluence = 0
	gui.Adornee = at
	local words = Instance.new("TextLabel")
	words.BackgroundTransparency = 1
	words.Size = UDim2.fromScale(1, 1)
	words.Font = UiConfig.Fonts.Body
	words.TextSize = 19
	words.TextColor3 = UiConfig.Colors.Text
	words.TextStrokeColor3 = Color3.new(0, 0, 0)
	words.TextStrokeTransparency = 0
	words.Text = text
	words.Parent = gui
	gui.Parent = at
end

-- A plain R6 body; our own copied if Roblox won't make one.
local function makeBody(): Model?
	local ok, made = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R6)
	end)
	local body: Model? = if ok then made else nil
	local own = Players.LocalPlayer.Character
	if not body and own and own:FindFirstChild("Torso") then
		local could = own.Archivable
		own.Archivable = true
		body = own:Clone()
		own.Archivable = could
		local held = body and body:FindFirstChild("HeldGun")
		if held then
			held:Destroy()
		end
	end
	if not body then
		return nil
	end
	for name in body:GetAttributes() do
		body:SetAttribute(name, nil)
	end
	for _, object in body:GetDescendants() do
		if object:IsA("LuaSourceContainer") or (ok and object:IsA("BodyColors")) then
			object:Destroy() -- (the body colours would paint over ours)
		elseif object:IsA("BasePart") then
			object.CanCollide = false
			object.CanTouch = false
			object.CastShadow = false
			if ok then
				object.Color = if string.find(object.Name, "Arm$") then D.Arms else D.Body
				object.Material = Enum.Material.SmoothPlastic
			end
		end
	end
	return body
end

export type Body = { model: Model, root: BasePart, animator: Animator }

-- Stands on `place`, held there. Takes a moment; nil if there's no body to be had.
function Props.body(place: CFrame): Body?
	local model = makeBody()
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not (model and humanoid and root and root:IsA("BasePart")) then
		if model then
			model:Destroy()
		end
		return nil
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.EvaluateStateMachine = false -- stands where it's put
	root.Anchored = true
	model:PivotTo(place * CFrame.new(0, 3, 0) * root.CFrame:ToObjectSpace(model:GetPivot()))
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator");
		(animator :: Animator).Parent = humanoid
	end
	return { model = model, root = root, animator = animator :: Animator }
end

-- `ahead` studs in front of the player, level with their feet; nil without a body.
function Props.before(ahead: number): CFrame?
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return nil
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.01 then look.Unit else -Vector3.zAxis
	return CFrame.lookAlong(root.Position - Vector3.new(0, 3, 0), look) * CFrame.new(0, 0, -ahead)
end

-- The top of the ground under all of a floor this big, so nothing sticks out of it. `own`:
-- what the panel has put there itself.
function Props.height(place: CFrame, size: Vector2, own: Instance): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { own }
	if Players.LocalPlayer.Character then
		table.insert(ignore, Players.LocalPlayer.Character)
	end
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local top = place.Position.Y
	for x = -1, 1 do
		for z = -1, 1 do
			local at = (place * CFrame.new(x * size.X / 2, 12, z * size.Y / 2)).Position
			local hit = workspace:Raycast(at, Vector3.new(0, -30, 0), params)
			if hit then
				top = math.max(top, hit.Position.Y)
			end
		end
	end
	return top
end

-- How fast the Survivor goes in this clip, studs per second. 0 = it isn't one for going.
function Props.speedOf(clip: string): number
	if clip == "Walk" then
		return Movement.Walk.Speed
	elseif clip == "Sprint" then
		return Movement.Sprint.Speed
	elseif clip == "CrouchWalk" then
		return Movement.Crouch.Speed
	elseif clip == "Crawl" then
		return Movement.Crawl.Speed
	end
	return 0
end

-- How fast the clip is played then, as in client/SurvivorMovement/Locomotion.
function Props.rateOf(clip: string): number
	if clip == "Climb" then
		return Movement.Walk.Speed * CLIMB_SHARE / P.ClimbAt
	end
	local at = if clip == "Walk"
		then P.WalkAt
		elseif clip == "Sprint" then P.SprintAt
		elseif clip == "CrouchWalk" then P.CrouchWalkAt
		elseif clip == "Crawl" then P.CrawlAt
		else nil
	return if at then Props.speedOf(clip) / at else 1
end

return Props
