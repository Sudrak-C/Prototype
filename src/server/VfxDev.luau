--!strict
-- Dev command: /vfxtest puts a Siren Head in front of you that does Sonic Blast
-- and then Deafening Cry, over and over, with the real clips and timing but no
-- damage. Others see it standing there, but not the waves. Run it again to stop.
-- Where it stands is in shared/VfxConfig.Test.
-- /bubbletest shows only the glass bubbles on the floor in front of you, as in the
-- tutorial they come from (client/BubbleTest, VfxConfig.BubbleTest). Only you see them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimationConfig = require(ReplicatedStorage.Shared.AnimationConfig)
local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local SirenHead = require(ReplicatedStorage.Shared.Characters.SirenHead)
local SirenHeadConfig = require(ReplicatedStorage.Shared.SirenHeadConfig)
local VFX = require(ReplicatedStorage.Shared.VfxConfig)
local Animations = require(script.Parent.Combat.Animations)
local Channel = require(script.Parent.Combat.Channel)
local CharacterRig = require(script.Parent.CharacterRig)
local Commands = require(script.Parent.Commands)

local Settings = VFX.Test

local VfxDev = {}

local FLAT = Vector3.new(1, 0, 1)
local ATTACKS: { any } = { SirenHeadConfig.SonicBlast, SirenHeadConfig.DeafeningCry }

local running: { [Player]: Model } = {}
local bubbles: { [Player]: boolean } = {}

-- The floor this many studs in front of the player, facing away from them.
local function placeFor(root: BasePart, char: Model, distance: number): CFrame
	local look = root.CFrame.LookVector * FLAT
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	params.RespectCanCollide = true
	local from = root.Position + look * distance + Vector3.new(0, 10, 0)
	local hit = workspace:Raycast(from, Vector3.new(0, -100, 0), params)
	local floor = if hit then hit.Position else from - Vector3.new(0, 10 + root.Size.Y, 0)
	return CFrame.lookAlong(floor, look)
end

-- Between two attacks.
local function playIdle(controller: AnimationController)
	local animator = controller:FindFirstChildOfClass("Animator") :: Animator
	local idle = Instance.new("Animation")
	idle.AnimationId = AnimationConfig.SirenHead.Clips.Idle.Id
	local track = animator:LoadAnimation(idle)
	track.Looped = true
	track.Priority = Enum.AnimationPriority.Idle
	track:Play()
end

local function stop(player: Player)
	local rig = running[player]
	running[player] = nil
	if rig then
		rig:Destroy() -- which also ends its waves
	end
end

local function start(player: Player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local rig, controller = CharacterRig.makeStatue(SirenHead)
	if not (char and root and root:IsA("BasePart") and rig and controller) then
		warn("[VfxTest] needs your character and ServerStorage.Rigs.SirenHead")
		return
	end
	-- Turned sideways, so the waves fly past.
	local place = placeFor(root, char, Settings.Distance) * CFrame.Angles(0, -math.rad(Settings.Turn), 0)
	rig.Name = "VfxTest"
	rig:PivotTo(place)
	rig:SetAttribute("ChannelLook", place.LookVector)
	rig.Parent = workspace
	running[player] = rig
	playIdle(controller)

	local effects = ReplicatedStorage.Remotes.Effects :: RemoteEvent
	task.wait(Settings.Gap) -- for it to arrive
	while running[player] == rig do
		for _, ability in ATTACKS do
			local cast = ability.Cast
			local seconds = Channel.soundTime(cast)
			local id = Channel.newId()
			Animations.play(controller :: any, cast.Animation, cast.PlaybackSpeed, { fadeOut = cast.EndFade })
			effects:FireClient(player, "Start", id, rig, ability.Attack.Id, seconds, true)
			task.wait(seconds)
			if running[player] ~= rig then
				return
			end
			effects:FireClient(player, "Stop", id)
			task.wait(cast.EndFade + Settings.Gap)
			if running[player] ~= rig then
				return
			end
		end
	end
end

local function bubbleTest(player: Player, args: { string })
	local effects = ReplicatedStorage.Remotes.Effects :: RemoteEvent
	local test = VFX.BubbleTest
	if bubbles[player] and not args[1] then
		bubbles[player] = nil
		effects:FireClient(player, "BubbleTest", 0)
		print(`[BubbleTest] OFF for {player.Name}; the last ones take {test.Time} s to go`)
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (char and root and root:IsA("BasePart")) then
		return
	end
	local size = tonumber(args[1]) or test.Sizes[1]
	if not table.find(test.Sizes, size) then
		warn(`[BubbleTest] the size has to be one of: {table.concat(test.Sizes, ", ")}`)
		return
	end
	local isPushed = table.find(args, "push") ~= nil
	local at = placeFor(root, char, size / 2 + test.Gap).Position
	bubbles[player] = true
	effects:FireClient(player, "BubbleTest", 0, at, size, isPushed)
	print(`[BubbleTest] ON for {player.Name}: {size} studs across{if isPushed then ", pushed back" else ""}`)
end

function VfxDev.init()
	Commands.register(CombatConfig.Debug.Commands.VfxTest, function(player)
		if running[player] then
			stop(player)
			print(`[VfxTest] OFF for {player.Name}`)
		else
			print(`[VfxTest] ON for {player.Name}`)
			start(player)
		end
	end)
	Commands.register(CombatConfig.Debug.Commands.BubbleTest, bubbleTest)
	Players.PlayerRemoving:Connect(function(player)
		stop(player)
		bubbles[player] = nil
	end)
end

return VfxDev
