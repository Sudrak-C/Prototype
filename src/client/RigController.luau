--!strict
-- Drives your own character when it uses a custom rig (attribute "Rig"):
-- camera subject and blended movement animations. Turning is in CameraLock.
-- Animations played here replicate to everyone through the Animator.
--
-- Free camera uses Idle, Walk and Run. Strafe and Back are only used while the
-- body is held to the camera (lock mode or first person).
--
-- Each clip's playback speed depends only on its own config and WalkSpeed.
-- Direction, physics velocity and the way the body faces aren't used, so
-- turning can't change it. Nothing here changes how fast the body moves.
-- The exception is turning on the spot, which plays a strafe clip quietly at a
-- speed that follows the turn (TurnInPlace in the config).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimationConfig = require(Shared:WaitForChild("AnimationConfig"))
local Registry = require(Shared:WaitForChild("CharacterRegistry"))
local CameraLock = require(script.Parent.CameraLock)
local MoveInput = require(script.Parent.MoveInput)

type Gait = {
	clip: AnimationConfig.Clip,
	track: AnimationTrack,
	target: number, -- weight last asked for
	speed: number, -- speed last asked for
}

local RigController = {}

local WEIGHT_STEP = 0.03 -- ignore smaller weight changes (they replicate)
local SPEED_STEP = 0.03 -- same for playback speed (fraction)
-- "Off" for a clip. Never use 0: a track at weight 0 ends, and AdjustWeight
-- can't bring an ended track back, which leaves the body in its rest pose.
local MIN_WEIGHT = 0.001

local function makeLocomotion(char: Model, humanoid: Humanoid, set: AnimationConfig.AnimationSet)
	local animator = humanoid:WaitForChild("Animator") :: Animator
	local scale = char:GetScale() / set.MeasuredScale

	local gaits: { [string]: Gait } = {}
	for name, clip in set.Clips :: any do
		local animation = Instance.new("Animation")
		animation.Name = name
		animation.AnimationId = clip.Id
		local track = animator:LoadAnimation(animation)
		track.Priority = clip.Priority
		track.Looped = clip.Looped
		local weight = if name == "Idle" then 1 else MIN_WEIGHT
		track:Play(0, weight, if name == "Idle" then clip.Speed else 0)
		gaits[name] = { clip = clip, track = track, target = weight, speed = track.Speed }
	end

	local function setWeight(gait: Gait, weight: number, fadeTime: number)
		weight = math.max(weight, MIN_WEIGHT)
		local settled = weight == MIN_WEIGHT or weight == 1
		if math.abs(weight - gait.target) > WEIGHT_STEP or (settled and weight ~= gait.target) then
			gait.target = weight
			gait.track:AdjustWeight(weight, fadeTime)
		end
	end

	local function setSpeed(gait: Gait, speed: number)
		local settled = speed == 0 and gait.speed ~= 0
		if settled or math.abs(speed - gait.speed) > math.abs(speed) * SPEED_STEP then
			gait.speed = speed
			gait.track:AdjustSpeed(speed)
		end
	end

	-- A reversed clip starting at time 0 ends instead of looping.
	local function leaveStart(gait: Gait)
		if gait.clip.Speed < 0 then
			gait.track.TimePosition = gait.track.Length / 2
		end
	end

	-- Every clip must keep playing. If anything ended one, start it again.
	local function keepPlaying(gait: Gait)
		if not gait.track.IsPlaying then
			gait.speed = 0
			gait.track:Play(set.FadeTime, gait.target, 0)
			leaveStart(gait)
		end
	end

	-- THE playback formula, used by every clip.
	local function playbackSpeed(gait: Gait, moveSpeed: number): number
		local clip = gait.clip
		local speed = clip.Speed
		if set.MatchGround and clip.GroundSpeed then
			speed *= math.clamp(moveSpeed / (clip.GroundSpeed * scale), set.MinMatch, set.MaxMatch)
		end
		return speed * (clip.PlaybackScale or 1)
	end

	local turn = set.TurnInPlace
	local turning = false -- stepping round on the spot
	local turnSpeed: number? = nil -- strafe playback for that, kept while it fades out

	-- Standing still: start or stop stepping round. Returns the turn rate.
	local function updateTurning(standing: boolean): number
		local rate = CameraLock.turnRate()
		local needed = if turning then turn.StopRate else turn.StartRate
		turning = standing and humanoid.FloorMaterial ~= Enum.Material.Air and math.abs(rate) > needed
		if turning then
			local speed = math.clamp(math.abs(rate) / turn.FullRate, turn.MinSpeed, turn.MaxSpeed)
			turnSpeed = math.round(speed * 10) / 10 -- in steps, because changes replicate
		elseif not standing then
			turnSpeed = nil
		end
		return rate
	end

	local smoothedSpeed = 0
	local ready = false
	return function(dt: number)
		if not ready then
			for _, gait in gaits do
				if gait.track.Length == 0 then
					return -- still loading
				end
			end
			ready = true
			for _, gait in gaits do
				-- Again, because loading can overwrite these.
				gait.track.Priority = gait.clip.Priority
				gait.track.Looped = gait.clip.Looped
				leaveStart(gait)
			end
		end

		local weights: { [string]: number } = {}

		-- The speed of the current state (walk, sprint, Frenzy), set by the
		-- server. 0 while stunned.
		local stateSpeed = humanoid.WalkSpeed
		smoothedSpeed += (stateSpeed - smoothedSpeed) * (1 - math.exp(-dt / set.SpeedSmoothing))

		-- Sprint and Frenzy both use Run.
		local frenzied = char:GetAttribute("Active_Frenzy") == true
		local sprinting = frenzied or char:GetAttribute("SprintMultiplier") ~= nil
		local strafeScale = if sprinting then set.SprintStrafeAnimScale else set.WalkStrafeAnimScale

		local fadeTime = set.FadeTime
		local forced = char:GetAttribute("ForceAnim")
		if typeof(forced) == "string" and gaits[forced] then
			weights[forced] = 1
		else
			local side, forward = MoveInput.steering()
			local moving = 0
			if math.abs(side) + math.abs(forward) > 0.01 then
				moving = math.clamp(stateSpeed / set.FullMoveSpeed, 0, 1)
			end
			if not CameraLock.isFacingCamera() then
				side, forward = 0, 1 -- the body faces the way it moves
			end
			weights.Idle = 1 - moving

			local wasTurning = turning
			local rate = updateTurning(moving == 0)
			if turning then
				weights.Idle = 1 - turn.Weight
				weights[if rate > 0 then "StrafeRight" else "StrafeLeft"] = turn.Weight
			end
			if moving == 0 and (turning or wasTurning) then
				fadeTime = turn.FadeTime
			end

			if moving > 0 then
				local main = if forward < 0 then "Back" elseif sprinting then "Run" else "Walk"
				local strafe = if side < 0 then "StrafeLeft" else "StrafeRight"
				local mainPart = math.abs(forward) * (gaits[main].clip.DiagonalBias or 1)
				local strafePart = math.abs(side) * (gaits[strafe].clip.DiagonalBias or 1)
				local mainWeight = mainPart / (mainPart + strafePart)
				local strafeWeight = 1 - mainWeight
				weights[main] = mainWeight * moving
				weights[strafe] = strafeWeight * moving
			end
		end

		for name, gait in gaits do
			setWeight(gait, weights[name] or 0, fadeTime)
			keepPlaying(gait)
			local speed
			if forced then
				speed = gait.clip.Speed -- /anim shows clips exactly as made
			elseif name == "StrafeLeft" or name == "StrafeRight" then
				speed = if turnSpeed
					then gait.clip.Speed * turnSpeed * (gait.clip.PlaybackScale or 1)
					else playbackSpeed(gait, smoothedSpeed * set.StrafeSpeedMultiplier) * strafeScale
			elseif name == "Run" and frenzied then
				speed = playbackSpeed(gait, smoothedSpeed) * set.FrenzySprintAnimScale
			else
				speed = playbackSpeed(gait, smoothedSpeed)
			end
			setSpeed(gait, speed)
		end
	end
end

local function start(char: Model)
	local rigName = char:GetAttribute("Rig")
	if rigName == nil then
		return
	end
	local humanoid = char:WaitForChild("Humanoid", 10)
	local root = char:WaitForChild("HumanoidRootPart", 10)
	if not (humanoid and humanoid:IsA("Humanoid") and root and root:IsA("BasePart")) then
		warn("[RigController] character is missing a Humanoid or HumanoidRootPart")
		return
	end

	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraSubject = humanoid
		camera.CameraType = Enum.CameraType.Custom
	end

	local def = Registry.get(Players.LocalPlayer:GetAttribute("Character"))
	local set = def.Rig and AnimationConfig[def.Rig.Animations]
	if not set then
		warn(`[RigController] no animations configured for rig "{rigName}"`)
		return
	end

	local updateLocomotion = makeLocomotion(char, humanoid, set)

	local connection: RBXScriptConnection
	connection = RunService.PreAnimation:Connect(function(dt)
		if not char:IsDescendantOf(workspace) then
			connection:Disconnect()
			return
		end
		if humanoid.Health > 0 then
			updateLocomotion(dt)
		end
	end)
end

function RigController.init()
	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(start)
	if player.Character then
		task.spawn(start, player.Character)
	end
end

return RigController
