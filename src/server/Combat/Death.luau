--!strict
-- Plays a character's DeathAnimation when it dies and leaves it lying there
-- until the respawn. When that happens isn't decided here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Targets = require(ReplicatedStorage.Shared.Targets)
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Animations = require(script.Parent.Animations)
local SoundFx = require(script.Parent.SoundFx)

local Death = {}

-- A dead Humanoid no longer holds its body up, and the collision box would tip
-- over with the model. So it's held still, after falling to the floor if it
-- died in the air.
local function settle(char: Model, humanoid: Humanoid, root: BasePart, maxDrop: number)
	while char:GetAttribute("Held") == true do
		task.wait() -- a grab lets go first (server/Combat/Grab)
	end
	if not root:IsDescendantOf(workspace) then
		return
	end

	local ignore: { Instance } = { char }
	for _, target in Targets.list(char) do
		table.insert(ignore, target.model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local height = root.Size.Y / 2 + humanoid.HipHeight
	local floor = workspace:Raycast(root.Position, Vector3.new(0, -height - maxDrop, 0), params)
	if not floor then
		return -- over a pit: let it fall
	end

	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local goal = CFrame.lookAlong(
		floor.Position + Vector3.new(0, height, 0),
		if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis
	)
	local drop = math.max(0, root.Position.Y - goal.Position.Y)
	root.Anchored = true
	local fall = TweenInfo.new(math.sqrt(2 * drop / workspace.Gravity), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(root, fall, { CFrame = goal }):Play()
end

function Death.play(char: Model, humanoid: Humanoid, clip: Types.DeathClip)
	local root = char:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	Animations.play(humanoid, clip.Animation, clip.PlaybackSpeed, { holdMargin = clip.HoldMargin })
	SoundFx.play(root, clip.SoundId)
	settle(char, humanoid, root, clip.MaxDrop)
end

return Death
