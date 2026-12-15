--!strict
-- Gives a player a custom body: a rig from ServerStorage.Rigs (not
-- Rojo-managed) instead of their avatar, for characters with a `Rig` table.
-- The rig's bones and joints are never edited; this only adds a Humanoid and
-- an invisible Head, and resizes the invisible root part for collisions.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Types = require(ReplicatedStorage.Shared.CombatTypes)

local CharacterRig = {}

local function findTemplate(name: string): Model?
	local rigs = ServerStorage:FindFirstChild("Rigs")
	local template = rigs and rigs:FindFirstChild(name)
	return if template and template:IsA("Model") then template else nil
end

-- True when char already has the body this character needs.
function CharacterRig.matches(char: Model, def: Types.CharacterDef): boolean
	return char:GetAttribute("Rig") == (def.Rig and def.Rig.Model)
end

-- Floor point under a standing character, facing the way it faces.
local function floorCFrame(char: Model): CFrame
	local root = char:FindFirstChild("HumanoidRootPart")
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		return char:GetPivot()
	end
	local legs = if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else 0
	local height = root.Size.Y / 2 + humanoid.HipHeight + legs
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local dir = if look.Magnitude > 0.01 then look.Unit else -Vector3.zAxis
	return CFrame.lookAlong(root.Position - Vector3.new(0, height, 0), dir)
end

local function makeHumanoid(rig: Model, settings: Types.RigDef, from: Humanoid?)
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.AutomaticScalingEnabled = false
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.AutoRotate = false -- the client turns it to the camera (RigController)
	humanoid.HipHeight = settings.HipHeight
	humanoid.CameraOffset = Vector3.new(0, settings.CameraHeight, 0)
	if from then
		humanoid.UseJumpPower = from.UseJumpPower
		humanoid.JumpPower = from.JumpPower
		humanoid.JumpHeight = from.JumpHeight
		humanoid.MaxSlopeAngle = from.MaxSlopeAngle
		humanoid.DisplayName = from.DisplayName
	end
	local animator = Instance.new("Animator")
	animator.Parent = humanoid
	humanoid.Parent = rig
end

local function build(template: Model, settings: Types.RigDef, old: Model): Model?
	local rig = template:Clone()
	local root = rig:FindFirstChild("HumanoidRootPart")
	local offset = root and root:FindFirstChild("MeshOffset")
	local mesh = offset and offset:IsA("Weld") and offset.Part1
	if not (root and root:IsA("BasePart") and offset and offset:IsA("Weld") and mesh) then
		warn(`[CharacterRig] {template.Name} needs a HumanoidRootPart with a "MeshOffset" weld`)
		rig:Destroy()
		return nil
	end

	local controller = rig:FindFirstChildOfClass("AnimationController")
	if controller then
		controller:Destroy()
	end

	-- Smaller root for collisions. Its pivot stays on the floor, and the mesh
	-- keeps its place relative to that floor point.
	local meshFromFloor = root.PivotOffset:Inverse() * offset.C0
	local rootHeight = settings.HipHeight + settings.RootSize.Y / 2
	root.Size = settings.RootSize
	root.PivotOffset = CFrame.new(0, -rootHeight, 0)
	offset.C0 = root.PivotOffset * meshFromFloor

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.one * 2.5
	head.Transparency = 1
	head.CastShadow = false
	head.Massless = true
	local headWeld = Instance.new("Weld")
	headWeld.Name = "HeadWeld"
	headWeld.Part0 = root
	headWeld.Part1 = head
	headWeld.C0 = CFrame.new(0, settings.HeadHeight - rootHeight, 0)
	headWeld.Parent = head
	head.Parent = rig

	makeHumanoid(rig, settings, old:FindFirstChildOfClass("Humanoid"))

	-- Roblox's health regeneration script, like every other character has.
	local regen = old:FindFirstChild("Health")
	if regen and regen:IsA("Script") then
		regen:Clone().Parent = rig
	end

	rig:SetAttribute("Rig", settings.Model)
	rig:SetAttribute("OverheadHeight", settings.OverheadHeight)
	rig.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	return rig
end

-- Switches the player to the body `def` needs. CharacterAdded fires again for
-- the new body, so the caller should stop working on the old one.
-- Returns false if the rig is missing (the player keeps their avatar).
function CharacterRig.equip(player: Player, char: Model, def: Types.CharacterDef): boolean
	local floor = floorCFrame(char)

	if not def.Rig then
		-- Back to the normal avatar, on the same spot.
		player:LoadCharacterAsync()
		local fresh = player.Character
		if fresh then
			fresh:PivotTo(floor * CFrame.new(0, 3, 0))
		end
		return true
	end

	local template = findTemplate(def.Rig.Model)
	local rig = template and build(template, def.Rig, char)
	if not rig then
		warn(`[CharacterRig] no usable rig "{def.Rig.Model}" in ServerStorage.Rigs`)
		return false
	end
	rig.Name = player.Name
	rig:PivotTo(floor)
	rig.Parent = workspace
	player.Character = rig
	char:Destroy()
	return true
end

return CharacterRig
