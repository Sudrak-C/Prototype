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

-- How far the middle of the root part is above the floor.
local function standHeight(root: BasePart, humanoid: Humanoid): number
	local legs = if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else 0
	return root.Size.Y / 2 + humanoid.HipHeight + legs
end

-- Stands a character, with any body, on this floor point, facing its front.
function CharacterRig.standOn(char: Model, floor: CFrame)
	local root = char:FindFirstChild("HumanoidRootPart")
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid then
		local goal = floor * CFrame.new(0, standHeight(root, humanoid), 0)
		char:PivotTo(goal * root.CFrame:ToObjectSpace(char:GetPivot()))
	end
end

-- Floor point under a standing character, facing the way it faces.
function CharacterRig.floorUnder(char: Model): CFrame
	local root = char:FindFirstChild("HumanoidRootPart")
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		return char:GetPivot()
	end
	local height = standHeight(root, humanoid)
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
	humanoid.AutoRotate = false -- the client turns it (CameraLock)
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

-- A copy of the rig with the collision box from `settings` as its root.
local function copy(template: Model, settings: Types.RigDef): Model?
	local rig = template:Clone()
	local root = rig:FindFirstChild("HumanoidRootPart")
	local offset = root and root:FindFirstChild("MeshOffset")
	local mesh = offset and offset:IsA("Weld") and offset.Part1
	if not (root and root:IsA("BasePart") and offset and offset:IsA("Weld") and mesh) then
		warn(`[CharacterRig] {template.Name} needs a HumanoidRootPart with a "MeshOffset" weld`)
		rig:Destroy()
		return nil
	end

	-- Smaller root for collisions. Its pivot stays on the floor, and the mesh
	-- keeps its place relative to that floor point.
	local meshFromFloor = root.PivotOffset:Inverse() * offset.C0
	local rootHeight = settings.HipHeight + settings.RootSize.Y / 2
	root.Size = settings.RootSize
	root.PivotOffset = CFrame.new(0, -rootHeight, 0)
	offset.C0 = root.PivotOffset * meshFromFloor
	rig.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	return rig
end

-- `old` is the body it replaces, if it's for a player.
local function build(template: Model, settings: Types.RigDef, old: Model?): Model?
	local rig = copy(template, settings)
	local root = rig and rig:FindFirstChild("HumanoidRootPart")
	if not (rig and root and root:IsA("BasePart")) then
		return nil
	end

	local controller = rig:FindFirstChildOfClass("AnimationController")
	if controller then
		controller:Destroy()
	end

	local rootHeight = settings.HipHeight + settings.RootSize.Y / 2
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

	makeHumanoid(rig, settings, if old then old:FindFirstChildOfClass("Humanoid") else nil)

	-- Roblox's health regeneration script, like every other character has.
	local regen = old and old:FindFirstChild("Health")
	if regen and regen:IsA("Script") then
		regen:Clone().Parent = rig
	end

	rig:SetAttribute("Rig", settings.Model)
	rig:SetAttribute("OverheadHeight", settings.OverheadHeight)
	return rig
end

-- A copy of this character's body that stands still and that nothing can touch
-- or hit (it has no Humanoid), only to be looked at. Its pivot is on the floor.
-- The second value is what plays its animations.
function CharacterRig.makeStatue(def: Types.CharacterDef): (Model?, AnimationController?)
	local template = def.Rig and findTemplate(def.Rig.Model)
	local rig = template and def.Rig and copy(template, def.Rig)
	if not rig then
		return nil, nil
	end
	for _, part in rig:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = part.Name == "HumanoidRootPart" -- the rest is welded to it
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
		end
	end
	local controller = rig:FindFirstChildOfClass("AnimationController")
	if not controller then
		controller = Instance.new("AnimationController")
		controller.Parent = rig
	end
	if not controller:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = controller
	end
	return rig, controller
end

-- This character's body with nobody in it, to be hit (/range).
function CharacterRig.makeDummy(def: Types.CharacterDef): Model?
	local template = def.Rig and findTemplate(def.Rig.Model)
	return if template and def.Rig then build(template, def.Rig, nil) else nil
end

-- Switches the player to the body `def` needs. CharacterAdded fires again for
-- the new body, so the caller should stop working on the old one.
-- Returns false if the rig is missing (the player keeps their avatar).
function CharacterRig.equip(player: Player, char: Model, def: Types.CharacterDef): boolean
	local floor = CharacterRig.floorUnder(char)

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
