--!strict
-- Drives your own character when it uses a custom rig (attribute "Rig"):
-- camera, turning to face the camera, and blended movement animations.
-- Animations played here replicate to everyone through the Animator.
--
-- Animation speed comes from the INTENDED movement (input x WalkSpeed), never
-- from physics velocity: while turning, velocity lags behind the body and
-- looks like strafing. All movement clips share one step cycle so they blend
-- in time with each other.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimationConfig = require(Shared:WaitForChild("AnimationConfig"))
local Registry = require(Shared:WaitForChild("CharacterRegistry"))

type Gait = {
	clip: AnimationConfig.Clip,
	track: AnimationTrack,
	target: number, -- weight last asked for
	speed: number, -- speed last asked for
}

local RigController = {}

-- The rigged character being controlled, and where it is asked to go:
-- X = right, Y = forward, relative to the camera; length 0-1.
local moving: { humanoid: Humanoid, strafe: number }? = nil
local intent = Vector2.zero

local WEIGHT_STEP = 0.03 -- ignore smaller weight changes (they replicate)
local SPEED_STEP = 0.03 -- same for playback speed (fraction)
local PHASE_SLACK = 0.03 -- allowed step mismatch between clips (fraction of a cycle)
-- "Off" for a clip. Never use 0: a track at weight 0 ends, and AdjustWeight
-- can't bring an ended track back, which leaves the body in its rest pose.
local MIN_WEIGHT = 0.001
local HIDDEN = 0.02 -- below this weight a clip can jump in time unseen

-- Turns the body to the camera's direction. Returns the per-frame update.
local function makeFacing(root: BasePart, responsiveness: number): (boolean) -> ()
	local attachment = Instance.new("Attachment")
	attachment.Name = "FacingAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Name = "FaceCamera"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = math.huge
	align.Responsiveness = responsiveness
	align.CFrame = root.CFrame.Rotation
	align.Parent = root

	return function(enabled: boolean)
		align.Enabled = enabled
		local camera = workspace.CurrentCamera
		local look = if camera then camera.CFrame.LookVector * Vector3.new(1, 0, 1) else Vector3.zero
		if look.Magnitude > 0.01 then
			align.CFrame = CFrame.lookAlong(Vector3.zero, look.Unit)
		end
	end
end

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

	local cycle = 0 -- shared step cycle, 0-1; 0 = right foot planted

	-- THE speed formula: step cycles/second that make this clip's feet match
	-- the ground at `speed` studs/s. Playback speed = cadence * Length.
	local function cadenceFor(gait: Gait, speed: number): number
		return speed / ((gait.clip.GroundSpeed :: number) * scale) / gait.track.Length
	end

	local function setWeight(gait: Gait, weight: number)
		weight = math.max(weight, MIN_WEIGHT)
		local settled = weight == MIN_WEIGHT or weight == 1
		if math.abs(weight - gait.target) > WEIGHT_STEP or (settled and weight ~= gait.target) then
			gait.target = weight
			gait.track:AdjustWeight(weight, set.FadeTime)
		end
	end

	local function setSpeed(gait: Gait, speed: number)
		local settled = speed == 0 and gait.speed ~= 0
		if settled or math.abs(speed - gait.speed) > math.abs(speed) * SPEED_STEP then
			gait.speed = speed
			gait.track:AdjustSpeed(speed)
		end
	end

	-- Never exactly 0: a reversed clip starting at 0 ends instead of looping.
	local function seek(gait: Gait, phase: number)
		gait.track.TimePosition = math.max(phase * gait.track.Length, 0.001)
	end

	-- Where this clip should be right now to step in time with the others.
	local function phaseNow(gait: Gait): number
		return ((gait.clip.Phase or 0) + math.sign(gait.clip.Speed) * cycle) % 1
	end

	-- Every clip must keep playing. If anything ended one, start it again.
	local function keepPlaying(gait: Gait)
		if not gait.track.IsPlaying then
			gait.speed = 0
			gait.track:Play(set.FadeTime, gait.target, 0)
			seek(gait, phaseNow(gait))
		end
	end

	-- Plays a movement clip at `cadence` cycles/second, in step with the rest.
	local function follow(gait: Gait, cadence: number)
		local length = gait.track.Length
		local direction = math.sign(gait.clip.Speed)
		local wanted = phaseNow(gait)
		local off = (wanted - gait.track.TimePosition / length + 0.5) % 1 - 0.5

		local speed = cadence * length * gait.clip.Speed
		if math.abs(off) > PHASE_SLACK then
			if gait.track.WeightCurrent < HIDDEN then
				seek(gait, wanted)
			else
				-- Visible: catch up gently instead of jumping.
				speed *= 1 + math.clamp(off * direction * 2, -set.MaxSyncCorrection, set.MaxSyncCorrection)
			end
		end
		setSpeed(gait, speed)
	end

	local ready = false
	local smoothed = Vector2.zero -- intended velocity, studs/s (X right, Y forward)
	return function(dt: number)
		if not ready then
			for _, gait in gaits do
				if gait.track.Length == 0 then
					return -- still loading
				end
			end
			ready = true
			for _, gait in gaits do
				seek(gait, gait.clip.Phase or 0)
			end
		end

		local weights: { [string]: number } = {}
		local cadence = 0

		local forced = char:GetAttribute("ForceAnim")
		if typeof(forced) == "string" and gaits[forced] then
			weights[forced] = 1
			cadence = 1 / gaits[forced].track.Length
		else
			local wanted = intent * humanoid.WalkSpeed -- WalkSpeed is 0 while stunned
			smoothed = smoothed:Lerp(wanted, 1 - math.exp(-dt / set.SpeedSmoothing))
			local side, forward = smoothed.X, smoothed.Y
			local speed = smoothed.Magnitude

			local amount = if speed < 0.1 then 0 else math.clamp(speed / set.FullMoveSpeed, 0, 1)
			weights.Idle = 1 - amount

			if amount > 0 then
				-- Sprint and Frenzy both use Run.
				local running = char:GetAttribute("SprintMultiplier") ~= nil
					or ((char:GetAttribute("Buff_Speed") :: number?) or 1) > 1
				local main = if forward < 0 then "Back" elseif running then "Run" else "Walk"
				local strafe = if side < 0 then "StrafeLeft" else "StrafeRight"
				local mainGait, strafeGait = gaits[main], gaits[strafe]

				local mainCadence = cadenceFor(mainGait, math.abs(forward))
				local strafeCadence = cadenceFor(strafeGait, math.abs(side))

				-- Weights choose the pose; for speed they only set the cap below.
				local mainPart = mainCadence * (mainGait.clip.DiagonalBias or 1)
				local strafePart = strafeCadence * (strafeGait.clip.DiagonalBias or 1)
				local mainWeight = mainPart / (mainPart + strafePart)
				local strafeWeight = 1 - mainWeight
				weights[main] = mainWeight * amount
				weights[strafe] = strafeWeight * amount

				-- Straight = that clip's own cadence; diagonals land in between.
				cadence = math.sqrt(mainCadence * mainCadence + strafeCadence * strafeCadence)
				local limit = set.MaxPlaybackSpeed
					* (mainWeight / mainGait.track.Length + strafeWeight / strafeGait.track.Length)
				cadence = math.min(cadence, limit)
				if humanoid.FloorMaterial == Enum.Material.Air then
					cadence *= set.AirSpeed
				end
			end
		end

		cycle = (cycle + cadence * dt) % 1
		for name, gait in gaits do
			setWeight(gait, weights[name] or 0)
			keepPlaying(gait)
			if name == "Idle" then
				setSpeed(gait, gait.clip.Speed)
			else
				follow(gait, cadence)
			end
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

	local updateFacing = makeFacing(root, set.TurnResponsiveness)
	local updateLocomotion = makeLocomotion(char, humanoid, set)
	local control = { humanoid = humanoid, strafe = math.clamp(set.StrafeMultiplier, 0, 1) }
	moving = control

	local connection: RBXScriptConnection
	connection = RunService.PreAnimation:Connect(function(dt)
		if not char:IsDescendantOf(workspace) then
			connection:Disconnect()
			if moving == control then
				moving = nil
			end
			return
		end
		local alive = humanoid.Health > 0
		updateFacing(alive and not humanoid.Sit and not humanoid.PlatformStand)
		if alive then
			updateLocomotion(dt)
		end
	end)
end

-- Runs right after Roblox's own control script each frame and repeats its move
-- request with the sideways part slowed down. Works for keyboard, gamepad and
-- touch. Humanoids move slower when the move vector is shorter than 1.
local function bindMovement(player: Player)
	local playerModule = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any
	local controls = require(playerModule):GetControls()

	RunService:BindToRenderStep("RigMovement", Enum.RenderPriority.Input.Value + 1, function()
		local current = moving
		if not current or current.humanoid.Health <= 0 then
			intent = Vector2.zero
			return
		end
		local input: Vector3 = controls:GetMoveVector()
		if input.Magnitude > 1 then
			input = input.Unit
		end
		intent = Vector2.new(input.X * current.strafe, -input.Z)
		current.humanoid:Move(Vector3.new(intent.X, 0, -intent.Y), true)
	end)
end

function RigController.init()
	local player = Players.LocalPlayer
	task.spawn(bindMovement, player)
	player.CharacterAdded:Connect(start)
	if player.Character then
		task.spawn(start, player.Character)
	end
end

return RigController
